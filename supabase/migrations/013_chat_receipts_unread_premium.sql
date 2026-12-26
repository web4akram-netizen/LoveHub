-- LoveHub migration 013: read receipts, unread message counts and chat summary.
-- Re-run safe: column/index creation is guarded, functions are replaced and
-- grants are idempotent. Existing messages are treated as already read once
-- when the read_at column is first added (so upgrading does not create a
-- surprise backlog of unread badges), while all new messages start unread.

-- ===========================================================================
-- 1. Per-message read receipt timestamp
-- ===========================================================================
do $$
begin
  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'messages'
      and column_name = 'read_at'
  ) then
    alter table public.messages add column read_at timestamptz;
    update public.messages set read_at = created_at where read_at is null;
  end if;
end;
$$;

create index if not exists messages_conversation_created_idx
  on public.messages (conversation_id, created_at desc);

create index if not exists messages_conversation_unread_idx
  on public.messages (conversation_id, sender_id)
  where read_at is null;

-- ===========================================================================
-- 2. Mark a conversation read (recipient side)
--    Only a participant can call it; only messages sent by the other person
--    get read_at stamped. Matching message notifications are also cleared.
-- ===========================================================================
create or replace function public.mark_conversation_read(p_conversation_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_updated int := 0;
  v_read_at timestamptz := now();
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if p_conversation_id is null or not exists (
    select 1
    from public.conversations c
    where c.id = p_conversation_id
      and (c.user_a = v_me or c.user_b = v_me)
  ) then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  update public.messages
  set read_at = v_read_at
  where conversation_id = p_conversation_id
    and sender_id <> v_me
    and read_at is null;

  get diagnostics v_updated = row_count;

  update public.notifications
  set is_read = true
  where user_id = v_me
    and type = 'message'
    and entity_id = p_conversation_id
    and is_read = false;

  return jsonb_build_object(
    'ok', true,
    'updated', v_updated,
    'read_at', v_read_at
  );
end;
$$;

revoke all on function public.mark_conversation_read(uuid) from public, anon;
grant execute on function public.mark_conversation_read(uuid)
  to authenticated, service_role;

-- ===========================================================================
-- 3. Chat summary RPC
--    Returns all visible conversations for the signed-in user with latest
--    message + read status, per-conversation unread counts, total unread and
--    the latest unread message (sender name/avatar) for the Chats tab badge
--    and in-app new-message banner.
-- ===========================================================================
create or replace function public.get_my_chat_summary()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_result jsonb;
begin
  if v_me is null then
    return jsonb_build_object(
      'ok', false,
      'error', 'UNAUTHENTICATED',
      'total_unread', 0,
      'conversations', '[]'::jsonb,
      'latest_unread', null
    );
  end if;

  with my_convs as (
    select
      c.id,
      c.user_a,
      c.user_b,
      case when c.user_a = v_me then c.user_b else c.user_a end as other_id,
      c.last_sender_id,
      c.unreplied_streak,
      c.updated_at
    from public.conversations c
    where (c.user_a = v_me or c.user_b = v_me)
      and not exists (
        select 1
        from public.user_blocks b
        where b.blocker_id = v_me
          and b.blocked_id = case
            when c.user_a = v_me then c.user_b else c.user_a
          end
      )
  ),
  last_msgs as (
    select distinct on (m.conversation_id)
      m.conversation_id,
      m.id,
      m.sender_id,
      m.body,
      m.created_at,
      m.read_at
    from public.messages m
    join my_convs mc on mc.id = m.conversation_id
    order by m.conversation_id, m.created_at desc
  ),
  unread as (
    select
      m.conversation_id,
      count(*)::int as unread_count
    from public.messages m
    join my_convs mc on mc.id = m.conversation_id
    where m.sender_id <> v_me
      and m.read_at is null
    group by m.conversation_id
  ),
  conv_json as (
    select
      jsonb_build_object(
        'id', mc.id,
        'other_user_id', mc.other_id,
        'other_user_name', coalesce(nullif(btrim(u.full_name), ''), 'LoveHub member'),
        'other_user_avatar_url', coalesce(u.avatar_url, ''),
        'last_message_id', lm.id,
        'last_message_body', coalesce(lm.body, ''),
        'last_message_at', coalesce(lm.created_at, mc.updated_at),
        'last_sender_is_me', (lm.sender_id = v_me),
        'last_message_read', (lm.read_at is not null),
        'last_message_read_at', lm.read_at,
        'unreplied_streak', mc.unreplied_streak,
        'unread_count', coalesce(un.unread_count, 0)
      ) as obj,
      coalesce(lm.created_at, mc.updated_at) as sort_at
    from my_convs mc
    left join last_msgs lm on lm.conversation_id = mc.id
    left join unread un on un.conversation_id = mc.id
    left join public.users u on u.id = mc.other_id
  ),
  latest_unread as (
    select
      m.id,
      m.conversation_id,
      m.sender_id,
      m.body,
      m.created_at,
      mc.other_id,
      coalesce(nullif(btrim(u.full_name), ''), 'LoveHub member') as sender_name,
      coalesce(u.avatar_url, '') as sender_avatar_url,
      coalesce(un.unread_count, 1) as unread_count
    from public.messages m
    join my_convs mc on mc.id = m.conversation_id
    left join unread un on un.conversation_id = m.conversation_id
    left join public.users u on u.id = mc.other_id
    where m.sender_id <> v_me
      and m.read_at is null
    order by m.created_at desc
    limit 1
  )
  select jsonb_build_object(
    'ok', true,
    'total_unread', coalesce((select sum(unread_count) from unread), 0),
    'conversations', coalesce(
      (select jsonb_agg(obj order by sort_at desc) from conv_json),
      '[]'::jsonb
    ),
    'latest_unread', (
      select jsonb_build_object(
        'id', lu.id,
        'conversation_id', lu.conversation_id,
        'sender_id', lu.sender_id,
        'body', lu.body,
        'created_at', lu.created_at,
        'other_user_id', lu.other_id,
        'sender_name', lu.sender_name,
        'sender_avatar_url', lu.sender_avatar_url,
        'unread_count', lu.unread_count
      )
      from latest_unread lu
    )
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.get_my_chat_summary() from public, anon;
grant execute on function public.get_my_chat_summary()
  to authenticated, service_role;
