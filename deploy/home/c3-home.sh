#!/usr/bin/env bash
# GĐ C (C-3b, C-3c) – CHẠY TRÊN vuminh-home, từ thư mục gói ~/hgvm-ha/c3/. Mỗi lệnh con = MỘT bước; chạy xong báo Claude.
#   keys      : tạo 3 khoá (kéo DB, kéo data, điều khiển handback ngược) – in khoá CÔNG KHAI để thêm vào .178
#   test-keys <SHA256:...> : CHỈ thêm khoá máy .178 vào known_hosts khi dấu vân tay TRÙNG đối số (khác -> dừng), rồi thử 3 khoá
#   export    : sao lưu db-export.sh cũ (tên có giờ) rồi thay bản mới (chỉ xuất khi là đầu não) + thêm data-export.sh
#   sync      : chép db-sync.sh + data-sync.sh vào ~/hgvm-ha, chạy thử tay (home là đầu não -> phải BỎ QUA)
#   cron      : sao lưu crontab rồi thêm 1 dòng */5 (tự bỏ qua khi home là đầu não / giữ VIP)
#   handback  : (sudo) cài hgvm-handback.sh vào /usr/local/lib/hgvm-role (để sau C-6 trả quyền ngược được)
#   takeover off|on : (sudo, C-4/C-7) đặt auto_takeover trong /etc/hgvm-role.json (sao lưu có giờ, kiểm JSON), restart
#               hgvm-role, xác minh: vẫn brain/prio 50, healthz ok không standby, container web KHÔNG bị tạo lại
#   token     : (C-5a) tạo worker "home" trong DB đầu não (home) -> ghi THẲNG ~/hgvm-ha/worker.env (600), không in token
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd); HA=${C3_HA:-/home/vuminh/hgvm-ha}; TS=$(date +%Y%m%d-%H%M%S)
# Biến C3_* chỉ để test (tests/test_c3_home.sh); chạy thật không đặt.
[ "$(hostname)" = "${C3_HOST:-vuminh-home}" ] || { echo "chỉ chạy trên vuminh-home"; exit 1; }
RJ=${C3_ROLE_JSON:-/etc/hgvm-role.json}; RUN=${C3_RUN:-/run/hgvm-role}; DOCKER=${C3_DOCKER:-docker}
SYSTEMCTL=${C3_SYSTEMCTL:-systemctl}; CURL=${C3_CURL:-curl}; SETTLE=${C3_SETTLE:-25}; WAITMAX=${C3_WAIT:-90}
is_root() { [ "$(id -u)" = 0 ] || [ "${C3_ROOT_OK:-0}" = 1 ]; }
SSH=${C3_SSH:-ssh}; KEYSCAN=${C3_KEYSCAN:-ssh-keyscan}; P=${C3_PEER:-192.168.88.178}; PEER_HOST=${C3_PEER_HOST:-vuminh-youtube}
KEYS="dbsync178 datasync178 hgvmctl178"
case "${1:-}" in
keys)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  for k in $KEYS; do f=$HOME/.ssh/id_ed25519_$k
    if [ -e "$f" ]; then echo "đã có $f – giữ nguyên"; else ssh-keygen -q -t ed25519 -N "" -C "hgvm-$k(home)" -f "$f"; fi
  done
  echo "== KHOÁ CÔNG KHAI (gửi Claude):"; for k in $KEYS; do cat "$HOME/.ssh/id_ed25519_$k.pub"; done
  echo "Quay lại: rm -f ~/.ssh/id_ed25519_{dbsync178,datasync178,hgvmctl178}{,.pub}" ;;
