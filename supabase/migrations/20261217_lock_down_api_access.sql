-- Migration: remove anonymous API-key policies and add api_board_role().
--
-- Before this migration, anyone holding the public anon key (shipped in the
-- app) could read every board, stage and comment, read/modify/delete every
-- task once any API key existed, read api_keys rows, and upload arbitrary
-- files to the task-attachments bucket.
--
-- Run once in the Supabase SQL editor. Afterwards the REST/MCP backends MUST
-- be configured with SUPABASE_SERVICE_ROLE_KEY.

-- SECURITY: API-key requests are served only by trusted backends (web/api.php,
-- mcp-server) that hold the service-role key and authorise every request with
-- public.api_board_role(). The anon role (whose key ships in the client app)
-- must never be granted table access on behalf of API keys.
drop policy if exists "Allow api key verification" on public.api_keys;
drop policy if exists "Allow API access to boards" on public.boards;
drop policy if exists "Allow API access to stages" on public.stages;
drop policy if exists "Allow API access to tasks" on public.tasks;
drop policy if exists "Allow API access to task_comments" on public.task_comments;
drop policy if exists "Allow uploads to task attachments bucket" on storage.objects;
drop policy if exists "Allow public select on task attachments" on storage.objects;

-- Effective role of a user on a board: 'owner', 'editor', 'viewer' or null.
-- Super admins are treated as owners. Callable only by the service role.
create or replace function public.api_board_role(
  target_user_id uuid,
  target_board_id uuid
)
returns text
language sql
security definer
set search_path = public
stable
as $$
  select case
    when public.is_super_admin(target_user_id) then 'owner'
    when exists (
      select 1 from public.boards b
      where b.id = target_board_id and b.owner_id = target_user_id
    ) then 'owner'
    else (
      select bm.role from public.board_members bm
      where bm.board_id = target_board_id and bm.user_id = target_user_id
    )
  end
  where exists (select 1 from public.boards b where b.id = target_board_id);
$$;

revoke all on function public.api_board_role(uuid, uuid) from public, anon, authenticated;
grant execute on function public.api_board_role(uuid, uuid) to service_role;
