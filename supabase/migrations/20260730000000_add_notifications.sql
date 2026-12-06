-- Notifications : nouvel abonné, like reçu sur un de ses logs.
-- Créées exclusivement par des triggers (security definer) sur follows et
-- log_likes — aucune policy insert pour les utilisateurs eux-mêmes, sinon
-- n'importe qui pourrait s'insérer de fausses notifications ("X a aimé ton
-- log") pour tromper un autre utilisateur. Le seul chemin d'écriture est
-- donc un vrai follow / un vrai like qui vient de se produire.

create table notifications (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  actor_id text not null,
  type text not null check (type in ('follow', 'like')),
  log_id uuid references logs(id) on delete cascade,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (user_id <> actor_id)
);

create index notifications_user_id_idx on notifications (user_id, created_at desc);

alter table notifications enable row level security;

create policy "Lecture de ses propres notifications" on notifications
  for select using (auth.jwt()->>'sub' = user_id);

create policy "Marquer ses notifications comme lues" on notifications
  for update using (auth.jwt()->>'sub' = user_id)
  with check (auth.jwt()->>'sub' = user_id);

-- ============ Trigger : nouvel abonné ============

create function notify_on_follow() returns trigger as $$
begin
  insert into notifications (user_id, actor_id, type)
  values (new.followed_id, new.follower_id, 'follow');
  return new;
end;
$$ language plpgsql security definer;

create trigger follows_notify after insert on follows
  for each row execute function notify_on_follow();

-- ============ Trigger : like reçu ============
-- Pas de notification si on aime son propre log (autorisé par ailleurs,
-- mais ne veut rien dire comme notification).

create function notify_on_like() returns trigger as $$
declare
  log_owner text;
begin
  select user_id into log_owner from logs where id = new.log_id;

  if log_owner is not null and log_owner <> new.user_id then
    insert into notifications (user_id, actor_id, type, log_id)
    values (log_owner, new.user_id, 'like', new.log_id);
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger log_likes_notify after insert on log_likes
  for each row execute function notify_on_like();
