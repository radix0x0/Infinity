#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
TARGET="$REPO_ROOT/infiniteterminal.sh"

pass() {
    printf 'PASS: %s\n' "$1"
}

fail() {
    printf 'FAIL: %s\n' "$1" >&2
    exit 1
}

# 1. Syntax check
bash -n "$TARGET" || fail "bash -n syntax check"
pass "bash -n syntax check"

# 2. --help exits 0 and prints usage
help_out=$("$TARGET" --help)
if [[ "$help_out" == *"Usage:"* && "$help_out" == *"--dry-run"* && "$help_out" == *"--confirm"* && "$help_out" == *"--ulimit"* ]]; then
    pass "--help prints usage and flags"
else
    fail "--help output missing expected sections"
fi

# 3. --dry-run exits 0, performs pre-flight ulimit/cgroup inspection, and simulates recursive tree
dry_out=$("$TARGET" --dry-run --max-spawns 7 --factor 2 --delay 0 --terminal bash)
if [[ "$dry_out" == *"[pre-flight]"* && "$dry_out" == *"ulimit_u="* && "$dry_out" == *"cgroup_pids_max="* \
    && "$dry_out" == *"mode=recursive"* \
    && "$dry_out" == *"[dry-run] (1/7) depth=0 node=1 parent=root:"* \
    && "$dry_out" == *"depth=1 node=2 parent=node-1:"* \
    && "$dry_out" == *"depth=2"* \
    && "$dry_out" == *"[dry-run] (7/7)"* ]]; then
    pass "--dry-run runs pre-flight inspection and simulates recursive tree"
else
    fail "--dry-run output unexpected: $dry_out"
fi

# 4. --dry-run respects --max-depth and --factor
depth_out=$("$TARGET" --dry-run --max-spawns 20 --max-depth 1 --factor 3 --delay 0 --terminal bash)
if [[ "$depth_out" == *"factor=3"* \
    && "$depth_out" == *"max_depth=1"* \
    && "$depth_out" == *"[dry-run] (4/20) depth=1"* \
    && "$depth_out" != *"depth=2"* ]]; then
    pass "--dry-run respects --max-depth and --factor"
else
    fail "--dry-run with --max-depth 1 --factor 3 output unexpected: $depth_out"
fi

# 5. --dry-run also works without --terminal even if no GUI terminal is in PATH
dry_auto_out=$(PATH="/usr/bin:/bin" "$TARGET" --dry-run --max-spawns 2)
if [[ "$dry_auto_out" == *"[pre-flight]"* && "$dry_auto_out" == *"[dry-run]"* ]]; then
    pass "--dry-run succeeds cleanly without GUI terminal in PATH"
else
    fail "--dry-run without GUI terminal failed: $dry_auto_out"
fi

# 6. --confirm with benign command ("true") executes true recursive process creation
run_out=$("$TARGET" --confirm --max-spawns 7 --factor 2 --delay 0 --terminal true)
if [[ "$run_out" == *"[run] (1/7) depth=0"* \
    && "$run_out" == *"depth=1"* \
    && "$run_out" == *"depth=2"* \
    && "$run_out" == *"[run] (7/7)"* ]]; then
    pass "--confirm executes bounded recursive process creation across depths 0..2"
else
    fail "--confirm recursive execution output unexpected: $run_out"
fi

# 7. --ulimit applies ulimit -u in dry-run when within hard limit
cur_ulimit=$(ulimit -u 2>/dev/null || true)
if [[ "$cur_ulimit" =~ ^[0-9]+$ ]]; then
    ulimit_out=$("$TARGET" --dry-run --ulimit "$cur_ulimit" --max-spawns 3 --terminal bash)
    if [[ "$ulimit_out" == *"[limit] Applied ulimit -u $cur_ulimit"* ]]; then
        pass "--ulimit applies ulimit -u cap"
    else
        fail "--ulimit output unexpected: $ulimit_out"
    fi
fi

# 8. Without --confirm or --dry-run, script refuses to spawn
if "$TARGET" >/dev/null 2>&1; then
    fail "expected non-zero exit when --confirm is omitted"
else
    pass "refuses to spawn without --confirm"
fi

# 9. Invalid flags and invalid values exit non-zero
if "$TARGET" --unknown-flag >/dev/null 2>&1; then
    fail "expected non-zero exit on --unknown-flag"
else
    pass "rejects unknown flag"
fi

if "$TARGET" --max-spawns 0 >/dev/null 2>&1; then
    fail "expected non-zero exit on --max-spawns 0"
else
    pass "rejects non-positive --max-spawns"
fi

if "$TARGET" --max-depth -1 >/dev/null 2>&1; then
    fail "expected non-zero exit on --max-depth -1"
else
    pass "rejects negative --max-depth"
fi

if "$TARGET" --factor 1 >/dev/null 2>&1; then
    fail "expected non-zero exit on --factor 1"
else
    pass "rejects --factor less than 2"
fi

if "$TARGET" --delay -1 >/dev/null 2>&1; then
    fail "expected non-zero exit on --delay -1"
else
    pass "rejects negative --delay"
fi

if "$TARGET" --ulimit 0 >/dev/null 2>&1; then
    fail "expected non-zero exit on --ulimit 0"
else
    pass "rejects non-positive --ulimit"
fi

printf 'All tests passed.\n'
