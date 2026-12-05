#!/usr/bin/env bash
# Test deploy/home/c3-home.sh test-keys (không mạng): HOME tạm, ssh-keyscan + ssh giả, ssh-keygen thật.
# Mục tiêu: chạy ĐỦ 3 khoá dù khoá bị từ chối (rc≠0) – lỗi B-2 05/12: set -e + pipefail dừng sau khoá đầu.
set -uo pipefail
S=$(cd "$(dirname "$0")/.." && pwd)/deploy/home/c3-home.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
chk() { if eval "$2"; then echo "  ĐẠT: $1"; pass=$((pass+1)); else echo "  HỎNG: $1"; fail=$((fail+1)); fi; }
ssh-keygen -q -t ed25519 -N "" -f "$T/hostkey"; FP=$(ssh-keygen -lf "$T/hostkey.pub" | awk '{print $2}')
ssh-keygen -q -t ed25519 -N "" -f "$T/otherkey"; FP2=$(ssh-keygen -lf "$T/otherkey.pub" | awk '{print $2}')
cat > "$T/keyscan" <<X
#!/bin/sh
echo "10.9.9.9 \$(cut -d' ' -f1,2 "\${HOSTPUB:-$T/hostkey.pub}")"
X
# ssh giả: theo tên khoá (-i) và chế độ MODE: ok = như .178 dự phòng thật; brain = .178 đã là đầu não (xuất được)
cat > "$T/ssh" <<'X'
#!/bin/sh
k=""; while [ $# -gt 0 ]; do case "$1" in -i) k=$2; shift 2;; -o|-p|-l) shift 2;; -*) shift;; *) shift; break;; esac; done
echo "$k" >> "$LOG"
case "$k:$MODE" in
  *dbsync178:ok|*dbsync178:ctlbad)   echo "db-export: máy này (vuminh-youtube) không phải ĐẦU NÃO – từ chối xuất" >&2; exit 3 ;;
  *datasync178:ok|*datasync178:ctlbad) echo "data-export: từ chối – máy này (vuminh-youtube) không phải ĐẦU NÃO" >&2; exit 2 ;;
  *dbsync178:brain) printf '\037\213BINARY'; exit 0 ;;
  *datasync178:brain) exit 0 ;;
  *hgvmctl178:*)   [ "$MODE" = ctlbad ] && { echo "Permission denied (publickey)." >&2; exit 255; }
                   echo '{"host": "vuminh-youtube", "role": "secondary"}' ;;
  *) exit 0 ;;
esac
X
chmod +x "$T/keyscan" "$T/ssh"
run() {  # $1 MODE ; $2 dấu vân tay đối số
  rm -rf "$T/h"; mkdir -p "$T/h/.ssh"; : > "$T/log"
  HOME="$T/h" C3_HOST="$(hostname)" C3_SSH="$T/ssh" C3_KEYSCAN="$T/keyscan" C3_PEER=10.9.9.9 MODE="$1" LOG="$T/log" \
    bash "$S" test-keys "$2" > "$T/out" 2>&1; echo $?
}
echo "A. .178 dự phòng (như thật): cả 3 khoá chạy, đều ĐÚNG"
rc=$(run ok "$FP")
chk "exit 0" '[ "$rc" = 0 ]'
chk "thử đủ 3 khoá" '[ $(wc -l < "$T/log") = 3 ]'
chk "dbsync rc=3 ĐÚNG" 'grep -A1 "^dbsync178 -> rc=3" "$T/out" | grep -q "ĐÚNG"'
chk "datasync rc=2 ĐÚNG" 'grep -A1 "^datasync178 -> rc=2" "$T/out" | grep -q "ĐÚNG"'
chk "hgvmctl rc=0 ĐÚNG" 'grep -A1 "^hgvmctl178 -> rc=0" "$T/out" | grep -q "ĐÚNG"'
chk "đã thêm known_hosts" 'grep -q "đã thêm 10.9.9.9" "$T/out" && ssh-keygen -F 10.9.9.9 -f "$T/h/.ssh/known_hosts" >/dev/null'
echo "B. known_hosts đã có khoá khớp -> không thêm lần nữa, vẫn chạy 3 khoá"
mkdir -p "$T/h2/.ssh"; echo "10.9.9.9 $(cut -d' ' -f1,2 "$T/hostkey.pub")" > "$T/h2/.ssh/known_hosts"; : > "$T/log"
HOME="$T/h2" C3_HOST="$(hostname)" C3_SSH="$T/ssh" C3_KEYSCAN="$T/keyscan" C3_PEER=10.9.9.9 MODE=ok LOG="$T/log" bash "$S" test-keys "$FP" > "$T/out" 2>&1; rc=$?
chk "exit 0, 'đã có…khớp', 3 khoá" '[ $rc = 0 ] && grep -q "đã có 10.9.9.9, khớp" "$T/out" && [ $(wc -l < "$T/log") = 3 ] && [ $(wc -l < "$T/h2/.ssh/known_hosts") = 1 ]'
echo "C. dấu vân tay KHÁC -> dừng, không thêm, không thử khoá nào"
rc=$(run ok "$FP2")
chk "exit 1 + DỪNG" '[ "$rc" = 1 ] && grep -q "KHÁC" "$T/out"'
chk "không thêm known_hosts, không gọi ssh" '[ ! -s "$T/h/.ssh/known_hosts" ] && [ ! -s "$T/log" ]'
echo "D. khoá hgvmctl hỏng -> vẫn chạy đủ, tổng kết SAI, exit 1"
rc=$(run ctlbad "$FP")
chk "exit 1, 3 khoá, 1 SAI" '[ "$rc" = 1 ] && [ $(wc -l < "$T/log") = 3 ] && grep -q "1 khoá SAI" "$T/out"'
echo "E. .178 lỡ xuất được (đã là đầu não) -> dbsync/datasync SAI"
rc=$(run brain "$FP")
chk "exit 1, 2 khoá SAI" '[ "$rc" = 1 ] && grep -q "2 khoá SAI" "$T/out"'
echo "F. thiếu đối số dấu vân tay -> từ chối"
rc=$(run ok "")
chk "exit 1" '[ "$rc" = 1 ] && grep -q "cần đối số" "$T/out"'
echo "G. không đọc được khoá máy (.178 không trả lời) -> báo rõ rồi dừng"
HOSTPUB=/dev/null rc=$(HOSTPUB=/dev/null run ok "$FP")
chk "exit 1 + 'không đọc được'" '[ "$rc" = 1 ] && grep -q "không đọc được" "$T/out" && [ ! -s "$T/log" ]'
echo "KẾT QUẢ: $pass đạt, $fail hỏng"; [ $fail = 0 ]