test-keys)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  EXP=${2:-}; [[ "$EXP" == SHA256:* ]] || { echo "cần đối số dấu vân tay: c3-home.sh test-keys SHA256:..."; exit 1; }
  tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
  if ssh-keygen -F "$P" -f "$HOME/.ssh/known_hosts" >/dev/null 2>&1; then           # đã có trong known_hosts: so khoá đang lưu
    ssh-keygen -F "$P" -f "$HOME/.ssh/known_hosts" | grep -v '^#' | grep ed25519 > "$tmp" || true
    fp=$(ssh-keygen -lf "$tmp" 2>/dev/null | awk '{print $2}' | head -1 || true)
    [ "$fp" = "$EXP" ] || { echo "known_hosts đã có $P nhưng KHÁC (${fp:-không có khoá ed25519}) – DỪNG"; exit 1; }
    echo "known_hosts đã có $P, khớp $fp"
  else
    "$KEYSCAN" -t ed25519 -T 10 "$P" 2>/dev/null > "$tmp" || true
    fp=$(ssh-keygen -lf "$tmp" 2>/dev/null | awk '{print $2}' | head -1 || true)
    [ -n "$fp" ] && [ "$fp" = "$EXP" ] || { echo "DẤU VÂN TAY $P = '${fp:-không đọc được}' KHÁC $EXP – DỪNG, không thêm"; exit 1; }
    cat "$tmp" >> "$HOME/.ssh/known_hosts"; echo "khớp $fp – đã thêm $P vào known_hosts"
  fi
  # Thử ĐỦ 3 khoá: ghi mã trả về từng khoá (bị từ chối = mã khác 0 – KHÔNG được làm dừng script), tổng kết ở cuối.
  bad=0
  for k in $KEYS; do
    case $k in dbsync178) c="";; datasync178) c="rsync --server --sender -e.LsfxC . subs";; hgvmctl178) c="status";; esac
    rc=0
    if [ "$k" = hgvmctl178 ]; then
      out=$("$SSH" -T -i "$HOME/.ssh/id_ed25519_$k" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
            -o ConnectTimeout=10 "vuminh@$P" $c 2>&1) || rc=$?
      want="rc=0 và {\"host\": \"$PEER_HOST\", ...}"
      [ $rc = 0 ] && [[ "$out" == *"\"host\": \"$PEER_HOST\""* ]] && v="ĐÚNG" || v="SAI"
    else   # chỉ lấy stderr (nếu lỡ xuất được thì stdout là dữ liệu nhị phân – bỏ)
      out=$("$SSH" -T -i "$HOME/.ssh/id_ed25519_$k" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=yes \
            -o ConnectTimeout=10 "vuminh@$P" $c 2>&1 >/dev/null) || rc=$?
      want="bị từ chối (rc≠0) vì $P chưa là ĐẦU NÃO"
      [ $rc != 0 ] && [[ "$out" == *"ĐẦU NÃO"* ]] && v="ĐÚNG" || v="SAI"
    fi
    echo "$k -> rc=$rc: $(printf '%s' "$out" | head -1)"
    echo "   mong đợi: $want -> $v"
    [ "$v" = "ĐÚNG" ] || bad=$((bad+1))
  done
  echo "Quay lại phần known_hosts: ssh-keygen -R $P -f ~/.ssh/known_hosts"
  if [ $bad = 0 ]; then echo "KẾT QUẢ test-keys: cả 3 khoá ĐÚNG"; else echo "KẾT QUẢ test-keys: $bad khoá SAI – dừng, báo Claude"; exit 1; fi ;;
export)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  cp -p "$HA/db-export.sh" "$HA/db-export.sh.bak-$TS"
  install -m 0755 "$D/db-export.sh" "$HA/.db-export.sh.new" && mv -f "$HA/.db-export.sh.new" "$HA/db-export.sh"
  install -m 0755 "$D/data-export.sh" "$HA/data-export.sh"
  if grep -q '"role": *"brain"' /run/hgvm-role/state.json; then echo "OK: home là ĐẦU NÃO -> db-export mới vẫn xuất cho .178"
  else echo "CẢNH BÁO: home KHÔNG là đầu não -> .178 sẽ không kéo được DB – nên quay lại ngay"; fi
  echo "Quay lại: cp -p $HA/db-export.sh.bak-$TS $HA/db-export.sh && rm -f $HA/data-export.sh" ;;
