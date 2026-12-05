#!/usr/bin/env bash
# Test c3-home.sh takeover off|on (C-4/C-7) và token (C-5a) – không đụng máy thật: docker/systemctl/curl giả, thư mục tạm.
set -uo pipefail
S=$(cd "$(dirname "$0")/.." && pwd)/deploy/home/c3-home.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
chk() { if eval "$2"; then echo "  ĐẠT: $1"; pass=$((pass+1)); else echo "  HỎNG: $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
# systemctl giả: restart -> ghi state.json mới (role theo $NEWROLE), đếm lần gọi
cat > "$T/bin/systemctl" <<'X'
#!/bin/sh
echo "$*" >> "$T_LOG"
python3 -c "import json,time,sys; json.dump({'role':sys.argv[2],'me':'home','at':time.time(),'lease_anomaly':None},open(sys.argv[1],'w'))" "$C3_RUN/state.json" "${NEWROLE:-brain}"
X
# docker giả: inspect -> id + StartedAt (đổi nếu RECREATE=1 sau restart); exec -> giả DB worker
cat > "$T/bin/docker" <<'X'
#!/bin/sh
case "$1" in
  inspect) case "$*" in
      *hgvm-tv*State.Running*) echo "${TVRUN-true}"; exit 0;;
      *hgvm-fwd*) echo "${FWDM-true 127.0.0.1:8093=127.0.0.1:8090}"; exit 0;;
      *hgvm-gate*Status*) echo "running StartedAt=x"; exit 0;;
      *hgvm-gate*) printf "HGVM_SECRET_KEY=bimat123\nNB_SETUP_KEY=bimat456\n%s\n" "${GWENV-HGVM_FORWARDS=8092=http://127.0.0.1:8092,80=http://127.0.0.1:8093}"; exit 0;; esac
    if [ "${RECREATE:-0}" = 1 ] && grep -q restart "$T_LOG" 2>/dev/null; then echo "id2 2026-12-05T11:00:00Z"; else echo "id1 2026-12-05T08:00:00Z"; fi ;;
  exec) shift 2; case "$*" in
      *"-m app.worker_api create home"*) echo "$*" >> "$T_LOG"; [ "${TOKFAIL:-0}" = 1 ] && exit 1; echo "hw_ABCDEFGHIJKLMNOPQRSTUVWXYZabcdef0123456789" ;;
      *"COUNT(*)"*) echo "${HAVE:-0}" ;;
      *"SELECT enabled FROM workers"*) echo "${WEN:-1}" ;;
      *"SELECT name,enabled"*) echo "DB: ('home', 1, 1796433500)" ;;
      *) exit 9 ;; esac ;;
esac
X
cat > "$T/bin/curl" <<'X'
#!/bin/sh
case "$*" in
  *127.0.0.1:8093/healthz*) echo "${C8093-{\"ok\":true}}"; exit 0;;
  *192.168.88.178:8090/healthz*) echo "${C8090-{\"ok\":true,\"standby\":true}}"; exit 0;;
  *api/worker/hello*) case "$*" in *:192.168.88.244*) printf "${C244:-401}";; *:192.168.88.178*) printf "${C178:-503}";; esac; exit 0;;
