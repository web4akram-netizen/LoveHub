# Supabase audit verification (migrations 015–017)

Migration `015_audit_security_media_hardening.sql` adds the audit fixes for
mutual blocks, private `chat-media`, guarded messaging RPCs, the 18+ birth-date
trigger, server-side disposable-email enforcement and Realtime publication.

## 1. Metadata check (live or staging project)

Read-only; raises an error if any expected function, policy, bucket setting,
trigger or publication entry is missing.

```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/015_audit_checks.sql
```

## 2. Behavioral checks in PGlite (local, no Supabase project needed)

The standalone Node script loads `lovehub_docs/schema.sql` plus every migration
(excluding storage-bootstrap `002`), re-runs `015` for idempotency, then runs
behavioral assertions in rolled-back transactions:

```bash
mkdir -p /tmp/lovehub-audit-test && cd /tmp/lovehub-audit-test
npm init -y >/dev/null
npm i @electric-sql/pglite
cp /path/to/LoveHub/supabase/tests/015_audit_pglite.mjs .
LOVEHUB_ROOT=/path/to/LoveHub node 015_audit_pglite.mjs
```

Expected output ends with `ALL TESTS PASSED`.

Coverage:

- **Mutual blocks**: posts, conversations and messages are hidden for blocked
  pairs in both directions; `get_my_chat_summary` excludes blocked rows and
  `mark_conversation_read` returns `FORBIDDEN`.
- **Adult birth date**: under-18 `birth_date` insert/update is rejected with
  `USER_MUST_BE_18`.
- **Disposable email**: `public.users` and `auth.users` triggers reject blocked
  domains; `check_email_allowed` returns structured `DISPOSABLE_EMAIL` /
  `INVALID_EMAIL` errors for valid addresses.
- **Private chat-media**: bucket `public = false`; object reads are limited to
  participants; media RPC rejects spoofed host/project, another user's folder,
  missing object, disallowed MIME, oversize file and missing metadata; repairing
  or deleting objects is restricted to owners.
- **Messaging RPC**: empty/whitespace-only text and >2,000 characters are
  rejected, stored text is trimmed, and the 30-messages/minute rate limit
  triggers as expected.

## 3. Manual live checks after applying 015

```sql
-- Bucket must be private with limits (via SQL above or Dashboard → Storage).
-- Realtime publication should list messages, conversations, notifications:
select tablename from pg_publication_tables
where pubname = 'supabase_realtime' and schemaname = 'public'
order by tablename;
```

Also confirm in the Dashboard that `chat-images`/`chat-media` client downloads
use signed URLs (`createSignedUrlsResult`) and that the `check_email_allowed`
RPC is executable by `anon` and `authenticated` (it is granted in 015).

# Follow-up verification (migration 016)

Migration `016_audit_reply_gate_grants_locking.sql` hard-codes the 5-message
Reply-Gate in both guarded messaging RPCs, adds advisory locks around sender
rate limits and conversation creation, and replaces table-level `INSERT`/
`UPDATE` grants on `public.users` with explicit column grants.

## 4. Live apply and verification checklist — project `rtxtlgvfbjjbcyctuqyy`

Run these steps from the repository root:

```bash
cd /storage/emulated/0/Documents/LoveHub
export SUPABASE_ACCESS_TOKEN='<your-supabase-access-token>'
export SUPABASE_DB_PASSWORD='<your-database-password>'
```

- [ ] **1. Confirm migration state.** On project `rtxtlgvfbjjbcyctuqyy`,
      `015` is already applied; `016_audit_reply_gate_grants_locking.sql` and
      `017_user_handles.sql` must show as pending until applied below.

      ```bash
      supabase migration list \
        --remote=rtxtlgvfbjjbcyctuqyy \
        --password "$SUPABASE_DB_PASSWORD"
      ```

