-- Correctif : le fil d'activité, la découverte et les profils publics
-- (phase 2) font un embed PostgREST `profile:profile_settings(...)` sur
-- `logs`. PostgREST ne résout cet embed qu'à partir d'une vraie contrainte
-- de clé étrangère — la migration de la phase 1 créait `profile_settings`
-- et le backfill associé, mais oubliait cette contrainte. En son absence,
-- toute requête utilisant cet embed échoue avec PGRST200 ("no relationship
-- found"), ce qui casse silencieusement Activité/Découverte/Profil public
-- en prod (confirmé en rejouant la requête exacte du front contre l'API).

-- Backfill de sécurité : si des logs ont été créés par des utilisateurs
-- entre le backfill de la phase 1 et maintenant, la contrainte ci-dessous
-- échouerait sans ce filet (idempotent, comme le backfill original).
insert into profile_settings (user_id, display_name, profile_visibility)
select distinct user_id, 'Utilisateur', 'public'
from logs
on conflict (user_id) do nothing;

alter table logs
  add constraint logs_user_id_profile_settings_fkey
  foreign key (user_id) references profile_settings(user_id);
