#!/usr/bin/env bash
# GĐ1 – phần cần quyền root. Chạy trên máy .178: sudo bash ~/hgvm-yt/scripts/gd1-setup-root.sh
set -euo pipefail
U=vuminh

echo "== 1. Đổi Xpen240/Xpen250 sang CHỈ ĐỌC (ro) trong /etc/fstab =="
cp -n /etc/fstab /etc/fstab.bak-gd1
sed -i -E '/\/\/192\.168\.88\.(240|250)\/Kho-Phim/{s/file_mode=0777,dir_mode=0777/file_mode=0555,dir_mode=0555/; s/,rw,/,ro,/}' /etc/fstab
grep -E 'xpen' /etc/fstab
systemctl daemon-reload
for m in /mnt/xpen240 /mnt/xpen250; do umount "$m" 2>/dev/null || umount -l "$m" || true; done
systemctl restart mnt-xpen240.automount mnt-xpen250.automount
ls /mnt/xpen240/Media >/dev/null && ls /mnt/xpen250 >/dev/null
mount | grep -E 'cifs' 

echo "== 2. Cài gói hệ thống =="
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  docker.io docker-compose-v2 \
  ffmpeg intel-media-va-driver-non-free libmfx-gen1.2 libvpl2 vainfo intel-gpu-tools \
  smartmontools sqlite3 rsync python3-venv python3-pip
systemctl enable --now docker
usermod -aG docker,render,video "$U"

echo "== 3. Thư mục dữ liệu: /mnt/data/yt, /srv/yt -> /mnt/data/yt =="
install -d -o "$U" -g "$U" /mnt/data/yt /mnt/data/yt/{media,data,backup,tmp}
install -d -o "$U" -g "$U" /mnt/data/yt/media/{Video,Am-Nhac,Karaoke,Phim-Bo}
[ -e /srv/yt ] || ln -s /mnt/data/yt /srv/yt
ls -la /srv/yt/

echo "== 4. SMART ổ HDD =="
smartctl -H -A /dev/sda | grep -E 'result|Reallocated|Pending|Uncorrect|Power_On|Temperature' || true
echo "XONG. Đăng xuất/đăng nhập lại (hoặc 'newgrp docker') để nhóm docker có hiệu lực."
