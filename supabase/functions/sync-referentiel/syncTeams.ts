import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";
import { getCompetitionTeams } from "../_shared/pronogoatClient.ts";
import { resolveLogoUrl } from "../_shared/logoUrl.ts";

export interface SyncTeamsResult {
  upserted: number;
  competitionsProcessed: number;
}

// `code` n'est jamais inclus dans la ligne upsertée : la colonne reste NULL
// tant qu'elle n'est pas remplie manuellement, aucune valeur de sync ne vient
// jamais l'écraser (cf. migration).
export async function syncTeams(): Promise<SyncTeamsResult> {
  const { data: competitions, error } = await supabaseAdmin
    .from("competitions")
    .select("provider_id");

  if (error) throw new Error(`Lecture competitions : ${error.message}`);

  let upserted = 0;

  for (const { provider_id } of competitions ?? []) {
    const teams = await getCompetitionTeams(provider_id);
    if (teams.length === 0) continue;

    const rows = teams.map((t) => ({
      provider_id: t.id,
      name: t.name,
      short_name: t.short_name ?? null,
      logo_url: resolveLogoUrl(t.logo_url),
    }));

    const { error: upsertError } = await supabaseAdmin
      .from("teams")
      .upsert(rows, { onConflict: "provider_id" });

    if (upsertError) {
      throw new Error(`Upsert teams (${provider_id}) : ${upsertError.message}`);
    }

    upserted += rows.length;
  }

  return { upserted, competitionsProcessed: competitions?.length ?? 0 };
}
