-- LoveHub migration 011: saved posts + admin control center.
-- Re-run safe: tables/columns/indexes use IF NOT EXISTS, policies dropped before
-- recreate, functions replaced in-place and grants are idempotent.
--
-- 1. Saved posts are private per user (public.saved_posts).
-- 2. Reports gain moderation status / notes / reviewer fields.
-- 3. Users gain `is_suspended` (admin block) fields; admin access is locked
--    server-side to the confirmed email `web4akram@gmail.com`.
-- 4. Moderation RPCs let the admin list users/reports, inspect full user
--    details (including location), block/unblock accounts, update reports and
--    remove individual posts.

-- ===========================================================================
-- 0. Account suspension columns (needed by helper + policies below)
-- ===========================================================================
alter table public.users
  add column if not exists is_suspended boolean not null default false,
  add column if not exists suspended_at timestamptz,
  add column if not exists suspended_reason text not null default '';

create index if not exists users_last_active_idx
  on public.users (last_active_at desc);

-- Server-side helper used by saved_posts policies below; defined before the
-- policies that reference it so fresh databases apply cleanly.
create or replace function public.is_user_suspended(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select u.is_suspended from public.users u where u.id = p_user_id),
    false
  );
$$;

revoke all on function public.is_user_suspended(uuid) from public, anon;
grant execute on function public.is_user_suspended(uuid)
  to authenticated, service_role;

-- ===========================================================================
-- 1. Saved posts
-- ===========================================================================
create table if not exists public.saved_posts (
  user_id uuid not null references public.users(id) on delete cascade,
  post_id uuid not null references public.posts(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, post_id)
);

create index if not exists saved_posts_user_created_idx
  on public.saved_posts (user_id, created_at desc);
create index if not exists saved_posts_post_idx
  on public.saved_posts (post_id);

alter table public.saved_posts enable row level security;

drop policy if exists "saved_posts_select_own" on public.saved_posts;
create policy "saved_posts_select_own" on public.saved_posts
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "saved_posts_insert_own" on public.saved_posts;
create policy "saved_posts_insert_own" on public.saved_posts
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and not public.is_user_suspended(auth.uid())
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

drop policy if exists "saved_posts_delete_own" on public.saved_posts;
create policy "saved_posts_delete_own" on public.saved_posts
  for delete to authenticated
  using (user_id = auth.uid());

revoke all on table public.saved_posts from public, anon, authenticated;
grant select, insert, delete on table public.saved_posts to authenticated;
grant all on table public.saved_posts to service_role;

-- ===========================================================================
-- 2. Reports moderation + user suspension fields
-- ===========================================================================
alter table public.reports
  add column if not exists status text not null default 'open',
  add column if not exists admin_note text not null default '',
  add column if not exists reviewed_at timestamptz,
  add column if not exists reviewed_by uuid references public.users(id)
    on delete set null;

alter table public.reports
  drop constraint if exists reports_status_check;
alter table public.reports
  add constraint reports_status_check
  check (status in ('open', 'reviewed', 'resolved', 'dismissed'));

create index if not exists reports_status_created_idx
  on public.reports (status, created_at desc);
create index if not exists reports_reported_idx
  on public.reports (reported_id);

-- ===========================================================================
-- 3. Admin helpers + hardened policies
-- ===========================================================================
create or replace function public.is_lovehub_admin()
returns boolean
language sql
stable
security definer
set search_path = public, auth
as $$
  select exists (
    select 1
    from auth.users u
    where u.id = auth.uid()
      and lower(btrim(coalesce(u.email, ''))) = 'web4akram@gmail.com'
      and u.email_confirmed_at is not null
  );
$$;

revoke all on function public.is_lovehub_admin() from public, anon;
grant execute on function public.is_lovehub_admin()
  to authenticated, service_role;

-- Suspended accounts are hidden from the feed and cannot publish/like/save.
drop policy if exists "posts_select_auth" on public.posts;
create policy "posts_select_auth" on public.posts
  for select to authenticated
  using (not public.is_user_suspended(author_id));

drop policy if exists "posts_insert_own" on public.posts;
create policy "posts_insert_own" on public.posts
  for insert to authenticated
  with check (
    auth.uid() = author_id
    and not public.is_user_suspended(auth.uid())
  );

drop policy if exists "post_likes_insert_own" on public.post_likes;
create policy "post_likes_insert_own" on public.post_likes
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and not public.is_user_suspended(auth.uid())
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

