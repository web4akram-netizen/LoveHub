-- Post-migration verification checks for 016_audit_reply_gate_grants_locking.
-- Run with: psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/016_audit_checks.sql
-- The script is read-only and raises an exception if any expected 016 rule,
-- function body marker, or column grant is missing.

do $$
declare
  missing text[] := array[]::text[];
  item text;
  src text;
begin
  -- Required guarded chat RPCs and their server-enforced rules.
  foreach item in array array[
    'public.send_message_guarded(uuid,text,integer)',
    'public.send_media_message_guarded(uuid,text,integer,text,text,integer)'
  ] loop
    if to_regprocedure(item) is null then
      missing := array_append(missing, 'function ' || item);
      continue;
    end if;
    select lower(prosrc) into src
    from pg_proc
    where oid = to_regprocedure(item);
    src := coalesce(src, '');
    if position('v_gate_limit constant integer := 5;' in src) = 0 then
      missing := array_append(missing, item || ' hard-coded 5-message gate');
    end if;
    if position('greatest(coalesce(p_reply_gate_limit' in src) > 0 then
      missing := array_append(missing, item || ' still honors p_reply_gate_limit');
    end if;
    if position('pg_advisory_xact_lock' in src) = 0 then
      missing := array_append(missing, item || ' advisory transaction locks');
    end if;
    if position('on conflict (user_a, user_b) do nothing' in src) = 0 then
      missing := array_append(missing, item || ' conversation conflict handling');
    end if;
  end loop;

  -- Table-level INSERT/UPDATE must stay revoked on public.users.
  if has_table_privilege('authenticated', 'public.users', 'INSERT') then
    missing := array_append(missing, 'authenticated table-level INSERT on public.users must be revoked');
  end if;
  if has_table_privilege('authenticated', 'public.users', 'UPDATE') then
    missing := array_append(missing, 'authenticated table-level UPDATE on public.users must be revoked');
  end if;
  if has_table_privilege('anon', 'public.users', 'INSERT') then
    missing := array_append(missing, 'anon table-level INSERT on public.users must be revoked');
  end if;
  if has_table_privilege('anon', 'public.users', 'UPDATE') then
    missing := array_append(missing, 'anon table-level UPDATE on public.users must be revoked');
  end if;

  -- Protected columns cannot be self-updated by authenticated users.
  foreach item in array array[
    'is_suspended',
    'phone_verified',
    'is_email_verified',
    'email'
  ] loop
    if has_column_privilege('authenticated', 'public.users', item, 'UPDATE') then
      missing := array_append(missing, 'protected UPDATE column public.users.' || item);
    end if;
  end loop;

  -- Admin-only columns cannot be self-inserted by authenticated users.
  foreach item in array array[
    'is_suspended',
    'phone_verified'
  ] loop
    if has_column_privilege('authenticated', 'public.users', item, 'INSERT') then
      missing := array_append(missing, 'protected INSERT column public.users.' || item);
    end if;
  end loop;

  -- Profile columns used by onboarding/settings must keep their column grants.
  foreach item in array array[
    'full_name',
    'bio',
    'gender',
    'birth_date',
    'avatar_url',
    'lat',
    'lng',
    'show_online_status',
    'hide_approximate_distance',
    'height_cm',
    'weight_kg',
    'smoking_habit',
    'drinking_habit',
    'hobbies',
    'job_title',
    'company',
    'income_range',
    'hometown',
    'current_city',
    'hide_income',
    'hide_exact_weight'
  ] loop
    if not has_column_privilege('authenticated', 'public.users', item, 'UPDATE') then
      missing := array_append(missing, 'missing UPDATE column grant public.users.' || item);
    end if;
  end loop;

  foreach item in array array[
    'id',
    'email',
    'is_email_verified',
    'full_name',
    'birth_date',
    'gender',
    'bio',
    'avatar_url',
    'height_cm',
    'weight_kg',
    'smoking_habit',
    'drinking_habit',
    'hobbies',
    'job_title',
    'company',
    'income_range',
    'hometown',
    'current_city',
    'hide_income',
    'hide_exact_weight'
  ] loop
    if not has_column_privilege('authenticated', 'public.users', item, 'INSERT') then
      missing := array_append(missing, 'missing INSERT column grant public.users.' || item);
    end if;
  end loop;

  -- Execute grants must stay limited to authenticated/service_role.
  foreach item in array array[
    'public.send_message_guarded(uuid,text,integer)',
    'public.send_media_message_guarded(uuid,text,integer,text,text,integer)'
  ] loop
    if to_regprocedure(item) is not null then
      if not has_function_privilege('authenticated', item, 'EXECUTE') then
        missing := array_append(missing, 'authenticated EXECUTE missing on ' || item);
      end if;
      if has_function_privilege('anon', item, 'EXECUTE') then
        missing := array_append(missing, 'anon EXECUTE must be revoked on ' || item);
      end if;
    end if;
  end loop;

  if cardinality(missing) > 0 then
    raise exception 'Migration 016 verification failed; missing: %',
      array_to_string(missing, ', ');
  end if;
end
$$;

-- Quick read-only inspection output for audit logs.
select
  has_table_privilege('authenticated', 'public.users', 'INSERT') as authenticated_table_insert,
  has_table_privilege('authenticated', 'public.users', 'UPDATE') as authenticated_table_update,
  has_column_privilege('authenticated', 'public.users', 'is_suspended', 'UPDATE') as suspended_update_ok,
  has_column_privilege('authenticated', 'public.users', 'phone_verified', 'UPDATE') as phone_verified_update_ok,
  has_column_privilege('authenticated', 'public.users', 'email', 'UPDATE') as email_update_ok,
  has_column_privilege('authenticated', 'public.users', 'full_name', 'UPDATE') as full_name_update_ok,
  has_column_privilege('authenticated', 'public.users', 'lat', 'UPDATE') as lat_update_ok,
  has_column_privilege('authenticated', 'public.users', 'full_name', 'INSERT') as full_name_insert_ok;
