-- LoveHub migration 001: posts, reports, missing RLS policies, self account deletion.
-- Safe to re-run in Supabase SQL Editor (policies dropped before recreate; RPC uses create or replace).

-- 1. Tables: posts & reports
create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.users(id) on delete cascade,
  body text not null default '',
  image_url text not null default '',
  created_at timestamptz not null default now()
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.users(id) on delete cascade,
  reported_id uuid not null references public.users(id) on delete cascade,
  reason text not null,
  created_at timestamptz not null default now()
);

alter table public.posts enable row level security;
alter table public.reports enable row level security;

-- 2. Missing RLS Policies
drop policy if exists "users_insert_own" on public.users;
create policy "users_insert_own" on public.users
  for insert to authenticated with check (auth.uid() = id);

drop policy if exists "blocks_select_involved" on public.user_blocks;
create policy "blocks_select_involved" on public.user_blocks
  for select to authenticated
  using (auth.uid() = blocker_id or auth.uid() = blocked_id);

drop policy if exists "conversations_select_participant" on public.conversations;
create policy "conversations_select_participant" on public.conversations
  for select to authenticated
  using (auth.uid() = user_a or auth.uid() = user_b);

drop policy if exists "messages_select_participant" on public.messages;
create policy "messages_select_participant" on public.messages
  for select to authenticated
  using (exists (
    select 1 from public.conversations c
    where c.id = conversation_id
      and (c.user_a = auth.uid() or c.user_b = auth.uid())
  ));

drop policy if exists "daily_dm_quotas_select_own" on public.daily_dm_quotas;
create policy "daily_dm_quotas_select_own" on public.daily_dm_quotas
  for select to authenticated using (auth.uid() = user_id);

drop policy if exists "posts_select_auth" on public.posts;
create policy "posts_select_auth" on public.posts
  for select to authenticated using (true);

drop policy if exists "posts_insert_own" on public.posts;
create policy "posts_insert_own" on public.posts
  for insert to authenticated with check (auth.uid() = author_id);

drop policy if exists "reports_insert_own" on public.reports;
create policy "reports_insert_own" on public.reports
  for insert to authenticated with check (auth.uid() = reporter_id);

-- 3. Self Account Deletion RPC
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from auth.users where id = auth.uid();
end;
$$;
