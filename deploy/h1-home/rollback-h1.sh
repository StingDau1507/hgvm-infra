#!/usr/bin/env bash
# Quay lại Caddy trước H1. CHẠY TRÊN vuminh-home, user vuminh.
set -euo pipefail
S=/opt/docker-stack/apps_data/caddy_stack; C=/opt/docker-stack/docker-compose.yml; N=$HOME/hgvm-ha/h1
T=$(cat $N/LAST_BACKUP)
cp -p $S/Caddyfile.bak-h1-$T $S/Caddyfile
cp -p $C.bak-h1-$T $C
docker image inspect caddy:2 >/dev/null 2>&1 || docker tag caddy:2-pre-h1 caddy:2
cd /opt/docker-stack && docker compose up -d --no-deps caddy
sleep 5; docker ps --filter name=^caddy$ --format '{{.Names}} {{.Image}} {{.Status}}'
