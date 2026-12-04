#!/usr/bin/env bash
# CHẠY TRÊN vuminh-home bằng user vuminh (KHÔNG sudo): đưa mã GĐ A+B vào /opt/docker-stack/HGVM/Movie, build, chạy lại web.
#   bash ~/hgvm-ha/deploy-code-home.sh ~/hgvm-ha/code-<commit>.tgz           (DRY=1: chỉ kiểm, không đổi gì)
# Hành vi web giữ như cũ (HGVM_STANDBY=0, scheduler bật, YouTube qua file, kênh tắt). DB thật chỉ THÊM 2 bảng (workers, jobs).
# Runner trên host (tools/import_runner.py) KHÔNG khởi động lại ở đây – file mới chỉ có hiệu lực khi người dùng tự restart.
set -euo pipefail
[ "$(hostname)" = vuminh-home ] || { echo "SAI MÁY"; exit 1; }
PKG=${1:?đường dẫn code-*.tgz}; APP=/opt/docker-stack/HGVM/Movie; TS=$(date +%Y%m%d-%H%M%S); BK=~/hgvm-ha/code-bak-$TS
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
tar -xzf "$PKG" -C "$T"; C=$(cat "$T/commit")
echo "== 1. kiểm file trên home đúng bản chụp (không ai sửa từ 04/12)"
bad=0
while read -r h f; do
  if [ "$h" = NEW ]; then [ ! -e "$APP/$f" ] || { echo "ĐÃ CÓ (không mong đợi): $f"; bad=1; }
  else [ "$(sha256sum "$APP/$f" | cut -d' ' -f1)" = "$h" ] || { echo "LỆCH: $f"; bad=1; }; fi
done < "$T/base.sha"
[ $bad = 0 ] || { echo "DỪNG: mã trên home khác bản chụp – báo lại để gộp"; exit 1; }
echo "   đạt ($(wc -l < "$T/files.txt") file)"
[ "${DRY:-0}" = 1 ] && { echo "DRY=1: dừng ở đây"; exit 0; }
echo "== 2. sao lưu: file cũ -> $BK.tgz, image hgvm-movie:latest -> hgvm-movie:pre-$C"
(cd "$APP" && tar -czf "$BK.tgz" $(grep -v '^NEW' "$T/base.sha" | awk '{print $2}'))
docker tag hgvm-movie:latest "hgvm-movie:pre-$C"
grep '^NEW' "$T/base.sha" | awk '{print $2}' > "$BK.new-files"
echo "== 3. chép mã mới"
cp -r "$T/new/." "$APP/"
echo "== 4. build (web vẫn chạy bản cũ trong lúc build)"
(cd "$APP" && docker compose build -q hgvm-movie)
echo "== 5. bảo trì 15 phút (VIP không nhảy) rồi chạy lại web"
[ -d /run/hgvm-role ] && [ -w /run/hgvm-role ] || { echo "thiếu /run/hgvm-role (bước H-1) – DỪNG trước khi restart"; exit 1; }
echo $(( $(date +%s) + 900 )) > /run/hgvm-role/maintenance
(cd "$APP" && docker compose up -d hgvm-movie)
for i in $(seq 1 60); do st=$(docker inspect -f '{{.State.Health.Status}}' hgvm-movie 2>/dev/null || true); [ "$st" = healthy ] && break; sleep 2; done
echo "   health=$st"
curl -s --resolve phim.hgvm.io.vn:443:192.168.88.242 https://phim.hgvm.io.vn/healthz; echo
rm -f /run/hgvm-role/maintenance
[ "$st" = healthy ] || { echo "WEB KHÔNG KHOẺ – quay lại: bash ~/hgvm-ha/role/rollback-code-home.sh $TS $C"; exit 1; }
echo "XONG. Quay lại nếu cần: bash ~/hgvm-ha/role/rollback-code-home.sh $TS $C"
