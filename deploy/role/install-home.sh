#!/usr/bin/env bash
# GĐ A – cài hgvm-role trên vuminh-home THEO TỪNG BƯỚC (mỗi bước người dùng duyệt riêng; xem docs/home-install-list.md).
#   sudo bash install-home.sh webcheck  # H-1: web-check có chế độ bảo trì + /run/hgvm-role (keepalived KHÔNG reload)
#   sudo bash install-home.sh observe   # H-4: cài + chạy CHẾ ĐỘ QUAN SÁT (không ghi lease, không hook, không prio)
#   sudo bash install-home.sh active    # H-6: bỏ quan sát (ghi prio/hook) – CHỈ sau khi có lease holder=home
#   sudo bash install-home.sh keepalived# H-7: keepalived theo vai trò (prio = 100 + 50 khi brain) – trong giờ vắng
# Mọi bước sao lưu file cũ (*.bak-role-<ngày>), không đụng web phim ngoài hook đã duyệt.
set -euo pipefail
[ "$(hostname)" = vuminh-home ] || { echo "SAI MÁY (cần vuminh-home)"; exit 1; }
S=$(cd "$(dirname "$0")" && pwd); L=/usr/local/lib/hgvm-role; D=$(date +%Y%m%d-%H%M)
case "${1:?webcheck|observe|active|keepalived}" in
webcheck)
  cp -p /usr/local/sbin/hgvm-web-check.sh /usr/local/sbin/hgvm-web-check.sh.bak-role-$D 2>/dev/null || true
  install -m 0755 "$S/hgvm-web-check.sh" /usr/local/sbin/hgvm-web-check.sh
  install -m 0644 "$S/hgvm-role.tmpfiles" /etc/tmpfiles.d/hgvm-role.conf
  systemd-tmpfiles --create /etc/tmpfiles.d/hgvm-role.conf
  ls -ld /run/hgvm-role; /usr/local/sbin/hgvm-web-check.sh 192.168.88.242 && echo "web-check: khoẻ"
  echo $(( $(date +%s) + 60 )) > /run/hgvm-role/maintenance
  /usr/local/sbin/hgvm-web-check.sh 0.0.0.0 && echo "bảo trì: báo khoẻ dù IP sai (đúng)"; rm -f /run/hgvm-role/maintenance
  /usr/local/sbin/hgvm-web-check.sh 0.0.0.0 || echo "hết bảo trì: IP sai -> lỗi (đúng)" ;;
observe)
  install -d -m 0755 $L /etc/hgvm-role/hooks
  install -m 0644 "$S/hgvm_role.py" "$S/smb_time.py" $L/
  install -m 0755 "$S/role-web.sh" "$S/role-tv.sh" "$S/hgvm-ctl.sh" $L/
  install -m 0755 "$S/hooks/brain" "$S/hooks/secondary" "$S/hooks/fenced" /etc/hgvm-role/hooks/
  echo 'HGVM_COMPOSE=/opt/docker-stack/HGVM/Movie/docker-compose.yml' > /etc/hgvm-role/web.env
  install -m 0644 "$S/hgvm-role-home.json" /etc/hgvm-role.json
  install -m 0644 "$S/hgvm-role.tmpfiles" /etc/tmpfiles.d/hgvm-role.conf
  systemd-tmpfiles --create /etc/tmpfiles.d/hgvm-role.conf
  sed 's#run$#run --observe#' "$S/hgvm-role.service" > /etc/systemd/system/hgvm-role.service
  grep -q -- '--observe' /etc/systemd/system/hgvm-role.service || { echo "không đặt được --observe"; exit 1; }
  systemctl daemon-reload; systemctl enable hgvm-role; systemctl restart hgvm-role   # restart: nạp mã mới khi cài lại
  sleep 15; journalctl -u hgvm-role -n 8 --no-pager -o cat ;;
active)
  test -f /mnt/xpen240-backup/brain/lease.json || { echo "CHƯA có lease – khởi tạo trước (H-6)"; exit 1; }
  install -m 0644 "$S/hgvm-role.service" /etc/systemd/system/hgvm-role.service
  systemctl daemon-reload; systemctl restart hgvm-role
  sleep 20; cat /run/hgvm-role/state.json; echo; echo "prio=$(cat /run/hgvm-role/prio)" ;;
keepalived)
  [ "$(cat /run/hgvm-role/prio 2>/dev/null)" = 50 ] || { echo "home chưa là brain (prio≠50) – DỪNG để không mất VIP"; exit 1; }
  cp /etc/keepalived/keepalived.conf /etc/keepalived/keepalived.conf.bak-role-$D
  install -m 0755 "$S/hgvm-web-check.sh" /usr/local/sbin/hgvm-web-check.sh
  install -m 0644 "$S/keepalived-home-role.conf" /etc/keepalived/keepalived.conf
  keepalived -t -f /etc/keepalived/keepalived.conf
  systemctl reload keepalived
  sleep 10; journalctl -u keepalived -n 6 --no-pager -o cat; ip -br addr show enp7s0
  echo "Quay lại: cp /etc/keepalived/keepalived.conf.bak-role-$D /etc/keepalived/keepalived.conf && systemctl reload keepalived" ;;
*) echo "bước lạ"; exit 2 ;;
esac
