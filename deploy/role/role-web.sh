#!/usr/bin/env bash
# Đặt web HGVM theo vai trò: brain = ghi được (HGVM_STANDBY=0, scheduler bật); còn lại = dự phòng.
# Dùng bởi hook hgvm-role (root) hoặc tay: role-web.sh brain|secondary
# Đường dẫn compose: HGVM_COMPOSE trong /etc/hgvm-role/web.env (home: /opt/docker-stack/HGVM/Movie/docker-compose.yml).
set -euo pipefail
[ -r /etc/hgvm-role/web.env ] && . /etc/hgvm-role/web.env
C=${HGVM_COMPOSE:-/home/vuminh/hgvm-yt/deploy/hgvm-178/docker-compose.yml}
case "${1:?brain|secondary}" in
  brain)     export HGVM_STANDBY=0 HGVM_SCHEDULER=1 ;;
  secondary|fenced) export HGVM_STANDBY=1 HGVM_SCHEDULER=0 ;;
  *) echo "vai trò lạ: $1"; exit 2 ;;
esac
docker compose -f "$C" up -d --no-build hgvm-movie
for i in $(seq 1 30); do
  st=$(docker inspect -f '{{.State.Health.Status}}' hgvm-movie 2>/dev/null || true)
  [ "$st" = healthy ] && break; sleep 2
done
echo "web: $1 (HGVM_STANDBY=$HGVM_STANDBY) health=${st:-?}"
