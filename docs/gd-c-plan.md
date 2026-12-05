# GĐ C – chuyển đầu não sang .178 (có đường quay lại) – ĐÃ DUYỆT 05/12/2026, làm TỪNG BƯỚC

ĐÃ LÀM: C-0 (src 25a6928), C-1, C-2 bước 1/2/4/5 (05/12). Tiếp: C-3 chờ duyệt.
PHẢI XONG TRƯỚC C-6: kiểm hgvm-gate (51000) lấy IP khách từ X-Forwarded-For hay từ IP kết nối (.178 chuyển tiếp ->
gate thấy 192.168.88.178). Nếu theo IP kết nối thì gate coi mọi khách là trong LAN -> phải sửa (gate tin XFF từ .178).

Lập 05/12/2026. Theo docs/ha-plan.md mục 3 (C) + mục 8. KHÔNG gồm GĐ D (NetBird/hgvm-tv/gate vẫn ở home), E, F.
Mỗi thay đổi trên vuminh-home: hỏi riêng. sudo: người dùng tự gõ.

## Rà trước khi lập (chỉ đọc, 05/12/2026) – 6 lỗ hổng phải lấp TRƯỚC handback
1. **Caddy .178 trả 503 cho 6 site không-phim** (home.vuminh.online, hgvm.io.vn, www, nas240, nas250, netbird.hgvm.io.vn).
   Router chuyển 80/443 về VIP .244 -> khi VIP ở .178 lâu dài, truy cập từ NGOÀI vào các site này (kể cả NetBird
   management qua 443 cho máy 4G) sẽ hỏng. Phải: .178 chuyển tiếp các site đó sang Caddy home (.242:443).
2. **Web .178 thiếu nguồn cloud** (/cloud/TV1K…, rclone chỉ mount ở home): app/library/cloud.py, wishes (tự tải theo
   yêu cầu khi khớp cloud), quét cloud của scheduler. Phải rà: gốc /cloud trống thì KHÔNG được xoá chỉ mục cloud.
3. **Dịch Ollama**: .178 đặt HGVM_TRANSLATE_URL="" (Ollama chỉ ở home, nghe 127.0.0.1).
4. **Đồng bộ ngược .178 -> home chưa có** (DB + data/: subs, import, yt-cookies.json, vi-detect…). Home cấu hình
   `auto_takeover` mặc định TRUE: nếu sau handback .178 chết, home sẽ nhận quyền với DB CŨ -> mất dữ liệu.
   -> home phải auto_takeover=false cho tới khi đồng bộ ngược chạy ổn.
5. **Runner home** (import_runner.py, host) đang đọc JSON trong data/ của home. Sau handback web .178 ghi JSON ở .178
   -> runner phải chuyển sang --yt-api/--channels (cần token worker = ghi vào DB thật -> cần duyệt).
6. **data/ của .178 thiếu** import/, yt-cookies.json, vi-detect/, backups/, *.json (chỉ có cache, subs, tv-app).
   Handback phải chép lần cuối các thư mục này (không chỉ DB).

## Các bước
| Bước | Việc | Ai / ở đâu | sudo | Ảnh hưởng người xem | Quay lại |
|---|---|---|---|---|---|
| C-0 | Rà + sửa mã cho .178 làm brain thiếu tài nguyên home (lỗ 2, 3; webhook import), test | Claude, .178 (src) | không | không | git revert |
| C-1 | Caddy .178: 6 site không-phim -> reverse_proxy https://192.168.88.242 (giữ SNI); home tắt -> 503 như cũ. Thử bằng curl --resolve vào .178 | Claude, .178 | không | không (VIP ở home) | Caddyfile cũ + reload |
| C-2 | Web .178 chuẩn bị chế độ brain: /srv/yt/secrets/hgvm-brain.env (Telegram – NGƯỜI DÙNG tự tạo, 600), HGVM_YT_TRANSPORT=api, HGVM_WORKER_CHANNELS, (tuỳ D1/D2) cloud + Ollama; build lại web .178 (vẫn standby) | Claude + người dùng (.178) | không | không (.178 đang dự phòng) | compose/image cũ |
| C-3a | .178: db-export + data-export (forced-command, chỉ đọc) cho home kéo về; db-sync tham số hoá máy nguồn | Claude, .178 | không | không | xoá dòng authorized_keys .178 |
| C-3b | Home: khoá kéo DB/data từ .178 + script trong ~/hgvm-ha + cron (script tự bỏ qua khi home là brain) | home – HỎI | không (crontab vuminh) | không | xoá cron + khoá |
| C-3c | Đường quay lại: khoá hgvm-ctl home -> .178 (forced command) để home chạy handback ngược | .178 (authorized_keys) + home (khoá) – HỎI | không | không | xoá dòng |
| C-4 | Home auto_takeover=false (/etc/hgvm-role.json + restart hgvm-role; hook brain không tạo lại container) | home – HỎI | CÓ | không | sửa lại + restart |
| C-5 | Token worker cho home (ghi bảng workers DB thật – cần duyệt) -> file 600 trên home, không in; runner mới chuẩn bị sẵn, CHƯA bật | Claude + home – HỎI | không | không | xoá token |
| **C-6** | **HANDBACK** trên .178: `sudo hgvm-handback.sh` (bổ sung: chép data/ cuối cùng). Ngay sau: dừng runner cũ home, bật runner --channels --yt-api | người dùng (.178 sudo) + home – HỎI; GIỜ VẮNG | CÓ (.178) | **CÓ**: chặn ghi ~3–5 phút; luồng đang phát bị ngắt 2 lần (web home tạo lại khi đóng băng; VIP sang .178 sau preempt_delay ~120 s) | trước bước 4 script tự quay lại; sau đó: handback ngược trên home (C-3c) |
| C-7 | Sau 1 ngày ổn: .178 auto_takeover=true; home auto_takeover=true khi đồng bộ ngược đạt; sao lưu hgvm.db .178 lên NAS | .178 sudo + home – HỎI | CÓ | không | đặt lại false |
| C-8 | Luồng phát (ha-plan mục 8): direct play mở rộng, VAAPI trọn vẹn, -extra_hw_frames – thử trên .178 rồi triển khai (bật bảo trì) | Claude, .178 | không | ~20 s web khởi động lại (giờ vắng) | image cũ |
| C-9 | 1 tuần chạy thật + ngày thử home tắt (phần web/YouTube; app/NetBird phải chờ GĐ D) | người dùng | – | có (ngày thử) | – |

