#!/usr/bin/env bash
# CHẠY TRÊN .178: (tạo lại) container dịch vụ TV hgvm-tv – bản .178 của tvsvc/run.sh (home). Gọi bởi role-tv.sh (brain)
# hoặc tay. Mặc định = chạy THẬT (cổng 8092, DB ~/hgvm-data). Thử (D-1b) bằng biến: TV_NAME TV_PORT TV_BIND TV_DATA TV_MAIN
# TV_ENV_FILES TV_EXTRA_ENV, TV_STANDBY (0/1), TV_NETWORK (mặc định host), TV_RESTART. Khác home: không --gpus (VAAPI UHD 630), image hgvm-tv:178 build từ kho
# (build-tv-image.sh), NetBird API qua https://netbird.hgvm.io.vn/api (NetBird trên home chỉ nghe 127.0.0.1).
# Khoá: /srv/yt/secrets/hgvm.env (như web .178) + /srv/yt/secrets/hgvm-tv.env (PAT NetBird – D-1d, người dùng tự ghi; thiếu
# thì bỏ qua -> không duyệt/gia nhập đường hầm được, phần xem vẫn chạy).
# netbird.hgvm.io.vn -> TV_NETBIRD_IP (mặc định 192.168.88.242 = NetBird trên home) bằng --add-host: DNS công cộng trả IP WAN,
# sau C-6 VIP nằm trên .178 -> hairpin vào chính nó treo. GĐ D chuyển NetBird sang .178 thì PHẢI sửa TV_NETBIRD_IP.
# Tin proxy thêm .242/.243: sau D-2 hgvm-gate/thiết bị LAN tới TV .178 qua bộ chuyển tiếp TCP trên home (nguồn = home),
# gate gửi X-Forwarded-For (IP đường hầm 10.77.x) -> phải tin home để giữ đúng IP khách như hôm nay.
set -euo pipefail
DOCKER=${DOCKER:-docker}
NAME=${TV_NAME:-hgvm-tv}; PORT=${TV_PORT:-8092}; BIND=${TV_BIND:-0.0.0.0}; IMG=${TV_IMAGE:-hgvm-tv:178}
DATA=${TV_DATA:-/home/vuminh/hgvm-data}; MAIN=${TV_MAIN:-http://127.0.0.1:8090}; STANDBY=${TV_STANDBY:-0}
ENVS=${TV_ENV_FILES:-/srv/yt/secrets/hgvm.env /srv/yt/secrets/hgvm-tv.env}
case "$STANDBY" in 0|1) ;; *) echo "TV_STANDBY phải 0/1"; exit 2 ;; esac
$DOCKER image inspect "$IMG" >/dev/null 2>&1 || { echo "chưa có image $IMG – chạy build-tv-image.sh"; exit 1; }
ef=(); for f in $ENVS; do [ -r "$f" ] && ef+=(--env-file "$f"); done
# đọc đúng 2 biến mạng (không đọc/in khoá khác) – như run.sh: TV thêm mạng IoT 192.168.40.0/24, tin Caddy docker
LAN=$(grep -h -m1 '^HGVM_LAN_CIDRS=' $ENVS 2>/dev/null | head -1 | cut -d= -f2- || true)
TP=$(grep -h -m1 '^HGVM_TRUSTED_PROXIES=' $ENVS 2>/dev/null | head -1 | cut -d= -f2- || true)
TV_LAN="${LAN:-192.168.88.0/24,127.0.0.0/8,::1/128},${HGVM_TV_EXTRA_LAN:-192.168.40.0/24}"
TV_TP="${TP:-127.0.0.0/8,::1/128},172.18.0.0/16,${TV_HOME_PROXIES:-192.168.88.242/32,192.168.88.243/32}"
extra=(); for kv in ${TV_EXTRA_ENV:-}; do extra+=(-e "$kv"); done
$DOCKER rm -f "$NAME" >/dev/null 2>&1 || true
$DOCKER run -d --name "$NAME" --restart "${TV_RESTART:-unless-stopped}" --network "${TV_NETWORK:-host}" \
  --device /dev/dri:/dev/dri --group-add 44 --group-add 993 -u 1000:1000 \
  --security-opt no-new-privileges:true --log-opt max-size=10m --log-opt max-file=3 \
  "${ef[@]}" \
  -e HGVM_LAN_CIDRS="$TV_LAN" -e HGVM_TRUSTED_PROXIES="$TV_TP" -e TZ=Asia/Ho_Chi_Minh \
  -e HGVM_ROOTS=xpen240=/media/xpen240,xpen250=/media/xpen250 -e HGVM_HOST_ROOTS=xpen240=/mnt/xpen240,xpen250=/mnt/xpen250 \
  -e HGVM_HWACCEL=vaapi -e HGVM_VAAPI_DEVICE=/dev/dri/renderD128 -e HGVM_TV_MAX_TRANSCODES=${TV_MAX_TRANSCODES:-3} \
  -e HGVM_DATA_DIR=/data -e HGVM_STANDBY="$STANDBY" \
  -e HGVM_TV_MAIN="$MAIN" -e HGVM_TV_PUBLIC_URL="${TV_PUBLIC_URL:-http://192.168.88.243:8092}" \
  -e HGVM_TV_PORT="$PORT" -e HGVM_TV_BIND="$BIND" \
  -e HGVM_NB_API="${TV_NB_API:-https://netbird.hgvm.io.vn/api}" -e HGVM_NB_MGMT=https://netbird.hgvm.io.vn \
  -e HGVM_NB_GROUP="${TV_NB_GROUP:-dc3hs1ddtavc73ajfi6g}" -e HGVM_TUNNEL_TARGET="${TV_TUNNEL_TARGET:-10.77.173.220:8092}" \
  --add-host "netbird.hgvm.io.vn:${TV_NETBIRD_IP:-192.168.88.242}" \
  "${extra[@]}" \
  --mount type=bind,source=/mnt/xpen240,target=/media/xpen240,readonly,bind-propagation=rslave \
  --mount type=bind,source=/mnt/xpen250,target=/media/xpen250,readonly,bind-propagation=rslave \
  -v "$DATA:/data" \
  "$IMG" >/dev/null
for i in $(seq 1 "${TV_HEALTH_WAIT:-30}"); do
  st=$($DOCKER inspect -f '{{.State.Health.Status}}' "$NAME" 2>/dev/null || true)
  [ "$st" = healthy ] && break; sleep 2
done
echo "tv: $NAME cổng $BIND:$PORT standby=$STANDBY health=${st:-?}"
[ "${st:-}" = healthy ]
