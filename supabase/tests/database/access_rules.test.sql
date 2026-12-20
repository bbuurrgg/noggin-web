-- Row-level security: who can see and change boards, items and API keys.
begin;
select plan(13);

-- Users: owner, editor, viewer and an outsider.
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'owner@test.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'editor@test.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'viewer@test.local'),
  ('00000000-0000-0000-0000-0000000000a4', 'outsider@test.local');

create function pg_temp.act_as(user_id uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', user_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

-- The owner creates a board; the other two are added as editor and viewer.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a1');
create temp table ids as select public.create_board('Launch', null, 'project') as board_id;
grant select on ids to authenticated;
reset role;

insert into public.board_members (board_id, user_id, role)
select board_id, '00000000-0000-0000-0000-0000000000a2'::uuid, 'editor' from ids
union all
select board_id, '00000000-0000-0000-0000-0000000000a3'::uuid, 'viewer' from ids;

insert into public.tasks (board_id, title, status)
select board_id, 'Seed item', 'To Do' from ids;

-- Outsider sees nothing.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a4');
select is((select count(*) from public.boards)::int, 0, 'outsider cannot see the board');
select is((select count(*) from public.tasks)::int, 0, 'outsider cannot see items');
select is((select count(*) from public.stages)::int, 0, 'outsider cannot see stages');
reset role;

-- Viewer can read but not write.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a3');
select is((select count(*) from public.tasks)::int, 1, 'viewer can see items');
update public.tasks set title = 'Changed by viewer';
reset role;
select is((select title from public.tasks where board_id = (select board_id from ids)), 'Seed item', 'viewer cannot edit items');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000a3');
select throws_ok(
  $$ insert into public.tasks (board_id, title, status) select board_id, 'x', 'To Do' from ids $$,
  '42501', null, 'viewer cannot create items'
);
reset role;

-- Editor can write.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a2');
update public.tasks set title = 'Changed by editor';
reset role;
select is((select title from public.tasks where board_id = (select board_id from ids)), 'Changed by editor', 'editor can edit items');

-- Only the owner may delete the board.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000a2');
select throws_ok(
  $$ select public.delete_owned_board(board_id) from ids $$,
  null, null, 'editor cannot delete the board'
);
reset role;

-- API keys are private to their owner and invisible to anon.
insert into public.api_keys (user_id, name, key_prefix, key_hash)
values ('00000000-0000-0000-0000-0000000000a1', 'CI', 'ngn_live_abc...', 'hash-1');

select pg_temp.act_as('00000000-0000-0000-0000-0000000000a2');
select is((select count(*) from public.api_keys)::int, 0, 'users cannot see other users'' API keys');
reset role;

set local role anon;
select is((select count(*) from public.api_keys)::int, 0, 'anon cannot read API keys');
reset role;

-- api_board_role is reserved for the trusted backends.
select ok(
  not has_function_privilege('authenticated', 'public.api_board_role(uuid, uuid)', 'execute'),
  'signed-in users cannot call api_board_role'
);
select ok(
  not has_function_privilege('anon', 'public.api_board_role(uuid, uuid)', 'execute'),
  'anon cannot call api_board_role'
);

-- Every table in public has row-level security on, so a new table cannot
-- ship open to anyone holding the publishable key.
reset role;
select is(
  array(
    select c.relname::text
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity
    order by 1
  ),
  array[]::text[],
  'every public table has row-level security on'
);

select * from finish();
rollback;
