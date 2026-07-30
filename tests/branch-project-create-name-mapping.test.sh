#!/usr/bin/env bash
#
# Regression test for task #46: scripts/atelier-neon documents `branch-create
# [name]` and `project-create [--yes] [name]` with the name as a bare
# positional, but neonctl itself rejects a positional there — only `--name
# <name>` is accepted (`neonctl branches create my-slug` errors with "Unknown
# command: my-slug"). The fix adds `_map_name_positional`, which maps a
# LEADING bare positional into `--name`, leaves an already-explicit --name /
# --name=value untouched, and never mistakes a flag's separate-value argument
# (e.g. `--parent main`) for the name.
#
# Hermetic: this test NEVER invokes the real neonctl, pnpm dlx, or the
# network. A stub `neonctl` executable is placed first on PATH; it records
# its own argv (one arg per line) to a capture file and exits 0. All
# assertions are made against that captured argv. NEON_API_KEY is a fake
# stub value; NEON_ENV_FILE points at a path that is guaranteed not to
# exist, so an operator's real .env can never leak into the assertions.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${REPO_ROOT:-${SCRIPT_DIR}/..}/scripts/atelier-neon"

TMPDIR_TEST="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_TEST"' EXIT

STUB_BIN="$TMPDIR_TEST/bin"
mkdir -p "$STUB_BIN"
CAPTURE="$TMPDIR_TEST/capture.txt"

cat > "$STUB_BIN/neonctl" <<'STUB'
#!/usr/bin/env bash
# Test stub: records argv (one per line) instead of talking to Neon.
: > "$NEONCTL_CAPTURE"
for a in "$@"; do printf '%s\n' "$a" >> "$NEONCTL_CAPTURE"; done
exit 0
STUB
chmod +x "$STUB_BIN/neonctl"

# Hermetic environment shared by every case below; individual cases override
# NEON_PROJECT_ID where the scoping behavior is under test.
export PATH="$STUB_BIN:$PATH"
export NEONCTL_CAPTURE="$CAPTURE"
export NEON_API_KEY="stub-key"
export NEON_ENV_FILE="$TMPDIR_TEST/does-not-exist.env"
unset NEON_PROJECT_ID || true

pass=0
fail=0

# captured_argv: print the stub's recorded argv, one arg per line (empty if
# the capture file does not exist, i.e. the stub never ran).
captured_argv() {
  [ -f "$CAPTURE" ] && cat "$CAPTURE"
}

# assert_case <desc> <expected_exit> <expected_argv_newline_separated> -- <wrapper-args...>
# Runs `atelier-neon <wrapper-args...>` with stdin from /dev/null (so
# _confirm_gated's TTY check always takes the non-interactive path) and
# asserts both the wrapper's exit code and the neonctl stub's captured argv.
assert_case() {
  local desc="$1" expected_exit="$2" expected_argv="$3"
  shift 3
  [ "$1" = "--" ] && shift

  rm -f "$CAPTURE"

  local code out
  set +e
  out="$("$TARGET" "$@" </dev/null 2>&1)"
  code=$?
  set -e

  local actual_argv
  actual_argv="$(captured_argv)"

  if [ "$code" -ne "$expected_exit" ]; then
    printf 'FAIL - %s (exit=%d, expected %d; output: %s)\n' "$desc" "$code" "$expected_exit" "$out"
    fail=$((fail + 1))
    return
  fi
  if [ "$actual_argv" != "$expected_argv" ]; then
    printf 'FAIL - %s (argv mismatch)\n      got:      %s\n      expected: %s\n' \
      "$desc" "$(printf '%s' "$actual_argv" | tr '\n' ' ')" "$(printf '%s' "$expected_argv" | tr '\n' ' ')"
    fail=$((fail + 1))
    return
  fi

  printf 'ok   - %s\n' "$desc"
  pass=$((pass + 1))
}

# --- 1. core regression: leading bare positional -> --name ----------------
assert_case "branch-create my-slug maps to --name" 0 \
"branches
create
--name
my-slug" \
  -- branch-create my-slug

# --- 2. core regression: project-create leading bare positional -----------
assert_case "project-create --yes my-slug maps to --name" 0 \
"projects
create
--name
my-slug" \
  -- project-create --yes my-slug

# --- 3. already-explicit --name is passed through, not duplicated ---------
assert_case "branch-create --name my-slug is not duplicated" 0 \
"branches
create
--name
my-slug" \
  -- branch-create --name my-slug

# --- 4. leading positional + trailing flags: both survive -----------------
assert_case "branch-create my-slug --parent main maps name, keeps trailing flags" 0 \
"branches
create
--name
my-slug
--parent
main" \
  -- branch-create my-slug --parent main

# --- 5. flag-with-separate-value first: its value must NOT become the name
assert_case "branch-create --parent main my-slug leaves --parent's value alone" 0 \
"branches
create
--parent
main
my-slug" \
  -- branch-create --parent main my-slug

# --- 6. no args at all: unchanged, and no `set -u` breakage on empty array
assert_case "branch-create with no args stays bare" 0 \
"branches
create" \
  -- branch-create

# --- 7. NEON_PROJECT_ID scoping is preserved alongside the mapped name ----
NEON_PROJECT_ID="proj-123" assert_case "branch-create my-slug with NEON_PROJECT_ID set" 0 \
"branches
create
--name
my-slug
--project-id
proj-123" \
  -- branch-create my-slug

# --- 8a. untouched command: branch-delete stays positional -----------------
assert_case "branch-delete --yes some-branch stays positional" 0 \
"branches
delete
some-branch" \
  -- branch-delete --yes some-branch

# --- 8b. untouched command: connstr stays positional -----------------------
assert_case "connstr somebranch stays positional" 0 \
"connection-string
somebranch" \
  -- connstr somebranch

# --- 9. gating intact: project-create without --yes, non-interactive, must
# fail BEFORE neonctl is ever invoked, and the error must name the resolved
# name.
rm -f "$CAPTURE"
set +e
out9="$("$TARGET" project-create my-slug </dev/null 2>&1)"
code9=$?
set -e
if [ "$code9" -eq 0 ]; then
  printf 'FAIL - project-create my-slug (no --yes, non-interactive) must fail (exit was 0)\n'
  fail=$((fail + 1))
elif [ -f "$CAPTURE" ]; then
  printf 'FAIL - project-create my-slug (no --yes, non-interactive) must not invoke neonctl (capture file exists)\n'
  fail=$((fail + 1))
elif [[ "$out9" != *"my-slug"* ]]; then
  printf 'FAIL - project-create my-slug (no --yes, non-interactive) error message must carry the resolved name "my-slug" (got: %s)\n' "$out9"
  fail=$((fail + 1))
else
  printf 'ok   - project-create my-slug (no --yes, non-interactive) fails before neonctl runs, names "my-slug"\n'
  pass=$((pass + 1))
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
