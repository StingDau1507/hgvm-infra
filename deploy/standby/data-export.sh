#!/bin/sh
# CHẠY TRÊN MÁY ĐẦU NÃO, CHỈ qua khoá SSH đồng bộ data của máy kia (command= , from=, restrict):
#   command="<thư mục>/data-export.sh",from="<IP máy kia>",restrict ssh-ed25519 ... hgvm-data-sync
# Chỉ cho rsync ĐỌC (rrsync -ro) trong thư mục data, và chỉ các mục trong danh sách (không DB – DB đi bằng db-export,
# không db-slots/backups). Cache ảnh: CHỈ cache/images (ảnh do scanner đầu não tạo, KHÔNG tự tạo lại – 05/12/2026). Chỉ khi máy này là ĐẦU NÃO (như db-export).
set -eu
case "$(hostname)" in
  vuminh-home) DATA=${HGVM_DATA:-/opt/docker-stack/HGVM/Movie/data} ;;
  *)           DATA=${HGVM_DATA:-/home/vuminh/hgvm-data} ;;
esac
STATE=${HGVM_STATE:-/run/hgvm-role/state.json}
RRSYNC=${RRSYNC:-/usr/bin/rrsync}
ALLOW="subs import vi-detect tv-app yt-cookies.json dup_plan.json ltta_diff.json xpen240-sao-luu-uu-tien.txt"
deny() { echo "data-export: từ chối – $1" >&2; exit 2; }
grep -q '"role": *"brain"' "$STATE" 2>/dev/null || deny "máy này ($(hostname)) không phải ĐẦU NÃO"
cmd=${SSH_ORIGINAL_COMMAND:-}
case "$cmd" in
  "rsync --server --sender "*) ;;
  *) deny "chỉ nhận rsync đọc: ${cmd:-<trống>}" ;;
esac
case "$cmd" in *[\;\&\|\`\$\<\>\\]*) deny "ký tự lạ" ;; esac
# đối số sau " . " là đường dẫn nguồn; mỗi đường dẫn phải nằm trong ALLOW (mục gốc), không có ..
paths=${cmd#* . }; keep=""
[ "$paths" != "$cmd" ] || deny "thiếu đường dẫn"
for p in $paths; do
  case "/$p/" in */../*) deny "đường dẫn có .." ;; esac
  top=${p%%/*}
  ok=0; for a in $ALLOW; do [ "$top" = "$a" ] && ok=1; done
  case "$p" in cache/images|cache/images/*) ok=1 ;; esac     # chỉ ảnh, không phần khác của cache/
  [ $ok = 1 ] || deny "mục không cho phép: $p"
  [ -e "$DATA/$p" ] && keep="${keep:+$keep }$p"     # rrsync từ chối mục chưa có -> bỏ (vd import/ trước lần đầu)
done
[ -n "${keep:-}" ] || deny "không có mục nào tồn tại"
SSH_ORIGINAL_COMMAND="${cmd%% . *} . $keep"; export SSH_ORIGINAL_COMMAND
exec "$RRSYNC" -ro "$DATA"
