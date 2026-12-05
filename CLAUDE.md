# HGVM YouTube – hệ YouTube độc lập trên máy vuminh-youtube (192.168.88.178)

Trả lời người dùng bằng **tiếng Việt**. Mỗi lệnh ghi rõ chạy ở đâu (máy .178 host / trong container / máy vuminh-home .243).
Kế hoạch chi tiết: `docs/yt-standalone-plan.md` (lập 04/12/2026). Mục tiêu: tách phần YouTube (Video, Âm nhạc, Karaoke,
Phim bộ YouTube/Facebook) của web phim HGVM thành hệ riêng chạy trên máy này. Người dùng: "Phần youtube này tách biệt
hoàn toàn. Chỉ sử dụng dữ liệu từ xpen240, local."

## Máy này (kiểm tra 04/12/2026)
- Hostname vuminh-youtube, Ubuntu 24.04.5 LTS, i5-8500 (6 nhân), 16 GB RAM, UHD 630 (`/dev/dri/renderD128` có sẵn).
- SSD NVMe 238 GB chứa hệ điều hành (/). HDD Synology HAT3310 14,6 TB ext4, ĐÃ gắn ở `/mnt/data` (fstab theo UUID, nofail),
  đang trống. Kế hoạch ghi `/srv/yt` – dùng `/mnt/data/yt` (hoặc bind `/srv/yt`) – hỏi người dùng nếu cần đổi.
- Mạng: enp3s0 = 192.168.88.178/24; enp4s0 chưa cắm.
- Chưa có Docker, node, ffmpeg, yt-dlp. `sudo` cần mật khẩu: lệnh sudo để người dùng tự gõ (gợi ý `! sudo …`).

## Máy web phim cũ (vuminh-home, 192.168.88.243) – CHỈ THAM CHIẾU
- Mã nguồn web phim: /opt/docker-stack/HGVM/Movie trên .243. Bản chụp mã (không dữ liệu/khoá) ở `ref/hgvm-movie/`
  (`ref/hgvm-movie/src` = web/src). Phần YouTube: app/youtube.py, yt_play.py, yt_series.py, yt_trash.py, yt_move.py,
  phần YouTube trong app/catalog.py, web/src viewer.jsx + trang /youtube, runner tools/import_runner.py
  (YtFetcher/YtSeries/YtTrash/YtMove/YtBotWall). Đọc CLAUDE.md gốc ở `ref/hgvm-movie/CLAUDE.md` để hiểu bối cảnh.
- Dữ liệu YouTube hiện nằm trên Xpen240 `Media/{Video,Am-Nhac,Karaoke,Phim-Bo}` (~2,4 TB), DB ở .243 `data/hgvm.db`
  (10 bảng `yt_*`, ~8.611 title YouTube). Web cũ vẫn đang chạy thật – không làm gián đoạn.

## Quy tắc an toàn
- KHÔNG ghi/đổi tên/xoá gì trên Xpen240/Xpen250 (khi gắn vào máy này chỉ gắn **ro**, chỉ đọc để rsync). Không đụng router MikroTik.
- KHÔNG sửa gì trên máy .243 (web phim, Caddy, runner, DB) nếu người dùng chưa đồng ý. Đọc DB cũ thì sao chép ra file tạm rồi đọc.
- Hỏi trước khi: dùng sudo / cài gói hệ thống, sửa Caddyfile, mở port ra Internet, khởi động lại dịch vụ trên .243.
- Cookie YouTube Premium (`data/yt-cookies.txt` trên .243): chỉ chép file khi cần, KHÔNG đọc/in nội dung. Không in API key/token.
- Không tạo phiên/token trong DB thật của web phim. Không tìm kiếm mật khẩu/khoá. Không gửi thông tin cá nhân ra dịch vụ ngoài.
- Giữ nguyên tắc tải YouTube cũ: thành viên chọn, admin duyệt; bị chặn bot thì nghỉ 30 phút.

## Việc bảo mật để sau (người dùng ghi 05/12/2026 – CHƯA làm, chỉ làm khi có đợt dọn bảo mật)
- vuminh-home /opt/docker-stack/HGVM/backend.py (hgvm_server, cổng 51000 – đăng nhập/forward_auth cho nas240/250, home.*):
  khoá ký phiên (SessionMiddleware secret_key) và mã băm mật khẩu USERS nằm cứng trong mã -> chuyển ra file/biến môi
  trường ngoài mã và ĐỔI khoá + mật khẩu. Không in các giá trị này.
