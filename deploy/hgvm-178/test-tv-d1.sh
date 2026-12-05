#!/usr/bin/env bash
# D-1b – THỬ hgvm-tv trên .178 bằng BẢN SAO DB, cách ly hoàn toàn (chạy trên .178, user vuminh, không sudo):
#  - bản sao ~/hgvm-data/hgvm.db (sqlite backup, chỉ đọc nguồn) trong thư mục tạm; xoá khoá Telegram/TMDB/… trong bản sao;
#    tạo user thử "d1test" + phiên TV trong BẢN SAO (không đụng DB thật)
#  - mạng docker --internal (không ra Internet: không thể gọi Telegram/TMDB/NetBird), không publish cổng nào;
#    TV nghe 127.0.0.1 trong netns riêng, web tạm chỉ trong mạng internal; NAS gắn chỉ đọc; không nạp /srv/yt/secrets
#  - kiểm 7 mục, in bằng chứng (không in khoá/biến môi trường/token), xoá sạch container/mạng/thư mục tạm khi xong.
set -euo pipefail
R=/home/vuminh/hgvm-yt; W=${1:?thư mục tạm}; IMG_WEB=hgvm-movie:178; NET=hgvm-d1net; WEB=hgvm-d1web; TV=hgvm-tv-d1
RD=$(mktemp -d -p "$W" d1-XXXX); mkdir -p "$RD/data"; chmod 700 "$RD"
pass=0; fail=0
ok() { echo "  ĐẠT  $*"; pass=$((pass+1)); }
no() { echo "  SAI  $*"; fail=$((fail+1)); }
cleanup() {
  docker rm -f $TV $WEB >/dev/null 2>&1 || true
  docker network rm $NET >/dev/null 2>&1 || true
  rm -rf "$RD"
  echo "== dọn: container $(docker ps -a --format '{{.Names}}' | grep -cE "^($TV|$WEB)$" || true), mạng $(docker network ls --format '{{.Name}}' | grep -c "^$NET$" || true), thư mục tạm $([ -e "$RD" ] && echo CÒN || echo đã xoá)"
}
trap cleanup EXIT
REAL0=$(docker inspect hgvm-movie --format '{{.Id}} {{.State.StartedAt}}'); DB0=$(readlink ~/hgvm-data/hgvm.db)

echo "== chuẩn bị bản sao DB"
python3 - ~/hgvm-data/hgvm.db "$RD/data/hgvm.db" <<'PY'
import sqlite3, sys
src = sqlite3.connect("file:%s?mode=ro" % sys.argv[1], uri=True)
dst = sqlite3.connect(sys.argv[2])
src.backup(dst); dst.close(); src.close()
PY
docker run --rm --network none -u 1000:1000 -v "$RD/data:/data" -e HGVM_DATA_DIR=/data --entrypoint python3 $IMG_WEB -c '
import secrets, time
from app import db, security
n = db.x("DELETE FROM settings WHERE key LIKE ? OR key LIKE ? OR key LIKE ? OR key LIKE ? OR key LIKE ?",
         ("telegram%", "%token%", "%key%", "%secret%", "%pass%")).rowcount
now = int(time.time())
uid = db.x("INSERT INTO users(username, display_name, pw_hash, role, created_at) VALUES(?,?,?,?,?)",
           ("d1test", "D1 test", security.hash_password(secrets.token_urlsafe(16)), "user", now)).lastrowid
tok = "hgvmtv_" + secrets.token_urlsafe(32)
db.x("INSERT INTO sessions(token_hash,user_id,account_id,created_at,expires_at,last_seen_at,ip,user_agent) VALUES(?,?,?,?,?,?,?,?)",
     (security.token_hash(tok), uid, uid, now, now + 3600, now, "127.0.0.1", "D1 test"))
