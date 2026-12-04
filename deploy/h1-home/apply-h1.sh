#!/usr/bin/env bash
# H1 – đổi Caddy vuminh-home sang hgvm-caddy:2.11.2-cf + DNS-01 Cloudflare. CHẠY TRÊN vuminh-home, user vuminh (không sudo).
# Điều kiện: đã có image hgvm-caddy:2.11.2-cf (nạp từ .178) và file cloudflare.env (người dùng tự lưu).
set -euo pipefail
S=/opt/docker-stack/apps_data/caddy_stack; C=/opt/docker-stack/docker-compose.yml; N=$HOME/hgvm-ha/h1; T=$(date +%Y%m%d-%H%M)
[ "$(hostname)" = vuminh-home ] || { echo "SAI MÁY"; exit 1; }
[ -s $S/cloudflare.env ] || { echo "CHƯA CÓ $S/cloudflare.env – dừng"; exit 1; }
docker image inspect hgvm-caddy:2.11.2-cf >/dev/null
# bản đang chạy phải trùng bản đã duyệt (không ai sửa giữa chừng)
cmp -s $S/Caddyfile $N/Caddyfile.current || { echo "Caddyfile đã đổi so với bản duyệt – dừng"; exit 1; }
cmp -s $C $N/docker-compose.yml.current || { echo "docker-compose.yml đã đổi so với bản duyệt – dừng"; exit 1; }

echo "== 1. Giữ image cũ + sao lưu"
docker tag caddy:2 caddy:2-pre-h1
cp -p $S/Caddyfile $S/Caddyfile.bak-h1-$T
cp -p $C $C.bak-h1-$T
echo "$T" > $N/LAST_BACKUP

echo "== 2. caddy validate Caddyfile mới với token THẬT (không in token)"
docker run --rm --env-file $S/cloudflare.env -v $N/Caddyfile.new:/etc/caddy/Caddyfile:ro hgvm-caddy:2.11.2-cf \
  caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1 | grep -E "Valid configuration|Error" 

echo "== 3. Áp dụng + tạo lại RIÊNG container caddy (gián đoạn vài giây)"
cp $N/Caddyfile.new $S/Caddyfile
cp $N/docker-compose.yml.new $C
cd /opt/docker-stack && docker compose up -d --no-deps caddy
sleep 8
docker ps --filter name=^caddy$ --format '{{.Names}} {{.Image}} {{.Status}}'

echo "== 4. Thử từng site (qua 192.168.88.242)"
for h in phim.hgvm.io.vn phim.vuminh.online home.vuminh.online hgvm.io.vn nas240.vuminh.online nas250.vuminh.online netbird.hgvm.io.vn; do
  r=$(curl -sS -o /dev/null --max-time 8 -w '%{http_code} cert-ok' --resolve "$h:443:192.168.88.242" "https://$h/" 2>&1) || r="LỖI: $r"
  echo "$h -> $r"
done
curl -sS --max-time 5 --resolve phim.hgvm.io.vn:443:192.168.88.242 https://phim.hgvm.io.vn/healthz; echo
docker logs --since 2m caddy 2>&1 | grep -iE '"level":"(error|warn)"' | grep -v header_up | tail -5 || true
echo "Quay lại: bash $N/rollback-h1.sh"
