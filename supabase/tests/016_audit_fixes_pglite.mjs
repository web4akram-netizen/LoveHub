// Standalone PGlite verification for migration 016 (audit follow-up).
// Usage: npm i @electric-sql/pglite && node supabase/tests/016_audit_fixes_pglite.mjs
import { PGlite } from '@electric-sql/pglite';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = process.env.LOVEHUB_ROOT
  ? path.resolve(process.env.LOVEHUB_ROOT)
  : path.resolve(here, '../..');
const db = new PGlite();
await db.exec(`
  create role anon; create role authenticated; create role service_role;
  grant usage on schema public to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
  alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
  create schema if not exists auth;
  grant usage on schema auth to anon, authenticated, service_role;
  create table auth.users (id uuid primary key, email text, email_confirmed_at timestamptz);
  create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
  create schema if not exists storage;
  grant usage on schema storage to authenticated, service_role;
  create table storage.buckets (id text primary key, name text, public boolean default false, file_size_limit bigint, allowed_mime_types text[]);
  create table storage.objects (
    id uuid primary key default gen_random_uuid(),
    bucket_id text,
    name text,
    owner uuid,
    owner_id text,
    metadata jsonb
  );
  alter table storage.objects enable row level security;
  create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
  grant all on storage.buckets to authenticated, service_role;
  grant all on storage.objects to authenticated, service_role;
`);

const files = [
  'lovehub_docs/schema.sql',
  ...fs.readdirSync(root + '/supabase/migrations')
    .filter((f) => f.endsWith('.sql') && !f.startsWith('002'))
    .sort()
    .map((f) => 'supabase/migrations/' + f),
];
for (const f of files) {
  const sql = fs.readFileSync(root + '/' + f, 'utf8')
    .replace(/create extension[^;]*;/gi, '');
  try {
    await db.exec(sql);
    console.log('OK', f);
  } catch (e) {
    console.log('FAIL', f, e.message);
    process.exit(1);
  }
}

try {
  await db.exec(
    fs.readFileSync(
      root + '/supabase/migrations/016_audit_reply_gate_grants_locking.sql',
      'utf8',
    ),
  );
  console.log('OK re-run 016');
} catch (e) {
  console.log('FAIL re-run 016', e.message);
  process.exit(1);
}

const A = '11111111-1111-1111-1111-111111111111';
const B = '22222222-2222-2222-2222-222222222222';
const C = '33333333-3333-3333-3333-333333333333';
const D = '44444444-4444-4444-4444-444444444444';
const E = '55555555-5555-5555-5555-555555555555';
await db.exec(`
  insert into auth.users(id,email,email_confirmed_at) values
    ('${A}','a@test.com',now()),('${B}','b@test.com',now()),
    ('${C}','c@test.com',now()),('${D}','d@test.com',now()),
    ('${E}','e@test.com',now());
  insert into public.users(id,email,full_name,lat,lng,last_active_at,birth_date) values
    ('${A}','a@test.com','Alice',22.58,88.37,now(),'1990-01-01'),
    ('${B}','b@test.com','Bob',22.59,88.38,now(),'1990-01-01'),
    ('${C}','c@test.com','Cara',22.60,88.39,now(),'1990-01-01');
`);

async function tx(uid, role, fn, headers = null) {
  return await db.transaction(async (t) => {
    await t.exec(
      `select set_config('request.jwt.claim.sub', '${uid}', true); set local role ${role};`,
    );
    if (headers) {
      await t.exec(
        `select set_config('request.headers', '${headers.replaceAll("'", "''")}', true);`,
      );
    }
    return await fn(t);
  });
}
const headers = JSON.stringify({
  host: 'proj.supabase.co',
  'x-forwarded-proto': 'https',
});
const asUser = (uid, sql, params = [], h = headers) =>
  tx(uid, 'authenticated', (t) => t.query(sql, params), h);
async function rpc(uid, sql, params = []) {
  const r = await asUser(uid, sql, params);
  return r.rows[0]?.r;
}
let failures = 0;
function check(name, cond, extra = '') {
  if (cond) console.log('PASS', name);
  else {
    failures++;
    console.log('FAIL', name, extra);
  }
}
async function expectError(name, fn, pattern) {
  try {
    await fn();
    check(name, false, 'no error');
  } catch (e) {
    const ok = !pattern || new RegExp(pattern, 'i').test(e.message);
    check(name + ' [' + e.message + ']', ok);
  }
}

// ---------------------------------------------------------------------------
// 1. Reply-Gate is server-enforced at 5 even with a huge client-supplied limit
// ---------------------------------------------------------------------------
for (let i = 1; i <= 5; i++) {
  const r = await rpc(
    A,
    `select public.send_message_guarded('${B}'::uuid, 'hello ${i}', 999) as r`,
  );
  check(
    `text message ${i} accepted with p_reply_gate_limit=999`,
    r?.ok === true,
    JSON.stringify(r),
  );
}
let r = await rpc(
  A,
  `select public.send_message_guarded('${B}'::uuid, 'sixth text', 999) as r`,
);
check(
  'text reply gate rejects sixth message despite p_reply_gate_limit=999',
  r?.ok === false &&
    r?.error === 'REPLY_GATE_LOCKED' &&
    r?.unreplied_streak === 5,
  JSON.stringify(r),
);

