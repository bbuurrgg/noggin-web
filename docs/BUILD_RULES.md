# Build rules

The rules every change to CraneTask (Noggin) follows, whoever writes it: a
person or an AI agent. [ENGINEERING.md](ENGINEERING.md) explains how the
system works; this file says how to add to it.

Each rule says how it is checked:

- **CI**: a check in `.github/workflows/ci.yml` fails the build.
- **Test**: `test/architecture_test.dart` fails (it runs with `flutter test`,
  so CI runs it too).
- **Review**: no tool checks it; the reviewer does.

## 1. Where a piece of logic goes

Decide this first. Most "vibe-coded" drift comes from putting a rule in the
first place that was handy.

| The logic is… | It goes in… |
| --- | --- |
| A rule that must hold for every client: permissions, validation of stored data, numbering, uniqueness, links between rows, anything that changes several rows at once | **The database**: a migration (constraint, trigger or function) with a pgTAP test |
| A query or write the app needs | **A repository** in `lib/features/<feature>/data/`, behind an interface in `domain/` |
| A model, a value's allowed states, a pure calculation | **`domain/`** |
| What the user sees and does | **`presentation/`** |
| Checking the shape of an API request (types, required fields, sizes) and who may call it | **The REST API** handler |
| Something used by several features (theme, icons, error messages, config) | **`lib/core/`** |

The test for "database or client": if the REST API, the MCP server and an
old app version would each have to repeat it to stay correct, it belongs in
the database.

## 2. Flutter app

### Layers

```
presentation ──► domain ◄── data
      │                       ▲
      └──── providers ────────┘   (presentation reads repositories through
                                    Riverpod providers defined in data/)
```

1. **`domain/` depends on nothing but Dart and other `domain/` code**: no
   Flutter, Riverpod or Supabase imports, and no imports from `data/` or
   `presentation/`. *Test.*
2. **`data/` never imports `presentation/`.** *Test.*
3. **`presentation/` never talks to Supabase.** It reads and writes through
   repository providers. It may import from `supabase_flutter` only with a
   `show` clause, and only these names: `User`, `UserIdentity`,
   `OAuthProvider` and the exception types (`AuthException`,
   `PostgrestException`, `StorageException`, `FunctionException`). It never
   uses `Supabase.instance` or imports `data/supabase/` implementations.
   *Test.*
4. **`lib/core/` never imports a feature.** Shared code that needs a feature
   belongs in that feature. *Test.*

### Repositories

5. **One narrow repository per area**, declared as an `abstract interface
   class` in `domain/repositories/` (or `domain/` for small features) and
   implemented in `data/`. Don't add methods for other areas to an existing
   repository because it is already injected. *Review.*
6. **Repositories return domain models, never raw rows.** Row conversion
   lives in one mapper per feature (for kanban, `KanbanRowMapper`) with a unit
   test. *Review.*
7. **Providers that create repositories live in `data/`** (for example
   `kanban_repository_providers.dart`), so tests can replace them all with
   `testOverrides`. *Review.*
8. **Ids for new rows** may be generated in the client (`Uuid().v4()`) when
   the client needs the id before the row exists (uploads, optimistic UI).
   Numbers, order and anything shared between clients come from the
   database. *Review.*

### Screens and widgets

9. **Files stay under 800 lines.** The five files that were already larger are
   listed in the test with a ceiling. They may shrink but not grow; remove an
   entry once its file is split. *Test.*
10. **A screen is one library**: the public widget and a thin `State` whose
    `build` lays out the page. Standalone widgets get their own files in a
    sub-folder (`kanban/presentation/task_card/`). A large `State` is split
    with `part` files into a `…StateBase` and mixins, as in
    `kanban/presentation/task_editor/`. *Review.*
