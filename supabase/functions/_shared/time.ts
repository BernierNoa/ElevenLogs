const HAS_OFFSET = /(Z|[+-]\d{2}:?\d{2})$/;

// L'OpenAPI PronoGoat déclare `kickoff_at` en `date-time` sans garantir la
// présence d'un offset dans la valeur réelle. Sans offset, l'interprétation de
// `Date` dépend du runtime : on force explicitement l'UTC plutôt que de s'y fier.
export function toUtcIso(raw: string): string {
  const withOffset = HAS_OFFSET.test(raw) ? raw : `${raw}Z`;
  const parsed = new Date(withOffset);
  if (Number.isNaN(parsed.getTime())) {
    throw new Error(`kickoff_at illisible : "${raw}"`);
  }
  return parsed.toISOString();
}