- 05/12/2026: khi kiểm NX2 (docker inspect hgvm-tv trên home) Claude đã lỡ in ra phiên làm việc HGVM_NB_PAT (token NetBird
  của hgvm-tv) và HGVM_SECRET_KEY của hgvm-tv -> ĐỔI cả hai trong đợt dọn bảo mật. Từ nay chỉ đọc đúng biến cần (grep -m1 '^TÊN=').

## Việc để sau – lỗi đã biết, CHƯA xử lý (ghi 05/12/2026)
- Telegram 409: hgvm-tv (tvsvc, getUpdates khi có yêu cầu đường hầm chờ duyệt) và web home (polling) dùng CHUNG một bot
  token -> hai bên tranh getUpdates (409 Conflict). Có từ trước GĐ C. Người dùng: ghi lại, chưa xử lý.

## Việc cần người dùng quyết (kế hoạch mục 4)
1. Đăng nhập: ĐÃ QUYẾT 04/12/2026 – **dùng chung tài khoản HGVM**. Hướng lâu dài: có thể chuyển cả phần phim sang hệ này.
   Website ưu tiên chạy ở .242 hoặc .243; máy Ubuntu đó tắt thì chạy ở .178 (dự phòng) → .178 phải đăng nhập được
   cả khi web phim tắt (cần bản sao tài khoản, không chỉ gọi /api/me). .242 và .243 là CÙNG máy vuminh-home.
   Dự phòng TỰ ĐỘNG. Video mới tải về .178 trước, sau một thời gian chuyển về Xpen240 Media/...; .178 tắt thì tải thẳng
   Xpen như cũ. Xem `docs/yt-standalone-plan.md` mục 5. ĐÃ DUYỆT 04/12/2026:
   - VIP 192.168.88.244, keepalived unicast (.242 enp7s0 ↔ .178 enp3s0), VRID 44, vrrp_script kiểm web thật
     (deploy/keepalived/hgvm-web-check.sh), preempt_delay 120 ở vuminh-home. KHÔNG gắn VIP lên enp5s0f0 (10G, .243).
   - HTTPS cả 2 máy cho phim.vuminh.online + phim.hgvm.io.vn, ưu tiên DNS-01 Cloudflare – HỎI trước khi cần token.
   - Router do người dùng sửa: VIP xong thì báo "VIP sẵn sàng". Chế độ dự phòng khoá quản trị/đăng ký/duyệt tải.
   - Giữ video ở .178 7 ngày rồi chuyển về Xpen240 Kho-Phim/Media, bằng TÀI KHOẢN SMB RIÊNG chỉ ghi được thư mục đó
     (chưa có tài khoản thì dừng và hỏi). Mọi thứ khác trên Xpen vẫn ro.
   - Từng bước; hỏi trước MỖI thay đổi trên vuminh-home hoặc Xpen240.
   - .178 = phần cứng Xpen240 cũ, độc lập với vuminh-home và Xpen240 mới (.240). Router giữ lease .178
     (MAC 22:15:6C:06:00:F3). Cổng enp3s0 2,5 Gb/s, MTU 1500. SSD còn 210 GB, HDD 15 TB trống.
2. Tên miền: ĐÃ QUYẾT 04/12/2026 – tên chính LÂU DÀI là **hgvm.io.vn**; vuminh.online là tên phụ, HẾT HẠN 06/2027.
   Cả hai zone cùng một tài khoản Cloudflare; chứng chỉ cả hai máy bằng DNS-01 (token do người dùng tự lưu, không đọc).
   ⚠ VIỆC CẦN LÀM TRƯỚC 06/2027 (chưa làm, chỉ ghi lại): chuyển DDNS sang bản ghi trực tiếp của hgvm.io.vn (hiện
   phim.* là CNAME → fpt.vuminh.online), bỏ các CNAME trỏ về vuminh.online, dọn mọi chỗ còn dùng vuminh.online
   (Caddyfile, app, cấu hình app điện thoại/TV, NetBird...). Kiểm tra web của keepalived chỉ bắt buộc phim.hgvm.io.vn.
3. Đường mạng (FPT .211 / Viettel .213 / VNPT .212) – định tuyến trên router do người dùng làm.
4. Bản 2,4 TB cũ trên Xpen240 sau khi chuyển: giữ hay dọn.

## Truy cập từ ngoài (ghi 04/12/2026)
- phim.* hiện CHẶN truy cập ngoài mạng nhà: Caddy trả 403 "Chi truy cap duoc trong mang nha" (trừ 4 file cài app:
  manifest, icon-192/512, assetlinks). Cho phép: 192.168.88.0/24, 192.168.40.0/24, 100.64.0.0/10 (NetBird/Tailscale).
  Người dùng CHƯA quyết định có mở phim ra Internet hay không → GIỮ NGUYÊN quy tắc này ở CẢ HAI máy, KHÔNG tự đổi.

