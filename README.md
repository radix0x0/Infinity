<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./assets/banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="./assets/banner-light.svg">
    <img alt="Infinity Lab" src="./assets/banner-dark.svg" width="100%">
  </picture>
</div>

# Infinity - Linux Process Exhaustion & Fork-Bomb Defense Lab

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/radix0x0/Infinity/actions/workflows/ci.yml/badge.svg)](.github/workflows/ci.yml)
[![Shell: Bash](https://img.shields.io/badge/Shell-Bash-4EAA25.svg)](infiniteterminal.sh)

An educational security demonstration exploring **Linux process exhaustion**, **fork-bomb mechanics**, and how **`ulimit` / systemd / cgroup** controls mitigate Denial-of-Service (DoS) attacks caused by exponential process spawning.

> [!WARNING]
> **Educational & Defensive Use Only.** Uncontrolled recursive process creation causes exponential growth (`1, factor, factor^2, ...`) that can exhaust PIDs and memory, freezing an unprotected host. `infiniteterminal.sh` implements true recursive process spawning where each process forks `--factor` children, while defaulting to safe bounds (`--max-spawns 5 --factor 2`), performing pre-flight `ulimit -u` and cgroup `pids.max` inspection, and requiring `--confirm` before launching any process.

---


## Live Dry-Run & Safety Preview

<p align="center">
  <img src="./assets/demo-preview.svg" alt="Infinity Lab - Live Dry-Run & Safety Preview" width="100%">
</p>

## What Is a Fork Bomb?

A **fork bomb** is a denial-of-service (DoS) pattern caused by **uncontrolled recursive process creation**: a process starts two or more child processes, and each child executes the exact same routine, starting additional child processes of its own.

Because every generation multiplies by the branching factor (`1, k, k^2, k^3, ...`), process count grows **exponentially** rather than linearly until the host's kernel process table (`pid_max`), per-user process quota (`RLIMIT_NPROC` / `ulimit -u`), or cgroup task limit (`pids.max`) is exhausted:

1. **PID / Task-Struct Exhaustion**: Every spawned process allocates kernel `task_struct` memory and consumes a PID slot.
2. **CPU & Context-Switch Thrashing**: Thousands of runnable processes starve interactive shells, preventing administrators from even spawning `kill` or `pkill`.
3. **Memory & OOM Pressure**: GUI terminal emulators allocate significant RSS per window, accelerating swap thrashing and OOM-killer invocation.

### What This Lab Implements

To demonstrate fork-bomb mechanics safely without locking up your machine, [`infiniteterminal.sh`](infiniteterminal.sh) implements **bounded recursive process creation** (`spawn_recursive`) paired with resource-limit inspection:

- **True Recursive Branching**: Each spawned process launches the target command/terminal and recursively forks `--factor` child processes that run the same function.
- **Safety Bounds**: Total spawns across the recursion tree are atomically capped via `--max-spawns` (default `5`), optionally bounded by `--max-depth`, and require explicit `--confirm` acknowledgement.
- **Limit Inspection & Enforcement**: Pre-flight checks report `ulimit -u` and Linux cgroup `pids.max` / `pids.current`, while `--ulimit N` lets you apply a `RLIMIT_NPROC` cap before recursion begins and observe fork failures gracefully.
- **Safe Simulation**: `--dry-run` prints the planned recursion tree (`depth=0, 1, 2, ...`) without spawning any child processes.

---

## Quick Start

Inspect your current process limits safely with `--dry-run` (no processes are spawned):

```bash
chmod +x infiniteterminal.sh
./infiniteterminal.sh --help
./infiniteterminal.sh --dry-run --max-spawns 7 --factor 2 --delay 0.5
```

To run a bounded exponential demonstration in a disposable VM or lab environment:

```bash
./infiniteterminal.sh --confirm --max-spawns 7 --factor 2 --delay 1
```

### CLI Options

| Flag | Description | Default |
| :--- | :--- | :--- |
| `-h, --help` | Show usage and exit | - |
| `--dry-run` | Run `ulimit -u` / cgroup pre-flight check and print planned recursion tree | `false` |
| `--max-spawns N` | Maximum total number of processes to launch | `5` |
| `--max-depth N` | Maximum recursion depth (non-negative integer) | Unlimited |
| `--factor N` | Child processes forked per process (`>= 2`) | `2` |
| `--delay SEC` | Delay in seconds before each process forks children | `0.5` |
| `--ulimit N` | Apply `ulimit -u N` (`RLIMIT_NPROC`) before recursive spawning | Unchanged |
| `--terminal NAME` | Terminal emulator or command (`konsole`, `gnome-terminal`, `xterm`, `terminator`, `alacritty`, or custom) | Auto-detected |
| `--confirm` | Required acknowledgement to actually spawn processes | `false` |

---

## Defensive Mitigations (`ulimit` & cgroups)

Protect Linux hosts from unbounded user-space process spawning:

1. **Per-User Process Limits (`ulimit -u` / `RLIMIT_NPROC`)**
   Check your current limit:
   ```bash
   ulimit -u
   ```
   Enforce persistent limits in `/etc/security/limits.conf`:
   ```text
   * soft nproc 512
   * hard nproc 1024
   ```

2. **systemd `TasksMax` (cgroup `pids` controller)**
   Limit the total tasks a user slice or service can create:
   ```ini
   [Slice]
   TasksMax=512
   ```
   Verify live cgroup limits with `systemctl status user-$(id -u).slice`.

3. **Kernel `pid_max`**
   Inspect system-wide PID capacity via `cat /proc/sys/kernel/pid_max`.

---

## Observed Impact (Lab Capture)

### Before Running

![Before running the script](Media/before.png)

### After Unbounded Spawning & `top` Snapshot

![After running the script](Media/after.png)

![top output first 10 lines](Media/top_output.png)

Raw `top` capture is preserved in [top.txt](top.txt).

---

## Testing

Run the built-in test suite:

```bash
bash tests/test_infinity.sh
```

---

## Contributing & License

- See [Contributing.md](Contributing.md) for contribution guidelines.
- Licensed under the GNU General Public License v3.0 - see [LICENSE](LICENSE).
