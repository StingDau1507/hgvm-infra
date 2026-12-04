#!/bin/sh
# CHẠY TRÊN vuminh-home, CHỈ qua khoá SSH đồng bộ của .178 (command= trong authorized_keys).
# Sao lưu trực tuyến hgvm.db (sqlite .backup, mở chỉ đọc) vào /dev/shm rồi in ra stdout dạng gzip; luôn xoá file tạm.
set -eu
DB=/opt/docker-stack/HGVM/Movie/data/hgvm.db
T=$(mktemp -p /dev/shm hgvm-sync.XXXXXX)
trap 'rm -f "$T"' EXIT INT TERM
nice -n 10 sqlite3 -readonly "$DB" ".backup '$T'"
nice -n 10 gzip -1 -c "$T"
