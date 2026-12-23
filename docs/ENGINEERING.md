# Engineering guide

How CraneTask (Noggin) is built, secured and maintained. Keep this file current
when you change architecture, security rules or the release process.

## Components

| Component | Path | Runs as |
| --- | --- | --- |
| Flutter app (mobile, desktop, web) | `lib/` | Signed-in Supabase user; access enforced by row-level security (RLS) |
| Database schema, RLS and business rules | `supabase/migrations/`, tested by `supabase/tests/database/` | Postgres |
| REST API | `supabase/functions/api/` (Edge Function) | Service role, authorises every request itself |
| Public API address (shared hosting) | `web/api.php` | Forwards `/noggin/api/v1/...` to the function; holds no database key |
| Local MCP server (stdio) | `mcp-server/src/index.ts` | API key via the REST API (recommended), signed-in user (RLS), or service role (admin only) |

## Security model

1. **The anon key is public.** It ships in the app, so the `anon` role must
   never get table or storage access. All anon policies for API keys were
   removed in `supabase/migrations/20261217000000_lock_down_api_access.sql`.
2. **Users go through RLS.** The app and the local MCP server (when signed in)
   only see boards they own or belong to (`can_access_board`, `can_edit_board`).
3. **API keys only go through the REST API.** Only the API Edge Function
   holds `SUPABASE_SERVICE_ROLE_KEY` (Supabase provides it to functions);
   `web/api.php` just forwards requests. For every request
   with a key they call `api_key_begin_request` with the key's SHA-256 hash.
   It refuses revoked and expired keys and keys over their per-minute limit
   (`429` with `Retry-After`), records the request for the key's activity log,
   and returns the key's user, board and scopes. The API then calls
   `public.api_board_role(user, board)` (callable by the service role only)
   before every board operation:
   - a board-restricted key cannot touch other boards;
   - reads need any role, writes need `owner` or `editor` and a write scope;
   - boards the caller cannot see return 404, not 403.
4. **Keys are accepted only in headers** (`Authorization: Bearer` or
   `X-API-Key`), never in query strings, which end up in logs. After
   creation a key can only be renamed, revoked (for good) or given an earlier
   expiry; its scopes, board and limit cannot change (`guard_api_key_changes`).
   Requests are kept 90 days in `api_key_requests`, readable by the key's
   owner.
5. **Uploads** are limited to 10 MB PNG/JPEG/GIF/WebP, checked by content, and
   stored under a server-generated name with no overwrite. The bucket enforces
   the same limits.
6. **Attachments are private.** The `task-attachments` bucket is not public;
   storage policies let board members read and editors write. Stored
   attachment URLs only identify a file. The app shows files through signed
   links valid for one hour (`AttachmentImage`, `attachmentDisplayUrlProvider`);
   the API returns `download_url`s and only signs files under the item's
   own board.
   Uploads must be PNG, JPEG, GIF or WebP up to 10 MB, with the type read
   from the file's first bytes, not its name. The bucket enforces the size
   and declared type; the app (`ImageUploadRules`, used for picked and
   dropped files alike) and the API also checks the content.
7. **Usernames never reveal emails.** Username sign-in goes through the
   `username-sign-in` Edge Function (`supabase/functions/`), which looks the
   email up with the service role and returns only a session. An unknown
   username and a wrong password get the same answer. It allows 5 failures
   per username and 20 per IP address in 15 minutes
   (`check_username_sign_in`). `login_email_for_username` is callable by the
   service role only.
8. **Errors** returned to clients are generic; details go to server logs.
9. **Secrets** never go in the repo: use Edge Function secrets, environment
   variables or `web/api.config.php` (git-ignored, blocked by `.htaccess`).
10. **The forwarder vouches for the caller's IP address** with a shared
   secret: `web/api.php` sends `X-Noggin-Client-IP` with
   `X-Noggin-Proxy-Secret`, and the function trusts the address only when
   the secret matches its `NOGGIN_PROXY_SECRET`. Rate limits and the key
   activity log then see the real client.

