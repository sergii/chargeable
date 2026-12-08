#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
work="$(mktemp -d)"
pid=""
cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "$pid" ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  if [[ "$status" != 0 && -f "$work/server.log" ]]; then
    cat "$work/server.log"
  fi
  rm -rf "$work"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export RAILS_ENV=test
export PLAYGROUND_BROWSER_ACCEPTANCE=1
export PLAYGROUND_ACCEPTANCE_DB="$work/acceptance.sqlite3"
unset DATABASE_URL PLAYGROUND_WEBHOOK_HOST
export PLAYGROUND_ACCEPTANCE_URL="http://127.0.0.1:39177"

bundle exec puma -e test -b tcp://127.0.0.1:39177 -t 1:1 script/offline_acceptance.ru >"$work/server.log" 2>&1 &
pid=$!
ready=0
for attempt in {1..60}; do
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "Playground server exited before becoming ready" >&2
    exit 1
  fi
  if curl --silent --fail --max-time 2 -u playground:offline-password-123 "$PLAYGROUND_ACCEPTANCE_URL/" >/dev/null; then
    ready=1
    break
  fi
  sleep 1
done
[[ "$ready" == 1 ]] || { echo "Playground readiness failed" >&2; exit 1; }
node spec/browser/acceptance.mjs
