# REST API tests

End-to-end tests for the REST API, the Edge Function in
`supabase/functions/api`. The same tests run twice: against the function, and
through `web/api.php`, the public address that forwards to it. CI runs them
on every push.

| File | What it covers |
| --- | --- |
| `access.test.mjs` | Who may read and write, route by route: owner, editor, viewer, outsider, a key limited to another board, a read-only key, a viewer's key |
| `items.test.mjs` | Item and stage rules through the API: default stage, stage by id or name, parents |
| `resolve.test.mjs` | The done stage, `is_done` and `ready_to_resolve`, resolving, the stage filter, comment rules |
| `keys.test.mjs` | API keys: limits and `429`, expiry, revoked keys, the activity log, search text |
| `attachments.test.mjs` | Private attachments: uploads, signed links, the same-board rule, upload errors |
| `support.mjs` | Helpers: users, boards, members and keys for each test, and the `api()` call |

Each run creates its own users and boards, so tests can run again on the
same database without a reset.

## Running them

Needs Docker, the Supabase CLI and Node. PHP is optional: without it the
script runs the forwarder in the official `php:8.3-cli` Docker image. The
script serves the function itself with `supabase functions serve`.

```sh
supabase start
bash api-tests/run.sh            # the function, then the forwarder
bash api-tests/run.sh function   # or just one
bash api-tests/run.sh php
```

To run one file against a function you are serving yourself:

```sh
API_BASE=http://127.0.0.1:54321/functions/v1/api SUPABASE_URL=... \
SUPABASE_ANON_KEY=... SUPABASE_SERVICE_ROLE_KEY=... node --test api-tests/resolve.test.mjs
```

If uploads fail locally with `database error, code: 42P10`, the Storage
container is older than the storage schema (linking the CLI to a project
pins newer service versions). `supabase stop && supabase start` brings them
back in step.

The service-role key is used only to set up test data, never sent to the
APIs as a caller.

## Adding a test

A new or changed route gets a test here for the allowed case and the refused
case. A new route also gets a row in the `reads` or `writes` table in
`access.test.mjs`, which checks it for every kind of caller.
