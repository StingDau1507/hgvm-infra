#!/usr/bin/env bash
# GĐ C (C-3b, C-3c) – CHẠY TRÊN vuminh-home, từ thư mục gói ~/hgvm-ha/c3/. Mỗi lệnh con = MỘT bước; chạy xong báo Claude.
#   keys      : tạo 3 khoá (kéo DB, kéo data, điều khiển handback ngược) – in khoá CÔNG KHAI để thêm vào .178
#   test-keys : thử 3 khoá tới .178 (lần đầu: chấp nhận khoá máy .178 – so dấu vân tay Claude đưa)
#   export    : sao lưu db-export.sh cũ (tên có giờ) rồi thay bản mới (chỉ xuất khi là đầu não) + thêm data-export.sh
#   sync      : chép db-sync.sh + data-sync.sh vào ~/hgvm-ha, chạy thử tay (home là đầu não -> phải BỎ QUA)
#   cron      : sao lưu crontab rồi thêm 1 dòng */5 (tự bỏ qua khi home là đầu não / giữ VIP)
#   handback  : (sudo) cài hgvm-handback.sh vào /usr/local/lib/hgvm-role (để sau C-6 trả quyền ngược được)
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd); HA=/home/vuminh/hgvm-ha; TS=$(date +%Y%m%d-%H%M%S)
[ "$(hostname)" = vuminh-home ] || { echo "chỉ chạy trên vuminh-home"; exit 1; }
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
  for k in $KEYS; do
    case $k in dbsync178) c="";; datasync178) c="rsync --server --sender -e.LsfxC . subs";; hgvmctl178) c="status";; esac
    printf '%s -> ' "$k"
    ssh -T -i "$HOME/.ssh/id_ed25519_$k" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=accept-new \
        -o ConnectTimeout=10 vuminh@192.168.88.178 $c 2>&1 >/dev/null | head -1; [ "$k" = hgvmctl178 ] && \
      ssh -T -i "$HOME/.ssh/id_ed25519_$k" -o IdentitiesOnly=yes -o BatchMode=yes vuminh@192.168.88.178 status
  done
  echo "(đúng: dbsync/datasync bị .178 TỪ CHỐI vì .178 chưa là đầu não; hgvmctl in {\"host\": \"vuminh-youtube\", ...})" ;;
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
