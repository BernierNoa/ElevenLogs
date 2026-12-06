-- Modération admin (page /admin) : suspension temporaire, ban définitif,
-- et policy UPDATE pour que l'admin puisse traiter les signalements.
--
-- banned_at/suspended_until plutôt qu'un enum "status" : une suspension
-- expire d'elle-même à la date prévue (is_banned() le recalcule à chaque
-- évaluation), pas besoin d'un cron pour la "désactiver" — un ban, lui, est
-- permanent (banned_at posé une fois, jamais réévalué dans le temps).
--
-- Toutes les instructions ci-dessous sont volontairement rejouables (if not
-- exists / or replace / drop ... if exists avant chaque create) : un premier
-- push a échoué à mi-parcours ("is_banned" already exists), ce fichier doit
-- pouvoir être relancé tel quel sans se soucier de ce qui est déjà en place.

alter table profile_settings
  add column if not exists banned_at timestamptz,
  add column if not exists suspended_until timestamptz;

-- SECURITY DEFINER, même raison que is_blocked() (20260724000000) : utilisée
-- depuis les policies insert de logs/custom_logs ci-dessous, qui s'exécutent
-- sous l'identité de l'auteur du log, pas de l'admin — la fonction doit
-- pouvoir lire profile_settings indépendamment de RLS pour être fiable.
--
-- drop d'abord plutôt que "or replace" : une version antérieure existe déjà
-- en base avec un nom de paramètre différent, et Postgres refuse de changer
-- le nom d'un paramètre via CREATE OR REPLACE (42P13). CASCADE au cas où
-- cette version antérieure a déjà des policies qui en dépendent — elles sont
-- de toute façon recréées plus bas dans ce même fichier.
drop function if exists is_banned(text) cascade;

create function is_banned(uid text) returns boolean as $$
  select exists (
    select 1 from profile_settings
    where user_id = uid
      and (banned_at is not null or suspended_until > now())
  );
$$ language sql security definer stable;

-- ============ PROFILE_SETTINGS : modération admin ============
-- Policy additive distincte de "Modification de son propre profil" (posée
-- en phase 1 sociale) : l'admin peut mettre à jour N'IMPORTE QUEL profil
-- (ban/suspension/forcer en privé), les autres comptes restent limités au
-- leur par la policy existante, inchangée.

drop policy if exists "Admin peut modérer les profils" on profile_settings;

create policy "Admin peut modérer les profils" on profile_settings
  for update using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER')
  with check (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');

-- ============ REPORTS : résolution admin ============
-- `reports` était volontairement sans aucune policy UPDATE (modération
-- manuelle hors client à l'origine) — l'admin peut désormais faire évoluer
-- `status` (pending → reviewed/dismissed) depuis la page /admin.

drop policy if exists "Admin peut modérer les signalements" on reports;

create policy "Admin peut modérer les signalements" on reports
  for update using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER')
  with check (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');

-- ============ LOGS / CUSTOM_LOGS : blocage à l'écriture si banni ============
-- Remplace les policies insert existantes pour y ajouter le refus si banni
-- ou suspendu — un banni/suspendu garde son historique et peut toujours lire
-- ce qu'il pouvait déjà lire, mais ne peut plus créer de nouveau contenu.
-- Périmètre volontairement limité aux deux actions de logging (le cœur du
-- produit) ; commentaires/likes/follows ne sont pas gatés ici, extensible
-- plus tard avec le même helper si besoin.
--
-- AVANT (20260722030000_create_logs_table.sql) :
--   create policy "Création de ses propres logs" on logs
--     for insert with check (auth.jwt()->>'sub' = user_id);

drop policy if exists "Création de ses propres logs" on logs;

create policy "Création de ses propres logs" on logs
  for insert with check (auth.jwt()->>'sub' = user_id and not is_banned(user_id));

-- AVANT (20260731000000_add_custom_logs.sql) :
--   create policy "Création de ses propres custom logs" on custom_logs
--     for insert with check (auth.jwt()->>'sub' = user_id);

drop policy if exists "Création de ses propres custom logs" on custom_logs;

create policy "Création de ses propres custom logs" on custom_logs
  for insert with check (auth.jwt()->>'sub' = user_id and not is_banned(user_id));
