-- Signalement de bugs (bouton discret, cf. Footer) : distinct de `reports`
-- (qui signale un log/utilisateur pour modération) — ici l'utilisateur
-- signale un problème technique de l'app elle-même. Même pattern
-- insert-only + accès admin additif que `reports`.

create table bug_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id text not null,
  bug_type text not null
    check (bug_type in ('affichage', 'fonctionnalite', 'donnees', 'autre')),
  description text not null,
  page_url text,
  status text not null default 'new'
    check (status in ('new', 'reviewed', 'resolved')),
  created_at timestamptz not null default now()
);

create index bug_reports_status_idx on bug_reports (status);

alter table bug_reports enable row level security;

create policy "Signaler un bug" on bug_reports
  for insert with check (auth.jwt()->>'sub' = reporter_id);

create policy "Admin peut lire les signalements de bug" on bug_reports
  for select using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');

create policy "Admin peut traiter les signalements de bug" on bug_reports
  for update using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER')
  with check (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');