// How many rows were actually stored in the A-B conversation?
let r2 = await db.query(
  `select count(*)::int as c from public.messages m
   join public.conversations c on c.id = m.conversation_id
   where c.user_a = '${A}' and c.user_b = '${B}'`,
);
check(
  'text reply gate stored exactly 5 messages',
  r2.rows[0]?.c === 5,
  JSON.stringify(r2.rows),
);

// Media reply gate also hard-codes 5.
await asUser(
  A,
  `insert into storage.objects (bucket_id, name, owner_id, metadata)
   values ('chat-media', '${A}/photo.jpg', '${A}',
           '{"mimetype":"image/jpeg","size":1234}'::jsonb)`,
);
const imgUrl = `https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/photo.jpg`;
for (let i = 1; i <= 5; i++) {
  const m = await rpc(
    A,
    `select public.send_media_message_guarded('${C}'::uuid, '', 999, 'image', '${imgUrl}', null) as r`,
  );
  check(
    `media message ${i} accepted with p_reply_gate_limit=999`,
    m?.ok === true,
    JSON.stringify(m),
  );
}
r = await rpc(
  A,
  `select public.send_media_message_guarded('${C}'::uuid, '', 999, 'image', '${imgUrl}', null) as r`,
);
check(
  'media reply gate rejects sixth message despite p_reply_gate_limit=999',
  r?.ok === false &&
    r?.error === 'REPLY_GATE_LOCKED' &&
    r?.unreplied_streak === 5,
  JSON.stringify(r),
);

// ---------------------------------------------------------------------------
// 2. public.users privileged columns cannot be self-modified
// ---------------------------------------------------------------------------
r = await db.query(`
  select
    has_column_privilege('authenticated', 'public.users', 'is_suspended', 'UPDATE') as suspended_upd,
    has_column_privilege('authenticated', 'public.users', 'phone_verified', 'UPDATE') as phone_upd,
    has_column_privilege('authenticated', 'public.users', 'is_email_verified', 'UPDATE') as email_verified_upd,
    has_column_privilege('authenticated', 'public.users', 'email', 'UPDATE') as email_upd,
    has_column_privilege('authenticated', 'public.users', 'full_name', 'UPDATE') as full_name_upd,
    has_column_privilege('authenticated', 'public.users', 'lat', 'UPDATE') as lat_upd,
    has_column_privilege('authenticated', 'public.users', 'full_name', 'INSERT') as full_name_ins,
    has_column_privilege('authenticated', 'public.users', 'is_suspended', 'INSERT') as suspended_ins,
    has_table_privilege('authenticated', 'public.users', 'INSERT') as table_ins,
    has_table_privilege('authenticated', 'public.users', 'UPDATE') as table_upd
`);
r2 = r.rows[0];
check(
  'is_suspended/phone_verified/email have no update privilege',
  r2.suspended_upd === false &&
    r2.phone_upd === false &&
    r2.email_verified_upd === false &&
    r2.email_upd === false,
  JSON.stringify(r2),
);
check(
  'profile columns remain updatable/insertable',
  r2.full_name_upd === true &&
    r2.lat_upd === true &&
    r2.full_name_ins === true &&
    r2.suspended_ins === false,
  JSON.stringify(r2),
);
check(
  'table-level insert/update remain revoked',
  r2.table_ins === false && r2.table_upd === false,
  JSON.stringify(r2),
);

await expectError(
  'authenticated cannot self-set is_suspended',
  () =>
    asUser(
      A,
      `update public.users set is_suspended = true where id = '${A}'`,
    ),
  'permission denied',
);
await expectError(
  'authenticated cannot self-set phone_verified',
  () =>
    asUser(
      A,
      `update public.users set phone_verified = true where id = '${A}'`,
    ),
  'permission denied',
);
await expectError(
  'authenticated cannot self-set is_email_verified',
  () =>
    asUser(
      A,
      `update public.users set is_email_verified = false where id = '${A}'`,
    ),
  'permission denied',
);

r = await asUser(
  A,
  `update public.users
   set full_name = 'Alice Updated', lat = 23.0, lng = 89.0
   where id = '${A}'
   returning full_name`,
);
const updatedProfile = await db.query(
  `select full_name, lat, lng from public.users where id = '${A}'`,
);
check(
  'authenticated can update own allowed profile columns',
  r.rows[0]?.full_name === 'Alice Updated' &&
    updatedProfile.rows[0]?.lat === 23 &&
    updatedProfile.rows[0]?.lng === 89,
  JSON.stringify([r.rows, updatedProfile.rows]),
);

r = await asUser(
  D,
  `insert into public.users
     (id, email, is_email_verified, full_name, birth_date, gender, bio, avatar_url)
   values
     ('${D}', 'd@test.com', true, 'Dana', '1992-02-02', 'female', '', '')
   returning id, full_name`,
);
check(
  'authenticated onboarding insert works with granted columns',
  r.rows[0]?.id === D && r.rows[0]?.full_name === 'Dana',
  JSON.stringify(r.rows),
);

await expectError(
  'authenticated cannot insert is_suspended',
  () =>
    asUser(
      E,
      `insert into public.users
         (id, email, is_email_verified, full_name, is_suspended)
       values ('${E}', 'e@test.com', true, 'Eve', true)`,
    ),
  'permission denied',
);

console.log(failures === 0 ? 'ALL TESTS PASSED' : `${failures} TEST(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
