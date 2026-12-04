#!/usr/bin/env bash
# Sao lưu kho git ~/hgvm-yt/src thành git bundle (1 file, khôi phục: git clone <file>). Chạy trên .178 (cron vuminh).
# Đích: HDD .178 (/srv/yt/backup/src) + NAS khi có thư mục ghi được (NAS_DIR). Giữ 30 bản.
set -euo pipefail
SRC=$HOME/hgvm-yt/src
# NAS: Xpen240 Kho-Phim/.hgvm-backup/hgvm-src (gắn ghi riêng, tài khoản hgvm-writer). Thư mục không có -> chỉ lưu HDD.
NAS_DIR=${NAS_DIR:-/mnt/xpen240-backup/hgvm-src}; [ -d "$NAS_DIR" ] || { echo "$(date '+%F %T') CẢNH BÁO: không thấy $NAS_DIR – chỉ lưu HDD"; NAS_DIR=; }
OUTS=(/srv/yt/backup/src $NAS_DIR)
f=hgvm-src-$(date +%Y%m%d-%H%M).bundle; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
git -C "$SRC" bundle create -q "$tmp/$f" --all
git -C "$SRC" bundle verify -q "$tmp/$f" >/dev/null 2>&1
for o in "${OUTS[@]}"; do
  [ -n "$o" ] || continue
  mkdir -p "$o" && cp "$tmp/$f" "$o/" && ls -1t "$o"/hgvm-src-*.bundle | tail -n +31 | xargs -r rm -f
  echo "$(date '+%F %T') ok $o/$f $(du -h "$o/$f" | cut -f1)"
done
