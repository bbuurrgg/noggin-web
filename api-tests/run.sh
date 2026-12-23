#!/usr/bin/env bash
# Runs the REST API tests on a local Supabase, against the API Edge Function
# (supabase/functions/api) and against web/api.php, the public address that
# forwards to it. CI runs this script; run it locally the same way:
#
#   supabase start            # once
#   bash api-tests/run.sh     # or: bash api-tests/run.sh function|php
#
# PHP runs from `php` on the PATH, or in the official php:8.3-cli Docker
# image when PHP is not installed.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
which_apis="${1:-both}"
php_port=8088
log_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/noggin-api-tests"
mkdir -p "$log_dir"

eval "$(supabase status -o env | grep -E '^(API_URL|ANON_KEY|SERVICE_ROLE_KEY)=')"
if [[ -z "${API_URL:-}" || -z "${SERVICE_ROLE_KEY:-}" ]]; then
  echo "Local Supabase is not running: run 'supabase start' first." >&2
  exit 1
fi
export SUPABASE_URL="$API_URL" SUPABASE_ANON_KEY="$ANON_KEY" SUPABASE_SERVICE_ROLE_KEY="$SERVICE_ROLE_KEY"
function_url="$API_URL/functions/v1/api"
# Only for these tests: the forwarder and the function share it.
proxy_secret="local-test-proxy-secret"

functions_pid=""
php_pid=""
php_container=""
cleanup() {
  [[ -n "$functions_pid" ]] && kill "$functions_pid" 2>/dev/null || true
  [[ -n "$php_pid" ]] && kill "$php_pid" 2>/dev/null || true
  [[ -n "$php_container" ]] && docker stop "$php_container" >/dev/null 2>&1 || true
}
trap cleanup EXIT

wait_for() {
  for _ in $(seq 1 120); do
    curl -sf "$1/api/v1/health" >/dev/null && return 0
    sleep 0.5
  done
  echo "The API at $1 did not start." >&2
  return 1
}

start_function() {
  # Links to stored files must use the address clients use, not the one the
  # function reaches Supabase on inside Docker.
  printf 'NOGGIN_PUBLIC_URL=%s\nNOGGIN_PROXY_SECRET=%s\n' "$API_URL" "$proxy_secret" >"$log_dir/functions.env"
  supabase functions serve api --env-file "$log_dir/functions.env" >"$log_dir/function.log" 2>&1 &
  functions_pid=$!
  # `supabase start` already serves the functions; wait until `functions
  # serve` has replaced that runtime, or the health check below could be
  # answered by the old one just before it goes away.
  for _ in $(seq 1 240); do
    grep -q "Serving functions on" "$log_dir/function.log" && break
    sleep 0.5
  done
  wait_for "$function_url"
}

start_php() {
  if command -v php >/dev/null; then
    NOGGIN_API_URL="$function_url" NOGGIN_PROXY_SECRET="$proxy_secret" \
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
      -e NOGGIN_API_URL="${function_url/127.0.0.1/host.docker.internal}" \
      -e NOGGIN_PROXY_SECRET="$proxy_secret" \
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

# The forwarder needs the function, so it is served for both runs.
start_function
if [[ "$which_apis" == both || "$which_apis" == function ]]; then
  run "Edge Function" "$function_url" function
fi
if [[ "$which_apis" == both || "$which_apis" == php ]]; then
  start_php
  run "PHP forwarder" "http://127.0.0.1:$php_port" php
fi
exit $status
