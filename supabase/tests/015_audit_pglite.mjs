// Standalone PGlite verification for migration 015 (audit hardening).
// Usage: npm i @electric-sql/pglite && node supabase/tests/015_audit_pglite.mjs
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
const files = ['lovehub_docs/schema.sql', ...fs.readdirSync(root + '/supabase/migrations').filter(f=>f.endsWith('.sql') && !f.startsWith('002')).sort().map(f=>'supabase/migrations/'+f)];
for (const f of files) {
  let sql = fs.readFileSync(root + '/' + f, 'utf8').replace(/create extension[^;]*;/gi, '');
  try { await db.exec(sql); console.log('OK', f); }
  catch(e) { console.log('FAIL', f, e.message); process.exit(1); }
}
// Re-run 015 for idempotency
try {
  await db.exec(fs.readFileSync(root + '/supabase/migrations/015_audit_security_media_hardening.sql', 'utf8'));
  console.log('OK re-run 015');
} catch(e) { console.log('FAIL re-run 015', e.message); process.exit(1); }

const A='11111111-1111-1111-1111-111111111111';
const B='22222222-2222-2222-2222-222222222222';
const C='33333333-3333-3333-3333-333333333333';
await db.exec(`
  insert into auth.users(id,email,email_confirmed_at) values
    ('${A}','a@test.com',now()),('${B}','b@test.com',now()),('${C}','c@test.com',now());
  insert into public.users(id,email,full_name,lat,lng,last_active_at,birth_date) values
    ('${A}','a@test.com','Alice',22.58,88.37,now(),'1990-01-01'),
    ('${B}','b@test.com','Bob',22.59,88.38,now(),'1990-01-01'),
    ('${C}','c@test.com','Cara',22.60,88.39,now(),'1990-01-01');
`);
async function tx(uid, role, fn, headers = null) {
  return await db.transaction(async (t) => {
    await t.exec(`select set_config('request.jwt.claim.sub', '${uid}', true); set local role ${role};`);
    if (headers) await t.exec(`select set_config('request.headers', '${headers.replaceAll("'", "''")}', true);`);
    return await fn(t);
  });
}
const headers = JSON.stringify({host:'proj.supabase.co','x-forwarded-proto':'https'});
const asUser = (uid, sql, params=[], h=headers) => tx(uid, 'authenticated', t=>t.query(sql, params), h);
async function rpc(uid, sql, params=[]) {
  const r = await asUser(uid, sql, params);
  return r.rows[0]?.r;
}
let failures = 0;
function check(name, cond, extra='') {
  if (cond) console.log('PASS', name);
  else { failures++; console.log('FAIL', name, extra); }
}
async function expectError(name, fn, pattern) {
  try { await fn(); check(name, false, 'no error'); }
  catch (e) { const ok = !pattern || new RegExp(pattern, 'i').test(e.message); check(name + ' [' + e.message + ']', ok); }
}

// 1. Mutual block policies
await asUser(A, `insert into public.posts (author_id, body, image_url) values ('${A}', 'A post', '')`);
let r = await asUser(B, `select id from public.posts where author_id='${A}'`);
check('B sees A post before block', r.rows.length === 1);
await asUser(B, `insert into public.user_blocks (blocker_id, blocked_id) values ('${B}', '${A}')`);
r = await asUser(A, `select id from public.posts where author_id='${A}'`);
check('blocked A still sees own post', r.rows.length === 1);
r = await asUser(B, `select id from public.posts where author_id='${A}'`);
check('B hides A post after block', r.rows.length === 0, JSON.stringify(r.rows));
r = await asUser(C, `select id from public.posts where author_id='${A}'`);
check('C still sees A post', r.rows.length === 1);
await db.exec(`delete from public.user_blocks`);

// 2. Adult birth date trigger
await expectError('under-18 birth date rejected', () => asUser(C, `update public.users set birth_date = current_date - interval '17 years' where id='${C}'`), 'USER_MUST_BE_18');
await expectError('under-18 insert rejected', () => asUser(C, `insert into public.users(id,email,full_name,birth_date) values (gen_random_uuid(),'x@test.com','X',current_date - interval '10 years')`), 'USER_MUST_BE_18');
await expectError('disposable email users insert rejected', () => db.exec(`insert into public.users(id,email,full_name) values (gen_random_uuid(),'x@mailinator.com','X')`), 'DISPOSABLE_EMAIL');
r = await asUser(C, `select public.check_email_allowed('x@yopmail.com') as r`);
check('check_email_allowed rejects disposable', r.rows[0]?.r?.ok === false && r.rows[0]?.r?.error === 'DISPOSABLE_EMAIL', JSON.stringify(r.rows));
r = await asUser(C, `select public.check_email_allowed('ok@example.com') as r`);
check('check_email_allowed allows normal', r.rows[0]?.r?.ok === true, JSON.stringify(r.rows));
await expectError('disposable auth user rejected', () => db.exec(`insert into auth.users(id,email) values (gen_random_uuid(),'bad@guerrillamail.com')`), 'DISPOSABLE');

