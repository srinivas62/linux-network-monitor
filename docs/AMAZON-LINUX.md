# Amazon Linux 2023 differences

This project is written for **Ubuntu 24.04**. It also works on
**Amazon Linux 2023 (AL2023)** with the small changes below.
The scripts already handle the service-name difference (see below).

| Topic | Ubuntu 24.04 | Amazon Linux 2023 |
|---|---|---|
| Package manager | `apt` / `apt-get` | `dnf` |
| Install the tools | `sudo apt update && sudo apt install -y procps iproute2 iputils-ping dnsutils netcat-openbsd curl cron` | `sudo dnf install -y procps-ng iproute iputils bind-utils nc curl cronie` |
| SSH service name | `ssh` | `sshd` |
| Cron service name | `cron` | `crond` |
| Start cron | `sudo systemctl enable --now cron` | `sudo systemctl enable --now crond` |
| Nginx package | `nginx` | `nginx` (same name, via dnf) |
| ShellCheck | `sudo apt install shellcheck` | `sudo dnf install ShellCheck` |

## What the scripts already do for you

- `service_watchdog.sh` checks **both** `ssh` and `sshd` (from
  `WATCH_SERVICES` in `config/thresholds.conf`), and skips a service
  that is not installed — so the same script works on both systems.
- `install_cron.sh` uses the `crontab` command, which is the same
  on both. Only the *service* name differs (`cron` vs `crond`).
- `network_monitor.sh`, `system_monitor.sh` and `disk_report.sh`
  use `/proc`, `ip`, `ping`, `dig`, `df`, `free` and `ps` — all
  present on both systems (package names differ, commands do not).

## What you must change by hand

1. Install the packages with `dnf` instead of `apt` (table above).
2. Enable the cron service with its AL2023 name:
   `sudo systemctl enable --now crond`
3. If you use the Dockerfile, it is Ubuntu-based — it does not
   change for AL2023; Docker images are independent of the host OS.
