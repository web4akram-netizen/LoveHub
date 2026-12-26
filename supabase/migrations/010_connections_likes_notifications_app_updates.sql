-- LoveHub migration 010: reliable connections, post likes, notifications,
-- connections list RPC, and app update configuration.
-- Re-run safe: tables/indexes/triggers/functions are idempotent; policies are
-- dropped before recreate; grants are idempotent.
--
-- Note: migration 009 was the last migration, so this one is numbered 010.

-- ===========================================================================
-- 1. Connection lifecycle hardening (mirrors 008 core + reliable re-request)
-- ===========================================================================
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

alter table public.user_connections enable row level security;

drop policy if exists "user_connections_select_participant"
  on public.user_connections;
create policy "user_connections_select_participant"
  on public.user_connections
  for select to authenticated
  using (auth.uid() = sender_id or auth.uid() = receiver_id);

drop policy if exists "user_connections_insert_sender"
  on public.user_connections;
create policy "user_connections_insert_sender"
  on public.user_connections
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
create policy "user_connections_update_participant"
  on public.user_connections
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
revoke all on table public.user_connections from public;
grant select, insert, update on table public.user_connections
  to authenticated;
grant all on table public.user_connections to service_role;

-- Guard direct writes. Pending rows can only be created/re-requested by the
-- sender on that row; pending rows already pending cannot be hijacked; and an
-- accepted/declined transition must be made by the original receiver.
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
    -- Only the new sender can send/re-request, and an existing pending row
    -- keeps its original direction.
    if new.sender_id <> v_uid then
      raise exception 'FORBIDDEN_CONNECTION_TRANSITION';
    end if;
    if old.status = 'pending'
       and (new.sender_id <> old.sender_id
            or new.receiver_id <> old.receiver_id) then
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

-- Reliable send / re-request RPC. Handles idempotent duplicates, reverse
-- pending requests, declined/disconnected re-requests and unique races.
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
    begin
      insert into public.user_connections (sender_id, receiver_id, status)
      values (v_me, p_target_user_id, 'pending')
      returning * into v_conn;
      v_changed := true;
    exception when unique_violation then
      select * into v_conn
      from public.user_connections
      where (sender_id = v_me and receiver_id = p_target_user_id)
         or (sender_id = p_target_user_id and receiver_id = v_me)
      for update;
      if not found then
        return jsonb_build_object('ok', false, 'error', 'CONFLICT');
      end if;
    end;
  end if;

  if v_conn.status = 'accepted' then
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
    -- declined / disconnected -> clean re-request on the canonical pair row.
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

-- Reliable accept/decline RPC with idempotent "already accepted" handling.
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
    if p_accept is true then
      select * into v_conn
      from public.user_connections
      where status = 'accepted'
        and (
          (sender_id = p_sender_id and receiver_id = v_me)
          or (sender_id = v_me and receiver_id = p_sender_id)
        )
      for update;
      if found then
        return jsonb_build_object(
          'ok', true,
          'status', v_conn.status,
          'connection_id', v_conn.id,
          'sender_id', v_conn.sender_id,
          'receiver_id', v_conn.receiver_id,
          'changed', false
        );
      end if;
    end if;
    return jsonb_build_object('ok', false, 'error', 'REQUEST_NOT_FOUND');
  end if;

  if p_accept is true then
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
    'receiver_id', v_conn.receiver_id,
    'changed', true
  );
end;
$$;

-- Disconnect / unfriend RPC (revokes unlimited chat and resets the gate).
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
      'sender_id', v_me,
      'receiver_id', p_other_user_id,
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
    'sender_id', v_conn.sender_id,
    'receiver_id', v_conn.receiver_id,
    'changed', v_changed
  );
end;
$$;

