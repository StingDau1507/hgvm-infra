#!/usr/bin/env bash
# Cài/cập nhật keepalived cho VIP 192.168.88.244. Chạy: sudo bash install.sh 178   (trên vuminh-youtube)
#                                                      sudo bash install.sh home  (trên vuminh-home)
set -euo pipefail
D=$(dirname "$(readlink -f "$0")")
case "${1:-}" in
  178)  WANT=vuminh-youtube; PEER=192.168.88.242; CONF=keepalived-178.conf ;;
  home) WANT=vuminh-home;    PEER=192.168.88.178; CONF=keepalived-home.conf ;;
  *) echo "dùng: sudo bash install.sh 178|home"; exit 2 ;;
esac
[ "$(hostname)" = "$WANT" ] || { echo "SAI MÁY: đây là $(hostname), cần $WANT"; exit 1; }

echo "== Tường lửa: VRRP (giao thức 112) với $PEER =="
grep -q '^ENABLED=yes' /etc/ufw/ufw.conf 2>/dev/null && { echo "ufw ĐANG BẬT – cần: ufw allow from $PEER proto vrrp"; exit 1; }
pol=$(iptables -S INPUT | awk '/^-P INPUT/{print $3}')
echo "iptables INPUT policy: $pol"
iptables -S INPUT | grep -E 'DROP|REJECT' || echo "(không có luật DROP/REJECT trong INPUT)"
if [ "$pol" != ACCEPT ] || iptables -S INPUT | grep -qE 'DROP|REJECT'; then
  iptables -S INPUT | grep -qE -- '-p (vrrp|112) .*ACCEPT' || { echo "INPUT có chặn mà chưa cho VRRP – DỪNG, báo Claude"; exit 1; }
fi
nft list ruleset 2>/dev/null | grep -E 'hook input.*policy drop' && { echo "nftables input policy drop – DỪNG, báo Claude"; exit 1; } || true

echo "== Cài keepalived =="
command -v keepalived >/dev/null || apt-get install -y keepalived
id keepalived_script >/dev/null 2>&1 || useradd -r -s /usr/sbin/nologin -M keepalived_script
install -m 0755 -o root -g root "$D/hgvm-web-check.sh" /usr/local/sbin/hgvm-web-check.sh
[ -f /etc/keepalived/keepalived.conf ] && cp -n /etc/keepalived/keepalived.conf /etc/keepalived/keepalived.conf.bak-$(date +%Y%m%d)
install -m 0644 -o root -g root "$D/$CONF" /etc/keepalived/keepalived.conf
keepalived -t -f /etc/keepalived/keepalived.conf && echo "cấu hình hợp lệ"
systemctl enable keepalived
systemctl restart keepalived
sleep 15
journalctl -u keepalived --no-pager -n 12 -o cat
ip -br addr | grep -E '^(enp3s0|enp7s0)'
