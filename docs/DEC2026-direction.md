# Direction: December 2026

Where Noggin (CraneTask) goes next for the API, security and architecture, and in
what order. Written 18 December 2026. For how the system works today, see
[ENGINEERING.md](ENGINEERING.md).

## Where we are

Released to production on 21 December 2026 (web app, PHP API, Edge Function
and migrations `20261217…` to `20261221…`, from commit `53c95c6`):

- The REST API (`web/api.php`) and the Node API and MCP server (`mcp-server/`)
  verify `ngn_live_` keys by hash with the service-role key, check the caller's
  role on every board, validate input and uploads, and return generic errors.
- The MCP server talks to the REST API with an API key
  (`CRANETASK_API_KEY` + `CRANETASK_API_URL`).
- The anonymous API policies are gone (`20261217000000_lock_down_api_access.sql`).
- Attachments are private, username sign-in goes through the
  `username-sign-in` Edge Function, items point at stages by id, and API keys
  have rate limits, expiry and an activity log.
- Images can be dropped onto items; uploads are checked by their content.
- The app has a lighter, flat theme on every screen. Project and list icons are
  defined in `lib/core/theme/app_icons.dart`.

Not released: the Node API is not hosted anywhere (it runs locally for the MCP
server), and no iOS or Android store build has been made since these changes.
Store versions from before them lose username sign-in and image thumbnails
until they are updated.

## Order of work

| # | Step | Why this order |
|---|------|----------------|
| 1 | Commit the current work | **Done** (`54aec06`). |
| 2 | Database migrations and RLS tests | **Done.** Every later step changes the database; without migrations and tests we cannot prove the lock-down still holds. |
| 3 | API security essentials | They protect users now, and each one is a small migration plus a small API change once step 2 exists. |
| 4 | Move business rules into the database, one area at a time | **Done in the code, not yet released** (see step 4). The largest maintainability gain, done gradually so the app keeps working. |
| 5 | API usage and developer experience | Builds on a single, stable API. |
| 6 | Flutter clean-up and operations | Can run alongside 4 and 5. |

## 1. Commit the current work

Commit the API lock-down, the MCP changes, the redesign and the icons in small,
reviewable commits before starting anything else.

## 2. Database migrations and RLS tests

**Done:** `supabase/migrations/` starts from a baseline
(`20261201000000_baseline.sql`), `supabase start` rebuilds the database from
it, and 31 pgTAP tests in `supabase/tests/database/` cover the access rules
and the new business rules. CI runs them with `supabase db lint`. Both REST APIs also have end-to-end
tests in `api-tests/`, run in CI against a local Supabase, including the full
access matrix. Still open:
separate dev, staging and production projects, and applying migrations from
CI. Production steps are in ENGINEERING.md, "First rollout to production".

The original assessment:

The schema was one 2,210-line `supabase/schema.sql` plus a single migration.
There is no reliable way to rebuild production, apply changes in order or roll
one back, and the row-level security (RLS) policies, which are the real security
boundary, are untested.

- Adopt the Supabase CLI: take a baseline migration of the current production
  schema, then one migration file per change. (`schema.sql` was
  removed; the migrations replace it.)
- Run a local database with `supabase start` for development and tests.
- Add pgTAP tests for the access rules: a viewer cannot edit, a non-member
  cannot see a board, anonymous users cannot read API keys, `api_board_role`
  is callable only by `service_role`.
- Run the tests in CI and apply migrations from CI to staging, then production.
- Set up separate dev, staging and production Supabase projects.

**Done when:** a fresh local database built from migrations matches
production, and CI fails if an access rule regresses.

## 3. API security essentials

| Item | Today | Change |
|------|-------|--------|
| Rate limiting | **Done** (migration `20261221000000`): 120 requests a minute per key, `429` with `Retry-After` and `X-RateLimit-*` headers. | Still open: separate read and write limits, and per-IP limits on failed key checks. |
| Key expiry | **Done:** expiry chosen at creation (30 days, 90 days by default, 1 year or never), shown in Settings, enforced by the APIs. An expiry can be brought forward but not extended. | — |
| Permissions | `read` or `read` + `write`; a write key can also delete. | Finer scopes: `items:read`, `items:write`, `items:delete`, `comments:write`. Make "limit to one board" prominent when creating a key. |
| Attachments | **Done** (migration `20261219000000`): the bucket is private, the app and APIs use one-hour signed links. | — |
| Username sign-in | **Done:** the `username-sign-in` Edge Function signs in without returning the email and limits failed attempts. | — |
| Activity log | **Done:** every key request is recorded (method, path, status, IP, time) for 90 days; Settings shows each key's last 50 requests. | Still open: email the owner on use from a new IP. |
| Duplicate implementations | PHP and Node repeat the same access checks, so a fix to one can miss the other. | Resolved by step 4: one API on top of database functions. |
| Hardening | — | Request body size limits, a CORS allow-list of our own domains, security headers in `.htaccess`, and CI or GitHub secret scanning for committed `ngn_live_` keys. |

Rate limiting, key expiry and the activity log are done; together they cover
most of the damage a leaked key could do. **Next:** finer scopes and the
hardening row.

## 4. Architecture: one source of truth

