-- LoveHub migration 003: security hardening.
-- Re-run safe: function replaced, trigger recreated, grants are idempotent.
--
-- 1. Identity fields (email, is_email_verified) are always synced from
--    auth.users so clients cannot spoof them via users insert/update.
-- 2. SECURITY DEFINER RPCs are revoked from PUBLIC/anon and granted only to
--    authenticated users (and service_role).

-- 1. Sync auth identity fields
create or replace function public.enforce_user_auth_fields()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_email text;
  v_confirmed boolean;
begin
  select u.email, (u.email_confirmed_at is not null)
    into v_email, v_confirmed
  from auth.users u
  where u.id = new.id;

  if found then
    new.email := coalesce(v_email, new.email);
    new.is_email_verified := coalesce(v_confirmed, false);
  else
    new.is_email_verified := false;
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_user_auth_fields() from public, anon, authenticated;

drop trigger if exists users_enforce_auth_fields on public.users;
create trigger users_enforce_auth_fields
before insert or update on public.users
for each row execute function public.enforce_user_auth_fields();

-- 2. Restrict SECURITY DEFINER RPC execution
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated, service_role;

revoke all on function public.send_message_guarded(uuid, text, int) from public, anon;
grant execute on function public.send_message_guarded(uuid, text, int) to authenticated, service_role;
