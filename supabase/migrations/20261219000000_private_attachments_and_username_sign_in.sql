-- Closes two leaks found in the December 2026 review.
--
-- 1. Attachments were in a public bucket: anyone with a file's URL could open
--    it, even after being removed from the board. The bucket becomes private;
--    the existing storage policies (board members can read, editors can
--    write) now decide access, and clients show files through short-lived
--    signed URLs. Stored attachment URLs keep their old form: they identify
--    the file, they no longer open it.
--
-- 2. login_email_for_username was callable by anyone with the public key, so
--    any username could be turned into an email address. Username sign-in
--    now goes through the `username-sign-in` Edge Function, which looks the
--    email up with the service role and never returns it. Failed attempts
--    are counted per username and per IP address to slow down guessing.
--
-- Rollout: deploy the Edge Function before this migration, and release the
-- new app right after it (see docs/ENGINEERING.md). Older app versions can
-- still sign in with an email address; their username sign-in and
-- attachment thumbnails stop working.

-- 1. Private attachments ----------------------------------------------------

update storage.buckets
set
  public = false,
  file_size_limit = 10 * 1024 * 1024,
  allowed_mime_types = array['image/png', 'image/jpeg', 'image/gif', 'image/webp']
where id = 'task-attachments';

-- 2. Username sign-in --------------------------------------------------------

revoke execute on function public.login_email_for_username(text)
  from public, anon, authenticated;
grant execute on function public.login_email_for_username(text) to service_role;

-- One row per username sign-in attempt. Only the Edge Function (service
-- role) reads or writes it; RLS with no policies hides it from everyone else.
create table if not exists public.auth_sign_in_attempts (
  id bigint generated always as identity primary key,
  username_key text not null,
  ip_address text,
  succeeded boolean not null,
  attempted_at timestamptz not null default now()
);

create index if not exists auth_sign_in_attempts_username_idx
  on public.auth_sign_in_attempts (username_key, attempted_at desc);
create index if not exists auth_sign_in_attempts_ip_idx
  on public.auth_sign_in_attempts (ip_address, attempted_at desc);

alter table public.auth_sign_in_attempts enable row level security;
revoke all on public.auth_sign_in_attempts from public, anon, authenticated;

-- Records an attempt and says whether the caller may try now: at most 5
-- failures per username and 20 per IP address in 15 minutes. Old rows are
-- pruned as it goes.
create or replace function public.check_username_sign_in(
  target_username text,
  client_ip text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  key text := lower(btrim(coalesce(target_username, '')));
  window_start timestamptz := now() - interval '15 minutes';
begin
  delete from public.auth_sign_in_attempts
  where attempted_at < now() - interval '1 day';

  return (
    select count(*) < 5
    from public.auth_sign_in_attempts
    where username_key = key and not succeeded and attempted_at > window_start
  ) and (
    client_ip is null or (
      select count(*) < 20
      from public.auth_sign_in_attempts
      where ip_address = client_ip and not succeeded and attempted_at > window_start
    )
  );
end;
$$;

create or replace function public.record_username_sign_in(
  target_username text,
  client_ip text,
  was_successful boolean
)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.auth_sign_in_attempts (username_key, ip_address, succeeded)
  values (lower(btrim(coalesce(target_username, ''))), client_ip, was_successful);
$$;

revoke all on function public.check_username_sign_in(text, text)
  from public, anon, authenticated;
revoke all on function public.record_username_sign_in(text, text, boolean)
  from public, anon, authenticated;
grant execute on function public.check_username_sign_in(text, text) to service_role;
grant execute on function public.record_username_sign_in(text, text, boolean) to service_role;