-- ===========================================================================
-- 4. Guarded RPC updates (suspension aware)
-- ===========================================================================
-- Discover list: same blocks/privacy/distance rules as migration 009, plus
-- suspended accounts are excluded.
create or replace function public.nearby_users()
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  with me as (
    select u.id, u.lat, u.lng
    from public.users u
    where u.id = auth.uid()
  ),
  candidates as (
    select
      u.id,
      u.full_name,
      u.avatar_url,
      u.bio,
      u.gender,
      u.birth_date,
      (u.show_online_status and u.last_active_at > now() - interval '5 minutes') as is_online,
      u.hide_approximate_distance,
      u.height_cm,
      u.weight_kg,
      u.hide_exact_weight,
      u.smoking_habit,
      u.drinking_habit,
      coalesce(u.hobbies, '{}'::text[]) as hobbies,
      u.job_title,
      u.company,
      u.income_range,
      u.hide_income,
      u.hometown,
      u.current_city,
      case
        when m.lat is null or m.lng is null or u.lat is null or u.lng is null then null
        else 6371.0 * 2 * asin(sqrt(least(1.0,
          power(sin(radians(u.lat - m.lat) / 2), 2) +
          cos(radians(m.lat)) * cos(radians(u.lat)) *
          power(sin(radians(u.lng - m.lng) / 2), 2)
        )))
      end as distance_raw
    from public.users u
    cross join me m
    where u.id <> m.id
      and not u.is_suspended
      and not exists (
        select 1
        from public.user_blocks b
        where (b.blocker_id = m.id and b.blocked_id = u.id)
           or (b.blocker_id = u.id and b.blocked_id = m.id)
      )
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', c.id,
        'full_name', c.full_name,
        'avatar_url', c.avatar_url,
        'bio', c.bio,
        'gender', c.gender,
        'birth_date', c.birth_date,
        'is_online', c.is_online,
        'hide_approximate_distance', c.hide_approximate_distance,
        'distance_km',
        case
          when c.hide_approximate_distance or c.distance_raw is null then null
          else round(c.distance_raw::numeric, 1)::double precision
        end,
        'height_cm', c.height_cm,
        'weight_kg',
        case when c.hide_exact_weight then null else c.weight_kg end,
        'smoking_habit', c.smoking_habit,
        'drinking_habit', c.drinking_habit,
        'hobbies', c.hobbies,
        'job_title', c.job_title,
        'company', c.company,
        'income_range',
        case when c.hide_income then null else c.income_range end,
        'hometown', c.hometown,
        'current_city', c.current_city
      )
      order by c.is_online desc, c.distance_raw asc nulls last, c.id
    ),
    '[]'::jsonb
  )
  from (
    select * from candidates
    order by is_online desc, distance_raw asc nulls last, id
    limit 50
  ) c;
$$;

revoke all on function public.nearby_users() from public, anon;
grant execute on function public.nearby_users()
  to authenticated, service_role;

-- Guarded DM RPC: same unlimited-DM + 5-message reply gate as migration 006,
-- with suspended sender/recipient rejection.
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

  -- Block check (either direction)
  if exists (
    select 1 from public.user_blocks
    where (blocker_id = v_sender and blocked_id = p_recipient_id)
       or (blocker_id = p_recipient_id and blocked_id = v_sender)
  ) then
    return jsonb_build_object('ok', false, 'error', 'BLOCKED');
  end if;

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
      if v_conv.unreplied_streak >= v_gate_limit then
        return jsonb_build_object(
          'ok', false,
          'error', 'REPLY_GATE_LOCKED',
          'unreplied_streak', v_conv.unreplied_streak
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
    'unreplied_streak', v_conv.unreplied_streak
  );
end;
$$;

revoke all on function public.send_message_guarded(uuid, text, integer)
  from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;

-- Connection request RPC: same lifecycle as migration 010, with suspension
-- guards for both sender and target.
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

  if public.is_user_suspended(v_me) then
    return jsonb_build_object('ok', false, 'error', 'ACCOUNT_SUSPENDED');
  end if;

  if not exists (
    select 1 from public.users u where u.id = p_target_user_id
  ) then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if public.is_user_suspended(p_target_user_id) then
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
    return jsonb_build_object(
      'ok', true,
      'status', v_conn.status,
      'connection_id', v_conn.id,
      'sender_id', v_conn.sender_id,
      'receiver_id', v_conn.receiver_id,
      'changed', false
    );
  else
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

