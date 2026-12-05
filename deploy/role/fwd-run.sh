#!/usr/bin/env bash
# (Tạo lại) container hgvm-fwd trên HOME với bảng chuyển tiếp $1 (FWD_MAP). Gọi bởi role-tv.sh; KHÔNG làm gì nếu container
# đang chạy với ĐÚNG bảng đó (gọi lại khi hgvm-role khởi động lại không làm rớt kết nối). "stop" = gỡ container.
# Image: python:3.10-slim (đã có trên home – hgvm_server dùng). Chạy user 1000, read-only, bỏ mọi capability.
set -euo pipefail
DOCKER=${DOCKER:-docker}; NAME=${FWD_NAME:-hgvm-fwd}; IMG=${FWD_IMAGE:-python:3.10-slim}
PY=${FWD_PY:-/usr/local/lib/hgvm-role/hgvm-fwd.py}
M=${1:?FWD_MAP|stop}
if [ "$M" = stop ]; then $DOCKER rm -f "$NAME" >/dev/null 2>&1 || true; echo "fwd: $NAME đã gỡ"; exit 0; fi
cur=$($DOCKER inspect -f '{{.State.Running}} {{index .Config.Labels "hgvm.fwd"}}' "$NAME" 2>/dev/null || true)
if [ "$cur" = "true $M" ]; then echo "fwd: $NAME đang chạy đúng bảng – giữ nguyên"; exit 0; fi
$DOCKER image inspect "$IMG" >/dev/null 2>&1 || { echo "fwd: thiếu image $IMG"; exit 1; }
$DOCKER rm -f "$NAME" >/dev/null 2>&1 || true
$DOCKER run -d --name "$NAME" --restart unless-stopped --network host -u 1000:1000 --read-only --cap-drop ALL \
  --security-opt no-new-privileges:true --log-opt max-size=1m --log-opt max-file=2 --label "hgvm.fwd=$M" \
  -e FWD_MAP="$M" -v "$PY:/fwd/hgvm-fwd.py:ro" --entrypoint python3 "$IMG" /fwd/hgvm-fwd.py >/dev/null
sleep 1
[ "$($DOCKER inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)" = true ] || { echo "fwd: $NAME KHÔNG chạy:"; $DOCKER logs --tail 5 "$NAME" 2>&1; exit 1; }
echo "fwd: $NAME chạy: $M"
