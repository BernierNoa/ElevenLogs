import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";
import { getCompetitions } from "../_shared/pronogoatClient.ts";
import { resolveLogoUrl } from "../_shared/logoUrl.ts";

export interface SyncCompetitionsResult {
  upserted: number;
}

export async function syncCompetitions(): Promise<SyncCompetitionsResult> {
  const competitions = await getCompetitions();
  if (competitions.length === 0) return { upserted: 0 };

  const rows = competitions.map((c) => ({
    provider_id: c.id,
    name: c.name,
    country: c.country ?? null,
    type: c.type ?? null,
    logo_url: resolveLogoUrl(c.logo_url),
  }));

  const { error } = await supabaseAdmin
    .from("competitions")
    .upsert(rows, { onConflict: "provider_id" });

  if (error) throw new Error(`Upsert competitions : ${error.message}`);

  return { upserted: rows.length };
}
