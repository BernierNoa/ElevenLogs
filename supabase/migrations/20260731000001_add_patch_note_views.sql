-- Patch notes : suivi de quelles versions un utilisateur a déjà vues, pour
-- afficher la modale "Patch Note" une seule fois par compte (et pas par
-- appareil, contrairement à AddToHomeScreenPrompt qui utilise localStorage).
-- Une ligne par (utilisateur, version) vue : conçu pour être réutilisé par
-- toutes les prochaines patch notes sans nouvelle migration ni changement
-- de schéma.

create table patch_note_views (
  user_id text not null,
  version text not null,
  seen_at timestamptz not null default now(),
  primary key (user_id, version)
);

alter table patch_note_views enable row level security;

create policy "Lecture de ses propres vues de patch note" on patch_note_views
  for select using (auth.jwt()->>'sub' = user_id);

create policy "Marquer une patch note comme vue" on patch_note_views
  for insert with check (auth.jwt()->>'sub' = user_id);
