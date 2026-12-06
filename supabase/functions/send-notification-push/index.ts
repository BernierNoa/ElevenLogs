import { createClient } from "npm:@supabase/supabase-js@2";
import { env } from "../_shared/env.ts";

type PushSubscriptionRow = {
  endpoint: string;
  p256dh: string;
  auth: string;
};

type NotificationRow = {
  id: string;
  user_id: string;
  actor_id: string;
  type: "follow" | "like";
  log_id: string | null;
  created_at: string;
  log?: {
    match?: {
      home_team?: { name: string } | null;
      away_team?: { name: string } | null;
    } | null;
  } | null;
};

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Variable d'environnement manquante: ${name}`);
  return value;
}

function base64UrlToArrayBuffer(base64url: string) {
  const padding = '='.repeat((4 - (base64url.length % 4)) % 4);
  const base64 = (base64url + padding).replace(/-/g, '+').replace(/_/g, '/');
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

// `web-push` est le plus simple côté edge function. Si l'environnement Supabase
// n'inclut pas déjà la lib, Deno l'installera via npm (at-run time).
// eslint-disable-next-line @typescript-eslint/no-explicit-any
import webpush from "npm:web-push";

// Décode le payload d'un JWT sans vérifier sa signature : la passerelle
// Supabase (verify_jwt=true, pas de surcharge dans config.toml) a déjà
// authentifié l'appelant avant d'invoquer la fonction — on lit juste la
// claim `role` pour s'assurer qu'il s'agit bien de l'appel interne attendu
// (déclenché par le trigger SQL avec la clé service_role), pas de n'importe
// quel utilisateur connecté ou de la clé anon (toutes deux acceptées par
// verify_jwt, qui ne vérifie que la signature, pas le rôle).
function decodeJwtRole(token: string): string | null {
  try {
    const payloadB64 = token.split('.')[1];
    const padded = payloadB64.replace(/-/g, '+').replace(/_/g, '/').padEnd(
      payloadB64.length + ((4 - (payloadB64.length % 4)) % 4),
      '=',
    );
    const payload = JSON.parse(atob(padded));
    return typeof payload?.role === 'string' ? payload.role : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  const authorization = req.headers.get('Authorization');
  const token = authorization?.startsWith('Bearer ') ? authorization.slice(7) : null;
  if (!token || decodeJwtRole(token) !== 'service_role') {
    // Cette fonction n'est censée être appelée que par le trigger SQL
    // notify_push_webpush_on_notification_insert (service_role) — un
    // utilisateur normal (JWT authenticated) ou la clé anon ne doit pas
    // pouvoir forcer l'envoi d'une notification pour un notificationId
    // arbitraire.
    return new Response(JSON.stringify({ ok: false, error: 'Forbidden' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const body = await req.json().catch(() => ({}));
  const notificationId: string | undefined = body?.notificationId;
  if (!notificationId) {
    return new Response(JSON.stringify({ ok: false, error: 'notificationId manquant' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const vapidPublicKey = required('VAPID_PUBLIC_KEY');
  const vapidPrivateKey = required('VAPID_PRIVATE_KEY');
  const vapidSubject = required('VAPID_SUBJECT');

  webpush.setVapidDetails(vapidSubject, vapidPublicKey, vapidPrivateKey);

  const supabaseAdmin = createClient(env.supabaseUrl, env.serviceRoleKey, {
    auth: { persistSession: false },
  });

  const { data: notification, error: notifErr } = await supabaseAdmin
    .from('notifications')
    .select(`id,user_id,actor_id,type,log_id,created_at,log:logs(match:matches(home_team:teams!home_team_id(name),away_team:teams!away_team_id(name)))`)
    .eq('id', notificationId)
    .single();

  if (notifErr) {
    return new Response(JSON.stringify({ ok: false, error: notifErr.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const actorProfileIds = [notification.actor_id];
  const { data: profiles } = actorProfileIds.length
    ? await supabaseAdmin
        .from('profile_settings')
        .select('user_id, display_name')
        .in('user_id', actorProfileIds)
    : { data: [] as any[] };

  const actorName = profiles?.find((p: any) => p.user_id === notification.actor_id)?.display_name ?? 'Utilisateur';

  const matchHome = (notification.log as any)?.match?.home_team?.name ?? null;
  const matchAway = (notification.log as any)?.match?.away_team?.name ?? null;
  const matchLabel = matchHome && matchAway ? `${matchHome} – ${matchAway}` : null;

  const title = notification.type === 'follow' ? `Nouveau follower` : `Nouveau like`;
  const bodyText = notification.type === 'follow'
    ? `${actorName} a commencé à te suivre`
    : `${actorName} a aimé ton log${matchLabel ? ` sur ${matchLabel}` : ''}`;

  const url = notification.type === 'follow' ? `/u/${notification.actor_id}` : '/journal';

  const { data: subscriptions, error: subsErr } = await supabaseAdmin
    .from('push_subscriptions')
    .select('endpoint,p256dh,auth')
    .eq('user_id', notification.user_id);

  if (subsErr) {
    return new Response(JSON.stringify({ ok: false, error: subsErr.message }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const payload = JSON.stringify({
    title,
    body: bodyText,
    url,
    tag: `notif-${notification.id}`,
  });

  const sendResults = await Promise.all(
    (subscriptions ?? []).map(async (s: PushSubscriptionRow) => {
      await webpush.sendNotification(
        {
          endpoint: s.endpoint,
          keys: { p256dh: s.p256dh, auth: s.auth },
        } as any,
        payload,
      );
    }),
  );

  return new Response(JSON.stringify({ ok: true, sent: (subscriptions ?? []).length, sendResults }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
