-- LoveHub migration 008: connection lifecycle + unlimited chat for accepted pairs.
-- Re-run safe: table/index/trigger/function creation is idempotent; policies are
-- dropped before recreate; grants are idempotent.
--
-- Lifecycle (source of truth in DB):
--   none / pending / declined / disconnected -> 5-message Reply-Gate applies.
--   accepted -> unlimited messages for that pair (reply-gate bypassed).
-- A declined/disconnected pair keeps the same canonical row and can cleanly
-- transition back to 'pending' (re-request) and later 'accepted' again.
--
-- Note: migration 007 already exists (nearby_users_age_gender), so this
-- lifecycle migration is numbered 008.

-- 1. Canonical connection table (one row per unordered pair)
create table if not exists public.user_connections (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.users(id) on delete cascade,
  receiver_id uuid not null references public.users(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'disconnected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint user_connections_no_self check (sender_id <> receiver_id)
);

create unique index if not exists user_connections_pair_uidx
  on public.user_connections (
    least(sender_id, receiver_id),
    greatest(sender_id, receiver_id)
  );

create index if not exists user_connections_receiver_status_idx
  on public.user_connections (receiver_id, status);

-- 2. RLS: participants can read; sender sends/re-requests; receiver responds;
--    either participant can disconnect. Direct writes are further guarded by
--    the trigger below, and the app uses the SECURITY DEFINER RPCs.
alter table public.user_connections enable row level security;

drop policy if exists "user_connections_select_participant"
  on public.user_connections;
create policy "user_connections_select_participant" on public.user_connections
  for select to authenticated
  using (auth.uid() = sender_id or auth.uid() = receiver_id);

drop policy if exists "user_connections_insert_sender"
  on public.user_connections;
create policy "user_connections_insert_sender" on public.user_connections
  for insert to authenticated
  with check (
    auth.uid() = sender_id
    and sender_id <> receiver_id
    and status = 'pending'
    and not exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = auth.uid() and b.blocked_id = receiver_id)
         or (b.blocker_id = receiver_id and b.blocked_id = auth.uid())
    )
  );

drop policy if exists "user_connections_update_participant"
  on public.user_connections;
create policy "user_connections_update_participant" on public.user_connections
  for update to authenticated
  using (auth.uid() = sender_id or auth.uid() = receiver_id)
  with check (
    sender_id <> receiver_id
    and (
      (auth.uid() = sender_id and status in ('pending', 'disconnected'))
      or (
        auth.uid() = receiver_id
        and status in ('accepted', 'declined', 'disconnected')
      )
    )
    and (
      status <> 'pending'
      or not exists (
        select 1
        from public.user_blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = receiver_id)
           or (b.blocker_id = receiver_id and b.blocked_id = auth.uid())
      )
    )
  );

revoke all on table public.user_connections from anon;
grant select, insert, update on table public.user_connections to authenticated;
grant all on table public.user_connections to service_role;

-- 3. Update guard: blocks fabricated transitions even if a client writes the
--    table directly. RPC calls carry the caller's auth.uid() too.
create or replace function public.guard_user_connection_update()
returns trigger
language plpgsql
security invoker
set search_path = public, auth
as $$
declare
  v_uid uuid := auth.uid();
begin
  if new.sender_id = new.receiver_id then
    raise exception 'INVALID_CONNECTION';
  end if;

  if v_uid is null then
    new.updated_at := now();
    return new;
  end if;

  if new.status in ('accepted', 'declined') then
    if old.status <> 'pending'
       or old.receiver_id <> v_uid
       or new.sender_id <> old.sender_id
       or new.receiver_id <> old.receiver_id then
      raise exception 'FORBIDDEN_CONNECTION_TRANSITION';
    end if;
    if new.status = 'accepted' and exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = v_uid and b.blocked_id = old.sender_id)
         or (b.blocker_id = old.sender_id and b.blocked_id = v_uid)
    ) then
      raise exception 'BLOCKED';
    end if;
  elsif new.status = 'pending' then
    -- Only the new sender can send/re-request.
    if new.sender_id <> v_uid then
      raise exception 'FORBIDDEN_CONNECTION_TRANSITION';
    end if;
  elsif new.status = 'disconnected' then
    -- Either participant can unfriend/disconnect.
    if v_uid <> old.sender_id and v_uid <> old.receiver_id then
      raise exception 'FORBIDDEN_CONNECTION_TRANSITION';
    end if;
  end if;

  new.updated_at := now();
  return new;
end;
$$;

revoke all on function public.guard_user_connection_update()
  from public, anon, authenticated;

drop trigger if exists user_connections_guard_update
  on public.user_connections;
create trigger user_connections_guard_update
before update on public.user_connections
for each row execute function public.guard_user_connection_update();

