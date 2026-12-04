#!/usr/bin/env bash
# CHẠY TRÊN .178 (cron user vuminh). Kéo bản sao hgvm.db từ vuminh-home, PRAGMA integrity_check, rồi đổi symlink
# ~/hgvm-data/hgvm.db sang bản mới (nguyên tử). KHÔNG đồng bộ khi .178 đang giữ VIP (tránh ghi đè dữ liệu đang phục vụ).
set -euo pipefail
DATA=${DATA:-$HOME/hgvm-data}; SLOTS=$DATA/db-slots; VIP=192.168.88.244; KEEP=3
KEY=$HOME/.ssh/id_ed25519_dbsync
exec 9>"$DATA/.db-sync.lock"
if [ "${FORCE:-0}" = 1 ]; then   # handback: PHẢI có bản mới nhất -> chờ lượt đang chạy, bỏ qua = lỗi
  flock -w 120 9 || { echo "$(date '+%F %T') FORCE: không lấy được khoá"; exit 1; }
else
  flock -n 9 || { echo "$(date '+%F %T') đang có lần đồng bộ khác – bỏ qua"; exit 0; }
fi
holds_vip() { ip -4 -br addr show | grep -qw "$VIP"; }
[ "${FORCE:-0}" = 1 ] || { holds_vip && { echo "$(date '+%F %T') .178 đang giữ VIP – NGỪNG đồng bộ"; exit 0; }; }
# đang là ĐẦU NÃO (hgvm-role) -> bản này là bản gốc, tuyệt đối không kéo đè
is_brain() { grep -q '"role": *"brain"' /run/hgvm-role/state.json 2>/dev/null; }
is_brain && { echo "$(date '+%F %T') máy này đang là ĐẦU NÃO – không kéo DB"; exit $([ "${FORCE:-0}" = 1 ] && echo 1 || echo 0); }
mkdir -p "$SLOTS"
ts=$(date +%Y%m%d-%H%M%S); new="$SLOTS/hgvm-$ts.db"; part="$new.part"
trap 'rm -f "$part" "$part.gz"' EXIT
t0=$(date +%s)
ssh -T -i "$KEY" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 vuminh@192.168.88.242 > "$part.gz"
gunzip -c "$part.gz" > "$part"; rm -f "$part.gz"
chk=$(sqlite3 "$part" "PRAGMA integrity_check;" | head -3)
[ "$chk" = ok ] || { echo "$(date '+%F %T') LỖI integrity_check: $chk – giữ bản cũ"; exit 1; }
mv "$part" "$new"
{ { [ "${FORCE:-0}" != 1 ] && holds_vip; } || is_brain; } && { echo "$(date '+%F %T') vừa nhận VIP/lên đầu não – không đổi bản"; rm -f "$new"; exit $([ "${FORCE:-0}" = 1 ] && echo 1 || echo 0); }
ln -sfn "db-slots/$(basename "$new")" "$DATA/.hgvm.db.new"
mv -T "$DATA/.hgvm.db.new" "$DATA/hgvm.db"     # đổi symlink nguyên tử
# dọn bản cũ: giữ KEEP bản mới nhất (app tự chuyển sang bản mới ở truy vấn kế tiếp)
ls -1t "$SLOTS"/hgvm-*.db | tail -n +$((KEEP+1)) | while read -r f; do rm -f "$f" "$f-wal" "$f-shm"; done
echo "$(date '+%F %T') ok $(basename "$new") $(du -h "$new" | cut -f1) trong $(( $(date +%s) - t0 ))s"
