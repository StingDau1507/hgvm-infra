#!/bin/sh
# CHẠY TRÊN MÁY ĐẦU NÃO, CHỈ qua khoá SSH đồng bộ của máy kia (command= trong authorized_keys, from=, restrict).
# Sao lưu trực tuyến hgvm.db (sqlite .backup, mở chỉ đọc) vào /dev/shm rồi in ra stdout dạng gzip; luôn xoá file tạm.
# GĐ C: dùng chung cho cả hai chiều (home -> .178 và .178 -> home). Chỉ xuất khi máy này là ĐẦU NÃO (hgvm-role
# state.json role=brain): máy dự phòng không được cho máy kia kéo bản cũ của nó (vd home kéo từ .178 lúc .178 chưa là brain).
# Đóng băng (freeze khi handback) không đổi state.json -> máy đang trả quyền vẫn xuất được bản cuối.
set -eu
case "$(hostname)" in
  vuminh-home) DB=${HGVM_DB:-/opt/docker-stack/HGVM/Movie/data/hgvm.db} ;;
  *)           DB=${HGVM_DB:-/home/vuminh/hgvm-data/hgvm.db} ;;
esac
STATE=${HGVM_STATE:-/run/hgvm-role/state.json}
grep -q '"role": *"brain"' "$STATE" 2>/dev/null || { echo "db-export: máy này ($(hostname)) không phải ĐẦU NÃO – từ chối xuất" >&2; exit 3; }
T=$(mktemp -p "${TMPDIR_EXPORT:-/dev/shm}" hgvm-sync.XXXXXX)
trap 'rm -f "$T"' EXIT INT TERM
nice -n 10 sqlite3 -readonly "$DB" ".backup '$T'"
nice -n 10 gzip -1 -c "$T"
