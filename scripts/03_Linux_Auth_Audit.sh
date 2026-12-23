#!/usr/bin/env bash

set -u

OUTPUT_DIR="${1:-$HOME/IT-Audit-Toolkit/reports/linux_logs}"
DAYS="${2:-7}"

mkdir -p "$OUTPUT_DIR"

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")

REPORT="$OUTPUT_DIR/Linux_Auth_Audit_${TIMESTAMP}.log"

START_DATE=$(date -d "$DAYS days ago" +"%Y-%m-%d")

echo "===== Linux Authentication Audit =====" > "$REPORT"
echo "Hostname: $(hostname)" >> "$REPORT"
echo "Collection time: $(date)" >> "$REPORT"
echo "Start date: $START_DATE" >> "$REPORT"
echo "" >> "$REPORT"

if [ -f /var/log/auth.log ]; then

    echo "===== Source: /var/log/auth.log =====" >> "$REPORT"

    sudo grep -Ei \
        "sudo|sshd|authentication failure|failed password|accepted password|accepted publickey|invalid user" \
        /var/log/auth.log >> "$REPORT" || true

else

    echo "auth.log not found. Trying journalctl..." >> "$REPORT"

    if command -v journalctl >/dev/null 2>&1; then

        sudo journalctl --since "$START_DATE" --no-pager |
            grep -Ei \
            "sudo|sshd|ssh|authentication failure|failed password|accepted password|accepted publickey|invalid user" \
            >> "$REPORT" || true

    else

        echo "Neither auth.log nor journalctl is available." >> "$REPORT"

    fi
fi

SUDO_REPORT="$OUTPUT_DIR/Linux_Sudo_Audit_${TIMESTAMP}.log"

if [ -f /var/log/auth.log ]; then

    sudo grep -i "sudo" /var/log/auth.log > "$SUDO_REPORT" || true

else

    sudo journalctl --since "$START_DATE" --no-pager |
        grep -i sudo > "$SUDO_REPORT" || true

fi

LOGIN_REPORT="$OUTPUT_DIR/Linux_Login_History_${TIMESTAMP}.log"

last -F > "$LOGIN_REPORT" 2>&1 || true

echo ""
echo "===== Audit Summary ====="
echo "Hostname: $(hostname)"
echo "Start date: $START_DATE"
echo "Main report: $REPORT"
echo "Sudo report: $SUDO_REPORT"
echo "Login history: $LOGIN_REPORT"

echo ""
echo "Collection completed."
