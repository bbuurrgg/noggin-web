-- API keys: the per-request check, limits, expiry, the request log and what
-- owners may change.
begin;
select plan(23);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000f1', 'keys@test.local'),
  ('00000000-0000-0000-0000-0000000000f2', 'snoop@test.local');

create function pg_temp.act_as(user_id uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', user_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

-- The owner creates two keys. Values the owner may not choose are reset.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f1');
insert into public.api_keys (user_id, name, key_prefix, key_hash, rate_limit_per_minute, revoked_at)
values
  ('00000000-0000-0000-0000-0000000000f1', 'Website', 'ngn_live_aaaa...', 'hash-a', 6000, now()),
  ('00000000-0000-0000-0000-0000000000f1', 'Script', 'ngn_live_bbbb...', 'hash-b', 120, null);
select is(
  (select rate_limit_per_minute from public.api_keys where key_hash = 'hash-a'), 120,
  'an owner cannot choose a higher limit'
);
select is(
  (select revoked_at from public.api_keys where key_hash = 'hash-a'), null,
  'a key cannot be created already revoked'
);
select throws_ok(
  $$ insert into public.api_keys (user_id, name, key_prefix, key_hash, expires_at)
     values ('00000000-0000-0000-0000-0000000000f1', 'Old', 'p', 'hash-old', now() - interval '1 day') $$,
  '23514', 'The expiry date must be in the future.',
  'a key cannot be created already expired'
);

-- What the owner may change afterwards.
select lives_ok(
  $$ update public.api_keys set name = 'Marketing site' where key_hash = 'hash-a' $$,
  'an owner can rename a key'
);
select throws_ok(
  $$ update public.api_keys set scopes = array['*', 'read', 'write'] where key_hash = 'hash-a' $$,
  '23514', null,
  'an owner cannot change a key''s scopes'
);
select throws_ok(
  $$ update public.api_keys set rate_limit_per_minute = 6000 where key_hash = 'hash-a' $$,
  '23514', null,
  'an owner cannot raise a key''s limit'
);
select lives_ok(
  $$ update public.api_keys set expires_at = now() + interval '30 days' where key_hash = 'hash-a' $$,
  'an owner can set an expiry'
);
select throws_ok(
  $$ update public.api_keys set expires_at = now() + interval '60 days' where key_hash = 'hash-a' $$,
  '23514', 'An API key''s expiry can only be brought forward.',
  'an owner cannot extend an expiry'
);
select throws_ok(
  $$ update public.api_keys set expires_at = null where key_hash = 'hash-a' $$,
  '23514', null,
  'an owner cannot remove an expiry'
);
update public.api_keys set revoked_at = now() where key_hash = 'hash-a';
select throws_ok(
  $$ update public.api_keys set revoked_at = null where key_hash = 'hash-a' $$,
  '23514', 'A revoked API key cannot be restored.',
  'a revoked key cannot be restored'
);

-- Clients cannot run the check or write the log.
select throws_ok(
  $$ select public.api_key_begin_request('hash-b', 'GET', '/boards', null) $$,
  '42501', null,
  'signed-in users cannot call the request check'
);
select throws_ok(
  $$ insert into public.api_key_requests (key_id, method, path)
     select id, 'GET', '/fake' from public.api_keys where key_hash = 'hash-b' $$,
  '42501', null,
  'signed-in users cannot write to the request log'
);

-- The APIs (service role) run the check for every request.
reset role;
set local role service_role;
select is(
  public.api_key_begin_request('hash-a', 'GET', '/boards', '203.0.113.9') ->> 'status',
  'invalid', 'a revoked key is refused'
);
select is(
  public.api_key_begin_request('no-such-hash', 'GET', '/boards', null) ->> 'status',
  'invalid', 'an unknown key is refused'
);

create temp table first_request as
  select public.api_key_begin_request('hash-b', 'post', '/boards/x/items', '203.0.113.9') as result;
select is(
  (select result ->> 'status' from first_request), 'ok',
  'a valid key is accepted'
);
select is(
  (select (result ->> 'remaining')::int from first_request), 119,
  'the response says how many requests are left this minute'
);
select public.api_key_finish_request((select (result ->> 'request_id')::bigint from first_request), 201);
select results_eq(
  $$ select method, path, status, ip_address from public.api_key_requests
     where key_id in (select id from public.api_keys where user_id = '00000000-0000-0000-0000-0000000000f1') $$,
  $$ values ('POST'::text, '/boards/x/items'::text, 201, '203.0.113.9'::text) $$,
  'the request is recorded with its response status'
);

-- The limit: 3 per minute for this test.
update public.api_keys set rate_limit_per_minute = 3 where key_hash = 'hash-b';
select public.api_key_begin_request('hash-b', 'GET', '/boards', null);
select public.api_key_begin_request('hash-b', 'GET', '/boards', null);
create temp table limited as
  select public.api_key_begin_request('hash-b', 'GET', '/boards', null) as result;
select is(
  (select result ->> 'status' from limited), 'rate_limited',
  'requests over the limit are refused'
);
select ok(
  (select (result ->> 'retry_after')::int between 1 and 60 from limited),
  'a refused request says when to retry'
);
select is(
  (select count(*) from public.api_key_requests
   where key_id in (select id from public.api_keys where user_id = '00000000-0000-0000-0000-0000000000f1'))::int, 3,
  'refused requests are not recorded'
);

update public.api_keys set expires_at = now() - interval '1 second' where key_hash = 'hash-b';
select is(
  public.api_key_begin_request('hash-b', 'GET', '/boards', null) ->> 'status',
  'expired', 'an expired key is refused'
);

-- Only the owner sees a key's requests.
reset role;
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f2');
select is(
  (select count(*) from public.api_key_requests)::int, 0,
  'other users cannot see a key''s requests'
);
reset role;
select pg_temp.act_as('00000000-0000-0000-0000-0000000000f1');
select is(
  (select count(*) from public.api_key_requests)::int, 3,
  'the owner can see their key''s requests'
);

select * from finish();
rollback;