revoke all on function public.send_connection_request(uuid)
  from public, anon;
grant execute on function public.send_connection_request(uuid)
  to authenticated, service_role;

-- ===========================================================================
-- 5. Admin control center RPCs (server-side admin email enforcement)
-- ===========================================================================
create or replace function public.admin_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_result jsonb;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  select jsonb_build_object(
    'ok', true,
    'generated_at', now(),
    'total_users', (select count(*)::int from public.users),
    'online_users', (select count(*)::int from public.users
      where last_active_at > now() - interval '5 minutes'),
    'verified_users', (select count(*)::int from public.users
      where is_email_verified),
    'unverified_users', (select count(*)::int from public.users
      where not is_email_verified),
    'suspended_users', (select count(*)::int from public.users
      where is_suspended),
    'new_users_7d', (select count(*)::int from public.users
      where created_at > now() - interval '7 days'),
    'total_posts', (select count(*)::int from public.posts),
    'total_likes', (select count(*)::int from public.post_likes),
    'total_saved', (select count(*)::int from public.saved_posts),
    'total_connections', (select count(*)::int from public.user_connections
      where status = 'accepted'),
    'pending_connections', (select count(*)::int from public.user_connections
      where status = 'pending'),
    'total_messages', (select count(*)::int from public.messages),
    'total_blocks', (select count(*)::int from public.user_blocks),
    'total_reports', (select count(*)::int from public.reports),
    'open_reports', (select count(*)::int from public.reports
      where status = 'open'),
    'reviewed_reports', (select count(*)::int from public.reports
      where status = 'reviewed'),
    'resolved_reports', (select count(*)::int from public.reports
      where status in ('resolved', 'dismissed')),
    'latest_version', coalesce(
      (select latest_version from public.app_config where id = 1),
      ''
    ),
    'top_reported', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'user_id', r.reported_id,
          'full_name', coalesce(nullif(btrim(u.full_name), ''), 'LoveHub member'),
          'email', coalesce(u.email, ''),
          'avatar_url', coalesce(u.avatar_url, ''),
          'is_suspended', coalesce(u.is_suspended, false),
          'report_count', r.cnt,
          'open_count', r.open_cnt
        )
        order by r.cnt desc, r.open_cnt desc, r.reported_id
      )
      from (
        select reported_id,
               count(*)::int as cnt,
               count(*) filter (where status = 'open')::int as open_cnt
        from public.reports
        group by reported_id
        order by cnt desc, open_cnt desc, reported_id
        limit 5
      ) r
      left join public.users u on u.id = r.reported_id
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.admin_overview() from public, anon;
grant execute on function public.admin_overview()
  to authenticated, service_role;