11. **Use the design tokens**: colours, radii and text styles from
    `AppTheme` and `Theme.of(context)`, icons for the app's own concepts
    (project, list, dashboard) from `AppIcons`. New code adds no hex
    colours in widgets; a fixed palette (item types, stage colours, the
    sign-in page's brand colours) is defined once as named constants, as in
    `task_card/task_visuals.dart`. About 50 older literals remain; move them
    to the theme when you touch those files. *Review.*
12. **Errors the user sees** go through `friendlyErrorMessage(error)`, which
    also reports them. Don't show `error.toString()`, and don't swallow an
    exception without reporting it (`reportError`). *Review.*
13. **After an `await`, check `mounted`** before using `context`.
    *CI* (`use_build_context_synchronously`).

### Code style

14. **Formatting and lints**: `dart format` and `flutter analyze
    --fatal-infos` with the rules in `analysis_options.yaml` (strict casts
    and raw types, no unused code, `unawaited_futures`, ordered directives).
    *CI.*
15. **No `print`**; use `debugPrint` for temporary output and remove it, or
    `reportError` for real failures. *CI* (`avoid_print`).
16. **Comments say why, not what.** Public classes and methods whose purpose
    isn't obvious from the name get a `///` comment. *Review.*

## 3. Database (Supabase)

17. **Every schema change is a new migration** in `supabase/migrations/`,
    named `YYYYMMDDHHMMSS_what_it_does.sql`, with a header comment that says
    what it changes, why, and in which order to roll it out. Never edit a
    migration that has been applied anywhere outside a local machine.
    Never change the schema from the dashboard. *Review.*
18. **Every table has row-level security on**, with policies based on
    `can_access_board` (read) and `can_edit_board` (write), and explicit
    grants. A table only the server uses has RLS on and no policies.
    *Test* (`access_rules.test.sql` fails if any public table has RLS off);
    the policies themselves: *Review.*
19. **Functions run as the caller** (`security invoker`) so RLS still
    applies. Use `security definer` only when the function must read past
    RLS (lookups for sign-in, notifications); then set `search_path`,
    check the caller yourself, and revoke `execute` from `public`, `anon`
    and roles that don't need it. *Review*, *CI* (`supabase db lint`).
20. **Rules every writer must follow are triggers or constraints**, not
    functions the clients must remember to call. The REST APIs and the MCP
    server write with the service role, which bypasses RLS; a trigger still
    runs. Use a function (RPC) for an operation that changes several rows
    at once (`create_board`, `delete_stage`). *Review.*
21. **Rejections explain themselves.** Raise with `errcode =
    'check_violation'` (`23514`) and a message written for the person using
    the app; the REST API passes that message through as a `400`. *Review.*
22. **Every rule has a pgTAP test** in `supabase/tests/database/`, including
    the case that must fail, and, for trigger rules, a write as the service
    role. *CI* (`supabase test db`).
23. **Data fixes inside a migration don't count as user edits**: wrap them
    in `alter table … disable trigger user` / `enable trigger user` so they
    log no activity and send no notifications. *Review.*

## 4. The REST API and the MCP server

There is one REST API: the Edge Function in `supabase/functions/api`, one
module per concern (`auth`, `access`, `validate`, `images`, `boards`,
`items`). `web/api.php` only forwards the public `/noggin/api/v1` address to
it and holds no database key.

24. **Change the API in the function only.** The forwarder passes requests
    and responses through unchanged; it gains logic only to forward
    something new (a header, say). Clients never write `tasks.status`: they
    send a stage id, or a stage name the database resolves
    (`stage_id_by_name`). *Review.*
25. **Authorise every request** before touching data: resolve the key or
    token, check the scope (`read`/`write`), then the caller's role on the
    board with `api_board_role`. The service-role key is never sent to a
    client and never in a URL. *Review.*
26. **Handlers check shape, the database checks rules.** A handler
    validates types, required fields and sizes, then writes; it doesn't
    repeat a rule the database enforces (stages, parents, numbering).
    *Review.*
27. **Errors** are `{ "error": "<Code>", "message": "<sentence>" }` with the
    right status. Never send raw database or exception text to a client: log
    it and return a generic message (`databaseError` in `http.ts`).
    *Review.*
28. **Credentials only in headers** (`Authorization` or `X-API-Key`), never
    in query strings. *Review.*
29. **MCP tools describe themselves for a model**: say what the tool does
    and what each field means, use the real names the app shows ("To Do",
    not "todo"), and leave defaults that depend on the board to the
    database. *Review.*
30. **Document every API change** in [rest_api_guide.md](rest_api_guide.md)
    in the same change. *Review.*

## 5. Edge Functions

31. **One function per folder** in `supabase/functions/<name>/index.ts`,
    TypeScript for Deno. *CI* (`deno check`).
32. **Return only what the caller needs.** `username-sign-in` returns a
    session and never the email: treat every response field as public.
    *Review.*
33. **`verify_jwt = false` only with a reason** written next to it in
    `supabase/config.toml`, and only when the function does its own checks
    and rate limiting. *Review.*

## 6. Security and secrets

34. **No secrets in the repo or the app**: service-role keys, API keys,
    passwords and tokens go in environment variables or git-ignored config
    (`web/api.config.php`). The publishable key is the only key the app
    ships. *Review.*
35. **Files are private.** Uploads go to the private `task-attachments`
    bucket under `<board_id>/…`; clients show them with signed links
    (`attachmentDisplayUrl`, `AttachmentImage`). Never make a bucket public.
    *Test* (`sign_in_and_storage.test.sql`).
36. **Each security rule has one owner** (listed in ENGINEERING.md,
    "Security model"). Change it there and update that list. *Review.*
37. **Never log personal data** (emails, tokens, message bodies) in server
    logs or Sentry breadcrumbs. *Review.*

## 7. Tests a change needs

| Change | Tests |
| --- | --- |
| Database rule, policy or function | pgTAP: the allowed case, the refused case, and the service role for trigger rules |
| Repository or row mapping | Unit test of the mapper or the parsing helper |
| New or changed screen | Widget test with `pumpTestApp` and `FakeKanbanRepository` for its main path |
| Pure domain logic | Unit test |
| API route | A test in `api-tests/` for the allowed and refused cases, passing against the function and the forwarder (`bash api-tests/run.sh`); a new route also gets a row in the access matrix in `access.test.mjs` |

Tests describe behaviour in their names ("an unknown stage name is
rejected"), not implementation.

Tests make their own data and look only at it (filter by their own ids),
so they pass on a database that holds other rows. Don't rely on the order
of rows written in one transaction: they share `now()`.

## 8. Definition of done

A change is done when:

1. It sits in the layer section 1 says it belongs to.
2. These all pass locally:
   ```sh
   dart format --output=none --set-exit-if-changed lib test
   flutter analyze --fatal-infos
   flutter test
   cd mcp-server && npx tsc --noEmit -p .
   supabase db reset && supabase test db && supabase db lint
   bash api-tests/run.sh   # when an API or a rule it relies on changed
   ```
3. It has the tests section 7 asks for.
4. Docs changed with it: ENGINEERING.md for architecture, security or
   rollout; rest_api_guide.md for the API; DEC2026-direction.md when a
   roadmap item moves.
5. A change that needs ordering in production (migration, API, app) says
   the order in the migration header and in ENGINEERING.md.
6. The commit message has a short imperative summary line and a body that
   says what changed and why. One change per commit where the files allow
   it. Generated, local and secret files are never committed.

## Breaking a rule

Sometimes a rule is wrong for a case. Then:

1. Say why in a comment at the place that breaks it.
2. If a test enforces the rule, add the narrowest exception the test allows
   (for example a ceiling in `_oversizedFiles`) rather than loosening it.
3. If the rule is wrong in general, change it here and in the test in the
   same commit, and say why in the commit message.
