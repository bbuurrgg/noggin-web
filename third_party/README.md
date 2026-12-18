# Compatibility shims

`flutter_gemma` (on-device AI) depends on two packages that use native code
and do not compile for the web:

| Package | Shim | Why |
| --- | --- | --- |
| `local_hnsw` | `local_hnsw_stub/` | Vector search used by `flutter_gemma`'s RAG features, which Noggin does not use. |
| `sqlite3` | `sqlite3_stub/` | Native SQLite; Noggin stores data in Supabase, not locally. |

`pubspec.yaml` replaces both with these pure-Dart shims through
`dependency_overrides`. Remove the overrides and this folder if
`flutter_gemma` is dropped or its web build stops needing them.
