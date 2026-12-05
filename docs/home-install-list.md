# Danh sách cài lên vuminh-home (GĐ A+B) – DUYỆT TỪNG VIỆC

Lập 04/12/2026. Mỗi mục: duyệt riêng, làm riêng, kiểm xong mới sang mục sau. Thứ tự có lý do (ghi ở từng mục).
ĐÃ LÀM 04/12/2026: P-1, H-0, H-1, H-2, H-3, H-4 (quan sát 1 ngày), H-5 (05/12, đã thử từ chối shell/chuyển tiếp), H-6 (05/12: home brain, prio 50, .178 secondary), H-7 (05/12 08:29: keepalived theo vai trò, ưu tiên 100->150, .244 ở home; quay lại: `sudo cp /etc/keepalived/keepalived.conf.bak-role-20261205-0829 /etc/keepalived/keepalived.conf && sudo systemctl reload keepalived`; mục thử bảo trì + dừng Caddy CHƯA làm – làm lần tới khi cần restart Caddy/web) (đạt; quay lại H-3: rollback-code-home.sh 20261204-230652 a71652f). Còn lại: H-8 (hoãn). Đã kiểm (chỉ đọc) 04/12/2026: mã trên home khớp 84/84 file với bản chụp 750575e (không ai sửa);
keepalived home gọi `/usr/local/sbin/hgvm-web-check.sh 192.168.88.242` (script_user keepalived_script); home và .178
đồng bộ giờ bằng systemd-timesyncd (NTPSynchronized=yes); uid vuminh trên home = 1000.

Gói chuẩn bị trên .178 (Claude làm, không đụng home):
`bash ~/hgvm-yt/deploy/home/make-code-bundle.sh` -> `deploy/home/out/code-<commit>.tgz` (12 file mã đổi + sha256 bản chụp)
`bash ~/hgvm-yt/deploy/home/make-role-bundle.sh` -> `deploy/home/out/role-<commit>.tgz` (hgvm-role, web-check, keepalived…)

## Trước khi làm trên home – 1 việc trên .178 (sudo)
**P-1. Cài lại hgvm-role .178 với `auto_takeover: false`.** `sudo bash ~/hgvm-yt/deploy/role/install-178.sh`
Lý do: sau H-6 lease thuộc home; nếu home TẮT > 3 phút thì .178 sẽ tự nhận làm đầu não THẬT (ghi DB, scheduler), mà
chiều đồng bộ DB .178 -> home chưa có (GĐ C). Với `false`: .178 chỉ ghi nhật ký "đủ điều kiện nhận quyền", vẫn dự phòng
như hôm nay (VIP vẫn sang .178 khi web home chết, web chỉ đọc). Bật `true` ở GĐ C.

## H-0. Chép 2 gói sang home (không cần sudo, chỉ thư mục ~/hgvm-ha của vuminh)
Ở .178: `scp deploy/home/out/{code,role}-<commit>.tgz home:hgvm-ha/` ; ở home: `cd ~/hgvm-ha && tar -xzf role-<commit>.tgz`
Ảnh hưởng: không. Quay lại: xoá file.

## H-1. Web-check có chế độ bảo trì + thư mục /run/hgvm-role (sudo, home)
`sudo bash ~/hgvm-ha/role/install-home.sh webcheck`
- Thay 1 file `/usr/local/sbin/hgvm-web-check.sh` (sao lưu .bak-role-<ngày>), tạo `/run/hgvm-role` (0775 root:vuminh,
  tmpfiles). KHÔNG reload keepalived (script được gọi lại mỗi lần kiểm).
- Lý do đi trước: H-3 cần khởi động lại web; có bảo trì thì VIP không nhảy sang .178 như lần H1.
- Script tự kiểm: IP đúng -> khoẻ; bảo trì + IP sai -> vẫn khoẻ; hết bảo trì + IP sai -> lỗi.
- Rủi ro: script mới lỗi -> chk_web lỗi -> VIP sang .178 (chỉ đọc) ~2 phút. Quay lại: chép lại bản .bak-role.

## H-2. Gắn NAS .hgvm-backup trên home (sudo, home; Xpen240 KHÔNG đổi gì)
1. Bạn tự tạo `/etc/hgvm-writer-smb-credentials` trên home (600 root, giống .178; tôi không xem).
2. `sudo bash ~/hgvm-ha/role/mount-hgvm-backup-root.sh` – thêm 1 dòng fstab (sao lưu fstab trước), automount,
   nodev,nosuid,noexec; kiểm ghi trong .hgvm-backup được, ghi ngoài bị từ chối. /mnt/xpen240 của home vẫn như cũ.
- Lý do: lease đầu não nằm ở `.hgvm-backup/brain/` – home phải đọc/ghi được.
- Quay lại: xoá dòng fstab (bản .bak-hgvm-backup-<ngày>), `systemctl daemon-reload`, umount.

## H-3. Mã GĐ A+B lên web phim home (vuminh, KHÔNG sudo; nên làm giờ vắng – web khởi động lại ~20 s)
Thử trước: `DRY=1 bash ~/hgvm-ha/role/deploy-code-home.sh ~/hgvm-ha/code-<commit>.tgz` (chỉ kiểm file, không đổi).
Làm thật: bỏ `DRY=1`.
- 12 file: app/{config,db,main,notify,youtube}.py sửa; app/{worker_api,worker_channels}.py, tools/{hgvm_role,
  hgvm_worker,smb_time}.py mới; tools/import_runner.py sửa; docker-compose.yml thêm HGVM_STANDBY (mặc định 0) và
  HGVM_SCHEDULER (mặc định 1).
