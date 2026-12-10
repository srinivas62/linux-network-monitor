#!/usr/bin/env bash
# common.sh — shared helpers for the linux-network-monitor scripts.
# NOTE: this file is meant to be *sourced*, not run on its own.
# The shebang above is so ShellCheck knows the target shell.
#
# What it is:
#   A small library that every other script in scripts/ loads with:
#       source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
#   It gives them all the same logging, timestamps and log rotation,
#   so you do not have to copy that code into every script.
#
# How it works:
#   - PROJECT_DIR is the repo root (one level up from scripts/).
#   - LOG_DIR / REPORT_DIR are absolute paths under the repo, so the
#     scripts work the same from cron, where the working directory
#     and PATH are different from your interactive shell.
#   - LOG_FILE is one file per script per day, e.g. logs/system_monitor-2026-12-10.log
#   - rotate_logs removes log files older than LOG_RETENTION_DAYS (14 by default).
#
# NOTE: this file is meant to be *sourced*, not run on its own.
#       Running it directly does nothing harmful — it just defines functions.

# Treat unset variables as an error. (Do NOT use `set -e` here: a failed
# check in a monitoring script should be reported, not kill the script.)
set -u

# --- Paths (absolute, so cron can run these scripts) -----------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
PROJECT_DIR="$(dirname "${SCRIPT_DIR}")"
CONFIG_DIR="${PROJECT_DIR}/config"
LOG_DIR="${PROJECT_DIR}/logs"
# REPORT_DIR is used by daily_report.sh, which sources this file.
# shellcheck disable=SC2034
REPORT_DIR="${PROJECT_DIR}/reports"

# --- Settings ---------------------------------------------------------------
# How many days of logs to keep. Can be overridden in config/thresholds.conf.
LOG_RETENTION_DAYS="${LOG_RETENTION_DAYS:-14}"

# --- Colours (only used when output goes to a terminal) ---------------------
if [ -t 1 ]; then
    COLOUR_OK='\033[0;32m'    # green
    COLOUR_WARN='\033[1;33m'  # yellow
    COLOUR_ALERT='\033[0;31m' # red
    COLOUR_RESET='\033[0m'
else
    COLOUR_OK=''
    COLOUR_WARN=''
    COLOUR_ALERT=''
    COLOUR_RESET=''
fi

# --- load_config ------------------------------------------------------------
# Loads config/thresholds.conf if it exists. That file is just
# KEY=value lines, so sourcing it is safe (it contains no commands).
# If the file is missing, the scripts fall back to built-in defaults.
load_config() {
    local config_file="${CONFIG_DIR}/thresholds.conf"
    if [ -f "${config_file}" ]; then
        # shellcheck disable=SC1090
        source "${config_file}"
    fi
}

# --- log_msg ----------------------------------------------------------------
# log_msg LEVEL "message"
# Prints a timestamped line to the terminal AND appends it to today's
# log file for this script. LEVEL is one of INFO, OK, WARN, ALERT, ERROR.
# Example: 2026-12-10 17:30:01 [ALERT] CPU usage is 92% (threshold 80%)
log_msg() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    local script_name
    script_name="$(basename "${0:-monitor}")"
    local log_file
    log_file="${LOG_DIR}/${script_name%.sh}-$(date '+%Y-%m-%d').log"

    mkdir -p "${LOG_DIR}"
    printf '%s [%s] %s\n' "${timestamp}" "${level}" "${message}" | tee -a "${log_file}"
}

# --- print_status -----------------------------------------------------------
# print_status STATUS "message" — a short, colour-coded one-liner for the
# terminal, e.g. [OK] Disk usage is 42%. STATUS: OK, WARN, ALERT, SKIP.
print_status() {
    local status="$1"
    local message="$2"
    local colour="${COLOUR_RESET}"
    case "${status}" in
        OK)    colour="${COLOUR_OK}" ;;
        WARN)  colour="${COLOUR_WARN}" ;;
        ALERT) colour="${COLOUR_ALERT}" ;;
    esac
    printf '%b[%s]%b %s\n' "${colour}" "${status}" "${COLOUR_RESET}" "${message}"
}

# --- rotate_logs ------------------------------------------------------------
# Deletes log files in logs/ older than LOG_RETENTION_DAYS days.
# Run it at the start of every monitoring script, and daily from cron.
# It only touches files in this project's logs/ directory — never system logs.
rotate_logs() {
    local days="${LOG_RETENTION_DAYS:-14}"
    if [ -d "${LOG_DIR}" ]; then
        find "${LOG_DIR}" -type f -name '*.log' -mtime "+${days}" -delete 2>/dev/null || true
    fi
}

# --- check_threshold --------------------------------------------------------
# check_threshold VALUE THRESHOLD "label"
# Prints [ALERT] if VALUE is above THRESHOLD, otherwise [OK].
# Returns 0 when OK, 1 when over threshold. VALUE and THRESHOLD must be
# whole numbers (percentages, load x100, etc.).
check_threshold() {
    local value="$1"
    local threshold="$2"
    local label="$3"
    if [ "${value}" -gt "${threshold}" ]; then
        print_status "ALERT" "${label} is ${value} (threshold ${threshold})"
        return 1
    else
        print_status "OK" "${label} is ${value} (threshold ${threshold})"
        return 0
    fi
}
