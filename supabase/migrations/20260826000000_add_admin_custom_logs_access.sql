-- Lecture complète de custom_logs pour l'admin, même besoin que pour
-- `logs` (posé dans 20260727000000_add_admin_access.sql) : sans ça, les
-- statistiques admin (classement hebdomadaire, totaux de matchs vus) ne
-- verraient que les custom logs déjà publics (profil public, non
-- bloqué) — sous-comptant silencieusement tout utilisateur au profil
-- privé, ce qui donnerait des totaux "complets" en apparence mais faux.
--
-- Additive : s'ajoute (OR) à la policy de lecture existante
-- ("Lecture des custom logs autorisés, hors blocage"), ne la remplace pas.

create policy "Admin peut tout lire (custom_logs)" on custom_logs
  for select using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');
