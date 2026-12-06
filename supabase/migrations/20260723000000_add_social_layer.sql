-- Couche sociale (phase 1) : visibilité des logs, identité publique
-- (profile_settings), relations de suivi (follows).
--
-- IMPORTANT : la policy SELECT de `logs` posée dans la migration précédente
-- limitait strictement la lecture à son auteur (aucune donnée d'un tiers
-- lisible, même pas un futur log "public"). Cette migration la REMPLACE —
-- ce n'est pas un ajout, c'est un changement de policy existante,
-- volontairement isolé et commenté ci-dessous.

-- ============ LOGS : visibilité par log ============

alter table logs
  add column visibility text not null default 'public'
    check (visibility in ('public', 'private'));

-- ============ PROFILE_SETTINGS ============
-- Clerk n'expose que l'utilisateur courant côté client (useUser()) : aucun
-- moyen de lire le nom/avatar d'un tiers sans notre propre table. Nom/avatar
-- restent publics même si profile_visibility = 'private' (décision produit) :
-- "privé" gate le contenu (les logs), jamais l'identité — sinon impossible de
-- retrouver/suivre quelqu'un ayant mis son profil en privé.

create table profile_settings (
  user_id text primary key,
  display_name text not null,
  avatar_url text,
  profile_visibility text not null default 'public'
    check (profile_visibility in ('public', 'private')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger set_updated_at before update on profile_settings
  for each row execute function set_updated_at();

alter table profile_settings enable row level security;

create policy "Lecture publique de l'identité" on profile_settings
  for select using (true);

create policy "Création de son propre profil" on profile_settings
  for insert with check (auth.jwt()->>'sub' = user_id);

create policy "Modification de son propre profil" on profile_settings
  for update using (auth.jwt()->>'sub' = user_id)
  with check (auth.jwt()->>'sub' = user_id);

-- Backfill : une ligne par user_id déjà présent dans logs, sans quoi ces
-- utilisateurs existants deviendraient invisibles partout dès ce déploiement
-- (la policy logs ci-dessous *fail closed* si la ligne profile_settings
-- n'existe pas). display_name restera "Utilisateur" tant que le client n'a
-- pas fait son premier upsert avec le vrai nom Clerk.
insert into profile_settings (user_id, display_name, profile_visibility)
select distinct user_id, 'Utilisateur', 'public'
from logs
on conflict (user_id) do nothing;

-- ============ FOLLOWS ============
-- Follow public simple façon Letterboxd/Twitter : pas de demande à valider.
-- Un profil privé masque son contenu (cf. policy logs), pas la relation de
-- suivi elle-même (qui suit qui n'est pas une donnée sensible).

create table follows (
  follower_id text not null,
  followed_id text not null,
  created_at timestamptz not null default now(),
  primary key (follower_id, followed_id),
  check (follower_id <> followed_id)
);

create index follows_followed_id_idx on follows (followed_id);

alter table follows enable row level security;

create policy "Lecture publique des relations de suivi" on follows
  for select using (true);

create policy "Suivre quelqu'un" on follows
  for insert with check (auth.jwt()->>'sub' = follower_id);

create policy "Ne plus suivre quelqu'un" on follows
  for delete using (auth.jwt()->>'sub' = follower_id);

-- ============ LOGS : remplacement de la policy SELECT ============
--
-- AVANT (posée dans 20260722030000_create_logs_table.sql) :
--   create policy "Lecture de ses propres logs" on logs
--     for select using (auth.jwt()->>'sub' = user_id);
--
-- APRÈS : toujours ses propres logs, quelle que soit leur visibilité ; pour
-- un log d'un tiers, il faut À LA FOIS le log en 'public' ET le profil de son
-- auteur en 'public' — un profil privé masque tout, un log marqué privé sur
-- un profil public reste masqué.

drop policy "Lecture de ses propres logs" on logs;

create policy "Lecture de ses logs, des logs publics de profils publics" on logs
  for select using (
    auth.jwt()->>'sub' = user_id
    or (
      visibility = 'public'
      and exists (
        select 1 from profile_settings ps
        where ps.user_id = logs.user_id and ps.profile_visibility = 'public'
      )
    )
  );