-- Accepted connections list with privacy-aware online flags.
create or replace function public.get_my_connections()
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  with me as (
    select auth.uid() as id
  ),
  connected as (
    select
      c.id as connection_id,
      u.id as user_id,
      u.full_name,
      u.avatar_url,
      (u.show_online_status
        and u.last_active_at > now() - interval '5 minutes') as is_online,
      c.updated_at as connected_at
    from public.user_connections c
    cross join me
    join public.users u
      on u.id = case
        when c.sender_id = me.id then c.receiver_id
        else c.sender_id
      end
    where c.status = 'accepted'
      and (c.sender_id = me.id or c.receiver_id = me.id)
      and not exists (
        select 1
        from public.user_blocks b
        where (b.blocker_id = me.id and b.blocked_id = u.id)
           or (b.blocker_id = u.id and b.blocked_id = me.id)
      )
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'connection_id', c.connection_id,
        'user_id', c.user_id,
        'full_name', c.full_name,
        'avatar_url', c.avatar_url,
        'is_online', c.is_online,
        'connected_at', c.connected_at
      )
      order by c.is_online desc, c.full_name asc
    ),
    '[]'::jsonb
  )
  from connected c;
$$;

revoke all on function public.send_connection_request(uuid)
  from public, anon;
grant execute on function public.send_connection_request(uuid)
  to authenticated, service_role;

revoke all on function public.respond_connection_request(uuid, boolean)
  from public, anon;
grant execute on function public.respond_connection_request(uuid, boolean)
  to authenticated, service_role;

revoke all on function public.disconnect_user_connection(uuid)
  from public, anon;
grant execute on function public.disconnect_user_connection(uuid)
  to authenticated, service_role;

revoke all on function public.get_my_connections()
  from public, anon;
grant execute on function public.get_my_connections()
  to authenticated, service_role;

-- ===========================================================================
-- 2. Post likes (authenticated, respects blocks)
-- ===========================================================================
create table if not exists public.post_likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create index if not exists post_likes_user_id_idx
  on public.post_likes (user_id);
create index if not exists post_likes_post_id_idx
  on public.post_likes (post_id);

alter table public.post_likes enable row level security;

drop policy if exists "post_likes_select_visible" on public.post_likes;
create policy "post_likes_select_visible" on public.post_likes
  for select to authenticated
  using (
    not exists (
      select 1
      from public.user_blocks b
      where (b.blocker_id = auth.uid() and b.blocked_id = user_id)
         or (b.blocker_id = user_id and b.blocked_id = auth.uid())
    )
  );

drop policy if exists "post_likes_insert_own" on public.post_likes;
create policy "post_likes_insert_own" on public.post_likes
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists (
      select 1
      from public.posts p
      where p.id = post_id
        and not exists (
          select 1
          from public.user_blocks b
          where (b.blocker_id = auth.uid() and b.blocked_id = p.author_id)
             or (b.blocker_id = p.author_id and b.blocked_id = auth.uid())
        )
    )
  );

drop policy if exists "post_likes_delete_own" on public.post_likes;
create policy "post_likes_delete_own" on public.post_likes
  for delete to authenticated
  using (user_id = auth.uid());

revoke all on table public.post_likes from anon;
revoke all on table public.post_likes from public;
grant select, insert, delete on table public.post_likes to authenticated;
grant all on table public.post_likes to service_role;

-- ===========================================================================
-- 3. Notifications center
-- ===========================================================================
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  actor_id uuid references public.users(id) on delete set null,
  type text not null check (
    type in (
      'like',
      'connection_request',
      'connection_accepted',
      'message',
      'system'
    )
  ),
  entity_id uuid,
  title text not null default '',
  body text not null default '',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists notifications_user_created_idx
  on public.notifications (user_id, created_at desc);
create index if not exists notifications_user_unread_idx
  on public.notifications (user_id, is_read);

alter table public.notifications enable row level security;

drop policy if exists "notifications_select_own" on public.notifications;
create policy "notifications_select_own" on public.notifications
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "notifications_update_own" on public.notifications;
create policy "notifications_update_own" on public.notifications
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "notifications_delete_own" on public.notifications;
create policy "notifications_delete_own" on public.notifications
  for delete to authenticated
  using (auth.uid() = user_id);

