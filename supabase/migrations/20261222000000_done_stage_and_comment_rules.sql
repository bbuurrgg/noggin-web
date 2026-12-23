-- Migration: the database decides when an item is done and when a story or
-- epic is ready to resolve, and enforces the comment rules for every writer.
--
-- 1. Each board has one done stage. boards.chosen_done_stage_id holds an
--    explicit choice (owners and editors may set it); without one, the done
--    stage is the stage named "Done", else the first stage whose name
--    mentions done, complete or closed, else the last stage. stages.is_done
--    marks it, kept up to date when stages or the choice change, so clients
--    read it with the stages they already load instead of guessing from
--    stage names. Changing the done stage never rewrites items.
-- 2. tasks.is_done and tasks.ready_to_resolve are computed columns. A story
--    is ready when it is not done, has acceptance criteria or child items,
--    and all of them are complete; an epic when it is not done, has child
--    stories, and all of them are done. items_ready_to_resolve(board) lists
--    a board's ready items in one call.
-- 3. resolve_item(item) moves an item to its board's done stage.
--    stage_id_by_name(board, name) resolves a stage name, so clients and the
--    REST API no longer write tasks.status. The column stays as a read-only
--    copy of the stage name while app versions from before 20261220 are in
--    use; they still write it.
-- 4. A comment's board is always its item's board, its text is trimmed and
--    must not be blank, and its item, board and author never change.
-- 5. An item edited through the REST API (service role, no signed-in user)
--    records the API caller as its last editor instead of nobody. A
--    signed-in user is still always recorded as themselves.
--
-- Rollout: additive. Apply before the REST API Edge Function and the app
-- from the same commit; older clients and APIs keep working.

-- 1. The done stage -----------------------------------------------------------
alter table public.boards
  add column if not exists chosen_done_stage_id uuid;

-- The chosen stage must be on the same board (stages_id_board_id_key from
-- 20261220); deleting it clears the choice.
alter table public.boards
  add constraint boards_chosen_done_stage_fkey
  foreign key (chosen_done_stage_id, id)
  references public.stages (id, board_id)
  on delete set null (chosen_done_stage_id);

create or replace function public.board_done_stage_id(target_board_id uuid)
returns uuid
language sql
stable
security invoker
set search_path = public
as $$
  select coalesce(
    (select b.chosen_done_stage_id from public.boards b where b.id = target_board_id),
    (
      select s.id
      from public.stages s
      where s.board_id = target_board_id
      order by
        case
          when lower(btrim(s.name)) = 'done' then 0
          when s.name ~* '(done|complete|closed)' then 1
          else 2
        end,
        -- Among names that mention done, the first; otherwise the last stage.
        case when s.name ~* '(done|complete|closed)' then s.sort_order else -s.sort_order end,
        s.id
      limit 1
    )
  );
$$;

alter table public.stages
  add column if not exists is_done boolean not null default false;

