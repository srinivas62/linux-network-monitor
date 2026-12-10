#!/usr/bin/env bash
# service_watchdog.sh — keep important services running.
#
# What it does, in plain language:
#   1. Checks each service in WATCH_SERVICES (from config/thresholds.conf,
#      default: ssh sshd nginx) with `systemctl is-active`.
#   2. If a service is down, it tries to restart it with
#      `systemctl restart` and logs whether the restart worked.
#   3. If a service is up, it just says [OK] and moves on.
#
# Usage:
#   ./scripts/service_watchdog.sh            # check and restart if down
#   ./scripts/service_watchdog.sh --dry-run  # only report what WOULD
#                                            # happen — restart nothing.
#                                            Use this to test safely.
#
# NOTE on Amazon Linux 2023: the SSH service is called "sshd", not
# "ssh". The watchdog checks both names, so it works on both.
# NOTE on containers / this test VM: systemctl may not be able to
# start services. A failed restart is logged as [ERROR], not hidden.
#
# Exit code: 0 if all services are running, 1 if any service was down
# (even if the restart fixed it — you want to know it happened).

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

load_config
rotate_logs

# Services to watch. From config, or the default list if config is missing.
WATCH_SERVICES="${WATCH_SERVICES:-ssh sshd nginx}"
DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
    DRY_RUN=1
    echo "DRY RUN — no services will be restarted."
fi

echo "=== Service watchdog — $(date '+%Y-%m-%d %H:%M:%S') ==="

DOWN=0
for service in ${WATCH_SERVICES}; do
    # Skip services that are not installed at all — e.g. nginx on a
    # machine that never had it. "not-found" is not the same as "down".
    if ! systemctl list-unit-files "${service}.service" >/dev/null 2>&1; then
        print_status "SKIP" "${service} is not installed — skipping"
        continue
    fi
    if systemctl is-active --quiet "${service}" 2>/dev/null; then
        print_status "OK" "${service} is running"
        log_msg "OK" "${service} is running"
    else
        DOWN=$((DOWN + 1))
        print_status "ALERT" "${service} is DOWN"
        log_msg "ALERT" "${service} is down — attempting restart"
        if [ "${DRY_RUN}" -eq 1 ]; then
            echo "[DRY RUN] Would run: sudo systemctl restart ${service}"
            log_msg "INFO" "[DRY RUN] would restart ${service}"
            continue
        fi
        if systemctl restart "${service}" 2>/dev/null; then
            print_status "OK" "${service} restarted successfully"
            log_msg "OK" "${service} restarted successfully"
            "${SCRIPT_DIR}/alert.sh" "Watchdog restarted ${service} — it was down" "ALERT" || true
        else
            print_status "ERROR" "Failed to restart ${service} — needs a human"
            log_msg "ERROR" "Failed to restart ${service}"
            "${SCRIPT_DIR}/alert.sh" "Watchdog FAILED to restart ${service} — manual action needed" "ALERT" || true
        fi
    fi
done

if [ "${DOWN}" -gt 0 ]; then
    log_msg "ALERT" "service_watchdog finished — ${DOWN} service(s) were down"
    exit 1
fi
log_msg "OK" "service_watchdog finished — all installed services running"
exit 0
