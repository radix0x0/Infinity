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

An educational security demonstration exploring **Linux process exhaustion**, **fork-bomb mechanics**, and how **`ulimit` / systemd / cgroup** controls mitigate Denial-of-Service (DoS) attacks caused by unbounded process spawning.

> [!WARNING]
> **Educational & Defensive Use Only.** Unbounded process spawning can exhaust PIDs and memory, freezing an unprotected host. `infiniteterminal.sh` now defaults to safe limits (`--max-spawns 5`), performs pre-flight `ulimit -u` inspection, and requires `--confirm` before launching any process.

---


## Live Dry-Run & Safety Preview

<p align="center">
  <img src="./assets/demo-preview.svg" alt="Infinity Lab - Live Dry-Run & Safety Preview" width="100%">
</p>

## Fork-Bomb & Process Exhaustion Mechanics

A classic fork bomb (or unbounded terminal spawner) creates processes exponentially or in a tight loop until the kernel's process table (`pid_max`) or user process quota (`RLIMIT_NPROC`) is saturated:

1. **PID / Task-Struct Exhaustion**: Every spawned process allocates kernel `task_struct` memory and consumes a PID slot.
2. **CPU & Context-Switch Thrashing**: Thousands of runnable processes starve interactive shells, preventing administrators from even spawning `kill` or `pkill`.
3. **Memory & OOM Pressure**: GUI terminal emulators allocate significant RSS per window, accelerating swap thrashing and OOM-killer invocation.

---

## Quick Start

Inspect your current process limits safely with `--dry-run` (no processes are spawned):

```bash
chmod +x infiniteterminal.sh
./infiniteterminal.sh --help
./infiniteterminal.sh --dry-run --max-spawns 5 --delay 0.5
```

To run a bounded demonstration in a disposable VM or lab environment:

```bash
./infiniteterminal.sh --confirm --max-spawns 3 --delay 1
```

### CLI Options

| Flag | Description | Default |
| :--- | :--- | :--- |
| `-h, --help` | Show usage and exit | - |
| `--dry-run` | Run `ulimit -u` pre-flight check and print planned spawns without launching | `false` |
| `--max-spawns N` | Maximum number of terminal processes to launch | `5` |
| `--delay SEC` | Delay in seconds between spawns | `0.5` |
| `--terminal NAME` | Terminal emulator binary (`konsole`, `gnome-terminal`, `xterm`, `terminator`, `alacritty`) | Auto-detected |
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