## DNS nội bộ – nằm ở HAI nơi (ghi 04/12/2026)
- Router MikroTik: DNS tĩnh. AdGuard 192.168.88.3 (máy khách dùng DNS này): DNS rewrite.
- phim.hgvm.io.vn, phim.vuminh.online → .244 (VIP) ở CẢ HAI nơi; netbird.hgvm.io.vn → .242. Đổi tên/địa chỉ phải sửa cả hai
  (người dùng làm). Thử VIP lần 1–2 hỏng vì AdGuard còn trỏ .242.
- VIP chỉ bảo vệ WEB. App ĐT/TV, NetBird server, hgvm-tv, hgvm-gate vẫn chỉ ở vuminh-home → nó chết thì app mất.

## Trạng thái
- 04/12/2026: THỬ CHUYỂN VIP ĐẠT (lần 3): tắt keepalived home → .178 nhận .244 trong vài giây, healthz qua VIP trả
  standby:true; bật lại → ~120 s home giành lại, .178 về BACKUP.
- 04/12/2026: VIP 192.168.88.244 chạy – vuminh-home MASTER (enp7s0), .178 chờ (FAULT vì chưa có web). Người dùng đã
  chuyển cổng 80/443, hairpin, DNS tĩnh phim.* sang .244 trên router (việc của người dùng, không đụng router).
- SSH .178 → vuminh-home: `ssh home` (khoá ~/.ssh/id_ed25519_home, user vuminh, không sudo; user này dùng được docker).
- H1 ĐÃ ÁP DỤNG 04/12/2026 21:41 (0 người xem): Caddy home = hgvm-caddy:2.11.2-cf + acme_dns cloudflare; 7 site thử đạt.
  Quay lại: `bash ~/hgvm-ha/h1/rollback-h1.sh` trên home (image cũ tag caddy:2-pre-h1, bản sao *.bak-h1-<thời gian>).
  BÀI HỌC: khởi động lại Caddy home → chk_web lỗi → home 90 < .178 100 → VIP sang .178 ~2 phút rồi về. Cần chế độ bảo trì.
- KẾ HOẠCH KIẾN TRÚC MỚI (04/12/2026): docs/ha-plan.md – .178 đầu não 24/7, mini PC + home làm worker, home thế chỗ khi
  .178 chết (lease+epoch trên NAS, không tự trả quyền, lệnh handback), worker kéo việc qua API. ĐÃ DUYỆT 04/12/2026.
  Quyết định: hgvm-writer chỉ thêm quyền Media khi tới GĐ E; IP WAN mini PC .221–.223; WoL home (bật thủ công qua router);
  mất tối đa 5 phút dữ liệu (xem lại sau GĐ C). Bổ sung: chrony, hạn lease theo giờ NAS, kiểm dây SATA, direct play (mục 8).
