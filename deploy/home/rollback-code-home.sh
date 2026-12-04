#!/usr/bin/env bash
# CHẠY TRÊN vuminh-home (vuminh): trả mã + image về trước deploy-code-home.sh.  bash rollback-code-home.sh <TS> <commit>
# (2 bảng workers/jobs thêm vào DB vẫn để lại – bản cũ không dùng tới, vô hại.)
set -euo pipefail
[ "$(hostname)" = vuminh-home ] || { echo "SAI MÁY"; exit 1; }
TS=${1:?TS}; C=${2:?commit}; APP=/opt/docker-stack/HGVM/Movie; BK=~/hgvm-ha/code-bak-$TS
tar -xzf "$BK.tgz" -C "$APP"
while read -r f; do rm -f "$APP/$f"; done < "$BK.new-files"
docker tag "hgvm-movie:pre-$C" hgvm-movie:latest
[ -w /run/hgvm-role ] && echo $(( $(date +%s) + 600 )) > /run/hgvm-role/maintenance
(cd "$APP" && docker compose up -d hgvm-movie)
sleep 20; docker inspect -f '{{.State.Health.Status}}' hgvm-movie; rm -f /run/hgvm-role/maintenance
