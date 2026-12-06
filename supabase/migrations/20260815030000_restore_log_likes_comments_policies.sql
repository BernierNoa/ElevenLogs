-- Remédiation : la migration 20260815000000 a fait un `drop function
-- is_banned(text) cascade` pour régler un conflit de nom de paramètre avec
-- une version antérieure déjà en base (cf. l'échec de push initial). CASCADE
-- supprime aussi toute policy qui dépendait de cette ancienne fonction — or
-- il existait apparemment une version antérieure de la logique de ban déjà
-- posée sur d'autres tables que logs/custom_logs (log_likes/log_comments),
-- invisible depuis les fichiers de migration commités. Conséquence en
-- production : "Aimer un log" et "Commenter un log" n'avaient plus aucune
-- policy INSERT (RLS bloque tout par défaut sans policy permissive).
--
-- Ce fichier réaffirme ces policies telles que définies à l'origine dans
-- 20260728000000_add_log_likes.sql et 20260810180000_add_comments.sql — pas
-- de gating par is_banned ici, ce n'était pas leur périmètre d'origine et ça
-- ne l'est toujours pas (cf. le commentaire de scope dans 20260815000000).
-- Idempotent (drop if exists + create) : sans effet si rien n'a été perdu.

-- ============ LOG_LIKES ============

drop policy if exists "Lecture des likes des logs visibles" on log_likes;
create policy "Lecture des likes des logs visibles" on log_likes
  for select using (
    exists (
      select 1 from logs l
      where l.id = log_likes.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

drop policy if exists "Aimer un log visible" on log_likes;
create policy "Aimer un log visible" on log_likes
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from logs l
      where l.id = log_likes.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

drop policy if exists "Retirer son like" on log_likes;
create policy "Retirer son like" on log_likes
  for delete using (auth.jwt()->>'sub' = user_id);

-- ============ LOG_COMMENTS ============

drop policy if exists "Lecture des commentaires des logs visibles" on log_comments;
create policy "Lecture des commentaires des logs visibles" on log_comments
  for select using (
    exists (
      select 1 from logs l
      where l.id = log_comments.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

drop policy if exists "Commenter un log visible" on log_comments;
create policy "Commenter un log visible" on log_comments
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from logs l
      where l.id = log_comments.log_id
      and (
        auth.jwt()->>'sub' = l.user_id
        or (
          l.visibility = 'public'
          and exists (
            select 1 from profile_settings ps
            where ps.user_id = l.user_id and ps.profile_visibility = 'public'
          )
          and not is_blocked(l.user_id, auth.jwt()->>'sub')
        )
      )
    )
  );

drop policy if exists "Supprimer son commentaire ou modérer son avis" on log_comments;
create policy "Supprimer son commentaire ou modérer son avis" on log_comments
  for delete using (
    auth.jwt()->>'sub' = user_id
    or auth.jwt()->>'sub' = (select l.user_id from logs l where l.id = log_comments.log_id)
  );

-- ============ CUSTOM_LOG_COMMENTS ============

drop policy if exists "Lecture des commentaires des custom logs visibles" on custom_log_comments;
create policy "Lecture des commentaires des custom logs visibles" on custom_log_comments
  for select using (
    exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_comments.custom_log_id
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

drop policy if exists "Commenter un custom log visible" on custom_log_comments;
create policy "Commenter un custom log visible" on custom_log_comments
  for insert with check (
    auth.jwt()->>'sub' = user_id
    and exists (
      select 1 from custom_logs cl
      where cl.id = custom_log_comments.custom_log_id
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

drop policy if exists "Supprimer son commentaire ou modérer son custom log" on custom_log_comments;
create policy "Supprimer son commentaire ou modérer son custom log" on custom_log_comments
  for delete using (
    auth.jwt()->>'sub' = user_id
    or auth.jwt()->>'sub' = (
      select cl.user_id from custom_logs cl where cl.id = custom_log_comments.custom_log_id
    )
  );
