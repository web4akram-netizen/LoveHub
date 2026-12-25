-- LoveHub migration 005: server-side privacy hardening.
-- Re-run safe: functions replaced, revokes/grants are idempotent.
--
-- Private columns (email, lat, lng, last_active_at, privacy settings,
-- verification flags) are no longer readable through direct table SELECT.
-- The app reads:
--   * own full row  -> public.get_my_profile()
--   * public profile -> public.get_public_profile(uuid)
--   * discover list  -> public.nearby_users()
-- Distance is computed server-side and hidden when hide_approximate_distance
-- is enabled; online status is only a boolean and respects show_online_status.

-- 1. Own profile (all own fields)
create or replace function public.get_my_profile()
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  select to_jsonb(u) || jsonb_build_object(
    'is_online',
    (u.show_online_status and u.last_active_at > now() - interval '5 minutes')
  )
  from public.users u
  where u.id = auth.uid();
$$;

-- 2. Public profile (no email / location / activity timestamps)
create or replace function public.get_public_profile(p_user_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, auth
as $$
  select jsonb_build_object(
    'id', u.id,
    'full_name', u.full_name,
    'avatar_url', u.avatar_url,
    'bio', u.bio,
    'gender', u.gender,
    'birth_date', u.birth_date,
    'is_online',
    (u.show_online_status and u.last_active_at > now() - interval '5 minutes')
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

-- 3. Discover list (excludes self + blocks, server-computed distance/online)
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
      (u.show_online_status and u.last_active_at > now() - interval '5 minutes') as is_online,
      u.hide_approximate_distance,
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
        'is_online', c.is_online,
        'hide_approximate_distance', c.hide_approximate_distance,
        'distance_km',
        case
          when c.hide_approximate_distance or c.distance_raw is null then null
          else round(c.distance_raw::numeric, 1)::double precision
        end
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

-- 4. Function execution grants
revoke all on function public.get_my_profile() from public, anon;
grant execute on function public.get_my_profile() to authenticated, service_role;

revoke all on function public.get_public_profile(uuid) from public, anon;
grant execute on function public.get_public_profile(uuid) to authenticated, service_role;

revoke all on function public.nearby_users() from public, anon;
grant execute on function public.nearby_users() to authenticated, service_role;

-- 5. Column-level table privileges on public.users
revoke all on table public.users from anon;
revoke select on table public.users from public, authenticated;
revoke delete, truncate, references, trigger on table public.users from authenticated;
grant select (id, full_name, avatar_url) on table public.users to authenticated;
