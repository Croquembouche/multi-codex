#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
SUT="$ROOT/skills/mcodex/scripts/multi-codex"
TMP="$(mktemp -d)"
trap 'rm -rf -- "$TMP"' EXIT

FAKE_CODEX="$TMP/fake-codex"
FAKE_LOG="$TMP/fake.log"

printf '%s\n' \
  '#!/usr/bin/env bash' \
  'set -euo pipefail' \
  'tty_state=0; [[ -t 0 ]] && tty_state=1' \
  'printf "HOME=%s SQLITE=%s TTY=%s ARGS=" "$CODEX_HOME" "$CODEX_SQLITE_HOME" "$tty_state" >>"$FAKE_LOG"' \
  'printf "<%s>" "$@" >>"$FAKE_LOG"' \
  'printf "\n" >>"$FAKE_LOG"' \
  'if [[ "${FAKE_FAIL_LOGIN:-0}" == 1 && "$*" == *"login"* && "$*" != *"login status"* ]]; then exit 17; fi' \
  'if [[ -n "${FAKE_FAIL_STATUS_ACCOUNT:-}" && "$*" == *"login status"* && "$CODEX_HOME" == */"$FAKE_FAIL_STATUS_ACCOUNT" ]]; then exit 18; fi' \
  'if [[ "$*" == *"login status"* ]]; then printf "Logged in with test credentials\n"; fi' \
  'is_resume=0' \
  'for arg in "$@"; do [[ "$arg" == resume ]] && is_resume=1; done' \
  'if [[ "${FAKE_TRIGGER_HANDOFF:-0}" == 1 && "$is_resume" -eq 0 && "$*" != *"login status"* ]]; then' \
  '  export CODEX_THREAD_ID="${FAKE_THREAD_ID:?}"' \
  '  "$SUT" use work' \
  '  MULTICODEX_NOTIFY_DELAY=0 "$SUT" _notify "{}"' \
  '  trap "exit 0" TERM' \
  '  while :; do sleep 0.05; done' \
  'fi' \
  >"$FAKE_CODEX"
chmod 755 "$FAKE_CODEX"

run() {
  MULTICODEX_HOME="$TMP/state" \
  MULTICODEX_SHARED_HOME="$TMP/shared-codex" \
  MULTICODEX_CODEX_BIN="$FAKE_CODEX" \
  MULTICODEX_NOTIFY_DELAY=0 \
  SUT="$SUT" \
  FAKE_LOG="$FAKE_LOG" \
    "$SUT" "$@"
}

assert_contains() {
  local haystack="$1" needle="$2"
  [[ "$haystack" == *"$needle"* ]] || {
    printf 'Expected output to contain: %s\nActual output: %s\n' "$needle" "$haystack" >&2
    exit 1
  }
}

output="$(run list)"
assert_contains "$output" 'No accounts configured.'
[[ ! -e "$TMP/state" ]]

run add personal --no-login >/dev/null
[[ "$(run current)" == 'personal' ]]
[[ "$(<"$TMP/state/.gitignore")" == $'*\n!.gitignore' ]]
[[ -L "$TMP/state/accounts/personal/sessions" ]]
[[ "$(cd -P "$TMP/state/accounts/personal/sessions" && pwd)" == "$TMP/shared-codex/sessions" ]]
[[ -L "$TMP/state/accounts/personal/archived_sessions" ]]
[[ -L "$TMP/state/accounts/personal/shell_snapshots" ]]

run add work --no-login >/dev/null
[[ "$(run current)" == 'work' ]]
output="$(run list)"
assert_contains "$output" '  personal'
assert_contains "$output" '* work'

run personal >/dev/null
[[ "$(run current)" == 'personal' ]]

run use personal >/dev/null
[[ "$(stat -c '%a' "$TMP/state")" == '700' ]]
[[ "$(stat -c '%a' "$TMP/state/accounts/personal")" == '700' ]]
[[ "$(stat -c '%a' "$TMP/state/current")" == '600' ]]
run run -- exec 'test prompt'
last_line="$(tail -n 1 "$FAKE_LOG")"
assert_contains "$last_line" "HOME=$TMP/state/accounts/personal"
assert_contains "$last_line" "SQLITE=$TMP/shared-codex"
assert_contains "$last_line" '<-c><cli_auth_credentials_store="file">'
assert_contains "$last_line" "<sqlite_home=\"$TMP/shared-codex\"><exec><test prompt>"

run with work -- login status >/dev/null
last_line="$(tail -n 1 "$FAKE_LOG")"
assert_contains "$last_line" "HOME=$TMP/state/accounts/work"

output="$(run status --all)"
assert_contains "$output" '[personal]'
assert_contains "$output" '[work]'

mkdir -p "$TMP/state/accounts/legacy/sessions/2026/07/16"
mkdir -p "$TMP/state/accounts/legacy/archived_sessions"
mkdir -p "$TMP/state/accounts/legacy/shell_snapshots"
printf 'legacy-session\n' >"$TMP/state/accounts/legacy/sessions/2026/07/16/rollout-test.jsonl"
run use legacy >/dev/null
[[ -L "$TMP/state/accounts/legacy/sessions" ]]
[[ "$(<"$TMP/shared-codex/sessions/2026/07/16/rollout-test.jsonl")" == 'legacy-session' ]]

