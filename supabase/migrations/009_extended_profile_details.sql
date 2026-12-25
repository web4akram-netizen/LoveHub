-- LoveHub migration 009: extended partner-selection profile details + privacy controls.
-- Re-run safe: columns, grants, functions are idempotent; function signatures unchanged.
--
-- Note: migration 008 is already used by 008_connections_lifecycle.sql, so this
-- migration is numbered 009.
--
-- Extended details live on public.users. Direct SELECT privileges stay limited
-- to (id, full_name, avatar_url); private/extended fields are only returned
-- through SECURITY DEFINER profile/discover RPCs, which enforce blocks and
-- privacy masking (hide_income, hide_exact_weight, hide_approximate_distance,
-- show_online_status).
--
-- `bio` already exists on public.users (not null default ''); it is re-declared
-- here with IF NOT EXISTS only to keep this migration self-contained.

alter table public.users
  add column if not exists bio text not null default '',
  add column if not exists height_cm integer
    check (height_cm is null or (height_cm between 50 and 260)),
  add column if not exists weight_kg integer
    check (weight_kg is null or (weight_kg between 20 and 400)),
  add column if not exists smoking_habit text
    check (
      smoking_habit is null
      or smoking_habit in ('never', 'sometimes', 'regularly', 'prefer_not_to_say')
    ),
  add column if not exists drinking_habit text
    check (
      drinking_habit is null
      or drinking_habit in ('never', 'socially', 'regularly', 'prefer_not_to_say')
    ),
  add column if not exists hobbies text[] not null default '{}'::text[],
  add column if not exists job_title text,
  add column if not exists company text,
  add column if not exists income_range text,
  add column if not exists hometown text,
  add column if not exists current_city text,
  add column if not exists hide_income boolean not null default true,
  add column if not exists hide_exact_weight boolean not null default false;

-- Preset income brackets only (never free-form financial details).
alter table public.users
  drop constraint if exists users_income_range_check;
alter table public.users
  add constraint users_income_range_check
  check (
    income_range is null
    or income_range in (
      'Under 25k',
      '25k - 50k',
      '50k - 1L',
      '1L - 2L',
      '2L - 5L',
      '5L+'
    )
  );

-- 1. Preserve column-level SELECT restrictions and allow owners to update their
--    own extended fields (RLS users_update_own still enforces auth.uid() = id).
revoke all on table public.users from anon;
revoke select on table public.users from public, authenticated;
revoke delete, truncate, references, trigger on table public.users from authenticated;
grant select (id, full_name, avatar_url) on table public.users to authenticated;
grant update (
  full_name,
  bio,
  gender,
  birth_date,
  avatar_url,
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

-- 2. Public profile RPC: blocks + privacy masking for income/weight.
--    get_my_profile() uses to_jsonb(u), so the owner automatically receives
--    the new fields without changing that function.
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

-- 3. Discover list RPC: same blocks/privacy/distance rules as migration 007,
--    plus masked extended details for compact cards and the full-profile sheet.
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

-- 4. Function execution grants (authenticated only, plus service_role)
revoke all on function public.get_public_profile(uuid) from public, anon;
grant execute on function public.get_public_profile(uuid)
  to authenticated, service_role;

revoke all on function public.nearby_users() from public, anon;
grant execute on function public.nearby_users()
  to authenticated, service_role;
