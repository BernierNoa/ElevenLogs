import { getFinishedMatches, getUpcomingMatches } from "../_shared/pronogoatClient.ts";
import type { Anomaly, MatchSummary } from "../_shared/types.ts";
import { syncCompetitions } from "./syncCompetitions.ts";
import { syncMatchCandidates } from "./syncMatchCandidates.ts";
import { syncTeams } from "./syncTeams.ts";

type Scope = "referentiel" | "matchs_a_venir" | "matchs_recents";

// Décode le payload d'un JWT sans vérifier sa signature : la passerelle
// Supabase (verify_jwt=true, cf. config.toml) a déjà authentifié
// l'appelant avant d'invoquer la fonction, mais elle ne vérifie que la
// signature — la clé anon (publique, présente dans le bundle JS du site)
// produit elle aussi un JWT valide. Sans ce contrôle de rôle, n'importe qui
// pouvait déclencher une synchro complète en boucle : coût Edge Functions,
// charge d'écriture, et risque de se faire couper par PronoGoat pour abus.
// Même correctif que send-notification-push (cf. audit sécurité).
function decodeJwtRole(token: string): string | null {
  try {
    const payloadB64 = token.split(".")[1];
    const padded = payloadB64.replace(/-/g, "+").replace(/_/g, "/").padEnd(
      payloadB64.length + ((4 - (payloadB64.length % 4)) % 4),
      "=",
    );
    const payload = JSON.parse(atob(padded));
    return typeof payload?.role === "string" ? payload.role : null;
  } catch {
    return null;
  }
}

// /matches/finished plafonne à 200 par page (offset paginé, contrairement à
// /matches/upcoming qui n'a pas d'offset) : on boucle jusqu'à une page plus
// courte que la limite.
async function fetchAllFinishedRecent(days: number): Promise<MatchSummary[]> {
  const limit = 200;
  const all: MatchSummary[] = [];
  let offset = 0;

  while (true) {
    const page = await getFinishedMatches({ limit, offset, days });
    all.push(...page);
    if (page.length < limit) break;
    offset += limit;
  }

  return all;
}

Deno.serve(async (req) => {
  const authorization = req.headers.get("Authorization");
  const token = authorization?.startsWith("Bearer ") ? authorization.slice(7) : null;
  if (!token || decodeJwtRole(token) !== "service_role") {
    // Cette fonction n'est censée être appelée que par les trois cron jobs
    // pg_cron (service_role, cf. schedule_sync_referentiel_cron.sql) — un
    // appel authentifié par la clé anon ou un utilisateur normal ne doit
    // pas pouvoir forcer une synchro.
    return new Response(JSON.stringify({ ok: false, error: "Forbidden" }), {
      status: 403,
      headers: { "Content-Type": "application/json" },
    });
  }

  const body = await req.json().catch(() => ({}));
  const scope: Scope | undefined = body?.scope;

  const summary = {
    competitions: { upserted: 0 },
    teams: { upserted: 0, competitionsProcessed: 0 },
    matches: { new: 0, changed: 0, unchanged: 0 },
    anomalies: [] as Anomaly[],
  };

  const addMatchResult = (
    r: { new: number; changed: number; unchanged: number; anomalies: Anomaly[] },
  ) => {
    summary.matches.new += r.new;
    summary.matches.changed += r.changed;
    summary.matches.unchanged += r.unchanged;
    summary.anomalies.push(...r.anomalies);
  };

  try {
    if (!scope || scope === "referentiel") {
      summary.competitions = await syncCompetitions();
      summary.teams = await syncTeams();
    }

    // Appel manuel sans scope : les deux branches ci-dessous retraitent
    // /matches/upcoming une seconde fois, sans effet (upsert idempotent, la
    // deuxième passe ne trouve que des candidats "inchangés"). Simplicité
    // délibérée pour un chemin qui ne sert qu'aux tests manuels — les cron
    // jobs, eux, passent toujours un scope explicite et ne dupliquent rien.
    if (!scope || scope === "matchs_a_venir") {
      addMatchResult(await syncMatchCandidates(await getUpcomingMatches()));
    }

    if (!scope || scope === "matchs_recents") {
      addMatchResult(await syncMatchCandidates(await getUpcomingMatches()));
      addMatchResult(await syncMatchCandidates(await fetchAllFinishedRecent(3)));
    }
  } catch (err) {
    return new Response(
      JSON.stringify({ ok: false, error: (err as Error).message, summary }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }

  // Seule alarme explicitement demandée : un statut inconnu fait échouer la
  // réponse (visible dans l'historique Supabase Cron) même si tout le reste
  // du run s'est bien déroulé. Les autres anomalies restent dans le résumé
  // sans faire échouer le run.
  const hasUnknownStatus = summary.anomalies.some(
    (a) => a.type === "unknown_status",
  );

  return new Response(JSON.stringify({ ok: !hasUnknownStatus, summary }), {
    status: hasUnknownStatus ? 422 : 200,
    headers: { "Content-Type": "application/json" },
  });
});
