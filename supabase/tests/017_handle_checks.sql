-- Post-migration verification checks for 017_user_handles.
-- Run with: psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/017_handle_checks.sql
-- The script is read-only and raises an exception if any expected 017 rule is missing.

do $$
declare
  missing text[] := array[]::text[];
  src text;
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'users' and column_name = 'handle'
  ) then
    missing := array_append(missing, 'public.users.handle column');
  end if;

  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'users'
      and column_name = 'handle' and is_nullable = 'YES'
  ) then
    missing := array_append(missing, 'public.users.handle must be NOT NULL');
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.users'::regclass
      and conname = 'users_handle_format'
  ) then
    missing := array_append(missing, 'users_handle_format check constraint');
  end if;

  if not exists (
    select 1 from pg_indexes
    where schemaname = 'public' and indexname = 'users_handle_lower_key'
  ) then
    missing := array_append(missing, 'users_handle_lower_key unique index');
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgrelid = 'public.users'::regclass
      and tgname = 'users_prepare_handle'
      and not tgisinternal
  ) then
    missing := array_append(missing, 'users_prepare_handle trigger');
  end if;

  if to_regprocedure('public.check_handle_available(text)') is null then
    missing := array_append(missing, 'function public.check_handle_available(text)');
  else
    if not has_function_privilege('authenticated',
        'public.check_handle_available(text)', 'EXECUTE') then
      missing := array_append(missing, 'authenticated EXECUTE on check_handle_available');
    end if;
    if has_function_privilege('anon',
        'public.check_handle_available(text)', 'EXECUTE') then
      missing := array_append(missing, 'anon EXECUTE must be revoked on check_handle_available');
    end if;
  end if;

  if to_regprocedure('public.set_my_handle(text)') is null then
    missing := array_append(missing, 'function public.set_my_handle(text)');
  else
    if not has_function_privilege('authenticated',
        'public.set_my_handle(text)', 'EXECUTE') then
      missing := array_append(missing, 'authenticated EXECUTE on set_my_handle');
    end if;
    if has_function_privilege('anon',
        'public.set_my_handle(text)', 'EXECUTE') then
      missing := array_append(missing, 'anon EXECUTE must be revoked on set_my_handle');
    end if;
  end if;

  -- 016 protections must remain intact while handle gains its column grants.
  if has_table_privilege('authenticated', 'public.users', 'UPDATE') then
    missing := array_append(missing, 'authenticated table-level UPDATE must stay revoked');
  end if;
  if has_column_privilege('authenticated', 'public.users', 'is_suspended', 'UPDATE') then
    missing := array_append(missing, 'authenticated must not update is_suspended');
  end if;
  if has_column_privilege('authenticated', 'public.users', 'phone_verified', 'UPDATE') then
    missing := array_append(missing, 'authenticated must not update phone_verified');
  end if;
  if has_column_privilege('authenticated', 'public.users', 'email', 'UPDATE') then
    missing := array_append(missing, 'authenticated must not update email');
  end if;
  if not has_column_privilege('authenticated', 'public.users', 'handle', 'SELECT') then
    missing := array_append(missing, 'authenticated SELECT on public.users.handle');
  end if;
  if not has_column_privilege('authenticated', 'public.users', 'handle', 'INSERT') then
    missing := array_append(missing, 'authenticated INSERT on public.users.handle');
  end if;
  if not has_column_privilege('authenticated', 'public.users', 'handle', 'UPDATE') then
    missing := array_append(missing, 'authenticated UPDATE on public.users.handle');
  end if;

  -- RPC payloads must include handle fields.
  select lower(prosrc) into src
  from pg_proc where oid = 'public.get_public_profile(uuid)'::regprocedure;
  if position('''handle''' in coalesce(src, '')) = 0 then
    missing := array_append(missing, 'get_public_profile handle field');
  end if;

  select lower(prosrc) into src
  from pg_proc where oid = 'public.get_my_connections()'::regprocedure;
  if position('''handle''' in coalesce(src, '')) = 0 then
    missing := array_append(missing, 'get_my_connections handle field');
  end if;

  select lower(prosrc) into src
  from pg_proc where oid = 'public.get_my_chat_summary()'::regprocedure;
  if position('other_user_handle' in coalesce(src, '')) = 0 then
    missing := array_append(missing, 'get_my_chat_summary other_user_handle field');
  end if;

  if cardinality(missing) > 0 then
    raise exception 'Migration 017 verification failed; missing: %',
      array_to_string(missing, ', ');
  end if;
end
$$;

-- Quick read-only inspection output for audit logs.
select
  count(*) filter (where handle is null) as null_handles,
  count(*) filter (where handle !~ '^[a-z0-9._]{3,24}$') as invalid_handles,
  count(*) - count(distinct lower(handle)) as duplicate_handles
from public.users;
