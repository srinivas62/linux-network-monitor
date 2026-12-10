#!/usr/bin/env bash
# alert.sh — send an alert to Slack (or just print it).
#
# What it does, in plain language:
#   Takes a message and sends it to a Slack channel using a webhook —
#   a special URL that Slack gives you, which lets a script post a
#   message as if it were a user.
#
# SECURITY — read this:
#   The webhook URL is NEVER written in this file, in any script, or
#   in git. It comes from the environment variable SLACK_WEBHOOK_URL,
#   which you set on the server itself (see the README setup steps).
#   Anyone who gets the webhook URL can post to your Slack channel,
#   so treat it like a password.
#
# Usage:
#   export SLACK_WEBHOOK_URL="https://hooks.slack.com/services/AAA/BBB/CCC"
#   ./scripts/alert.sh "Disk is 92% full" "ALERT"
#   ./scripts/alert.sh --dry-run "Test message"   # print, don't send
#
# Exit code: 0 if sent (or dry-run), 1 if the webhook is not set or
# the send failed. Monitoring scripts call this with `|| true`, so a
# missing webhook never breaks a health check — it just logs a note.

set -u

LEVEL="${2:-INFO}"
MESSAGE="${1:-}"

if [ "${1:-}" = "--dry-run" ]; then
    MESSAGE="${2:-Test alert}"
    LEVEL="${3:-INFO}"
    echo "[DRY RUN] Would send to Slack [${LEVEL}]: ${MESSAGE}"
    echo "[DRY RUN] Webhook configured: $([ -n "${SLACK_WEBHOOK_URL:-}" ] && echo yes || echo no)"
    exit 0
fi

if [ -z "${MESSAGE}" ]; then
    echo "Usage: alert.sh [--dry-run] \"message\" [LEVEL]" >&2
    exit 1
fi

if [ -z "${SLACK_WEBHOOK_URL:-}" ]; then
    # No webhook configured — this is normal on a fresh setup.
    # Print the alert to the terminal so it is still visible.
    echo "[ALERT NOT SENT — no SLACK_WEBHOOK_URL set] [${LEVEL}] ${MESSAGE}"
    exit 1
fi

# Build the JSON payload. The message is escaped for JSON by turning
# backslashes and double quotes into their escaped forms.
ESCAPED="$(printf '%s' "[${LEVEL}] ${MESSAGE}" | sed 's/\\/\\\\/g; s/"/\\"/g')"
PAYLOAD="{\"text\": \"${ESCAPED}\"}"

if curl -fsS -X POST -H 'Content-type: application/json' \
        --data "${PAYLOAD}" "${SLACK_WEBHOOK_URL}" >/dev/null 2>&1; then
    echo "[OK] Alert sent to Slack: ${MESSAGE}"
    exit 0
else
    echo "[ERROR] Failed to send alert to Slack" >&2
    exit 1
fi