- GĐ A+B (04/12/2026). Hai kho git: ~/hgvm-yt/src (mã web; commit mới nhất 52ca4a0) và ~/hgvm-yt (hạ tầng: deploy/,
  scripts/, docs/, tests/test_handback.sh; không gồm src/ ref/). backup-src.sh gói cả hai (HDD + NAS .hgvm-backup/hgvm-src).
  GĐ A: tools/hgvm_role.py (16 test: quyết định, vòng chạy, bảo trì) ; deploy/role/: hooks brain|secondary|fenced -> role-web.sh
  (compose HGVM_STANDBY theo vai), hgvm-ctl.sh (forced command: status|maint-on|maint-off|freeze|unfreeze),
  hgvm-handback.sh (13 test bash), hgvm-role.service, tmpfiles /run/hgvm-role (0775 root:vuminh), install-178.sh (CHƯA CHẠY).
  keepalived-178-role.conf / keepalived-home-role.conf: ưu tiên 100 + track_file (/run/hgvm-role/prio: brain +50,
  secondary 0, fenced -254) + chk_web weight -60; hgvm-web-check.sh có chế độ bảo trì (/run/hgvm-role/maintenance).
  db-sync.sh: không kéo khi là brain; FORCE=1 (handback) chờ khoá, bỏ qua = lỗi.
  GĐ B: app/worker_api.py (+release/cancel), tools/hgvm_worker.py (client), YouTube HGVM_YT_TRANSPORT=api (mặc định file):
  export_queue -> jobs yt.fetch, tick đọc từ jobs; runner --yt-api + HGVM_WORKER_TOKEN -> YtFetcher.tick_api. 9 test.
  Toàn bộ src: 294 đạt, 5 lỗi có sẵn từ trước. Web .178 đã build lại (standby, worker API 503 đúng).
  ĐÃ CÀI trên .178 04/12/2026 (install-178.sh + SMART): secondary, prio 0, VIP vẫn ở home. /etc/hgvm-alert.env CHƯA
  tạo (người dùng quyết sau).
  Kênh file (app/worker_channels.py, HGVM_WORKER_CHANNELS, mặc định tắt): Fetcher/Cleaner/YtTrash/YtMove/YtSeries/SubWriter/
  Runner chạy trên worker bằng runner --channels/--brain-url/--caps; lệnh một lần request.json/stop = nhận -> ack -> xoá.
  hgvm_role: auto_takeover (178 = false tới GĐ C: chưa có đồng bộ DB .178 -> home) – cần chạy lại install-178.sh.
  THỬ LỆCH GIỜ +300 s (04/12/2026, người dùng chạy): file mới/ghi đè lấy mtime theo MÁY GHI, chỉ đổi tên mới do NAS ->
  mtime KHÔNG tin. hgvm_role nay dùng giờ NAS qua SMB2 (tools/smb_time.py, cfg nas_ip): lease mang renewed_nas, tuổi =
  giờ NAS − renewed_nas; mốc vượt giờ NAS > 5 s hoặc thiếu = bất thường (cảnh báo, state.json lease_anomaly, không nhận
  quyền); máy lệch NAS > 5 s chỉ cảnh báo. 25 test hgvm_role (có kịch bản ±300 s).
  Toàn bộ src: 314 đạt, 5 lỗi có sẵn. DANH SÁCH CÀI LÊN HOME: docs/home-install-list.md (P-1, H-0…H-8) – CHỜ DUYỆT
  TỪNG MỤC; gói: deploy/home/make-{code,role}-bundle.sh. Mã home khớp bản chụp 84/84 (kiểm 04/12).
  ĐÃ LÀM 04/12/2026: P-1 (.178 mã giờ NAS + auto_takeover=false, người dùng restart tay – bộ cài nay tự restart + xác minh),
  H-0 (gói ở home ~/hgvm-ha/{code,role}-*.tgz, ~/hgvm-ha/role/), H-1 (web-check có bảo trì + /run/hgvm-role trên home,
  .244 vẫn ở home). H-2 (.hgvm-backup gắn trên home) + H-3 (mã a71652f lên web home, healthy) ĐÃ LÀM 04/12/2026 23:06.
  Quay lại H-3: `bash ~/hgvm-ha/role/rollback-code-home.sh 20261204-230652 a71652f` (image cũ hgvm-movie:pre-a71652f).
  Runner host home CHƯA restart (vẫn mã cũ trong bộ nhớ). H-4 ĐÃ LÀM 04/12/2026: hgvm-role --observe trên home
  (secondary, lease=None, không cảnh báo). Người dùng theo dõi 1 ngày rồi mới duyệt H-5/H-6. Khoá H-5 đã tạo trên .178
  (~/.ssh/id_ed25519_hgvmctl). H-5 ĐÃ LÀM 05/12/2026: người dùng thêm vào authorized_keys home (command=hgvm-ctl.sh,
  from=.178, restrict; SHA256:sBC2tLY...). Đã thử từ .178 (ssh -i ~/.ssh/id_ed25519_hgvmctl vuminh@192.168.88.242 <lệnh>):
  status chạy; lệnh lạ/rm -rf//trống/chèn ';' '&&' -> exit 2; pty bị từ chối; -L "administratively prohibited"
  (đối chứng khoá thường đi qua được); -R, SOCKS, scp đều hỏng. CHƯA thử maint-on/freeze (tác động thật).
  Quan sát H-4 (đêm 04→05/12): chỉ 1 lần nas=False (05/12 07:26:49, smb_time "timed out" 5 s, tick sau đạt; .178
  không gặp) – vô hại: brain chỉ fenced khi mất CẢ NAS lẫn gateway ≥ 120 s. Múi giờ .178 = Asia/Ho_Chi_Minh (hgvm-role
  .178 còn in giờ UTC trong log tới lần restart sau). H-6 ĐÃ LÀM 05/12/2026: home brain, prio 50, lease gia hạn 30 s, .178 secondary, anomaly null,
  .244 ở home. H-7 ĐÃ LÀM 05/12/2026 08:29: keepalived home theo vai trò
  (track_file prio; "effective priority 100 -> 150"), .244 ở home, healthz qua VIP ok, không BACKUP/FAULT, .178 không đổi.
  Quay lại: `sudo cp /etc/keepalived/keepalived.conf.bak-role-20261205-0829 /etc/keepalived/keepalived.conf && sudo
  systemctl reload keepalived`. CHƯA thử bảo trì + dừng Caddy với cấu hình mới: làm lần tới khi cần restart Caddy/web.
  GĐ A+B trên home XONG (H-8 chrony hoãn). chrony: chưa cần.