## Rolling out the API lock-down

Done on 21 December 2026, with the two REST APIs of the time (PHP and
Node). Kept as the record of what was run; the single API that replaced
them is rolled out as in "Rolling out the single REST API" below.

The schema change and the server changes must be deployed together:

1. Get the service role key from Supabase → Project Settings → API.
2. PHP host: copy `web/api.config.example.php` to `api.config.php` next to
   `api.php` and fill it in (or set the environment variables). Deploy
   `api.php`, `api.config.php` and `.htaccess`.
3. Node API: set `SUPABASE_SERVICE_ROLE_KEY` in its environment and redeploy
   `mcp-server/dist`.
4. Apply the migration (see "Database migrations" below).
5. Check: `GET /api/v1/boards` with a valid key lists only that user's boards;
   a request with only the anon key to `/rest/v1/tasks` returns no rows.

Until step 4 runs, the database remains open to anyone with the anon key.

The local MCP server uses API keys through the REST API
(`CRANETASK_API_KEY` + `CRANETASK_API_URL`), so it needs no database secrets.

## Database migrations

`supabase/migrations/` is the only source of truth for the database. Each
change is a new file named `<UTC timestamp>_<what>.sql`; never edit one that
has been applied anywhere.

| Migration | What it does |
| --- | --- |
| `20261201000000_baseline` | The schema as it stood before migrations. Production already has it. |
| `20261217000000_lock_down_api_access` | Removes anon access to API keys; adds `api_board_role` for the backends. |
| `20261218000000_board_and_item_integrity` | Moves board and item rules into the database (see below). |
| `20261219000000_private_attachments_and_username_sign_in` | Makes attachments private; moves username lookup behind the Edge Function. |
| `20261220000000_items_by_stage_id` | Items point at stages by id; item rules apply to every writer (see below). |
| `20261221000000_api_key_limits_and_activity` | Key expiry, per-key rate limits, the request log, and limits on changing keys (Security model, points 3 and 4). |
| `20261222000000_done_stage_and_comment_rules` | The done stage, readiness and resolving, stage lookup by name, comment rules, and the editor of API changes (see below). |

What `20261218000000` moves out of the clients:

- **Item numbers** (`#12`) are stored in `tasks.item_number`, assigned by a
  trigger from a per-board counter. They are never reused and cannot be
  changed. They used to be recomputed by each client from creation order, so
  deleting an item renumbered the rest.
- **Multi-step changes are single transactions:** `create_board` (board,
  owner membership, stages), `create_stage`, `rename_stage` (stage and its
  items together), `reorder_stages`, `delete_stage`,
  `toggle_board_message_reaction`. They run as the caller (`security
  invoker`), so RLS still applies.
- **Stage names** are unique per board ignoring case; enforced by a trigger.
- **Story fields** that old app versions hid in `task_tags` as
  `__meta_json__:` entries are converted to real columns, and the item-type
  check again allows epics and bugs (the baseline narrowed it by mistake).

What `20261220000000` adds:

- **`tasks.stage_id`** is an item's stage. `tasks.status` remains as a
  read-only copy of the stage name, so readers that group by name and older
  clients keep working; a write that sets only `status` is resolved to the
  stage with that name. Renaming a stage changes one stage row and the copied
  names follow, without logging each item as moved.
- **Item rules run as a trigger on `tasks`**, not as functions the clients
  must remember to call, because the REST APIs and the MCP server write with
  the service role and bypass RLS. Every insert and update, from any writer:
  - goes into the given stage, the stage named by `status`, or the board's
    first stage; a stage from another board or an unknown name is rejected;
  - may only have a parent on the same board, never itself or a descendant;
  - cannot move to another board;
  - has its title trimmed with runs of spaces collapsed.
  Rejections are check violations (`23514`) with a message meant for users;
  both REST APIs return them as `400` with that message.
