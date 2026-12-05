#!/usr/bin/env bash
# CHẠY TRÊN .178 (user vuminh, không sudo). Kiểm worker API đi qua Caddy .178 TRƯỚC C-6, không đụng web thật:
# container tạm "hgvm-wtest" (image hgvm-movie:178, KHÔNG standby, KHÔNG scheduler) với DB MỚI TRỐNG trong thư mục tạm,
# KHÔNG nạp /srv/yt/secrets (không khoá Telegram/TMDB/…), KHÔNG gắn media/cloud. Gọi API từ BÊN TRONG container caddy
# (IP 172.18.0.3 – đúng đường proxy thật) với X-Forwarded-For như Caddy đặt. Xong thì xoá container + thư mục tạm.
set -euo pipefail
W=${1:?thư mục tạm}; IMG=${IMG:-hgvm-movie:178}; N=hgvm-wtest
TP=$(grep -E '^HGVM_TRUSTED_PROXIES=' /srv/yt/secrets/hgvm.env | cut -d= -f2-)   # chỉ đọc 3 dòng mạng, không khoá
AC=$(grep -E '^HGVM_ADMIN_CIDRS=' /srv/yt/secrets/hgvm.env | cut -d= -f2-)
LC=$(grep -E '^HGVM_LAN_CIDRS=' /srv/yt/secrets/hgvm.env | cut -d= -f2-)
RD=$(mktemp -d -p "$W" run-XXXX); mkdir -p "$RD/data" "$RD/lib/empty"; chmod -R 777 "$RD"   # DB mới mỗi lần
cleanup() { docker rm -f $N >/dev/null 2>&1 || true; docker run --rm -v "$RD:/x" --entrypoint sh "$IMG" -c 'rm -rf /x/*' >/dev/null 2>&1 || true; rm -rf "$RD"; }
docker rm -f $N >/dev/null 2>&1 || true; trap cleanup EXIT
docker run -d --name $N --network hgvm -v "$RD/data:/data" -v "$RD/lib:/media:ro" \
  -e HGVM_STANDBY=0 -e HGVM_SCHEDULER=0 -e HGVM_ROOTS=t=/media/empty -e HGVM_HOST_ROOTS=t=/nonexistent \
  -e HGVM_CLOUD_ROOT=/nonexistent -e HGVM_CLOUD_AUTO=0 -e HGVM_TRANSLATE_URL= -e HGVM_HWACCEL=none \
  -e HGVM_TRUSTED_PROXIES="$TP" -e HGVM_ADMIN_CIDRS="$AC" -e HGVM_LAN_CIDRS="$LC" "$IMG" >/dev/null
for i in $(seq 60); do docker exec caddy wget -qO- http://$N:8000/healthz >/dev/null 2>&1 && break; sleep 1; done
docker exec caddy wget -qO- http://$N:8000/healthz; echo
TOK=$(docker exec $N python3 -m app.worker_api create t-home '{}')            # token trong DB TẠM, không in
pass=0; fail=0
call() {  # $1 nơi gọi (caddy|khac) $2 XFF $3 token -> mã HTTP
  local hdr=(--header "X-Forwarded-For: $2"); [ -n "$3" ] && hdr+=(--header "Authorization: Bearer $3")
  if [ "$1" = caddy ]; then
    docker exec caddy wget -S -qO- "${hdr[@]}" --post-data='{"caps":{"yt":true}}' --header 'Content-Type: application/json' \
      http://$N:8000/api/worker/hello 2>&1 | grep -o 'HTTP/1.[01] [0-9]*' | tail -1 | cut -d' ' -f2
  else
    docker run --rm --network hgvm --entrypoint python3 "$IMG" -c "
import urllib.request as u,sys
r=u.Request('http://$N:8000/api/worker/hello',data=b'{}',headers={'X-Forwarded-For':'$2','Authorization':'Bearer $3','Content-Type':'application/json'})
try: print(u.urlopen(r).status)
except Exception as e: print(getattr(e,'code','ERR'))"
  fi
}
chk() { local got; got=$(call "$2" "$3" "$4") || true; if [ "$got" = "$5" ]; then echo "ĐẠT  $1 -> $got"; pass=$((pass+1)); else echo "SAI  $1 -> $got (mong $5)"; fail=$((fail+1)); fi; }
chk "qua Caddy, IP home .242, token đúng"          caddy 192.168.88.242 "$TOK" 200
chk "qua Caddy, IP home .243, token đúng"          caddy 192.168.88.243 "$TOK" 200
chk "qua Caddy, NetBird 100.64.x, token đúng"      caddy 100.70.1.2     "$TOK" 200
chk "qua Caddy, IP Internet, token đúng"           caddy 8.8.8.8        "$TOK" 403
chk "qua Caddy, IP home, token sai"                caddy 192.168.88.242 "hw_sai" 401
chk "qua Caddy, IP home, không token"              caddy 192.168.88.242 ""       401
chk "container KHÁC giả XFF .242 (không tin)"      khac  192.168.88.242 "$TOK" 403
docker exec $N python3 -c "import sqlite3;r=sqlite3.connect('/data/hgvm.db').execute(\"SELECT name,last_ip FROM workers\").fetchall();print('last_ip ghi nhận:',r)"
docker exec $N python3 -m app.worker_api revoke t-home
chk "sau revoke, token cũ"                         caddy 192.168.88.242 "$TOK" 401
unset TOK
echo "KẾT QUẢ: $pass đạt, $fail sai"; [ $fail = 0 ]
