#!/usr/bin/env bash
# CHẠY TRÊN .178: gói file vai trò cho home -> out/role-<commit>.tgz (giải nén ở home: ~/hgvm-ha/role/).
set -euo pipefail
R=/home/vuminh/hgvm-yt; O=$R/deploy/home/out; T=$(mktemp -d); mkdir -p "$O" "$T/role/hooks"
cp $R/src/tools/hgvm_role.py $R/src/tools/smb_time.py $R/deploy/role/{role-web.sh,role-tv.sh,hgvm-ctl.sh,install-home.sh,hgvm-role-home.json,hgvm-role.service,hgvm-role.tmpfiles} \
   $R/deploy/keepalived/{hgvm-web-check.sh,keepalived-home-role.conf} "$T/role/"
cp $R/deploy/role/hooks/{brain,secondary,fenced} "$T/role/hooks/"
cp $R/deploy/home/{deploy-code-home.sh,rollback-code-home.sh} $R/scripts/mount-hgvm-backup-root.sh "$T/role/"
H=$(cd $R && git rev-parse --short HEAD)
tar -czf "$O/role-$H.tgz" -C "$T" role; rm -rf "$T"; sha256sum "$O/role-$H.tgz"
