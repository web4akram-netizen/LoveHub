-- LoveHub migration 015: audit hardening.
-- Re-run safe: helpers/functions are replaced, policies/triggers are dropped
-- before recreate, table/column/index changes are guarded, and grants are
-- idempotent.
--
-- Covers:
--   1. Mutual-block filtering in post/message/conversation RLS + chat RPCs.
--   2. Private `chat-media` bucket with participant-scoped signed URL access,
--      strict sender-owned URL/object metadata validation and owner deletes.
--   3. Trimmed 1..2000 text, 30 messages/minute rate limit, media metadata
--      checks, and removal of the duplicate connection lookup.
--   4. Adult-only `public.users.birth_date` server trigger.
--   5. Server-side disposable email enforcement (domain table, auth trigger,
--      and check RPC).
--   6. Guarded Realtime publication registration for chat/notifications.

-- ===========================================================================
-- 1. Mutual block helper + tighten read policies / chat RPCs
-- ===========================================================================
create or replace function public.users_are_blocked(p_a uuid, p_b uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_a is not null
    and p_b is not null
    and exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = p_a and b.blocked_id = p_b)
         or (b.blocker_id = p_b and b.blocked_id = p_a)
    );
$$;

revoke all on function public.users_are_blocked(uuid, uuid) from public, anon;
grant execute on function public.users_are_blocked(uuid, uuid)
  to authenticated, service_role;

-- Posts: hide suspended authors and anyone blocked in either direction.
drop policy if exists "posts_select_auth" on public.posts;
create policy "posts_select_auth" on public.posts
  for select to authenticated
  using (
    not public.is_user_suspended(author_id)
    and not public.users_are_blocked(auth.uid(), author_id)
  );

-- Conversations: only visible to participants while neither blocks the other.
drop policy if exists "conversations_select_participant" on public.conversations;
create policy "conversations_select_participant" on public.conversations
  for select to authenticated
  using (
    (auth.uid() = user_a or auth.uid() = user_b)
    and not public.users_are_blocked(user_a, user_b)
  );

-- Messages: participant-only and hidden for blocked pairs.
drop policy if exists "messages_select_participant" on public.messages;
create policy "messages_select_participant" on public.messages
  for select to authenticated
  using (
    exists (
      select 1
      from public.conversations c
      where c.id = conversation_id
        and (c.user_a = auth.uid() or c.user_b = auth.uid())
        and not public.users_are_blocked(c.user_a, c.user_b)
    )
  );

revoke all on function public.mark_conversation_read(uuid) from public, anon;
grant execute on function public.mark_conversation_read(uuid)
  to authenticated, service_role;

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
      and not public.users_are_blocked(c.user_a, c.user_b)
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

revoke all on function public.get_my_chat_summary() from public, anon;
grant execute on function public.get_my_chat_summary()
  to authenticated, service_role;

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
      and not public.users_are_blocked(c.user_a, c.user_b)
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
    order by m.conversation_id, m.created_at desc, m.id desc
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
    order by m.created_at desc, m.id desc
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

-- Legacy fallback query support: newest messages by (created_at, id) cursor.
create index if not exists messages_conversation_created_id_idx
  on public.messages (conversation_id, created_at desc, id desc);
create index if not exists messages_sender_created_idx
  on public.messages (sender_id, created_at desc);

