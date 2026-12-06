-- Matchs personnalisés (hors référentiel PronoGoat) et multiplex : une revue
-- (`custom_logs`, une note/commentaire) peut regrouper 1 match nommé
-- librement (cas "match personnalisé") ou plusieurs (cas "multiplex").
-- Tables entièrement séparées de logs/matches : aucun impact sur le flux de
-- notation existant, ni sur les jointures feed/stats qui reposent sur
-- matches(id) réel.

create table custom_logs (
  id uuid primary key default gen_random_uuid(),
  user_id text not null,
  rating smallint not null check (rating between 1 and 10),
  comment text,
  watched_at date not null default current_date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index custom_logs_user_id_idx on custom_logs (user_id);

create trigger set_updated_at before update on custom_logs
  for each row execute function set_updated_at();

alter table custom_logs enable row level security;

create policy "Lecture de ses propres custom logs" on custom_logs
  for select using (auth.jwt()->>'sub' = user_id);

create policy "Création de ses propres custom logs" on custom_logs
  for insert with check (auth.jwt()->>'sub' = user_id);

create policy "Modification de ses propres custom logs" on custom_logs
  for update using (auth.jwt()->>'sub' = user_id)
  with check (auth.jwt()->>'sub' = user_id);

create policy "Suppression de ses propres custom logs" on custom_logs
  for delete using (auth.jwt()->>'sub' = user_id);

-- Les matchs d'une revue : `position` fixe l'ordre d'affichage (l'ordre de
-- saisie dans le multiplex), pas de FK vers `matches` puisque ce sont des
-- matchs hors référentiel, identifiés par un nom libre.
create table custom_matches (
  id uuid primary key default gen_random_uuid(),
  custom_log_id uuid not null references custom_logs(id) on delete cascade,
  name text not null check (char_length(trim(name)) > 0),
  kickoff_at timestamptz,
  position smallint not null default 0,
  created_at timestamptz not null default now()
);

create index custom_matches_custom_log_id_idx on custom_matches (custom_log_id);

alter table custom_matches enable row level security;

-- Pas de user_id dénormalisé ici : la propriété se vérifie via la revue
-- parente, seule source de vérité.
create policy "Lecture de ses propres custom matches" on custom_matches
  for select using (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_id and cl.user_id = auth.jwt()->>'sub'
    )
  );

create policy "Création de ses propres custom matches" on custom_matches
  for insert with check (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_id and cl.user_id = auth.jwt()->>'sub'
    )
  );

create policy "Suppression de ses propres custom matches" on custom_matches
  for delete using (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_id and cl.user_id = auth.jwt()->>'sub'
    )
  );
