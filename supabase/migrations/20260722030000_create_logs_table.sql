-- Table des logs personnels (note, MOTM, commentaire). Contrairement au
-- référentiel football, ce n'est PAS une donnée publique : RLS scope chaque
-- ligne à son auteur via l'identité Clerk transmise par l'intégration
-- Third-Party Auth de Supabase (auth.jwt()->>'sub' = id utilisateur Clerk).
-- Pas de table `users` séparée : le sub Clerk est stocké directement.

create table logs (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  match_id uuid not null references matches(id),
  rating smallint not null check (rating between 1 and 10),
  motm_player_id uuid references players(id),
  comment text,
  -- Pré-rempli avec la date du match côté front, mais éditable : un match
  -- peut être regardé en replay plusieurs jours après le coup d'envoi.
  watched_at date not null default current_date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, match_id)
);

create index logs_user_id_idx on logs (user_id);

create trigger set_updated_at before update on logs
  for each row execute function set_updated_at();

alter table logs enable row level security;

create policy "Lecture de ses propres logs" on logs
  for select using (auth.jwt()->>'sub' = user_id);

create policy "Création de ses propres logs" on logs
  for insert with check (auth.jwt()->>'sub' = user_id);

create policy "Modification de ses propres logs" on logs
  for update using (auth.jwt()->>'sub' = user_id)
  with check (auth.jwt()->>'sub' = user_id);

create policy "Suppression de ses propres logs" on logs
  for delete using (auth.jwt()->>'sub' = user_id);
