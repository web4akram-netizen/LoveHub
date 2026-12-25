-- LoveHub Supabase PostgreSQL Schema + Guard RPC

create extension if not exists pgcrypto;

-- 1. Users
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  email text unique not null,
  is_email_verified boolean not null default false,
  phone_verified boolean not null default false, -- future paid phase
  full_name text not null default '',
  birth_date date,
  gender text check (gender in ('female', 'male', 'other')),
  bio text not null default '',
  avatar_url text not null default '',
  show_online_status boolean not null default true,
  hide_approximate_distance boolean not null default false,
  -- Extended partner-selection details (migration 009)
  height_cm integer,
  weight_kg integer,
  smoking_habit text,
  drinking_habit text,
  hobbies text[] not null default '{}'::text[],
  job_title text,
  company text,
  income_range text,
  hometown text,
  current_city text,
  hide_income boolean not null default true,
  hide_exact_weight boolean not null default false,
  lat double precision,
  lng double precision,
  last_active_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

-- 2. Daily new DM quota (5/day)
create table if not exists public.daily_dm_quotas (
  user_id uuid not null references public.users(id) on delete cascade,
  quota_date date not null,
  used_count int not null default 0 check (used_count >= 0 and used_count <= 5),
  primary key (user_id, quota_date)
);

-- 3. Conversations & Reply-Gate
create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references public.users(id) on delete cascade,
  user_b uuid not null references public.users(id) on delete cascade,
  last_sender_id uuid references public.users(id),
  unreplied_streak int not null default 0 check (unreplied_streak >= 0),
  updated_at timestamptz not null default now(),
  constraint users_ordered check (user_a < user_b),
  unique (user_a, user_b)
);

-- 4. Messages
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.users(id) on delete cascade,
  body text not null check (char_length(trim(body)) > 0),
  created_at timestamptz not null default now()
);

-- 5. Blocks
create table if not exists public.user_blocks (
  blocker_id uuid not null references public.users(id) on delete cascade,
  blocked_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint no_self_block check (blocker_id <> blocked_id)
);

-- Enable RLS
alter table public.users enable row level security;
alter table public.daily_dm_quotas enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.user_blocks enable row level security;

-- Basic RLS policies
create policy "users_select_authenticated" on public.users
  for select to authenticated using (true);

create policy "users_update_own" on public.users
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

create policy "blocks_manage_own" on public.user_blocks
  for all to authenticated using (auth.uid() = blocker_id) with check (auth.uid() = blocker_id);

-- Atomic RPC: sends message enforcing block, 5/day new DM quota, and Reply-Gate (max 4 unreplied)
create or replace function public.send_message_guarded(
  p_recipient_id uuid,
  p_body text,
  p_reply_gate_limit int default 4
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
  v_today date := (now() at time zone 'UTC')::date;
  v_used int := 0;
  v_msg_id uuid;
begin
  if v_sender is null then
    return jsonb_build_object('ok', false, 'error', 'UNAUTHENTICATED');
  end if;

  if v_sender = p_recipient_id then
    return jsonb_build_object('ok', false, 'error', 'SELF_MESSAGE');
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

    insert into public.daily_dm_quotas (user_id, quota_date, used_count)
    values (v_sender, v_today, 0)
    on conflict (user_id, quota_date) do nothing;

    select used_count into v_used
    from public.daily_dm_quotas
    where user_id = v_sender and quota_date = v_today
    for update;

    if v_used >= 5 then
      return jsonb_build_object('ok', false, 'error', 'DAILY_DM_LIMIT_REACHED');
    end if;

    insert into public.conversations (user_a, user_b, last_sender_id, unreplied_streak)
    values (v_a, v_b, v_sender, 1)
    returning * into v_conv;

    update public.daily_dm_quotas
    set used_count = used_count + 1
    where user_id = v_sender and quota_date = v_today;
  else
    if v_conv.last_sender_id = v_sender then
      if v_conv.unreplied_streak >= p_reply_gate_limit then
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
