# Linux Network and System Monitoring Toolkit

A set of Bash scripts that monitor a Linux server's **system health**
(CPU, RAM, disk, load, processes) and **network health** (gateway,
internet, DNS, ports, services), write timestamped logs, send Slack
alerts, and generate a daily report — scheduled with cron.

Built while learning Linux (user/file management, permissions, process
management, system monitoring, networking, disk and storage) and
networking (OSI model, TCP/IP, IP/CIDR, ports, DNS, DHCP), as a
beginner-to-intermediate portfolio project for DevOps / network
engineering roles.

> **Target:** Ubuntu 24.04 (AWS EC2 or VirtualBox VM).
> Amazon Linux 2023 differences are in [docs/AMAZON-LINUX.md](docs/AMAZON-LINUX.md).
> No real production experience is claimed here — this is a hands-on
> lab project, tested on a VM with simulated / local checks.

## What it monitors

| Script | What it checks |
|---|---|
| `system_monitor.sh` | CPU, RAM, disk, load average, top 5 processes — alerts over thresholds |
| `network_monitor.sh` | Default gateway (auto-detected), gateway ping, internet ping (8.8.8.8), DNS (`dig`), latency, packet loss — OSI bottom-up |
| `port_scanner.sh` | Ports 22, 80, 443, 3306 on hosts in `config/hosts.txt` (localhost only by default) |
| `service_watchdog.sh` | `ssh`/`sshd` and `nginx` — restarts them if down, logs the action |
| `disk_report.sh` | Usage per partition (flag over 80%), top 10 largest files and folders |
| `daily_report.sh` | Combines everything into `reports/daily-<date>.txt` + `.html` |
| `install_cron.sh` | Installs the cron schedule without creating duplicates |
| `alert.sh` | Sends alerts to Slack via webhook (URL from env var only, never hardcoded) |

## Architecture

```mermaid
flowchart TD
    A[config/thresholds.conf<br/>config/hosts.txt] --> B[scripts/*.sh]
    B --> C[logs/<br/>timestamped .log files]
    B --> D[reports/<br/>daily .txt + .html]
    B --> E[alert.sh]
    E --> F[Slack webhook<br/>SLACK_WEBHOOK_URL env var]
    G[cron<br/>install_cron.sh] --> B
    B --> H[Terminal<br/>OK / WARN / ALERT]
```

How data flows: cron runs the scripts on a schedule → each script reads
its limits from `config/` → checks the system/network → writes a
timestamped log in `logs/` → prints `[OK]` / `[ALERT]` → if something is
wrong, `alert.sh` sends a Slack message → `daily_report.sh` combines
everything into one report in `reports/`.

## Folder structure

```text
linux-network-monitor/
├── README.md
├── LICENSE                     # MIT
├── Dockerfile                  # stretch: run the monitor in a container
├── .gitignore
├── config/
│   ├── thresholds.conf         # CPU/MEM/DISK/LOAD limits, services, timeouts
│   └── hosts.txt               # hosts the port scanner may check (localhost only)
├── scripts/
│   ├── common.sh               # shared logging, paths, log rotation
│   ├── system_monitor.sh
│   ├── network_monitor.sh
│   ├── port_scanner.sh
│   ├── service_watchdog.sh
│   ├── disk_report.sh
│   ├── daily_report.sh
│   ├── install_cron.sh
│   └── alert.sh
├── logs/                       # created by the scripts, not committed
├── reports/                    # daily reports, not committed
└── docs/
    ├── OSI-NETWORKING-NOTES.md
    ├── AMAZON-LINUX.md
    └── TESTING.md              # full test plan + interview questions
```

## Setup

```bash
git clone https://github.com/srinivas62/linux-network-monitor.git
cd linux-network-monitor

# Install the tools the scripts use (Ubuntu 24.04):
sudo apt update
sudo apt install -y procps iproute2 iputils-ping dnsutils netcat-openbsd curl cron

# Make the scripts executable:
chmod +x scripts/*.sh

# Check your limits and hosts first:
cat config/thresholds.conf
cat config/hosts.txt
```

### Slack alerts (optional)

The webhook URL is **never** stored in a file or in git. Set it in your
shell (or in the cron environment) on the server:

```bash
export SLACK_WEBHOOK_URL="https://hooks.slack.com/services/AAA/BBB/CCC"
./scripts/alert.sh --dry-run "Test alert"   # prints, sends nothing
./scripts/alert.sh "Hello from my monitor" "INFO"
```

Without `SLACK_WEBHOOK_URL`, the scripts still work — alerts are printed
to the terminal and logged, just not sent to Slack.

## How to run

```bash
./scripts/system_monitor.sh
./scripts/network_monitor.sh
./scripts/network_monitor.sh --local-only   # gateway only, no internet/DNS
./scripts/port_scanner.sh
./scripts/service_watchdog.sh --dry-run    # report only, restart nothing
./scripts/service_watchdog.sh              # restart services that are down
./scripts/disk_report.sh
./scripts/disk_report.sh /var/log          # scan a different folder
./scripts/daily_report.sh                  # full report in reports/
./scripts/install_cron.sh --dry-run        # show the cron jobs, change nothing
./scripts/install_cron.sh --apply          # install the cron jobs
```

## Cron schedule

Installed by `install_cron.sh` (no duplicates if you run it twice):

