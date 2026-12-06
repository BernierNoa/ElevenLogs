-- Mentions "j'aime" sur les logs (fil d'activité, page Découverte).
-- log_id en cascade : un like n'a plus de sens si le log est supprimé.

create table log_likes (
  user_id text not null,
  log_id uuid not null references logs(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, log_id)
);

create index log_likes_log_id_idx on log_likes (log_id);

alter table log_likes enable row level security;

-- Lecture et écriture restreintes aux logs visibles par l'utilisateur
-- courant — même logique exacte que la policy SELECT de `logs` (son propre
-- log, ou un log public d'un profil public non bloqué) — pour ne jamais
-- laisser deviner l'existence ni le nombre de likes d'un log privé via
-- cette table, même indirectement.

create policy "Lecture des likes des logs visibles" on log_likes
  for select using (
    exists (
      select 1 from logs l
      where l.id = log_likes.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

create policy "Aimer un log visible" on log_likes
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from logs l
      where l.id = log_likes.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

create policy "Retirer son like" on log_likes
  for delete using (auth.jwt()->>'sub' = user_id);