- GĐ C ĐÃ DUYỆT 05/12/2026 – kế hoạch docs/gd-c-plan.md (C-0…C-9), duyệt TỪNG bước. Quyết định: D1 rclone ro trên .178
  (sau C-2, người dùng tự scp rclone.conf); D2 TẮT dịch khi .178 là đầu não (việc dịch không mất – tính lại từ DB, chạy khi
  đầu não có Ollama); D3 token worker chỉ duyệt ở C-5 (file 600, không in, kèm lệnh thu hồi); D4 C-6 tối cuối tuần (hẹn sau).
  C-0 XONG (src 25a6928): cloud.mounted(); đầu não không mount cloud -> không tìm nguồn, không chặn/tạm dừng nguồn do đọc
  cục bộ lỗi, libclean hoãn, quản trị "tìm lại nguồn" 503 (giữ ứng viên cũ); lỗi do runner (máy có mount) báo về vẫn
  tạm dừng nguồn như cũ. tests/test_cloud_unmounted.py 10 test (/cloud trống/không có/thư mục rỗng -> giữ chỉ mục).
  Toàn bộ src: 323 đạt, 5 lỗi có sẵn.
  C-1 XONG 05/12/2026: Caddy .178 (deploy/caddy-178/Caddyfile) – 6 site của home không còn 503 cố định mà CHUYỂN TIẾP:
  home.vuminh.online/hgvm.io.vn/www -> 192.168.88.243:51000 (gate); nas240/250 -> luật 403 ngoài nhà + forward_auth gate +
  NAS :5000; netbird -> luật @private như home rồi qua Caddy home https://192.168.88.242 (NetBird chỉ nghe 127.0.0.1;
  CẦN header_up Host {host} – thiếu thì Caddy home trả 200 rỗng). Luật chặn áp TẠI .178 vì home chỉ thấy IP .178.
  Home tắt -> 503 như cũ (đã thử bằng Caddy tạm). Đã thử curl --resolve: mọi site trùng mã/size với đi thẳng home; gRPC
  NetBird, websocket /relay /ws-proxy 101; nguồn ngoài -> nas 403. Quay lại: `git -C ~/hgvm-yt show 51d82c7:deploy/caddy-178/Caddyfile
  > ~/hgvm-yt/deploy/caddy-178/Caddyfile && docker exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile`
  (ghi bằng > để giữ inode – file bind-mount đơn). CHƯA kiểm được: hgvm-gate có dùng IP .178 thay IP khách không (XFF).
  C-2 (bước 1,2,4,5) XONG 05/12/2026: compose .178 thêm /cloud/* (rclone ro .178, D1) + HGVM_CLOUD_AUTO/BACKLOG/
  YT_TRANSPORT=api/WORKER_CHANNELS (chỉ tác dụng khi brain – đã xác minh trong mã), image mới, vẫn standby. Image cũ
  hgvm-movie:178-pre-c2. Telegram token/chat đã có trong DB settings (ưu tiên hơn env) -> hgvm-brain.env không bắt buộc.
  ~~Gate/XFF – phải xong trước C-6~~ XONG 05/12 (người dùng xác nhận): cổng 51000 = hgvm_server (HGVM/backend.py), chỉ
  xét cookie phiên + X-Forwarded-Host, không theo IP -> không cần sửa. C-3a XONG 05/12/2026: db-export (chỉ khi brain), data-export (rrsync -ro, danh sách),
  db-sync tham số theo máy + sao lưu file thật lần đầu, data-sync (không --delete); tests/test_sync_export.sh 28 đạt;
  ~/hgvm-ha/{db,data}-export.sh trên .178, chưa có dòng authorized_keys. C-3b + C-3c ĐÃ DUYỆT 05/12/2026: gói deploy/home/make-c3-bundle.sh -> ~/hgvm-ha/c3/ trên home,
  từng bước `bash ~/hgvm-ha/c3/c3-home.sh keys|test-keys|export|sync|cron`, `sudo ... handback` (người dùng chạy, MỘT dòng/bước,
  chờ báo kết quả). Điều kiện: sao lưu db-export cũ có giờ + lệnh quay lại; sau khi thay chờ ≥1 chu kỳ 5 phút kiểm
  db-sync.log .178 rồi mới sang bước kế. hgvm-handback.sh nay chạy cả 2 chiều theo hostname + bước kéo data (17 test).
  C-3b XONG 05/12/2026 10:30: home có 3 khoá (dbsync178/datasync178/hgvmctl178 -> .178 authorized_keys, from .242/.243,
  restrict; sao lưu .178 authorized_keys.bak-20261205-094708), db-export.sh mới (sao lưu ~/hgvm-ha/db-export.sh.bak-20261205-100107),
  data-export.sh, db-sync/data-sync.sh, cron home */5 (sao lưu crontab.bak-20261205-102658) – tự bỏ qua khi home là đầu não
  (đã thấy 10:30). .178: khoá ~/.ssh/id_ed25519_datasync -> home authorized_keys (sao lưu .bak-20261205-101005); cron .178
  `2-59/5 ionice -c3 nice -n 10 data-sync.sh` (bỏ *.log, bwlimit 10 MB/s, không --delete; sao lưu ~/hgvm-ha/crontab.bak-20261205-102145).
  C-3c XONG: hgvm-handback.sh 0612fb22 cài trên home (10:38, mới) và .178 (10:43, bản cũ .bak-20261205-104313). KHÔNG chạy thử
  handback (trên .178 nó sẽ chuyển quyền thật). Còn lại trước C-6: bảng trong docs/gd-c-plan.md (C-4, C-5, kiểm worker API).
  C-4/C-5a/C-5b ĐÃ DUYỆT 05/12 (C-5b chỉ chuẩn bị): c3-home.sh takeover|token, runner-worker.conf, worker_api revoke (src
  ebbdfd1), worker API qua Caddy .178 thử 8/8. Kịch bản C-6: docs/c6-runbook.md (giờ do người dùng hẹn).
  NX1 (home gọi tên miền ra IP WAN, hairpin treo) -> HGVM_BRAIN_CONNECT=VIP trong drop-in; NX2 (hgvm-tv/gate home ghi DB
  home) CHẶN C-6 -> D-1…D-3 trước. Quyết định 05/12: D-2 = bộ chuyển tiếp .243:8092 -> .178:8092 trên home trong C-6
  (không đổi app; app -> .244:8092 + luật router IoT để GĐ D); D-3 = mở web .178 ra 192.168.88.178:8090 (chỉ .242/.243
  nếu dễ, không thì LAN). D-1a XONG (654cac9/b2e8d9a): image hgvm-tv:178 build từ kho (Dockerfile.tv), tv-run.sh,
  role-tv.sh (chỉ khi có /etc/hgvm-role/tv.env). D-1b XONG 12/12 (test-tv-d1.sh, cách ly). D-1c XONG 12:35 (hook TV trên
  .178, sao lưu bak-d1c-20261205-123342; .178 lên brain -> tự chạy hgvm-tv :8092). D-1d XONG (PAT tài khoản dịch vụ, /srv/yt/secrets/hgvm-tv.env).
  Phương án A: tv-run.sh --add-host netbird -> TV_NETBIRD_IP (mặc định .242; checklist GĐ D docs/ha-plan.md 4b).
  D-2/D-3 (05/12, thiết kế đã duyệt: gate -> hgvm-fwd trên home, KHÔNG trỏ cứng .178): hgvm-fwd (deploy/role/hgvm-fwd.py,
  fwd-run.sh) đổi bảng theo vai trò trong role-tv.sh; home brain: 127.0.0.1:8093 -> web home; secondary: dừng TV home,
  http+0.0.0.0:8092 -> .178:8092 (chế độ http: nối IP thật vào X-Forwarded-For, Connection: close – sửa lỗi khách qua .243
  thành LAN/quản trị và giả XFF), 127.0.0.1:8093 -> .178:8090 (TCP thô, chỉ gate). Web .178 mở 192.168.88.178:8090 (LAN),
  tin proxy .242/.243. P-1…P-5 XONG 05/12 (P-4 sao lưu home /usr/local/lib/hgvm-role/bak-d2-20261205-141921; P-5 hgvm-fwd
  chạy 14:28, quay lại `bash /usr/local/lib/hgvm-role/fwd-run.sh stop`). P-6 XONG 14:33:15 (gate 80 -> 127.0.0.1:8093, sao lưu
  /opt/docker-stack/netbird/docker-compose.yml.bak-d3-20261205-143314). P-7: app ĐT qua NetBird 8092 đạt (14:35, IP 10.77.x).
  ⚠ VIỆC DỒN LẠI KHI NGƯỜI DÙNG VỀ NHÀ (C-6 chạy lúc người dùng ở ngoài): TV LAN (192.168.40.80 – không phải .190), app NetBird + trình duyệt cổng 80,
  router/.244 (WAN pinning?), đo tốc độ 4G trước/sau, tốc độ qua hgvm-gate (userspace) – danh sách ở cuối docs/c6-runbook.md.
  hgvm-videtect (Whisper CPU trên home) ĐÃ DỪNG TAY 05/12 16:05 do quá nhiệt (97 °C) – KHÔNG bật lại khi chưa có kế hoạch.
