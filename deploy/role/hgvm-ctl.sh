#!/bin/sh
# Điều khiển máy này từ máy kia khi TRẢ QUYỀN (hgvm-handback.sh). CHỈ chạy qua khoá SSH riêng:
#   command="/usr/local/lib/hgvm-role/hgvm-ctl.sh",from="<IP máy kia>",restrict ssh-ed25519 ... hgvm-ctl
# Lệnh cho phép (SSH_ORIGINAL_COMMAND): status | maint-on | maint-off | freeze | unfreeze. Lệnh khác bị từ chối.
# freeze = TV dừng + web máy này chuyển dự phòng (chặn ghi) để máy kia kéo DB cuối cùng; unfreeze = về theo vai trò hiện tại.
set -eu
LIB=/usr/local/lib/hgvm-role
ROLE="python3 $LIB/hgvm_role.py --config /etc/hgvm-role.json"
cur_role() { python3 -c "import json;print(json.load(open('/run/hgvm-role/state.json')).get('role','secondary'))" 2>/dev/null || echo secondary; }
case "${SSH_ORIGINAL_COMMAND:-}" in
  status)    echo "{\"host\": \"$(hostname)\", \"role\": \"$(cur_role)\"}" ;;
  maint-on)  $ROLE maint on 15m ;;
  maint-off) $ROLE maint off ;;
  freeze)    "$LIB/role-tv.sh" secondary || true; "$LIB/role-web.sh" secondary ;;   # TV thôi ghi DB trước
  unfreeze)  "$LIB/role-web.sh" "$(cur_role)"; "$LIB/role-tv.sh" "$(cur_role)" || true ;;
  *) echo "lệnh không cho phép: ${SSH_ORIGINAL_COMMAND:-<trống>}" >&2; exit 2 ;;
esac
