-- Migration: items point at their stage by id, and the item rules every
-- client used to repeat are enforced by the database.
--
-- 1. tasks.stage_id is the item's stage. It is backfilled from the stage name
--    in tasks.status; items whose status matched no stage get a stage with
--    that name, so they appear on the board again.
-- 2. tasks.status stays as a read-only copy of the stage name, so older app
--    versions and API clients that read or write names keep working. A write
--    that sets only status is resolved to the stage with that name.
-- 3. A trigger checks every insert and update, whoever makes it (the app,
--    the REST APIs and the MCP server, which use the service role and bypass
--    row-level security):
--    - the stage must be on the item's board; with no stage given, the item
--      goes to the board's first stage;
--    - the parent item must be on the same board and must not create a loop;
--    - items cannot move between boards;
--    - titles are trimmed and runs of spaces collapsed.
-- 4. Renaming a stage updates the copied name on its items in the same
--    statement, without logging every item as moved; rename_stage and
--    delete_stage now work by stage id.
-- 5. Deleting a board that has items no longer fails unless its items were
--    deleted first.
--
-- Rollout: apply together with the REST API and MCP server from the same
-- commit; the new app needs this migration. Older clients keep working,
-- except that a create or move naming a stage the board does not have is now
-- rejected instead of saving an item that no column shows.

-- 1. Stage ids ----------------------------------------------------------------
alter table public.stages drop constraint if exists stages_id_board_id_key;
alter table public.stages add constraint stages_id_board_id_key unique (id, board_id);

alter table public.tasks add column if not exists stage_id uuid;

-- The backfill is a data fix, not a user edit: no activity entries,
-- notifications or new updated_at values.
alter table public.tasks disable trigger user;

create function pg_temp.stage_key(value text) returns text
language sql immutable as $$
  select lower(btrim(regexp_replace(coalesce(value, ''), '\s+', ' ', 'g')))
$$;

-- Items whose status matches no stage on their board: give the board a stage
-- with that name (at the end), so the items are not lost.
insert into public.stages (board_id, name, sort_order)
select
  missing.board_id,
  missing.name,
  coalesce(
    (select max(s.sort_order) from public.stages s where s.board_id = missing.board_id),
    -1
  ) + row_number() over (partition by missing.board_id order by missing.name)
from (
  select
    t.board_id,
    coalesce(
      nullif(left(min(btrim(regexp_replace(t.status, '\s+', ' ', 'g'))), 64), ''),
      'Unsorted'
    ) as name
  from public.tasks t
  where not exists (
    select 1 from public.stages s
    where s.board_id = t.board_id
      and pg_temp.stage_key(s.name) = pg_temp.stage_key(t.status)
  )
  group by t.board_id, pg_temp.stage_key(t.status)
) missing
-- Two unmatched statuses can shorten to the same 64-character name.
where not exists (
  select 1 from public.stages s
  where s.board_id = missing.board_id
    and pg_temp.stage_key(s.name) = pg_temp.stage_key(missing.name)
);

update public.tasks t
set stage_id = (
  select s.id
  from public.stages s
  where s.board_id = t.board_id
    and (
      pg_temp.stage_key(s.name) = pg_temp.stage_key(t.status)
      or pg_temp.stage_key(s.name) = pg_temp.stage_key(
        coalesce(nullif(left(btrim(regexp_replace(t.status, '\s+', ' ', 'g')), 64), ''), 'Unsorted')
      )
    )
  order by s.sort_order, s.id
  limit 1
)
where t.stage_id is null;

update public.tasks t
set status = s.name
from public.stages s
where s.id = t.stage_id and t.status is distinct from s.name;

alter table public.tasks enable trigger user;

alter table public.tasks alter column stage_id set not null;

-- The composite key also keeps an item's stage on the item's board. "No
-- action" (checked at the end of the statement) lets deleting a board remove
-- its stages and items together, but stops deleting a stage that has items.
alter table public.tasks drop constraint if exists tasks_stage_fkey;
alter table public.tasks add constraint tasks_stage_fkey
  foreign key (stage_id, board_id) references public.stages (id, board_id);

create index if not exists tasks_stage_id_idx on public.tasks (stage_id);

-- 2 and 3. Item rules ---------------------------------------------------------
create or replace function public.apply_task_rules()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
declare
  wanted_stage text;
  resolved_stage_id uuid;
  stage_name text;
  ancestor uuid;
  depth integer := 0;
