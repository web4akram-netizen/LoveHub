# Supabase audit verification (migration 015)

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

Run the standalone PGlite check from a directory that has
`@electric-sql/pglite` installed (the same setup as above):

```bash
cp /path/to/LoveHub/supabase/tests/016_audit_fixes_pglite.mjs .
LOVEHUB_ROOT=/path/to/LoveHub node 016_audit_fixes_pglite.mjs
```

It loads the full schema and migrations, re-runs `016` for idempotency, verifies
that text and media sends reject a sixth message even with
`p_reply_gate_limit = 999`, and confirms `authenticated` cannot insert or
update `is_suspended`, `phone_verified`, `is_email_verified`, or `email` on
`public.users` while normal profile columns still work.