revoke all on table public.notifications from anon;
revoke all on table public.notifications from public;
grant select, update, delete on table public.notifications to authenticated;
grant all on table public.notifications to service_role;

-- Internal helper: display name for notification titles.
create or replace function public._notification_display_name(p_user_id uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    nullif(btrim(u.full_name), ''),
    'LoveHub member'
  )
  from public.users u
  where u.id = p_user_id;
$$;

revoke all on function public._notification_display_name(uuid)
  from public, anon, authenticated;

-- 3a. Like notification (and cleanup on unlike).
create or replace function public.notify_post_like()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_author_id uuid;
  v_actor_name text;
begin
  select p.author_id into v_author_id
  from public.posts p
  where p.id = new.post_id;

  if v_author_id is null or v_author_id = new.user_id then
    return new;
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = new.user_id and b.blocked_id = v_author_id)
       or (b.blocker_id = v_author_id and b.blocked_id = new.user_id)
  ) then
    return new;
  end if;

  v_actor_name := public._notification_display_name(new.user_id);

  insert into public.notifications (
    user_id, actor_id, type, entity_id, title, body
  )
  values (
    v_author_id,
    new.user_id,
    'like',
    new.post_id,
    v_actor_name,
    'liked your post'
  );

  return new;
end;
$$;

create or replace function public.cleanup_post_like_notification()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_author_id uuid;
begin
  select p.author_id into v_author_id
  from public.posts p
  where p.id = old.post_id;

  if v_author_id is not null and v_author_id <> old.user_id then
    delete from public.notifications
    where user_id = v_author_id
      and actor_id = old.user_id
      and type = 'like'
      and entity_id = old.post_id;
  end if;

  return old;
end;
$$;

-- 3b. Connection request notification (new request or re-request).
create or replace function public.notify_connection_request()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_actor_name text;
begin
  if new.status <> 'pending' then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.status = 'pending'
       and old.sender_id = new.sender_id
       and old.receiver_id = new.receiver_id then
      return new;
    end if;
  end if;

  if new.sender_id = new.receiver_id then
    return new;
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = new.sender_id and b.blocked_id = new.receiver_id)
       or (b.blocker_id = new.receiver_id and b.blocked_id = new.sender_id)
  ) then
    return new;
  end if;

  v_actor_name := public._notification_display_name(new.sender_id);

  insert into public.notifications (
    user_id, actor_id, type, entity_id, title, body
  )
  values (
    new.receiver_id,
    new.sender_id,
    'connection_request',
    new.id,
    v_actor_name,
    'sent you a connection request'
  );

  return new;
end;
$$;

-- 3c. Connection accepted notification (to the original requester).
create or replace function public.notify_connection_accepted()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_actor uuid;
  v_target uuid;
  v_actor_name text;
begin
  if new.status <> 'accepted' or old.status = 'accepted' then
    return new;
  end if;

  v_actor := coalesce(auth.uid(), new.receiver_id);
  if v_actor <> new.sender_id and v_actor <> new.receiver_id then
    v_actor := new.receiver_id;
  end if;

  v_target := case
    when v_actor = new.sender_id then new.receiver_id
    else new.sender_id
  end;

  if v_target is null or v_target = v_actor then
    return new;
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = v_actor and b.blocked_id = v_target)
       or (b.blocker_id = v_target and b.blocked_id = v_actor)
  ) then
    return new;
  end if;

  v_actor_name := public._notification_display_name(v_actor);

  insert into public.notifications (
    user_id, actor_id, type, entity_id, title, body
  )
  values (
    v_target,
    v_actor,
    'connection_accepted',
    new.id,
    v_actor_name,
    'accepted your connection request'
  );

  return new;
end;
$$;

-- 3d. New message notification (to the other conversation participant).
create or replace function public.notify_new_message()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_other uuid;
  v_sender_name text;
  v_preview text;
