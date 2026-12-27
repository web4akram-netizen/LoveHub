-- Post-migration verification checks for 015_audit_security_media_hardening.
-- Run with: psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/015_audit_checks.sql
-- The script is read-only and raises an exception if any expected object,
-- policy, bucket attribute or publication entry is missing.

do $$
declare
  missing text[] := array[]::text[];
  item text;
begin
  -- Required functions.
  foreach item in array array[
    'public.users_are_blocked(uuid,uuid)',
    'public.mark_conversation_read(uuid)',
    'public.get_my_chat_summary()',
    'public._message_rate_limit_exceeded(uuid)',
    'public._chat_media_request_origin()',
    'public._validate_chat_media_object(uuid,text,text)',
    'public.send_message_guarded(uuid,text,integer)',
    'public.send_media_message_guarded(uuid,text,integer,text,text,integer)',
    'public.enforce_adult_birth_date()',
    'public.is_disposable_email(text)',
    'public.check_email_allowed(text)',
    'public.enforce_non_disposable_auth_email()'
  ] loop
    if to_regprocedure(item) is null then
      missing := array_append(missing, 'function ' || item);
    end if;
  end loop;

  -- RLS policies for mutual-block filtering.
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'posts'
      and policyname = 'posts_select_auth'
  ) then
    missing := array_append(missing, 'policy public.posts posts_select_auth');
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'conversations'
      and policyname = 'conversations_select_participant'
  ) then
    missing := array_append(missing, 'policy public.conversations conversations_select_participant');
  end if;
  if not exists (
    select 1 from pg_policies
    where schemaname = 'public' and tablename = 'messages'
      and policyname = 'messages_select_participant'
  ) then
    missing := array_append(missing, 'policy public.messages messages_select_participant');
  end if;

  -- Private chat-media bucket with limits/MIME restrictions and owner/policy setup.
  if not exists (
    select 1 from storage.buckets
    where id = 'chat-media' and public = false
      and file_size_limit is not null
      and allowed_mime_types is not null
  ) then
    missing := array_append(missing, 'private chat-media bucket with size/MIME limits');
  end if;
  if exists (
    select 1 from pg_policies
    where schemaname = 'storage' and tablename = 'objects'
      and policyname = 'chat_media_public_read'
  ) then
    missing := array_append(missing, 'chat_media_public_read policy must not exist');
  end if;
  foreach item in array array[
    'chat_media_participant_read',
    'chat_media_owner_insert',
    'chat_media_owner_update',
    'chat_media_owner_delete',
    'avatars_owner_delete',
    'post_images_owner_delete'
  ] loop
    if not exists (
      select 1 from pg_policies
      where schemaname = 'storage' and tablename = 'objects'
        and policyname = item
    ) then
      missing := array_append(missing, 'storage.objects policy ' || item);
    end if;
  end loop;

  -- Adult birth-date and disposable-email triggers.
  if not exists (
    select 1 from pg_trigger
    where tgname = 'users_enforce_adult_birth_date'
      and tgrelid = 'public.users'::regclass
      and not tgisinternal
  ) then
    missing := array_append(missing, 'trigger users_enforce_adult_birth_date');
  end if;
  if not exists (
    select 1 from pg_trigger
    where tgname = 'users_enforce_non_disposable_email'
      and tgrelid = 'public.users'::regclass
      and not tgisinternal
  ) then
    missing := array_append(missing, 'trigger users_enforce_non_disposable_email');
  end if;
  if to_regclass('auth.users') is not null and not exists (
    select 1 from pg_trigger
    where tgname = 'lovehub_enforce_non_disposable_email'
      and tgrelid = 'auth.users'::regclass
      and not tgisinternal
  ) then
    missing := array_append(missing, 'trigger auth.users lovehub_enforce_non_disposable_email');
  end if;

  -- Realtime publication entries when the publication exists.
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach item in array array['messages', 'conversations', 'notifications'] loop
      if not exists (
        select 1 from pg_publication_tables
        where pubname = 'supabase_realtime'
          and schemaname = 'public' and tablename = item
      ) then
        missing := array_append(missing, 'realtime publication table public.' || item);
      end if;
    end loop;
  end if;

  if cardinality(missing) > 0 then
    raise exception 'Migration 015 verification failed; missing: %', array_to_string(missing, ', ');
  end if;
end
$$;

-- Quick read-only inspection output for audit logs.
select 'chat-media bucket' as check_name, public, file_size_limit, allowed_mime_types
from storage.buckets where id = 'chat-media';

select tablename, policyname, cmd
from pg_policies
where (schemaname = 'public' and tablename in ('posts', 'conversations', 'messages'))
   or (schemaname = 'storage' and tablename = 'objects'
       and policyname in (
         'chat_media_participant_read', 'chat_media_owner_insert',
         'chat_media_owner_update', 'chat_media_owner_delete',
         'avatars_owner_delete', 'post_images_owner_delete'
       ))
order by schemaname, tablename, policyname;
