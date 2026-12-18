# Noggin

A collaborative kanban and work-tracking app for teams: boards and lists,
stories, epics, bugs and tasks, comments, board chat, notifications, an
on-device AI assistant and a REST/MCP API for automation.

- Architecture, security model and release steps: [docs/ENGINEERING.md](docs/ENGINEERING.md)
- Plan for the current work: [docs/DEC2026-direction.md](docs/DEC2026-direction.md)
- API: [REST guide](docs/rest_api_guide.md), [MCP guide](docs/mcp_connector_guide.md)

## Stack

| Part | Technology |
| --- | --- |
| App (Android, iOS, web, Windows) | Flutter 3, Material 3, Riverpod |
| Backend | Supabase: Postgres with row-level security, Auth, Realtime, Storage |
| APIs | PHP (`web/api.php`) for shared hosting, Node (`mcp-server/`) for the REST and MCP servers |
| On-device AI | `flutter_gemma` with a local `.task` / `.litertlm` model |

## Project layout

```text
lib/
  main.dart, src/app.dart      app start-up, routing and theme
  core/                        config, theme, shared widgets and helpers
  features/<feature>/
    domain/                    models and repository interfaces (no Flutter, no Supabase)
    data/                      Supabase implementations and Riverpod providers
    presentation/              screens and widgets
supabase/
  migrations/                  every database change, in order
  tests/database/              pgTAP tests for access rules and business rules
mcp-server/                    Node REST API and MCP server
web/                           PHP REST API
third_party/                   web-build shims (see third_party/README.md)
```

Widgets never call Supabase directly. They use a narrow repository
(`boardRepositoryProvider`, `taskRepositoryProvider`, …) so tests can swap in
fakes and the backend can change in one place.

## Getting started

```sh
flutter pub get
flutter run
```

The app connects to the Supabase project in
`lib/core/config/supabase_config.dart`. Point it at another project with:

```sh
flutter run --dart-define=SUPABASE_URL=https://<project>.supabase.co --dart-define=SUPABASE_ANON_KEY=<publishable key>
```

### Local database

Needs Docker and the Supabase CLI.

```sh
supabase start      # runs Postgres and applies supabase/migrations
supabase test db    # runs the pgTAP tests
supabase db reset   # rebuilds the local database from the migrations
```

### Checks

```sh
dart format lib test
flutter analyze --fatal-infos
flutter test
```

CI runs these, the database tests and the API checks on every push.

## On-device AI

Open the AI sheet from the sparkle button and pick a local `.task` or
`.litertlm` model file once. Commands and board analysis then run on the
device. FunctionGemma 270M is a good small model for phones.

## Platform permissions

Microphone and speech recognition: `android/app/src/main/AndroidManifest.xml`
and `ios/Runner/Info.plist`.
