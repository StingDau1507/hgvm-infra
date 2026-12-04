#!/usr/bin/env bash
# Chạy: sudo bash ~/hgvm-yt/deploy/smart/install-root.sh   (trên .178)
set -euo pipefail
D=$(dirname "$(readlink -f "$0")")
[ "$(hostname)" = vuminh-youtube ] || { echo "SAI MÁY"; exit 1; }
install -m 0755 "$D/hgvm-smart-check.sh" /usr/local/sbin/hgvm-smart-check.sh
install -m 0644 "$D/hgvm-smart-check.service" "$D/hgvm-smart-check.timer" /etc/systemd/system/
systemctl daemon-reload && systemctl enable --now hgvm-smart-check.timer
systemctl start hgvm-smart-check.service || true
tail -1 /var/log/hgvm-smart.log; systemctl list-timers hgvm-smart-check.timer --no-pager | head -2