esac
if [ -n "${HZ:-}" ]; then echo "$HZ"; else echo '{"ok":true,"sessions":0,"scan":true}'; fi
X
cat > "$T/bin/ip" <<'X'
#!/bin/sh
echo "enp7s0 UP 192.168.88.242/24 ${VIP-192.168.88.244/24}"
X
cat > "$T/bin/ssh" <<'X'
#!/bin/sh
echo "{\"host\": \"vuminh-youtube\", \"role\": \"${R178:-secondary}\"}"
X
chmod +x "$T/bin/"*
RR=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$T/pkg/hooks"; cp "$RR"/deploy/role/{role-tv.sh,fwd-run.sh,hgvm-fwd.py,hgvm-ctl.sh,tv-home.env} "$T/pkg/"; cp "$RR"/deploy/role/hooks/* "$T/pkg/hooks/"
cp "$RR/deploy/home/runner-worker.conf" "$T/pkg/"
installed() { rm -rf "$T/lib" "$T/hooks"; mkdir -p "$T/lib" "$T/hooks"; cp "$T"/pkg/{role-tv.sh,fwd-run.sh,hgvm-fwd.py,hgvm-ctl.sh} "$T/lib/"; cp "$T"/pkg/hooks/* "$T/hooks/"; cp "$T/pkg/tv-home.env" "$T/etc/tv.env"; }
setup() {  # $1 prio ; $2 role
  rm -rf "$T/run" "$T/etc" "$T/ha"; mkdir -p "$T/run" "$T/etc" "$T/ha"; : > "$T/log"
  echo "$1" > "$T/run/prio"
  echo "{\"role\": \"$2\", \"me\": \"home\", \"at\": 1, \"lease_anomaly\": null}" > "$T/run/state.json"
  echo '{"me": "home", "peer_ip": "192.168.88.178", "auto_takeover": true, "run_dir": "/run/hgvm-role"}' > "$T/etc/role.json"
  chmod 644 "$T/etc/role.json"
}
run() {  # $@ lệnh con
  env C3_HOST="$(hostname)" T_LOG="$T/log" C3_RUN="$T/run" C3_ROLE_JSON="$T/etc/role.json" C3_HA="$T/ha" C3_DOCKER="$T/bin/docker" \
    C3_SYSTEMCTL="$T/bin/systemctl" C3_CURL="$T/bin/curl" C3_SETTLE=0 C3_WAIT=5 C3_ROOT_OK="${ROOT:-1}" \
    C3_IP="$T/bin/ip" C3_SSH="$T/bin/ssh" C3_DATA="$T/data" C3_SKIP_LIB=1 C3_PEER_HOST=vuminh-youtube \
    C3_OWN= C3_PKG="$T/pkg" C3_LIB="$T/lib" C3_HOOKS="$T/hooks" C3_TV_ENV="$T/etc/tv.env" \
    bash "$S" "$@" > "$T/out" 2>&1; echo $?
}
J() { python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['auto_takeover'])" "$T/etc/role.json"; }

echo "A. takeover off – bình thường"
setup 50 brain; rc=$(run takeover off)
chk "exit 0, ĐẠT" '[ "$rc" = 0 ] && grep -q "KẾT QUẢ takeover off: ĐẠT" "$T/out"'
chk "auto_takeover = False, giữ khoá khác" '[ "$(J)" = False ] && grep -q "peer_ip" "$T/etc/role.json"'
chk "sao lưu có giờ = bản cũ (true)" 'ls "$T"/etc/role.json.bak-role-2* >/dev/null && grep -q "\"auto_takeover\": true" "$T"/etc/role.json.bak-role-2*'
chk "quyền file giữ 644" '[ "$(stat -c %a "$T/etc/role.json")" = 644 ]'
chk "restart đúng 1 lần" '[ "$(grep -c "restart hgvm-role" "$T/log")" = 1 ]'
chk "báo container KHÔNG bị tạo lại + lệnh quay lại" 'grep -q "KHÔNG bị tạo lại" "$T/out" && grep -q "Quay lại: sudo cp -p .*bak-role-" "$T/out"'
echo "B. takeover on (C-7) – đặt lại true"
rc=$(run takeover on); chk "exit 0, auto_takeover = True" '[ "$rc" = 0 ] && [ "$(J)" = True ]'
echo "C. home không phải brain/prio 50 -> DỪNG, không đổi file, không restart"
setup 0 secondary; rc=$(run takeover off)
chk "exit 1, file nguyên, không restart, không sao lưu" '[ "$rc" = 1 ] && [ "$(J)" = True ] && [ ! -s "$T/log" ] && ! ls "$T"/etc/*.bak-* 2>/dev/null'
echo "D. không sudo -> từ chối"
setup 50 brain; rc=$(ROOT=0 run takeover off); chk "exit 1, file nguyên" '[ "$rc" = 1 ] && [ "$(J)" = True ]'
echo "E. đối số sai -> từ chối"
rc=$(run takeover maybe); chk "exit 1" '[ "$rc" = 1 ] && [ "$(J)" = True ]'
echo "F. container bị tạo lại -> báo SAI (exit 1)"
setup 50 brain; rc=$(RECREATE=1 run takeover off); chk "exit 1 + CẢNH BÁO" '[ "$rc" = 1 ] && grep -q "CẢNH BÁO: container" "$T/out"'
echo "G. healthz standby -> SAI"
setup 50 brain; rc=$(HZ='{"ok":true,"standby":true}' run takeover off); chk "exit 1" '[ "$rc" = 1 ]'
echo "H. sau restart không về brain -> exit 2 kèm lệnh quay lại"
setup 50 brain; rc=$(NEWROLE=secondary run takeover off); chk "exit 2 + quay lại" '[ "$rc" = 2 ] && grep -q "quay lại: cp -p" "$T/out"'
echo "I. JSON hỏng -> dừng, không restart, file nguyên"
setup 50 brain; echo '{hỏng' > "$T/etc/role.json"; rc=$(run takeover off)
chk "exit≠0, không restart, file vẫn như cũ" '[ "$rc" != 0 ] && ! grep -q restart "$T/log" && grep -q "{hỏng" "$T/etc/role.json"'

echo "K. token – bình thường"
setup 50 brain; rc=$(ROOT=0 run token)
chk "exit 0, file 600" '[ "$rc" = 0 ] && [ "$(stat -c %a "$T/ha/worker.env")" = 600 ]'
chk "file có đúng 1 dòng HGVM_WORKER_TOKEN=hw_…" '[ "$(wc -l < "$T/ha/worker.env")" = 1 ] && grep -q "^HGVM_WORKER_TOKEN=hw_ABCDEF" "$T/ha/worker.env"'
chk "token KHÔNG xuất hiện trong output" '! grep -q "hw_ABCDEF" "$T/out"'
chk "in lệnh thu hồi (trước và sau C-6)" 'grep -q "Thu hồi NGAY" "$T/out" && grep -q "worker_api revoke home" "$T/out"'
echo "L. chạy lại khi đã có file -> không tạo token mới"
: > "$T/log"; rc=$(ROOT=0 run token); chk "exit 1, không gọi create" '[ "$rc" = 1 ] && ! grep -q create "$T/log"'
echo "M. DB đã có worker home -> dừng"
setup 50 brain; rc=$(ROOT=0 HAVE=1 run token); chk "exit 1, không file, không create" '[ "$rc" = 1 ] && [ ! -e "$T/ha/worker.env" ] && ! grep -q create "$T/log"'
echo "N. home không phải đầu não -> dừng"
setup 0 secondary; rc=$(ROOT=0 run token); chk "exit 1, không file" '[ "$rc" = 1 ] && [ ! -e "$T/ha/worker.env" ]'
echo "O. create lỗi -> không ghi file"
setup 50 brain; rc=$(ROOT=0 TOKFAIL=1 run token); chk "exit 1, không file, không .tmp" '[ "$rc" = 1 ] && [ -z "$(ls -A "$T/ha")" ]'
echo "P. dùng sudo -> từ chối"
setup 50 brain; rc=$(ROOT=1 run token); [ "$(id -u)" = 0 ] && chk "(bỏ qua khi chạy root)" true || chk "chạy được bằng user (không yêu cầu root)" '[ "$rc" = 0 ]'

pre() {  # chuẩn bị máy "sẵn sàng" giả
  setup 50 brain; echo '{"me": "home", "auto_takeover": false}' > "$T/etc/role.json"
  printf 'HGVM_WORKER_TOKEN=hw_x\n' > "$T/ha/worker.env"; chmod 600 "$T/ha/worker.env"
  installed
  echo 'rsync -a --no-owner --no-group x' > "$T/ha/data-sync.sh"
  rm -rf "$T/data"; mkdir -p "$T/data/import/yt" "$T/data/import/fetch"
  echo '{"state": "idle", "external": false}' > "$T/data/import/status.json"
  echo '{"phase": "idle"}' > "$T/data/import/fetch/state.json"; echo '{"current": null}' > "$T/data/import/yt/state.json"
}
HZ0='{"ok":true,"sessions":0,"scan":true}'
echo "Q. precheck – đủ điều kiện -> SẴN SÀNG"
pre; rc=$(ROOT=0 HZ="$HZ0" run precheck); [ -n "${DBG:-}" ] && cat "$T/out"; chk "exit 0 + SẴN SÀNG, không SAI/CHỜ" '[ "$rc" = 0 ] && grep -q "SẴN SÀNG" "$T/out" && ! grep -qE "^  (SAI|CHỜ)" "$T/out"'
chk "không ghi/đổi gì (không restart, không create)" '[ ! -s "$T/log" ]'
echo "R. precheck – đang tải YouTube + có người xem -> CHỜ (exit 3)"
pre; echo '{"current": "11375"}' > "$T/data/import/yt/state.json"; rc=$(ROOT=0 HZ='{"ok":true,"sessions":2}' run precheck)
chk "exit 3, 2 mục CHỜ" '[ "$rc" = 3 ] && [ "$(grep -c "^  CHỜ" "$T/out")" = 2 ]'
echo "S. precheck – nhập phim đang chạy -> CHỜ"
pre; echo '{"state": "running", "external": false}' > "$T/data/import/status.json"; rc=$(ROOT=0 HZ="$HZ0" run precheck)
chk "exit 3" '[ "$rc" = 3 ] && grep -q "nhập phim đang chạy" "$T/out"'
echo "T. precheck – auto_takeover chưa false, chưa có token, worker DB tắt, VIP không ở home, .178 brain -> 5 SAI"
pre; echo '{"me": "home"}' > "$T/etc/role.json"; rm -f "$T/ha/worker.env"
rc=$(ROOT=0 HZ="$HZ0" WEN=0 VIP= R178=brain run precheck)
chk "exit 1, 5 SAI, KHÔNG làm C-6" '[ "$rc" = 1 ] && [ "$(grep -c "^  SAI" "$T/out")" = 5 ] && grep -q "KHÔNG làm C-6" "$T/out"'
echo "U. precheck – web đang dự phòng (standby) -> SAI"
pre; rc=$(ROOT=0 HZ='{"ok":true,"standby":true,"sessions":0}' run precheck); chk "exit 1" '[ "$rc" = 1 ]'
echo "V. precheck – không cho sudo"
pre; rc=$(ROOT=1 run precheck); [ "$(id -u)" = 0 ] && chk "(bỏ qua khi root)" true || chk "user thường chạy được" '[ "$rc" = 0 ]'
[ -n "${DBG:-}" ] && cat "$T/out"
echo "W. precheck NX1 – .178 trả 403 (luật IP) -> SAI"
pre; rc=$(ROOT=0 HZ="$HZ0" C178=403 run precheck); chk "exit 1 + nêu 403" '[ "$rc" = 1 ] && grep -q "192.168.88.178: 403" "$T/out"'
echo "X. precheck D-2/D-3 chưa làm (như home hôm nay): 5 SAI D-2/D-3, không in khoá"
pre; rm -f "$T/etc/tv.env" "$T/lib/role-tv.sh"; rc=$(ROOT=0 HZ="$HZ0" FWDM= GWENV="HGVM_FORWARDS=8092=http://127.0.0.1:8092,80=http://127.0.0.1:8090" C8093= C8090= run precheck)
[ -n "${DBG:-}" ] && cat "$T/out"
chk "exit 1, 6 SAI D-2/D-3" '[ "$rc" = 1 ] && [ "$(grep -cE "SAI  D-[23]" "$T/out")" = 6 ]'
chk "KHÔNG in khoá bí mật trong Env" '! grep -q bimat "$T/out"'
echo "Y. precheck D-2/D-3 đã sẵn sàng -> SẴN SÀNG"
pre; rc=$(ROOT=0 HZ="$HZ0" run precheck); [ -n "${DBG:-}" ] && cat "$T/out"
chk "exit 0, 7 ĐẠT D-2/D-3 + hgvm-tv + quay lại" '[ "$rc" = 0 ] && [ "$(grep -cE "ĐẠT  D-[23]" "$T/out")" = 6 ] && grep -q "ĐẠT  hgvm-tv home đang chạy" "$T/out"'
echo "Z0. quay lại: data-sync.sh thiếu --no-owner -> SAI"
pre; echo 'rsync -a x' > "$T/ha/data-sync.sh"; rc=$(ROOT=0 HZ="$HZ0" run precheck); chk "exit 1, nêu --no-owner" '[ "$rc" = 1 ] && grep -q "thiếu --no-owner --no-group" "$T/out"'
echo "Z. hook đã cài lệch gói -> SAI"
pre; echo "# sửa tay" >> "$T/hooks/brain"; rc=$(ROOT=0 HZ="$HZ0" run precheck); chk "exit 1, nêu brain" '[ "$rc" = 1 ] && grep -q "đã cài lệch gói: brain" "$T/out"'
echo "D2. d2 (sudo) cài + sao lưu, không khởi động gì"
pre; rm -rf "$T/lib" "$T/hooks"; mkdir -p "$T/lib" "$T/hooks"; printf '#!/bin/sh\nexec cu brain\n' > "$T/hooks/brain"; for h in secondary fenced; do printf '#!/bin/sh\nexec cu %s\n' $h > "$T/hooks/$h"; done
echo cu > "$T/lib/hgvm-ctl.sh"; rm -f "$T/etc/tv.env"
rc=$(run d2); [ -n "${DBG:-}" ] && cat "$T/out"
chk "exit 0, đã cài = gói" '[ "$rc" = 0 ] && cmp -s "$T/lib/role-tv.sh" "$T/pkg/role-tv.sh" && cmp -s "$T/hooks/brain" "$T/pkg/hooks/brain" && cmp -s "$T/etc/tv.env" "$T/pkg/tv-home.env"'
chk "sao lưu hook cũ + hgvm-ctl cũ, ghi file mới" 'B=$(ls -d "$T"/lib/bak-d2-*); grep -q "exec cu brain" "$B/hooks/brain" && grep -q cu "$B/hgvm-ctl.sh" && grep -q "role-tv.sh" "$B/MOI.txt"'
chk "in lệnh quay lại; không gọi docker/systemctl" 'grep -q "Quay lại: sudo cp -p" "$T/out" && [ ! -s "$T/log" ]'
rc=$(ROOT=0 run d2); chk "d2 không sudo -> từ chối" '[ "$rc" = 1 ]'
echo "D3. d3-gate"
mkdir -p "$T/gate"; printf 'services:\n  hgvm-gate:\n    environment:\n      - HGVM_FORWARDS=8092=http://127.0.0.1:8092,80=http://127.0.0.1:8090\n' > "$T/gate/docker-compose.yml"
g() { env C3_GATE_DIR="$T/gate" C3_GATE_WAIT=0 "$@"; }
rc=$(FWDM= ROOT=0 C3_GATE_DIR="$T/gate" C3_GATE_WAIT=0 run d3-gate); chk "fwd chưa chạy -> DỪNG, compose nguyên" '[ "$rc" = 1 ] && grep -q "80=http://127.0.0.1:8090" "$T/gate/docker-compose.yml" && ! ls "$T"/gate/*.bak-d3-* 2>/dev/null'
rc=$(ROOT=0 C3_GATE_DIR="$T/gate" C3_GATE_WAIT=0 run d3-gate); [ -n "${DBG:-}" ] && cat "$T/out"
chk "đổi đúng dòng 80 -> 8093, sao lưu, in quay lại" '[ "$rc" = 0 ] && grep -q "80=http://127.0.0.1:8093" "$T/gate/docker-compose.yml" && ls "$T"/gate/docker-compose.yml.bak-d3-* >/dev/null && grep -q "Quay lại: cp -p" "$T/out"'
chk "không in khoá của gate" '! grep -q bimat "$T/out"'
echo "KẾT QUẢ: $pass đạt, $fail hỏng"; [ $fail = 0 ]
