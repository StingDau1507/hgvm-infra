#!/usr/bin/env bash
# TRẢ QUYỀN ĐẦU NÃO về máy này (người dùng chạy, vd trên .178 sau khi home đã thế chỗ):  sudo hgvm-handback.sh
# Thứ tự (dừng + quay lại nếu bước nào lỗi trước khi đổi lease):
#  1. kiểm tra: lease thuộc máy kia, máy này đang secondary, máy kia trả lời
#  2. bảo trì cả hai máy (VIP không nhảy lung tung); máy kia "đóng băng": web chuyển dự phòng (chặn ghi)
#  3. kéo DB CUỐI CÙNG từ máy kia (sau khi đã chặn ghi) + integrity_check -> làm bản dùng; rồi kéo data/ (subs, import…)
#  4. ghi lease holder=máy này, epoch+1  (điểm không quay lại)
#  5. chờ hgvm-role máy này lên brain (web ghi được), máy kia tự fenced -> secondary; kiểm tra; tắt bảo trì
# Thao tác ngoài đều qua biến để test thay được: SRC_CTL (lệnh điều khiển máy kia), ROLE (hgvm_role.py), DB_SYNC, DATA_SYNC.
# GĐ C: chạy được ở CẢ HAI máy (mặc định theo hostname): .178 lấy quyền từ home (.242); home lấy quyền từ .178.
# ssh/đồng bộ chạy bằng user vuminh (khoá + known_hosts của vuminh), script được gọi bằng sudo.
set -euo pipefail
CFG=${CFG:-/etc/hgvm-role.json}
ROLE=${ROLE:-"python3 /usr/local/lib/hgvm-role/hgvm_role.py --config $CFG"}
case "$(hostname)" in
  vuminh-home) D_PEER=192.168.88.178; D_KEY=id_ed25519_hgvmctl178; D_DIR=/home/vuminh/hgvm-ha ;;
  *)           D_PEER=192.168.88.242; D_KEY=id_ed25519_hgvmctl;    D_DIR=/home/vuminh/hgvm-yt/deploy/standby ;;
esac
DB_SYNC=${DB_SYNC:-"sudo -u vuminh env FORCE=1 $D_DIR/db-sync.sh"}
DATA_SYNC=${DATA_SYNC:-"sudo -u vuminh env FORCE=1 $D_DIR/data-sync.sh"}
SRC_CTL=${SRC_CTL:-"sudo -u vuminh ssh -T -i /home/vuminh/.ssh/$D_KEY -o IdentitiesOnly=yes -o BatchMode=yes vuminh@$D_PEER"}
STATE=${STATE:-/run/hgvm-role/state.json}
ME=$(python3 -c "import json;print(json.load(open('$CFG'))['me'])")
WAIT=${WAIT:-180}
say() { echo "$(date '+%T') $*"; }
lease_holder() { $ROLE status | python3 -c "import json,sys;d=json.load(sys.stdin)['lease'] or {};print(d.get('holder',''))"; }
my_role() { python3 -c "import json;print(json.load(open('$STATE')).get('role',''))" 2>/dev/null || true; }
undo() { say "LỖI ở bước $STEP – quay lại: mở băng máy kia, tắt bảo trì"; $SRC_CTL unfreeze || true; $SRC_CTL maint-off || true; $ROLE maint off || true; exit 1; }

STEP=1; say "1. kiểm tra"
h=$(lease_holder); [ -n "$h" ] && [ "$h" != "$ME" ] || { say "lease đang thuộc '$h' – không có gì để trả về $ME"; exit 1; }
[ "$(my_role)" = secondary ] || { say "máy này không ở secondary ($(my_role))"; exit 1; }
$SRC_CTL status >/dev/null || { say "không điều khiển được máy kia – dừng (không trả quyền khi chưa đóng băng được nguồn)"; exit 1; }

trap undo ERR
STEP=2; say "2. bảo trì + đóng băng máy kia (chặn ghi)"
$ROLE maint on 15m; $SRC_CTL maint-on; $SRC_CTL freeze
STEP=3; say "3. kéo DB cuối cùng + integrity_check, rồi data/"
$DB_SYNC
$DATA_SYNC
trap - ERR

STEP=4; say "4. ĐỔI LEASE -> $ME (điểm không quay lại)"
$ROLE handback-lease --to "$ME"

STEP=5; say "5. chờ máy này lên brain"
for i in $(seq 1 "$WAIT"); do [ "$(my_role)" = brain ] && break; sleep 1; done
[ "$(my_role)" = brain ] || { say "CHƯA lên brain sau ${WAIT}s – lease đã đổi, KIỂM TRA hgvm-role (journalctl -u hgvm-role)"; exit 2; }
$ROLE maint off; $SRC_CTL maint-off || true
say "XONG: $ME là ĐẦU NÃO (lease $(lease_holder)). Máy kia tự về secondary."