sync)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  install -m 0755 "$D/db-sync.sh" "$D/data-sync.sh" "$HA/"
  echo "== chạy thử (home là đầu não / giữ VIP -> phải BỎ QUA, không kéo gì):"
  "$HA/db-sync.sh"; "$HA/data-sync.sh"
  echo "Quay lại: rm -f $HA/db-sync.sh $HA/data-sync.sh" ;;
cron)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  crontab -l > "$HA/crontab.bak-$TS" 2>/dev/null || true
  L="*/5 * * * * $HA/db-sync.sh >> $HA/db-sync.log 2>&1; $HA/data-sync.sh >> $HA/data-sync.log 2>&1"
  if grep -qF "$HA/db-sync.sh" "$HA/crontab.bak-$TS"; then echo "cron đã có – không thêm"
  else { cat "$HA/crontab.bak-$TS"; echo "$L"; } | crontab -; fi
  echo "== crontab hiện tại (dòng hgvm-ha):"; crontab -l | grep -F hgvm-ha
  echo "Quay lại: crontab $HA/crontab.bak-$TS" ;;
handback)
  [ "$(id -u)" = 0 ] || { echo "bước này cần sudo"; exit 1; }
  L=/usr/local/lib/hgvm-role
  [ -e $L/hgvm-handback.sh ] && cp -p $L/hgvm-handback.sh $L/hgvm-handback.sh.bak-$TS
  install -m 0755 "$D/hgvm-handback.sh" $L/hgvm-handback.sh
  ls -l $L/hgvm-handback.sh; bash -n $L/hgvm-handback.sh && echo "cú pháp OK (CHƯA chạy – chỉ dùng sau C-6)"
  echo "Quay lại: sudo rm -f $L/hgvm-handback.sh" ;;
takeover)
  is_root || { echo "bước này cần sudo"; exit 1; }
  case "${2:-}" in off) want=false ;; on) want=true ;; *) echo "dùng: takeover off|on"; exit 1 ;; esac
  [ "$(cat "$RUN/prio" 2>/dev/null)" = 50 ] && grep -q '"role": *"brain"' "$RUN/state.json" \
    || { echo "home KHÔNG ở brain/prio 50 – DỪNG, không đổi gì"; exit 1; }
  before=$("$DOCKER" inspect -f '{{.Id}} {{.State.StartedAt}}' hgvm-movie)
  cp -p "$RJ" "$RJ.bak-role-$TS"
  python3 - "$RJ" "$want" <<'PY'
import json, os, sys
p, want = sys.argv[1], sys.argv[2] == "true"
d = json.load(open(p))
d["auto_takeover"] = want
tmp = p + ".tmp"
with open(tmp, "w") as f:
    json.dump(d, f, ensure_ascii=False)
    f.write("\n")