- Hành vi giữ như cũ: không standby, scheduler bật, YouTube vẫn qua queue.json (HGVM_YT_TRANSPORT mặc định file),
  kênh worker tắt. DB thật: chỉ THÊM 2 bảng `workers`, `jobs` (trống). API worker mới chỉ mở trong mạng nhà/NetBird,
  cần token (chưa tạo token nào).
- Runner trên host (import_runner.py) KHÔNG khởi động lại; file mới có hiệu lực khi bạn tự restart runner (mặc định
  hành vi cũ – không có --yt-api/--channels thì chạy y như trước).
- Script: kiểm sha từng file đúng bản chụp (lệch -> dừng), sao lưu file cũ + tag image `hgvm-movie:pre-<commit>`, build
  (web cũ vẫn chạy), bật bảo trì 15 phút, `up -d`, chờ healthy, gọi healthz, tắt bảo trì.
- Quay lại: `bash ~/hgvm-ha/role/rollback-code-home.sh <TS> <commit>` (script in sẵn lệnh). 2 bảng mới để lại, vô hại.
- Kiểm sau: mở 5 site như sau H1; xem phim; trang YouTube; quản trị.

## H-4. hgvm-role CHẾ ĐỘ QUAN SÁT (sudo, home)
`sudo bash ~/hgvm-ha/role/install-home.sh observe`
- Cài /usr/local/lib/hgvm-role, hooks, /etc/hgvm-role.json (me=home, peer .178), service chạy `run --observe`:
  chỉ ghi nhật ký quyết định – KHÔNG ghi lease, KHÔNG prio, KHÔNG chạy hook. Theo dõi 1 ngày.
- Kiểm: `journalctl -u hgvm-role -f` thấy `lease=None ... -> secondary/none` (chưa có lease), nas=True.
- Quay lại: `systemctl disable --now hgvm-role`.

## H-5. Khoá điều khiển hgvm-ctl cho handback (không sudo)
- Tôi tạo trên .178 `~/.ssh/id_ed25519_hgvmctl` và đưa bạn 1 dòng để THÊM vào `~/.ssh/authorized_keys` của home:
  `command="/usr/local/lib/hgvm-role/hgvm-ctl.sh",from="192.168.88.178",restrict ssh-ed25519 AAAA… hgvm-ctl(.178)`
- Chỉ 5 lệnh: status | maint-on | maint-off | freeze (web home sang dự phòng) | unfreeze. Lệnh khác -> từ chối (đã thử).
- Chỉ dùng khi bạn chạy handback trên .178. Quay lại: xoá dòng đó.

## H-6. Khởi tạo lease "home là đầu não" + bỏ quan sát (home; 2 lệnh liền nhau)
Điều kiện: P-1, H-2, H-4 xong.
`python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json init --holder home`
`sudo bash ~/hgvm-ha/role/install-home.sh active`
- Lease đóng dấu GIỜ NAS (đọc qua SMB, renewed_nas) – không dùng mtime (thử lệch giờ 04/12: mtime theo máy ghi).
- Home -> brain (prio 50, gia hạn lease 30 s/lần). Hook brain gọi compose với HGVM_STANDBY=0/SCHEDULER=1 = đúng giá
  trị đang chạy -> compose không tạo lại container. .178 thấy lease của home -> secondary (như nay).
- keepalived home CHƯA đọc prio (cấu hình cũ, ưu tiên 150) -> VIP không đổi.
- Hai lệnh phải liền nhau: init rồi để home ở quan sát -> lease không được gia hạn (vô hại nhờ P-1, nhưng sai trạng thái).
- Quay lại: `systemctl stop hgvm-role`; lease để lại (.178 auto_takeover=false nên không làm gì).

## H-7. keepalived theo vai trò trên home (sudo, home; giờ vắng)
`sudo bash ~/hgvm-ha/role/install-home.sh keepalived`
- Ưu tiên = 100 gốc + 50 (brain) = 150 khi khoẻ (bằng hiện nay); web chết -60 -> 90 < .178 (100) -> VIP sang .178;
  fenced -> lỗi hẳn. Script từ chối nếu prio của home ≠ 50 (chưa là brain) để không mất VIP.
- Sao lưu keepalived.conf (.bak-role-<thời gian>), `keepalived -t`, reload, in trạng thái + lệnh quay lại.
- Kiểm: VIP .244 vẫn ở enp7s0 home; `maint on 5m` rồi dừng Caddy thử -> VIP KHÔNG nhảy (bài học H1).

## H-8. (Tuỳ chọn) chrony – đề xuất HOÃN
Cả hai máy đã đồng bộ NTP (timesyncd). Tuổi lease tính theo giờ NAS + đồng hồ monotonic nên lệch giờ máy không làm
sai quyết định (xem kết quả thử lệch giờ). chrony chỉ cần nếu sau này thấy lệch > 1 s.

## Chưa đề xuất (sau GĐ C, khi .178 là đầu não)
Runner home chạy `--yt-api` / `--channels` (worker kéo việc), đồng bộ DB .178 -> home, `auto_takeover: true` cho .178,
handback thật.