open("/data/.tok", "w").write(tok)
left = db.q1("SELECT COUNT(*) FROM settings WHERE key LIKE ? OR key LIKE ? OR key LIKE ?", ("telegram%", "%key%", "%token%"))[0]
print("  bản sao: xoá %d khoá trong settings (còn %d), user thử id=%d, phiên TV hạn 1 giờ" % (n, left, uid))
'
chmod 600 "$RD/data/.tok"
docker network create --internal $NET >/dev/null
SUB=$(docker network inspect $NET --format '{{range .IPAM.Config}}{{.Subnet}}{{end}}')
echo "== mạng $NET internal=$(docker network inspect $NET --format '{{.Internal}}') subnet=$SUB"
docker run -d --name $WEB --network $NET -u 1000:1000 -v "$RD/data:/data" \
  --mount type=bind,source=/mnt/xpen240,target=/media/xpen240,readonly,bind-propagation=rslave \
  --mount type=bind,source=/mnt/xpen250,target=/media/xpen250,readonly,bind-propagation=rslave \
  -e HGVM_STANDBY=0 -e HGVM_SCHEDULER=0 -e HGVM_TRANSLATE_URL= -e HGVM_CLOUD_ROOT=/nonexistent -e HGVM_CLOUD_AUTO=0 \
  -e HGVM_HWACCEL=none -e HGVM_ROOTS=xpen240=/media/xpen240,xpen250=/media/xpen250 \
  -e HGVM_HOST_ROOTS=xpen240=/mnt/xpen240,xpen250=/mnt/xpen250 -e HGVM_LAN_CIDRS=192.168.88.0/24,127.0.0.0/8 \
  -e HGVM_ADMIN_CIDRS=127.0.0.0/8 -e HGVM_TRUSTED_PROXIES="$SUB" -e TZ=Asia/Ho_Chi_Minh $IMG_WEB >/dev/null
TV_NAME=$TV TV_NETWORK=$NET TV_RESTART=no TV_PORT=18092 TV_BIND=127.0.0.1 TV_DATA="$RD/data" TV_MAIN=http://$WEB:8000 \
  TV_ENV_FILES=/nonexistent TV_NB_API=http://127.0.0.1:9/api TV_HEALTH_WAIT=45 bash $R/deploy/hgvm-178/tv-run.sh | sed 's/^/  /'
for i in $(seq 30); do [ "$(docker inspect -f '{{.State.Health.Status}}' $WEB)" = healthy ] && break; sleep 2; done

# gọi TV từ BÊN TRONG netns của nó (127.0.0.1:18092); token đọc từ file trong bản sao, không in
T() { docker exec -i $TV python3 - "$@"; }
cat > "$RD/c.py" <<'PY'
import json, sys, urllib.request, urllib.error
B = "http://127.0.0.1:18092"; TOK = open("/data/.tok").read().strip()
def call(method, path, body=None, tok=TOK, raw=False):
    h = {"Content-Type": "application/json"}
    if tok: h["Authorization"] = "Bearer " + tok
    req = urllib.request.Request(B + path, data=None if body is None else json.dumps(body).encode(), method=method, headers=h)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            d = r.read(); return r.status, (d if raw else (json.loads(d) if d[:1] in (b"{", b"[") else d))
    except urllib.error.HTTPError as e:
        d = e.read(); return e.code, (json.loads(d) if d[:1] == b"{" else d[:200])
PY
docker cp "$RD/c.py" $TV:/tmp/c.py >/dev/null

