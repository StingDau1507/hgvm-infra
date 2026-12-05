#!/usr/bin/env bash
# Test D-1a: tv-run.sh, role-tv.sh, hook brain/secondary/fenced, hgvm-ctl freeze/unfreeze – docker giả, không chạy gì thật.
set -uo pipefail
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
chk() { if eval "$2"; then echo "  ĐẠT: $1"; pass=$((pass+1)); else echo "  HỎNG: $1"; fail=$((fail+1)); fi; }
cat > "$T/docker" <<'X'
#!/bin/sh
echo "$*" >> "$DLOG"
case "$1" in
  image) [ "${NOIMG:-0}" = 1 ] && exit 1; exit 0 ;;
  inspect) case "$*" in *State.Running*) echo "${RUNNING:-false}" ;; *) echo "${HEALTH:-healthy}" ;; esac ;;
  run|rm) exit 0 ;;
esac
X
chmod +x "$T/docker"
printf 'HGVM_SECRET_KEY=bimat\nHGVM_LAN_CIDRS=192.168.88.0/24,127.0.0.0/8\nHGVM_TRUSTED_PROXIES=caddy,172.18.0.1/32\n' > "$T/a.env"
tvrun() { : > "$T/log"; env DLOG="$T/log" DOCKER="$T/docker" TV_ENV_FILES="$T/a.env $T/khong-co.env" "$@" bash "$R/deploy/hgvm-178/tv-run.sh" > "$T/out" 2>&1; echo $?; }
RUNL() { grep '^run ' "$T/log"; }
echo "A. tv-run.sh mặc định (thật)"
rc=$(tvrun)
chk "exit 0, healthy" '[ "$rc" = 0 ] && grep -q "health=healthy" "$T/out"'
chk "rm -f cũ rồi run" '[ "$(head -1 "$T/log" | cut -d" " -f1)" = image ] && grep -q "^rm -f hgvm-tv" "$T/log"'
chk "image hgvm-tv:178, host network, cổng 8092" 'RUNL | grep -q " hgvm-tv:178$" && RUNL | grep -q -- "--network host" && RUNL | grep -q "HGVM_TV_PORT=8092"'
chk "KHÔNG --gpus; có /dev/dri, user 1000, nhóm 44/993" '! RUNL | grep -q -- "--gpus" && RUNL | grep -q -- "--device /dev/dri:/dev/dri" && RUNL | grep -q -- "-u 1000:1000" && RUNL | grep -q -- "--group-add 993"'
chk "NAS chỉ đọc, data ~/hgvm-data" 'RUNL | grep -q "target=/media/xpen240,readonly" && RUNL | grep -q "target=/media/xpen250,readonly" && RUNL | grep -q -- "-v /home/vuminh/hgvm-data:/data"'
chk "web chính .178, NetBird qua tên miền, standby=0" 'RUNL | grep -q "HGVM_TV_MAIN=http://127.0.0.1:8090" && RUNL | grep -q "HGVM_NB_API=https://netbird.hgvm.io.vn/api" && RUNL | grep -q "HGVM_STANDBY=0"'
chk "LAN thêm 192.168.40.0/24, tin 172.18.0.0/16 + home .242/.243" 'RUNL | grep -q "HGVM_LAN_CIDRS=192.168.88.0/24,127.0.0.0/8,192.168.40.0/24" && RUNL | grep -q "HGVM_TRUSTED_PROXIES=caddy,172.18.0.1/32,172.18.0.0/16,192.168.88.242/32,192.168.88.243/32"'
chk "netbird.hgvm.io.vn -> 192.168.88.242 bằng --add-host (tránh hairpin sau C-6)" 'RUNL | grep -q -- "--add-host netbird.hgvm.io.vn:192.168.88.242"'
chk "env-file chỉ file có thật; khoá KHÔNG ra dòng lệnh/đầu ra" 'RUNL | grep -q -- "--env-file $T/a.env" && ! RUNL | grep -q khong-co && ! grep -q bimat "$T/log" "$T/out"'
echo "B. chế độ thử (D-1b): tên/cổng/data/web khác"
rc=$(tvrun TV_NAME=hgvm-tv-d1 TV_PORT=18092 TV_BIND=127.0.0.1 TV_DATA=/tmp/x TV_MAIN=http://127.0.0.1:18090 TV_NB_API=http://127.0.0.1:9/api)
chk "đúng tên/cổng/bind/data/web/NB, KHÔNG đụng hgvm-tv thật" '[ "$rc" = 0 ] && RUNL | grep -q -- "--name hgvm-tv-d1" && RUNL | grep -q "HGVM_TV_BIND=127.0.0.1" && RUNL | grep -q "HGVM_TV_PORT=18092" && RUNL | grep -q -- "-v /tmp/x:/data" && RUNL | grep -q "HGVM_NB_API=http://127.0.0.1:9/api" && ! grep -q "rm -f hgvm-tv$" "$T/log"'
rc=$(tvrun TV_NETBIRD_IP=192.168.88.178); chk "TV_NETBIRD_IP đổi được (GĐ D: NetBird sang .178)" 'RUNL | grep -q -- "--add-host netbird.hgvm.io.vn:192.168.88.178"'
echo "C. thiếu image -> dừng, không xoá container cũ"
rc=$(tvrun NOIMG=1); chk "exit 1, không rm/run" '[ "$rc" = 1 ] && ! grep -qE "^(rm|run)" "$T/log"'
echo "D. không healthy -> exit≠0"
rc=$(tvrun HEALTH=starting TV_HEALTH_WAIT=1); chk "exit 1" '[ "$rc" = 1 ]'
echo "E. TV_STANDBY sai -> từ chối"
rc=$(tvrun TV_STANDBY=2); chk "exit 2" '[ "$rc" = 2 ]'
# role-tv.sh
cat > "$T/fakerun.sh" <<'X'
echo "tvrun STANDBY=$TV_STANDBY NAME=$TV_NAME" >> "$DLOG"
X
roletv() { : > "$T/log"; env DLOG="$T/log" DOCKER="$T/docker" HGVM_TV_ENV="$1" bash "$R/deploy/role/role-tv.sh" "$2" > "$T/out" 2>&1; echo $?; }
printf 'HGVM_TV_RUN=%s\nHGVM_TV_NAME=hgvm-tv\n' "$T/fakerun.sh" > "$T/tv.env"
echo "F. role-tv.sh"
rc=$(roletv "$T/tv.env" brain); chk "brain -> chạy tv-run, standby 0" '[ "$rc" = 0 ] && grep -q "tvrun STANDBY=0 NAME=hgvm-tv" "$T/log"'
rc=$(roletv "$T/tv.env" secondary); chk "secondary -> rm -f hgvm-tv" '[ "$rc" = 0 ] && grep -q "^rm -f hgvm-tv" "$T/log" && ! grep -q tvrun "$T/log"'
rc=$(roletv "$T/tv.env" fenced); chk "fenced -> rm -f" '[ "$rc" = 0 ] && grep -q "^rm -f hgvm-tv" "$T/log"'
rc=$(roletv "$T/khong-co" brain); chk "không có tv.env (home hôm nay) -> không làm gì" '[ "$rc" = 0 ] && [ ! -s "$T/log" ] && grep -q "bỏ qua" "$T/out"'
rc=$(roletv "$T/khong-co" secondary); chk "không có tv.env + secondary -> KHÔNG dừng hgvm-tv của home" '[ "$rc" = 0 ] && [ ! -s "$T/log" ]'
rc=$(roletv "$T/tv.env" la); chk "vai trò lạ -> exit 2" '[ "$rc" = 2 ]'
echo "F2. role-tv.sh có bộ chuyển tiếp (home)"
printf 'echo "fwd $1" >> "$DLOG"\n' > "$T/fwd.sh"
printf 'HGVM_TV_RUN=%s\nHGVM_FWD_RUN=%s\nHGVM_FWD_BRAIN=127.0.0.1:8093=127.0.0.1:8090\nHGVM_FWD_SECONDARY=http+0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=192.168.88.178:8090\n' "$T/fakerun.sh" "$T/fwd.sh" > "$T/tvh.env"
rc=$(roletv "$T/tvh.env" brain); chk "brain: fwd bảng brain TRƯỚC (nhả 8092) rồi bật TV" '[ "$rc" = 0 ] && [ "$(grep -E "^(fwd|tvrun)" "$T/log" | cut -d" " -f1 | tr "\n" ,)" = "fwd,tvrun," ] && grep -q "^fwd 127.0.0.1:8093=127.0.0.1:8090" "$T/log"'
: ; rc=$(RUNNING=true roletv "$T/tvh.env" brain); chk "brain: TV đang chạy -> GIỮ NGUYÊN (không tạo lại)" '[ "$rc" = 0 ] && ! grep -q tvrun "$T/log" && grep -q "giữ nguyên" "$T/out"'
rc=$(roletv "$T/tvh.env" secondary); chk "secondary: dừng TV rồi fwd bảng secondary (8092 + 8093 -> .178)" '[ "$rc" = 0 ] && [ "$(grep -E "^(rm|fwd)" "$T/log" | cut -d" " -f1 | tr "\n" ,)" = "rm,fwd," ] && grep -q "fwd http+0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=192.168.88.178:8090" "$T/log"'
rc=$(roletv "$T/tv.env" secondary); chk ".178 (không có fwd): secondary chỉ dừng TV" '[ "$rc" = 0 ] && ! grep -q "^fwd" "$T/log"'
echo "F3. fwd-run.sh"
fr() { : > "$T/log"; env DLOG="$T/log" DOCKER="$T/docker" "$@" bash "$R/deploy/role/fwd-run.sh" "$M" > "$T/out" 2>&1; echo $?; }
M="127.0.0.1:8093=127.0.0.1:8090"
cat > "$T/docker2" <<'X'
#!/bin/sh
echo "$*" >> "$DLOG"
case "$1" in inspect) case "$*" in *hgvm.fwd*) echo "${CUR:-}";; *) echo true;; esac;; image|rm|run) exit 0;; esac
X
chmod +x "$T/docker2"
fr2() { : > "$T/log"; env DLOG="$T/log" DOCKER="$T/docker2" CUR="$1" bash "$R/deploy/role/fwd-run.sh" "$2" > "$T/out" 2>&1; echo $?; }
rc=$(fr2 "" "$M"); chk "chưa có -> run, user 1000, read-only, cap-drop, mạng host, nhãn bảng" '[ "$rc" = 0 ] && grep "^run " "$T/log" | grep -q -- "-u 1000:1000 --read-only --cap-drop ALL" && grep "^run " "$T/log" | grep -q -- "--network host" && grep "^run " "$T/log" | grep -q "hgvm.fwd=$M"'
rc=$(fr2 "true $M" "$M"); chk "đang chạy đúng bảng -> giữ nguyên (không rm/run)" '[ "$rc" = 0 ] && ! grep -qE "^(rm|run)" "$T/log"'
rc=$(fr2 "true khac" "$M"); chk "bảng khác -> tạo lại" '[ "$rc" = 0 ] && grep -q "^rm -f hgvm-fwd" "$T/log" && grep -q "^run " "$T/log"'
rc=$(fr2 "" stop); chk "stop -> gỡ" '[ "$rc" = 0 ] && grep -q "^rm -f hgvm-fwd" "$T/log" && ! grep -q "^run" "$T/log"'
echo "G. hook + hgvm-ctl (thứ tự)"
L="$T/lib"; mkdir -p "$L"
for s in role-web.sh role-tv.sh; do printf '#!/bin/sh\necho "%s $1" >> "$DLOG"\n[ "${FAIL:-}" = "%s" ] && exit 1\nexit 0\n' "$s" "$s" > "$L/$s"; chmod +x "$L/$s"; done
hook() { : > "$T/log"; sed "s|/usr/local/lib/hgvm-role|$L|g" "$R/deploy/role/hooks/$1" > "$T/h"; env DLOG="$T/log" FAIL="${2:-}" sh "$T/h" x "$1" >/dev/null 2>&1; echo $?; }
rc=$(hook brain); chk "brain: web rồi tv" '[ "$rc" = 0 ] && [ "$(cat "$T/log" | tr "\n" ,)" = "role-web.sh brain,role-tv.sh brain," ]'
rc=$(hook brain role-tv.sh); chk "brain: tv lỗi -> hook vẫn 0 (web theo vai trò)" '[ "$rc" = 0 ]'
rc=$(hook brain role-web.sh); chk "brain: web lỗi -> mã lỗi web, tv vẫn thử" '[ "$rc" = 1 ] && grep -q "role-tv.sh brain" "$T/log"'
for r in secondary fenced; do rc=$(hook $r); chk "$r: tv dừng TRƯỚC rồi web" '[ "$rc" = 0 ] && [ "$(cat "$T/log" | tr "\n" ,)" = "role-tv.sh '$r',role-web.sh '$r'," ]'; done
rc=$(hook secondary role-tv.sh); chk "secondary: tv lỗi vẫn chuyển web" '[ "$rc" = 0 ] && grep -q "role-web.sh secondary" "$T/log"'
mkdir -p "$T/run"; echo '{"role": "brain"}' > "$T/run/state.json"
ctl() { : > "$T/log"; sed -e "s|^LIB=.*|LIB=$L|" -e "s|/run/hgvm-role/state.json|$T/run/state.json|" "$R/deploy/role/hgvm-ctl.sh" > "$T/c"; env DLOG="$T/log" SSH_ORIGINAL_COMMAND="$1" sh "$T/c" >/dev/null 2>&1; echo $?; }
rc=$(ctl freeze); chk "freeze: tv dừng rồi web dự phòng" '[ "$rc" = 0 ] && [ "$(cat "$T/log" | tr "\n" ,)" = "role-tv.sh secondary,role-web.sh secondary," ]'
rc=$(ctl unfreeze); chk "unfreeze: web theo vai trò rồi tv" '[ "$rc" = 0 ] && [ "$(cat "$T/log" | tr "\n" ,)" = "role-web.sh brain,role-tv.sh brain," ]'
rc=$(ctl "freeze; rm -rf /"); chk "lệnh lạ vẫn bị từ chối" '[ "$rc" = 2 ] && [ ! -s "$T/log" ]'
echo "KẾT QUẢ: $pass đạt, $fail hỏng"; [ $fail = 0 ]
