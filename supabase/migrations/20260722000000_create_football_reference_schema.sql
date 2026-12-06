-- Référentiel football (compétitions, équipes, matchs, joueurs, compos)
-- Alimenté exclusivement par l'Edge Function sync-referentiel (clé service_role).
-- Lecture publique via RLS ; aucune écriture n'est autorisée hors service_role.

create extension if not exists pgcrypto;

create type match_status as enum ('scheduled', 'live', 'finished', 'postponed');

create function set_updated_at() returns trigger as $$
begin
  new.updated_at = now();
  return new;
end;
$$ language plpgsql;

-- ============ COMPETITIONS ============

create table competitions (
  id uuid primary key default gen_random_uuid(),
  provider_id text not null unique,
  name text not null,
  country text,
  type text,
  logo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger set_updated_at before update on competitions
  for each row execute function set_updated_at();

alter table competitions enable row level security;

create policy "Lecture publique" on competitions
  for select using (true);

-- ============ TEAMS ============

create table teams (
  id uuid primary key default gen_random_uuid(),
  provider_id text not null unique,
  name text not null,
  short_name text,
  -- Pas de champ équivalent côté API : reste NULL à la synchro, un fallback
  -- d'affichage pourra être dérivé côté front à partir de name/short_name.
  code text,
  logo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger set_updated_at before update on teams
  for each row execute function set_updated_at();

alter table teams enable row level security;

create policy "Lecture publique" on teams
  for select using (true);

-- ============ MATCHES ============

create table matches (
  id uuid primary key default gen_random_uuid(),
  provider_id text not null unique,
  competition_id uuid not null references competitions(id),
  home_team_id uuid not null references teams(id),
  away_team_id uuid not null references teams(id),
  kickoff_at timestamptz not null,
  status match_status not null,
  home_score int,
  away_score int,
  season text,
  venue text,
  matchday int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index matches_competition_id_idx on matches (competition_id);
create index matches_kickoff_at_idx on matches (kickoff_at);

create trigger set_updated_at before update on matches
  for each row execute function set_updated_at();

alter table matches enable row level security;

create policy "Lecture publique" on matches
  for select using (true);

-- ============ PLAYERS ============
-- Créés à la volée depuis le payload de compo (provider_id, full_name, position),
-- jamais depuis un endpoint d'effectif — cf. /teams/{id}/players qui n'est pas fiable
-- pour l'identité factuelle des joueurs (fenêtre de 12 mois, pas la feuille de match réelle).

create table players (
  id uuid primary key default gen_random_uuid(),
  provider_id text not null unique,
  full_name text not null,
  position text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create trigger set_updated_at before update on players
  for each row execute function set_updated_at();

alter table players enable row level security;

create policy "Lecture publique" on players
  for select using (true);

-- ============ LINEUPS ============

create table lineups (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references matches(id),
  team_id uuid not null references teams(id),
  player_id uuid not null references players(id),
  -- Tant que la source de compo officielle n'est pas branchée (cf. syncLineup.ts),
  -- TOUS les joueurs du lineup PronoGoat sont insérés en is_starter = true : ce
  -- lineup ne distingue pas titulaires et remplaçants, donc la colonne ne reflète
  -- pas encore une vraie feuille de match.
  is_starter boolean not null default true,
  minutes smallint,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (match_id, player_id)
);

create index lineups_match_id_idx on lineups (match_id);

create trigger set_updated_at before update on lineups
  for each row execute function set_updated_at();

alter table lineups enable row level security;

create policy "Lecture publique" on lineups
  for select using (true);
