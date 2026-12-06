-- Fix visibilité : la policy SELECT des `logs` dépendait de `logs.visibility`.
-- Or le produit n'expose pas de réglage "par log" côté front (la
-- confidentialité est pilotée par profile_settings.profile_visibility).
--
-- Symptôme : certains profils (ou certains utilisateurs/records) ont leurs
-- logs en 'private' malgré un profil public, rendant les logs standards
-- invisibles dans l'activité/Stats pour un lecteur, alors que les
-- custom_logs restent visibles.
--
-- On aligne la policy `logs` sur la même règle que custom_logs : contenu
-- accessible si (a) c'est son auteur, ou (b) le profil de l'auteur est public
-- et pas de blocage.

-- Drop + recreate pour être idempotent.
drop policy if exists "Lecture des logs autorisés, hors blocage" on logs;

do $$
begin
  -- Si la policy a un nom différent (cas historique), on ne peut pas la
  -- deviner : on se contente de créer la bonne policy avec un nom unique
  -- supplémentaire, qui s'appliquera aussi à la lecture.
  -- (Supabase/Postgres accepte plusieurs policies OR-ed pour le même action.)
  create policy "Lecture des logs autorisés (profil public)" on logs
    for select
    using (
      auth.jwt()->>'sub' = user_id
      or (
        exists (
          select 1
          from profile_settings ps
          where ps.user_id = logs.user_id
            and ps.profile_visibility = 'public'
        )
        and not is_blocked(logs.user_id, auth.jwt()->>'sub')
      )
    );
end $$;
