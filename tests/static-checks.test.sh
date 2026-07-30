#!/usr/bin/env bash
# Static gates: `bash -n` (syntax check) and, when available, `shellcheck`
# over scripts/atelier-neon and every tests/*.test.sh. If shellcheck is not
# installed on the host, that portion is skipped with a clear message rather
# than failing the suite.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT_LOCAL="${REPO_ROOT:-${SCRIPT_DIR}/..}"
TARGET="${REPO_ROOT_LOCAL}/scripts/atelier-neon"

pass=0
fail=0

check_syntax() {
  local file="$1"
  local desc
  desc="bash -n $(basename "$file")"
  if bash -n "$file" 2>/dev/null; then
    printf 'ok   - %s\n' "$desc"
    pass=$((pass + 1))
  else
    printf 'FAIL - %s\n' "$desc"
    fail=$((fail + 1))
  fi
}

check_syntax "$TARGET"
for f in "$SCRIPT_DIR"/*.test.sh "$SCRIPT_DIR"/run.sh; do
  [ -e "$f" ] || continue
  check_syntax "$f"
done

if command -v shellcheck >/dev/null 2>&1; then
  check_shellcheck() {
    local file="$1"
    local desc
    desc="shellcheck $(basename "$file")"
    if shellcheck "$file"; then
      printf 'ok   - %s\n' "$desc"
      pass=$((pass + 1))
    else
      printf 'FAIL - %s\n' "$desc"
      fail=$((fail + 1))
    fi
  }
  check_shellcheck "$TARGET"
  for f in "$SCRIPT_DIR"/*.test.sh "$SCRIPT_DIR"/run.sh; do
    [ -e "$f" ] || continue
    check_shellcheck "$f"
  done
else
  printf 'SKIP - shellcheck not installed on this host\n'
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
