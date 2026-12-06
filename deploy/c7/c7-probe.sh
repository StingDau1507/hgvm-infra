#!/usr/bin/env bash
# Đo điều kiện C-7 tự động (.178, user vuminh, KHÔNG sudo). Người dùng chốt 05–06/12/2026: 24 giờ LIÊN TỤC từ mốc
# (gói ổn định 2 xong): không "VRRP_Script(chk_web) failed" (.178), không "Entering BACKUP" (.178), không "database is locked"
# (log web), healthz p99 < 1 s (đo 10 phút mỗi 2 giờ).
#   c7-probe.sh mark "2026-12-06 09:00:00"   đặt mốc C-7 (người dùng/Claude đặt tay sau khi triển khai – KHÔNG tự đặt)
#   c7-probe.sh probe [giây=600]            đo 1 lần, ghi 1 dòng vào $C7_LOG (cron mỗi 2 giờ – người dùng tự cài)
#   c7-probe.sh report                      bảng các lần đo từ mốc + kết luận ĐẠT / CHƯA ĐẠT / CHƯA ĐỦ 24 GIỜ
# Chỉ đọc: curl healthz qua VIP, journalctl keepalived, docker logs hgvm-movie. Không gửi Telegram, không đổi gì.
set -uo pipefail
DIR=${C7_DIR:-$HOME/hgvm-ha}
C7_LOG=${C7_LOG:-$DIR/c7-healthz.log}
C7_MARK=${C7_MARK:-$DIR/c7-mark}
URL=${C7_URL:-https://phim.hgvm.io.vn/healthz}
RESOLVE=${C7_RESOLVE:-phim.hgvm.io.vn:443:192.168.88.244}
VIP=${C7_VIP:-192.168.88.244}
IFACE=${C7_IFACE:-enp3s0}
STEP=${C7_STEP:-2}
NEED_H=${C7_NEED_H:-24}
# lệnh đo (thay được khi chạy test)
_curl()  { ${C7_CURL:-curl} -s -o /dev/null -w '%{http_code} %{time_total}' --max-time 10 --resolve "$RESOLVE" "$URL"; }
_jctl()  { ${C7_JCTL:-journalctl} -u keepalived --since "$1" --no-pager -o cat 2>/dev/null; }
_dlogs() { ${C7_DLOGS:-docker} logs --since "$1" hgvm-movie 2>&1; }
_ipa()   { ${C7_IPA:-ip} -4 addr show "$IFACE" 2>/dev/null; }

mark_epoch() { [ -s "$C7_MARK" ] && head -1 "$C7_MARK"; }

cmd_mark() {
  local t=${1:?thiếu giờ, vd "2026-12-06 09:00:00"} e
  e=$(date -d "$t" +%s) || { echo "giờ không hợp lệ: $t"; exit 2; }
  mkdir -p "$DIR"; echo "$e" > "$C7_MARK"
  echo "mốc C-7: $(date -d "@$e" '+%F %T') (đủ 24 giờ lúc $(date -d "@$((e + NEED_H * 3600))" '+%F %T'))"
}

cmd_probe() {
  local secs=${1:-600} m since t0 end out lat n code tm
  m=$(mark_epoch) || { echo "chưa có mốc C-7 ($C7_MARK) – chạy: $0 mark \"<giờ>\""; exit 2; }
  since=$(date -d "@$m" '+%F %T'); t0=$(date '+%F %T'); end=$(( $(date +%s) + secs ))
  lat=$(mktemp); n=0
  while [ "$(date +%s)" -lt "$end" ]; do
    out=$(_curl) || true; code=${out%% *}; tm=${out##* }
    [ "$code" = 200 ] || tm=10      # lỗi/timeout tính như 10 s (chắc chắn vượt 1 s)
    echo "$tm" >> "$lat"; n=$((n + 1)); sleep "$STEP"
  done
  local stats fails backup locked stalls vip
  stats=$(sort -g "$lat" | awk '{a[NR]=$1} END{ if(NR==0){print "n=0"; exit}
      i=int(NR*0.99+0.999); if(i<1)i=1; if(i>NR)i=NR; o=0; for(k=1;k<=NR;k++) if(a[k]>=1) o++;
      printf "n=%d p50=%.3f p95=%.3f p99=%.3f max=%.3f over1s=%d", NR, a[int(NR*0.5+0.999)], a[int(NR*0.95+0.999)], a[i], a[NR], o }')
  rm -f "$lat"
  local J D
  J=$(_jctl "$since"); D=$(_dlogs "$(date -d "@$m" --iso-8601=seconds)")
  fails=$(grep -c 'VRRP_Script(chk_web) failed' <<<"$J")
  backup=$(grep -c 'Entering BACKUP' <<<"$J")
  locked=$(grep -ci 'database is locked' <<<"$D")
  stalls=$(grep -c 'vòng sự kiện đứng' <<<"$D")
  vip=$(_ipa | grep -c " $VIP/") || true
  mkdir -p "$DIR"
  echo "$t0 $stats chk_web_failed=$fails backup=$backup locked=$locked stalls=$stalls vip178=$vip" | tee -a "$C7_LOG"
}

cmd_report() {
  local m now
  m=$(mark_epoch) || { echo "chưa có mốc C-7"; exit 2; }
  now=$(date +%s)
  echo "mốc C-7: $(date -d "@$m" '+%F %T') – đã qua $(( (now - m) / 3600 )) giờ / cần $NEED_H giờ"
  [ -s "$C7_LOG" ] || { echo "chưa có lần đo nào"; echo "KẾT LUẬN: CHƯA ĐỦ DỮ LIỆU"; exit 1; }
  awk -v m="$m" -v now="$now" -v need="$NEED_H" '
    { cmd = "date -d \"" $1 " " $2 "\" +%s"; cmd | getline e; close(cmd); if (e < m) next
      row++; print
      for (i = 3; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] }
      if (v["p99"] + 0 >= 1) bad = bad " p99≥1s@" $2
      if (v["n"] + 0 < 100) bad = bad " ít-mẫu@" $2
      if (v["vip178"] + 0 != 1) bad = bad " VIP-không-ở-.178@" $2
      last_f = v["chk_web_failed"]; last_b = v["backup"]; last_l = v["locked"]; first = first ? first : e }
    END {
      if (!row) { print "KẾT LUẬN: CHƯA ĐỦ DỮ LIỆU (chưa có lần đo sau mốc)"; exit 1 }
      if (last_f + 0) bad = bad " chk_web_failed=" last_f
      if (last_b + 0) bad = bad " Entering_BACKUP=" last_b
      if (last_l + 0) bad = bad " database_is_locked=" last_l
      if (bad != "") { print "KẾT LUẬN: CHƯA ĐẠT –" bad; exit 1 }
      if (now - m < need * 3600) { printf "KẾT LUẬN: TỚI GIỜ ĐẠT, CHƯA ĐỦ %d GIỜ (%d lần đo)\n", need, row; exit 3 }
      if (row < need / 2) { printf "KẾT LUẬN: THIẾU LẦN ĐO (%d < %d) – xem lại cron\n", row, need / 2; exit 1 }
      printf "KẾT LUẬN: ĐẠT (%d lần đo, đủ %d giờ)\n", row, need }' "$C7_LOG"
}

case "${1:-}" in
  mark) shift; cmd_mark "$@" ;;
  probe) shift; cmd_probe "$@" ;;
  report) cmd_report ;;
  *) echo "dùng: $0 mark \"<giờ>\" | probe [giây] | report"; exit 2 ;;
esac
