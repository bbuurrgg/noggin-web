# Engineering guide

How CraneTask (Noggin) is built, secured and maintained. Keep this file current
when you change architecture, security rules or the release process.

## Components

| Component | Path | Runs as |
| --- | --- | --- |
| Flutter app (mobile, desktop, web) | `lib/` | Signed-in Supabase user; access enforced by row-level security (RLS) |
| Database schema and RLS | `supabase/schema.sql`, `supabase/migrations/` | Postgres |
| PHP REST API (shared hosting) | `web/api.php` | Service role, authorises every request itself |
| Node REST API | `mcp-server/src/api.ts` | Service role, authorises every request itself |
| Local MCP server (stdio) | `mcp-server/src/index.ts` | API key via the REST API (recommended), signed-in user (RLS), or service role (admin only) |

## Security model

1. **The anon key is public.** It ships in the app, so the `anon` role must
   never get table or storage access. All anon policies for API keys were
   removed in `supabase/migrations/20261217_lock_down_api_access.sql`.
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
4. Run `supabase/migrations/20261217_lock_down_api_access.sql` in the Supabase
   SQL editor.
5. Check: `GET /api/v1/boards` with a valid key lists only that user's boards;
   a request with only the anon key to `/rest/v1/tasks` returns no rows.

Until step 4 runs, the database remains open to anyone with the anon key.

The local MCP server uses API keys through the REST API
(`CRANETASK_API_KEY` + `CRANETASK_API_URL`), so it needs no database secrets.

## Working on the code

```sh
flutter pub get
dart format lib test          # CI rejects unformatted code
flutter analyze --fatal-infos # strict casts, raw types and extra lints are on
flutter test
cd mcp-server && npm ci && npx tsc --noEmit -p .
```

CI (`.github/workflows/ci.yml`) runs all of the above plus `php -l` and
`npm audit` on every push and pull request.

Conventions:

- Feature-first folders: `lib/features/<feature>/{data,domain,presentation}`.
  Widgets talk to repositories through Riverpod providers, never to Supabase
  directly (see `features/settings/data/api_key_repository.dart`).
- Database changes go in a new, dated file in `supabase/migrations/` and are
  folded into `supabase/schema.sql` in the same change.
- Every security rule above has a single owner; change it there and here.
- Keep files under ~800 lines. A screen is one library file (the public widget
  and a thin `State` whose `build` lays out the page) plus sub-folders:
  standalone widgets are their own public libraries (e.g.
  `kanban/presentation/task_card/`), and a large `State` is split with `part`
  files into an abstract `…StateBase` (fields, lifecycle) and mixins `on` it
  for actions and for each pane's `_build…` method
  (e.g. `kanban/presentation/task_editor/`). Imports of moved public widgets
  stay working through `export`s in the original file.
- Widget tests use `test/support/fake_kanban_repository.dart`: override
  `kanbanRepositoryProvider` with the fake instead of touching Supabase.

## Roadmap

Ordered by risk to users first, then maintainability. The sequenced plan for this work, including architecture, is in [DEC2026-direction.md](DEC2026-direction.md).

1. **Private attachments.** `task-attachments` is a public bucket: anyone with
   a URL can read a file. Make it private and serve signed URLs.
2. **Username login leaks emails.** `login_email_for_username` lets anyone map
   a username to an email address. Move username sign-in into an Edge Function
   that signs in without returning the email.
3. **Split the remaining large files.** The dashboard, board and task editor
   are split (see Conventions). Still over 800 lines:
   `supabase_kanban_repository.dart`, `on_device_llm_task_command_service.dart`,
   `api_keys_section.dart`, `user_management_screen.dart`,
   `ai_command_sheet.dart` and `super_admin_workspaces_screen.dart`.
4. **Test coverage.** Add repository tests with a fake Supabase client, widget
   tests for auth flows, the dashboard screen and chat, and API tests for both REST
   servers (authorisation matrix: owner, editor, viewer, outsider, scoped key).
5. **Dependencies.** Upgrade zod to v4 in `mcp-server` and raise the CI audit
   level to `high`; review the 105 outdated Dart packages.
6. **Operational features.** Audit log export, rate limiting on the REST APIs,
   key expiry and rotation, SSO for organisations.
