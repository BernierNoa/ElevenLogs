// Sous-ensemble typé de l'OpenAPI PronoGoat (https://api.pronogoat.fr/openapi.json) :
// uniquement les champs consommés par la synchro référentiel.

export interface CompetitionInfo {
  id: string;
  name: string;
  country?: string | null;
  type?: string | null;
  logo_url?: string | null;
}

export interface TeamInfo {
  id: string;
  name: string;
  short_name?: string | null;
  logo_url?: string | null;
}

export interface CompetitionRef {
  id: string;
  name: string;
  country?: string | null;
  logo_url?: string | null;
}

export interface TeamRef {
  id: string;
  name: string;
  logo_url?: string | null;
}

export interface MatchResult {
  home_goals?: number | null;
  away_goals?: number | null;
}

export interface MatchSummary {
  id: string;
  kickoff_at: string;
  status: string;
  competition: CompetitionRef;
  home: TeamRef;
  away: TeamRef;
  result?: MatchResult | null;
}

export interface LineupPlayer {
  player_id: string;
  name?: string | null;
  position?: string | null;
  minutes?: number | null;
}

export interface TeamLineup {
  players: LineupPlayer[];
}

export interface MatchDetail extends MatchSummary {
  matchday?: number | null;
  venue?: string | null;
  season_label?: string | null;
  lineup?: Record<string, TeamLineup> | null;
}

export interface Anomaly {
  type: "unknown_status" | "missing_reference" | "missing_lineup_name";
  detail: string;
}
