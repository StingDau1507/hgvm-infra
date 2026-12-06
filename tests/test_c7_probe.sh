#!/usr/bin/env bash
# Test deploy/c7/c7-probe.sh – không mạng, không docker/journal thật: curl/journalctl/docker/ip giả qua biến C7_*.
set -uo pipefail
P=$(cd "$(dirname "$0")/.." && pwd)/deploy/c7/c7-probe.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { echo "  ĐẠT: $1"; pass=$((pass+1)); }
ko() { echo "  HỎNG: $1"; fail=$((fail+1)); }
chk() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

mk() { printf '#!/bin/sh\n%s\n' "$2" > "$T/$1"; chmod +x "$T/$1"; }
# curl giả: đọc lần lượt độ trễ từ $T/lat (mỗi dòng "mã thời_gian"), hết thì lặp dòng cuối
mk curl 'f='"$T"'/lat; i=$(cat '"$T"'/i 2>/dev/null || echo 1); l=$(sed -n "${i}p" $f); [ -n "$l" ] || l=$(tail -1 $f); echo $((i+1)) > '"$T"'/i; printf "%s" "$l"'
mk journalctl 'cat '"$T"'/journal'
mk docker 'cat '"$T"'/dlogs'
mk ip 'cat '"$T"'/ipa'
export C7_DIR="$T/h" C7_CURL="$T/curl" C7_JCTL="$T/journalctl" C7_DLOGS="$T/docker" C7_IPA="$T/ip" C7_STEP=0
reset() { : > "$T/journal"; : > "$T/dlogs"; echo "    inet 192.168.88.244/32 scope global enp3s0" > "$T/ipa"; rm -f "$T/i" "$T/h/c7-healthz.log"; }
lat() { printf '%s\n' "$@" > "$T/lat"; }
probe() { bash "$P" probe "${1:-1}" 2>&1; }

echo "== mark"
out=$(bash "$P" probe 1 2>&1); chk "chưa có mốc -> từ chối đo" '[[ "$out" == *"chưa có mốc"* ]]'
out=$(bash "$P" mark "không phải giờ" 2>&1); chk "giờ sai -> lỗi" '[[ "$out" == *"không hợp lệ"* ]]'
bash "$P" mark "$(date -d '-25 hours' '+%F %T')" >/dev/null
chk "mốc ghi epoch" '[[ "$(cat $T/h/c7-mark)" =~ ^[0-9]+$ ]]'

echo "== probe"
reset; lat "200 0.05" "200 0.04" "200 0.06"
out=$(probe 1); chk "đo tốt: p99 < 1, VIP ở .178, 0 lỗi" '[[ "$out" == *"over1s=0"* && "$out" == *"vip178=1"* && "$out" == *"chk_web_failed=0"* && "$out" == *"locked=0"* ]]'
chk "ghi 1 dòng vào log" '[[ $(wc -l < $T/h/c7-healthz.log) == 1 ]]'
reset; lat "000 0.000"
out=$(probe 1); chk "healthz lỗi (000) tính 10 s" '[[ "$out" == *"max=10.000"* && "$out" == *"over1s="[1-9]* ]]'
reset; lat "200 0.05"; printf 'Keepalived_vrrp: VRRP_Script(chk_web) failed (exited with status 1)\n(HGVM_WEB) Entering BACKUP STATE\n' > "$T/journal"
printf 'x WARNING hgvm.loopwatch: vòng sự kiện đứng 1.1 s\nsqlite3.OperationalError: database is locked\n' > "$T/dlogs"
out=$(probe 1); chk "đếm chk_web/BACKUP/locked/đứng" '[[ "$out" == *"chk_web_failed=1 backup=1 locked=1 stalls=1"* ]]'
reset; lat "200 0.05"; echo "    inet 192.168.88.178/24 scope global enp3s0" > "$T/ipa"
out=$(probe 1); chk "VIP không ở .178 -> vip178=0" '[[ "$out" == *"vip178=0"* ]]'

echo "== report"
mklog() {  # mklog <số dòng> <p99> [failed] [vip]
  rm -f "$T/h/c7-healthz.log"; local k
  for k in $(seq "$1" -1 1); do
    echo "$(date -d "-$((k * 2)) hours +5 min" '+%F %T') n=300 p50=0.048 p95=0.060 p99=$2 max=$2 over1s=0 chk_web_failed=${3:-0} backup=0 locked=0 stalls=0 vip178=${4:-1}" >> "$T/h/c7-healthz.log"
  done
}
mklog 12 0.080; out=$(bash "$P" report); rc=$?
chk "đủ 24 giờ, 12 lần đo tốt -> ĐẠT (exit 0)" '[[ "$out" == *"KẾT LUẬN: ĐẠT"* && $rc == 0 ]]'
mklog 12 1.370; out=$(bash "$P" report); rc=$?
chk "p99 1,37 s -> CHƯA ĐẠT" '[[ "$out" == *"CHƯA ĐẠT"* && "$out" == *"p99≥1s"* && $rc == 1 ]]'
mklog 12 0.080 1; out=$(bash "$P" report)
chk "chk_web failed -> CHƯA ĐẠT" '[[ "$out" == *"chk_web_failed=1"* ]]'
mklog 12 0.080 0 0; out=$(bash "$P" report)
chk "VIP không ở .178 -> CHƯA ĐẠT" '[[ "$out" == *"VIP-không-ở-.178"* ]]'
mklog 4 0.080; out=$(bash "$P" report); rc=$?
chk "thiếu lần đo (4 < 12) -> báo xem lại cron" '[[ "$out" == *"THIẾU LẦN ĐO"* && $rc == 1 ]]'
bash "$P" mark "$(date -d '-3 hours' '+%F %T')" >/dev/null; mklog 1 0.080; out=$(bash "$P" report); rc=$?
chk "mới 3 giờ -> CHƯA ĐỦ 24 GIỜ (exit 3)" '[[ "$out" == *"CHƯA ĐỦ 24 GIỜ"* && $rc == 3 ]]'
mklog 6 0.080; out=$(bash "$P" report)
chk "lần đo TRƯỚC mốc không tính" '[[ "$out" == *"(1 lần đo)"* || "$out" == *"(2 lần đo)"* ]]'

echo "KẾT QUẢ: $pass đạt, $fail hỏng"
[ "$fail" = 0 ]
