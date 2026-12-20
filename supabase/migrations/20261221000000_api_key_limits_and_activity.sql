-- Migration: limit what a leaked API key can do, and show what a key did.
--
-- 1. Keys can expire (api_keys.expires_at) and have a per-minute request
--    limit (api_keys.rate_limit_per_minute, 120 by default).
-- 2. Every request made with a key is recorded in api_key_requests: method,
--    path, response status, client IP and time. Key owners can read their
--    own keys' records; entries older than 90 days are removed.
-- 3. api_key_begin_request() is the one check both REST APIs run for every
--    key request: it rejects revoked, expired and over-limit keys, records
--    the request and returns what the key may access. The APIs no longer
--    read api_keys themselves. api_key_finish_request() stores the response
--    status.
-- 4. Users can no longer change a key after creating it, except to rename
--    it, revoke it (for good) or bring its expiry forward. Before, the
--    owner policy allowed any change, including un-revoking a key or
--    raising its limit.
--
-- Requests signed with a user's session token (not an API key) are neither
-- limited nor recorded here.
--
-- Rollout: deploy both REST APIs from the same commit right after this
-- migration. Older API versions keep working (they read api_keys directly)
-- but do not enforce expiry or limits and record nothing.

-- 1. Expiry and limits --------------------------------------------------------
alter table public.api_keys
  add column if not exists expires_at timestamptz,
  add column if not exists rate_limit_per_minute integer not null default 120;

alter table public.api_keys drop constraint if exists api_keys_rate_limit_check;
alter table public.api_keys add constraint api_keys_rate_limit_check
  check (rate_limit_per_minute between 1 and 6000);

-- 2. Request log --------------------------------------------------------------
create table if not exists public.api_key_requests (
  id bigint generated always as identity primary key,
  key_id uuid not null references public.api_keys (id) on delete cascade,
  method text not null check (char_length(method) <= 10),
  path text not null check (char_length(path) <= 300),
  status integer,
  ip_address text check (char_length(ip_address) <= 64),
  created_at timestamptz not null default now()
);

create index if not exists api_key_requests_key_time_idx
  on public.api_key_requests (key_id, created_at desc);

alter table public.api_key_requests enable row level security;

revoke all on public.api_key_requests from anon, authenticated;
grant select on public.api_key_requests to authenticated;
grant all on public.api_key_requests to service_role;

drop policy if exists "Owners can read their keys' requests" on public.api_key_requests;
create policy "Owners can read their keys' requests"
  on public.api_key_requests for select
  using (
    exists (
      select 1 from public.api_keys k
      where k.id = key_id and k.user_id = auth.uid()
    )
  );

-- 3. The per-request check ----------------------------------------------------
-- Returns a JSON object whose "status" is one of:
--   ok           -> also key_id, user_id, board_id, scopes, request_id,
--                   limit and remaining
--   invalid      -> unknown or revoked key
--   expired      -> the key's expiry has passed
--   rate_limited -> also limit and retry_after (seconds)
create or replace function public.api_key_begin_request(
  target_key_hash text,
  request_method text,
  request_path text,
  client_ip text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  k public.api_keys%rowtype;
  used integer;
  oldest timestamptz;
  new_request_id bigint;
begin
  -- Locking the key row makes concurrent requests with the same key count
  -- one after another, so the limit cannot be overrun by a burst.
  select * into k
  from public.api_keys
  where key_hash = target_key_hash
  for update;

  if not found or k.revoked_at is not null then
    return jsonb_build_object('status', 'invalid');
  end if;
  if k.expires_at is not null and k.expires_at <= now() then
    return jsonb_build_object('status', 'expired');
  end if;

  select count(*), min(r.created_at) into used, oldest
  from public.api_key_requests r
  where r.key_id = k.id and r.created_at > now() - interval '1 minute';

  if used >= k.rate_limit_per_minute then
    return jsonb_build_object(
      'status', 'rate_limited',
      'limit', k.rate_limit_per_minute,
      'retry_after',
      greatest(1, ceil(extract(epoch from oldest + interval '1 minute' - now())))::integer
    );
  end if;

  insert into public.api_key_requests (key_id, method, path, ip_address)
  values (
    k.id,
    left(upper(coalesce(request_method, '')), 10),
    left(coalesce(request_path, ''), 300),
    left(client_ip, 64)
  )
  returning id into new_request_id;

  update public.api_keys set last_used_at = now() where id = k.id;

  -- Keep 90 days of history per key. Uses the same index, so it is cheap.
  delete from public.api_key_requests
  where key_id = k.id and created_at < now() - interval '90 days';

  return jsonb_build_object(
    'status', 'ok',
    'key_id', k.id,
    'user_id', k.user_id,
    'board_id', k.board_id,
    'scopes', to_jsonb(k.scopes),
    'request_id', new_request_id,
    'limit', k.rate_limit_per_minute,
    'remaining', k.rate_limit_per_minute - used - 1
  );
end;
$$;

create or replace function public.api_key_finish_request(
  target_request_id bigint,
  response_status integer
)
returns void
language sql
security definer
set search_path = public
as $$
  update public.api_key_requests
  set status = response_status
  where id = target_request_id and status is null;
$$;

revoke all on function public.api_key_begin_request(text, text, text, text) from public, anon, authenticated;
revoke all on function public.api_key_finish_request(bigint, integer) from public, anon, authenticated;
grant execute on function public.api_key_begin_request(text, text, text, text) to service_role;
grant execute on function public.api_key_finish_request(bigint, integer) to service_role;

-- 4. What users may change on their keys --------------------------------------
-- The service role (the APIs, admin scripts) is not restricted.
create or replace function public.guard_api_key_changes()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.expires_at is not null and new.expires_at <= now() then
      raise exception 'The expiry date must be in the future.'
        using errcode = 'check_violation';
    end if;
    new.revoked_at := null;
    new.last_used_at := null;
    new.created_at := now();
    new.rate_limit_per_minute := 120;
    return new;
  end if;

  if new.user_id is distinct from old.user_id
     or new.board_id is distinct from old.board_id
     or new.key_hash is distinct from old.key_hash
     or new.key_prefix is distinct from old.key_prefix
     or new.scopes is distinct from old.scopes
     or new.created_at is distinct from old.created_at
     or new.last_used_at is distinct from old.last_used_at
     or new.rate_limit_per_minute is distinct from old.rate_limit_per_minute then
    raise exception 'Only an API key''s name, revocation and expiry can be changed. Create a new key instead.'
      using errcode = 'check_violation';
  end if;
  if old.revoked_at is not null and new.revoked_at is distinct from old.revoked_at then
    raise exception 'A revoked API key cannot be restored.'
      using errcode = 'check_violation';
  end if;
  if new.expires_at is distinct from old.expires_at
     and (new.expires_at is null
          or (old.expires_at is not null and new.expires_at > old.expires_at)) then
    raise exception 'An API key''s expiry can only be brought forward.'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists api_keys_guard_changes on public.api_keys;
create trigger api_keys_guard_changes
before insert or update on public.api_keys
for each row execute function public.guard_api_key_changes();

revoke all on function public.guard_api_key_changes() from public, anon, authenticated;
