#!/usr/bin/env bash
# GĐ C (C-3b, C-3c) – CHẠY TRÊN vuminh-home, từ thư mục gói ~/hgvm-ha/c3/. Mỗi lệnh con = MỘT bước; chạy xong báo Claude.
#   keys      : tạo 3 khoá (kéo DB, kéo data, điều khiển handback ngược) – in khoá CÔNG KHAI để thêm vào .178
#   test-keys <SHA256:...> : CHỈ thêm khoá máy .178 vào known_hosts khi dấu vân tay TRÙNG đối số (khác -> dừng), rồi thử 3 khoá
#   export    : sao lưu db-export.sh cũ (tên có giờ) rồi thay bản mới (chỉ xuất khi là đầu não) + thêm data-export.sh
#   sync      : chép db-sync.sh + data-sync.sh vào ~/hgvm-ha, chạy thử tay (home là đầu não -> phải BỎ QUA)
#   cron      : sao lưu crontab rồi thêm 1 dòng */5 (tự bỏ qua khi home là đầu não / giữ VIP)
#   handback  : (sudo) cài hgvm-handback.sh vào /usr/local/lib/hgvm-role (để sau C-6 trả quyền ngược được)
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd); HA=/home/vuminh/hgvm-ha; TS=$(date +%Y%m%d-%H%M%S)
# Biến C3_* chỉ để test (tests/test_c3_home.sh); chạy thật không đặt.
[ "$(hostname)" = "${C3_HOST:-vuminh-home}" ] || { echo "chỉ chạy trên vuminh-home"; exit 1; }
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
*) sed -n '2,9p' "$0"; exit 1 ;;
esac