echo "== 1. healthz"
r=$(T <<'PY'
exec(open("/tmp/c.py").read()); s, d = call("GET", "/healthz", tok=None); print(s, (d.decode(errors="replace") if isinstance(d, bytes) else json.dumps(d))[:120])
PY
); [[ "$r" == 200* ]] && ok "TV healthz: $r" || no "TV healthz: $r"
echo "== 2. đăng nhập TV (phiên trong bản sao) / 3. proxy sang web"
r=$(T <<'PY'
exec(open("/tmp/c.py").read())
s1, d1 = call("GET", "/api/auth/me"); s0, _ = call("GET", "/api/auth/me", tok="hgvmtv_sai"); s2, d2 = call("GET", "/api/home")
u = (d1.get("user") or d1) if isinstance(d1, dict) else {}
print(s1, u.get("username"), s0, s2, len(json.dumps(d2)) if s2 == 200 else str(d2)[:100])
PY
); set -- $r
[ "$1" = 200 ] && [ "$2" = d1test ] && [ "$3" = 401 ] && ok "token TV đúng -> 200 user=$2; token sai -> $3" || no "đăng nhập: $r"
[ "$4" = 200 ] && ok "proxy /api/home qua web tạm -> 200 ($5 byte JSON)" || no "proxy /api/home: $4 $5"

echo "== 4. phát 1 phim H.264 + 1 phim HEVC 10-bit"
docker exec -i $TV python3 - > "$RD/pick" <<'PY'
import os, sqlite3
c = sqlite3.connect("file:/data/hgvm.db?mode=ro", uri=True)
roots = {"xpen240": "/media/xpen240", "xpen250": "/media/xpen250"}
def pick(where):
    for fid, tid, rk, rel, h in c.execute("""SELECT f.id, f.title_id, f.root_key, f.rel_path, f.height FROM files f JOIN titles t ON t.id=f.title_id
            WHERE f.status='active' AND f.episode_id IS NULL AND t.kind='movie' AND f.duration > 1200 AND """ + where +
            " ORDER BY f.size LIMIT 40"):
        if os.path.exists(os.path.join(roots.get(rk, "/x"), rel)):
            return "%s %s %s" % (tid, fid, h)
    return "- - -"
print(pick("f.vcodec='h264' AND f.pix_fmt='yuv420p'"))
print(pick("f.vcodec='hevc' AND f.pix_fmt LIKE '%10%'"))
PY
i=0; while read -r tid fid h; do i=$((i+1)); kind=$([ $i = 1 ] && echo "H.264" || echo "HEVC 10-bit")
  [ "$tid" != - ] || { no "$kind: không tìm thấy file đọc được trên NAS"; continue; }
  r=$(T "$tid" "$fid" <<'PY'
exec(open("/tmp/c.py").read())
tid, fid = sys.argv[1], sys.argv[2]
caps = {"hevc": False, "hevc10": False, "maxh": 1080}       # TV không giải HEVC -> HEVC phải chuyển mã
s, d = call("POST", "/tv/play", {"title_id": tid, "file_id": fid, "caps": caps})
if s != 200: print("play", s, str(d)[:150]); sys.exit()
sid = d.get("sid") or d.get("session") or ""
m3u = d.get("playlist") or ("/tv/s/%s/media.m3u8" % sid)
s2, pl = call("GET", m3u, raw=True); pl = pl.decode(errors="replace") if isinstance(pl, bytes) else str(pl)
sid = sid or m3u.split("/")[3]
s3, init = call("GET", "/tv/s/%s/init.mp4" % sid, raw=True)
s4, seg = call("GET", "/tv/s/%s/seg/0.m4s" % sid, raw=True)
s5, _ = call("POST", "/tv/s/%s/progress" % sid, {"pos": 123.0, "paused": False})
print("ok", s2, pl.count("#EXTINF"), s3, len(init) if isinstance(init, bytes) else 0, s4, len(seg) if isinstance(seg, bytes) else 0, s5, d.get("mode") or d.get("how") or "-", sid)
PY
)
  set -- $r
  if [ "$1" = ok ] && [ "$2" = 200 ] && [ "$4" = 200 ] && [ "$6" = 200 ] && [ "${7:-0}" -gt 10000 ]; then
    ok "$kind (${h}p): m3u8 $3 đoạn, init $5 B, đoạn 0 $7 B, chế độ ${9}"; echo "$tid ${10}" >> "$RD/played"
  else no "$kind: $r"; fi