- C-6 LẦN 1 (05/12/2026): .178 LÀ ĐẦU NÃO từ 16:22 (lease 178 epoch 2). Web .178 treo ~8 phút lúc khởi động (nghi prewarm
  59 kênh – vá src 179f1b8 CHƯA cài). Handback ngược 16:34 lỗi rsync 23 (file root:root) -> sửa data-sync --no-owner
  --no-group (b228a4c). Runner home TẮT, chưa có worker. Chi tiết docs/c6-runbook.md "C-6 lần 1".
- GÓI STREAM ĐÃ TRIỂN KHAI 05/12/2026 20:47 trên .178: hgvm-movie:178 bf89729e0e32 / hgvm-tv:178 79c4d49c9238 (src 19d8e2f:
  VAAPI giải mã h264/hevc/vp9 + lùi CPU, giữ bản gốc < 3000 kb/s, prewarm hoãn 240 s/2 kênh). Lùi: tag *-pre-hw. VP9 đoạn
  đầu 2,8–3,1 -> 2,0 s. ⚠ Web/TV .178 CHỈ tạo lại bằng `role-web.sh <vai trò>` và `tv-run.sh` – KHÔNG `docker compose up`
  trực tiếp (20:44 lỡ ra STANDBY=1 trên đầu não); sau mỗi lần tạo lại kiểm HGVM_STANDBY/SCHEDULER + image. Compose home
  mặc định STANDBY=0 -> deploy/rollback-code-home.sh (H-3) KHÔNG DÙNG khi home là secondary (chờ sửa).
  Sửa A (app ĐT 0.9.20/35, TV 1.8.4/45 gửi `start`; src fc07aa3): build chỉ-build trên home deploy/home/apk/ – CHƯA phát hành.
  Bản chụp DB đầu tiên lên NAS 21:09 (.hgvm-backup/db-snapshots/); sao lưu định kỳ CHƯA cài (trước C-7). Chi tiết c6-runbook.
