#!/usr/bin/env bash
# install_cron.sh — install the monitoring schedule, safely.
#
# What it does, in plain language:
#   Adds cron jobs (scheduled, repeating tasks) that run the monitor
#   scripts automatically. It reads your current crontab, adds only
#   the lines that are not already there, and installs the result —
#   so running it twice never creates duplicates.
#
# The schedule (all times are server local time):
#   */15 * * * *  system_monitor.sh    every 15 minutes
#   */30 * * * *  network_monitor.sh   every 30 minutes
#   0 6 * * *     daily_report.sh      every day at 06:00
#   0 3 * * 0     disk_report.sh       every Sunday at 03:00
#   0 4 * * *     rotate logs          every day at 04:00 (via a
#                                      one-liner that deletes old logs)
#
# Usage:
#   ./scripts/install_cron.sh            # show what would change, ask first
#   ./scripts/install_cron.sh --dry-run  # only show the lines, change nothing
#   ./scripts/install_cron.sh --apply    # install the jobs (no prompt)
#
# Cron runs with a minimal environment: a short PATH and no home
# directory shortcuts. That is why every job below uses the ABSOLUTE
# path to the script, and each script uses absolute paths internally.
#
# On Amazon Linux 2023 the cron service is called "crond", and the
# crontab command is the same. On Ubuntu the service is "cron".

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

DRY_RUN=0
APPLY=0
if [ "${1:-}" = "--dry-run" ]; then
    DRY_RUN=1
elif [ "${1:-}" = "--apply" ]; then
    APPLY=1
fi

# The cron lines, using the absolute path of this project.
CRON_LINES="*/15 * * * * ${SCRIPT_DIR}/system_monitor.sh >> ${LOG_DIR}/cron.log 2>&1
*/30 * * * * ${SCRIPT_DIR}/network_monitor.sh >> ${LOG_DIR}/cron.log 2>&1
0 6 * * * ${SCRIPT_DIR}/daily_report.sh >> ${LOG_DIR}/cron.log 2>&1
0 3 * * 0 ${SCRIPT_DIR}/disk_report.sh >> ${LOG_DIR}/cron.log 2>&1
0 4 * * * find ${LOG_DIR} -type f -name '*.log' -mtime +14 -delete"

echo "Cron jobs to install (absolute paths, so they work under cron):"
printf '%s\n' "${CRON_LINES}"
echo ""

if [ "${DRY_RUN}" -eq 1 ]; then
    echo "[DRY RUN] Nothing was changed. Run with --apply to install."
    exit 0
fi

if ! command -v crontab >/dev/null 2>&1; then
    echo "[ERROR] 'crontab' is not installed on this machine." >&2
    echo "On Ubuntu: sudo apt install cron" >&2
    echo "On Amazon Linux 2023: sudo dnf install cronie" >&2
    exit 1
fi

if [ "${APPLY}" -eq 0 ]; then
    printf 'Install these cron jobs? [y/N] '
    read -r answer
    case "${answer}" in
        y|Y|yes|YES) ;;
        *) echo "Cancelled — nothing was changed."; exit 0 ;;
    esac
fi

# Read the existing crontab (empty if there is none), add any line
# that is not already present, and install the result.
TMP_CRON="$(mktemp)"
trap 'rm -f "${TMP_CRON}"' EXIT
crontab -l 2>/dev/null > "${TMP_CRON}" || true
while IFS= read -r line; do
    if grep -Fxq "${line}" "${TMP_CRON}"; then
        echo "[SKIP] already present: ${line}"
    else
        printf '%s\n' "${line}" >> "${TMP_CRON}"
        echo "[OK] added: ${line}"
    fi
done <<EOF
${CRON_LINES}
EOF

crontab "${TMP_CRON}"
echo "Cron installed. Current crontab:"
crontab -l
