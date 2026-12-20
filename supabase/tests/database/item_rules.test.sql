-- Item rules enforced for every writer: stages by id, parents, board moves.
begin;
select plan(23);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000c1', 'editor@test.local'),
  ('00000000-0000-0000-0000-0000000000c2', 'other@test.local');

create function pg_temp.act_as(user_id uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', user_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

select pg_temp.act_as('00000000-0000-0000-0000-0000000000c1');
create temp table b as
  select public.create_board('Main') as id, public.create_board('Side') as other_id;
create temp table st as
  select
    (select s.id from public.stages s, b where s.board_id = b.id and s.name = 'To Do') as todo,
    (select s.id from public.stages s, b where s.board_id = b.id and s.name = 'Done') as done,
    (select s.id from public.stages s, b where s.board_id = b.other_id and s.name = 'Done') as other_done;

-- Creating ---------------------------------------------------------------------
insert into public.tasks (board_id, title) select id, '  Plan   the   launch ' from b;
select is(
  (select stage_id from public.tasks where title = 'Plan the launch'),
  (select todo from st),
  'with no stage given, an item goes to the first stage'
);
select is(
  (select status from public.tasks where title = 'Plan the launch'), 'To Do',
  'status holds the stage name'
);

insert into public.tasks (board_id, title, status) select id, 'By name', ' done ' from b;
select is(
  (select stage_id from public.tasks where title = 'By name'),
  (select done from st),
  'a stage name is resolved to its id, ignoring case and spaces'
);

insert into public.tasks (board_id, title, stage_id, status)
select b.id, 'Id wins', st.done, 'To Do' from b, st;
select is(
  (select status from public.tasks where title = 'Id wins'), 'Done',
  'when both are given, stage_id decides and status follows it'
);

select throws_ok(
  $$ insert into public.tasks (board_id, title, status) select id, 'Lost', 'Todo' from b $$,
  '23514', 'There is no stage named "Todo" on this board.',
  'an unknown stage name is rejected'
);
select throws_ok(
  $$ insert into public.tasks (board_id, title, stage_id) select b.id, 'Wrong board', st.other_done from b, st $$,
  '23514', null,
  'a stage from another board is rejected'
);

-- Moving -----------------------------------------------------------------------
update public.tasks set stage_id = (select done from st) where title = 'Plan the launch';
select is(
  (select status from public.tasks where title = 'Plan the launch'), 'Done',
  'moving by stage id updates the name'
);
update public.tasks set status = 'in progress' where title = 'Plan the launch';
select is(
  (select s.name from public.tasks t join public.stages s on s.id = t.stage_id
   where t.title = 'Plan the launch'),
  'In Progress',
  'older clients can still move by stage name'
);
select is(
  array(select distinct event_type from public.board_activity
        where board_id = (select id from b) and subject = 'Plan the launch'
          and event_type <> 'task_created'),
  array['task_moved'],
  'a move is logged as a move'
);
select throws_ok(
  $$ update public.tasks set status = 'Nowhere' where title = 'Plan the launch' $$,
  '23514', null,
  'moving to an unknown stage name is rejected'
);
select throws_ok(
  $$ update public.tasks set board_id = (select other_id from b) where title = 'Id wins' $$,
  '23514', 'Items cannot be moved to another board.',
  'items cannot move between boards'
);

-- Parents ----------------------------------------------------------------------
insert into public.tasks (board_id, title, item_type) select id, 'Epic', 'epic' from b;
insert into public.tasks (board_id, title, item_type, parent_task_id)
select id, 'Story', 'story', (select t.id from public.tasks t where t.title = 'Epic') from b;
select is(
  (select p.title from public.tasks c join public.tasks p on p.id = c.parent_task_id
   where c.title = 'Story'),
  'Epic',
  'a parent on the same board is accepted'
);
insert into public.tasks (board_id, title) select other_id, 'Elsewhere' from b;
select throws_ok(
  $$ update public.tasks set parent_task_id = (select id from public.tasks where title = 'Elsewhere')
     where title = 'Story' $$,
  '23514', 'The parent item must be on the same board.',
  'a parent on another board is rejected'
);
select throws_ok(
  $$ update public.tasks set parent_task_id = id where title = 'Epic' $$,
  '23514', 'An item cannot be its own parent.',
  'an item cannot be its own parent'
);
select throws_ok(
  $$ update public.tasks set parent_task_id = (select id from public.tasks where title = 'Story')
     where title = 'Epic' $$,
  '23514', 'That parent would make the item its own ancestor.',
  'parent loops are rejected'
);

-- Stage renames and deletes ----------------------------------------------------
select set_config('test.activity_before', (select count(*) from public.board_activity)::text, true);
select public.rename_stage((select done from st), 'Shipped');
select is(
  (select count(*) from public.tasks where status = 'Shipped')::int, 2,
  'renaming a stage renames it on its items'
);
select is(
  (select count(*) from public.tasks where stage_id = (select done from st))::int, 2,
  'renamed items stay in the same stage'
);
select is(
  (select count(*) from public.board_activity)::int,
  current_setting('test.activity_before')::int,
  'a rename is not logged as item moves'
);
select throws_ok(
  $$ delete from public.stages where id = (select done from st) $$,
  '23503', null,
  'a stage with items cannot be deleted directly'
);
select public.delete_stage((select done from st));
select is(
  (select count(*) from public.tasks where title in ('By name', 'Id wins'))::int, 0,
  'delete_stage removes the stage and its items'
);

-- Writers without a session (the REST APIs use the service role) ---------------
reset role;
set local role service_role;
select throws_ok(
  $$ insert into public.tasks (board_id, title, parent_task_id)
     select p.id, 'Sneaky',
       (select t.id from public.tasks t join public.boards o on o.id = t.board_id
        where t.title = 'Elsewhere' and o.owner_id = '00000000-0000-0000-0000-0000000000c1')
     from public.boards p where p.name = 'Main' and p.owner_id = '00000000-0000-0000-0000-0000000000c1' $$,
  '23514', 'The parent item must be on the same board.',
  'the rules also apply to the service role'
);

-- Deleting a board removes its stages and items together, directly or
-- through delete_owned_board.
select lives_ok(
  $$ delete from public.boards where name = 'Side' and owner_id = '00000000-0000-0000-0000-0000000000c1' $$,
  'a board with items can be deleted directly'
);
reset role;
select pg_temp.act_as('00000000-0000-0000-0000-0000000000c1');
select lives_ok(
  $$ select public.delete_owned_board((select id from b)) $$,
  'the owner can delete a board with items'
);

select * from finish();
rollback;
