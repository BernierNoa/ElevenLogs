-- Commentaires sur les avis : logs standards et matchs personnalisés/multiplex.
-- Même schéma dupliqué que log_likes / custom_logs (deux tables séparées
-- plutôt qu'un schéma polymorphe) : log_comments référence logs(id),
-- custom_log_comments référence custom_logs(id), chacune avec sa propre
-- cascade delete et ses propres policies — cf. le commentaire dans
-- ActivityFeedCustomLogItem.tsx sur pourquoi log_likes ne couvre pas déjà
-- les custom_logs.

-- ============ LOG_COMMENTS ============

create table log_comments (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  log_id uuid not null references logs(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);

create index log_comments_log_id_idx on log_comments (log_id, created_at);

-- FK vers profile_settings pour l'embed PostgREST (avatar/display_name de
-- l'auteur dans la modale de commentaires) — même correctif que pour
-- custom_logs (20260810160000). Pas de backfill nécessaire ici : la table
-- est neuve, aucune ligne existante à rattraper.
alter table log_comments
  add constraint log_comments_user_id_profile_settings_fkey
  foreign key (user_id) references profile_settings(user_id);

alter table log_comments enable row level security;

-- Lecture/écriture alignées sur la policy SELECT de `logs` (son propre log,
-- ou un log public d'un profil public non bloqué) — mêmes conditions
-- copiées trois fois (select/insert) faute de vue partagée, comme pour
-- log_likes.

create policy "Lecture des commentaires des logs visibles" on log_comments
  for select using (
    exists (
      select 1 from logs l
      where l.id = log_comments.log_id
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

create policy "Commenter un log visible" on log_comments
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from logs l
      where l.id = log_comments.log_id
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

-- Suppression : l'auteur du commentaire, ou l'auteur de l'avis commenté
-- (modération locale sous son propre avis) — décision produit, contrairement
-- à log_likes où seul l'auteur du like peut le retirer.
create policy "Supprimer son commentaire ou modérer son avis" on log_comments
  for delete using (
    auth.jwt()->>'sub' = user_id
    or auth.jwt()->>'sub' = (select l.user_id from logs l where l.id = log_comments.log_id)
  );

-- ============ CUSTOM_LOG_COMMENTS ============

create table custom_log_comments (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  custom_log_id uuid not null references custom_logs(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);

create index custom_log_comments_custom_log_id_idx on custom_log_comments (custom_log_id, created_at);

alter table custom_log_comments
  add constraint custom_log_comments_user_id_profile_settings_fkey
  foreign key (user_id) references profile_settings(user_id);

alter table custom_log_comments enable row level security;

-- Mêmes conditions de visibilité que la policy SELECT de custom_logs posée
-- dans 20260810160000 (pas de colonne `visibility` par revue ici).

create policy "Lecture des commentaires des custom logs visibles" on custom_log_comments
  for select using (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_comments.custom_log_id
      and (
        auth.jwt()->>'sub' = cl.user_id
        or (
          exists (
            select 1 from profile_settings ps
            where ps.user_id = cl.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(cl.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

create policy "Commenter un custom log visible" on custom_log_comments
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_comments.custom_log_id
      and (
        auth.jwt()->>'sub' = cl.user_id
        or (
          exists (
            select 1 from profile_settings ps
            where ps.user_id = cl.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(cl.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

create policy "Supprimer son commentaire ou modérer son custom log" on custom_log_comments
  for delete using (
    auth.jwt()->>'sub' = user_id
    or auth.jwt()->>'sub' = (
      select cl.user_id from custom_logs cl where cl.id = custom_log_comments.custom_log_id
    )
  );
