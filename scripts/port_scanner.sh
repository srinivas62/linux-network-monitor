#!/usr/bin/env bash
# port_scanner.sh — check which ports are open on hosts you own.
#
# ⚠️  WARNING — READ THIS FIRST:
#    Only scan hosts you own or have written permission to scan.
#    Scanning someone else's server without permission can be illegal,
#    can get your IP blocked, and can look like an attack.
#    This project ships with config/hosts.txt containing ONLY
#    localhost (127.0.0.1), so it is safe to run as-is. Add a host
#    to that file only if it is yours.
#
# What it does, in plain language:
#   1. Reads the host list from config/hosts.txt (ignores # comments
#      and blank lines).
#   2. For each host, tries to connect to ports 22 (SSH), 80 (HTTP),
#      443 (HTTPS) and 3306 (MySQL) with `nc -z` — the "-z" means
#      "just check, don't send any data".
#   3. Prints [OPEN] or [CLOSED] for each port, and logs the result.
#
# Usage:
#   ./scripts/port_scanner.sh
#
# Exit code: 0 if every host was checked (even if some ports are
# closed — a closed port is a normal result, not an error).

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

load_config
rotate_logs

PORT_TIMEOUT="${PORT_TIMEOUT:-2}"
# Ports to check, and what they are normally used for.
PORTS="22 80 443 3306"
HOSTS_FILE="${CONFIG_DIR}/hosts.txt"

port_name() {
    case "$1" in
        22)   echo "SSH" ;;
        80)   echo "HTTP" ;;
        443)  echo "HTTPS" ;;
        3306) echo "MySQL" ;;
        *)    echo "unknown" ;;
    esac
}

echo "=== Port scan — $(date '+%Y-%m-%d %H:%M:%S') ==="
echo "WARNING: only scan hosts you own. Hosts are read from ${HOSTS_FILE}."
echo "Ports checked: ${PORTS} (22=SSH, 80=HTTP, 443=HTTPS, 3306=MySQL)"
echo ""

if [ ! -f "${HOSTS_FILE}" ]; then
    print_status "ALERT" "Hosts file not found: ${HOSTS_FILE}"
    log_msg "ERROR" "hosts file missing: ${HOSTS_FILE}"
    exit 1
fi

HOSTS_CHECKED=0
while IFS= read -r host || [ -n "${host}" ]; do
    # Skip blank lines and comments.
    case "${host}" in
        ''|'#'*) continue ;;
    esac
    # Trim surrounding whitespace.
    host="$(printf '%s' "${host}" | tr -d '[:space:]')"
    [ -z "${host}" ] && continue
    HOSTS_CHECKED=$((HOSTS_CHECKED + 1))
    echo "--- ${host} ---"
    for port in ${PORTS}; do
        if nc -z -w "${PORT_TIMEOUT}" "${host}" "${port}" 2>/dev/null; then
            print_status "OK" "${host}:${port} ($(port_name "${port}")) is OPEN"
            log_msg "INFO" "${host}:${port} open"
        else
            echo "[CLOSED] ${host}:${port} ($(port_name "${port}")) is closed"
            log_msg "INFO" "${host}:${port} closed"
        fi
    done
done < "${HOSTS_FILE}"

if [ "${HOSTS_CHECKED}" -eq 0 ]; then
    print_status "WARN" "No hosts listed in ${HOSTS_FILE} — nothing scanned"
    exit 0
fi
log_msg "OK" "port_scanner finished — ${HOSTS_CHECKED} host(s) checked"
exit 0