## Quyết định 05/12/2026: D1 rclone ro (sau C-2, người dùng scp rclone.conf); D2 tắt dịch khi .178 đầu não (việc không mất);
D3 duyệt ở C-5; D4 tối cuối tuần, hẹn sau.

## (cũ) Cần người dùng quyết trước C-2
- D1 Nguồn cloud trên .178: (a) mount rclone chỉ đọc trên .178 (cài rclone, người dùng chép rclone.conf) – khuyên;
  (b) không mount: yêu cầu phim khớp cloud chờ admin, chỉ mục cloud đóng băng khi .178 là brain.
- D2 Dịch Ollama: (a) Ollama home nghe trên .242 chỉ cho .178 (đổi home) – dịch chạy khi home bật; (b) tắt dịch khi .178 brain.
- D3 Duyệt tạo token worker trong DB thật (C-5).
- D4 Giờ làm C-6.

## C-2 – ĐÃ LÀM 05/12/2026 bước 1,2,4,5 (bước 3 Telegram: token đã có trong DB settings – xem dưới) (trước đây: chưa sửa deploy/hgvm-178/docker-compose.yml vì hook vai trò chạy compose up từ file này)
D1 XONG 05/12/2026 (người dùng): .178 mount rclone ro 5 nguồn cùng đường dẫn home – /home/vuminh/workspace/mnt/{TV1K,TV1K1,
LTTA_New,LTTA_2024,LTTA_Meback} (rclone-tv1k|tv1k1|ltta|ltta2024|lttameback, cache /srv/yt/rclone-cache). Đã kiểm: fuse.rclone
ro, số mục gốc khớp home (1/2/207/9/2).
Sửa compose .178 (khi duyệt):
- volumes thêm 5 dòng như home: `{ type: bind, source: /home/vuminh/workspace/mnt/<SRC>, target: /cloud/<SRC>, read_only: true,
  bind: { propagation: rslave } }` (HGVM_CLOUD_ROOT mặc định /cloud – như home).
- HGVM_CLOUD_AUTO "1", HGVM_BACKLOG_GB_DAY "0", HGVM_BACKLOG_ACTIVE "2" như home (đang thiếu ở .178).
- HGVM_YT_TRANSPORT: api ; HGVM_WORKER_CHANNELS: "fetch,yt-admin,subs,import" (chỉ có tác dụng khi brain – ensure_channels bỏ qua ở standby).
- HGVM_TRANSLATE_URL "" giữ nguyên (D2).
- env_file /srv/yt/secrets/hgvm-brain.env: NGƯỜI DÙNG tự tạo (TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID; 600 vuminh).
Rồi build image hgvm-movie:178 từ src (có C-0) và up -d: web .178 vẫn STANDBY (không ai xem qua .178 khi VIP ở home).
Kiểm: healthz standby, trong container `ls /cloud/TV1K1` thấy dữ liệu, cloud.mounted() True, worker API 503 (standby).
Quay lại: git checkout compose cũ + `docker tag` image cũ (tag hgvm-movie:178-pre-c2 trước khi build) + up -d.

C-2 KẾT QUẢ (05/12/2026): image cũ tag hgvm-movie:178-pre-c2 (95ade0363621); mới 78beec4a1348. healthz standby:true;
container: 6 biến đúng, /cloud/* thấy dữ liệu (1/2/9/2/207), ghi -> Read-only; cloud.mounted() True cả 5; POST worker
hello/claim + admin -> 503; DB .178 không có việc channel:*/yt.fetch; không có getUpdates. VIP vẫn ở home; .178 secondary.
Xác nhận trong mã (điều kiện duyệt): HGVM_CLOUD_AUTO chỉ dùng trong _resolve_group/upgrade_step/lowres_step <- resolve_pending
<- cloud.maybe_refresh <- scheduler, mà scheduler KHÔNG chạy khi standby (main.py); POST /api/admin|worker bị StandbyGuard
503; ensure_channels return khi standby; notify.creds() trả None khi standby -> không gửi, không getUpdates.
Telegram: token + chat nằm trong DB settings (telegram_token/telegram_chat – ưu tiên hơn env) -> đầu não nào cũng dùng
được, không cần hgvm-brain.env. Chỉ máy KHÔNG standby mới poll -> handback: home đóng băng (standby) trước, .178 lên sau.
Quay lại C-2: `git -C ~/hgvm-yt checkout 834a4a1 -- deploy/hgvm-178/docker-compose.yml && docker tag hgvm-movie:178-pre-c2
hgvm-movie:178 && HGVM_STANDBY=1 HGVM_SCHEDULER=0 docker compose -f ~/hgvm-yt/deploy/hgvm-178/docker-compose.yml up -d hgvm-movie`.
