-- Web Push notifications (iOS compatible via Safari PWA)
--
-- Objectif : à chaque INSERT dans `notifications`, déclencher un appel
-- Supabase Edge Function qui envoie une notification Web Push aux
-- abonnés correspondants.

create table if not exists push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, endpoint)
);

create index if not exists push_subscriptions_user_id_idx
  on push_subscriptions (user_id, created_at desc);

alter table push_subscriptions enable row level security;

create policy "Lecture de ses subscriptions" on push_subscriptions
  for select using (auth.jwt()->>'sub' = user_id);

create policy "Insertion/MàJ de ses subscriptions" on push_subscriptions
  for insert
  with check (auth.jwt()->>'sub' = user_id);

create policy "MàJ de ses subscriptions" on push_subscriptions
  for update using (auth.jwt()->>'sub' = user_id)
  with check (auth.jwt()->>'sub' = user_id);

-- Trigger : push envoyé pour chaque nouvelle ligne notifications
-- (follow/like)

create extension if not exists pg_net;

create or replace function notify_push_webpush_on_notification_insert()
returns trigger as $$
begin
  -- Best effort : si la fonction échoue, on ne bloque pas l'insert.
  perform net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/send-notification-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')
    ),
    body := jsonb_build_object('notificationId', new.id)
  );

  return new;
exception
  when others then
    return new;
end;
$$ language plpgsql security definer;

drop trigger if exists notifications_webpush_trigger on notifications;
create trigger notifications_webpush_trigger
  after insert on notifications
  for each row
  execute function notify_push_webpush_on_notification_insert();