- **Deleting a stage that has items** directly is refused; `delete_stage`
  deletes the items first. Deleting a board (or its owner's account) with
  items no longer fails while logging the deleted items.

What `20261222000000` adds, so the app, the API and the MCP server stop
deciding these themselves:

- **One done stage per board**, marked by `stages.is_done`: the stage
  chosen in `boards.chosen_done_stage_id`, else the stage named "Done",
  else the first whose name mentions done, complete or closed, else the
  last stage. Triggers keep the flag current when stages or the choice
  change; items are never rewritten. `done_stage_id(board)` is a computed
  column on boards.
- **`tasks.is_done` and `tasks.ready_to_resolve`** are computed columns. A
  story is ready when it isn't done and all its acceptance criteria and
  child items are; an epic when all its child stories are done.
  `items_ready_to_resolve(board)` lists a board's ready items in one call,
  and `resolve_item(item)` moves an item to the done stage.
- **`stage_id_by_name(board, name)`** finds a stage ignoring case and
  extra spaces. The app, the API and the MCP server send stage ids and no
  longer write `tasks.status`. The column stays as a copy of the stage
  name until app versions from before 20261220 are gone, since they still
  write it; then a migration can drop it.
- **Comment rules run as a trigger**: the board is always the item's
  board, the text is trimmed, may not be blank and is at most 2,000
  characters, and a comment cannot move to another item or author.
- **The API's caller is recorded as the editor.** The audit trigger used to
  set `updated_by` to nobody for any change made with the service role; a
  signed-in user is still always recorded as themselves.

### First rollout to production

Done on 21 December 2026 (backup in `~/noggin_backups/db_20261221_121755`
on the machine that deployed). Kept as the record of what was run.

1. Link the CLI once: `supabase link --project-ref <ref>`. Then back up the
   production database outside the repository:
   `supabase db dump -f ~/noggin_backups/prod_schema.sql` and
   `supabase db dump --data-only -f ~/noggin_backups/prod_data.sql`.
2. Mark the baseline as applied (production already has it — do not run it):
   `supabase migration repair --status applied 20261201000000`.
3. Deploy the Edge Function: `supabase functions deploy username-sign-in`.
   It can go first because the current app does not call it yet, but it
   answers 500 until `db push` in step 4 adds its sign-in throttle functions
   (`20261219…`). After step 4, check it: a POST with a real username and
   password returns tokens and no email.
4. Deploy the API servers and run `supabase db push` together (see "Rolling
   out the API lock-down"): the new servers call `api_board_role` and leave
   item placement to the database, and the new schema needs the service-role
   key in the servers. `db push` applies `20261217…` to `20261221…`. If
   the Node API runs behind a reverse proxy, set `TRUST_PROXY` (for example
   `1`) so the activity log records clients' IP addresses.
5. Release the new app straight away. It needs the new schema (board and
   stage functions, `tasks.stage_id`), so it cannot ship before step 4.

What older app versions do after step 4: email sign-in, boards and moving
items keep working. Username sign-in stops and attachment thumbnails stop
loading (the bucket is private) until people update, so release the new
version at the same time and, if the stores allow it, require the update.

Watch after rollout: all username sign-ins reach Supabase Auth from the Edge
Function, not from users' devices. If Auth's per-IP sign-in rate limit
(Authentication → Rate Limits) starts rejecting them, raise it; the function
does its own per-username and per-IP limiting.

Every later change: add a migration, run `supabase db reset` and
`supabase test db` locally, then `supabase db push`.

### Rolling out the single REST API

The Edge Function replaces both earlier REST APIs; the public address stays
the same. In this order:

1. Back up the database (as in step 1 above), then `supabase db push` to
   apply `20261222…`. It is additive: the current app and API keep working.
2. Make a shared secret (`openssl rand -hex 32`) and give it to the
   function: `supabase secrets set NOGGIN_PROXY_SECRET=<secret>`. Deploy the
   function: `supabase functions deploy api --use-api`.
3. Check the function directly:
   `GET https://<ref>.supabase.co/functions/v1/api/v1/health` returns
   `noggin-api`, and `GET …/v1/boards` with a key lists its boards.
4. On the web host, replace `api.config.php` with the new example's two
   settings: `NOGGIN_API_URL` (the function's address) and
   `NOGGIN_PROXY_SECRET`. Delete `SUPABASE_SERVICE_ROLE_KEY` from it: the
   host no longer needs it. Then upload the new `api.php` with the web app
   (`bash tools/deploy_web.sh --go`).
5. Check the public address: `GET /noggin/api/v1/health` returns
   `noggin-api`, a key's request appears in its activity log with the
   caller's IP address, and `/noggin/api.config.php` is still 403.

To roll back steps 4 and 5, put back the backed-up `api.php` and
`api.config.php`; the database change needs no rollback.

## Working on the code

```sh
flutter pub get
dart format lib test          # CI rejects unformatted code
flutter analyze --fatal-infos # strict casts, raw types and extra lints are on
flutter test
cd mcp-server && npm ci && npx tsc --noEmit -p .
(cd supabase/functions/api && deno check index.ts)   # each function
supabase start && supabase test db   # needs Docker
bash api-tests/run.sh                # the REST API and its forwarder, against local Supabase
```

CI (`.github/workflows/ci.yml`) runs all of the above plus `php -l`,
`npm audit` and `supabase db lint` on every push and pull request. The API
tests ([api-tests/README.md](../api-tests/README.md)) run against the API
function and again through the PHP forwarder, so the public address is
tested as well.

Rules for adding to the code (where logic goes, layers, database and API
rules, tests, definition of done) are in [BUILD_RULES.md](BUILD_RULES.md);
`test/architecture_test.dart` enforces the layering and file-size rules.

Map of the main pieces:

- Feature-first folders: `lib/features/<feature>/{data,domain,presentation}`.
- Kanban repositories: `BoardRepository`, `StageRepository`,
  `TaskRepository`, `BoardMembershipRepository`, `CommentRepository`,
  `BoardChatRepository` and `ActivityRepository`
  (`kanban/domain/repositories/`), implemented in `kanban/data/supabase/`
  with shared row mapping in `KanbanRowMapper`. Other areas:
  `AuthRepository`, `ProfileRepository`, `ApiKeyRepository`.
- Example of a split screen: `kanban/presentation/task_editor/` (a
  `…StateBase` with mixins in `part` files); standalone widgets such as
  `kanban/presentation/task_card/`.
- Widget tests use `test/support/fake_kanban_repository.dart`: one in-memory
  fake implements every kanban repository, and `testOverrides` swaps it in
  for all of their providers.

## Roadmap

Ordered by risk to users first, then maintainability. The sequenced plan for this work, including architecture, is in [DEC2026-direction.md](DEC2026-direction.md).

1. **Done:** private attachments and username sign-in without email leaks
   (see Security model, points 6 and 7).
2. **Done:** per-key rate limits, key expiry and a per-key activity log
   (migration `20261221000000`). Still open from the API security list:
   finer scopes, per-IP limits on failed key checks, a CORS allow-list and
   secret scanning (see DEC2026-direction.md, section 3).
3. **Split the remaining large files.** The dashboard, board and task editor
   are split, and the kanban data layer is split by area. The architecture
   test stops the files below from growing.
   Still over 800 lines: `on_device_llm_task_command_service.dart`,
   `user_management_screen.dart`,
   `ai_command_sheet.dart` and `super_admin_workspaces_screen.dart`.
4. **Done:** stages by id (`tasks.stage_id`) and item rules for every
   writer (migration `20261220000000`). Next in the same direction: drop
   `tasks.status` once no client writes it, and merge the two REST APIs.
5. **Test coverage.** Database rules have pgTAP tests, and both REST APIs
   have end-to-end tests in `api-tests/`, including the access matrix
   (owner, editor, viewer, outsider, board-limited, read-only and viewer
   keys). Still to add: widget tests for auth flows, the dashboard screen and
   chat.
6. **Dependencies.** Upgrade zod to v4 in `mcp-server` and raise the CI audit
   level to `high`; review the 105 outdated Dart packages.
7. **Operational features.** Audit log export, key rotation, SSO for
   organisations.
