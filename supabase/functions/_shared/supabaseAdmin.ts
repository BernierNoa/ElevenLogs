import { createClient } from "@supabase/supabase-js";
import { env } from "./env.ts";

// Client service_role : contourne RLS par construction, à n'utiliser que
// côté serveur (Edge Function), jamais exposé au front.
export const supabaseAdmin = createClient(env.supabaseUrl, env.serviceRoleKey, {
  auth: { persistSession: false },
});
