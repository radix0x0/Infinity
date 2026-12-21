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
if [[ "$help_out" == *"Usage:"* && "$help_out" == *"--dry-run"* && "$help_out" == *"--confirm"* ]]; then
    pass "--help prints usage and flags"
else
    fail "--help output missing expected sections"
fi

# 3. --dry-run exits 0 and performs pre-flight ulimit inspection
dry_out=$("$TARGET" --dry-run --max-spawns 3 --delay 0 --terminal bash)
if [[ "$dry_out" == *"[pre-flight]"* && "$dry_out" == *"ulimit_u="* && "$dry_out" == *"[dry-run] (3/3)"* ]]; then
    pass "--dry-run runs pre-flight inspection and simulates 3 spawns"
else
    fail "--dry-run output unexpected: $dry_out"
fi

# 4. --dry-run also works without --terminal even if no GUI terminal is in PATH
dry_auto_out=$(PATH="/usr/bin:/bin" "$TARGET" --dry-run --max-spawns 2)
if [[ "$dry_auto_out" == *"[pre-flight]"* && "$dry_auto_out" == *"[dry-run]"* ]]; then
    pass "--dry-run succeeds cleanly without GUI terminal in PATH"
else
    fail "--dry-run without GUI terminal failed: $dry_auto_out"
fi

# 5. Without --confirm or --dry-run, script refuses to spawn
if "$TARGET" >/dev/null 2>&1; then
    fail "expected non-zero exit when --confirm is omitted"
else
    pass "refuses to spawn without --confirm"
fi

# 6. Invalid flags and invalid values exit non-zero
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

if "$TARGET" --delay -1 >/dev/null 2>&1; then
    fail "expected non-zero exit on --delay -1"
else
    pass "rejects negative --delay"
fi

printf 'All tests passed.\n'
