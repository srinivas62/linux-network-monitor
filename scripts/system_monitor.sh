#!/usr/bin/env bash
# system_monitor.sh — check CPU, memory, disk, load and top processes.
#
# What it does, in plain language:
#   1. Reads the warning limits from config/thresholds.conf
#      (CPU_WARN, MEM_WARN, DISK_WARN, LOAD_WARN).
#   2. Measures CPU usage, RAM usage, disk usage, the load average
#      (how busy the machine is), and lists the 5 hungriest processes.
#   3. Prints [OK] when a value is under its limit and [ALERT] when it
#      is over it, and writes the same lines to logs/system_monitor-<date>.log.
#   4. If anything is over its limit, it also calls alert.sh so you
#      get a Slack message (only if SLACK_WEBHOOK_URL is set — see alert.sh).
#
# Usage:
#   ./scripts/system_monitor.sh
#
# Exit code: 0 if everything is OK, 1 if any threshold was exceeded.
# That lets cron / daily_report.sh tell the difference.

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

load_config
rotate_logs

# --- Defaults (used if thresholds.conf is missing) --------------------------
CPU_WARN="${CPU_WARN:-80}"
MEM_WARN="${MEM_WARN:-80}"
DISK_WARN="${DISK_WARN:-80}"
LOAD_WARN="${LOAD_WARN:-200}"   # load x100, e.g. 200 = load 2.00

ALERTS=0   # counts how many checks went over their limit

# --- CPU usage --------------------------------------------------------------
# Read /proc/stat twice, 1 second apart. The difference tells us how
# much of that second the CPU spent working vs. sitting idle.
# (top does the same thing — this is just the manual version, and it
# works even when top is not installed.)
cpu_usage() {
    local idle1 total1 idle2 total2
    # /proc/stat first line: cpu  user nice system idle iowait irq ...
    # $5 is idle, $2..$10 summed is total CPU time.
    idle1="$(awk '/^cpu / {print $5}' /proc/stat)"
    total1="$(awk '/^cpu / {print $2+$3+$4+$5+$6+$7+$8+$9+$10}' /proc/stat)"
    sleep 1
    idle2="$(awk '/^cpu / {print $5}' /proc/stat)"
    total2="$(awk '/^cpu / {print $2+$3+$4+$5+$6+$7+$8+$9+$10}' /proc/stat)"
    # usage% = 100 * (work done) / (total time). Guard against divide-by-zero.
    awk -v i1="${idle1}" -v i2="${idle2}" -v t1="${total1}" -v t2="${total2}" \
        'BEGIN { d_total = t2 - t1; d_idle = i2 - i1;
                 if (d_total <= 0) { print 0; exit }
                 printf "%d", 100 * (d_total - d_idle) / d_total }'
}

# --- Main checks ------------------------------------------------------------
echo "=== System health check — $(date '+%Y-%m-%d %H:%M:%S') ==="

# CPU
CPU="$(cpu_usage)"
if ! check_threshold "${CPU}" "${CPU_WARN}" "CPU usage (%)"; then
    ALERTS=$((ALERTS + 1))
    log_msg "ALERT" "CPU usage is ${CPU}% (threshold ${CPU_WARN}%)"
fi

# Memory: `free` prints total and used RAM. We turn it into a percentage.
# (free -m prints megabytes; the second line is the "Mem:" line.)
MEM="$(free -m | awk '/^Mem:/ {printf "%d", $3 * 100 / $2}')"
if ! check_threshold "${MEM}" "${MEM_WARN}" "Memory usage (%)"; then
    ALERTS=$((ALERTS + 1))
    log_msg "ALERT" "Memory usage is ${MEM}% (threshold ${MEM_WARN}%)"
fi
free -h | head -2

# Disk: check the root filesystem (/). `df` prints usage as e.g. "42%".
# We strip the % sign so we can compare it as a number.
DISK="$(df --output=pcent / | tail -1 | tr -d ' %')"
if ! check_threshold "${DISK}" "${DISK_WARN}" "Disk usage on / (%)"; then
    ALERTS=$((ALERTS + 1))
    log_msg "ALERT" "Disk usage on / is ${DISK}% (threshold ${DISK_WARN}%)"
fi
df -h /

# Load average: /proc/loadavg gives the 1, 5 and 15 minute averages.
# A load of 1.00 means one CPU core is fully busy. We multiply by 100
# so we can compare whole numbers (LOAD_WARN=200 means load 2.00).
LOAD1="$(awk '{print $1}' /proc/loadavg)"
LOAD100="$(awk -v l="${LOAD1}" 'BEGIN {printf "%d", l * 100}')"
if ! check_threshold "${LOAD100}" "${LOAD_WARN}" "Load average (x100, now ${LOAD1})"; then
    ALERTS=$((ALERTS + 1))
    log_msg "ALERT" "Load average is ${LOAD1} (threshold $((LOAD_WARN / 100)).$((LOAD_WARN % 100)))"
fi
echo "Load average (1m / 5m / 15m): $(cut -d' ' -f1-3 /proc/loadavg)"
echo "Uptime: $(uptime -p 2>/dev/null || uptime)"

# Top 5 processes by CPU — the usual suspects when a server is slow.
echo "--- Top 5 processes by CPU ---"
ps aux --sort=-%cpu | head -6
echo "--- Top 5 processes by memory ---"
ps aux --sort=-%mem | head -6

# --- Summary ----------------------------------------------------------------
if [ "${ALERTS}" -gt 0 ]; then
    log_msg "ALERT" "system_monitor finished with ${ALERTS} alert(s)"
    # Send a Slack alert if a webhook is configured (alert.sh handles
    # the "not configured" case quietly — it just prints a note).
    "${SCRIPT_DIR}/alert.sh" "System monitor: ${ALERTS} threshold(s) exceeded (CPU ${CPU}%, MEM ${MEM}%, DISK ${DISK}%, load ${LOAD1})" "ALERT" || true
    exit 1
fi
log_msg "OK" "system_monitor finished — all checks within thresholds"
exit 0
