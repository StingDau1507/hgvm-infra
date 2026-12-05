#!/usr/bin/env bash
# Đặt dịch vụ TV (hgvm-tv) theo vai trò – gọi sau role-web.sh trong hook hgvm-role, và từ hgvm-ctl freeze/unfreeze.
#   brain           -> chạy TV ($HGVM_TV_RUN, vd .178: ~/hgvm-yt/deploy/hgvm-178/tv-run.sh) – TV ghi DB nên CHỈ ở đầu não
#   secondary|fenced-> DỪNG TV (docker rm -f) – máy dự phòng có DB bản sao, TV ghi vào đó sẽ mất
# CHỈ hoạt động khi /etc/hgvm-role/tv.env có HGVM_TV_RUN (D-1c cài trên .178). Không có file (vd home hôm nay) -> không làm gì:
# hook mới cài lên home không đụng hgvm-tv của home cho tới khi có quyết định riêng (D-2).
set -euo pipefail
ENVF=${HGVM_TV_ENV:-/etc/hgvm-role/tv.env}; DOCKER=${DOCKER:-docker}
[ -r "$ENVF" ] && . "$ENVF"
[ -n "${HGVM_TV_RUN:-}" ] || { echo "tv: không cấu hình ($ENVF) – bỏ qua"; exit 0; }
NAME=${HGVM_TV_NAME:-hgvm-tv}
case "${1:?brain|secondary|fenced}" in
  brain)            TV_STANDBY=0 TV_NAME="$NAME" ${HGVM_TV_AS:+sudo -u "$HGVM_TV_AS"} bash "$HGVM_TV_RUN" ;;
  secondary|fenced) $DOCKER rm -f "$NAME" >/dev/null 2>&1 || true; echo "tv: $NAME đã dừng ($1)" ;;
  *) echo "vai trò lạ: $1"; exit 2 ;;
esac
