-- LoveHub migration 007: add public age/gender metadata to the Discover list.
-- Re-run safe: function replaced, revokes/grants are idempotent.
--
-- `gender` and `birth_date` are already exposed by get_public_profile(uuid);
-- this only includes them in the nearby_users() payload so Discover cards can
-- show the same age/gender chip as public profiles. Distance hiding, online
-- privacy, blocks and the 50-row cap remain unchanged.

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
        'gender', c.gender,
        'birth_date', c.birth_date,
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

revoke all on function public.nearby_users() from public, anon;
grant execute on function public.nearby_users() to authenticated, service_role;
