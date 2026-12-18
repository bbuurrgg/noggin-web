-- Migration: move board, stage and item rules from the clients into the
-- database, so the app, the REST API and the MCP server all share them.
--
-- 1. Item types: allow epics and bugs again (the baseline narrowed the check
--    to task/story after creating it with all four types).
-- 2. Legacy story metadata stored in tags is moved into its own columns.
-- 3. Items get a stable per-board number (#1, #2, ...) assigned on insert.
--    Before, clients numbered items by creation order on every read, so
--    deleting an item renumbered all later ones.
-- 4. Stage names are unique per board (ignoring case) for new writes.
-- 5. Multi-step operations become single transactions: create_board,
--    create_stage, rename_stage, reorder_stages, delete_stage and
--    toggle_board_message_reaction.
--
-- All functions run as the caller (security invoker), so row-level security
-- still decides what each user may do.

-- 1. Item types ---------------------------------------------------------------
alter table public.tasks drop constraint if exists tasks_item_type_check;
alter table public.tasks add constraint tasks_item_type_check
  check (item_type in ('task', 'story', 'epic', 'bug'));

-- 2. Legacy story metadata ----------------------------------------------------
-- The data fixes in steps 2 and 3 must not count as user edits: without this,
-- every touched item would get a new updated_at, an activity entry and
-- notifications for the board's members.
alter table public.tasks disable trigger user;

-- Old clients, written for databases without story columns, stored item
-- type, parent, points and acceptance criteria as one tag:
--   __meta_json__:<base64url JSON {t, p, pts, ac}>
-- Move those values into the columns and drop the tag.
create or replace function pg_temp.decode_story_meta(tag text)
returns jsonb
language plpgsql
immutable
as $$
declare
  payload text := translate(substr(tag, length('__meta_json__:') + 1), '-_', '+/');
begin
  payload := payload || repeat('=', (4 - length(payload) % 4) % 4);
  return convert_from(decode(payload, 'base64'), 'utf8')::jsonb;
exception when others then
  return null;
end;
$$;

with legacy as (
  select
    t.id,
    pg_temp.decode_story_meta(meta.tag) as meta
  from public.tasks t
  cross join lateral (
    select tag from unnest(t.task_tags) as tag
    where tag like '\_\_meta\_json\_\_:%'
    limit 1
  ) meta
)
update public.tasks t
set
  item_type = case
    when t.item_type = 'task' and legacy.meta ->> 't' in ('task', 'story', 'epic', 'bug')
      then legacy.meta ->> 't'
    else t.item_type
  end,
  parent_task_id = coalesce(
    t.parent_task_id,
    (select p.id from public.tasks p
     where p.id::text = legacy.meta ->> 'p' and p.board_id = t.board_id)
  ),
  story_points = coalesce(
    t.story_points,
    case when jsonb_typeof(legacy.meta -> 'pts') = 'number'
      then (legacy.meta ->> 'pts')::numeric::integer end
  ),
  acceptance_criteria = case
    when t.acceptance_criteria = '[]'::jsonb
      and jsonb_typeof(legacy.meta -> 'ac') = 'array'
      then legacy.meta -> 'ac'
    else t.acceptance_criteria
  end,
  task_tags = array(
    select tag from unnest(t.task_tags) as tag
    where tag not like '\_\_meta\_json\_\_:%'
  )
from legacy
where t.id = legacy.id;

-- 3. Stable item numbers ------------------------------------------------------
alter table public.tasks add column if not exists item_number integer;

with numbered as (
  select
    id,
    row_number() over (partition by board_id order by created_at, id) as n
  from public.tasks
)
update public.tasks t
set item_number = numbered.n
from numbered
where t.id = numbered.id
  and t.item_number is null;

alter table public.tasks enable trigger user;

create unique index if not exists tasks_board_item_number_key
  on public.tasks(board_id, item_number);

-- Numbers are never reused within a board, even after deletes: the next
-- number comes from a per-board counter, not from max(item_number).
create table if not exists public.board_item_counters (
  board_id uuid primary key references public.boards(id) on delete cascade,
  last_item_number integer not null default 0
);

alter table public.board_item_counters enable row level security;
-- No policies: only the trigger below (security definer) touches it.

insert into public.board_item_counters (board_id, last_item_number)
select board_id, max(item_number)
from public.tasks
group by board_id
on conflict (board_id) do update
  set last_item_number = greatest(
    public.board_item_counters.last_item_number,
    excluded.last_item_number
  );

create or replace function public.assign_task_item_number()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.board_item_counters as c (board_id, last_item_number)
  values (new.board_id, 1)
  on conflict (board_id) do update
    set last_item_number = c.last_item_number + 1
  returning c.last_item_number into new.item_number;
  return new;
end;
$$;

drop trigger if exists tasks_assign_item_number on public.tasks;
create trigger tasks_assign_item_number
before insert on public.tasks
for each row execute function public.assign_task_item_number();

-- An item's number never changes once assigned.
create or replace function public.keep_task_item_number()
returns trigger
language plpgsql
as $$
begin
  if new.item_number is distinct from old.item_number then
    new.item_number := old.item_number;
  end if;
  return new;
end;
$$;

drop trigger if exists tasks_keep_item_number on public.tasks;
create trigger tasks_keep_item_number
before update on public.tasks
for each row execute function public.keep_task_item_number();

alter table public.tasks alter column item_number set not null;

-- 4. Unique stage names -------------------------------------------------------
-- A trigger instead of a unique index, so boards that already contain
-- duplicates keep working; every new insert or rename is checked.
create or replace function public.check_stage_name_unique()
returns trigger
language plpgsql
as $$
begin
  new.name := btrim(regexp_replace(new.name, '\s+', ' ', 'g'));
  if exists (
    select 1 from public.stages s
    where s.board_id = new.board_id
      and lower(s.name) = lower(new.name)
      and s.id <> new.id
  ) then
    raise exception 'A stage named "%" already exists on this board.', new.name
      using errcode = 'unique_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists stages_check_name_unique on public.stages;
create trigger stages_check_name_unique
before insert or update of name, board_id on public.stages
for each row execute function public.check_stage_name_unique();

-- 5. Transactional operations -------------------------------------------------

-- Creates a board, its owner membership and the default stages together.
create or replace function public.create_board(
  board_name text,
  board_description text default null,
  board_kind text default 'project',
  stage_names text[] default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  -- Generated here rather than with RETURNING: the new row is not yet
  -- visible to the boards SELECT policy inside the same statement.
  new_board_id uuid := gen_random_uuid();
begin
  if auth.uid() is null then
    raise exception 'Sign in to create a board.' using errcode = '28000';
  end if;

  insert into public.boards (id, owner_id, name, description, board_type)
  values (
    new_board_id,
    auth.uid(),
    btrim(regexp_replace(board_name, '\s+', ' ', 'g')),
    nullif(btrim(coalesce(board_description, '')), ''),
    case when board_kind = 'list' then 'list' else 'project' end
  );

  insert into public.board_members (board_id, user_id, role)
  values (new_board_id, auth.uid(), 'owner');

  -- Stage names are normalised and de-duplicated by the stage trigger.
  insert into public.stages (board_id, name, sort_order)
  select new_board_id, stage.name, stage.position - 1
  from unnest(
    coalesce(
      nullif(stage_names, '{}'),
      array['To Do', 'In Progress', 'Done']
    )
  ) with ordinality as stage(name, position);

  return new_board_id;
end;
$$;

-- Adds a stage at the end of the board.
create or replace function public.create_stage(
  target_board_id uuid,
  stage_name text,
  stage_color integer default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  new_stage_id uuid := gen_random_uuid();
begin
  insert into public.stages (id, board_id, name, sort_order, color_value)
  values (
    new_stage_id,
    target_board_id,
    stage_name,
    coalesce(
      (select max(sort_order) + 1 from public.stages where board_id = target_board_id),
      0
    ),
    stage_color
  );
  return new_stage_id;
end;
$$;

-- Renames a stage and moves its items with it. Items reference stages by
-- name (tasks.status), so both must change together.
create or replace function public.rename_stage(
  target_stage_id uuid,
  new_name text
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  stage record;
begin
  select id, board_id, name into stage
  from public.stages
  where id = target_stage_id
  for update;

  if not found then
    raise exception 'Stage not found.' using errcode = 'no_data_found';
  end if;

  update public.stages set name = new_name where id = target_stage_id;

  update public.tasks
  set status = (select name from public.stages where id = target_stage_id)
  where board_id = stage.board_id
    and status = stage.name;
end;
$$;

-- Sets the order of a board's stages to the order of the given ids. Ids
-- from other boards are ignored.
create or replace function public.reorder_stages(
  target_board_id uuid,
  ordered_stage_ids uuid[]
)
returns void
language sql
security invoker
set search_path = public
as $$
  update public.stages s
  set sort_order = ordered.position - 1
  from unnest(ordered_stage_ids) with ordinality as ordered(stage_id, position)
  where s.id = ordered.stage_id
    and s.board_id = target_board_id;
$$;

-- Deletes a stage and the items in it.
create or replace function public.delete_stage(target_stage_id uuid)
returns void
language plpgsql
security invoker
set search_path = public
as $$
declare
  stage record;
begin
  select id, board_id, name into stage
  from public.stages
  where id = target_stage_id
  for update;

  if not found then
    return;
  end if;

  delete from public.tasks
  where board_id = stage.board_id and status = stage.name;

  delete from public.stages where id = target_stage_id;
end;
$$;

-- Adds the caller's reaction, or removes it if it exists. Returns true when
-- the reaction is now present.
create or replace function public.toggle_board_message_reaction(
  target_message_id uuid,
  reaction text
)
returns boolean
language plpgsql
security invoker
set search_path = public
as $$
declare
  removed integer;
begin
  delete from public.board_message_reactions
  where message_id = target_message_id
    and user_id = auth.uid()
    and emoji = reaction;
  get diagnostics removed = row_count;

  if removed > 0 then
    return false;
  end if;

  insert into public.board_message_reactions (board_id, message_id, user_id, emoji)
  select m.board_id, m.id, auth.uid(), reaction
  from public.board_messages m
  where m.id = target_message_id
  on conflict (message_id, user_id, emoji) do nothing;

  return true;
end;
$$;

revoke all on function public.create_board(text, text, text, text[]) from public, anon;
revoke all on function public.create_stage(uuid, text, integer) from public, anon;
revoke all on function public.rename_stage(uuid, text) from public, anon;
revoke all on function public.reorder_stages(uuid, uuid[]) from public, anon;
revoke all on function public.delete_stage(uuid) from public, anon;
revoke all on function public.toggle_board_message_reaction(uuid, text) from public, anon;

grant execute on function public.create_board(text, text, text, text[]) to authenticated;
grant execute on function public.create_stage(uuid, text, integer) to authenticated;
grant execute on function public.rename_stage(uuid, text) to authenticated;
grant execute on function public.reorder_stages(uuid, uuid[]) to authenticated;
grant execute on function public.delete_stage(uuid) to authenticated;
grant execute on function public.toggle_board_message_reaction(uuid, text) to authenticated;