-- Marks the board's done stage. Security definer: it only writes the derived
-- flag, and must run whoever changed the stages (including the cascade that
-- clears a deleted chosen stage).
create or replace function public.refresh_done_stage(target_board_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  done_stage uuid := public.board_done_stage_id(target_board_id);
begin
  update public.stages
  set is_done = (id = done_stage)
  where board_id = target_board_id
    and is_done is distinct from (id = done_stage);
end;
$$;

revoke execute on function public.refresh_done_stage(uuid) from public, anon, authenticated;

create or replace function public.refresh_done_stage_after_change()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_table_name = 'boards' then
    perform public.refresh_done_stage(new.id);
  elsif tg_op = 'DELETE' then
    perform public.refresh_done_stage(old.board_id);
  else
    perform public.refresh_done_stage(new.board_id);
  end if;
  return null;
end;
$$;

drop trigger if exists stages_refresh_done_stage on public.stages;
create trigger stages_refresh_done_stage
after insert or delete or update of name, sort_order on public.stages
for each row execute function public.refresh_done_stage_after_change();

drop trigger if exists boards_refresh_done_stage on public.boards;
create trigger boards_refresh_done_stage
after update of chosen_done_stage_id on public.boards
for each row execute function public.refresh_done_stage_after_change();

select public.refresh_done_stage(id) from public.boards;

-- The done stage's id, for API rows (select=*,done_stage_id).
create or replace function public.done_stage_id(board public.boards)
returns uuid
language sql
stable
security invoker
set search_path = public
as $$
  select s.id from public.stages s where s.board_id = board.id and s.is_done;
$$;

-- 2. Done and ready to resolve -------------------------------------------------
create or replace function public.is_done(item public.tasks)
returns boolean
language sql
stable
security invoker
set search_path = public
as $$
  select exists (select 1 from public.stages s where s.id = item.stage_id and s.is_done);
$$;

create or replace function public.ready_to_resolve(item public.tasks)
returns boolean
language sql
stable
security invoker
set search_path = public
as $$
  with done as (
    select s.id as stage_id from public.stages s where s.board_id = item.board_id and s.is_done
  ),
  criteria as (
    select
      count(*) as total,
      count(*) filter (
        where coalesce((c ->> 'is_completed')::boolean, (c ->> 'isCompleted')::boolean, false)
      ) as completed
    from jsonb_array_elements(
      case when jsonb_typeof(item.acceptance_criteria) = 'array'
        then item.acceptance_criteria else '[]'::jsonb end
    ) as c
  ),
  children as (
    select
      count(*) as total,
      count(*) filter (where child.stage_id = (select stage_id from done)) as done_count
    from public.tasks child
    where child.parent_task_id = item.id
      and (item.item_type <> 'epic' or child.item_type = 'story')
  )
  select
    item.item_type in ('story', 'epic')
    and item.stage_id is distinct from (select stage_id from done)
    and case item.item_type
      when 'story' then
        ((select total from criteria) > 0 or (select total from children) > 0)
        and (select completed from criteria) = (select total from criteria)
        and (select done_count from children) = (select total from children)
      else
        (select total from children) > 0
        and (select done_count from children) = (select total from children)
    end;
$$;

create or replace function public.items_ready_to_resolve(target_board_id uuid)
returns setof uuid
language sql
stable
security invoker
set search_path = public
as $$
  select t.id
  from public.tasks t
  where t.board_id = target_board_id
    and t.item_type in ('story', 'epic')
    and public.ready_to_resolve(t);
$$;

-- 3. Resolving and stage names --------------------------------------------------
-- acting_user records who resolved it when the caller is the REST API
-- (service role); a signed-in caller is always recorded as themselves.
create or replace function public.resolve_item(target_item_id uuid, acting_user uuid default null)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  item_board uuid;
  done_stage uuid;
begin
  select board_id into item_board from public.tasks where id = target_item_id;
  if item_board is null then
    raise exception 'Item not found.' using errcode = 'no_data_found';
  end if;

  select id into done_stage from public.stages where board_id = item_board and is_done;
  if done_stage is null then
    raise exception 'This board has no stages.' using errcode = 'check_violation';
  end if;

  update public.tasks
  set stage_id = done_stage,
      updated_by = coalesce(auth.uid(), acting_user, updated_by)
  where id = target_item_id;
  if not found then
    -- Visible but not editable for this caller.
    raise exception 'You have view-only access to this board.'
      using errcode = 'insufficient_privilege';
  end if;
  return done_stage;
end;
$$;

-- The stage with this name on the board, ignoring case and extra spaces, or
-- null when there is none.
create or replace function public.stage_id_by_name(target_board_id uuid, stage_name text)
returns uuid
language sql
stable
security invoker
set search_path = public
as $$
  select s.id
  from public.stages s
  where s.board_id = target_board_id
    and lower(s.name) = lower(btrim(regexp_replace(coalesce(stage_name, ''), '\s+', ' ', 'g')))
  order by s.sort_order, s.id
  limit 1;
$$;

-- 4. Comment rules --------------------------------------------------------------
create or replace function public.apply_comment_rules()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' then
    if new.task_id is distinct from old.task_id
       or new.board_id is distinct from old.board_id
       or new.author_id is distinct from old.author_id then
      raise exception 'A comment cannot be moved to another item or author.'
        using errcode = 'check_violation';
    end if;
  else
    -- Taken from the item, whatever the client sent: row-level security
    -- then checks the caller's role on the item's real board.
    select t.board_id into new.board_id from public.tasks t where t.id = new.task_id;
    if new.board_id is null then
      raise exception 'Item not found.' using errcode = 'foreign_key_violation';
    end if;
  end if;

  new.body := btrim(coalesce(new.body, ''));
  if new.body = '' then
    raise exception 'A comment needs some text.' using errcode = 'check_violation';
  end if;
  if char_length(new.body) > 2000 then
    raise exception 'Comments must be 2000 characters or fewer.'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

-- Named to run before the other "before" triggers on comments.
drop trigger if exists task_comments_apply_rules on public.task_comments;
create trigger task_comments_apply_rules
before insert or update on public.task_comments
for each row execute function public.apply_comment_rules();

-- 5. Who edited an item ------------------------------------------------------
create or replace function public.set_task_audit_fields()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if tg_op = 'INSERT' then
    new.created_by = coalesce(new.created_by, auth.uid());
    new.updated_by = coalesce(new.updated_by, auth.uid());
  elsif tg_op = 'UPDATE' then
    new.created_by = old.created_by;
    -- Only a caller with no user (the REST API's service role) names the
    -- editor; everyone else is recorded as themselves.
    new.updated_by = coalesce(auth.uid(), new.updated_by);
  end if;
  return new;
end;
$$;
