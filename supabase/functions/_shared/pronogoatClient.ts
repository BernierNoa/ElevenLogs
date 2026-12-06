import { env } from "./env.ts";
import type {
  CompetitionInfo,
  MatchDetail,
  MatchSummary,
  TeamInfo,
} from "./types.ts";

async function get<T>(
  path: string,
  params?: Record<string, string | number>,
): Promise<T> {
  const url = new URL(path, env.pronogoatApiBase);
  for (const [key, value] of Object.entries(params ?? {})) {
    url.searchParams.set(key, String(value));
  }

  const response = await fetch(url);
  if (!response.ok) {
    throw new Error(
      `PronoGoat ${path} → ${response.status} ${await response.text()}`,
    );
  }
  return response.json() as Promise<T>;
}

export function getCompetitions(): Promise<CompetitionInfo[]> {
  return get<CompetitionInfo[]>("/competitions");
}

export function getCompetitionTeams(
  competitionProviderId: string,
): Promise<TeamInfo[]> {
  return get<TeamInfo[]>(`/competitions/${competitionProviderId}/teams`);
}

// limit=500 : le maximum accepté par l'API. Il n'y a pas de paramètre offset
// sur cette route — au-delà de 500 matchs à venir simultanément (peu probable
// sur 27 compétitions), le surplus ne serait pas vu. Limitation connue, pas un
// bug de cette synchro.
export function getUpcomingMatches(limit = 500): Promise<MatchSummary[]> {
  return get<MatchSummary[]>("/matches/upcoming", { limit });
}

export function getFinishedMatches(
  params: { limit?: number; offset?: number; days?: number } = {},
): Promise<MatchSummary[]> {
  const { limit = 200, offset = 0, days = 3 } = params;
  return get<MatchSummary[]>("/matches/finished", { limit, offset, days });
}

export function getMatchDetail(matchProviderId: string): Promise<MatchDetail> {
  return get<MatchDetail>(`/matches/${matchProviderId}`);
}
