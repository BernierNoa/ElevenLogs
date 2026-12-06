# Sécurité

## Signaler une faille

Merci de **ne pas ouvrir d'issue publique** pour une faille de sécurité. Utilise le signalement privé de GitHub (onglet **Security → Report a vulnerability**) ou écris à `contact@elevenlogs.app`, en décrivant le problème, comment le reproduire et son impact.

Projet personnel : je réponds dès que possible, sans délai garanti.

## Modèle de sécurité

- **Autorisation dans la base** : toutes les règles d'accès sont des policies RLS Postgres appuyées sur le `sub` du JWT Clerk (`supabase/migrations/`). Les contrôles côté client (page `/admin`, boutons masqués) ne sont que de l'ergonomie.
- **Edge Functions** : `sync-referentiel` et `send-notification-push` exigent le rôle `service_role` (la clé anon, publique, produit aussi un JWT valide) ; `clerk-user-deleted` vérifie la signature Svix du webhook ; `image-proxy` n'accepte qu'une liste d'hôtes autorisés.
- **Abus** : limites de fréquence par triggers sur les écritures des utilisateurs, longueur des champs bornée.
- **Secrets** : aucun secret dans le dépôt. Les secrets des fonctions sont gérés par `supabase secrets`, ceux des jobs planifiés par Supabase Vault.
