#!/usr/bin/env bash
# disk_report.sh — how full are the disks, and what is using the space?
#
# What it does, in plain language:
#   1. Lists every mounted partition with `df -h` and flags any that
#      are over DISK_WARN (80% by default) with [ALERT].
#   2. Finds the 10 biggest files and the 10 biggest folders under
#      SCAN_PATH (from config/thresholds.conf, default: your home
#      directory) with `du`, so you can see what is eating the disk.
#      A full disk is one of the most common reasons a server stops
#      working — logs grow, updates fail, services crash.
#   3. Writes the report to logs/disk_report-<date>.log.
#
# Usage:
#   ./scripts/disk_report.sh
#   ./scripts/disk_report.sh /var/log     # scan a different folder
#
# Exit code: 0 if no partition is over the limit, 1 if one is.

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

load_config
rotate_logs

DISK_WARN="${DISK_WARN:-80}"
SCAN_PATH="${1:-${SCAN_PATH:-$HOME}}"

echo "=== Disk report — $(date '+%Y-%m-%d %H:%M:%S') ==="
echo "--- Usage per partition ---"
df -h

OVER=0
# df --output=target,pcent prints "mount-point 42%" lines.
# We read each line, strip the %, and compare it to the limit.
while read -r mount usage; do
    # Skip container-only mounts: /etc/hosts is a small file mounted
    # as its own filesystem in containers and often reads 100% full,
    # which is not a real disk problem. Same for /proc and /sys.
    case "${mount}" in
        /etc/hosts|/proc|/sys|/dev) continue ;;
    esac
    usage_num="$(printf '%s' "${usage}" | tr -d '%')"
    case "${usage_num}" in
        ''|*[!0-9]*) continue ;;
    esac
    if [ "${usage_num}" -gt "${DISK_WARN}" ]; then
        print_status "ALERT" "${mount} is ${usage_num}% full (threshold ${DISK_WARN}%)"
        log_msg "ALERT" "${mount} is ${usage_num}% full"
        OVER=$((OVER + 1))
    else
        print_status "OK" "${mount} is ${usage_num}% full"
    fi
done <<EOF
$(df --output=target,pcent | tail -n +2)
EOF

echo "--- Top 10 largest files under ${SCAN_PATH} ---"
if [ -d "${SCAN_PATH}" ]; then
    # find + du, sorted biggest first. 2>/dev/null hides "permission
    # denied" noise for folders you cannot read.
    find "${SCAN_PATH}" -type f -exec du -h {} + 2>/dev/null | sort -rh | head -10 || true
else
    echo "Scan path not found: ${SCAN_PATH}"
fi

echo "--- Top 10 largest folders under ${SCAN_PATH} ---"
if [ -d "${SCAN_PATH}" ]; then
    du -h --max-depth=2 "${SCAN_PATH}" 2>/dev/null | sort -rh | head -10 || true
fi

if [ "${OVER}" -gt 0 ]; then
    log_msg "ALERT" "disk_report finished — ${OVER} partition(s) over ${DISK_WARN}%"
    "${SCRIPT_DIR}/alert.sh" "Disk report: ${OVER} partition(s) over ${DISK_WARN}% full" "ALERT" || true
    exit 1
fi
log_msg "OK" "disk_report finished — all partitions under ${DISK_WARN}%"
exit 0