- claude-tmux.service (05/12/2026, người dùng cài): /etc/systemd/system/claude-tmux.service ĐÃ enabled, CHƯA start – chạy
  từ lần khởi động sau: tmux phiên "claude" ở ~/hgvm-yt, `claude --continue || claude`, không bỏ qua xác nhận quyền.
  Dùng: `tmux attach -t claude`. Quay lại: sudo systemctl disable --now claude-tmux && sudo rm
  /etc/systemd/system/claude-tmux.service && sudo systemctl daemon-reload.
- SMART hằng tuần: deploy/smart/ (timer Chủ nhật 08:00, mốc CRC 15) – ĐÃ CÀI 04/12/2026.
- Mã web phim chép từ vuminh-home (/opt/docker-stack/HGVM/Movie, KHÔNG có git ở đó) về `src/` (git, commit đầu = bản chụp
  04/12/2026; không có data/ và .env*). App có nhiều luồng nền (scheduler quét/sao lưu/charts/cloud, importer, translate,
  subfind, subtr, thumbs, Telegram polling) → chế độ HGVM_STANDBY (commit a78a767 trong src/, test tests/test_standby.py
  81 ca đạt; bộ test cũ 179 đạt, 5 lỗi có sẵn từ trước do thiếu rsync/công cụ host trong container).
  Mỗi lần đưa mã lên vuminh-home phải hỏi người dùng. Sao lưu git src/ sang NAS: CHƯA làm, chờ người dùng chọn chỗ.
- WEB DỰ PHÒNG CHẠY TRÊN .178 (04/12/2026): deploy/hgvm-178/docker-compose.yml (container hgvm-movie, image hgvm-movie:178,
  HGVM_STANDBY=1, encoder vaapi, MAX_TRANSCODES 3), dữ liệu ~/hgvm-data (SSD: cache/images 11G, subs, tv-app chép từ home;
  hgvm.db = symlink → db-slots/hgvm-<ts>.db). Khoá: /srv/yt/secrets/hgvm.env (600; Telegram/NetBird trống).
  Caddy .178: deploy/caddy-178/ (image hgvm-caddy:2.11.2-cf, mạng docker `hgvm`, DNS-01 ĐÃ CẤP đủ 8 tên miền;
  phim.* như home; site khác trả 503 "máy chính đang tắt"). chk_web .178 khoẻ → keepalived .178 BACKUP, VIP vẫn ở home.
