#!/usr/bin/env bash
# CHẠY TRÊN MÁY DỰ PHÒNG (cron user vuminh). Kéo bản sao hgvm.db từ ĐẦU NÃO, PRAGMA integrity_check, rồi đổi symlink
# <data>/hgvm.db sang bản mới (nguyên tử). KHÔNG đồng bộ khi máy này giữ VIP hoặc là đầu não (tránh ghi đè dữ liệu đang phục vụ).
# GĐ C: tham số hoá theo máy (mặc định theo hostname): .178 kéo từ home (.242), home kéo từ .178.
#   home: DATA=/opt/docker-stack/HGVM/Movie/data SRC=192.168.88.178 KEY=~/.ssh/id_ed25519_dbsync178
# Lần đầu ở máy có hgvm.db là FILE THẬT (home): sao lưu nhất quán sang db-slots/hgvm-pre-symlink-<ts>.db trước khi đổi
# thành symlink (bản đó KHÔNG bị dọn tự động – để quay lại).
set -euo pipefail
case "$(hostname)" in
  vuminh-home) D_DATA=/opt/docker-stack/HGVM/Movie/data; D_SRC=192.168.88.178; D_KEY=$HOME/.ssh/id_ed25519_dbsync178 ;;
  *)           D_DATA=$HOME/hgvm-data; D_SRC=192.168.88.242; D_KEY=$HOME/.ssh/id_ed25519_dbsync ;;
esac
DATA=${DATA:-$D_DATA}; SRC=${SRC:-$D_SRC}; KEY=${KEY:-$D_KEY}
SLOTS=$DATA/db-slots; VIP=192.168.88.244; KEEP=3
STATE=${STATE:-/run/hgvm-role/state.json}
exec 9>"$DATA/.db-sync.lock"
if [ "${FORCE:-0}" = 1 ]; then   # handback: PHẢI có bản mới nhất -> chờ lượt đang chạy, bỏ qua = lỗi
  flock -w 120 9 || { echo "$(date '+%F %T') FORCE: không lấy được khoá"; exit 1; }
else
  flock -n 9 || { echo "$(date '+%F %T') đang có lần đồng bộ khác – bỏ qua"; exit 0; }
fi
holds_vip() { ip -4 -br addr show | grep -qw "$VIP"; }
[ "${FORCE:-0}" = 1 ] || { holds_vip && { echo "$(date '+%F %T') $(hostname) đang giữ VIP – NGỪNG đồng bộ"; exit 0; }; }
# đang là ĐẦU NÃO (hgvm-role) -> bản này là bản gốc, tuyệt đối không kéo đè
is_brain() { grep -q '"role": *"brain"' "$STATE" 2>/dev/null; }
is_brain && { echo "$(date '+%F %T') máy này đang là ĐẦU NÃO – không kéo DB"; exit $([ "${FORCE:-0}" = 1 ] && echo 1 || echo 0); }
mkdir -p "$SLOTS"
ts=$(date +%Y%m%d-%H%M%S); new="$SLOTS/hgvm-$ts.db"; part="$new.part"
trap 'rm -f "$part" "$part.gz"' EXIT
t0=$(date +%s)
ssh -T -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 "vuminh@$SRC" > "$part.gz"
gunzip -c "$part.gz" > "$part"; rm -f "$part.gz"
chk=$(sqlite3 "$part" "PRAGMA integrity_check;" | head -3)
[ "$chk" = ok ] || { echo "$(date '+%F %T') LỖI integrity_check: $chk – giữ bản cũ"; exit 1; }
mv "$part" "$new"
{ { [ "${FORCE:-0}" != 1 ] && holds_vip; } || is_brain; } && { echo "$(date '+%F %T') vừa nhận VIP/lên đầu não – không đổi bản"; rm -f "$new"; exit $([ "${FORCE:-0}" = 1 ] && echo 1 || echo 0); }
if [ -f "$DATA/hgvm.db" ] && [ ! -L "$DATA/hgvm.db" ]; then   # lần đầu: file thật -> giữ bản sao để quay lại
  pre="$SLOTS/hgvm-pre-symlink-$ts.db"
  sqlite3 "$DATA/hgvm.db" ".backup '$pre'"
  [ "$(sqlite3 "$pre" 'PRAGMA integrity_check;' | head -1)" = ok ] || { echo "$(date '+%F %T') LỖI sao lưu file thật – không đổi"; rm -f "$pre" "$new"; exit 1; }
  echo "$(date '+%F %T') hgvm.db là file thật -> đã sao lưu $(basename "$pre") (giữ lại, không tự dọn)"
fi
ln -sfn "db-slots/$(basename "$new")" "$DATA/.hgvm.db.new"
mv -T "$DATA/.hgvm.db.new" "$DATA/hgvm.db"     # đổi symlink nguyên tử
# dọn bản cũ: giữ KEEP bản mới nhất (app tự chuyển sang bản mới ở truy vấn kế tiếp)
ls -1t "$SLOTS"/hgvm-2*.db | tail -n +$((KEEP+1)) | while read -r f; do rm -f "$f" "$f-wal" "$f-shm"; done
echo "$(date '+%F %T') ok $(basename "$new") $(du -h "$new" | cut -f1) trong $(( $(date +%s) - t0 ))s"
