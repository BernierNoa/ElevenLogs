-- Accès admin aux signalements (page /admin, section "Signalements").
-- `reports` était volontairement sans policy SELECT du tout (insert-only,
-- modération manuelle hors client) — ceci ajoute une policy additive
-- réservée au même compte admin que le reste (cf. 20260727000000), sans
-- toucher à la policy d'insertion existante. Les policies RLS de même type
-- se combinent en OR : cette policy ne fait qu'ajouter un accès, elle ne
-- retire ni ne modifie rien pour les autres comptes (qui restent sans
-- aucun accès en lecture, comme avant).

create policy "Admin peut lire les signalements" on reports
  for select using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');
