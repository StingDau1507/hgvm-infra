#!/usr/bin/env bash
# CHẠY TRÊN MÁY DỰ PHÒNG (cron user vuminh, sau db-sync). Kéo các mục data/ (không DB) + cache/images từ ĐẦU NÃO qua
# khoá riêng (máy kia: data-export.sh = rrsync -ro + danh sách cho phép). KHÔNG chạy khi máy này giữ VIP / là đầu não.
# KHÔNG --delete: chỉ thêm/cập nhật; bỏ *.log; giới hạn băng thông (BWLIMIT KiB/s, mặc định 10240) (máy kia hỏng/trống không thể xoá data máy này). FORCE=1 (handback): chờ khoá, lỗi = dừng.
set -euo pipefail
case "$(hostname)" in
  vuminh-home) D_DATA=/opt/docker-stack/HGVM/Movie/data; D_SRC=192.168.88.178; D_KEY=$HOME/.ssh/id_ed25519_datasync178 ;;
  *)           D_DATA=$HOME/hgvm-data; D_SRC=192.168.88.242; D_KEY=$HOME/.ssh/id_ed25519_datasync ;;
esac
DATA=${DATA:-$D_DATA}; SRC=${SRC:-$D_SRC}; KEY=${KEY:-$D_KEY}; VIP=192.168.88.244
STATE=${STATE:-/run/hgvm-role/state.json}
ITEMS=${ITEMS:-"subs import vi-detect tv-app yt-cookies.json dup_plan.json ltta_diff.json xpen240-sao-luu-uu-tien.txt"}
RSYNC=${RSYNC:-rsync}
exec 8>"$DATA/.data-sync.lock"
if [ "${FORCE:-0}" = 1 ]; then flock -w 120 8 || { echo "$(date '+%F %T') FORCE: không lấy được khoá"; exit 1; }
else flock -n 8 || { echo "$(date '+%F %T') data-sync đang chạy – bỏ qua"; exit 0; }; fi
holds_vip() { ip -4 -br addr show | grep -qw "$VIP"; }
is_brain() { grep -q '"role": *"brain"' "$STATE" 2>/dev/null; }
if is_brain || { [ "${FORCE:-0}" != 1 ] && holds_vip; }; then
  echo "$(date '+%F %T') máy này giữ VIP/là đầu não – không kéo data"; exit $([ "${FORCE:-0}" = 1 ] && echo 1 || echo 0)
fi
src=(); for i in $ITEMS; do src+=(":$i"); done
src[0]="vuminh@$SRC${src[0]}"
t0=$(date +%s)
# --ignore-missing-args: mục chưa có ở đầu não (vd import/ trước lần đầu) không làm lỗi cả lượt
DRYF=(); [ "${DRY:-0}" = 1 ] && DRYF=(--dry-run --stats)     # DRY=1: chỉ liệt kê, không ghi
# Bỏ *.log (05/12/2026, người dùng): nhật ký chạy ~97% dung lượng import/, không cần cho thế chỗ; *.json trạng thái vẫn chép.
# --bwlimit: KiB/s (mặc định 10240 ≈ 10 MB/s, đổi bằng BWLIMIT). Không --delete.
# --no-owner --no-group (05/12/2026): chạy bằng user vuminh, không đổi chủ/nhóm được file của root có sẵn ở đích
# (vd import/crontab-root.bak-* trên home: root:root) -> rsync mã 23 làm hỏng handback ngược. File mới vẫn là vuminh.
"$RSYNC" -a --no-owner --no-group "${DRYF[@]}" --ignore-missing-args --exclude='*.tmp' --exclude='.*.tmp' --exclude='*.log' \
  --bwlimit="${BWLIMIT:-10240}" --timeout=120 \
  -e "ssh -T -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10" "${src[@]}" "$DATA/"
echo "$(date '+%F %T') data ok trong $(( $(date +%s) - t0 ))s"
# cache/images (05/12/2026): ảnh poster/backdrop/tập do scanner ĐẦU NÃO tạo và KHÔNG tự tạo lại ở máy kia -> kéo bổ sung,
# không --delete, mỗi IMG_EVERY phút (mặc định 30; FORCE=1/handback: luôn kéo). IMAGES=0 để tắt. ~290k file: lượt không
# đổi gì chỉ dò danh sách (vài giây). Lỗi phần ảnh KHÔNG làm hỏng lượt (trừ FORCE=1).
STAMP="$DATA/.img-sync.stamp"
if [ "${IMAGES:-1}" = 1 ] && { [ "${FORCE:-0}" = 1 ] || [ -z "$(find "$STAMP" -mmin -"${IMG_EVERY:-30}" 2>/dev/null)" ]; }; then
  t1=$(date +%s); mkdir -p "$DATA/cache/images"
  if "$RSYNC" -a --no-owner --no-group "${DRYF[@]}" --exclude='*.tmp' --bwlimit="${BWLIMIT:-10240}" --timeout=300 \
       -e "ssh -T -i $KEY -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10" \
       "vuminh@$SRC:cache/images/" "$DATA/cache/images/"; then
    [ "${DRY:-0}" = 1 ] || touch "$STAMP"
    echo "$(date '+%F %T') images ok trong $(( $(date +%s) - t1 ))s"
  else
    rc=$?; echo "$(date '+%F %T') images LỖI rsync $rc"; if [ "${FORCE:-0}" = 1 ]; then exit $rc; fi
  fi
fi
