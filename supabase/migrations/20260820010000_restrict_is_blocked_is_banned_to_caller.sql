-- Faille : is_blocked(a, b) et is_banned(uid) sont SECURITY DEFINER, donc
-- exécutées avec les privilèges de leur propriétaire (contournent RLS sur
-- `blocks`/`profile_settings`) — nécessaire pour être appelées DEPUIS les
-- policies (follows.insert, logs.select...), qui s'exécutent sous
-- l'identité du lecteur/auteur, pas d'un admin.
--
-- Mais aucune de ces deux migrations n'a jamais fait de `revoke execute` :
-- PostgREST expose donc ces fonctions comme n'importe quel RPC public
-- (/rest/v1/rpc/is_blocked), appelable avec DEUX PARAMÈTRES ARBITRAIRES,
-- y compris par la clé anon (aucune authentification requise). Combiné au
-- fait qu'un user_id Clerk est visible dans l'URL de n'importe quel profil
-- (/u/:userId), n'importe quel visiteur peut donc découvrir qui a bloqué
-- qui pour la totalité des comptes du site — alors que `blocks` a été
-- explicitement conçue pour qu'un blocage ne soit visible que par son
-- auteur (cf. commentaire dans add_social_guardrails.sql). Un ancien code
-- de debug côté client (useFollowMutations.ts) exploitait déjà cette même
-- fonction pour afficher ce résultat dans un toast — corrigé séparément,
-- mais la fonction elle-même restait exploitable directement en REST, sans
-- même passer par l'app.
--
-- Fix : dans TOUS les usages actuels (policies + RPC follow_user/
-- unfollow_user), l'un des deux comptes examinés est TOUJOURS
-- auth.jwt()->>'sub' (le lecteur/auteur courant) — jamais un tiers pur. On
-- ajoute donc un garde-fou qui ne change rien à ces usages légitimes, mais
-- renvoie toujours `false` si l'appelant n'est ni `a` ni `b` (is_blocked)
-- ou n'est pas `uid` (is_banned), rendant la fonction inutile comme oracle
-- pour un tiers tout en restant 100% fonctionnelle pour son usage réel.

create or replace function is_blocked(a text, b text) returns boolean as $$
  select (
    auth.jwt()->>'sub' = a or auth.jwt()->>'sub' = b
  ) and exists (
    select 1 from blocks
    where (blocker_id = a and blocked_id = b)
       or (blocker_id = b and blocked_id = a)
  );
$$ language sql security definer stable;

create or replace function is_banned(uid text) returns boolean as $$
  select auth.jwt()->>'sub' = uid and exists (
    select 1 from profile_settings
    where user_id = uid
      and (banned_at is not null or suspended_until > now())
  );
$$ language sql security definer stable;
