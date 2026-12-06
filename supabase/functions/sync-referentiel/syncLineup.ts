import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";
import { getMatchDetail } from "../_shared/pronogoatClient.ts";
import type { Anomaly } from "../_shared/types.ts";

// TODO(roman): remplacer par la source de compo officielle. Le `lineup` de
// /matches/{id} est celui du modèle de prédiction : il ne distingue PAS
// titulaires et remplaçants (cf. commentaire sur `lineups.is_starter` dans la
// migration). Isolée volontairement : le jour où la vraie source arrive, seule
// cette fonction change, et elle deviendra invocable indépendamment sur sa
// propre cadence (fenêtre T-90 min avant le coup d'envoi) sans toucher au
// reste du pipeline.
export async function syncLineup(matchProviderId: string): Promise<Anomaly[]> {
  const anomalies: Anomaly[] = [];

  const { data: match } = await supabaseAdmin
    .from("matches")
    .select("id, home_team_id, away_team_id")
    .eq("provider_id", matchProviderId)
    .maybeSingle();

  if (!match) {
    anomalies.push({
      type: "missing_reference",
      detail: `syncLineup : match ${matchProviderId} introuvable en base`,
    });
    return anomalies;
  }

  const detail = await getMatchDetail(matchProviderId);
  if (!detail.lineup) return anomalies;

  const sideToTeamId: Record<string, string> = {
    home: match.home_team_id,
    away: match.away_team_id,
  };

  for (const [side, teamLineup] of Object.entries(detail.lineup)) {
    const teamId = sideToTeamId[side];
    if (!teamId) {
      anomalies.push({
        type: "missing_reference",
        detail: `match ${matchProviderId} : clé de lineup inattendue "${side}"`,
      });
      continue;
    }

    for (const player of teamLineup.players) {
      if (!player.name) {
        anomalies.push({
          type: "missing_lineup_name",
          detail: `match ${matchProviderId} : joueur ${player.player_id} sans nom`,
        });
        continue;
      }

      const { data: playerRow, error: playerError } = await supabaseAdmin
        .from("players")
        .upsert(
          {
            provider_id: player.player_id,
            full_name: player.name,
            position: player.position ?? null,
          },
          { onConflict: "provider_id" },
        )
        .select("id")
        .single();

      if (playerError) {
        throw new Error(
          `Upsert player ${player.player_id} : ${playerError.message}`,
        );
      }

      const { error: lineupError } = await supabaseAdmin.from("lineups").upsert(
        {
          match_id: match.id,
          team_id: teamId,
          player_id: playerRow.id,
          is_starter: true,
          minutes:
            player.minutes === null || player.minutes === undefined
              ? null
              : Math.round(Number(player.minutes)),
        },
        { onConflict: "match_id,player_id" },
      );

      if (lineupError) {
        throw new Error(
          `Upsert lineup (${matchProviderId}, ${player.player_id}) : ${lineupError.message}`,
        );
      }
    }
  }

  return anomalies;
}
