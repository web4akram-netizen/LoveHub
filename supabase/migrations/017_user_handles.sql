-- LoveHub migration 017: unique User ID (handle) + display username support.
-- Re-run safe: column/triggers/indexes are guarded, backfill only touches
-- missing/invalid handles, and functions are replaced in place.
--
-- Rules:
--   * public.users.id stays the auth UUID primary key used by every FK/RLS.
--   * public.users.handle is a unique, case-insensitive User ID normalized to
--     lowercase [a-z0-9._] with length 3-24.
--   * full_name remains the display name shown alongside @handle.
--   * Existing users are backfilled with a deterministic safe handle.

-- ===========================================================================
-- 1. Column, validation, uniqueness and default assignment
-- ===========================================================================
alter table public.users add column if not exists handle text;

-- Existing bad/mixed-case values are normalized or cleared before backfill.
update public.users
set handle = lower(btrim(handle))
where handle is not null
  and handle <> lower(btrim(handle));

update public.users
set handle = null
where handle is not null
  and handle !~ '^[a-z0-9._]{3,24}$';

-- Backfill missing handles without changing any already-valid handle.
do $$
declare
  r record;
  base text;
  candidate text;
  suffix int;
begin
  for r in
    select id, full_name
    from public.users
    where handle is null
    order by id
  loop
    base := left(
      regexp_replace(lower(coalesce(r.full_name, '')), '[^a-z0-9._]+', '', 'g'),
      24
    );
    if length(base) < 3 then
      base := 'user_' || substr(replace(r.id::text, '-', ''), 1, 8);
    end if;
    candidate := base;
    suffix := 1;
    while exists (
      select 1 from public.users u
      where lower(u.handle) = candidate and u.id <> r.id
    ) loop
      suffix := suffix + 1;
      candidate := left(base, 24 - length(suffix::text) - 1)
        || '_' || suffix::text;
    end loop;
    update public.users set handle = candidate where id = r.id;
  end loop;
end
$$;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'users_handle_format'
      and conrelid = 'public.users'::regclass
  ) then
    alter table public.users
      add constraint users_handle_format
      check (handle ~ '^[a-z0-9._]{3,24}$');
  end if;
end
$$;

create unique index if not exists users_handle_lower_key
  on public.users (lower(handle));

-- Normalize/lowercase explicit handles and assign a unique default for
-- legacy client inserts that do not send a handle yet.
create or replace function public.prepare_user_handle()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base text;
  candidate text;
  suffix int := 1;
begin
  if tg_op = 'INSERT' and (new.handle is null or btrim(new.handle) = '') then
    base := left(
      regexp_replace(
        lower(coalesce(new.full_name, '')),
        '[^a-z0-9._]+',
        '',
        'g'
      ),
      24
    );
    if length(base) < 3 then
      base := 'user_' || substr(replace(new.id::text, '-', ''), 1, 8);
    end if;
    candidate := base;
    while exists (
      select 1 from public.users u where lower(u.handle) = candidate
    ) loop
      suffix := suffix + 1;
      candidate := left(base, 24 - length(suffix::text) - 1)
        || '_' || suffix::text;
    end loop;
    new.handle := candidate;
  elsif new.handle is not null then
    new.handle := lower(btrim(new.handle));
  end if;
  return new;
end;
$$;

revoke all on function public.prepare_user_handle()
  from public, anon, authenticated;

drop trigger if exists users_prepare_handle on public.users;
create trigger users_prepare_handle
before insert or update on public.users
for each row execute function public.prepare_user_handle();

alter table public.users alter column handle set not null;

-- Keep 016's column-level intent: authenticated can read own/public handles
-- and edit their own handle, but still cannot touch protected columns.
grant select (handle) on table public.users to authenticated;
grant insert (handle) on table public.users to authenticated;
grant update (handle) on table public.users to authenticated;

-- ===========================================================================
-- 2. Server-side handle availability check + setter RPCs
-- ===========================================================================
create or replace function public.check_handle_available(p_handle text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_handle text := lower(btrim(coalesce(p_handle, '')));
  v_me uuid := auth.uid();
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;
  if v_handle !~ '^[a-z0-9._]{3,24}$' then
    return jsonb_build_object(
      'ok', true,
      'available', false,
      'handle', v_handle,
      'error', 'INVALID_HANDLE'
    );
  end if;
  if exists (
    select 1
    from public.users u
    where lower(u.handle) = v_handle
      and u.id <> v_me
  ) then
    return jsonb_build_object(
      'ok', true,
      'available', false,
      'handle', v_handle,
      'error', 'HANDLE_TAKEN'
    );
  end if;
  return jsonb_build_object(
    'ok', true,
    'available', true,
    'handle', v_handle
  );
end;
$$;

revoke all on function public.check_handle_available(text)
  from public, anon;
grant execute on function public.check_handle_available(text)
  to authenticated, service_role;

create or replace function public.set_my_handle(p_handle text)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_handle text := lower(btrim(coalesce(p_handle, '')));
  v_me uuid := auth.uid();
begin
  if v_me is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;
  if v_handle !~ '^[a-z0-9._]{3,24}$' then
    return jsonb_build_object('ok', false, 'error', 'INVALID_HANDLE');
  end if;
  begin
    update public.users
    set handle = v_handle
    where id = v_me;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'error', 'HANDLE_TAKEN');
  end;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;
  return jsonb_build_object('ok', true, 'handle', v_handle);
end;
$$;

revoke all on function public.set_my_handle(text) from public, anon;
grant execute on function public.set_my_handle(text)
  to authenticated, service_role;

-- ===========================================================================
-- 3. Return handle from public profile, connections and chat summary RPCs
-- ===========================================================================
create or replace function public.get_public_profile(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  select jsonb_build_object(
    'id', u.id,
    'handle', coalesce(u.handle, ''),
    'full_name', u.full_name,
    'avatar_url', u.avatar_url,
    'bio', u.bio,
    'gender', u.gender,
    'birth_date', u.birth_date,
    'is_online',
    (u.show_online_status and u.last_active_at > now() - interval '5 minutes'),
    'height_cm', u.height_cm,
    'weight_kg',
    case when u.hide_exact_weight then null else u.weight_kg end,
    'smoking_habit', u.smoking_habit,
    'drinking_habit', u.drinking_habit,
    'hobbies', coalesce(u.hobbies, '{}'::text[]),
    'job_title', u.job_title,
    'company', u.company,
    'income_range',
    case when u.hide_income then null else u.income_range end,
    'hometown', u.hometown,
    'current_city', u.current_city
  )
  from public.users u
  where u.id = p_user_id
    and (
      p_user_id = auth.uid()
      or not exists (
        select 1
        from public.user_blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = u.id)
           or (b.blocker_id = u.id and b.blocked_id = auth.uid())
      )
    );
$$;

revoke all on function public.get_public_profile(uuid) from public, anon;
grant execute on function public.get_public_profile(uuid)
  to authenticated, service_role;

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
      u.handle,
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
        'handle', coalesce(c.handle, ''),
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

revoke all on function public.get_my_connections()
  from public, anon;
grant execute on function public.get_my_connections()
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
        'other_user_handle', coalesce(u.handle, ''),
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
      coalesce(u.handle, '') as sender_handle,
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
        'sender_handle', lu.sender_handle,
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

notify pgrst, 'reload schema';
