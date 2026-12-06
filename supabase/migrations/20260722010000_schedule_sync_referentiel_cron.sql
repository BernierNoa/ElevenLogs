-- Planification de la synchro sync-referentiel via Supabase Cron (pg_cron + pg_net).
--
-- Prérequis manuel, à faire UNE FOIS dans le SQL editor du dashboard, jamais
-- dans une migration versionnée (ça contiendrait le secret en clair) :
--   select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
--   select vault.create_secret('<SERVICE_ROLE_KEY>', 'service_role_key');
--
-- Cette migration ne fait que créer les extensions et les jobs, qui lisent les
-- secrets par leur nom via vault.decrypted_secrets — aucune valeur secrète
-- n'apparaît ici, donc rien n'empêche de la committer.

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- cron.schedule() met à jour le job existant si le nom existe déjà : ré-exécuter
-- cette migration (ou l'appliquer sur un nouvel environnement) est sans danger.

select cron.schedule(
  'sync-referentiel-hebdo', '0 3 * * 1',
  $$ select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/sync-referentiel',
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')
       ),
       body := jsonb_build_object('scope', 'referentiel')
     ) $$
);

select cron.schedule(
  'sync-referentiel-quotidien', '0 5 * * *',
  $$ select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/sync-referentiel',
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')
       ),
       body := jsonb_build_object('scope', 'matchs_a_venir')
     ) $$
);

select cron.schedule(
  'sync-referentiel-horaire', '0 * * * *',
  $$ select net.http_post(
       url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/sync-referentiel',
       headers := jsonb_build_object(
         'Content-Type', 'application/json',
         'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'service_role_key')
       ),
       body := jsonb_build_object('scope', 'matchs_recents')
     ) $$
);