create or replace function public.admin_list_users(
  p_search text default '',
  p_filter text default 'all',
  p_limit integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_search text := btrim(coalesce(p_search, ''));
  v_filter text := lower(btrim(coalesce(p_filter, 'all')));
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  with filtered as (
    select u.*
    from public.users u
    where (
      v_search = ''
      or u.email ilike '%' || v_search || '%'
      or u.full_name ilike '%' || v_search || '%'
      or u.id::text = v_search
    )
    and case v_filter
      when 'online' then u.last_active_at > now() - interval '5 minutes'
      when 'suspended' then u.is_suspended
      when 'blocked' then u.is_suspended
      when 'verified' then u.is_email_verified
      when 'unverified' then not u.is_email_verified
      when 'reported' then exists (
        select 1 from public.reports r where r.reported_id = u.id
      )
      when 'new' then u.created_at > now() - interval '7 days'
      else true
    end
  ),
  paged as (
    select *
    from filtered
    order by (last_active_at > now() - interval '5 minutes') desc,
             created_at desc,
             id
    limit v_limit offset v_offset
  )
  select jsonb_build_object(
    'ok', true,
    'total', (select count(*)::int from filtered),
    'limit', v_limit,
    'offset', v_offset,
    'users', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', p.id,
          'email', p.email,
          'full_name', p.full_name,
          'avatar_url', p.avatar_url,
          'bio', p.bio,
          'gender', p.gender,
          'birth_date', p.birth_date,
          'is_email_verified', p.is_email_verified,
          'is_suspended', p.is_suspended,
          'suspended_at', p.suspended_at,
          'suspended_reason', p.suspended_reason,
          'is_online', (p.last_active_at > now() - interval '5 minutes'),
          'last_active_at', p.last_active_at,
          'created_at', p.created_at,
          'lat', p.lat,
          'lng', p.lng,
          'current_city', p.current_city,
          'hometown', p.hometown,
          'job_title', p.job_title,
          'company', p.company,
          'height_cm', p.height_cm,
          'weight_kg', p.weight_kg,
          'smoking_habit', p.smoking_habit,
          'drinking_habit', p.drinking_habit,
          'hobbies', p.hobbies,
          'show_online_status', p.show_online_status,
          'hide_approximate_distance', p.hide_approximate_distance,
          'posts_count', (select count(*)::int from public.posts po
            where po.author_id = p.id),
          'connections_count', (select count(*)::int
            from public.user_connections uc
            where uc.status = 'accepted'
              and (uc.sender_id = p.id or uc.receiver_id = p.id)),
          'messages_count', (select count(*)::int from public.messages m
            where m.sender_id = p.id),
          'reports_count', (select count(*)::int from public.reports r
            where r.reported_id = p.id),
          'open_reports_count', (select count(*)::int from public.reports r
            where r.reported_id = p.id and r.status = 'open'),
          'blocks_count', (select count(*)::int from public.user_blocks b
            where b.blocker_id = p.id)
        )
        order by (p.last_active_at > now() - interval '5 minutes') desc,
                 p.created_at desc,
                 p.id
      )
      from paged p
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.admin_list_users(text, text, integer, integer)
  from public, anon;
grant execute on function public.admin_list_users(text, text, integer, integer)
  to authenticated, service_role;

create or replace function public.admin_get_user(p_user_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_result jsonb;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  if not exists (select 1 from public.users u where u.id = p_user_id) then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  select jsonb_build_object(
    'ok', true,
    'user', (
      select jsonb_build_object(
        'id', p.id,
        'email', p.email,
        'full_name', p.full_name,
        'avatar_url', p.avatar_url,
        'bio', p.bio,
        'gender', p.gender,
        'birth_date', p.birth_date,
        'is_email_verified', p.is_email_verified,
        'is_suspended', p.is_suspended,
        'suspended_at', p.suspended_at,
        'suspended_reason', p.suspended_reason,
        'is_online', (p.last_active_at > now() - interval '5 minutes'),
        'last_active_at', p.last_active_at,
        'created_at', p.created_at,
        'lat', p.lat,
        'lng', p.lng,
        'current_city', p.current_city,
        'hometown', p.hometown,
        'job_title', p.job_title,
        'company', p.company,
        'height_cm', p.height_cm,
        'weight_kg', p.weight_kg,
        'smoking_habit', p.smoking_habit,
        'drinking_habit', p.drinking_habit,
        'hobbies', p.hobbies,
        'income_range', p.income_range,
        'show_online_status', p.show_online_status,
        'hide_approximate_distance', p.hide_approximate_distance,
        'hide_income', p.hide_income,
        'hide_exact_weight', p.hide_exact_weight,
        'posts_count', (select count(*)::int from public.posts po
          where po.author_id = p.id),
        'connections_count', (select count(*)::int
          from public.user_connections uc
          where uc.status = 'accepted'
            and (uc.sender_id = p.id or uc.receiver_id = p.id)),
        'pending_connections_count', (select count(*)::int
          from public.user_connections uc
          where uc.status = 'pending'
            and (uc.sender_id = p.id or uc.receiver_id = p.id)),
        'messages_count', (select count(*)::int from public.messages m
          where m.sender_id = p.id),
        'likes_given_count', (select count(*)::int from public.post_likes pl
          where pl.user_id = p.id),
        'saved_count', (select count(*)::int from public.saved_posts sp
          where sp.user_id = p.id),
        'reports_count', (select count(*)::int from public.reports r
          where r.reported_id = p.id),
        'open_reports_count', (select count(*)::int from public.reports r
          where r.reported_id = p.id and r.status = 'open'),
        'reports_created_count', (select count(*)::int from public.reports r
          where r.reporter_id = p.id),
        'blocks_count', (select count(*)::int from public.user_blocks b
          where b.blocker_id = p.id)
      )
      from public.users p
      where p.id = p_user_id
    ),
    'recent_posts', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', po.id,
          'body', po.body,
          'image_url', po.image_url,
          'created_at', po.created_at,
          'like_count', (select count(*)::int from public.post_likes pl
            where pl.post_id = po.id)
        )
        order by po.created_at desc
      )
      from (
        select id, body, image_url, created_at
        from public.posts
        where author_id = p_user_id
        order by created_at desc
        limit 8
      ) po
    ), '[]'::jsonb),
    'reports_against', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', x.id,
          'reason', x.reason,
          'status', x.status,
          'admin_note', x.admin_note,
          'created_at', x.created_at,
          'reviewed_at', x.reviewed_at,
          'reporter_id', x.reporter_id,
          'reporter_name', x.reporter_name,
          'reporter_email', x.reporter_email,
          'reported_id', x.reported_id,
          'reported_name', x.reported_name,
          'reported_email', x.reported_email,
          'reported_avatar_url', x.reported_avatar_url,
          'reported_suspended', x.reported_suspended,
          'reported_reports_count', x.reported_reports_count,
          'reported_open_reports_count', x.reported_open_reports_count
        )
        order by x.created_at desc
      )
      from (
        select
          r.id,
          r.reason,
          r.status,
          r.admin_note,
          r.created_at,
          r.reviewed_at,
          r.reporter_id,
          coalesce(nullif(btrim(rep.full_name), ''), 'LoveHub member')
            as reporter_name,
          coalesce(rep.email, '') as reporter_email,
          r.reported_id,
          coalesce(nullif(btrim(target.full_name), ''), 'LoveHub member')
            as reported_name,
          coalesce(target.email, '') as reported_email,
          coalesce(target.avatar_url, '') as reported_avatar_url,
          coalesce(target.is_suspended, false) as reported_suspended,
          (select count(*)::int from public.reports r2
            where r2.reported_id = r.reported_id) as reported_reports_count,
          (select count(*)::int from public.reports r2
            where r2.reported_id = r.reported_id
              and r2.status = 'open') as reported_open_reports_count
        from public.reports r
        left join public.users rep on rep.id = r.reporter_id
        left join public.users target on target.id = r.reported_id
        where r.reported_id = p_user_id
        order by r.created_at desc
        limit 10
      ) x
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.admin_get_user(uuid) from public, anon;
grant execute on function public.admin_get_user(uuid)
  to authenticated, service_role;

