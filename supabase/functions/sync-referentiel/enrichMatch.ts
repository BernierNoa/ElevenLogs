import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";
import { getMatchDetail } from "../_shared/pronogoatClient.ts";
import { mapApiStatus, UnknownStatusError } from "../_shared/statusMapping.ts";
import { toUtcIso } from "../_shared/time.ts";
import type { Anomaly, CompetitionRef, TeamRef } from "../_shared/types.ts";
import { resolveLogoUrl } from "../_shared/logoUrl.ts";
import { syncLineup } from "./syncLineup.ts";

// /matches/upcoming et /matches/finished couvrent bien plus de compétitions
// que /competitions (qui ne liste que celles "servies" avec un modèle de
// prédiction — vérifié en direct : 7 compétitions, dont Ligue des champions
// et Ligue Conférence, apparaissent dans les matchs sans jamais apparaître
// dans /competitions). On crée donc la compétition/l'équipe à la volée à
// partir de ce que le match fournit déjà, plutôt que d'exiger qu'elles soient
// déjà connues. `type` (compétition) et `short_name`/`code` (équipe) ne sont
// pas dans ces payloads minimaux : omis du upsert pour ne jamais écraser une
// valeur que la synchro hebdo (syncCompetitions/syncTeams) aurait posée.
async function ensureCompetition(ref: CompetitionRef): Promise<string> {
  const { data, error } = await supabaseAdmin
    .from("competitions")
    .upsert(
      {
        provider_id: ref.id,
        name: ref.name,
        country: ref.country ?? null,
        logo_url: resolveLogoUrl(ref.logo_url),
      },
      { onConflict: "provider_id" },
    )
    .select("id")
    .single();

  if (error) throw new Error(`Upsert competition ${ref.id} : ${error.message}`);
  return data.id;
}

async function ensureTeam(ref: TeamRef): Promise<string> {
  const { data, error } = await supabaseAdmin
    .from("teams")
    .upsert(
      {
        provider_id: ref.id,
        name: ref.name,
        logo_url: resolveLogoUrl(ref.logo_url),
      },
      { onConflict: "provider_id" },
    )
    .select("id")
    .single();

  if (error) throw new Error(`Upsert team ${ref.id} : ${error.message}`);
  return data.id;
}

// Point d'entrée unique pour un match "nouveau" ou "changé" : le contenu
// écrit est le même dans les deux cas (upsert idempotent sur provider_id).
export async function enrichMatch(matchProviderId: string): Promise<Anomaly[]> {
  const anomalies: Anomaly[] = [];
  const detail = await getMatchDetail(matchProviderId);

  let status: string;
  try {
    status = mapApiStatus(detail.status);
  } catch (err) {
    if (err instanceof UnknownStatusError) {
      anomalies.push({
        type: "unknown_status",
        detail: `match ${matchProviderId} : "${err.rawStatus}"`,
      });
      return anomalies;
    }
    throw err;
  }

  const [competitionId, homeTeamId, awayTeamId] = await Promise.all([
    ensureCompetition(detail.competition),
    ensureTeam(detail.home),
    ensureTeam(detail.away),
  ]);

  const { error } = await supabaseAdmin.from("matches").upsert(
    {
      provider_id: detail.id,
      competition_id: competitionId,
      home_team_id: homeTeamId,
      away_team_id: awayTeamId,
      kickoff_at: toUtcIso(detail.kickoff_at),
      status,
      home_score: detail.result?.home_goals ?? null,
      away_score: detail.result?.away_goals ?? null,
      season: detail.season_label ?? null,
      venue: detail.venue ?? null,
      matchday: detail.matchday ?? null,
    },
    { onConflict: "provider_id" },
  );

  if (error) {
    throw new Error(`Upsert match ${matchProviderId} : ${error.message}`);
  }

  return [...anomalies, ...(await syncLineup(matchProviderId))];
}