-- ===========================================================================
-- 2. Private chat-media bucket + participant-scoped access
-- ===========================================================================
do $$
begin
  if exists (
    select 1 from information_schema.tables
    where table_schema = 'storage' and table_name = 'buckets'
  ) then
    insert into storage.buckets (id, name, public)
    values ('chat-media', 'chat-media', false)
    on conflict (id) do update set public = false;
    if exists (
      select 1 from information_schema.columns
      where table_schema = 'storage' and table_name = 'buckets'
        and column_name = 'file_size_limit'
    ) then
      execute 'update storage.buckets set file_size_limit = 10485760 '
           || 'where id = ''chat-media''';
    end if;
    if exists (
      select 1 from information_schema.columns
      where table_schema = 'storage' and table_name = 'buckets'
        and column_name = 'allowed_mime_types'
    ) then
      execute 'update storage.buckets set allowed_mime_types = array['
           || '''image/jpeg'',''image/png'',''image/webp'',''image/gif'','
           || '''audio/mp4'',''audio/x-m4a'',''audio/m4a'',''audio/aac'','
           || '''audio/mpeg'',''audio/3gpp'',''audio/ogg'',''audio/wav'','
           || '''audio/webm''] where id = ''chat-media''';
    end if;
  end if;

  if exists (
    select 1 from information_schema.tables
    where table_schema = 'storage' and table_name = 'objects'
  ) then
    execute 'drop policy if exists "chat_media_public_read" on storage.objects';
    execute 'drop policy if exists "chat_media_participant_read" on storage.objects';
    execute 'create policy "chat_media_participant_read" on storage.objects '
         || 'for select to authenticated using ('
         || 'bucket_id = ''chat-media'' and ('
         || '(storage.foldername(name))[1] = auth.uid()::text '
         || 'or exists ('
         || '  select 1 from public.messages m '
         || '  join public.conversations c on c.id = m.conversation_id '
         || '  where m.message_type <> ''text'' '
         || '    and m.media_url is not null '
         || '    and right(m.media_url, length(''/storage/v1/object/public/chat-media/'' || name)) '
         || '        = ''/storage/v1/object/public/chat-media/'' || name '
         || '    and (c.user_a = auth.uid() or c.user_b = auth.uid()) '
         || '    and not public.users_are_blocked(c.user_a, c.user_b) '
         || ')))';

    execute 'drop policy if exists "chat_media_owner_insert" on storage.objects';
    execute 'create policy "chat_media_owner_insert" on storage.objects '
         || 'for insert to authenticated with check ('
         || 'bucket_id = ''chat-media'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';

    execute 'drop policy if exists "chat_media_owner_update" on storage.objects';
    execute 'create policy "chat_media_owner_update" on storage.objects '
         || 'for update to authenticated using ('
         || 'bucket_id = ''chat-media'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text) '
         || 'with check ('
         || 'bucket_id = ''chat-media'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';

    execute 'drop policy if exists "chat_media_owner_delete" on storage.objects';
    execute 'create policy "chat_media_owner_delete" on storage.objects '
         || 'for delete to authenticated using ('
         || 'bucket_id = ''chat-media'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';

    -- Avatars: allow owners to delete replaced/obsolete files.
    execute 'drop policy if exists "avatars_owner_delete" on storage.objects';
    execute 'create policy "avatars_owner_delete" on storage.objects '
         || 'for delete to authenticated using ('
         || 'bucket_id = ''avatars'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';

    -- Post images: allow owners to delete replaced/removed files.
    execute 'drop policy if exists "post_images_owner_delete" on storage.objects';
    execute 'create policy "post_images_owner_delete" on storage.objects '
         || 'for delete to authenticated using ('
         || 'bucket_id = ''post-images'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';
  end if;
end;
$$;

-- ===========================================================================
-- 3. Strict message/media RPC validation + rate limit
-- ===========================================================================
create or replace function public._message_rate_limit_exceeded(p_sender uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select (
    select count(*)
    from public.messages m
    where m.sender_id = p_sender
      and m.created_at > now() - interval '1 minute'
  ) >= 30;
$$;

revoke all on function public._message_rate_limit_exceeded(uuid)
  from public, anon, authenticated;
grant execute on function public._message_rate_limit_exceeded(uuid)
  to service_role;

-- Origin of the current PostgREST request, used to pin media URLs to this
-- project's Storage host instead of accepting arbitrary external URLs.
create or replace function public._chat_media_request_origin()
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_headers jsonb := '{}'::jsonb;
  v_host text;
  v_proto text;
begin
  begin
    v_headers := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::jsonb;
  exception when others then
    v_headers := '{}'::jsonb;
  end;

  v_host := lower(btrim(coalesce(
    nullif(v_headers->>'host', ''),
    nullif(v_headers->>'x-forwarded-host', ''),
    ''
  )));
  v_host := btrim(split_part(v_host, ',', 1));
  if v_host = '' then
    return null;
  end if;

  v_proto := lower(btrim(coalesce(nullif(v_headers->>'x-forwarded-proto', ''), 'https')));
  if v_proto not in ('http', 'https') then
    v_proto := 'https';
  end if;
  return v_proto || '://' || v_host;
end;
$$;

revoke all on function public._chat_media_request_origin()
  from public, anon, authenticated;
grant execute on function public._chat_media_request_origin()
  to service_role;

create or replace function public._validate_chat_media_object(
  p_sender uuid,
  p_message_type text,
  p_media_url text
)
returns text
language plpgsql
stable
security definer
set search_path = public, storage
as $$
declare
  v_origin text;
  v_prefix text;
  v_name text;
  v_object_path text;
  v_owner text;
  v_meta jsonb;
  v_mime text;
  v_size_text text;
  v_size bigint;
  v_max_size bigint;
begin
  if p_media_url is null or btrim(p_media_url) = '' or char_length(p_media_url) > 2048 then
    return 'INVALID_MEDIA_URL';
  end if;

  v_origin := public._chat_media_request_origin();
  v_prefix := '/storage/v1/object/public/chat-media/' || p_sender::text || '/';
  if v_origin is null
     or left(lower(p_media_url), char_length(v_origin || v_prefix))
        <> lower(v_origin || v_prefix) then
    return 'INVALID_MEDIA_URL';
  end if;

  v_name := substr(p_media_url, char_length(v_origin || v_prefix) + 1);
  if v_name = ''
     or char_length(v_name) > 160
     or v_name !~ '^[A-Za-z0-9][A-Za-z0-9._-]*$'
     or position('..' in v_name) > 0 then
    return 'INVALID_MEDIA_URL';
  end if;

  v_object_path := p_sender::text || '/' || v_name;

  begin
    select
      coalesce(
        nullif(to_jsonb(o) ->> 'owner_id', ''),
        nullif(to_jsonb(o) ->> 'owner', '')
      ),
      o.metadata
      into v_owner, v_meta
    from storage.objects o
    where o.bucket_id = 'chat-media'
      and o.name = v_object_path
    limit 1;
  exception when undefined_table then
    return 'MEDIA_NOT_FOUND';
  end;

  if not found then
    return 'MEDIA_NOT_FOUND';
  end if;

  if v_owner is null or v_owner <> p_sender::text then
    return 'MEDIA_NOT_OWNED';
  end if;

  v_meta := coalesce(v_meta, '{}'::jsonb);
  v_mime := lower(btrim(split_part(coalesce(
    v_meta->>'mimetype',
    v_meta->>'contentType',
    v_meta->>'mime_type',
    ''
  ), ';', 1)));
  v_size_text := coalesce(v_meta->>'size', '');
  if v_size_text !~ '^[0-9]+$' then
    return 'INVALID_MEDIA_METADATA';
  end if;
  v_size := v_size_text::bigint;
  if v_size <= 0 then
    return 'INVALID_MEDIA_METADATA';
  end if;

  if p_message_type = 'image' then
    if v_mime not in ('image/jpeg', 'image/png', 'image/webp', 'image/gif') then
      return 'MEDIA_TYPE_NOT_ALLOWED';
    end if;
    v_max_size := 5 * 1024 * 1024;
  elsif p_message_type = 'voice' then
    if v_mime not in (
      'audio/mp4', 'audio/x-m4a', 'audio/m4a', 'audio/aac', 'audio/mpeg',
      'audio/3gpp', 'audio/ogg', 'audio/wav', 'audio/webm'
    ) then
      return 'MEDIA_TYPE_NOT_ALLOWED';
    end if;
    v_max_size := 10 * 1024 * 1024;
  else
    return 'INVALID_MEDIA_TYPE';
  end if;

  if v_size > v_max_size then
    return 'MEDIA_TOO_LARGE';
  end if;

  return null;
end;
$$;

revoke all on function public._validate_chat_media_object(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public._validate_chat_media_object(uuid, text, text)
  to service_role;

revoke all on function public.send_message_guarded(uuid, text, integer)
  from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;

create or replace function public.send_message_guarded(
  p_recipient_id uuid,
  p_body text,
  p_reply_gate_limit integer default 5
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid := auth.uid();
  v_a uuid;
  v_b uuid;
  v_body text := btrim(coalesce(p_body, ''));
  v_conv public.conversations%rowtype;
  v_is_new_conv boolean := false;
  v_gate_limit integer := greatest(coalesce(p_reply_gate_limit, 5), 1);
  v_msg_id uuid;
  v_connected boolean := false;
begin
  if v_sender is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if p_recipient_id is null or v_sender = p_recipient_id then
    return jsonb_build_object('ok', false, 'error', 'SELF_MESSAGE');
  end if;

  if v_body = '' then
    return jsonb_build_object('ok', false, 'error', 'EMPTY_MESSAGE');
  end if;

  if char_length(v_body) > 2000 then
    return jsonb_build_object('ok', false, 'error', 'MESSAGE_TOO_LONG');
  end if;

  if not exists (select 1 from public.users u where u.id = p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if public.is_user_suspended(v_sender)
     or public.is_user_suspended(p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'ACCOUNT_SUSPENDED');
  end if;

  if public.users_are_blocked(v_sender, p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
  end if;

  if public._message_rate_limit_exceeded(v_sender) then
    return jsonb_build_object(
      'ok', false,
      'error', 'RATE_LIMITED',
      'retry_after_seconds', 60
    );
  end if;

  v_connected := exists (
    select 1
    from public.user_connections uc
    where uc.status = 'accepted'
      and (
        (uc.sender_id = v_sender and uc.receiver_id = p_recipient_id)
        or (uc.sender_id = p_recipient_id and uc.receiver_id = v_sender)
      )
  );

  v_a := least(v_sender, p_recipient_id);
  v_b := greatest(v_sender, p_recipient_id);

  select * into v_conv
  from public.conversations
  where user_a = v_a and user_b = v_b
  for update;

  if not found then
    v_is_new_conv := true;

    insert into public.conversations (user_a, user_b, last_sender_id, unreplied_streak)
    values (v_a, v_b, v_sender, 1)
    returning * into v_conv;
  else
    if v_conv.last_sender_id = v_sender then
      if not v_connected and v_conv.unreplied_streak >= v_gate_limit then
        return jsonb_build_object(
          'ok', false,
          'error', 'REPLY_GATE_LOCKED',
          'unreplied_streak', v_conv.unreplied_streak,
          'unlimited_chat', false
        );
      end if;

      update public.conversations
      set unreplied_streak = unreplied_streak + 1,
          updated_at = now()
      where id = v_conv.id
      returning * into v_conv;
    else
      update public.conversations
      set last_sender_id = v_sender,
          unreplied_streak = 1,
          updated_at = now()
      where id = v_conv.id
      returning * into v_conv;
    end if;
  end if;

  insert into public.messages (conversation_id, sender_id, body)
  values (v_conv.id, v_sender, v_body)
  returning id into v_msg_id;

  return jsonb_build_object(
    'ok', true,
    'conversation_id', v_conv.id,
    'message_id', v_msg_id,
    'is_new_conversation', v_is_new_conv,
    'unreplied_streak', v_conv.unreplied_streak,
    'unlimited_chat', v_connected
  );
end;
$$;

revoke all on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) from public, anon;
grant execute on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) to authenticated, service_role;

create or replace function public.send_media_message_guarded(
  p_recipient_id uuid,
  p_body text,
  p_reply_gate_limit integer default 5,
  p_message_type text default 'image',
  p_media_url text default null,
  p_media_duration_ms integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_sender uuid := auth.uid();
  v_a uuid;
  v_b uuid;
  v_conv public.conversations%rowtype;
  v_is_new_conv boolean := false;
  v_gate_limit integer := greatest(coalesce(p_reply_gate_limit, 5), 1);
  v_type text := lower(btrim(coalesce(p_message_type, '')));
  v_media_url text := btrim(coalesce(p_media_url, ''));
  v_body text := btrim(coalesce(p_body, ''));
  v_duration integer := p_media_duration_ms;
  v_media_error text;
  v_msg_id uuid;
  v_connected boolean := false;
begin
  if v_sender is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if v_type not in ('image', 'voice') then
    return jsonb_build_object('ok', false, 'error', 'INVALID_MEDIA_TYPE');
  end if;

  if v_body = '' then
    v_body := case when v_type = 'image'
      then '[Photo]'
      else '[Voice message]'
    end;
  end if;

  if char_length(v_body) > 2000 then
    return jsonb_build_object('ok', false, 'error', 'MESSAGE_TOO_LONG');
  end if;

  if v_type = 'voice' then
    if v_duration is null or v_duration < 1 or v_duration > 120000 then
      return jsonb_build_object('ok', false, 'error', 'INVALID_MEDIA_DURATION');
    end if;
  else
    v_duration := null;
  end if;

  if p_recipient_id is null or v_sender = p_recipient_id then
    return jsonb_build_object('ok', false, 'error', 'SELF_MESSAGE');
  end if;

  if not exists (select 1 from public.users u where u.id = p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if public.is_user_suspended(v_sender)
     or public.is_user_suspended(p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'ACCOUNT_SUSPENDED');
  end if;

  if public.users_are_blocked(v_sender, p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
  end if;

  v_media_error := public._validate_chat_media_object(
    v_sender,
    v_type,
    v_media_url
  );
  if v_media_error is not null then
    return jsonb_build_object('ok', false, 'error', v_media_error);
  end if;

  if public._message_rate_limit_exceeded(v_sender) then
    return jsonb_build_object(
      'ok', false,
      'error', 'RATE_LIMITED',
      'retry_after_seconds', 60
    );
  end if;

  v_connected := exists (
    select 1
    from public.user_connections uc
    where uc.status = 'accepted'
      and (
        (uc.sender_id = v_sender and uc.receiver_id = p_recipient_id)
        or (uc.sender_id = p_recipient_id and uc.receiver_id = v_sender)
      )
  );

  v_a := least(v_sender, p_recipient_id);
  v_b := greatest(v_sender, p_recipient_id);

  select * into v_conv
  from public.conversations
  where user_a = v_a and user_b = v_b
  for update;

  if not found then
    v_is_new_conv := true;

    insert into public.conversations (user_a, user_b, last_sender_id, unreplied_streak)
    values (v_a, v_b, v_sender, 1)
    returning * into v_conv;
  else
    if v_conv.last_sender_id = v_sender then
      if not v_connected and v_conv.unreplied_streak >= v_gate_limit then
        return jsonb_build_object(
          'ok', false,
          'error', 'REPLY_GATE_LOCKED',
          'unreplied_streak', v_conv.unreplied_streak,
          'unlimited_chat', false
        );
      end if;

      update public.conversations
      set unreplied_streak = unreplied_streak + 1,
          updated_at = now()
      where id = v_conv.id
      returning * into v_conv;
    else
      update public.conversations
      set last_sender_id = v_sender,
          unreplied_streak = 1,
          updated_at = now()
      where id = v_conv.id
      returning * into v_conv;
    end if;
  end if;

  insert into public.messages (
    conversation_id,
    sender_id,
    body,
    message_type,
    media_url,
    media_duration_ms
  )
  values (
    v_conv.id,
    v_sender,
    v_body,
    v_type,
    v_media_url,
    v_duration
  )
  returning id into v_msg_id;

  return jsonb_build_object(
    'ok', true,
    'conversation_id', v_conv.id,
    'message_id', v_msg_id,
    'message_type', v_type,
    'unreplied_streak', v_conv.unreplied_streak,
    'unlimited_chat', v_connected
  );
end;
$$;

-- ===========================================================================
-- 4. Adult-only birth date enforcement on public.users
-- ===========================================================================
create or replace function public.enforce_adult_birth_date()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.birth_date is not null
     and new.birth_date > (current_date - interval '18 years')::date then
    raise exception 'USER_MUST_BE_18' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_adult_birth_date()
  from public, anon, authenticated;

drop trigger if exists users_enforce_adult_birth_date on public.users;
create trigger users_enforce_adult_birth_date
before insert or update of birth_date on public.users
for each row execute function public.enforce_adult_birth_date();

-- ===========================================================================
-- 5. Server-side disposable email enforcement
-- ===========================================================================
create table if not exists public.disposable_email_domains (
  domain text primary key check (domain = lower(domain) and domain <> ''),
  created_at timestamptz not null default now()
);

alter table public.disposable_email_domains enable row level security;
revoke all on table public.disposable_email_domains from public, anon, authenticated;
grant all on table public.disposable_email_domains to service_role;

insert into public.disposable_email_domains (domain) values
  ('10minutemail.com'),
  ('dispostable.com'),
  ('fakeinbox.com'),
  ('getnada.com'),
  ('guerrillamail.com'),
  ('maildrop.cc'),
  ('mailinator.com'),
  ('mailnesia.com'),
  ('mohmal.com'),
  ('sharklasers.com'),
  ('temp-mail.org'),
  ('tempmail.com'),
  ('throwawaymail.com'),
  ('yopmail.com')
on conflict (domain) do nothing;

create or replace function public.is_disposable_email(p_email text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.disposable_email_domains d
    where lower(btrim(coalesce(split_part(p_email, '@', 2), ''))) = d.domain
       or lower(btrim(coalesce(split_part(p_email, '@', 2), ''))) like '%.' || d.domain
  );
$$;

revoke all on function public.is_disposable_email(text)
  from public, anon, authenticated;
grant execute on function public.is_disposable_email(text)
  to service_role;

-- Client-callable pre-flight check (works before the user has a session).
create or replace function public.check_email_allowed(p_email text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_email text := lower(btrim(coalesce(p_email, '')));
begin
  if v_email = ''
     or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    return jsonb_build_object('ok', false, 'error', 'INVALID_EMAIL');
  end if;

  if public.is_disposable_email(v_email) then
    return jsonb_build_object('ok', false, 'error', 'DISPOSABLE_EMAIL');
  end if;

  return jsonb_build_object('ok', true);
end;
$$;

revoke all on function public.check_email_allowed(text) from public;
grant execute on function public.check_email_allowed(text)
  to anon, authenticated, service_role;

-- Hard auth-layer guard for new signups/email changes.
create or replace function public.enforce_non_disposable_auth_email()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if new.email is not null and public.is_disposable_email(new.email) then
    raise exception 'DISPOSABLE_EMAIL_NOT_ALLOWED' using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_non_disposable_auth_email()
  from public, anon, authenticated;

do $$
begin
  if to_regclass('auth.users') is not null then
    execute 'drop trigger if exists lovehub_enforce_non_disposable_email on auth.users';
    execute 'create trigger lovehub_enforce_non_disposable_email '
         || 'before insert or update of email on auth.users '
         || 'for each row execute function public.enforce_non_disposable_auth_email()';
  end if;
end;
$$;

drop trigger if exists users_enforce_non_disposable_email on public.users;
create trigger users_enforce_non_disposable_email
before insert or update of email on public.users
for each row execute function public.enforce_non_disposable_auth_email();

-- ===========================================================================
-- 6. Realtime publication (optional / guarded for local databases)
-- ===========================================================================
do $$
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'messages'
    ) then
      alter publication supabase_realtime add table public.messages;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'conversations'
    ) then
      alter publication supabase_realtime add table public.conversations;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public' and tablename = 'notifications'
    ) then
      alter publication supabase_realtime add table public.notifications;
    end if;
  end if;
end;
$$;

-- Full rows make UPDATE/DELETE Realtime payloads reliable for clients.
alter table public.messages replica identity full;
alter table public.conversations replica identity full;
alter table public.notifications replica identity full;
