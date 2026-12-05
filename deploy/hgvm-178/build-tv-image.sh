#!/usr/bin/env bash
# CHẠY TRÊN .178 (user vuminh, không sudo): build image hgvm-tv:178 từ kho.
#  1. image web hgvm-movie:178 phải có (build từ ~/hgvm-yt/src bằng compose .178 – cũng chỉ từ kho);
#  2. gắn tag image TV cũ (nếu có) thành hgvm-tv:178-prev để quay lại; 3. build Dockerfile.tv với ngữ cảnh ~/hgvm-yt/src.
# Không chạy/khởi động lại container nào. Quay lại: docker tag hgvm-tv:178-prev hgvm-tv:178 (rồi chạy lại tv-run.sh nếu đang chạy).
# Mang sang máy khác (nếu cần, vd home thế chỗ): docker save hgvm-tv:178 | gzip > hgvm-tv-178.tgz ; bên kia: docker load < …
set -euo pipefail
R=/home/vuminh/hgvm-yt; DOCKER=${DOCKER:-docker}; BASE=${BASE:-hgvm-movie:178}; IMG=${IMG:-hgvm-tv:178}
[ -z "$(git -C $R/src status --porcelain -- tvsvc app tools ':!*.pyc')" ] || { echo "src có thay đổi chưa commit (tvsvc/app/tools) – commit trước"; exit 1; }
$DOCKER image inspect "$BASE" >/dev/null 2>&1 || { echo "chưa có $BASE – build: docker compose -f $R/deploy/hgvm-178/docker-compose.yml build hgvm-movie"; exit 1; }
if $DOCKER image inspect "$IMG" >/dev/null 2>&1; then $DOCKER tag "$IMG" "${IMG}-prev"; echo "bản cũ: ${IMG}-prev"; fi
$DOCKER build -q --build-arg BASE="$BASE" -f $R/deploy/hgvm-178/Dockerfile.tv -t "$IMG" \
  --label hgvm.src="$(git -C $R/src rev-parse --short HEAD)" $R/src
echo "$IMG từ src $(git -C $R/src rev-parse --short HEAD) (nền $BASE)"
