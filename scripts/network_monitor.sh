#!/usr/bin/env bash
# network_monitor.sh — check the network bottom-up, OSI style.
#
# What it does, in plain language:
#   It follows the OSI model from the bottom up, so you find the
#   lowest broken layer first instead of guessing:
#     Layer 1-2: Is there a network interface and a default gateway?
#     Layer 3:   Can we ping the gateway? Can we ping the internet (8.8.8.8)?
#     Layer 7:   Does DNS work? (dig google.com — a name, not a number)
#   If the gateway ping fails, the problem is local. If the gateway
#   works but 8.8.8.8 fails, the problem is the route / ISP. If both
#   work but DNS fails, the problem is DNS — see the troubleshooting
#   table in the README.
#
# Usage:
#   ./scripts/network_monitor.sh              # full check (gateway, internet, DNS)
#   ./scripts/network_monitor.sh --local-only  # gateway only — no internet/DNS.
#                                              Use this on a machine with no
#                                              internet, or to test safely.
#
# Exit code: 0 if everything checked OK, 1 if any check failed.
# Ping needs raw-socket permission; in some containers ping fails with
# "Operation not permitted" even when the network is fine — that is
# reported as a warning, with the reason, not as a silent crash.

set -u
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

load_config
rotate_logs

PING_TIMEOUT="${PING_TIMEOUT:-2}"
LOCAL_ONLY=0
if [ "${1:-}" = "--local-only" ]; then
    LOCAL_ONLY=1
fi

FAILURES=0

echo "=== Network health check — $(date '+%Y-%m-%d %H:%M:%S') ==="

# --- Layer 1-2: interfaces and the default gateway --------------------------
# `ip route show default` prints something like:
#   default via 192.168.1.1 dev eth0
# The address after "via" is the gateway — the router that leads out.
echo "--- Layer 1-2: interfaces ---"
ip -brief addr show 2>/dev/null || ip addr show | grep -E '^[0-9]+: ' || true

GATEWAY="$(ip route show default 2>/dev/null | awk '/default/ {print $3; exit}')"
if [ -z "${GATEWAY}" ]; then
    print_status "ALERT" "No default gateway found (ip route show default returned nothing)"
    log_msg "ALERT" "No default gateway — check the network config / DHCP"
    FAILURES=$((FAILURES + 1))
else
    echo "Default gateway: ${GATEWAY}"
fi

# --- Layer 3: ping the gateway ----------------------------------------------
# One ping, short timeout. The output line gives latency and packet loss.
if [ -n "${GATEWAY:-}" ]; then
    echo "--- Layer 3: ping gateway ${GATEWAY} ---"
    if ping -c 2 -W "${PING_TIMEOUT}" "${GATEWAY}" > /tmp/ping-gw.txt 2>&1; then
        print_status "OK" "Gateway ${GATEWAY} is reachable"
        grep -E 'rtt|packet loss' /tmp/ping-gw.txt || true
    else
        # ping can fail for permission reasons in containers, not just
        # because the network is down — say so, so you are not misled.
        if grep -qi 'operation not permitted' /tmp/ping-gw.txt; then
            print_status "WARN" "Ping to gateway blocked by permissions (Operation not permitted) — cannot test Layer 3 here"
            log_msg "WARN" "ping blocked by permissions; gateway test skipped"
        else
            print_status "ALERT" "Gateway ${GATEWAY} is NOT reachable"
            log_msg "ALERT" "Cannot ping gateway ${GATEWAY} — local network / cable / Wi-Fi problem"
            FAILURES=$((FAILURES + 1))
        fi
    fi
    rm -f /tmp/ping-gw.txt
fi

# --- Layer 3: ping the internet (8.8.8.8 = Google DNS, by IP number) --------
if [ "${LOCAL_ONLY}" -eq 0 ]; then
    echo "--- Layer 3: ping internet 8.8.8.8 ---"
    if ping -c 2 -W "${PING_TIMEOUT}" 8.8.8.8 > /tmp/ping-net.txt 2>&1; then
        print_status "OK" "Internet (8.8.8.8) is reachable"
        grep -E 'rtt|packet loss' /tmp/ping-net.txt || true
    else
        if grep -qi 'operation not permitted' /tmp/ping-net.txt; then
            print_status "WARN" "Ping to 8.8.8.8 blocked by permissions — cannot test internet reachability here"
            log_msg "WARN" "ping blocked by permissions; internet test skipped"
        else
            print_status "ALERT" "Internet (8.8.8.8) is NOT reachable"
            log_msg "ALERT" "Cannot ping 8.8.8.8 — gateway works but the route/ISP may be down"
            FAILURES=$((FAILURES + 1))
        fi
    fi
    rm -f /tmp/ping-net.txt

    # --- Layer 7: DNS -------------------------------------------------------
    # dig asks "what IP is google.com?" If it answers, DNS works.
    # If ping to 8.8.8.8 worked but this fails, the problem is DNS, not
    # the network — a very common mix-up.
    echo "--- Layer 7: DNS resolution (dig google.com) ---"
    DNS_RESULT="$(dig +short +time=3 google.com 2>/dev/null | head -1)"
    if [ -n "${DNS_RESULT}" ]; then
        print_status "OK" "DNS works — google.com resolves to ${DNS_RESULT}"
    else
        print_status "ALERT" "DNS failed — google.com did not resolve"
        log_msg "ALERT" "DNS resolution failed — check /etc/resolv.conf and the DNS server"
        FAILURES=$((FAILURES + 1))
    fi
    echo "DNS servers in use:"
    grep -E '^nameserver' /etc/resolv.conf 2>/dev/null || echo "  (could not read /etc/resolv.conf)"
else
    echo "--- Local-only mode: internet and DNS checks skipped ---"
fi

# --- Summary ----------------------------------------------------------------
if [ "${FAILURES}" -gt 0 ]; then
    log_msg "ALERT" "network_monitor finished with ${FAILURES} failure(s)"
    "${SCRIPT_DIR}/alert.sh" "Network monitor: ${FAILURES} check(s) failed (gateway ${GATEWAY:-none})" "ALERT" || true
    exit 1
fi
log_msg "OK" "network_monitor finished — all checks passed (local-only=${LOCAL_ONLY})"
exit 0
