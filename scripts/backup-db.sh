#!/usr/bin/env bash
# Sao lưu /srv/yt/data/yt.db -> /srv/yt/backup/yt-YYYYmmdd-HHMM.db.gz (sqlite3 .backup, kiểm integrity), giữ 30 ngày.
# Chạy trên máy .178 (cron của user vuminh). Biến DB/OUT có thể đặt từ ngoài để thử.
set -euo pipefail
DB=${DB:-/srv/yt/data/yt.db}; OUT=${OUT:-/srv/yt/backup}
[ -f "$DB" ] || { echo "chưa có $DB – bỏ qua"; exit 0; }
f="$OUT/yt-$(date +%Y%m%d-%H%M).db"
sqlite3 "$DB" ".backup '$f'"
sqlite3 "$f" "PRAGMA integrity_check;" | grep -qx ok || { echo "LỖI integrity $f"; exit 1; }
gzip -f "$f"
find "$OUT" -name 'yt-*.db.gz' -mtime +30 -delete
