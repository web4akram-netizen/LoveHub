-- LoveHub migration 016: audit follow-up hardening.
-- Re-run safe: grants are idempotent and functions are replaced in place with
-- the same signatures.
--
-- Covers:
--   1. Column-level INSERT/UPDATE grants on public.users so authenticated
--      clients can maintain their own profile fields but cannot self-modify
--      protected columns such as is_suspended or phone_verified.
--   2. Server-enforced Reply-Gate of 5 messages in the guarded chat RPCs.
--      The legacy p_reply_gate_limit argument is kept for old clients but is
--      ignored.
--   3. Advisory transaction locks around sender rate-limit checks and
--      first-conversation creation, plus ON CONFLICT re-select for the
--      conversations (user_a, user_b) unique pair.

-- ===========================================================================
-- 1. public.users column privileges
-- ===========================================================================
-- Supabase's default grants include table-level INSERT/UPDATE, which would
-- bypass the RLS policy's column intent and allow self-updating is_suspended,
-- phone_verified, email, is_email_verified, etc. Revoke the table-level
-- privileges and grant only the columns the app actually reads/writes.
revoke insert, update on table public.users from public, anon, authenticated;

grant select (id, full_name, avatar_url)
  on table public.users to authenticated;

grant insert (
  id,
  email,
  is_email_verified,
  full_name,
  birth_date,
  gender,
  bio,
  avatar_url,
  height_cm,
  weight_kg,
  smoking_habit,
  drinking_habit,
  hobbies,
  job_title,
  company,
  income_range,
  hometown,
  current_city,
  hide_income,
  hide_exact_weight
) on table public.users to authenticated;

grant update (
  full_name,
  bio,
  gender,
  birth_date,
  avatar_url,
  lat,
  lng,
  show_online_status,
  hide_approximate_distance,
  height_cm,
  weight_kg,
  smoking_habit,
  drinking_habit,
  hobbies,
  job_title,
  company,
  income_range,
  hometown,
  current_city,
  hide_income,
  hide_exact_weight
) on table public.users to authenticated;

-- Service role keeps its own privileges (created by the platform defaults).
grant all on table public.users to service_role;

-- ===========================================================================
-- 2. Text chat RPC: hard-coded reply gate + advisory locks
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
  v_body text := btrim(coalesce(p_body, ''));
  v_conv public.conversations%rowtype;
  v_is_new_conv boolean := false;
  -- p_reply_gate_limit is intentionally ignored: the 5-message gate is a
  -- server invariant and old clients cannot raise it.
  v_gate_limit constant integer := 5;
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

  -- Serialize the rate-limit count + insert for one sender.
  perform pg_advisory_xact_lock(
    hashtextextended('lovehub:message_rate:' || v_sender::text, 0)
  );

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

  -- Serialize first-conversation creation for the unordered pair.
  perform pg_advisory_xact_lock(
    hashtextextended(
      'lovehub:conversation:' || v_a::text || ':' || v_b::text,
      0
    )
  );

  select * into v_conv
  from public.conversations
  where user_a = v_a and user_b = v_b
  for update;

  if not found then
    insert into public.conversations (
      user_a,
      user_b,
      last_sender_id,
      unreplied_streak
    )
    values (v_a, v_b, v_sender, 1)
    on conflict (user_a, user_b) do nothing
    returning * into v_conv;

    if found then
      v_is_new_conv := true;
    else
      select * into v_conv
      from public.conversations
      where user_a = v_a and user_b = v_b
      for update;

      if not found then
        return jsonb_build_object(
          'ok', false,
          'error', 'CONVERSATION_UNAVAILABLE'
        );
      end if;
    end if;
  end if;

  if not v_is_new_conv then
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

revoke all on function public.send_message_guarded(uuid, text, integer)
  from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;

-- ===========================================================================
-- 3. Media chat RPC: hard-coded reply gate + advisory locks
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
  -- p_reply_gate_limit is intentionally ignored: the 5-message gate is a
  -- server invariant and old clients cannot raise it.
  v_gate_limit constant integer := 5;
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

  -- Serialize the rate-limit count + insert for one sender.
  perform pg_advisory_xact_lock(
    hashtextextended('lovehub:message_rate:' || v_sender::text, 0)
  );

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

  -- Serialize first-conversation creation for the unordered pair.
  perform pg_advisory_xact_lock(
    hashtextextended(
      'lovehub:conversation:' || v_a::text || ':' || v_b::text,
      0
    )
  );

  select * into v_conv
  from public.conversations
  where user_a = v_a and user_b = v_b
  for update;

  if not found then
    insert into public.conversations (
      user_a,
      user_b,
      last_sender_id,
      unreplied_streak
    )
    values (v_a, v_b, v_sender, 1)
    on conflict (user_a, user_b) do nothing
    returning * into v_conv;

    if found then
      v_is_new_conv := true;
    else
      select * into v_conv
      from public.conversations
      where user_a = v_a and user_b = v_b
      for update;

      if not found then
        return jsonb_build_object(
          'ok', false,
          'error', 'CONVERSATION_UNAVAILABLE'
        );
      end if;
    end if;
  end if;

  if not v_is_new_conv then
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

revoke all on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) from public, anon;
grant execute on function public.send_media_message_guarded(
  uuid, text, integer, text, text, integer
) to authenticated, service_role;
