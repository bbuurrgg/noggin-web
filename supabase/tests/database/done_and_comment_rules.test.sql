-- The done stage, readiness to resolve, resolving, and comment rules.
begin;
select plan(35);

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000d1', 'done-owner@test.local'),
  ('00000000-0000-0000-0000-0000000000d2', 'done-viewer@test.local'),
  ('00000000-0000-0000-0000-0000000000d3', 'done-outsider@test.local');

create function pg_temp.act_as(user_id uuid) returns void
language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', user_id, 'role', 'authenticated')::text, true);
  set local role authenticated;
$$;

select pg_temp.act_as('00000000-0000-0000-0000-0000000000d1');
create temp table b as select
  public.create_board('Main') as main,
  public.create_board('Shipping', null, 'project', array['Backlog', 'Doing', 'Shipped']) as shipping,
  public.create_board('Closing', null, 'project', array['Open', 'Closed', 'Archive']) as closing;
create temp table st as select
  (select id from public.stages where board_id = (select main from b) and name = 'To Do') as todo,
  (select id from public.stages where board_id = (select main from b) and name = 'In Progress') as doing,
  (select id from public.stages where board_id = (select main from b) and name = 'Done') as done,
  (select id from public.stages where board_id = (select shipping from b) and name = 'Shipped') as shipped,
  (select id from public.stages where board_id = (select closing from b) and name = 'Closed') as closed;

-- The done stage ----------------------------------------------------------------
select is(public.board_done_stage_id((select main from b)), (select done from st),
  'the stage named Done is the done stage');
select is(public.board_done_stage_id((select shipping from b)), (select shipped from st),
  'with no done-like name, the last stage is the done stage');
select is(public.board_done_stage_id((select closing from b)), (select closed from st),
  'a stage whose name mentions closed wins over the last stage');
select is(
  (select public.done_stage_id(bd) from public.boards bd where bd.id = (select main from b)),
  (select done from st),
  'boards.done_stage_id gives the same stage'
);

select results_eq(
  $$ select board_id, count(*) filter (where is_done)::int from public.stages
     where board_id in ((select main from b), (select shipping from b), (select closing from b))
     group by board_id order by board_id $$,
  $$ select id, 1 from public.boards
     where id in ((select main from b), (select shipping from b), (select closing from b))
     order by id $$,
  'each board has exactly one stage marked done'
);

update public.boards set chosen_done_stage_id = (select doing from st) where id = (select main from b);
select is(public.board_done_stage_id((select main from b)), (select doing from st),
  'an editor can choose the done stage');
select is(
  (select array_agg(name order by sort_order) from public.stages
   where board_id = (select main from b) and is_done),
  array['In Progress'],
  'the done flag moves to the chosen stage'
);
select throws_ok(
  $$ update public.boards set chosen_done_stage_id = (select shipped from st) where id = (select main from b) $$,
  '23503', null,
  'a stage from another board cannot be the done stage'
);
select public.delete_stage((select doing from st));
select is(public.board_done_stage_id((select main from b)), (select done from st),
  'deleting the chosen stage falls back to the default');
select is(
  (select id from public.stages where board_id = (select main from b) and is_done),
  (select done from st),
  'the done flag falls back with it'
);

-- Done and ready to resolve ----------------------------------------------------------
insert into public.tasks (board_id, title, item_type, acceptance_criteria)
select main, 'Criteria story', 'story',
  '[{"id":"a","text":"One","is_completed":true},{"id":"b","text":"Two","is_completed":false}]'::jsonb
from b;
insert into public.tasks (board_id, title, item_type) select main, 'Empty story', 'story' from b;
insert into public.tasks (board_id, title, item_type) select main, 'Parent story', 'story' from b;
insert into public.tasks (board_id, title, item_type, parent_task_id, stage_id)
select main, 'Child one', 'task', (select id from public.tasks where title = 'Parent story'), (select done from st) from b;
insert into public.tasks (board_id, title, item_type, parent_task_id)
select main, 'Child two', 'task', (select id from public.tasks where title = 'Parent story') from b;

create function pg_temp.ready(item_title text) returns boolean
language sql as $$
  select public.ready_to_resolve(t) from public.tasks t where t.title = item_title;
$$;

select is((select public.is_done(t) from public.tasks t where t.title = 'Child one'), true,
  'an item in the done stage is done');
select is((select public.is_done(t) from public.tasks t where t.title = 'Child two'), false,
  'an item in another stage is not done');
select is(pg_temp.ready('Criteria story'), false,
  'a story with an open acceptance criterion is not ready');
select is(pg_temp.ready('Empty story'), false,
  'a story with no criteria and no children is not ready');
select is(pg_temp.ready('Parent story'), false,
  'a story with an unfinished child is not ready');

update public.tasks
set acceptance_criteria = '[{"id":"a","text":"One","is_completed":true},{"id":"b","text":"Two","isCompleted":true}]'::jsonb
where title = 'Criteria story';
update public.tasks set stage_id = (select done from st) where title = 'Child two';
select is(pg_temp.ready('Criteria story'), true,
  'a story whose criteria are all complete is ready');
