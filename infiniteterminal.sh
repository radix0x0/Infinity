#!/usr/bin/env bash
# Controlled Linux process-spawning demonstration for studying resource exhaustion
# and ulimit/cgroup defenses.

set -euo pipefail

MAX_SPAWNS=5
DELAY="0.5"
TERMINAL=""
DRY_RUN=false
CONFIRM=false

SUPPORTED_TERMINALS=(konsole gnome-terminal xterm terminator alacritty)

usage() {
    cat <<'EOF'
Usage: infiniteterminal.sh [OPTIONS]

Controlled demonstration of terminal process spawning and process-limit (ulimit -u) inspection.
For safety, actual spawning requires --confirm; otherwise use --dry-run to inspect behavior.

Options:
  -h, --help            Show this help message and exit
      --dry-run         Show pre-flight ulimit checks and planned spawns without launching
      --max-spawns N    Maximum number of terminal processes to spawn (default: 5)
      --delay SEC       Delay in seconds between spawns (default: 0.5)
      --terminal NAME   Terminal emulator binary to use (default: auto-detect)
      --confirm         Required acknowledgement to actually spawn terminal processes

Auto-detected terminals (in priority order):
  konsole, gnome-terminal, xterm, terminator, alacritty
EOF
}

detect_terminal() {
    local term
    for term in "${SUPPORTED_TERMINALS[@]}"; do
        if command -v "$term" >/dev/null 2>&1; then
            printf '%s\n' "$term"
            return 0
        fi
    done
    return 1
}

inspect_process_limits() {
    local ulimit_u
    local current_user
    local proc_count

    ulimit_u=$(ulimit -u 2>/dev/null || printf 'unknown')
    current_user="${USER:-$(id -un)}"
    proc_count=$(ps -u "$current_user" -o pid= 2>/dev/null | wc -l | tr -d ' ' || printf 'unknown')

    printf '[pre-flight] user=%s current_processes=%s ulimit_u=%s\n' \
        "$current_user" "$proc_count" "$ulimit_u"
}

require_arg() {
    local flag="$1"
    if [[ $# -lt 2 || -z "${2:-}" ]]; then
        printf 'Error: %s requires a non-empty argument.\n' "$flag" >&2
        exit 2
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --confirm)
            CONFIRM=true
            shift
            ;;
        --max-spawns)
            require_arg "$1" "${2:-}"
            if ! [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
                printf 'Error: --max-spawns must be a positive integer, got: %s\n' "$2" >&2
                exit 2
            fi
            MAX_SPAWNS="$2"
            shift 2
            ;;
        --delay)
            require_arg "$1" "${2:-}"
            if ! [[ "$2" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
                printf 'Error: --delay must be a non-negative number, got: %s\n' "$2" >&2
                exit 2
            fi
            DELAY="$2"
            shift 2
            ;;
        --terminal)
            require_arg "$1" "${2:-}"
            TERMINAL="$2"
            shift 2
            ;;
        *)
            printf 'Error: Unknown option: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

inspect_process_limits

if [[ -z "$TERMINAL" ]]; then
    if TERMINAL=$(detect_terminal); then
        printf '[pre-flight] detected_terminal=%s\n' "$TERMINAL"
    else
        TERMINAL=""
    fi
fi

if [[ "$DRY_RUN" == true ]]; then
    if [[ -z "$TERMINAL" ]]; then
        printf '[dry-run] No supported terminal emulator found in PATH (checked: %s)\n' \
            "${SUPPORTED_TERMINALS[*]}"
        printf '[dry-run] Would require --terminal NAME or an installed emulator; max_spawns=%s delay=%ss\n' \
            "$MAX_SPAWNS" "$DELAY"
    else
        printf '[dry-run] terminal=%s max_spawns=%s delay=%ss\n' \
            "$TERMINAL" "$MAX_SPAWNS" "$DELAY"
        for ((i = 1; i <= MAX_SPAWNS; i++)); do
            printf '[dry-run] (%d/%d) would launch: %s &\n' "$i" "$MAX_SPAWNS" "$TERMINAL"
        done
    fi
    exit 0
fi

if [[ "$CONFIRM" != true ]]; then
    printf 'Safety check: --confirm is required to actually spawn %s terminal process(es).\n' \
        "$MAX_SPAWNS" >&2
    printf 'Run with --dry-run to preview safely, or pass --confirm to proceed.\n' >&2
    exit 1
fi

if [[ -z "$TERMINAL" ]]; then
    printf 'Error: No supported terminal emulator found in PATH (checked: %s). Pass --terminal NAME.\n' \
        "${SUPPORTED_TERMINALS[*]}" >&2
    exit 1
fi

if ! command -v "$TERMINAL" >/dev/null 2>&1; then
    printf 'Error: Terminal emulator "%s" not found in PATH.\n' "$TERMINAL" >&2
    exit 1
fi

printf '[run] Spawning %s instance(s) of %s (delay=%ss)\n' "$MAX_SPAWNS" "$TERMINAL" "$DELAY"
for ((i = 1; i <= MAX_SPAWNS; i++)); do
    printf '[run] (%d/%d) launching %s\n' "$i" "$MAX_SPAWNS" "$TERMINAL"
    "$TERMINAL" >/dev/null 2>&1 &
    if [[ "$i" -lt "$MAX_SPAWNS" && "$DELAY" != "0" ]]; then
        sleep "$DELAY"
    fi
done