Before (18 December 2026):

```
Flutter app ──(direct table reads/writes)──► Supabase (Postgres + RLS + Storage)
PHP REST API ──(service-role key)──────────►      ▲
Node REST API + MCP server ──(service-role)───────┘
```

The same rules (validation, access checks, parent/child links, acceptance
criteria, "ready to resolve") lived in three codebases and could drift apart.

Target:

```
Flutter app ─┐
REST API ────┼──► Postgres functions (all business rules) + RLS ──► tables
MCP server ──┘        (one source of truth, tested with pgTAP)
```

- Move the rules into Postgres functions one area at a time, starting with
  creating and moving items, then comments, members and invites, then
  story and epic completion.
- The app, the API and the MCP server call the same functions; each one only
  checks input and passes the request through.
- Keep one REST API. A Supabase Edge Function in TypeScript fits best: it can
  share code with the MCP server and deploys with the database. Keep PHP only
  if hosting must stay on cPanel. Retire the other implementation.

**Done when:** an item created from the app, the API and the MCP server goes
through the same database rules, and only one API implementation remains.

**Progress:**

- Migration `20261218000000_board_and_item_integrity.sql` moved the first
  rules: item numbers (stored, never reused), board creation with its owner
  and stages, stage create/rename/reorder/delete as single transactions,
  case-insensitive unique stage names and reaction toggling.
- **Done:** migration `20261220000000_items_by_stage_id.sql` points items at
  stages by id and enforces the item rules (stage on the same board, parent
  on the same board without loops, no moves between boards, title clean-up)
  in a trigger on `tasks`. A trigger rather than functions the clients call,
  because the REST APIs and the MCP server write with the service role and
  bypass RLS: this way every writer, old app versions included, gets the
  same rules. Both REST APIs dropped their own copies of these checks and
  their "To Do" defaults.

- **Done (not released):** migration `20261222000000_done_stage_and_comment_rules.sql`
  moves the rest. The database marks each board's done stage
  (`stages.is_done`), says which items are done and which stories and epics
  are ready to resolve (`tasks.is_done`, `tasks.ready_to_resolve`), resolves
  them (`resolve_item`) and finds stages by name (`stage_id_by_name`).
  Comment rules are a trigger. The app's own completion rules
  (`kanban_auto_completion.dart`) are deleted; the app reads these instead.
  Members and invites were already database functions
  (`add_board_member_by_identifier`, `accept_board_invite`, …).
- **Done (not released):** the app, the API and the MCP server no longer
  write `tasks.status`; they send stage ids or names the database resolves.
  The column stays as a read-only copy of the stage name until store
  versions from before 20261220 are gone, because they still write it.
  Then a migration drops it.
- **Done (not released):** one REST API, the Edge Function
  `supabase/functions/api`. `web/api.php` forwards the public address to it
  and no longer holds the service-role key. The Node API
  (`mcp-server/src/api.ts`) is deleted. The rollout steps are in
  ENGINEERING.md, "Rolling out the single REST API".

Still open: drop `tasks.status` once old store versions are gone.

## 5. API usage and developer experience

- **Reference docs:** an OpenAPI spec and an interactive page at
  `/api/v1/docs`. Generate the MCP tool definitions from it so they always
  match.
- **Safe retries:** accept an `Idempotency-Key` header on POST so retries after
  a timeout don't create duplicates.
- **Pagination:** cursor paging (`?after=…`) instead of offsets, plus
  `?since=<timestamp>` to fetch only changes.
- **Webhooks:** subscriptions for item created, moved and commented events,
  signed with a secret and retried on failure (for Slack, Zapier, CI).
- **Consistent errors:** always `{ "error": { "code", "message", "request_id" } }`
  with an `X-Request-Id` header.
- **Bulk endpoints:** create or move many items in one request.
- **Versioning:** keep `/v1` stable; announce breaking changes with a
  `Deprecation` header.
- **Usage in Settings:** requests per key over the last 7 days and the key's
  rate limit.

## 6. Flutter clean-up and operations

- **Done:** every Supabase call is behind a repository (`AuthRepository`,
  `ProfileRepository`, `ApiKeyRepository` and the kanban repositories). No
  screen calls Supabase; `data` never imports `presentation`.
- **Done:** `supabase_kanban_repository.dart` (1,371 lines) is replaced by
  seven narrow repositories in `kanban/data/supabase/` with one row mapper.
  The client-side item numbering, the 12-table delete fallback and the legacy
  tag decoding are gone.
- Generate JSON mapping for the domain models instead of writing it by hand.
- **Done:** removed the empty `core/database/` and `core/sync/` folders and
  the README's claims about Drift and PowerSync. The `local_hnsw` and
  `sqlite3` stubs stay: they let the web build compile `flutter_gemma` (see
  `third_party/README.md`).
- Still open: the on-device model (`flutter_gemma`, a 1,507-line service)
  ships in every build. Make the AI an optional module or drop it.
- Monitoring: the app already reports to Sentry; add the API, and carry a
  request ID from the app through to the database logs.
- Finish the restyle details still open: the sign-in page keeps its brand
  colours on purpose; the drawer shows transient overflow warnings while it
  animates open.
