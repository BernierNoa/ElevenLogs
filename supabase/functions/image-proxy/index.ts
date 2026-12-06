// Proxy d'image en lecture seule, pour un seul usage : contourner l'absence
// totale de CORS de PronoGoat (vérifié en direct — aucun en-tête
// access-control-allow-origin, quelle que soit l'Origin envoyée) qui
// empêchait html-to-image d'intégrer les blasons/logos dans les stories
// exportées (son fetch interne pour convertir l'image en data URI échouait
// silencieusement, cf. commentaire historique dans ShareCard.tsx).
//
// Allowlist stricte de host plutôt qu'un proxy ouvert : ce endpoint est
// public et non authentifié par construction (appelé via un simple
// `<img src>`, qui ne peut pas porter de jeton), donc n'importe qui peut
// l'appeler avec l'URL de son choix — sans cette restriction, ce serait un
// proxy SSRF vers n'importe quelle adresse.

// Allowlist : on accepte uniquement les ressources provenant de domaines
// PronoGoat (évite SSRF), mais sans être trop strict sur le sous-domaine :
// selon les endpoints, les logos peuvent être servis depuis api.
// pronogoat.fr, assets.pronogoat.fr, cdn.pronogoat.fr, static.pronogoat.fr, etc.
// Important : cette fonction doit être appelable sans JWT depuis
// l'application (html-to-image ne peut pas ajouter d'en-têtes auth).
// On désactive donc la vérification JWT côté passerelle Supabase.
export const config = { verify_jwt: false };

const PRONOGOAT_DOMAIN_SUFFIX = ".pronogoat.fr";

function isAllowedHostname(hostname: string): boolean {
  return (
    hostname === "pronogoat.fr" ||
    hostname.endsWith(PRONOGOAT_DOMAIN_SUFFIX)
  );
}

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  // "authorization" indispensable : le client précharge les logos avec un
  // header Authorization (pour les convertir en data URL avant capture),
  // même si cette fonction elle-même ne le lit jamais (verify_jwt=false) —
  // sans "authorization" ici, le préflight CORS rejette la requête avant
  // qu'elle n'atteigne la fonction, quel que soit le contenu du token.
  "Access-Control-Allow-Headers": "authorization, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: CORS_HEADERS });
  }

  const target = new URL(req.url).searchParams.get("url");
  if (!target) {
    return new Response("Missing url", { status: 400, headers: CORS_HEADERS });
  }

  let parsed: URL;
  try {
    parsed = new URL(target);
  } catch {
    return new Response("Invalid url", { status: 400, headers: CORS_HEADERS });
  }

  if (parsed.protocol !== "https:" || !isAllowedHostname(parsed.hostname)) {
    return new Response("Host not allowed", { status: 403, headers: CORS_HEADERS });
  }

  let upstream: Response;
  try {
    upstream = await fetch(parsed.toString());
  } catch {
    return new Response("Upstream fetch failed", { status: 502, headers: CORS_HEADERS });
  }

  if (!upstream.ok || !upstream.body) {
    return new Response("Upstream error", { status: 502, headers: CORS_HEADERS });
  }

  return new Response(upstream.body, {
    status: 200,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": upstream.headers.get("content-type") ?? "image/png",
      // Les logos PronoGoat ne changent quasiment jamais une fois publiés —
      // cache long côté navigateur ET CDN pour éviter de re-solliciter
      // PronoGoat à chaque story générée.
      "Cache-Control": "public, max-age=604800, immutable",
    },
  });
});
