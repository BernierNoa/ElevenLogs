-- Couche sociale (phase 5, garde-fous) : blocages, rate-limit sur les
-- follows, signalements.
--
-- IMPORTANT : cette migration REMPLACE deux policies posées en phase 1
-- (follows.insert et logs.select) pour y injecter la vérification de
-- blocage. Diffs isolés et commentés ci-dessous, comme pour la phase 1.

-- ============ BLOCKS ============
-- Un blocage n'est visible que par celui qui bloque (comme la plupart des
-- réseaux sociaux : la personne bloquée ne doit pas savoir qu'elle l'est).

create table blocks (
  blocker_id text not null,
  blocked_id text not null,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create index blocks_blocked_id_idx on blocks (blocked_id);

alter table blocks enable row level security;

create policy "Lecture de ses propres blocages" on blocks
  for select using (auth.jwt()->>'sub' = blocker_id);

create policy "Bloquer quelqu'un" on blocks
  for insert with check (auth.jwt()->>'sub' = blocker_id);

create policy "Débloquer quelqu'un" on blocks
  for delete using (auth.jwt()->>'sub' = blocker_id);

-- Un blocage coupe aussi toute relation de suivi existante entre les deux
-- (dans les deux sens) : bloquer quelqu'un qu'on suit encore, ou qui nous
-- suit encore, laisserait une relation incohérente.
create function remove_follows_on_block() returns trigger as $$
begin
  delete from follows
  where (follower_id = new.blocker_id and followed_id = new.blocked_id)
     or (follower_id = new.blocked_id and followed_id = new.blocker_id);
  return new;
end;
$$ language plpgsql security definer;

create trigger blocks_remove_follows after insert on blocks
  for each row execute function remove_follows_on_block();

-- La policy SELECT de `blocks` ne montre un blocage qu'à son auteur (cf.
-- ci-dessus) : une sous-requête directe sur `blocks` depuis une AUTRE policy
-- (follows, logs) serait donc évaluée sous l'identité du lecteur courant et
-- resterait aveugle dès qu'il est le bloqué plutôt que le bloqueur — un
-- utilisateur bloqué pourrait alors re-suivre/relire son bloqueur, RLS se
-- masquant lui-même sans erreur ni avertissement. D'où cette fonction
-- SECURITY DEFINER : elle s'exécute avec les privilèges de son propriétaire
-- (qui n'est pas soumis à RLS sur `blocks`), et sert de seul point d'accès
-- utilisé par les autres policies pour tester un blocage, dans les deux sens.
create function is_blocked(a text, b text) returns boolean as $$
  select exists (
    select 1 from blocks
    where (blocker_id = a and blocked_id = b)
       or (blocker_id = b and blocked_id = a)
  );
$$ language sql security definer stable;

-- ============ FOLLOWS : remplacement de la policy INSERT ============
--
-- AVANT (posée dans 20260723000000_add_social_layer.sql) :
--   create policy "Suivre quelqu'un" on follows
--     for insert with check (auth.jwt()->>'sub' = follower_id);
--
-- APRÈS : même vérification, plus un refus si un blocage existe entre les
-- deux comptes (dans un sens ou l'autre) — la personne bloquée ne doit pas
-- pouvoir suivre son bloqueur, et bloquer quelqu'un qu'on suit doit
-- empêcher de le re-suivre immédiatement après.

drop policy "Suivre quelqu'un" on follows;

create policy "Suivre quelqu'un" on follows
  for insert with check (
    auth.jwt()->>'sub' = follower_id
    and not is_blocked(follower_id, followed_id)
  );

-- ============ FOLLOWS : rate-limit ============
-- Empêche un script de suivre en masse (spam-follow) : au-delà de 20 suivis
-- dans la dernière minute pour un même follower_id, l'insert est refusé.
-- Compte volontairement large pour ne jamais gêner un usage humain normal
-- (parcourir une liste de découverte et suivre plusieurs comptes d'affilée).

create function check_follow_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from follows
  where follower_id = new.follower_id
    and created_at > now() - interval '1 minute';

  if recent_count >= 20 then
    raise exception 'Trop de suivis en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql;

create trigger follows_rate_limit before insert on follows
  for each row execute function check_follow_rate_limit();

-- ============ LOGS : remplacement (à nouveau) de la policy SELECT ============
--
-- AVANT (posée dans 20260723000000_add_social_layer.sql) :
--   create policy "Lecture de ses logs, des logs publics de profils publics" on logs
--     for select using (
--       auth.jwt()->>'sub' = user_id
--       or (
--         visibility = 'public'
--         and exists (
--           select 1 from profile_settings ps
--           where ps.user_id = logs.user_id and ps.profile_visibility = 'public'
--         )
--       )
--     );
--
-- APRÈS : même logique, plus un refus si un blocage existe entre l'auteur
-- du log et le lecteur courant, dans un sens ou l'autre (symétrique, comme
-- l'essentiel des réseaux sociaux : un blocage rend les deux comptes
-- mutuellement invisibles l'un pour l'autre, même si seul le bloqueur sait
-- que le blocage existe).

drop policy "Lecture de ses logs, des logs publics de profils publics" on logs;

create policy "Lecture des logs autorisés, hors blocage" on logs
  for select using (
    auth.jwt()->>'sub' = user_id
    or (
      visibility = 'public'
      and exists (
        select 1 from profile_settings ps
        where ps.user_id = logs.user_id and ps.profile_visibility = 'public'
      )
      and not is_blocked(logs.user_id, auth.jwt()->>'sub')
    )
  );

-- ============ REPORTS ============
-- Insert-only : aucune policy select/update/delete, donc ni le rapporteur
-- ni personne d'autre ne peut lire/modifier un signalement via le client.
-- Modération manuelle uniquement (accès via service_role côté back-office),
-- volontairement aucun traitement automatisé.

create table reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id text not null,
  log_id uuid not null references logs(id) on delete cascade,
  reason text not null,
  status text not null default 'pending'
    check (status in ('pending', 'reviewed', 'dismissed')),
  created_at timestamptz not null default now()
);

create index reports_log_id_idx on reports (log_id);

alter table reports enable row level security;

create policy "Signaler un log" on reports
  for insert with check (auth.jwt()->>'sub' = reporter_id);
