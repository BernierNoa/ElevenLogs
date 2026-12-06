import { createClient } from "npm:@supabase/supabase-js@2";
import { env } from "../_shared/env.ts";

// eslint-disable-next-line @typescript-eslint/no-explicit-any
import webpush from "npm:web-push";

type PushSubscriptionLike = {
  endpoint: string;
  keys: { p256dh: string; auth: string };
};

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Variable d'environnement manquante: ${name}`);
  return value;
}

Deno.serve(async (req) => {
  // '*' n'était pas nécessaire : ce endpoint n'est jamais appelé que depuis
  // le site lui-même (jamais en cross-origin légitime depuis un autre
  // domaine) — le restreindre ne change rien à l'usage normal, seulement au
  // risque si un jour un jeton se retrouve accessible à un script tiers.
  const corsHeaders = {
    'Access-Control-Allow-Origin': 'https://elevenlogs.app',
    'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Content-Type': 'application/json',
  };

  // iOS/Safari fait souvent un preflight OPTIONS quand tu envoies un header Authorization.
  if (req.method === 'OPTIONS') {
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: corsHeaders,
    });
  }

  const body = await req.json().catch(() => ({}));
  const subscription: PushSubscriptionLike | undefined = body?.subscription;
  if (!subscription?.endpoint || !subscription?.keys?.p256dh || !subscription?.keys?.auth) {
    return new Response(JSON.stringify({ ok: false, error: 'subscription invalide' }), {
      status: 400,
      headers: corsHeaders,
    });
  }

  // Auth : on lit le token Bearer pour déterminer le user_id côté DB (RLS).
  const authorization = req.headers.get('Authorization') ?? '';
  let accessToken: string | null = null;
  if (authorization.startsWith('Bearer ')) {
    accessToken = authorization.slice(7);
  } else if (authorization.startsWith('*** ')) {
    // Tenir compte du format utilisé côté client dans ce repo (*** <token>)
    // — on le rend compatible.
    accessToken = authorization.slice(4);
  }

  if (!accessToken) {
    return new Response(JSON.stringify({ ok: false, error: 'Missing access token' }), {
      status: 401,
      headers: corsHeaders,
    });
  }

  const supabaseAdmin = createClient(env.supabaseUrl, env.serviceRoleKey, {
    auth: { persistSession: false },
  });

  // On valide l'utilisateur en utilisant le token fourni.
  const supabaseAuthed = createClient(env.supabaseUrl, env.serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  // Astuce: avec service_role_key, auth.getUser n'est pas toujours pertinent.
  // On se contente donc de lire le user id via un appel RLS (notifications utilise auth.jwt()->>'sub').
  // Si ça échoue, on renvoie 401.
  // eslint-disable-next-line @typescript-eslint/no-explicit-any
  const { data: userData, error: userErr } = await supabaseAuthed.auth.getUser(accessToken as any);
  if (userErr) {
    return new Response(JSON.stringify({ ok: false, error: userErr.message }), {
      status: 401,
      headers: corsHeaders,
    });
  }

  const userId = (userData as any)?.user?.id;
  if (!userId) {
    return new Response(JSON.stringify({ ok: false, error: 'user id introuvable' }), {
      status: 401,
      headers: corsHeaders,
    });
  }

  const upsert = await supabaseAdmin
    .from('push_subscriptions')
    .upsert(
      {
        user_id: userId,
        endpoint: subscription.endpoint,
        p256dh: subscription.keys.p256dh,
        auth: subscription.keys.auth,
      },
      {
        onConflict: 'user_id,endpoint',
      },
    );

  if (upsert.error) {
    return new Response(JSON.stringify({ ok: false, error: upsert.error.message }), {
      status: 500,
      headers: corsHeaders,
    });
  }

  return new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: corsHeaders,
  });
});
