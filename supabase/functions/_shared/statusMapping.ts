export type MatchStatus = "scheduled" | "live" | "finished" | "postponed";

// "scheduled" et "live" sont confirmés par la doc de /matches/upcoming ; "finished"
// est déduit du nom de route /matches/finished. "postponed" n'apparaît nulle part
// dans l'OpenAPI PronoGoat — volontairement absent tant qu'on ne l'a pas observé
// réellement : un statut non listé ici doit être traité comme une anomalie, jamais
// deviné.
const STATUS_MAP: Record<string, MatchStatus> = {
  scheduled: "scheduled",
  live: "live",
  finished: "finished",
};

export class UnknownStatusError extends Error {
  constructor(public readonly rawStatus: string) {
    super(`Statut PronoGoat inconnu : "${rawStatus}"`);
  }
}

export function mapApiStatus(raw: string): MatchStatus {
  const mapped = STATUS_MAP[raw];
  if (!mapped) {
    throw new UnknownStatusError(raw);
  }
  return mapped;
}
