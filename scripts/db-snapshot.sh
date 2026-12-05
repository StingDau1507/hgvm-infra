#!/usr/bin/env bash
# CHẠY TRÊN .178 (user vuminh): chụp DB đầu não MỘT lần lên NAS. Chỉ ĐỌC DB nguồn (sqlite3 -readonly .backup).
# Bước: .backup ra thư mục tạm cục bộ -> integrity_check bản sao -> gzip -> chép lên NAS -> so sha256 -> xoá bản tạm.
# Đích mặc định: /mnt/xpen240-backup/db-snapshots/hgvm-<YYYYmmdd-HHMMSS>-<máy>.db.gz (ngoài brain/).
# Biến thử: SRC, OUT, TMPD.
set -euo pipefail
SRC=${SRC:-/home/vuminh/hgvm-data/hgvm.db}
OUT=${OUT:-/mnt/xpen240-backup/db-snapshots}
TMPD=${TMPD:-/srv/yt/tmp}
T=$(date +%Y%m%d-%H%M%S); N="hgvm-$T-$(hostname -s).db"; F="$TMPD/$N"
trap 'rm -f "$F" "$F.gz" "$F-wal" "$F-shm"' EXIT
[ -e "$SRC" ] || { echo "LỖI: không có $SRC"; exit 1; }
mkdir -p "$TMPD"
t0=$(date +%s)
sqlite3 -readonly "$SRC" ".timeout 10000" ".backup '$F'"
sqlite3 "$F" 'PRAGMA journal_mode=DELETE;' >/dev/null      # bản sao (không phải nguồn) thành 1 tệp độc lập
chk=$(sqlite3 -readonly "$F" 'PRAGMA integrity_check;' | head -1)
[ "$chk" = ok ] || { echo "LỖI integrity_check bản sao: $chk"; exit 1; }
rows=$(sqlite3 -readonly "$F" 'SELECT (SELECT count(*) FROM titles)||" titles, "||(SELECT count(*) FROM files)||" files";')
gzip -1 "$F"
mkdir -p "$OUT"
cp "$F.gz" "$OUT/$N.gz.part"
a=$(sha256sum < "$F.gz" | cut -c1-64); b=$(sha256sum < "$OUT/$N.gz.part" | cut -c1-64)
[ "$a" = "$b" ] || { rm -f "$OUT/$N.gz.part"; echo "LỖI: sha256 trên NAS khác bản cục bộ"; exit 1; }
mv "$OUT/$N.gz.part" "$OUT/$N.gz"
echo "ĐẠT $OUT/$N.gz $(du -h "$OUT/$N.gz" | cut -f1) sha256=${a:0:16} integrity=ok ($rows) trong $(( $(date +%s) - t0 ))s"
