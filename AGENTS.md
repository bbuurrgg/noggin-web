# Agent Rules

- Do not pause to ask multiple-choice clarifying questions (ask_question) for UI/UX or implementation details. Automatically select the most reasonable/recommended option, state your assumption briefly, and implement it directly.
- Follow [docs/BUILD_RULES.md](docs/BUILD_RULES.md) for every code change: where logic goes, the app's layers, database and API rules, the tests a change needs and the definition of done. `test/architecture_test.dart` enforces the layering and file-size rules; fix the code rather than loosening the test.
