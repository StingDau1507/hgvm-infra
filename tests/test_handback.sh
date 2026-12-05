#!/usr/bin/env bash
# Test hgvm-handback.sh với lệnh giả (không đụng máy thật). Chạy: bash tests/test_handback.sh
set -uo pipefail
H=$(cd "$(dirname "$0")/.." && pwd); HB=$H/deploy/role/hgvm-handback.sh; RP=$H/src/tools/hgvm_role.py
pass=0; fail=0
check() { if eval "$2"; then echo "  ĐẠT  $1"; pass=$((pass+1)); else echo "  HỎNG $1"; fail=$((fail+1)); fi; }
setup() {
  T=$(mktemp -d); mkdir -p $T/lease $T/run
  echo "{\"me\":\"178\",\"lease_dir\":\"$T/lease\",\"run_dir\":\"$T/run\"}" > $T/cfg.json
  echo "{\"holder\":\"${1:-home}\",\"epoch\":5,\"seq\":3}" > $T/lease/lease.json
  echo '{"role":"secondary"}' > $T/run/state.json
  cat > $T/src <<X
#!/bin/sh
echo "\$*" >> $T/src.log
[ "\$1" = status ] && [ -f $T/src_down ] && exit 1
exit 0
X
  cat > $T/dbsync <<X
#!/bin/sh
echo run >> $T/db.log; [ -f $T/db_fail ] && exit 1; exit 0
X
  cat > $T/datasync <<X
#!/bin/sh
echo run >> $T/data.log; [ -f $T/data_fail ] && exit 1; exit 0
X
  chmod +x $T/src $T/dbsync $T/datasync
  # "daemon" giả: lease về 178 thì ghi state brain
  ( for i in $(seq 1 40); do grep -q '"holder": "178"' $T/lease/lease.json 2>/dev/null && echo '{"role": "brain"}' > $T/run/state.json; sleep 0.25; done ) &
  export CFG=$T/cfg.json ROLE="python3 $RP --config $T/cfg.json" DB_SYNC=$T/dbsync DATA_SYNC=$T/datasync SRC_CTL=$T/src STATE=$T/run/state.json WAIT=8
}
holder() { python3 -c "import json;d=json.load(open('$T/lease/lease.json'));print(d['holder'],d['epoch'])"; }

echo "A. thành công"; setup home
bash $HB > $T/out 2>&1; rc=$?
check "exit 0" "[ $rc = 0 ]"
check "lease -> 178 epoch 6" "[ \"\$(holder)\" = '178 6' ]"
check "thứ tự máy nguồn: status, maint-on, freeze, maint-off" "[ \"\$(tr '\n' ' ' < $T/src.log)\" = 'status maint-on freeze maint-off ' ]"
check "kéo DB 1 lần" "[ \$(wc -l < $T/db.log) = 1 ]"
check "kéo data 1 lần (sau DB)" "[ \$(wc -l < $T/data.log) = 1 ]"
check "bảo trì máy này đã tắt" "[ ! -f $T/run/maintenance ]"

echo "B2. kéo data lỗi -> quay lại, không đổi lease"; setup home; touch $T/data_fail
bash $HB > $T/out 2>&1; rc=$?
check "exit 1" "[ $rc = 1 ]"
check "lease giữ home epoch 5" "[ \"\$(holder)\" = 'home 5' ]"
check "máy nguồn được mở băng + tắt bảo trì" "grep -q unfreeze $T/src.log && grep -q maint-off $T/src.log"

echo "B. kéo DB lỗi -> quay lại, không đổi lease"; setup home; touch $T/db_fail
bash $HB > $T/out 2>&1; rc=$?
check "exit 1" "[ $rc = 1 ]"
check "lease giữ home epoch 5" "[ \"\$(holder)\" = 'home 5' ]"
check "đã mở băng + tắt bảo trì máy nguồn" "grep -q unfreeze $T/src.log && grep -q maint-off $T/src.log"
check "bảo trì máy này đã tắt" "[ ! -f $T/run/maintenance ]"

echo "C. không điều khiển được máy nguồn -> không làm gì"; setup home; touch $T/src_down
bash $HB > $T/out 2>&1; rc=$?
check "exit 1" "[ $rc = 1 ]"
check "không đóng băng, không kéo DB" "! grep -q freeze $T/src.log && [ ! -f $T/db.log ]"
check "lease giữ nguyên" "[ \"\$(holder)\" = 'home 5' ]"

echo "D. quyền đã ở máy này"; setup 178
bash $HB > $T/out 2>&1; rc=$?
check "exit 1, không gọi máy nguồn" "[ $rc = 1 ] && [ ! -f $T/src.log ]"
wait
echo "== $pass đạt, $fail hỏng"; [ $fail = 0 ]