-- 4. RPC: send / re-request a connection request
create or replace function public.send_connection_request(p_target_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_conn public.user_connections%rowtype;
  v_changed boolean := false;
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if p_target_user_id is null or p_target_user_id = v_me then
    return jsonb_build_object('ok', false, 'error', 'SELF_CONNECTION');
  end if;

  if not exists (
    select 1 from public.users u where u.id = p_target_user_id
  ) then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = v_me and b.blocked_id = p_target_user_id)
       or (b.blocker_id = p_target_user_id and b.blocked_id = v_me)
  ) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
  end if;

  -- Serialize pair mutations so the unique pair index can never race.
  perform pg_advisory_xact_lock(hashtextextended(
    least(v_me::text, p_target_user_id::text) || ':' ||
    greatest(v_me::text, p_target_user_id::text),
    0
  ));

  select * into v_conn
  from public.user_connections
  where (sender_id = v_me and receiver_id = p_target_user_id)
     or (sender_id = p_target_user_id and receiver_id = v_me)
  for update;

  if not found then
    insert into public.user_connections (sender_id, receiver_id, status)
    values (v_me, p_target_user_id, 'pending')
    returning * into v_conn;
    v_changed := true;
  elsif v_conn.status = 'accepted' then
    return jsonb_build_object(
      'ok', true,
      'status', v_conn.status,
      'connection_id', v_conn.id,
      'sender_id', v_conn.sender_id,
      'receiver_id', v_conn.receiver_id,
      'changed', false
    );
  elsif v_conn.status = 'pending' then
    -- Idempotent: a pending request already exists in one direction.
    return jsonb_build_object(
      'ok', true,
      'status', v_conn.status,
      'connection_id', v_conn.id,
      'sender_id', v_conn.sender_id,
      'receiver_id', v_conn.receiver_id,
      'changed', false
    );
  else
    -- declined / disconnected -> cleanly re-request as pending on same row.
    update public.user_connections
    set sender_id = v_me,
        receiver_id = p_target_user_id,
        status = 'pending',
        updated_at = now()
    where id = v_conn.id
    returning * into v_conn;
    v_changed := true;
  end if;

  return jsonb_build_object(
    'ok', true,
    'status', v_conn.status,
    'connection_id', v_conn.id,
    'sender_id', v_conn.sender_id,
    'receiver_id', v_conn.receiver_id,
    'changed', v_changed
  );
end;
$$;

-- 5. RPC: receiver accepts or declines a pending request
create or replace function public.respond_connection_request(
  p_sender_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_conn public.user_connections%rowtype;
  v_new_status text;
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if p_sender_id is null or p_sender_id = v_me then
    return jsonb_build_object('ok', false, 'error', 'SELF_CONNECTION');
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    least(v_me::text, p_sender_id::text) || ':' ||
    greatest(v_me::text, p_sender_id::text),
    0
  ));

  select * into v_conn
  from public.user_connections
  where sender_id = p_sender_id
    and receiver_id = v_me
    and status = 'pending'
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'REQUEST_NOT_FOUND');
  end if;

  if p_accept = true then
    if exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = v_me and b.blocked_id = p_sender_id)
         or (b.blocker_id = p_sender_id and b.blocked_id = v_me)
    ) then
      return jsonb_build_object('ok', false, 'error', 'BLOCKED');
    end if;
    v_new_status := 'accepted';
  else
    v_new_status := 'declined';
  end if;

  update public.user_connections
  set status = v_new_status,
      updated_at = now()
  where id = v_conn.id
  returning * into v_conn;

  return jsonb_build_object(
    'ok', true,
    'status', v_conn.status,
    'connection_id', v_conn.id,
    'sender_id', v_conn.sender_id,
    'receiver_id', v_conn.receiver_id
  );
end;
$$;

-- 6. RPC: disconnect / unfriend (revokes unlimited chat)
create or replace function public.disconnect_user_connection(
  p_other_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_conn public.user_connections%rowtype;
  v_was_accepted boolean := false;
  v_changed boolean := false;
  v_a uuid;
  v_b uuid;
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if p_other_user_id is null or p_other_user_id = v_me then
    return jsonb_build_object('ok', false, 'error', 'SELF_CONNECTION');
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    least(v_me::text, p_other_user_id::text) || ':' ||
    greatest(v_me::text, p_other_user_id::text),
    0
  ));

  select * into v_conn
  from public.user_connections
  where (sender_id = v_me and receiver_id = p_other_user_id)
     or (sender_id = p_other_user_id and receiver_id = v_me)
  for update;

  if not found then
    return jsonb_build_object(
      'ok', true,
      'status', 'disconnected',
      'changed', false
    );
  end if;

  v_was_accepted := v_conn.status = 'accepted';

  if v_conn.status <> 'disconnected' then
    update public.user_connections
    set status = 'disconnected',
        updated_at = now()
    where id = v_conn.id
    returning * into v_conn;
    v_changed := true;
  end if;

  if v_was_accepted then
    -- Revoke unlimited chat cleanly: give the pair a fresh 5-message gate.
    v_a := least(v_me, p_other_user_id);
    v_b := greatest(v_me, p_other_user_id);
    update public.conversations
    set last_sender_id = null,
        unreplied_streak = 0,
        updated_at = now()
    where user_a = v_a and user_b = v_b;
  end if;

  return jsonb_build_object(
    'ok', true,
    'status', v_conn.status,
    'connection_id', v_conn.id,
    'changed', v_changed
  );
end;
$$;

-- 7. RPC: send_message_guarded now bypasses the reply gate only when the pair
--    has an active 'accepted' connection; all other states enforce 5 messages.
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

  -- Block check (either direction)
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
      -- Recipient replied: reset streak and start this sender's new run at 1.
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

-- 8. Function execution grants (authenticated only)
revoke all on function public.send_connection_request(uuid) from public, anon;
grant execute on function public.send_connection_request(uuid)
  to authenticated, service_role;

revoke all on function public.respond_connection_request(uuid, boolean)
  from public, anon;
grant execute on function public.respond_connection_request(uuid, boolean)
  to authenticated, service_role;

revoke all on function public.disconnect_user_connection(uuid) from public, anon;
grant execute on function public.disconnect_user_connection(uuid)
  to authenticated, service_role;

revoke all on function public.send_message_guarded(uuid, text, integer)
  from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;