create or replace function public.admin_set_user_suspended(
  p_user_id uuid,
  p_suspended boolean,
  p_reason text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_me uuid := auth.uid();
  v_reason text := btrim(coalesce(p_reason, ''));
  v_user public.users%rowtype;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  if p_user_id is null then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if p_user_id = v_me then
    return jsonb_build_object('ok', false, 'error', 'CANNOT_BLOCK_SELF');
  end if;

  select * into v_user
  from public.users u
  where u.id = p_user_id
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'USER_NOT_FOUND');
  end if;

  if coalesce(p_suspended, false) then
    update public.users
    set is_suspended = true,
        suspended_at = now(),
        suspended_reason = v_reason
    where id = p_user_id
    returning * into v_user;
  else
    update public.users
    set is_suspended = false,
        suspended_at = null,
        suspended_reason = ''
    where id = p_user_id
    returning * into v_user;
  end if;

  return jsonb_build_object(
    'ok', true,
    'user_id', v_user.id,
    'is_suspended', v_user.is_suspended,
    'suspended_at', v_user.suspended_at,
    'suspended_reason', v_user.suspended_reason
  );
end;
$$;

revoke all on function public.admin_set_user_suspended(uuid, boolean, text)
  from public, anon;
grant execute on function public.admin_set_user_suspended(uuid, boolean, text)
  to authenticated, service_role;

