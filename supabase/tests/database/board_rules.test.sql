-- Board, stage and item rules that used to live in the clients.
begin;
select plan(19);

insert into auth.users (id, email)
values ('00000000-0000-0000-0000-0000000000b1', 'owner@test.local');

create function pg_temp.act_as(user_id uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', user_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

select pg_temp.act_as('00000000-0000-0000-0000-0000000000b1');

-- create_board: board, owner membership and default stages together.
create temp table ids as select public.create_board('  Mobile   app ', 'Q1', 'list') as board_id;
select is((select name from public.boards), 'Mobile app', 'board name is trimmed');
select is((select board_type from public.boards), 'list', 'board type is kept');
select is(
  (select role from public.board_members where user_id = auth.uid()),
  'owner', 'creator becomes owner'
);
select results_eq(
  $$ select name from public.stages order by sort_order $$,
  array['To Do', 'In Progress', 'Done'],
  'default stages are created in order'
);

-- Item numbers are assigned per board, never reused and never changed.
insert into public.tasks (board_id, title, status, item_type)
select board_id, t.title, 'To Do', t.kind
from ids, (values ('First', 'task'), ('Second', 'epic'), ('Third', 'bug')) as t(title, kind);
select results_eq(
  $$ select item_number from public.tasks order by item_number $$,
  array[1, 2, 3],
  'items are numbered 1, 2, 3'
);
select is(
  (select count(*) from public.tasks where item_type in ('epic', 'bug'))::int, 2,
  'epics and bugs are accepted'
);

delete from public.tasks where item_number = 3;
insert into public.tasks (board_id, title, status) select board_id, 'Fourth', 'To Do' from ids;
select is(
  (select item_number from public.tasks where title = 'Fourth'), 4,
  'a deleted item''s number is not reused'
);

update public.tasks set item_number = 99 where title = 'First';
select is(
  (select item_number from public.tasks where title = 'First'), 1,
  'item numbers cannot be changed'
);

insert into public.tasks (board_id, title, status, item_number)
select board_id, 'Fifth', 'To Do', 1 from ids;
select is(
  (select item_number from public.tasks where title = 'Fifth'), 5,
  'a client-supplied item number is ignored'
);

-- Stages: unique names, atomic rename, ordering and delete.
select throws_ok(
  $$ select public.create_stage(board_id, 'done') from ids $$,
  '23505', null, 'stage names are unique per board, ignoring case'
);

select lives_ok(
  $$ select public.create_stage(board_id, 'Review') from ids $$,
  'a new stage can be added'
);
select is(
  (select sort_order from public.stages where name = 'Review'), 3,
  'a new stage goes to the end'
);

select public.rename_stage((select id from public.stages where name = 'To Do'), 'Backlog');
select is(
  (select count(*) from public.tasks where status = 'Backlog')::int, 4,
  'renaming a stage moves its items'
);
select is(
  (select count(*) from public.tasks where status = 'To Do')::int, 0,
  'no items are left under the old name'
);

select public.reorder_stages(
  (select board_id from ids),
  array(select id from public.stages order by sort_order desc)
);
select results_eq(
  $$ select name from public.stages order by sort_order $$,
  array['Review', 'Done', 'In Progress', 'Backlog'],
  'stages follow the given order'
);

select public.delete_stage((select id from public.stages where name = 'Backlog'));
select is(
  (select count(*) from public.tasks)::int, 0,
  'deleting a stage deletes its items'
);

-- Custom stages from the MCP server, in the given order.
create temp table sprint as
  select public.create_board('Sprint', null, 'project', array['Backlog', 'Doing']) as board_id;
select results_eq(
  $$ select s.name from public.stages s join sprint using (board_id)
     order by s.sort_order $$,
  array['Backlog', 'Doing'],
  'create_board accepts custom stages in order'
);
select is(
  (select count(*) from public.board_members where role = 'owner')::int, 2,
  'every created board has its owner as a member'
);

-- Reactions toggle.
insert into public.board_messages (board_id, author_id, body)
select board_id, auth.uid(), 'Hello' from ids;
select public.toggle_board_message_reaction((select id from public.board_messages), '👍');
select public.toggle_board_message_reaction((select id from public.board_messages), '👍');
select is(
  (select count(*) from public.board_message_reactions)::int, 0,
  'reacting twice removes the reaction'
);

select * from finish();
rollback;
