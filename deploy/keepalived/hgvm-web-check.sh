#!/bin/sh
# Kiểm tra WEB THẬT trên chính máy này: Caddy HTTPS + chứng chỉ hợp lệ + app trả /healthz ok.
# CHỈ bắt buộc phim.hgvm.io.vn (tên chính lâu dài). phim.vuminh.online là tên phụ, hết hạn 06/2027 – KHÔNG kiểm tra.
# Tham số 1: IP LAN của máy (KHÔNG dùng 127.0.0.1: Caddy coi là ngoài mạng nhà -> 403).
# CHẾ ĐỘ BẢO TRÌ: /run/hgvm-role/maintenance chứa thời điểm hết hạn (epoch); còn hạn -> báo khoẻ để VIP không nhảy
# khi khởi động lại Caddy/web có kế hoạch (bài học H1). Bật/tắt: hgvm_role.py maint on 15m | off.
IP=${1:?can IP LAN}
M=/run/hgvm-role/maintenance
if [ -r "$M" ]; then
  until=$(head -c 20 "$M" | tr -cd 0-9)
  [ -n "$until" ] && [ "$(date +%s)" -lt "$until" ] && exit 0
fi
H=phim.hgvm.io.vn
curl -fsS --max-time 3 --resolve "$H:443:$IP" "https://$H/healthz" 2>/dev/null | grep -Eq '"ok": *true'