run use personal >/dev/null
if FAKE_TRIGGER_HANDOFF=1 \
  FAKE_FAIL_STATUS_ACCOUNT='work' \
  FAKE_THREAD_ID='019f6ca7-be18-7840-8f1a-4e21f81f9a40' \
    run run >/dev/null 2>&1; then
  printf 'Handoff to a logged-out account unexpectedly succeeded.\n' >&2
  exit 1
fi
[[ "$(run current)" == 'personal' ]]

FAKE_TRIGGER_HANDOFF=1 \
FAKE_THREAD_ID='019f6ca7-be18-7840-8f1a-4e21f81f9a40' \
  run run >/dev/null
handoff_lines="$(tail -n 3 "$FAKE_LOG")"
assert_contains "$handoff_lines" "HOME=$TMP/state/accounts/personal"
assert_contains "$handoff_lines" "HOME=$TMP/state/accounts/work"
assert_contains "$handoff_lines" "SQLITE=$TMP/shared-codex"
assert_contains "$handoff_lines" '<login><status>'
assert_contains "$handoff_lines" '<resume><019f6ca7-be18-7840-8f1a-4e21f81f9a40>'
assert_contains "$handoff_lines" '_notify'
if [[ -t 0 ]]; then
  assert_contains "$handoff_lines" 'TTY=1'
fi
[[ "$(run current)" == 'work' ]]

output="$(run logout work)"
assert_contains "$output" 'Logged out account work.'
[[ -d "$TMP/state/accounts/work" ]]
last_line="$(tail -n 1 "$FAKE_LOG")"
assert_contains "$last_line" "HOME=$TMP/state/accounts/work"
assert_contains "$last_line" '<-c><cli_auth_credentials_store="file">'
assert_contains "$last_line" '<logout>'

run login work --device-auth >/dev/null
[[ "$(run current)" == 'work' ]]
last_line="$(tail -n 1 "$FAKE_LOG")"
assert_contains "$last_line" '<-c><cli_auth_credentials_store="file">'
assert_contains "$last_line" '<login><--device-auth>'

if run remove work </dev/null >/dev/null 2>&1; then
  printf 'Non-interactive removal unexpectedly skipped confirmation.\n' >&2
  exit 1
fi
[[ -d "$TMP/state/accounts/work" ]]

run remove work --yes >/dev/null
[[ ! -e "$TMP/state/accounts/work" ]]
[[ ! -e "$TMP/state/current" ]]
[[ -f "$TMP/shared-codex/sessions/2026/07/16/rollout-test.jsonl" ]]
last_line="$(tail -n 1 "$FAKE_LOG")"
assert_contains "$last_line" "HOME=$TMP/state/accounts/work"
assert_contains "$last_line" '<-c><cli_auth_credentials_store="file">'
assert_contains "$last_line" '<logout>'
output="$(run list)"
assert_contains "$output" '  personal'

if CODEX_HOME="$TMP/state/accounts/personal" \
  MULTICODEX_HOME="$TMP/state" \
  MULTICODEX_CODEX_BIN="$FAKE_CODEX" \
  FAKE_LOG="$FAKE_LOG" \
    "$SUT" remove personal --yes >/dev/null 2>&1; then
  printf 'Removal of the active Codex home unexpectedly succeeded.\n' >&2
  exit 1
fi
[[ -d "$TMP/state/accounts/personal" ]]

if MULTICODEX_HOME="$TMP/state" \
  MULTICODEX_CODEX_BIN="$FAKE_CODEX" \
  FAKE_LOG="$FAKE_LOG" \
  FAKE_FAIL_LOGIN=1 \
    "$SUT" login failing >/dev/null 2>&1; then
  printf 'Failed login unexpectedly returned success.\n' >&2
  exit 1
fi

output="$(run shell-init bash)"
assert_contains "$output" 'mcx()'
assert_contains "$output" 'codex()'

if run add '../invalid' --no-login >/dev/null 2>&1; then
  printf 'Invalid account name unexpectedly succeeded.\n' >&2
  exit 1
fi

run install --bin-dir "$TMP/bin" --skills-dir "$TMP/agent-skills" >/dev/null
[[ -x "$TMP/bin/multi-codex" ]]
[[ "$("$TMP/bin/multi-codex" version)" == 'multi-codex 0.4.0' ]]
[[ -f "$TMP/agent-skills/mcodex/SKILL.md" ]]
[[ -f "$TMP/agent-skills/mcodex/agents/openai.yaml" ]]
[[ -x "$TMP/agent-skills/mcodex/scripts/multi-codex" ]]
grep -q '^name: mcodex$' "$TMP/agent-skills/mcodex/SKILL.md"
grep -q '^  allow_implicit_invocation: false$' "$TMP/agent-skills/mcodex/agents/openai.yaml"

printf 'All multi-codex tests passed.\n'
