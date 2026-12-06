-- Suivi (phase 2, complément) : recherche de comptes + compteurs/listes
-- abonnés-abonnements. Comme pour `logs` (cf. 20260725000000), embed
-- PostgREST `profile_settings` sur `follows` (pour afficher qui suit qui
-- avec nom/avatar) exige de vraies clés étrangères — absentes jusqu'ici.
-- Deux FKs sur la même paire de tables (follower_id ET followed_id vers
-- profile_settings) : PostgREST les distingue par nom de colonne dans
-- l'embed (`profile_settings!follower_id`), même pattern déjà utilisé pour
-- matches->teams (home_team_id/away_team_id) dans le référentiel football.

-- Backfill de sécurité, comme pour la fix précédente : couvre tout
-- follower_id/followed_id qui existerait sans ligne profile_settings.
insert into profile_settings (user_id, display_name, profile_visibility)
select distinct follower_id, 'Utilisateur', 'public' from follows
on conflict (user_id) do nothing;

insert into profile_settings (user_id, display_name, profile_visibility)
select distinct followed_id, 'Utilisateur', 'public' from follows
on conflict (user_id) do nothing;

alter table follows
  add constraint follows_follower_id_profile_settings_fkey
  foreign key (follower_id) references profile_settings(user_id);

alter table follows
  add constraint follows_followed_id_profile_settings_fkey
  foreign key (followed_id) references profile_settings(user_id);
