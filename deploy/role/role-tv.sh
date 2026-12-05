#!/usr/bin/env bash
# Đặt dịch vụ TV (hgvm-tv) + bộ chuyển tiếp (hgvm-fwd, chỉ home) theo vai trò – gọi trong hook hgvm-role và hgvm-ctl.
#   brain            -> (có fwd) đặt fwd bảng BRAIN (nhả cổng 8092) rồi bật TV nếu chưa chạy ($HGVM_TV_RUN)
#   secondary|fenced -> DỪNG TV (máy dự phòng có DB bản sao, TV ghi vào đó sẽ mất) rồi (có fwd) đặt fwd bảng SECONDARY
#                       (home: 8092 + cổng web của gate -> .178)
# Cấu hình /etc/hgvm-role/tv.env: HGVM_TV_RUN (bắt buộc để làm gì), HGVM_TV_NAME, HGVM_FWD_RUN, HGVM_FWD_BRAIN,
# HGVM_FWD_SECONDARY. Không có file -> không làm gì. .178: chỉ TV (không fwd). Home: TV = tvsvc/run.sh + fwd.
# TV đang chạy thì GIỮ NGUYÊN khi brain (hgvm-role khởi động lại -> hook brain chạy lại -> không làm rớt TV đang xem).
set -euo pipefail
ENVF=${HGVM_TV_ENV:-/etc/hgvm-role/tv.env}; DOCKER=${DOCKER:-docker}
[ -r "$ENVF" ] && . "$ENVF"
[ -n "${HGVM_TV_RUN:-}" ] || { echo "tv: không cấu hình ($ENVF) – bỏ qua"; exit 0; }
NAME=${HGVM_TV_NAME:-hgvm-tv}
fwd() { [ -n "${HGVM_FWD_RUN:-}" ] && [ -n "${1:-}" ] || return 0; DOCKER="$DOCKER" bash "$HGVM_FWD_RUN" "$1"; }
case "${1:?brain|secondary|fenced}" in
  brain)
    fwd "${HGVM_FWD_BRAIN:-}"
    if [ "$($DOCKER inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null || true)" = true ]; then
      echo "tv: $NAME đang chạy – giữ nguyên"
    else
      TV_STANDBY=0 TV_NAME="$NAME" ${HGVM_TV_AS:+sudo -u "$HGVM_TV_AS"} bash "$HGVM_TV_RUN"
    fi ;;
  secondary|fenced)
    $DOCKER rm -f "$NAME" >/dev/null 2>&1 || true; echo "tv: $NAME đã dừng ($1)"
    fwd "${HGVM_FWD_SECONDARY:-}" ;;
  *) echo "vai trò lạ: $1"; exit 2 ;;
esac
