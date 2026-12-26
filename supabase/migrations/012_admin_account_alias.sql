-- LoveHub migration 012: allow the owner's live account as admin.
-- The Admin Panel was requested for web4akram@gmail.com, while the only
-- confirmed account in the live project is akram.mobile1998@gmail.com.
-- Both confirmed emails are accepted server-side; every admin RPC still calls
-- public.is_lovehub_admin() so this single helper controls all access.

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
      and lower(btrim(coalesce(u.email, ''))) in (
        'web4akram@gmail.com',
        'akram.mobile1998@gmail.com'
      )
      and u.email_confirmed_at is not null
  );
$$;

revoke all on function public.is_lovehub_admin() from public, anon;
grant execute on function public.is_lovehub_admin()
  to authenticated, service_role;
