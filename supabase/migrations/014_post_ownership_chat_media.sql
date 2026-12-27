-- LoveHub migration 014: post ownership controls + chat image/voice media.
-- Re-run safe: columns/constraints/indexes are guarded, functions are
-- replaced, and storage/policy creation only runs when the storage schema
-- exists (so local SQL test harnesses without storage still work).

-- ===========================================================================
-- 1. Chat message media columns
-- ===========================================================================
alter table public.messages
  add column if not exists message_type text not null default 'text';

alter table public.messages
  add column if not exists media_url text;

alter table public.messages
  add column if not exists media_duration_ms integer;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'messages_message_type_check'
  ) then
    alter table public.messages
      add constraint messages_message_type_check
      check (message_type in ('text', 'image', 'voice'));
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_media_required_for_media'
  ) then
    alter table public.messages
      add constraint messages_media_required_for_media
      check (
        message_type = 'text'
        or (media_url is not null and char_length(btrim(media_url)) > 0)
      );
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'messages_media_duration_nonnegative'
  ) then
    alter table public.messages
      add constraint messages_media_duration_nonnegative
      check (media_duration_ms is null or media_duration_ms >= 0);
  end if;
end;
$$;

create index if not exists messages_conversation_media_idx
  on public.messages (conversation_id, created_at desc)
  where message_type <> 'text';

-- ===========================================================================
-- 2. Connection-aware text DM RPC
--    Restores the accepted-connection bypass (and unlimited_chat flag) on top
--    of the current suspension/block/reply-gate guards, so connected pairs
--    keep unlimited messages and disconnected pairs return to the 5-message
--    reply limit.
-- ===========================================================================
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
  v_conv public.conversations%rowtype;
  v_is_new_conv boolean := false;
  v_gate_limit integer := greatest(coalesce(p_reply_gate_limit, 5), 1);
  v_msg_id uuid;
  v_connected boolean := false;
begin
  if v_sender is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if v_sender = p_recipient_id then
    return jsonb_build_object('ok', false, 'error', 'SELF_MESSAGE');
  end if;

  if public.is_user_suspended(v_sender)
     or public.is_user_suspended(p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'ACCOUNT_SUSPENDED');
  end if;

  if exists (
    select 1 from public.user_blocks
    where (blocker_id = v_sender and blocked_id = p_recipient_id)
       or (blocker_id = p_recipient_id and blocked_id = v_sender)
  ) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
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
  values (v_conv.id, v_sender, trim(p_body))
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

revoke all on function public.send_message_guarded(uuid, text, integer)
  from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;

-- ===========================================================================
-- 2b. Guarded media message RPC
--    Same block/suspension/unlimited-DM/5-message reply-gate rules as
--    send_message_guarded, but stores an image or voice message with a
--    public chat-media bucket URL. Text messages keep using
--    send_message_guarded (message_type defaults to 'text').
-- ===========================================================================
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
  v_msg_id uuid;
  v_connected boolean := false;
begin
  if v_sender is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if v_type not in ('image', 'voice') then
    return jsonb_build_object('ok', false, 'error', 'INVALID_MEDIA_TYPE');
  end if;

  if v_media_url = ''
     or char_length(v_media_url) > 2048
     or position(
       '/storage/v1/object/public/chat-media/' || v_sender::text || '/'
       in v_media_url
     ) = 0 then
    return jsonb_build_object('ok', false, 'error', 'INVALID_MEDIA_URL');
  end if;

  if char_length(v_body) > 2000 then
    return jsonb_build_object('ok', false, 'error', 'MESSAGE_TOO_LONG');
  end if;

  if v_duration is not null and v_duration < 0 then
    return jsonb_build_object('ok', false, 'error', 'INVALID_MEDIA_DURATION');
  end if;

  if v_body = '' then
    v_body := case when v_type = 'image'
      then '[Photo]'
      else '[Voice message]'
    end;
  end if;

  if v_sender = p_recipient_id then
    return jsonb_build_object('ok', false, 'error', 'SELF_MESSAGE');
  end if;

  if public.is_user_suspended(v_sender)
     or public.is_user_suspended(p_recipient_id) then
    return jsonb_build_object('ok', false, 'error', 'ACCOUNT_SUSPENDED');
  end if;

  if exists (
    select 1 from public.user_blocks
    where (blocker_id = v_sender and blocked_id = p_recipient_id)
       or (blocker_id = p_recipient_id and blocked_id = v_sender)
  ) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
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
    case when v_type = 'voice' then coalesce(v_duration, 0) else null end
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

revoke all on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) from public, anon;
grant execute on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) to authenticated, service_role;

-- ===========================================================================
-- 3. Chat media bucket (public read, owner-folder write)
-- ===========================================================================
do $$
begin
  if exists (
    select 1 from information_schema.tables
    where table_schema = 'storage' and table_name = 'buckets'
  ) then
    insert into storage.buckets (id, name, public)
    values ('chat-media', 'chat-media', true)
    on conflict (id) do update set public = true;
  end if;

  if exists (
    select 1 from information_schema.tables
    where table_schema = 'storage' and table_name = 'objects'
  ) then
    execute 'drop policy if exists "chat_media_public_read" on storage.objects';
    execute 'create policy "chat_media_public_read" on storage.objects '
         || 'for select using (bucket_id = ''chat-media'')';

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

    -- Allow authors to manage images they uploaded for their own posts.
    execute 'drop policy if exists "post_images_owner_update" on storage.objects';
    execute 'create policy "post_images_owner_update" on storage.objects '
         || 'for update to authenticated using ('
         || 'bucket_id = ''post-images'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';

    execute 'drop policy if exists "post_images_owner_delete" on storage.objects';
    execute 'create policy "post_images_owner_delete" on storage.objects '
         || 'for delete to authenticated using ('
         || 'bucket_id = ''post-images'' '
         || 'and (storage.foldername(name))[1] = auth.uid()::text)';
  end if;
end;
$$;

-- ===========================================================================
-- 4. Post edit/delete: only the author can update or delete their own post
-- ===========================================================================
drop policy if exists "posts_update_own" on public.posts;
create policy "posts_update_own" on public.posts
  for update to authenticated
  using (auth.uid() = author_id)
  with check (auth.uid() = author_id);

drop policy if exists "posts_delete_own" on public.posts;
create policy "posts_delete_own" on public.posts
  for delete to authenticated
  using (auth.uid() = author_id);