done < "$RD/pick"
docker logs $TV 2>&1 | grep -oE "(vaapi|h264_vaapi|hevc_vaapi|copy|remux|libx264)[^\"]{0,60}" | sort | uniq -c | head -5 | sed 's/^/     log: /'
docker exec $TV sh -c 'ps -eo args | grep -E "^ffmpeg" | grep -oE "(-hwaccel [a-z]+|-c:v [a-z0-9_]+|-vaapi_device [^ ]+)" | sort | uniq -c' | sed 's/^/     ffmpeg: /' || true

echo "== 5. tiến độ xem ghi vào BẢN SAO DB"
n=$(docker exec $TV python3 -c "
import sqlite3; c=sqlite3.connect('file:/data/hgvm.db?mode=ro', uri=True)
print(c.execute(\"SELECT COUNT(*) FROM progress p JOIN users u ON u.id=p.user_id WHERE u.username='d1test' AND p.position BETWEEN 100 AND 130\").fetchone()[0])")
[ "${n:-0}" -ge 1 ] && ok "progress d1test (pos 123) có $n dòng trong bản sao" || no "progress: $n"
nreal=$(python3 -c "
import sqlite3; c=sqlite3.connect('file:$HOME/hgvm-data/hgvm.db?mode=ro', uri=True)
print(c.execute(\"SELECT COUNT(*) FROM users WHERE username='d1test'\").fetchone()[0])")
[ "$nreal" = 0 ] && ok "DB thật (~/hgvm-data) KHÔNG có user d1test" || no "DB thật có d1test: $nreal"

echo "== 6. gia nhập đường hầm khi không có NetBird"
r=$(T <<'PY'
exec(open("/tmp/c.py").read())
s, d = call("POST", "/tv/tunnel/enroll", {"name": "d1", "model": "test", "device_id": "d1test"})
print(s, (d.get("error") if isinstance(d, dict) else str(d))[:120])
PY
)
code=${r%% *}; [[ "$code" =~ ^[45][0-9][0-9]$ ]] && [ "$(docker inspect -f '{{.State.Running}}' $TV)" = true ] && ok "enroll -> $r; TV vẫn chạy" || no "enroll: $r"

echo "== 7. không gọi Telegram/TMDB/NetBird thật"
net=$(docker exec $TV python3 -c "
import socket
for h in ('api.telegram.org','api.themoviedb.org','1.1.1.1'):
    try: socket.create_connection((h,443),3); print(h,'KẾT NỐI ĐƯỢC')
    except Exception as e: print(h,'chặn:',type(e).__name__)" | tr '\n' ';')
[[ "$net" != *"KẾT NỐI ĐƯỢC"* ]] && ok "mạng internal chặn ra ngoài: $net" || no "ra Internet được: $net"
tg=$(docker logs $TV 2>&1 | grep -ciE "telegram|getUpdates|sendMessage" || true); tw=$(docker logs $WEB 2>&1 | grep -ciE "telegram|getUpdates" || true)
nb=$(docker logs $TV 2>&1 | grep -ci "netbird.hgvm\|setup-keys" || true)
[ "$tg" = 0 ] && [ "$tw" = 0 ] && ok "log: 0 dòng Telegram (TV/web), $nb dòng NetBird thật; settings không còn khoá Telegram" || no "log Telegram TV=$tg web=$tw"

REAL1=$(docker inspect hgvm-movie --format '{{.Id}} {{.State.StartedAt}}')
[ "$REAL0" = "$REAL1" ] && ok "web .178 thật không bị khởi động lại" || no "web .178 thật đổi: $REAL0 -> $REAL1"
echo "   symlink DB thật: trước $DB0 / sau $(readlink ~/hgvm-data/hgvm.db) (chỉ db-sync đổi)"
ss -ltn | grep -qE ':(18092|18090) ' && no "có cổng 18090/18092 nghe trên máy" || ok "máy .178 không nghe cổng 18090/18092 (chỉ trong netns riêng)"
echo "KẾT QUẢ D-1b: $pass đạt, $fail sai"; [ $fail = 0 ]
