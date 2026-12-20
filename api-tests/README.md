# REST API tests

End-to-end tests for the two REST APIs (`web/api.php` and
`mcp-server/src/api.ts`). The same tests run against both, so they also prove
the APIs behave the same (build rule 24). CI runs them on every push.

| File | What it covers |
| --- | --- |
| `access.test.mjs` | Who may read and write, route by route: owner, editor, viewer, outsider, a key limited to another board, a read-only key, a viewer's key |
| `items.test.mjs` | Item and stage rules through the API: default stage, stage by id or name, parents |
| `keys.test.mjs` | API keys: limits and `429`, expiry, revoked keys, the activity log, search text |
| `attachments.test.mjs` | Private attachments: uploads, signed links, the same-board rule, upload errors |
| `support.mjs` | Helpers: users, boards, members and keys for each test, and the `api()` call |

Each run creates its own users and boards, so tests can run again on the
same database without a reset.

## Running them

Needs Docker, the Supabase CLI and Node. PHP is optional: without it the
script runs the PHP API in the official `php:8.3-cli` Docker image.

```sh
supabase start
(cd mcp-server && npm ci)
bash api-tests/run.sh        # both APIs
bash api-tests/run.sh php    # or just one
```

To run one file against an API you started yourself:

```sh
API_BASE=http://localhost:3000 SUPABASE_URL=... SUPABASE_ANON_KEY=... \
SUPABASE_SERVICE_ROLE_KEY=... node --test api-tests/access.test.mjs
```

The service-role key is used only to set up test data, never sent to the
APIs as a caller.

## Adding a test

A new or changed route gets a test here for the allowed case and the refused
case. A new route also gets a row in the `reads` or `writes` table in
`access.test.mjs`, which checks it for every kind of caller.