- [ ] **2. Dry-run the push.** Only the pending migrations (`016` and `017`)
      should be listed.

      ```bash
      supabase db push \
        --remote=rtxtlgvfbjjbcyctuqyy \
        --password "$SUPABASE_DB_PASSWORD" \
        --dry-run
      ```

- [ ] **3. Apply migrations `016` and `017`** (in order).

      ```bash
      supabase db push \
        --remote=rtxtlgvfbjjbcyctuqyy \
        --password "$SUPABASE_DB_PASSWORD"
      ```

      Alternative for applying the single SQL files directly in order:

      ```bash
      PGPASSWORD="$SUPABASE_DB_PASSWORD" psql \
        -h db.rtxtlgvfbjjbcyctuqyy.supabase.co \
        -p 5432 -U postgres -d postgres \
        -v ON_ERROR_STOP=1 \
        -f supabase/migrations/016_audit_reply_gate_grants_locking.sql \
        -f supabase/migrations/017_user_handles.sql
      ```

- [ ] **4. Confirm the migrations are recorded.** Re-run
      `supabase migration list --remote=rtxtlgvfbjjbcyctuqyy --password "$SUPABASE_DB_PASSWORD"`
      and check that both `016` and `017` match on local and remote.

- [ ] **5. Run the read-only live SQL checks.** This raises an error if either
      RPC still honors `p_reply_gate_limit`, advisory locks/upsert are missing,
      protected columns are self-updatable, allowed profile columns lost their
      grants, or execute grants are wrong.

      ```bash
      psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \
        -f supabase/tests/016_audit_checks.sql
      psql "$DATABASE_URL" -v ON_ERROR_STOP=1 \
        -f supabase/tests/017_handle_checks.sql
      ```

      `017_handle_checks.sql` verifies `public.users.handle` is NOT NULL with
      the format check, lowercase unique index, handle trigger, availability /
      setter RPC execute grants, handle column privileges, preserved 016
      protected-column denials, and handle fields in profile / connections /
      chat-summary RPC payloads.

- [ ] **6. Run the local behavioral checks (idempotent, rolled-back tests).**
      Run from a directory that has `@electric-sql/pglite` installed:

      ```bash
      cp /path/to/LoveHub/supabase/tests/016_audit_fixes_pglite.mjs .
      LOVEHUB_ROOT=/path/to/LoveHub node 016_audit_fixes_pglite.mjs
      ```

      Expected output ends with `ALL TESTS PASSED`. It loads the full schema and
      migrations, re-runs `016` for idempotency, verifies that text and media
      sends reject a sixth message even with `p_reply_gate_limit = 999`, and
      confirms `authenticated` cannot insert or update `is_suspended`,
      `phone_verified`, `is_email_verified`, or `email` on `public.users` while
      normal profile columns still work.

- [ ] **7. Live smoke checks in the app/API.**
      - Send five messages to a non-connected user, then attempt a sixth with
        `p_reply_gate_limit = 999`; expect `REPLY_GATE_LOCKED` and exactly five
        stored messages.
      - Accept the connection and confirm unlimited chat; disconnect and confirm
        the 5-message gate returns.
      - As an authenticated user, try updating `is_suspended`,
        `phone_verified`, `is_email_verified`, or `email` on `public.users`;
        expect `permission denied` (SQLSTATE `42501`).
      - Update `full_name`, `bio`, `lat`, `lng`, and `avatar_url`; expect success.

- [ ] **8. Live smoke checks for migration `017` handles.**
      - Open My Profile → Edit Profile, check an available User ID and save;
        confirm `@handle` appears on Profile, Connections, and Chat header.
      - Try an already-used handle in another account; expect a clear
        "already taken" message from the availability check / unique index.
      - As `authenticated`, try updating protected `public.users` columns
        (`is_suspended`, `phone_verified`, `is_email_verified`, `email`);
        expect `permission denied`.
      - Confirm `public.check_handle_available` and `public.set_my_handle` are
        executable by `authenticated` and revoked from `anon`.

Never commit the access token or database password. Re-running `016` and `017`
is safe because both are idempotent.
