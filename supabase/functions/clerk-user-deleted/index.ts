import { Webhook } from "npm:svix";
import { supabaseAdmin } from "../_shared/supabaseAdmin.ts";

// Secret propre à cette fonction (pas dans _shared/env.ts) : ce module est
// importé au démarrage de chaque Edge Function du projet, un `required()`
// qui jette au chargement y ferait échouer sync-referentiel/
// send-notification-push tant que ce nouveau secret n'est pas encore réglé
// côté Supabase — indépendance volontaire.
function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Variable d'environnement manquante: ${name}`);
  return value;
}

// Déclenché par le webhook Clerk "user.deleted" — à enregistrer côté
// Dashboard Clerk (Webhooks → Add Endpoint → cette URL, événement
// user.deleted) avec CLERK_WEBHOOK_SIGNING_SECRET réglé côté Edge Function
// (le secret de signature affiché par Clerk à la création du endpoint).
//
// Clerk ne gère que le compte d'authentification : ce nettoyage supprime
// tout ce qui, côté Supabase, est rattaché à cet identifiant Clerk sans
// jamais de FK réelle (juste `user_id text`, cf. create_logs_table.sql) —
// Clerk supprimant son compte ne déclenche donc rien ici par défaut, d'où
// ce webhook. `logs`/`custom_logs`/`follows` doivent être vidés AVANT
// `profile_settings` : ces trois tables portent une contrainte FK vers
// profile_settings(user_id) (cf. fix_logs_profile_settings_fk,
// add_follows_profile_settings_fk, add_custom_logs_public_read) — un
// profile_settings encore référencé refuserait sa propre suppression.
//
// `reports` n'est volontairement PAS touché : conformément à la politique
// de confidentialité ("les signalements que tu as émis peuvent être
// conservés de façon anonymisée à des fins de modération"), la ligne
// reste en base pour l'historique de modération — elle n'expose déjà
// aucune identité (pas de policy SELECT pour les utilisateurs, pas de FK
// vers profile_settings), donc rien à raccrocher une fois le compte parti.

interface ClerkWebhookEvent {
  type: string;
  data: { id?: string };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405 });
  }

  const payload = await req.text();
  const headers = {
    "svix-id": req.headers.get("svix-id") ?? "",
    "svix-timestamp": req.headers.get("svix-timestamp") ?? "",
    "svix-signature": req.headers.get("svix-signature") ?? "",
  };

  let event: ClerkWebhookEvent;
  try {
    event = new Webhook(required("CLERK_WEBHOOK_SIGNING_SECRET")).verify(
      payload,
      headers,
    ) as unknown as ClerkWebhookEvent;
  } catch {
    return new Response(JSON.stringify({ ok: false, error: "Signature invalide" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }

  if (event.type !== "user.deleted") {
    // On ne s'abonne qu'à user.deleted côté Dashboard, mais un filtre
    // explicite ici évite une surprise si d'autres événements sont ajoutés
    // au même endpoint plus tard sans repasser par ce fichier.
    return new Response(JSON.stringify({ ok: true, skipped: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  const userId = event.data.id;
  if (!userId) {
    return new Response(JSON.stringify({ ok: false, error: "id manquant" }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }

  const cleanupResults = await Promise.all([
    supabaseAdmin.from("log_comments").delete().eq("user_id", userId),
    supabaseAdmin.from("custom_log_comments").delete().eq("user_id", userId),
    supabaseAdmin.from("log_likes").delete().eq("user_id", userId),
    supabaseAdmin.from("notifications").delete().eq("user_id", userId),
    supabaseAdmin.from("notifications").delete().eq("actor_id", userId),
    supabaseAdmin.from("push_subscriptions").delete().eq("user_id", userId),
    supabaseAdmin.from("patch_note_views").delete().eq("user_id", userId),
    supabaseAdmin.from("blocks").delete().eq("blocker_id", userId),
    supabaseAdmin.from("blocks").delete().eq("blocked_id", userId),
    supabaseAdmin.from("follows").delete().eq("follower_id", userId),
    supabaseAdmin.from("follows").delete().eq("followed_id", userId),
    supabaseAdmin.from("custom_logs").delete().eq("user_id", userId),
    supabaseAdmin.from("logs").delete().eq("user_id", userId),
  ]);

  const errors = cleanupResults.map((r) => r.error).filter((e) => e !== null);

  const profileDeletion = await supabaseAdmin
    .from("profile_settings")
    .delete()
    .eq("user_id", userId);
  if (profileDeletion.error) errors.push(profileDeletion.error);

  if (errors.length > 0) {
    console.error(
      "clerk-user-deleted: erreurs de nettoyage",
      errors.map((e) => e?.message),
    );
    return new Response(
      JSON.stringify({ ok: false, errors: errors.map((e) => e?.message) }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }

  return new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});
