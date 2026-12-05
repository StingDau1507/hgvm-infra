#!/usr/bin/env bash
# CHẠY TRÊN .178 (user vuminh, không sudo, CHỈ ĐỌC) – phần .178 của kiểm trước C-6 (phần home: c3-home.sh precheck).
# Trọng tâm: sau C-6 VIP .244 nằm trên CHÍNH .178 -> mọi thứ trên .178 gọi tên miền hệ thống qua IP công cộng (DNS
# 1.1.1.1/8.8.8.8 -> 1.53.142.47) sẽ đi hairpin vào chính nó và treo (như NX1 ở home). Kiểm đường NỘI BỘ thay thế.
# Không đọc/in khoá: file PAT chỉ kiểm quyền + số dòng; gọi NetBird KHÔNG token (mong 401).
set -uo pipefail
R=/home/vuminh/hgvm-yt; DOCKER=${DOCKER:-docker}; CURL=${CURL:-curl}
bad=0; warn=0
ok() { echo "  ĐẠT  $*"; }; no() { echo "  SAI  $*"; bad=$((bad+1)); }; wn() { echo "  LƯU Ý $*"; warn=$((warn+1)); }
echo "== precheck .178 $(date '+%F %T')"
# 1. vai trò/web/TV hiện tại
st=$(python3 -c "import json;d=json.load(open('/run/hgvm-role/state.json'));print(d.get('role'),d.get('lease_anomaly'))" 2>/dev/null)
[ "$st" = "secondary None" ] && [ "$(cat /run/hgvm-role/prio 2>/dev/null)" = 0 ] && ok ".178 secondary, prio 0" || no ".178 vai trò: $st"
hz=$($CURL -sk -m 5 --resolve phim.hgvm.io.vn:443:192.168.88.178 https://phim.hgvm.io.vn/healthz || true)
[[ "$hz" == *'"standby":true'* ]] && ok "web .178 dự phòng, khoẻ" || no "web .178: $hz"
[ "$($DOCKER ps -a --format '{{.Names}}' | grep -c '^hgvm-tv$')" = 0 ] && ok "chưa có container hgvm-tv (chỉ chạy khi brain)" || wn "đang có container hgvm-tv trên .178"
# 2. TV sẵn sàng (D-1)
$DOCKER image inspect hgvm-tv:178 >/dev/null 2>&1 && ok "image hgvm-tv:178 có ($($DOCKER image inspect hgvm-tv:178 --format '{{index .Config.Labels "hgvm.src"}}'))" || no "thiếu image hgvm-tv:178"
for p in "/usr/local/lib/hgvm-role/role-tv.sh $R/deploy/role/role-tv.sh" "/usr/local/lib/hgvm-role/hgvm-ctl.sh $R/deploy/role/hgvm-ctl.sh" \
         "/etc/hgvm-role/hooks/brain $R/deploy/role/hooks/brain" "/etc/hgvm-role/hooks/secondary $R/deploy/role/hooks/secondary" \
         "/etc/hgvm-role/hooks/fenced $R/deploy/role/hooks/fenced" "/etc/hgvm-role/tv.env $R/deploy/role/tv-178.env"; do
  set -- $p; [ "$(sha256sum < "$1" 2>/dev/null)" = "$(sha256sum < "$2")" ] || no "đã cài lệch kho: $1"; done; ok "hook/role-tv/hgvm-ctl/tv.env đã cài = kho (lệch thì có dòng SAI ở trên)"
F=/srv/yt/secrets/hgvm-tv.env
[ -f "$F" ] && [ "$(stat -c %a "$F")" = 600 ] && [ "$(grep -c '^HGVM_NB_PAT=.' "$F")" = 1 ] && ok "PAT NetBird: $F 600, 1 dòng (không đọc nội dung)" || no "PAT NetBird thiếu/sai quyền ($F)"
# 3. ĐƯỜNG NỘI BỘ tới tên miền hệ thống (hairpin sau C-6)
for n in phim.hgvm.io.vn netbird.hgvm.io.vn; do
  ip=$(getent hosts $n | awk '{print $1; exit}')
  case "$ip" in 192.168.*) ok "máy .178 phân giải $n -> $ip (nội bộ)";;
    *) wn "máy .178 phân giải $n -> ${ip:-?} (IP công cộng) – chỉ an toàn nếu KHÔNG tiến trình nào trên .178 gọi tên này (rà soát 05/12: chỉ hgvm-tv gọi netbird -> --add-host)";; esac
done
grep -q -- '--add-host "netbird.hgvm.io.vn:' $R/deploy/hgvm-178/tv-run.sh && ok "tv-run.sh: hgvm-tv phân giải netbird qua --add-host" || no "tv-run.sh CHƯA có --add-host netbird (hgvm-tv sẽ gọi NetBird qua IP công cộng -> treo sau C-6)"
nbip=$(sed -n 's/.*TV_NETBIRD_IP:-\([0-9.]*\)}.*/\1/p' $R/deploy/hgvm-178/tv-run.sh | head -1); nbip=${nbip:-192.168.88.242}
c=$($CURL -s -m 8 -o /dev/null -w '%{http_code}' --resolve netbird.hgvm.io.vn:443:$nbip https://netbird.hgvm.io.vn/api/setup-keys || true)
[ "$c" = 401 ] && ok "NetBird API qua đường nội bộ $nbip: $c (không token – đúng)" || no "NetBird API qua $nbip: $c (mong 401)"
c=$($CURL -sk -m 8 -o /dev/null -w '%{http_code}' --resolve phim.hgvm.io.vn:443:192.168.88.244 https://phim.hgvm.io.vn/healthz || true)
[ "$c" = 200 ] && ok "phim qua VIP .244 nội bộ: $c" || no "phim qua VIP .244: $c"
# 4. đồng bộ
l=$(tail -1 ~/hgvm-data/db-sync.log); t=$(date -d "$(echo "$l" | cut -c1-19)" +%s 2>/dev/null || echo 0)
[[ "$l" == *" ok "* ]] && [ $(( $(date +%s) - t )) -lt 420 ] && ok "db-sync gần nhất: $l" || no "db-sync: $l"
l=$(tail -1 ~/hgvm-data/data-sync.log); [[ "$l" == *"data ok"* ]] && ok "data-sync gần nhất: $l" || no "data-sync: $l"
if [ $bad = 0 ]; then echo "KẾT QUẢ precheck .178: SẴN SÀNG ($warn lưu ý)"; else echo "KẾT QUẢ precheck .178: CHƯA SẴN SÀNG ($bad SAI) – KHÔNG làm C-6"; exit 1; fi