select is(pg_temp.ready('Parent story'), true,
  'a story whose children are all done is ready');
select is(pg_temp.ready('Child one'), false, 'a task is never ready to resolve');

insert into public.tasks (board_id, title, item_type) select main, 'Epic', 'epic' from b;
update public.tasks set parent_task_id = (select id from public.tasks where title = 'Epic')
where title in ('Criteria story', 'Parent story');
insert into public.tasks (board_id, title, item_type, parent_task_id)
select main, 'Loose bug', 'bug', (select id from public.tasks where title = 'Epic') from b;
select is(pg_temp.ready('Epic'), false, 'an epic with unfinished stories is not ready');

update public.tasks set stage_id = (select done from st) where title in ('Criteria story', 'Parent story');
select is(pg_temp.ready('Epic'), true,
  'an epic whose stories are all done is ready, whatever its other children');
select is(pg_temp.ready('Parent story'), false, 'a story that is done is not ready again');
select results_eq(
  $$ select t.title from public.tasks t
     where t.id in (select public.items_ready_to_resolve((select main from b))) $$,
  array['Epic'],
  'items_ready_to_resolve lists the ready items of a board'
);

-- Resolving and stage names ----------------------------------------------------------
select is(public.resolve_item((select id from public.tasks where title = 'Epic')), (select done from st),
  'resolve_item returns the done stage');
select is((select stage_id from public.tasks where title = 'Epic'), (select done from st),
  'resolve_item moves the item to the done stage');
select is(public.stage_id_by_name((select main from b), '  to   do '), (select todo from st),
  'stage_id_by_name ignores case and extra spaces');
select is(public.stage_id_by_name((select main from b), 'Nowhere'), null,
  'stage_id_by_name gives null for an unknown name');

reset role;
insert into public.board_members (board_id, user_id, role)
select main, '00000000-0000-0000-0000-0000000000d2'::uuid, 'viewer' from b
union all
select shipping, '00000000-0000-0000-0000-0000000000d2'::uuid, 'editor' from b;
select pg_temp.act_as('00000000-0000-0000-0000-0000000000d2');
select throws_ok(
  $$ select public.resolve_item((select id from public.tasks where title = 'Empty story')) $$,
  '42501', 'You have view-only access to this board.',
  'a viewer cannot resolve an item'
);
select pg_temp.act_as('00000000-0000-0000-0000-0000000000d3');
select throws_ok(
  $$ select public.resolve_item((select id from public.tasks where title = 'Empty story')) $$,
  'P0002', 'Item not found.',
  'an outsider cannot see the item to resolve'
);

-- Comments ------------------------------------------------------------------------------
select pg_temp.act_as('00000000-0000-0000-0000-0000000000d1');
insert into public.tasks (board_id, title) select shipping, 'Other board item' from b;
insert into public.task_comments (task_id, board_id, author_id, body)
select (select id from public.tasks where title = 'Empty story'), shipping, auth.uid(), '  Looks good  '
from b;
select is(
  (select board_id from public.task_comments where body = 'Looks good'), (select main from b),
  'a comment takes its item''s board, whatever the client sent'
);
select is((select count(*) from public.task_comments where body = 'Looks good')::int, 1,
  'comment text is trimmed');
select throws_ok(
  $$ insert into public.task_comments (task_id, board_id, author_id, body)
     select (select id from public.tasks where title = 'Empty story'), (select main from b), auth.uid(), '   ' $$,
  '23514', 'A comment needs some text.',
  'a blank comment is rejected'
);
select throws_ok(
  $$ update public.task_comments set task_id = (select id from public.tasks where title = 'Other board item')
     where body = 'Looks good' $$,
  '23514', 'A comment cannot be moved to another item or author.',
  'a comment cannot move to another item'
);

select pg_temp.act_as('00000000-0000-0000-0000-0000000000d2');
select throws_ok(
  $$ insert into public.task_comments (task_id, board_id, author_id, body)
     select (select id from public.tasks where title = 'Empty story'), (select shipping from b),
       auth.uid(), 'Sneaky' $$,
  '42501', null,
  'naming a board the caller edits does not let a viewer comment on another board''s item'
);

-- 5. Who edited an item.
select pg_temp.act_as('00000000-0000-0000-0000-0000000000d1');
update public.tasks set updated_by = '00000000-0000-0000-0000-0000000000d3', description = 'edited'
where title = 'Empty story';
select is(
  (select updated_by from public.tasks where title = 'Empty story'),
  '00000000-0000-0000-0000-0000000000d1'::uuid,
  'a signed-in editor is recorded as themselves, whatever they send'
);

reset role;
select set_config('request.jwt.claims', '', true);
update public.tasks set updated_by = '00000000-0000-0000-0000-0000000000d2', description = 'via api'
where title = 'Empty story';
select is(
  (select updated_by from public.tasks where title = 'Empty story'),
  '00000000-0000-0000-0000-0000000000d2'::uuid,
  'the REST API (no signed-in user) records its caller as the editor'
);

select * from finish();
rollback;
