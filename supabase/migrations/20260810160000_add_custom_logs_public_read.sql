-- Lecture publique des matchs personnalisés (custom_logs + custom_matches) :
-- jusqu'ici strictement privés (policy "auth.jwt()->>'sub' = user_id" posée
-- dans 20260731000000_add_custom_logs.sql), ce qui les rend invisibles du
-- profil public et du fil d'activité des amis, contrairement aux logs
-- standards. Même règle de visibilité que `logs` (cf.
-- 20260723000000_add_social_layer.sql + 20260724000000_add_social_guardrails.sql) :
-- ses propres revues, ou celles d'un profil public non bloqué.
--
-- Pas de colonne `visibility` par revue ici (contrairement à `logs`) :
-- custom_logs n'en a jamais eu et CustomLogModal n'expose aucun réglage de
-- ce type — la visibilité du profil (profile_settings.profile_visibility)
-- reste donc le seul niveau de contrôle, comme pour tout le reste du
-- contenu utilisateur hors `logs`.

-- ============ CUSTOM_LOGS : FK vers profile_settings ============
-- Nécessaire pour l'embed PostgREST `profile:profile_settings(...)` utilisé
-- par le fil d'activité / profil public — même correctif que
-- 20260725000000_fix_logs_profile_settings_fk.sql pour `logs`.

insert into profile_settings (user_id, display_name, profile_visibility)
select distinct user_id, 'Utilisateur', 'public'
from custom_logs
on conflict (user_id) do nothing;

alter table custom_logs
  add constraint custom_logs_user_id_profile_settings_fkey
  foreign key (user_id) references profile_settings(user_id);

-- ============ CUSTOM_LOGS : remplacement de la policy SELECT ============
--
-- AVANT (posée dans 20260731000000_add_custom_logs.sql) :
--   create policy "Lecture de ses propres custom logs" on custom_logs
--     for select using (auth.jwt()->>'sub' = user_id);
--
-- APRÈS : même logique que la policy SELECT actuelle de `logs` — ses
-- propres revues, ou celles d'un profil public non bloqué (fonction
-- is_blocked, security definer, posée dans la migration des garde-fous
-- sociaux).

drop policy "Lecture de ses propres custom logs" on custom_logs;

create policy "Lecture des custom logs autorisés, hors blocage" on custom_logs
  for select using (
    auth.jwt()->>'sub' = user_id
    or (
      exists (
        select 1 from profile_settings ps
        where ps.user_id = custom_logs.user_id and ps.profile_visibility = 'public'
      )
      and not is_blocked(custom_logs.user_id, auth.jwt()->>'sub')
    )
  );

-- ============ CUSTOM_MATCHES : remplacement de la policy SELECT ============
--
-- Même changement, par transitivité via le parent custom_logs — pas de
-- user_id dénormalisé sur custom_matches (cf. commentaire d'origine dans
-- 20260731000000_add_custom_logs.sql), la propriété/visibilité se vérifie
-- toujours via la revue parente.
--
-- AVANT :
--   create policy "Lecture de ses propres custom matches" on custom_matches
--     for select using (
--       exists (
--         select 1 from custom_logs cl
--         where cl.id = custom_log_id and cl.user_id = auth.jwt()->>'sub'
--       )
--     );

drop policy "Lecture de ses propres custom matches" on custom_matches;

create policy "Lecture des custom matches autorisés, hors blocage" on custom_matches
  for select using (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_matches.custom_log_id
      and (
        auth.jwt()->>'sub' = cl.user_id
        or (
          exists (
            select 1 from profile_settings ps
            where ps.user_id = cl.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(cl.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );
