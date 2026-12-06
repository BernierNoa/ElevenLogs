-- Accès admin (page /admin) : réservé à un unique compte, identifié par son
-- user_id Clerk — l'email n'est pas disponible côté RLS (Clerk ne le
-- transmet pas dans le JWT Supabase par défaut, seulement `sub`).
--
-- Dépôt public : l'identifiant réel a été remplacé par le marqueur
-- user_ADMIN_A_REMPLACER dans toutes les migrations. Remplace-le par le `sub`
-- Clerk de ton compte admin (même valeur que VITE_ADMIN_USER_ID) avant
-- d'appliquer les migrations ; sinon les policies admin ne matchent personne.

-- ============ LINEUPS : cascade sur suppression de match ============
-- Nécessaire pour permettre à l'admin de supprimer un match : sans cascade,
-- la moindre composition déjà synchronisée bloque la suppression (FK
-- RESTRICT par défaut, contrainte auto-nommée lineups_match_id_fkey). Les
-- lineups sont du référentiel synchronisé, pas du contenu utilisateur —
-- sans risque à effacer avec le match qui les référence.

alter table lineups drop constraint lineups_match_id_fkey;
alter table lineups add constraint lineups_match_id_fkey
  foreign key (match_id) references matches(id) on delete cascade;

-- ============ MATCHES : suppression réservée à l'admin ============
-- Volontairement PAS de cascade ajoutée sur logs.match_id : cette FK reste
-- RESTRICT (comportement déjà en place). Si des utilisateurs ont déjà loggé
-- ce match, la suppression échoue avec une erreur de contrainte plutôt que
-- d'effacer silencieusement du contenu utilisateur — l'admin doit alors le
-- traiter au cas par cas, jamais un effacement en cascade automatique.

create policy "Admin peut supprimer un match" on matches
  for delete using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');

-- ============ LOGS : lecture complète réservée à l'admin ============
-- Policy additive : les policies RLS de même type (ici select) sont
-- combinées en OR par Postgres, donc ceci n'altère ni ne remplace la policy
-- de lecture existante (posée en phase 5 sociale) — l'admin gagne un accès
-- de lecture supplémentaire, tout le reste du comportement RLS est
-- inchangé pour les autres comptes.

create policy "Admin peut tout lire" on logs
  for select using (auth.jwt()->>'sub' = 'user_ADMIN_A_REMPLACER');
