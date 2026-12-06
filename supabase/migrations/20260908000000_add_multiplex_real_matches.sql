-- Multiplex : les matchs sont désormais sélectionnés parmi le référentiel
-- (`matches`) plutôt que saisis à la main, et le multiplex peut avoir un MVP
-- réel (`players`). Purement additif — nullable des deux côtés — pour ne
-- rien casser côté "match personnalisé" (mode single), qui continue de
-- saisir name/kickoff_at librement et ne renseignera jamais match_id.

alter table custom_matches
  add column match_id uuid references matches(id) on delete set null;

create index custom_matches_match_id_idx on custom_matches (match_id);

alter table custom_logs
  add column motm_player_id uuid references players(id) on delete set null;
