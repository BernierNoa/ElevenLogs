-- Robust follow/unfollow RPCs: avoid relying on the client-provided
-- follower_id matching auth.jwt()->>'sub'.
--
-- Root cause candidate (observed): INSERT into `follows` fails with
-- "new row violates row-level security policy" even when there is no
-- block between accounts. That points to the insert policy check
-- `auth.jwt()->>'sub' = follower_id` failing due to a mismatch between
-- Clerk user.id and the JWT sub.
--
-- This RPC derives follower_id server-side from auth.jwt()->>'sub',
-- preserving security and making follow work for all accounts.

create or replace function follow_user(target_user_id text)
returns void
language plpgsql
security definer
as $$
declare
  me text := auth.jwt()->>'sub';
begin
  if me is null or me = '' then
    raise exception 'not_authenticated';
  end if;

  if target_user_id is null or target_user_id = '' then
    raise exception 'invalid_target';
  end if;

  if target_user_id = me then
    raise exception 'cannot_follow_self';
  end if;

  -- Block guard (symmetrical)
  if is_blocked(me, target_user_id) then
    raise exception 'blocked_between_accounts';
  end if;

  insert into follows (follower_id, followed_id)
  values (me, target_user_id)
  on conflict (follower_id, followed_id) do nothing;
end;
$$;

create or replace function unfollow_user(target_user_id text)
returns void
language plpgsql
security definer
as $$
declare
  me text := auth.jwt()->>'sub';
begin
  if me is null or me = '' then
    raise exception 'not_authenticated';
  end if;

  if target_user_id is null or target_user_id = '' then
    raise exception 'invalid_target';
  end if;

  delete from follows
  where follower_id = me
    and followed_id = target_user_id;
end;
$$;