create or replace function public.admin_list_reports(
  p_status text default 'all',
  p_search text default '',
  p_limit integer default 50,
  p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  v_status text := lower(btrim(coalesce(p_status, 'all')));
  v_search text := btrim(coalesce(p_search, ''));
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 100);
  v_offset integer := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  with base as (
    select
      r.*,
      coalesce(nullif(btrim(rep.full_name), ''), 'LoveHub member') as reporter_name,
      coalesce(rep.email, '') as reporter_email,
      coalesce(nullif(btrim(target.full_name), ''), 'LoveHub member') as reported_name,
      coalesce(target.email, '') as reported_email,
      coalesce(target.avatar_url, '') as reported_avatar_url,
      coalesce(target.is_suspended, false) as reported_suspended
    from public.reports r
    left join public.users rep on rep.id = r.reporter_id
    left join public.users target on target.id = r.reported_id
  ),
  filtered as (
    select b.*
    from base b
    where (v_status = 'all' or b.status = v_status)
      and (
        v_search = ''
        or b.reason ilike '%' || v_search || '%'
        or b.reporter_name ilike '%' || v_search || '%'
        or b.reporter_email ilike '%' || v_search || '%'
        or b.reported_name ilike '%' || v_search || '%'
        or b.reported_email ilike '%' || v_search || '%'
      )
  ),
  paged as (
    select * from filtered
    order by case when status = 'open' then 0 else 1 end,
             created_at desc,
             id
    limit v_limit offset v_offset
  )
  select jsonb_build_object(
    'ok', true,
    'total', (select count(*)::int from filtered),
    'limit', v_limit,
    'offset', v_offset,
    'counts', jsonb_build_object(
      'all', (select count(*)::int from public.reports),
      'open', (select count(*)::int from public.reports where status = 'open'),
      'reviewed', (select count(*)::int from public.reports where status = 'reviewed'),
      'resolved', (select count(*)::int from public.reports where status = 'resolved'),
      'dismissed', (select count(*)::int from public.reports where status = 'dismissed')
    ),
    'reports', coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'id', p.id,
          'reason', p.reason,
          'status', p.status,
          'admin_note', p.admin_note,
          'created_at', p.created_at,
          'reviewed_at', p.reviewed_at,
          'reporter_id', p.reporter_id,
          'reporter_name', p.reporter_name,
          'reporter_email', p.reporter_email,
          'reported_id', p.reported_id,
          'reported_name', p.reported_name,
          'reported_email', p.reported_email,
          'reported_avatar_url', p.reported_avatar_url,
          'reported_suspended', p.reported_suspended,
          'reported_reports_count', (select count(*)::int from public.reports r2
            where r2.reported_id = p.reported_id),
          'reported_open_reports_count', (select count(*)::int from public.reports r2
            where r2.reported_id = p.reported_id and r2.status = 'open')
        )
        order by case when p.status = 'open' then 0 else 1 end,
                 p.created_at desc,
                 p.id
      )
      from paged p
    ), '[]'::jsonb)
  ) into v_result;

  return v_result;
end;
$$;

revoke all on function public.admin_list_reports(text, text, integer, integer)
  from public, anon;
grant execute on function public.admin_list_reports(text, text, integer, integer)
  to authenticated, service_role;

create or replace function public.admin_update_report(
  p_report_id uuid,
  p_status text,
  p_note text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_status text := lower(btrim(coalesce(p_status, '')));
  v_note text := btrim(coalesce(p_note, ''));
  v_report public.reports%rowtype;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  if v_status not in ('open', 'reviewed', 'resolved', 'dismissed') then
    return jsonb_build_object('ok', false, 'error', 'INVALID_STATUS');
  end if;

  select * into v_report
  from public.reports r
  where r.id = p_report_id
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'error', 'REPORT_NOT_FOUND');
  end if;

  update public.reports
  set status = v_status,
      admin_note = v_note,
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = p_report_id
  returning * into v_report;

  return jsonb_build_object(
    'ok', true,
    'report_id', v_report.id,
    'status', v_report.status,
    'admin_note', v_report.admin_note,
    'reviewed_at', v_report.reviewed_at,
    'reviewed_by', v_report.reviewed_by
  );
end;
$$;

revoke all on function public.admin_update_report(uuid, text, text)
  from public, anon;
grant execute on function public.admin_update_report(uuid, text, text)
  to authenticated, service_role;

create or replace function public.admin_delete_post(p_post_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_id uuid;
begin
  if not public.is_lovehub_admin() then
    return jsonb_build_object('ok', false, 'error', 'FORBIDDEN');
  end if;

  delete from public.posts
  where id = p_post_id
  returning id into v_id;

  if v_id is null then
    return jsonb_build_object('ok', false, 'error', 'POST_NOT_FOUND');
  end if;

  return jsonb_build_object('ok', true, 'post_id', v_id);
end;
$$;

revoke all on function public.admin_delete_post(uuid) from public, anon;
grant execute on function public.admin_delete_post(uuid)
  to authenticated, service_role;
