#!/usr/bin/env bash
# Gắn Xpen240 Kho-Phim/.hgvm-backup (ghi được, tài khoản hgvm-writer) vào /mnt/xpen240-backup trên .178.
# Chạy: sudo bash ~/hgvm-yt/scripts/mount-hgvm-backup-root.sh
set -euo pipefail
case "$(hostname)" in vuminh-youtube|vuminh-home) ;; *) echo "SAI MÁY"; exit 1 ;; esac
[ "$(id -u vuminh)" = 1000 ] || { echo "uid vuminh khác 1000 – sửa uid=/gid= trước"; exit 1; }
CRED=/etc/hgvm-writer-smb-credentials; MP=/mnt/xpen240-backup
[ "$(stat -c '%a %U' $CRED)" = "600 root" ] || { echo "$CRED phải là 600 root"; exit 1; }
LINE="//192.168.88.240/Kho-Phim/.hgvm-backup  $MP  cifs  credentials=$CRED,iocharset=utf8,vers=3.0,uid=1000,gid=1000,file_mode=0640,dir_mode=0750,sec=ntlmssp,rw,nodev,nosuid,noexec,_netdev,nofail,soft,x-systemd.automount  0  0"

echo "== 1. fstab (sao lưu trước)"
cp -p /etc/fstab /etc/fstab.bak-hgvm-backup-$(date +%Y%m%d-%H%M%S)
grep -q " $MP " /etc/fstab || echo "$LINE" >> /etc/fstab
grep -n "xpen" /etc/fstab
mkdir -p $MP
systemctl daemon-reload
systemctl restart "$(systemd-escape -p --suffix=automount $MP)"
ls $MP >/dev/null
mount | grep " $MP type cifs" | grep -oE '\((rw|ro),[^)]*' | tr ',' '\n' | grep -E '^\(?(rw|ro)$|nodev|nosuid|noexec' | tr '\n' ' '; echo
mount | grep -E "on /mnt/xpen240 type cifs" | grep -oE '\(r[ow],' 

echo "== 2. Ghi TRONG .hgvm-backup (user vuminh)"
T=$MP/.hgvm-writer-test-$$
sudo -u vuminh sh -c "echo test > $T && cat $T && rm $T" && echo "GHI TRONG: OK"
sudo -u vuminh mkdir -p $MP/hgvm-src && ls -ld $MP/hgvm-src

echo "== 3. Ghi NGOÀI .hgvm-backup phải BỊ TỪ CHỐI (gắn tạm Kho-Phim bằng hgvm-writer)"
TMP=$(mktemp -d); trap 'umount "$TMP" 2>/dev/null; rmdir "$TMP"' EXIT
mount -t cifs //192.168.88.240/Kho-Phim "$TMP" -o credentials=$CRED,vers=3.0,sec=ntlmssp,uid=1000,gid=1000,rw,nodev,nosuid,noexec,soft
F="$TMP/.hgvm-writer-test-NGOAI-$$"
if sudo -u vuminh sh -c "echo x > '$F'" 2>/dev/null; then
  rm -f "$F"; echo "!!! GHI NGOÀI ĐƯỢC – QUYỀN SAI (đã xoá file thử). Sửa quyền hgvm-writer trên NAS."; exit 1
else
  echo "GHI NGOÀI: bị từ chối – ĐÚNG"
fi
echo XONG
