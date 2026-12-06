-- Rate limiting plus large : seul `follows` avait un garde-fou anti-spam
-- (20260724000000). Étend le même principe à logs, custom_logs,
-- commentaires, likes et signalements — les autres surfaces d'écriture
-- côté client, toutes exposées à un script pouvant les saturer.
--
-- Contrairement à check_follow_rate_limit() (non security definer, la
-- policy SELECT de `follows` est publique donc lisible sans souci), les
-- fonctions ci-dessous sont SECURITY DEFINER : la policy SELECT de logs/
-- log_comments/log_likes conditionne la lecture à la visibilité du log visé
-- (profil public, non bloqué...), pas seulement à "c'est ma ligne" — un
-- comptage basé sur cette policy sous-compterait dès que la visibilité
-- change, laissant une fenêtre pour contourner la limite. Même raison que
-- is_blocked()/is_banned(). Chaque fonction reste explicitement filtrée sur
-- `user_id = new.user_id`, donc security definer n'élargit pas l'accès,
-- seulement la fiabilité du comptage.
--
-- Seuils volontairement larges (cf. commentaire de check_follow_rate_limit) :
-- ne jamais gêner un usage humain normal (rattraper un multiplex du soir,
-- répondre à plusieurs commentaires, liker en parcourant un fil).

-- ============ LOGS ============

create function check_logs_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from logs
  where user_id = new.user_id
    and created_at > now() - interval '5 minutes';

  if recent_count >= 20 then
    raise exception 'Trop de matchs loggués en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger logs_rate_limit before insert on logs
  for each row execute function check_logs_rate_limit();

-- ============ CUSTOM_LOGS ============

create function check_custom_logs_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from custom_logs
  where user_id = new.user_id
    and created_at > now() - interval '5 minutes';

  if recent_count >= 20 then
    raise exception 'Trop de matchs personnalisés créés en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger custom_logs_rate_limit before insert on custom_logs
  for each row execute function check_custom_logs_rate_limit();

-- ============ LOG_COMMENTS ============

create function check_log_comments_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from log_comments
  where user_id = new.user_id
    and created_at > now() - interval '5 minutes';

  if recent_count >= 20 then
    raise exception 'Trop de commentaires en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger log_comments_rate_limit before insert on log_comments
  for each row execute function check_log_comments_rate_limit();

-- ============ CUSTOM_LOG_COMMENTS ============

create function check_custom_log_comments_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from custom_log_comments
  where user_id = new.user_id
    and created_at > now() - interval '5 minutes';

  if recent_count >= 20 then
    raise exception 'Trop de commentaires en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger custom_log_comments_rate_limit before insert on custom_log_comments
  for each row execute function check_custom_log_comments_rate_limit();

-- ============ LOG_LIKES ============
-- Seuil plus haut : action légère (un clic), un utilisateur qui parcourt un
-- fil d'activité peut légitimement en liker beaucoup d'affilée.

create function check_log_likes_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from log_likes
  where user_id = new.user_id
    and created_at > now() - interval '1 minute';

  if recent_count >= 60 then
    raise exception 'Trop de likes en peu de temps, réessaie dans quelques instants.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger log_likes_rate_limit before insert on log_likes
  for each row execute function check_log_likes_rate_limit();

-- ============ REPORTS ============
-- Seuil bas et fenêtre longue : contrairement aux autres actions, un usage
-- humain légitime ne signale jamais beaucoup de contenus en peu de temps —
-- un volume élevé est en lui-même le signal d'un abus (spam de
-- signalements pour faire bannir quelqu'un à tort, ou saturer la file de
-- modération admin).

create function check_reports_rate_limit() returns trigger as $$
declare
  recent_count integer;
begin
  select count(*) into recent_count
  from reports
  where reporter_id = new.reporter_id
    and created_at > now() - interval '10 minutes';

  if recent_count >= 5 then
    raise exception 'Trop de signalements en peu de temps, réessaie plus tard.';
  end if;

  return new;
end;
$$ language plpgsql security definer;

create trigger reports_rate_limit before insert on reports
  for each row execute function check_reports_rate_limit();
