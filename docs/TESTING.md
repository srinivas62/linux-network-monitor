# Test plan

Run these on your **Ubuntu 24.04 test VM** (EC2 or VirtualBox) — not on
a production server, and not on this build machine. You need `sudo`
for the service tests.

## 1. Syntax and style (no changes to the system)

```bash
cd linux-network-monitor
bash -n scripts/*.sh scripts/common.sh
shellcheck scripts/*.sh scripts/common.sh   # if shellcheck is installed
```

Expected: no output = no syntax errors. Fix any ShellCheck warning
before you commit.

## 2. Config first

```bash
cat config/thresholds.conf
cat config/hosts.txt        # should list localhost only
```

## 3. System monitor

```bash
./scripts/system_monitor.sh
echo "exit code: $?"
ls logs/
```

Expected: `[OK]` lines for CPU, memory, disk and load, top-5 process
lists, and a log file `logs/system_monitor-<today>.log`.

To see an alert on purpose, temporarily lower a threshold:
```bash
# In config/thresholds.conf, set CPU_WARN=1, run the script, then set it back.
```

## 4. Network monitor

```bash
./scripts/network_monitor.sh
./scripts/network_monitor.sh --local-only   # gateway only, no internet
```

Expected: gateway found, gateway ping OK, 8.8.8.8 ping OK, DNS OK.
If ping is blocked in a container, you will see a `[WARN]` explaining
why — that is the script working correctly, not a bug.

## 5. Port scanner (localhost only)

```bash
./scripts/port_scanner.sh
```

Expected: 127.0.0.1 checked on ports 22, 80, 443, 3306.
Port 22 is OPEN only if SSH is running; the others are usually CLOSED
on a fresh VM. **Do not add a host you do not own to hosts.txt.**

## 6. Watchdog — the fun test (stop nginx on purpose)

```bash
# Dry run first — restarts nothing:
./scripts/service_watchdog.sh --dry-run

# Now the real test:
sudo systemctl start nginx
sudo systemctl status nginx --no-pager | head -3
sudo systemctl stop nginx
./scripts/service_watchdog.sh        # it should restart nginx
sudo systemctl is-active nginx       # should print: active
```

Expected: the watchdog reports nginx DOWN, restarts it, and logs the
action. If it cannot restart nginx, it logs `[ERROR]` and (if a
webhook is set) sends an alert.

## 7. Disk report

```bash
./scripts/disk_report.sh
./scripts/disk_report.sh /var/log   # scan a different folder
```

Expected: per-partition usage, no partition over 80%, top-10 files
and folders under your home directory.

To see an alert on purpose, temporarily set `DISK_WARN=1` in
`config/thresholds.conf`, run it, then set it back to 80.

## 8. Daily report

```bash
./scripts/daily_report.sh
ls -l reports/
```

Expected: `reports/daily-<date>_<time>.txt` and `.html`. Open the
HTML file in a browser and check it is readable.

## 9. Alerts (dry run — sends nothing)

```bash
./scripts/alert.sh --dry-run "Test alert from linux-network-monitor"
```

Expected: `[DRY RUN] Would send to Slack ...` and whether a webhook
is configured. With no `SLACK_WEBHOOK_URL` set, it should say `no`.

To test a real send, set the webhook in your shell only (never in a file):
```bash
export SLACK_WEBHOOK_URL="https://hooks.slack.com/services/AAA/BBB/CCC"
./scripts/alert.sh "Hello from my monitor" "INFO"
```

## 10. Cron (dry run first)

```bash
./scripts/install_cron.sh --dry-run
./scripts/install_cron.sh --apply
crontab -l
./scripts/install_cron.sh --apply   # run twice — no duplicates should appear
```

Expected: 5 jobs, no duplicates on the second run. To remove them:
`crontab -r` (careful — that removes ALL your cron jobs).

## 11. Docker (stretch)

```bash
docker build -t linux-network-monitor .
docker run --rm --cap-add=NET_RAW linux-network-monitor
```

Expected: the daily report runs once inside the container, then cron
starts. Note the container reports *container* CPU/disk, not the host's.

---

# Interview questions this project prepares you for

1. **"How do you know if a Linux server is healthy?"**
   Answer with the four numbers this project checks: CPU, memory, disk
   and load average — plus which processes are using them, and what
   thresholds you would alert on and why.

2. **"A user says 'the internet is down'. How do you troubleshoot it?"**
   Answer bottom-up, OSI style: check the interface and gateway, ping
   the gateway, ping 8.8.8.8, then test DNS with `dig`. Each step rules
   out a layer — say which layer each step tests.

3. **"Ping to 8.8.8.8 works but ping to google.com fails. What is wrong?"**
   DNS. The network (Layer 3) works, name resolution (Layer 7) does not.
   Check `/etc/resolv.conf`, try another DNS server, check `dig`.

4. **"How would you make sure a service like nginx stays running?"**
   A watchdog: check with `systemctl is-active`, restart if down, log
   the action, alert if the restart fails. Mention the difference
   between a watchdog, systemd `Restart=always`, and a human on call.

5. **"Why should monitoring scripts use absolute paths and config files?"**
   Cron runs with a minimal PATH and a different working directory, so
   relative paths and unqualified commands break. Config files keep
   thresholds and hosts in one place, so you change settings without
   editing code — and secrets (like the Slack webhook) stay out of git.