begin
  select case
    when c.user_a = new.sender_id then c.user_b
    else c.user_a
  end
  into v_other
  from public.conversations c
  where c.id = new.conversation_id;

  if v_other is null or v_other = new.sender_id then
    return new;
  end if;

  if exists (
    select 1
    from public.user_blocks b
    where (b.blocker_id = new.sender_id and b.blocked_id = v_other)
       or (b.blocker_id = v_other and b.blocked_id = new.sender_id)
  ) then
    return new;
  end if;

  v_sender_name := public._notification_display_name(new.sender_id);
  v_preview := left(btrim(coalesce(new.body, '')), 140);

  insert into public.notifications (
    user_id, actor_id, type, entity_id, title, body
  )
  values (
    v_other,
    new.sender_id,
    'message',
    new.conversation_id,
    v_sender_name,
    case when v_preview = '' then 'sent you a message' else v_preview end
  );

  return new;
end;
$$;

revoke all on function public.notify_post_like()
  from public, anon, authenticated;
revoke all on function public.cleanup_post_like_notification()
  from public, anon, authenticated;
revoke all on function public.notify_connection_request()
  from public, anon, authenticated;
revoke all on function public.notify_connection_accepted()
  from public, anon, authenticated;
revoke all on function public.notify_new_message()
  from public, anon, authenticated;

drop trigger if exists post_likes_notify_insert on public.post_likes;
create trigger post_likes_notify_insert
after insert on public.post_likes
for each row execute function public.notify_post_like();

drop trigger if exists post_likes_notify_delete on public.post_likes;
create trigger post_likes_notify_delete
after delete on public.post_likes
for each row execute function public.cleanup_post_like_notification();

drop trigger if exists user_connections_notify_request
  on public.user_connections;
create trigger user_connections_notify_request
after insert or update of status, sender_id, receiver_id
on public.user_connections
for each row execute function public.notify_connection_request();

drop trigger if exists user_connections_notify_accepted
  on public.user_connections;
create trigger user_connections_notify_accepted
after update of status on public.user_connections
for each row execute function public.notify_connection_accepted();

drop trigger if exists messages_notify_insert on public.messages;
create trigger messages_notify_insert
after insert on public.messages
for each row execute function public.notify_new_message();

-- ===========================================================================
-- 4. App update config (readable by anon + authenticated)
-- ===========================================================================
create table if not exists public.app_config (
  id integer primary key default 1 check (id = 1),
  latest_version text not null default '0.1.0',
  min_supported_version text not null default '0.1.0',
  apk_download_url text not null default '',
  release_notes text not null default '',
  is_active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.app_versions (
  id uuid primary key default gen_random_uuid(),
  platform text not null default 'android',
  version text not null default '0.1.0',
  latest_version text not null default '0.1.0',
  min_supported_version text not null default '0.1.0',
  apk_download_url text not null default '',
  release_notes text not null default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (platform, version)
);

alter table public.app_config enable row level security;
alter table public.app_versions enable row level security;

drop policy if exists "app_config_read_all" on public.app_config;
create policy "app_config_read_all" on public.app_config
  for select to anon, authenticated
  using (is_active = true);

drop policy if exists "app_versions_read_all" on public.app_versions;
create policy "app_versions_read_all" on public.app_versions
  for select to anon, authenticated
  using (is_active = true);

revoke all on table public.app_config from public, anon, authenticated;
grant select on table public.app_config to anon, authenticated;
grant all on table public.app_config to service_role;

revoke all on table public.app_versions from public, anon, authenticated;
grant select on table public.app_versions to anon, authenticated;
grant all on table public.app_versions to service_role;

insert into public.app_config (
  id,
  latest_version,
  min_supported_version,
  apk_download_url,
  release_notes,
  is_active
)
values (
  1,
  '0.1.0',
  '0.1.0',
  '',
  'Initial LoveHub release.',
  true
)
on conflict (id) do nothing;

insert into public.app_versions (
  platform,
  version,
  latest_version,
  min_supported_version,
  apk_download_url,
  release_notes,
  is_active
)
values (
  'android',
  '0.1.0',
  '0.1.0',
  '0.1.0',
  '',
  'Initial LoveHub release.',
  true
)
on conflict (platform, version) do nothing;
