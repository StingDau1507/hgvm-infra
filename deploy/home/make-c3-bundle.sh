#!/usr/bin/env bash
# CHẠY TRÊN .178: gói GĐ C (C-3b/C-3c) cho home -> out/c3-<commit>.tgz (giải nén ở home: ~/hgvm-ha/c3/).
set -euo pipefail
R=/home/vuminh/hgvm-yt; O=$R/deploy/home/out; T=$(mktemp -d); mkdir -p "$O" "$T/c3"
cp $R/deploy/standby/{db-export.sh,data-export.sh,db-sync.sh,data-sync.sh} $R/deploy/role/hgvm-handback.sh \
   $R/deploy/home/c3-home.sh $R/deploy/home/runner-worker.conf $R/src/tools/import_runner.py $R/src/tools/hgvm_worker.py "$T/c3/"
cp $R/deploy/role/{role-tv.sh,fwd-run.sh,hgvm-fwd.py,hgvm-ctl.sh,tv-home.env} "$T/c3/"; mkdir -p "$T/c3/hooks"
cp $R/deploy/role/hooks/{brain,secondary,fenced} "$T/c3/hooks/"
H=$(cd $R && git rev-parse --short HEAD)
tar -czf "$O/c3-$H.tgz" -C "$T" c3; rm -rf "$T"; sha256sum "$O/c3-$H.tgz"
