-- Corrige le constat 02 de l'audit sécurité : `bug_reports` n'avait ni
-- contrainte de longueur ni rate limit, contrairement à `reports` et aux
-- commentaires. Le `maxLength={1000}` posé côté client (BugReportModal) ne
-- protège rien du tout : un appel direct à l'API pouvait insérer une
-- description de taille arbitraire, et rien n'empêchait de remplir la
-- table en boucle.

alter table bug_reports
  add constraint bug_reports_description_length
    check (char_length(btrim(description)) between 5 and 2000);

-- SECURITY DEFINER indispensable ici, comme check_reports_rate_limit()
-- (20260818000000) : `bug_reports` n'a aucune policy SELECT pour le
-- rapporteur (insert-only, lecture réservée à l'admin) — sans ça, le
-- `select count(*)` ci-dessous s'exécuterait sous RLS et verrait toujours
-- 0 ligne, quel que soit le volume déjà inséré, désamorçant silencieusement
-- la limite.
--
-- Même seuil bas que les signalements de contenu (5 / 10 minutes) : un
-- usage humain légitime ne remonte jamais beaucoup de bugs en peu de temps,
-- un volume élevé est en lui-même le signal d'un abus.

create function check_bug_reports_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from bug_reports
  where reporter_id = new.reporter_id
    and created_at > now() - interval '10 minutes';

  if recent_count >= 5 then
    raise exception 'Trop de bugs signalés en peu de temps, réessaie plus tard.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger bug_reports_rate_limit before insert on bug_reports
  for each row execute function check_bug_reports_rate_limit();
