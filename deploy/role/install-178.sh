#!/usr/bin/env bash
# GĐ A – cài hgvm-role + keepalived theo vai trò trên .178. Chạy: sudo bash ~/hgvm-yt/deploy/role/install-178.sh
# An toàn khi CHƯA có lease: hgvm-role ở secondary (web dự phòng như hiện nay), keepalived .178 vẫn ưu tiên 100.
set -euo pipefail
[ "$(hostname)" = vuminh-youtube ] || { echo "SAI MÁY"; exit 1; }
R=/home/vuminh/hgvm-yt; L=/usr/local/lib/hgvm-role
install -d -m 0755 $L /etc/hgvm-role/hooks
install -m 0644 $R/src/tools/hgvm_role.py $R/src/tools/smb_time.py $L/
install -m 0755 $R/deploy/role/role-web.sh $R/deploy/role/hgvm-ctl.sh $R/deploy/role/hgvm-handback.sh $L/
install -m 0755 $R/deploy/role/hooks/brain $R/deploy/role/hooks/secondary $R/deploy/role/hooks/fenced /etc/hgvm-role/hooks/
install -m 0644 $R/deploy/role/hgvm-role-178.json /etc/hgvm-role.json
install -m 0644 $R/deploy/role/hgvm-role.tmpfiles /etc/tmpfiles.d/hgvm-role.conf
systemd-tmpfiles --create /etc/tmpfiles.d/hgvm-role.conf
# keepalived theo vai trò (+ kiểm tra web có chế độ bảo trì)
cp -n /etc/keepalived/keepalived.conf /etc/keepalived/keepalived.conf.bak-role-$(date +%Y%m%d) || true
install -m 0755 $R/deploy/keepalived/hgvm-web-check.sh /usr/local/sbin/hgvm-web-check.sh
install -m 0644 $R/deploy/keepalived/keepalived-178-role.conf /etc/keepalived/keepalived.conf
keepalived -t -f /etc/keepalived/keepalived.conf && echo "keepalived: cấu hình hợp lệ"
install -m 0644 $R/deploy/role/hgvm-role.service /etc/systemd/system/hgvm-role.service
systemctl daemon-reload
systemctl enable --now hgvm-role
systemctl reload keepalived || systemctl restart keepalived
sleep 40
journalctl -u hgvm-role -n 6 --no-pager -o cat
cat /run/hgvm-role/state.json; echo; echo "prio=$(cat /run/hgvm-role/prio)"
journalctl -u keepalived -n 4 --no-pager -o cat
ip -br addr show enp3s0
