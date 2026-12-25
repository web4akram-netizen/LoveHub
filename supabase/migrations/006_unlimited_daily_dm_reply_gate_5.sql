-- LoveHub migration 006: remove daily DM limit; reply-gate default = 5.
-- Re-run safe: function replaced in-place (same argument types), grants idempotent.
--
-- `public.daily_dm_quotas` table/policies are left in place for backwards
-- compatibility but are no longer read or written by this function.
-- A sender may send 5 unreplied messages in a row. Once the recipient replies,
-- the sender gets 5 more. Passing p_reply_gate_limit still overrides the default.

create or replace function public.send_message_guarded(
  p_recipient_id uuid,
  p_body text,
  p_reply_gate_limit integer default 5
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
  v_gate_limit integer := greatest(coalesce(p_reply_gate_limit, 5), 1);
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

    insert into public.conversations (user_a, user_b, last_sender_id, unreplied_streak)
    values (v_a, v_b, v_sender, 1)
    returning * into v_conv;
  else
    if v_conv.last_sender_id = v_sender then
      if v_conv.unreplied_streak >= v_gate_limit then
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
      -- Recipient replied: reset streak and start this sender's new run at 1.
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

revoke all on function public.send_message_guarded(uuid, text, integer) from public, anon;
grant execute on function public.send_message_guarded(uuid, text, integer)
  to authenticated, service_role;
