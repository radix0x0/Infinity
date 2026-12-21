#!/usr/bin/env bash
# Controlled recursive process-creation demonstration (fork-bomb mechanics)
# for studying exponential growth and ulimit/cgroup task-limit defenses.

set -euo pipefail

MAX_SPAWNS=5
MAX_DEPTH=""
DELAY="0.5"
FACTOR=2
ULIMIT_N=""
TERMINAL=""
DRY_RUN=false
CONFIRM=false
STATE_DIR=""

SUPPORTED_TERMINALS=(konsole gnome-terminal xterm terminator alacritty)

usage() {
    cat <<'EOF'
Usage: infiniteterminal.sh [OPTIONS]

Controlled demonstration of recursive process creation (fork-bomb mechanics)
and process-limit defenses (ulimit -u and cgroup pids.max).
For safety, actual spawning requires --confirm; otherwise use --dry-run to inspect behavior.

Each spawned process launches the target command/terminal and recursively spawns
--factor child processes that do the same, bounded by --max-spawns (and --max-depth).

Options:
  -h, --help            Show this help message and exit
      --dry-run         Show pre-flight ulimit/cgroup checks and planned recursion tree
      --max-spawns N    Maximum total number of processes to spawn (default: 5)
      --max-depth N     Maximum recursion depth, non-negative integer (default: unlimited)
      --factor N        Child processes spawned per process, integer >= 2 (default: 2)
      --delay SEC       Delay in seconds before each process forks children (default: 0.5)
      --ulimit N        Apply ulimit -u N (RLIMIT_NPROC) before recursive spawning
      --terminal NAME   Terminal emulator or command to run per node (default: auto-detect)
      --confirm         Required acknowledgement to actually spawn processes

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

read_cgroup_pids_limits() {
    local cg_rel=""
    local cg_dir=""
    local pids_max="unavailable"
    local pids_cur="unavailable"

    if [[ -r /proc/self/cgroup ]]; then
        cg_rel=$(awk -F: '$2 == "" || $2 ~ /pids/ { print $3; exit }' /proc/self/cgroup 2>/dev/null || true)
        if [[ -n "$cg_rel" ]]; then
            if [[ -d "/sys/fs/cgroup${cg_rel}" ]]; then
                cg_dir="/sys/fs/cgroup${cg_rel}"
            elif [[ -d "/sys/fs/cgroup/pids${cg_rel}" ]]; then
                cg_dir="/sys/fs/cgroup/pids${cg_rel}"
            fi
        fi
        if [[ -n "$cg_dir" ]]; then
            [[ -r "$cg_dir/pids.max" ]] && pids_max=$(<"$cg_dir/pids.max")
            [[ -r "$cg_dir/pids.current" ]] && pids_cur=$(<"$cg_dir/pids.current")
        fi
    fi

    printf '%s %s\n' "$pids_max" "$pids_cur"
}

inspect_process_limits() {
    local ulimit_u
    local current_user
    local proc_count
    local cgroup_info
    local cgroup_pids_max
    local cgroup_pids_cur

    ulimit_u=$(ulimit -u 2>/dev/null || printf 'unknown')
    current_user="${USER:-$(id -un)}"
    proc_count=$(ps -u "$current_user" -o pid= 2>/dev/null | wc -l | tr -d ' ' || printf 'unknown')
    cgroup_info=$(read_cgroup_pids_limits)
    cgroup_pids_max="${cgroup_info%% *}"
    cgroup_pids_cur="${cgroup_info#* }"

    printf '[pre-flight] user=%s current_processes=%s ulimit_u=%s cgroup_pids_max=%s cgroup_pids_current=%s\n' \
        "$current_user" "$proc_count" "$ulimit_u" "$cgroup_pids_max" "$cgroup_pids_cur"
}

require_arg() {
    local flag="$1"
    if [[ $# -lt 2 || -z "${2:-}" ]]; then
        printf 'Error: %s requires a non-empty argument.\n' "$flag" >&2
        exit 2
    fi
}

cleanup_state_dir() {
    if [[ -n "$STATE_DIR" && -d "$STATE_DIR" ]]; then
        rm -rf "$STATE_DIR"
    fi
}

current_pid() {
    if [[ -n "${BASHPID:-}" ]]; then
        printf '%s\n' "$BASHPID"
    else
        sh -c 'echo "$PPID"'
    fi
}

claim_spawn_slot() {
    local count=0
    while ! mkdir "$STATE_DIR/lock" 2>/dev/null; do
        sleep 0.01 2>/dev/null || true
    done
    if [[ -f "$STATE_DIR/count" ]]; then
        count=$(<"$STATE_DIR/count")
    fi
    if (( count >= MAX_SPAWNS )); then
        rmdir "$STATE_DIR/lock" 2>/dev/null || true
        return 1
    fi
    count=$(( count + 1 ))
    printf '%s\n' "$count" >"$STATE_DIR/count"
    rmdir "$STATE_DIR/lock" 2>/dev/null || true
    printf '%s\n' "$count"
    return 0
}

simulate_dry_run_tree() {
    local -a queue_depth=(0)
    local -a queue_parent=("root")
    local idx=0
    local spawned=0
    local next_id=1
    local depth parent node_id i

    while (( idx < ${#queue_depth[@]} && spawned < MAX_SPAWNS )); do
        depth="${queue_depth[$idx]}"
        parent="${queue_parent[$idx]}"
        idx=$(( idx + 1 ))

        if [[ -n "$MAX_DEPTH" ]] && (( depth > MAX_DEPTH )); then
            continue
        fi

        spawned=$(( spawned + 1 ))
        node_id="$next_id"
        next_id=$(( next_id + 1 ))
        printf '[dry-run] (%d/%d) depth=%d node=%d parent=%s: would launch %s and fork %d child(ren)\n' \
            "$spawned" "$MAX_SPAWNS" "$depth" "$node_id" "$parent" "$TERMINAL" "$FACTOR"

        if [[ -z "$MAX_DEPTH" ]] || (( depth < MAX_DEPTH )); then
            for ((i = 1; i <= FACTOR; i++)); do
                queue_depth+=("$(( depth + 1 ))")
                queue_parent+=("node-$node_id")
            done
        fi
    done
}

spawn_recursive() {
    local depth="$1"
    local parent_pid="$2"
    local my_pid
    local slot
    local i
    local -a child_pids=()

    if [[ -n "$MAX_DEPTH" ]] && (( depth > MAX_DEPTH )); then
        return 0
    fi

    if ! slot=$(claim_spawn_slot); then
        return 0
    fi

    my_pid=$(current_pid)
    printf '[run] (%s/%s) depth=%d pid=%s ppid=%s: launching %s\n' \
        "$slot" "$MAX_SPAWNS" "$depth" "$my_pid" "$parent_pid" "$TERMINAL"

    "$TERMINAL" >/dev/null 2>&1 &

    if [[ -n "$MAX_DEPTH" ]] && (( depth >= MAX_DEPTH )); then
        wait || true
        return 0
    fi

    if [[ "$DELAY" != "0" ]]; then
        sleep "$DELAY"
    fi

    for ((i = 1; i <= FACTOR; i++)); do
        if ( spawn_recursive "$(( depth + 1 ))" "$my_pid" ) & then
            child_pids+=("$!")
        else
            printf '[limit] fork failed at depth=%d pid=%s (ulimit -u or cgroup pids.max reached)\n' \
                "$depth" "$my_pid" >&2
            break
        fi
    done

    if (( ${#child_pids[@]} > 0 )); then
        wait "${child_pids[@]}" || true
    fi
    wait || true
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
        --max-depth)
            require_arg "$1" "${2:-}"
            if ! [[ "$2" =~ ^[0-9]+$ ]]; then
                printf 'Error: --max-depth must be a non-negative integer, got: %s\n' "$2" >&2
                exit 2
            fi
            MAX_DEPTH="$2"
            shift 2
            ;;
        --factor)
            require_arg "$1" "${2:-}"
            if ! [[ "$2" =~ ^[2-9][0-9]*$|^1[0-9]+$ ]]; then
                printf 'Error: --factor must be an integer >= 2, got: %s\n' "$2" >&2
                exit 2
            fi
            FACTOR="$2"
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
        --ulimit)
            require_arg "$1" "${2:-}"
            if ! [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
                printf 'Error: --ulimit must be a positive integer, got: %s\n' "$2" >&2
                exit 2
            fi
            ULIMIT_N="$2"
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

if [[ -n "$ULIMIT_N" ]]; then
    if ulimit -u "$ULIMIT_N" 2>/dev/null; then
        printf '[limit] Applied ulimit -u %s\n' "$ULIMIT_N"
    else
        printf 'Error: Failed to apply ulimit -u %s (may exceed hard limit).\n' "$ULIMIT_N" >&2
        exit 1
    fi
fi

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
        printf '[dry-run] Would require --terminal NAME or an installed emulator; max_spawns=%s factor=%s delay=%ss mode=recursive\n' \
            "$MAX_SPAWNS" "$FACTOR" "$DELAY"
    else
        printf '[dry-run] terminal=%s max_spawns=%s max_depth=%s factor=%s delay=%ss mode=recursive\n' \
            "$TERMINAL" "$MAX_SPAWNS" "${MAX_DEPTH:-unlimited}" "$FACTOR" "$DELAY"
        simulate_dry_run_tree
    fi
    exit 0
fi

if [[ "$CONFIRM" != true ]]; then
    printf 'Safety check: --confirm is required to actually spawn %s recursive process(es).\n' \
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

STATE_DIR=$(mktemp -d)
trap cleanup_state_dir EXIT

printf '[run] Starting recursive process creation (max_spawns=%s, max_depth=%s, factor=%s, delay=%ss, cmd=%s)\n' \
    "$MAX_SPAWNS" "${MAX_DEPTH:-unlimited}" "$FACTOR" "$DELAY" "$TERMINAL"

spawn_recursive 0 "$$"