// 3. Private chat-media and media RPC
const bucket = await db.query(`select public, file_size_limit, allowed_mime_types from storage.buckets where id='chat-media'`);
check('chat-media bucket private', bucket.rows[0]?.public === false, JSON.stringify(bucket.rows));
r = await asUser(C, `select id from storage.objects where bucket_id='chat-media'`);
check('public read has no policy', r.rows.length === 0, JSON.stringify(r.rows));
// insert own object
let ins = await asUser(A, `insert into storage.objects (bucket_id, name, owner_id, metadata) values ('chat-media', '${A}/photo.jpg', '${A}', '{"mimetype":"image/jpeg","size":1234}'::jsonb) returning id`);
check('owner can insert object', ins.rows.length === 1);
// B cannot read before conversation message
r = await asUser(B, `select id from storage.objects where bucket_id='chat-media'`);
check('non-participant cannot read media object', r.rows.length === 0, JSON.stringify(r.rows));
// A validates & sends image
const imgUrl = `https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/photo.jpg`;
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', '${imgUrl}', null) as r`);
check('A image message ok', r?.ok === true, JSON.stringify(r));
// B now reads media object, C not
r = await asUser(B, `select id from storage.objects where bucket_id='chat-media'`);
check('participant can read media object', r.rows.length === 1, JSON.stringify(r.rows));
r = await asUser(C, `select id from storage.objects where bucket_id='chat-media'`);
check('third party cannot read media object', r.rows.length === 0, JSON.stringify(r.rows));
// Host spoof rejected
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://evil.example.com/storage/v1/object/public/chat-media/${A}/photo.jpg', null) as r`);
check('wrong host rejected', r?.ok === false && r?.error === 'INVALID_MEDIA_URL', JSON.stringify(r));
// wrong project host rejected
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://other.supabase.co/storage/v1/object/public/chat-media/${A}/photo.jpg', null) as r`);
check('wrong project rejected', r?.ok === false && r?.error === 'INVALID_MEDIA_URL', JSON.stringify(r));
// other user's folder rejected
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://proj.supabase.co/storage/v1/object/public/chat-media/${B}/photo.jpg', null) as r`);
check('other sender folder rejected', r?.ok === false && r?.error === 'INVALID_MEDIA_URL', JSON.stringify(r));
// missing object rejected
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/missing.jpg', null) as r`);
check('missing object rejected', r?.ok === false && r?.error === 'MEDIA_NOT_FOUND', JSON.stringify(r));
// MIME mismatch rejected
await asUser(A, `insert into storage.objects (bucket_id, name, owner_id, metadata) values ('chat-media', '${A}/fake.png', '${A}', '{"mimetype":"application/pdf","size":1234}'::jsonb)`);
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/fake.png', null) as r`);
check('disallowed MIME rejected', r?.ok === false && r?.error === 'MEDIA_TYPE_NOT_ALLOWED', JSON.stringify(r));
// Too large rejected
await asUser(A, `insert into storage.objects (bucket_id, name, owner_id, metadata) values ('chat-media', '${A}/big.jpg', '${A}', '{"mimetype":"image/jpeg","size":9999999}'::jsonb)`);
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/big.jpg', null) as r`);
check('oversize media rejected', r?.ok === false && r?.error === 'MEDIA_TOO_LARGE', JSON.stringify(r));
// invalid metadata rejected
await asUser(A, `insert into storage.objects (bucket_id, name, owner_id, metadata) values ('chat-media', '${A}/nometa.jpg', '${A}', '{}'::jsonb)`);
r = await rpc(A, `select public.send_media_message_guarded('${B}'::uuid, '', 5, 'image', 'https://proj.supabase.co/storage/v1/object/public/chat-media/${A}/nometa.jpg', null) as r`);
check('invalid metadata rejected', r?.ok === false && r?.error === 'INVALID_MEDIA_METADATA', JSON.stringify(r));

// 4. Text send trim/length/rate limit
r = await rpc(C, `select public.send_message_guarded('${A}'::uuid, '   ', 5) as r`);
check('empty trimmed text rejected', r?.ok === false && r?.error === 'EMPTY_MESSAGE', JSON.stringify(r));
r = await rpc(C, `select public.send_message_guarded('${A}'::uuid, repeat('a', 2001), 5) as r`);
check('too-long text rejected', r?.ok === false && r?.error === 'MESSAGE_TOO_LONG', JSON.stringify(r));
r = await rpc(C, `select public.send_message_guarded('${A}'::uuid, '  hello  ', 5) as r`);
check('trimmed text send ok', r?.ok === true, JSON.stringify(r));
let body = await asUser(C, `select body from public.messages where id='${r.message_id}'`);
check('text stored trimmed', body.rows[0]?.body === 'hello', JSON.stringify(body.rows));
// rate limit: insert 29 more recent messages directly for C and then RPC should reject
await db.exec(`insert into public.messages(conversation_id, sender_id, body) select '${r.conversation_id}', '${C}', 'x' from generate_series(1,29)`);
r = await rpc(C, `select public.send_message_guarded('${A}'::uuid, 'one more', 5) as r`);
check('rate limit triggers after 30/min', r?.ok === false && r?.error === 'RATE_LIMITED', JSON.stringify(r));
// clear recent messages and check gate? no

// 5. Conversation/messages hidden on block and chat summary excludes
const ab = await db.query(`select id from public.conversations where user_a='${A}' and user_b='${B}'`);
const abConvId = ab.rows[0].id;
await db.exec(`insert into public.user_blocks (blocker_id, blocked_id) values ('${B}', '${A}')`);
r = await asUser(A, `select id from public.conversations where id='${abConvId}'`);
check('blocked conversations hidden', r.rows.length === 0, JSON.stringify(r.rows));
r = await asUser(A, `select id from public.messages where conversation_id='${abConvId}'`);
check('blocked messages hidden', r.rows.length === 0, JSON.stringify(r.rows));
r = await rpc(A, `select public.get_my_chat_summary() as r`);
check('chat summary excludes blocked conversation', !(r?.conversations ?? []).some(c => c.id === abConvId), JSON.stringify(r));
r = await rpc(A, `select public.mark_conversation_read('${abConvId}'::uuid) as r`);
check('mark read forbidden on blocked conversation', r?.ok === false && r?.error === 'FORBIDDEN', JSON.stringify(r));
await db.exec(`delete from public.user_blocks`);

console.log(failures === 0 ? 'ALL TESTS PASSED' : `${failures} TEST(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