json.load(open(tmp))                                   # kiểm JSON hợp lệ trước khi thay
os.chmod(tmp, os.stat(p).st_mode & 0o777)
os.replace(tmp, p)
print("cấu hình mới:", json.dumps(d, ensure_ascii=False))
PY
  python3 -c "import json,sys; d=json.load(open(sys.argv[1])); assert d['auto_takeover'] is (sys.argv[2]=='true'); print('JSON hợp lệ, auto_takeover =', d['auto_takeover'])" "$RJ" "$want"
  T0=$(date +%s); "$SYSTEMCTL" restart hgvm-role
  ok=0; for i in $(seq 1 "$WAITMAX"); do
    python3 -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get('role')=='brain' and d.get('at',0)>=float(sys.argv[2]) else 1)" "$RUN/state.json" "$T0" 2>/dev/null && { ok=1; break; }
    sleep 1; done
  [ $ok = 1 ] || { echo "CHƯA thấy brain sau ${WAITMAX}s – kiểm journalctl -u hgvm-role; quay lại: cp -p $RJ.bak-role-$TS $RJ && systemctl restart hgvm-role"; exit 2; }
  sleep "$SETTLE"                                       # chờ hook brain (compose up) chạy xong
  after=$("$DOCKER" inspect -f '{{.Id}} {{.State.StartedAt}}' hgvm-movie)
  hz=$("$CURL" -sk -m 5 --resolve phim.hgvm.io.vn:443:192.168.88.242 https://phim.hgvm.io.vn/healthz || true)
  bad=0
  echo "vai trò: $(cat "$RUN/state.json")"; echo "prio: $(cat "$RUN/prio")"; [ "$(cat "$RUN/prio")" = 50 ] || bad=1
  echo "healthz: $hz"; [[ "$hz" == *'"ok":true'* || "$hz" == *'"ok": true'* ]] && [[ "$hz" != *standby* ]] || bad=1
  if [ "$before" = "$after" ]; then echo "container web KHÔNG bị tạo lại (StartedAt giữ nguyên)"; else echo "CẢNH BÁO: container web đã khởi động lại ($before -> $after)"; bad=1; fi
  echo "Quay lại: sudo cp -p $RJ.bak-role-$TS $RJ && sudo systemctl restart hgvm-role"
  [ $bad = 0 ] && echo "KẾT QUẢ takeover $2: ĐẠT" || { echo "KẾT QUẢ takeover $2: CÓ MỤC SAI – báo Claude"; exit 1; } ;;
token)
  [ "$(id -u)" != 0 ] || { echo "KHÔNG dùng sudo cho bước này"; exit 1; }
  F=$HA/worker.env
  [ ! -e "$F" ] || { echo "đã có $F – không tạo lại (thu hồi + xoá trước nếu muốn làm lại)"; exit 1; }
  grep -q '"role": *"brain"' "$RUN/state.json" || { echo "home không phải ĐẦU NÃO – token phải tạo ở đầu não hiện tại; DỪNG"; exit 1; }
  n=$("$DOCKER" exec hgvm-movie python3 -c "import sqlite3;print(sqlite3.connect('/data/hgvm.db').execute(\"SELECT COUNT(*) FROM workers WHERE name='home'\").fetchone()[0])")
  [ "$n" = 0 ] || { echo "DB đã có worker 'home' – DỪNG (thu hồi/xoá trước)"; exit 1; }
  umask 077
  tok=$("$DOCKER" exec hgvm-movie python3 -m app.worker_api create home '{}' 2>/dev/null | grep -E '^hw_[A-Za-z0-9_-]{30,}$' | tail -1 || true)
  [ -n "$tok" ] || { echo "không tạo được token – DỪNG (không có gì được ghi)"; exit 1; }
  printf 'HGVM_WORKER_TOKEN=%s\n' "$tok" > "$F.tmp"; unset tok; chmod 600 "$F.tmp"; mv -f "$F.tmp" "$F"
  ls -l "$F"; echo "dòng token trong file: $(grep -c '^HGVM_WORKER_TOKEN=hw_' "$F") (không in nội dung)"
  "$DOCKER" exec hgvm-movie python3 -c "import sqlite3;r=sqlite3.connect('/data/hgvm.db').execute(\"SELECT name,enabled,created_at FROM workers WHERE name='home'\").fetchone();print('DB:',r)"
  echo "Thu hồi NGAY (trước C-6, home là đầu não): docker exec hgvm-movie python3 -c \"import sqlite3;c=sqlite3.connect('/data/hgvm.db');print(c.execute(\\\"UPDATE workers SET enabled=0 WHERE name='home'\\\").rowcount);c.commit()\" && rm -f $F"
  echo "Thu hồi SAU C-6 (.178 là đầu não, chạy trên .178): docker exec hgvm-movie python3 -m app.worker_api revoke home ; rồi trên home: rm -f $F" ;;
*) sed -n '2,9p' "$0"; exit 1 ;;
esac