| Schedule | Job | Why |
|---|---|---|
| `*/15 * * * *` | `system_monitor.sh` | Catch CPU/RAM spikes quickly |
| `*/30 * * * *` | `network_monitor.sh` | Catch network outages quickly |
| `0 6 * * *` | `daily_report.sh` | One report waiting for you each morning |
| `0 3 * * 0` | `disk_report.sh` | Weekly disk check (Sunday 03:00) |
| `0 4 * * *` | log rotation | Delete logs older than 14 days |

Cron runs with a minimal environment, so every job uses the **absolute**
path to the script, and every script uses absolute paths internally
(see `scripts/common.sh`).

## Sample output

> **Sample output — example values, not a real run.** Your numbers,
> hostnames and IPs will be different. Actual test results from the
> build machine are in `docs/TESTING.md` and in the project notes.

### `system_monitor.sh`

```text
=== System health check — 2026-12-10 17:30:01 ===
[OK] CPU usage (%) is 12 (threshold 80)
[OK] Memory usage (%) is 45 (threshold 80)
[OK] Disk usage on / (%) is 38 (threshold 80)
[OK] Load average (x100, now 0.42) is 42 (threshold 200)
Load average (1m / 5m / 15m): 0.42 0.35 0.30
--- Top 5 processes by CPU ---
USER  PID  %CPU  %MEM  COMMAND
...
```

### `network_monitor.sh`

```text
=== Network health check — 2026-12-10 17:30:01 ===
Default gateway: 192.168.1.1
[OK] Gateway 192.168.1.1 is reachable
  2 packets transmitted, 2 received, 0% packet loss, time 1001ms
[OK] Internet (8.8.8.8) is reachable
[OK] DNS works — google.com resolves to 142.250.80.14
DNS servers in use:
  nameserver 8.8.8.8
```

### `disk_report.sh`

```text
=== Disk report — 2026-12-10 17:30:01 ===
[OK] / is 38% full
--- Top 10 largest files under /home/ubuntu ---
1.2G  /home/ubuntu/backups/db.sql
...
```

### Sample alert (Slack)

> **Sample alert — example text, not a real Slack message.**

```json
{"text": "[ALERT] Disk report: / is 92% full (threshold 80%)"}
```

In Slack that appears as:

```text
[ALERT] Disk report: / is 92% full (threshold 80%)
```

## Troubleshooting playbook

Work bottom-up: fix the lowest broken OSI layer first.

| Symptom | Command | OSI layer | Likely cause |
|---|---|---|---|
| `ip route show default` returns nothing | `ip route`, `ip addr`, check DHCP | Layer 3 | No gateway / DHCP failed — check `169.254.x.x` (APIPA) address |
| Gateway ping fails, everything else fails | `ping <gateway>`, check cable/Wi-Fi, `ip link` | Layer 1–3 | Local link down, wrong gateway, interface down |
| Gateway ping works, `ping 8.8.8.8` fails | `ping 8.8.8.8`, `ip route`, `traceroute 8.8.8.8` | Layer 3 | Route / ISP problem, firewall blocking ICMP |
| `ping 8.8.8.8` works but `ping google.com` fails | `dig google.com`, `cat /etc/resolv.conf` | Layer 7 | DNS issue — wrong / unreachable DNS server |
| `dig` works but the website does not load | `curl -v https://example.com`, check port 443 | Layer 7 | Web server down, TLS problem, proxy problem |
| Port 22 closed on a host that should run SSH | `ss -tulnp`, `systemctl status ssh` | Layer 4 | SSH service down / not installed / firewall blocking 22 |
| Disk 100% full, services crashing | `df -h`, `du -sh /var/log/*` | — (system) | Logs grew unchecked — clean old logs, add rotation |
| High load, server slow | `uptime`, `ps aux --sort=-%cpu`, `free -h` | — (system) | Runaway process, or genuinely out of CPU/RAM |
| Service keeps stopping | `systemctl status nginx`, `journalctl -u nginx -n 50` | — (system) | Bad config, out of disk, port already in use |
| Cron job never runs | `crontab -l`, `grep CRON /var/log/syslog`, check absolute paths | — (system) | Wrong path, missing PATH in cron, cron service not running |

More detail, including the OSI notes behind this table, is in
[docs/OSI-NETWORKING-NOTES.md](docs/OSI-NETWORKING-NOTES.md).

## Security notes

- **Port scanner:** only scan hosts you own or have written permission
  to scan. `config/hosts.txt` ships with localhost only. Scanning
  someone else's server without permission can be illegal.
- **Slack webhook:** it is a secret. It comes from the `SLACK_WEBHOOK_URL`
  environment variable only — never in a file, never in git. Anyone
  with the URL can post to your Slack channel.
- **Watchdog restarts:** the watchdog restarts services automatically.
  Test it with `--dry-run` first, and on a test VM — never point it at
  a production service you have not tested.
- **Logs:** logs can contain hostnames and IPs. `logs/` is gitignored
  so they are not committed by accident.

## What I learned

- How to read system health from `/proc`, `free`, `df`, `uptime` and
  `ps` — and why one number alone (e.g. CPU) never tells the whole story.
- How to troubleshoot a network bottom-up with the OSI model, instead
  of guessing: gateway first, then internet by IP, then DNS by name.
- Why cron jobs need absolute paths, and why `set -u` and quoting
  variables (`"$var"`) prevent a whole class of shell bugs.
- How to keep secrets out of git (environment variables, `.gitignore`)
  and how log rotation keeps a monitoring server from filling its own disk.
- That a monitoring script must never crash on a failed check — a
  failure is the data, and the script's job is to report it clearly.

## License

MIT — see [LICENSE](LICENSE).
