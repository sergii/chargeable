#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
work="$(mktemp -d)"
pid=""
emulator_pid=""
mono_pid=""
cleanup() {
  status=$?
  trap - EXIT
  if [[ -n "$pid" ]]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  if [[ -n "$emulator_pid" ]]; then
    kill "$emulator_pid" 2>/dev/null || true
    wait "$emulator_pid" 2>/dev/null || true
  fi
  if [[ -n "$mono_pid" ]]; then
    kill "$mono_pid" 2>/dev/null || true
    wait "$mono_pid" 2>/dev/null || true
  fi
  if [[ "$status" != 0 && -f "$work/mono.log" ]]; then
    cat "$work/mono.log"
  fi
  if [[ "$status" != 0 && -f "$work/emulator.log" ]]; then
    cat "$work/emulator.log"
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

export CREEM_EMULATOR_CERT="$work/emulator.crt"
export CREEM_EMULATOR_KEY="$work/emulator.key"
export NODE_EXTRA_CA_CERTS="$CREEM_EMULATOR_CERT"
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=127.0.0.1 \
  -addext "subjectAltName=IP:127.0.0.1" -keyout "$CREEM_EMULATOR_KEY" -out "$CREEM_EMULATOR_CERT" >/dev/null 2>&1
node spec/browser/creem-emulator.ts >"$work/emulator.log" 2>&1 &
emulator_pid=$!
emulator_ready=0
for attempt in {1..30}; do
  kill -0 "$emulator_pid" 2>/dev/null || exit 1
  if curl --silent --fail --max-time 2 --cacert "$CREEM_EMULATOR_CERT" https://127.0.0.1:39178/health >/dev/null; then
    emulator_ready=1
    break
  fi
  sleep 1
done
[[ "$emulator_ready" == 1 ]] || { echo "Emulator readiness failed" >&2; exit 1; }

node spec/browser/mono-emulator.ts >"$work/mono.log" 2>&1 &
mono_pid=$!
mono_ready=0
for attempt in {1..30}; do
  kill -0 "$mono_pid" 2>/dev/null || exit 1
  if curl --silent --fail --max-time 2 --cacert "$CREEM_EMULATOR_CERT" https://127.0.0.1:39179/health >/dev/null; then
    mono_ready=1
    break
  fi
  sleep 1
done
[[ "$mono_ready" == 1 ]] || { echo "Mono emulator readiness failed" >&2; exit 1; }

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
node spec/browser/mono-acceptance.mjs
