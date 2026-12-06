-- Correction admin des données référentielles mal importées (page /admin,
-- section "Gestion des matchs") : `teams` n'avait aucune policy UPDATE, donc
-- aucun moyen de corriger un nom d'équipe issu d'un scraping fautif (ex.
-- "Slavia Soa" au lieu de "Slavia Sofia") sans repasser par service_role.
-- La correction porte sur la ligne `teams`, donc s'applique globalement à
-- tous les matchs de cette équipe, pas seulement celui affiché dans l'UI.

drop policy if exists "Admin peut corriger une équipe" on teams;

create policy "Admin peut corriger une équipe" on teams
  for update using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER')
  with check (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');
