#!/usr/bin/env bash
# Runs the REST API tests against both APIs (PHP and Node) on a local
# Supabase. CI runs this script; run it locally the same way:
#
#   supabase start            # once
#   (cd mcp-server && npm ci) # once
#   bash api-tests/run.sh     # or: bash api-tests/run.sh php|node
#
# PHP runs from `php` on the PATH, or in the official php:8.3-cli Docker
# image when PHP is not installed.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
which_apis="${1:-both}"
node_port=3999
php_port=8088
log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/noggin-api-tests"
mkdir -p "$log_dir"

eval "$(supabase status -o env | grep -E '^(API_URL|ANON_KEY|SERVICE_ROLE_KEY)=')"
if [[ -z "${API_URL:-}" || -z "${SERVICE_ROLE_KEY:-}" ]]; then
  echo "Local Supabase is not running: run 'supabase start' first." >&2
  exit 1
fi
export SUPABASE_URL="$API_URL" SUPABASE_ANON_KEY="$ANON_KEY" SUPABASE_SERVICE_ROLE_KEY="$SERVICE_ROLE_KEY"

node_pid=""
php_pid=""
php_container=""
cleanup() {
  [[ -n "$node_pid" ]] && kill "$node_pid" 2>/dev/null || true
  [[ -n "$php_pid" ]] && kill "$php_pid" 2>/dev/null || true
  [[ -n "$php_container" ]] && docker stop "$php_container" >/dev/null 2>&1 || true
}
trap cleanup EXIT

wait_for() {
  for _ in $(seq 1 60); do
    curl -sf "$1/api/v1/health" >/dev/null && return 0
    sleep 0.5
  done
  echo "The API at $1 did not start." >&2
  return 1
}

start_node() {
  (cd mcp-server && npx tsc)
  PORT=$node_port node mcp-server/dist/api.js >"$log_dir/node.log" 2>&1 &
  node_pid=$!
  wait_for "http://127.0.0.1:$node_port"
}

start_php() {
  if command -v php >/dev/null; then
    php -S "127.0.0.1:$php_port" web/api.php >"$log_dir/php.log" 2>&1 &
    php_pid=$!
  else
    local web_dir="$root/web"
    command -v cygpath >/dev/null && web_dir="$(cygpath -m "$web_dir")"
    php_container="noggin-api-tests-php"
    docker rm -f "$php_container" >/dev/null 2>&1 || true
    MSYS_NO_PATHCONV=1 docker run -d --rm --name "$php_container" -p "127.0.0.1:$php_port:8080" \
      --add-host=host.docker.internal:host-gateway \
      -v "$web_dir:/app:ro" \
      -e SUPABASE_URL="${API_URL/127.0.0.1/host.docker.internal}" \
      -e SUPABASE_SERVICE_ROLE_KEY="$SERVICE_ROLE_KEY" \
      php:8.3-cli php -S 0.0.0.0:8080 /app/api.php >/dev/null
  fi
  wait_for "http://127.0.0.1:$php_port"
}

# Storage restarts after `supabase db reset` and takes a few seconds to
# answer again; wait for it so the upload tests don't see a 502.
for _ in $(seq 1 60); do
  curl -sf "$API_URL/storage/v1/bucket" -H "Authorization: Bearer $SERVICE_ROLE_KEY" \
    -H "apikey: $SERVICE_ROLE_KEY" >/dev/null && break
  sleep 0.5
done

status=0
# On GitHub Actions, failed tests and the server's log become annotations,
# which can be read without opening the job log.
annotate_failures() {
  [[ -n "${GITHUB_ACTIONS:-}" ]] || return 0
  # Each failed test with the first error reported under it.
  awk '/^ *not ok /{sub(/^ *not ok [0-9]+ - /,""); name=$0; next}
       name && /^ *error: /{sub(/^ *error: /,""); print name " -- " $0; name=""}' \
    "$log_dir/$2.tap" | grep -v "was cancelled'\?$" | head -20 | while read -r line; do
    echo "::error title=$1 API test failed::$line"
  done
  if [[ -s "$log_dir/$2.log" ]]; then
    echo "::error title=$1 API server log::$(tail -n 20 "$log_dir/$2.log" | tr '\n' '|')"
  fi
}

run() {
  echo "== $1 API"
  if ! API_BASE="$2" node --test --test-reporter=spec --test-reporter-destination=stdout \
    --test-reporter=tap --test-reporter-destination="$log_dir/$3.tap" 'api-tests/*.test.mjs'; then
    status=1
    annotate_failures "$1" "$3"
  fi
}

if [[ "$which_apis" == both || "$which_apis" == php ]]; then
  start_php
  run PHP "http://127.0.0.1:$php_port" php
fi
if [[ "$which_apis" == both || "$which_apis" == node ]]; then
  start_node
  run Node "http://127.0.0.1:$node_port" node
fi
exit $status