begin
  new.title := btrim(regexp_replace(new.title, '\s+', ' ', 'g'));

  if tg_op = 'UPDATE' and new.board_id is distinct from old.board_id then
    raise exception 'Items cannot be moved to another board.'
      using errcode = 'check_violation';
  end if;

  wanted_stage := btrim(regexp_replace(coalesce(new.status, ''), '\s+', ' ', 'g'));

  -- A client that still moves items by name changes status but not
  -- stage_id. Resolve the name again, unless it is the current stage's own
  -- name (as after a stage rename).
  if tg_op = 'UPDATE'
     and new.stage_id is not distinct from old.stage_id
     and new.status is distinct from old.status
     and not exists (
       select 1 from public.stages s
       where s.id = new.stage_id and lower(s.name) = lower(wanted_stage)
     ) then
    new.stage_id := null;
  end if;

  if new.stage_id is null then
    if wanted_stage = '' then
      select s.id into resolved_stage_id
      from public.stages s
      where s.board_id = new.board_id
      order by s.sort_order, s.id
      limit 1;
      if resolved_stage_id is null then
        raise exception 'This board has no stages. Add a stage before adding items.'
          using errcode = 'check_violation';
      end if;
    else
      select s.id into resolved_stage_id
      from public.stages s
      where s.board_id = new.board_id and lower(s.name) = lower(wanted_stage)
      order by s.sort_order, s.id
      limit 1;
      if resolved_stage_id is null then
        raise exception 'There is no stage named "%" on this board.', wanted_stage
          using errcode = 'check_violation';
      end if;
    end if;
    new.stage_id := resolved_stage_id;
  end if;

  select s.name into stage_name
  from public.stages s
  where s.id = new.stage_id and s.board_id = new.board_id;
  if stage_name is null then
    raise exception 'The stage is not on this item''s board.'
      using errcode = 'check_violation';
  end if;
  new.status := stage_name;

  if new.parent_task_id is not null
     and (tg_op = 'INSERT' or new.parent_task_id is distinct from old.parent_task_id) then
    if new.parent_task_id = new.id then
      raise exception 'An item cannot be its own parent.'
        using errcode = 'check_violation';
    end if;
    if not exists (
      select 1 from public.tasks p
      where p.id = new.parent_task_id and p.board_id = new.board_id
    ) then
      raise exception 'The parent item must be on the same board.'
        using errcode = 'check_violation';
    end if;
    ancestor := new.parent_task_id;
    while ancestor is not null and depth < 100 loop
      select p.parent_task_id into ancestor from public.tasks p where p.id = ancestor;
      if ancestor = new.id then
        raise exception 'That parent would make the item its own ancestor.'
          using errcode = 'check_violation';
      end if;
      depth := depth + 1;
    end loop;
  end if;

  return new;
end;
$$;

-- Named to run before the other "before" triggers (they run in name order),
-- so audit fields and item numbers see the final row.
drop trigger if exists tasks_apply_rules on public.tasks;
create trigger tasks_apply_rules
before insert or update on public.tasks
for each row execute function public.apply_task_rules();

-- 4. Stage renames and deletes ------------------------------------------------
create or replace function public.sync_task_stage_names()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  update public.tasks
  set status = new.name
  where stage_id = new.id and status is distinct from new.name;
  return null;
end;
$$;

drop trigger if exists stages_sync_task_status on public.stages;
create trigger stages_sync_task_status
after update of name on public.stages
for each row
when (old.name is distinct from new.name)
execute function public.sync_task_stage_names();

create or replace function public.rename_stage(
  target_stage_id uuid,
  new_name text
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  update public.stages set name = new_name where id = target_stage_id;
  if not found then
    raise exception 'Stage not found.' using errcode = 'no_data_found';
  end if;
end;
$$;

create or replace function public.delete_stage(target_stage_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  delete from public.tasks where stage_id = target_stage_id;
  delete from public.stages where id = target_stage_id;
end;
$$;

-- Activity: a move is a change of stage. A stage rename changes only the
-- copied name on its items and is not logged per item. Deleting a board
-- directly (or deleting its owner's account) no longer fails while logging
-- its deleted items against the board being removed.
create or replace function public.log_task_activity()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  action text;
begin
  if tg_op = 'INSERT' then
    insert into public.board_activity (board_id, actor_id, event_type, task_id, subject, metadata)
    values (
      new.board_id, auth.uid(), 'task_created', new.id, new.title,
      jsonb_build_object('status', new.status, 'stage_id', new.stage_id)
    );
    return new;
  elsif tg_op = 'UPDATE' then
    if new.stage_id is not distinct from old.stage_id
       and new.status is distinct from old.status
       and (to_jsonb(new) - array['status', 'updated_at', 'updated_by'])
         = (to_jsonb(old) - array['status', 'updated_at', 'updated_by']) then
      return new;
    end if;

    if new.stage_id is distinct from old.stage_id then
      action := 'task_moved';
    elsif new.assignee_id is distinct from old.assignee_id then
      action := 'task_assigned';
    else
      action := 'task_updated';
    end if;
    insert into public.board_activity (board_id, actor_id, event_type, task_id, subject, metadata)
    values (
      new.board_id,
      auth.uid(),
      action,
      new.id,
      new.title,
      jsonb_build_object(
        'old_status', old.status,
        'new_status', new.status,
        'old_stage_id', old.stage_id,
        'new_stage_id', new.stage_id,
        'old_assignee_id', old.assignee_id,
        'new_assignee_id', new.assignee_id
      )
    );
    return new;
  elsif tg_op = 'DELETE' then
    -- When the whole board is being deleted, there is nowhere to log to.
    if not exists (select 1 from public.boards where id = old.board_id) then
      return old;
    end if;
    insert into public.board_activity (board_id, actor_id, event_type, task_id, subject, metadata)
    values (old.board_id, auth.uid(), 'task_deleted', null, old.title, jsonb_build_object('task_id', old.id));
    return old;
  end if;
  return null;
end;
$$;

-- Trigger functions are not meant to be called directly.
revoke all on function public.apply_task_rules() from public, anon, authenticated;
revoke all on function public.sync_task_stage_names() from public, anon, authenticated;
