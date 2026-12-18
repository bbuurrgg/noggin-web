# Engineering guide

How CraneTask (Noggin) is built, secured and maintained. Keep this file current
when you change architecture, security rules or the release process.

## Components

| Component | Path | Runs as |
| --- | --- | --- |
| Flutter app (mobile, desktop, web) | `lib/` | Signed-in Supabase user; access enforced by row-level security (RLS) |
| Database schema, RLS and business rules | `supabase/migrations/`, tested by `supabase/tests/database/` | Postgres |
| PHP REST API (shared hosting) | `web/api.php` | Service role, authorises every request itself |
| Node REST API | `mcp-server/src/api.ts` | Service role, authorises every request itself |
| Local MCP server (stdio) | `mcp-server/src/index.ts` | API key via the REST API (recommended), signed-in user (RLS), or service role (admin only) |

## Security model

1. **The anon key is public.** It ships in the app, so the `anon` role must
   never get table or storage access. All anon policies for API keys were
   removed in `supabase/migrations/20261217000000_lock_down_api_access.sql`.
2. **Users go through RLS.** The app and the local MCP server (when signed in)
   only see boards they own or belong to (`can_access_board`, `can_edit_board`).
3. **API keys only go through the backends.** `web/api.php` and
   `mcp-server/src/api.ts` hold `SUPABASE_SERVICE_ROLE_KEY`, look the key up by
   its SHA-256 hash, then call `public.api_board_role(user, board)` (callable by
   the service role only) before every board operation:
   - a board-restricted key cannot touch other boards;
   - reads need any role, writes need `owner` or `editor` and a write scope;
   - boards the caller cannot see return 404, not 403.
4. **Keys are accepted only in headers** (`Authorization: Bearer` or
   `X-API-Key`), never in query strings, which end up in logs.
5. **Uploads** are limited to 10 MB PNG/JPEG/GIF/WebP, checked by content, and
   stored under a server-generated name with no overwrite.
6. **Errors** returned to clients are generic; details go to server logs.
7. **Secrets** never go in the repo: use environment variables or
   `web/api.config.php` (git-ignored, blocked by `.htaccess`).

## Rolling out the API lock-down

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

### First rollout to production

1. Link the CLI once: `supabase link --project-ref <ref>`.
2. Mark the baseline as applied (production already has it — do not run it):
   `supabase migration repair --status applied 20261201000000`.
3. Deploy the API servers first (see "Rolling out the API lock-down").
4. `supabase db push` applies `20261217…` and `20261218…`.
5. Then release the new app. The new app needs the new functions; old app
   versions keep working, because the tables did not lose any columns.

Every later change: add a migration, run `supabase db reset` and
`supabase test db` locally, then `supabase db push`.

## Working on the code

```sh
flutter pub get
dart format lib test          # CI rejects unformatted code
flutter analyze --fatal-infos # strict casts, raw types and extra lints are on
flutter test
cd mcp-server && npm ci && npx tsc --noEmit -p .
supabase start && supabase test db   # needs Docker
```

CI (`.github/workflows/ci.yml`) runs all of the above plus `php -l`,
`npm audit` and `supabase db lint` on every push and pull request.

Conventions:

- Feature-first folders: `lib/features/<feature>/{data,domain,presentation}`.
  - `domain` holds models and repository interfaces; it imports neither
    Flutter widgets nor Supabase.
  - `data` holds the Supabase implementations and the providers that expose
    them. It never imports `presentation`.
  - `presentation` reads repositories through providers and never calls
    Supabase. The only Supabase import allowed there is for exception types.
- Repositories are narrow, one per area. Kanban has `BoardRepository`,
  `StageRepository`, `TaskRepository`, `BoardMembershipRepository`,
  `CommentRepository`, `BoardChatRepository` and `ActivityRepository`
  (`kanban/domain/repositories/`), implemented in `kanban/data/supabase/`
  with shared row mapping in `KanbanRowMapper`. Other areas: `AuthRepository`,
  `ProfileRepository`, `ApiKeyRepository`.
- A rule that must hold for every client (numbering, uniqueness, multi-row
  changes, permissions) belongs in the database, with a pgTAP test, not in
  Dart, PHP or TypeScript.
- Every security rule above has a single owner; change it there and here.
- Keep files under ~800 lines. A screen is one library file (the public widget
  and a thin `State` whose `build` lays out the page) plus sub-folders:
  standalone widgets are their own public libraries (e.g.
  `kanban/presentation/task_card/`), and a large `State` is split with `part`
  files into an abstract `…StateBase` (fields, lifecycle) and mixins `on` it
  for actions and for each pane's `_build…` method
  (e.g. `kanban/presentation/task_editor/`). Imports of moved public widgets
  stay working through `export`s in the original file.
- Widget tests use `test/support/fake_kanban_repository.dart`: one in-memory
  fake implements every kanban repository, and `testOverrides` swaps it in
  for all of their providers.

## Roadmap

Ordered by risk to users first, then maintainability. The sequenced plan for this work, including architecture, is in [DEC2026-direction.md](DEC2026-direction.md).

1. **Private attachments.** `task-attachments` is a public bucket: anyone with
   a URL can read a file. Make it private and serve signed URLs.
2. **Username login leaks emails.** `login_email_for_username` lets anyone map
   a username to an email address. Move username sign-in into an Edge Function
   that signs in without returning the email.
3. **Split the remaining large files.** The dashboard, board and task editor
   are split (see Conventions), and the kanban data layer is split by area.
   Still over 800 lines: `on_device_llm_task_command_service.dart`,
   `api_keys_section.dart`, `user_management_screen.dart`,
   `ai_command_sheet.dart` and `super_admin_workspaces_screen.dart`.
4. **Stages by id.** Items point at their stage by name (`tasks.status`), so a
   rename has to update every item. Add `tasks.stage_id`, backfill it, and
   switch the clients over; then `rename_stage` touches one row.
5. **Test coverage.** Database rules have pgTAP tests. Still to add: widget
   tests for auth flows, the dashboard screen and chat, and API tests for both REST
   servers (authorisation matrix: owner, editor, viewer, outsider, scoped key).
6. **Dependencies.** Upgrade zod to v4 in `mcp-server` and raise the CI audit
   level to `high`; review the 105 outdated Dart packages.
7. **Operational features.** Audit log export, rate limiting on the REST APIs,
   key expiry and rotation, SSO for organisations.