- Token Cloudflare: /srv/yt/secrets/cloudflare.env và home .../caddy_stack/cloudflare.env – 600 vuminh (người dùng sửa 04/12).
- Đồng bộ DB: deploy/standby/db-export.sh (home, forced command) + db-sync.sh (.178, 5 phút, ngừng khi giữ VIP,
  integrity_check, đổi symlink nguyên tử). Khoá ~/.ssh/id_ed25519_dbsync đã thêm vào home (command=db-export.sh,
  from=.178, restrict) – đã thử: không chạy lệnh khác, không pty, không forward. Mỗi lần ~6-7 s. Cron do người dùng cài.
- Sao lưu src: scripts/backup-src.sh (git bundle → /srv/yt/backup/src, giữ 30; NAS_DIR khi có). Người dùng chọn cách B:
  tài khoản SMB hgvm-writer trên Xpen240, ban đầu CHỈ ghi Kho-Phim/.hgvm-backup (Media cấp sau khi cần), đích
  .hgvm-backup/hgvm-src/. Gắn bằng file credentials 600, không mật khẩu trong fstab, nodev,nosuid,noexec.
  ĐÃ GẮN 04/12/2026: /mnt/xpen240-backup (rw, automount, /etc/hgvm-writer-smb-credentials); kiểm: ghi trong OK, ghi ngoài
  bị từ chối, /mnt/xpen240 vẫn ro. backup-src.sh tự chép thêm lên NAS (đã thử: 127 MB, sha256 khớp, bundle hợp lệ).
  Cron (người dùng cài): db-sync */5 phút, backup-src 03:45, backup-db 03:30.
  Kéo 1 lần thử: 2,4 s, load home không đổi. Lưu ý: tiến độ xem ghi trên .178 khi giữ VIP sẽ mất ở lần đồng bộ sau
  (chưa có bước đẩy về home – làm sau).
- GĐ0 (phần cứng/OS/SSH) xong 04/12/2026.
- GĐ1 xong 04/12/2026 (script root: `scripts/gd1-setup-root.sh`, người dùng tự chạy sudo):
  - /etc/fstab: Xpen240/250 (CIFS, automount) đã đổi rw→**ro**, file/dir_mode 0555 (bản cũ /etc/fstab.bak-gd1).
  - Docker (docker.io) + compose v2; user vuminh thuộc nhóm docker/render/video. ffmpeg 6.1.1, intel iHD 24.1.
    VAAPI (h264_vaapi/hevc_vaapi, giải+mã) chạy tốt trên renderD128. QSV KHÔNG chạy (UHD 630 Gen9 cần gói `libmfx1`,
    chưa cài) – web cũ tự dò encoder nên dùng VAAPI là đủ.
  - Dữ liệu: /srv/yt → symlink /mnt/data/yt/{media/{Video,Am-Nhac,Karaoke,Phim-Bo},data,backup,tmp}.
  - yt-dlp 2026.11.23 + yt-dlp-ejs 0.8.0 trong venv ~/.local/share/yt-venv (link ~/.local/bin/yt-dlp) – chỉ để thử;
    bản chính đi trong Docker image (GĐ2, kèm node làm JS runtime như web cũ).
  - Sao lưu: `scripts/backup-db.sh` (yt.db → /srv/yt/backup, giữ 30 ngày); cron 03:30 đã cài (crontab vuminh).
  - SMART HDD /dev/sda (04/12/2026): PASSED, 10.260 giờ, 0 sector hỏng/chờ, 39 °C; UDMA_CRC_Error_Count=15
    (lỗi cáp/kết nối cũ) – nếu tăng thì kiểm tra cáp SATA.
- keepalived trên .178 cài 04/12/2026 (deploy/keepalived/install-178.sh), đang FAULT vì chưa có web → không giữ VIP.
- HƯỚNG ĐI MỚI (04/12/2026): .178 là máy MẶC ĐỊNH; làm YouTube trước rồi chuyển CẢ website phim sang .178;
  vuminh-home chỉ làm tác vụ cần nó (NVENC, LTTA…) và chỉ khi đang bật; một app hợp nhất (điện thoại/TV/Windows:
  đăng nhập → chọn Xem phim/YouTube/…). Kế hoạch và giai đoạn mới: docs/yt-standalone-plan.md (GĐ2 = VIP).
