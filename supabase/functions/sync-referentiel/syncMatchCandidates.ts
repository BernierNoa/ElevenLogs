import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";
import { mapApiStatus, UnknownStatusError } from "../_shared/statusMapping.ts";
import type { Anomaly, MatchSummary } from "../_shared/types.ts";
import { enrichMatch } from "./enrichMatch.ts";

export interface SyncMatchCandidatesResult {
  new: number;
  changed: number;
  unchanged: number;
  anomalies: Anomaly[];
}

interface StoredMatch {
  provider_id: string;
  status: string;
  home_score: number | null;
  away_score: number | null;
}

// Nouveau, ou statut/score différent de ce qui est stocké → enrichMatch()
// (appelle /matches/{id}, upsert complet, sync des compos). Inchangé → rien.
export async function syncMatchCandidates(
  candidates: MatchSummary[],
): Promise<SyncMatchCandidatesResult> {
  const anomalies: Anomaly[] = [];
  const result: SyncMatchCandidatesResult = {
    new: 0,
    changed: 0,
    unchanged: 0,
    anomalies,
  };

  if (candidates.length === 0) return result;

  const providerIds = candidates.map((c) => c.id);
  const { data: stored, error } = await supabaseAdmin
    .from("matches")
    .select("provider_id, status, home_score, away_score")
    .in("provider_id", providerIds);

  if (error) throw new Error(`Lecture matches existants : ${error.message}`);

  const storedByProviderId = new Map<string, StoredMatch>(
    (stored ?? []).map((row: StoredMatch) => [row.provider_id, row]),
  );

  for (const candidate of candidates) {
    let mappedStatus: string;
    try {
      mappedStatus = mapApiStatus(candidate.status);
    } catch (err) {
      if (err instanceof UnknownStatusError) {
        anomalies.push({
          type: "unknown_status",
          detail: `match ${candidate.id} : "${err.rawStatus}"`,
        });
        continue;
      }
      throw err;
    }

    const existing = storedByProviderId.get(candidate.id);
    const homeGoals = candidate.result?.home_goals ?? null;
    const awayGoals = candidate.result?.away_goals ?? null;

    const isNew = !existing;
    const isChanged = !isNew &&
      (existing.status !== mappedStatus ||
        existing.home_score !== homeGoals ||
        existing.away_score !== awayGoals);

    if (!isNew && !isChanged) {
      result.unchanged += 1;
      continue;
    }

    anomalies.push(...(await enrichMatch(candidate.id)));
    if (isNew) result.new += 1;
    else result.changed += 1;
  }

  return result;
}
