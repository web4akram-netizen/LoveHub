-- LoveHub migration 004: last_active_at heartbeat.
-- Re-run safe: functions replaced, trigger recreated, grants are idempotent.
--
-- 1. touch_last_active() lets the app refresh its own last_active_at on
--    launch and while foregrounded (online = active within the last 5 min).
-- 2. Sending a message also counts as activity for the sender.

-- 1. Own heartbeat RPC
create or replace function public.touch_last_active()
returns void
language sql
security definer
set search_path = public
as $$
  update public.users set last_active_at = now() where id = auth.uid();
$$;

revoke all on function public.touch_last_active() from public, anon;
grant execute on function public.touch_last_active() to authenticated, service_role;

-- 2. Mark sender active on every message insert
create or replace function public.messages_touch_sender_last_active()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.users set last_active_at = now() where id = new.sender_id;
  return new;
end;
$$;

revoke all on function public.messages_touch_sender_last_active() from public, anon, authenticated;

drop trigger if exists messages_touch_sender_last_active on public.messages;
create trigger messages_touch_sender_last_active
after insert on public.messages
for each row execute function public.messages_touch_sender_last_active();
