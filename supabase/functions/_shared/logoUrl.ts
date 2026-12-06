import { env } from "./env.ts";

// PronoGoat renvoie parfois des logo_url relatifs (ex. "/static/logos/teams/5354.png")
// plutôt que des URLs absolues — un <img src> côté front ne peut pas les
// résoudre (il n'a aucune raison de connaître le domaine PronoGoat). On les
// résout ici, une fois, contre l'API.
export function resolveLogoUrl(path: string | null | undefined): string | null {
  if (!path) return null;
  if (/^https?:\/\//.test(path)) return path;
  return new URL(path, env.pronogoatApiBase).toString();
}
