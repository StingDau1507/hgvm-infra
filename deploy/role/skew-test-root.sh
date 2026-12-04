#!/usr/bin/env bash
# THỬ LỆCH GIỜ (.178, đang secondary, không phục vụ ai): mtime trên NAS do NAS hay do máy này đặt?
# Chạy: sudo bash ~/hgvm-yt/deploy/role/skew-test-root.sh      (~1 phút; luôn trả đồng hồ về + đồng bộ lại)
set -uo pipefail
[ "$(hostname)" = vuminh-youtube ] || { echo "SAI MÁY"; exit 1; }
SKEW=${SKEW:-300}; DIR=/mnt/xpen240-backup/brain; T=/home/vuminh/hgvm-yt/src/tools
restore() {
  date -s "@$(( $(date +%s) - SKEW ))" >/dev/null           # trả lại ngay (gần đúng), rồi NTP chỉnh nốt
  timedatectl set-ntp true; systemctl restart systemd-timesyncd
  for i in $(seq 1 30); do [ "$(timedatectl show -p NTPSynchronized --value)" = yes ] && break; sleep 2; done
  echo "== sau khi trả: NTPSynchronized=$(timedatectl show -p NTPSynchronized --value)"
  python3 $T/smb_time.py 192.168.88.240
}
trap restore EXIT
python3 $T/smb_time.py 192.168.88.240
echo "== đẩy đồng hồ máy này +${SKEW}s"
timedatectl set-ntp false
date -s "@$(( $(date +%s) + SKEW ))" >/dev/null
sudo -u vuminh python3 - "$DIR" <<'PY'
import os, sys, time, json
sys.path.insert(0, "/home/vuminh/hgvm-yt/src/tools")
from smb_time import smb_server_time
d = sys.argv[1]
def show(label, path):
    m = os.stat(path).st_mtime; loc = time.time(); nas = smb_server_time("192.168.88.240")
    who = "NAS" if abs(m - nas) < abs(m - loc) else "MÁY NÀY"
    print(f"{label}: mtime-NAS={m-nas:+.1f}s  mtime-máy này={m-loc:+.1f}s  => mtime do {who} đặt")
    return who
# 1. tạo file mới + ghi + fsync
p = os.path.join(d, ".skewtest-new")
with open(p, "w") as f: f.write("x"); f.flush(); os.fsync(f.fileno())
a = show("ghi file mới", p)
# 2. như Lease.write: ghi file tạm rồi os.replace
tmp, dst = os.path.join(d, ".skewtest.tmp"), os.path.join(d, ".skewtest-lease")
with open(tmp, "w") as f: json.dump({"t": time.time()}, f); f.flush(); os.fsync(f.fileno())
os.replace(tmp, dst)
b = show("ghi tạm + đổi tên (lease)", dst)
# 3. ghi đè file có sẵn (mở 'w' file đã tồn tại)
time.sleep(1)
with open(p, "w") as f: f.write("y"); f.flush(); os.fsync(f.fileno())
c = show("ghi đè file có sẵn", p)
for f_ in (p, dst): os.remove(f_)
print("KẾT LUẬN:", "mtime do NAS đặt – dùng được làm giờ NAS" if a == b == c == "NAS" else
      "mtime KHÔNG chắc do NAS đặt – hgvm-role phải dùng giờ SMB (smb_time) + monotonic")
PY
