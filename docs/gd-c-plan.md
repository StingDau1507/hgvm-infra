# GĐ C – chuyển đầu não sang .178 (có đường quay lại) – ĐÃ DUYỆT 05/12/2026, làm TỪNG BƯỚC

ĐÃ LÀM: C-0 (src 25a6928), C-1, C-2 bước 1/2/4/5, C-3a, C-3b, C-3c (05/12). Tiếp: C-4, C-5 chờ duyệt; C-6 tối cuối tuần.
~~PHẢI XONG TRƯỚC C-6~~ XONG (người dùng xác nhận 05/12). ĐÃ KIỂM 05/12/2026 (chỉ đọc) – "gate" cổng 51000: thực ra là hgvm_server (/opt/docker-stack/HGVM/backend.py, FastAPI, demo
cũ), KHÔNG phải container hgvm-gate (đó là bộ chuyển tiếp NetBird, mạng host). backend.py KHÔNG quyết định gì theo IP: chỉ
cookie phiên (SessionMiddleware) + X-Forwarded-Host trong /verify (Caddy forward_auth tự gửi). IP khách chỉ dùng để GHI
lịch sử xem (X-Forwarded-For trước, không có mới dùng IP kết nối) – .178 gửi XFF = IP khách thật như home. -> KHÔNG cần sửa.
Luật chặn theo IP duy nhất là remote_ip trong Caddy – đã áp tại .178 (C-1).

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

## C-3a – ĐÃ LÀM 05/12/2026 (chỉ .178)
- deploy/standby/db-export.sh: dùng chung 2 chiều (DB theo hostname); CHỈ xuất khi máy này role=brain (exit 3 nếu không) –
  máy dự phòng không cho kéo bản cũ của nó. freeze khi handback không đổi state.json -> máy trả quyền vẫn xuất được.
- deploy/standby/data-export.sh (mới): forced command, chỉ `rsync --server --sender`, chỉ mục: subs import vi-detect tv-app
  yt-cookies.json dup_plan.json ltta_diff.json xpen240-sao-luu-uu-tien.txt (không DB, cache, db-slots, backups); chặn
  ký tự lạ/..; bỏ mục chưa tồn tại; rrsync -ro; chỉ khi là brain.
- deploy/standby/db-sync.sh: tham số theo hostname (home: DATA=/opt/docker-stack/HGVM/Movie/data, SRC=.178,
  KEY=~/.ssh/id_ed25519_dbsync178); lần đầu hgvm.db là file thật -> .backup sang db-slots/hgvm-pre-symlink-<ts>.db (không tự
  dọn) rồi mới đổi symlink. Cron .178 dùng thẳng file này – đã chạy thử: ok như cũ.
- deploy/standby/data-sync.sh (mới): dự phòng kéo data, KHÔNG --delete, bỏ khi giữ VIP/là brain; FORCE=1 cho handback.
- tests/test_sync_export.sh: 28 đạt (ssh giả + rrsync/rsync/sqlite3 thật). test_handback.sh 13 đạt.
- Đã cài ~/hgvm-ha/{db-export,data-export}.sh trên .178 (chạy thật: đang secondary -> từ chối, đúng). CHƯA thêm dòng
  authorized_keys nào trên .178 (cần khoá công khai tạo trên home ở C-3b).
Quay lại C-3a: `git -C ~/hgvm-yt revert <commit>` (db-sync.sh về bản cũ) + `rm ~/hgvm-ha/{db-export,data-export}.sh`.

## C-3b – đề xuất (trên home, CHỜ DUYỆT)
1. Home (vuminh, không sudo): tạo ~/.ssh/id_ed25519_dbsync178 + id_ed25519_datasync178 (không passphrase, chỉ dùng cho
   forced command). Claude thêm trên .178 authorized_keys: command="/home/vuminh/hgvm-ha/{db,data}-export.sh",
   from="192.168.88.242,192.168.88.243",restrict (home có 2 IP cùng mạng – nguồn có thể là .242 hoặc .243).
2. Home: chép db-sync.sh, data-sync.sh, db-export.sh (bản mới, có kiểm brain), data-export.sh vào ~/hgvm-ha/.
3. .178: tạo ~/.ssh/id_ed25519_datasync; home authorized_keys thêm 1 dòng command=data-export.sh,from=.178,restrict
   (để .178 kéo data của home lúc handback C-6 và khi home là đầu não).
4. Home crontab: */5 db-sync.sh rồi data-sync.sh -> tự BỎ QUA khi home là đầu não (như bây giờ); chỉ chạy sau handback.
Kiểm: từ home chạy tay -> "máy này là ĐẦU NÃO – không kéo"; từ home ssh bằng khoá mới -> .178 từ chối (chưa brain).

## C-3b + C-3c – ĐÃ DUYỆT 05/12/2026 – thứ tự làm (người dùng chạy MỘT dòng mỗi bước, báo kết quả rồi mới sang bước sau)
B-0 (.178): chép gói c3-<commit>.tgz sang home, giải nén ~/hgvm-ha/c3/ (chưa đổi gì đang chạy).
B-1 (home): c3-home.sh keys -> gửi 3 khoá công khai; Claude thêm 3 dòng authorized_keys trên .178 (from=.242,.243, restrict):
     dbsync178 -> ~/hgvm-ha/db-export.sh ; datasync178 -> ~/hgvm-ha/data-export.sh ; hgvmctl178 -> /usr/local/lib/hgvm-role/hgvm-ctl.sh
B-2 (home): c3-home.sh test-keys (lần đầu chấp nhận khoá máy .178 – so dấu vân tay).
B-3 (home): c3-home.sh export (sao lưu db-export.sh.bak-<giờ>) -> CHỜ ≥ 1 chu kỳ 5 phút, Claude kiểm db-sync.log .178.
B-4 (.178 + home): Claude tạo ~/.ssh/id_ed25519_datasync trên .178; người dùng thêm 1 dòng (echo >> authorized_keys) trên home;
     Claude thử DRY=1 data-sync từ .178.
B-5 (home): c3-home.sh sync (chạy thử: phải BỎ QUA vì home là đầu não/giữ VIP).
B-6 (home): c3-home.sh cron -> sau 5 phút kiểm ~/hgvm-ha/db-sync.log trên home: "giữ VIP – NGỪNG" (bỏ qua đúng).
C-1 (home, sudo): sudo bash ~/hgvm-ha/c3/c3-home.sh handback.   C-2 (.178, sudo): cài hgvm-handback.sh mới cho .178.

### Nhật ký C-3b
- B-0 xong (gói c3 trên home). B-1 xong: 3 khoá home; .178 authorized_keys +3 dòng (sao lưu authorized_keys.bak-20261205-094708).
- B-2 xong (lần 2, sau sửa test-keys f2100a1): known_hosts khớp SHA256:cuULR0FE…7bg; dbsync rc=3, datasync rc=2 (từ chối – đúng),
  hgvmctl rc=0 status secondary.
- B-3 xong 10:01:07: home db-export.sh mới (sao lưu ~/hgvm-ha/db-export.sh.bak-20261205-100107) + data-export.sh.
  Kiểm .178: lượt cron 10:05:09 ok hgvm-20261205-100501.db 250M 8s, symlink trỏ bản này, integrity_check ok, web .178 healthy.
- B-4: khoá .178 ~/.ssh/id_ed25519_datasync (SHA256:8Y3gHTAgeuLf4JfmIQwgPuFHl2kTI8OptP8fCN2sfpY) – chờ người dùng thêm dòng trên home.
- B-4 xong 10:10:05: home authorized_keys 4 dòng (sao lưu authorized_keys.bak-20261205-101005). DRY .178 đạt; hgvm.db bị từ chối.
- data-sync: bỏ *.log + --bwlimit 10240 (b9ef6eb). Cron .178 (người dùng cài 10:21:45, sao lưu ~/hgvm-ha/crontab.bak-20261205-102145):
  `2-59/5 … ionice -c3 nice -n 10 …/data-sync.sh >> ~/hgvm-data/data-sync.log`. Lượt đầu 10:22:05: 1.031 file 32,6 MB (subs 442,
  vi-detect 530, import 55 *.json…), 0 *.log, không xoá (không --delete).
- B-5 xong 10:23:42: home ~/hgvm-ha/{db-sync,data-sync}.sh (data-sync bản b9ef6eb), chạy thử bỏ qua đúng (giữ VIP/đầu não).
- B-6 xong 10:26:58: crontab home 1 dòng (sao lưu ~/hgvm-ha/crontab.bak-20261205-102658). Lượt 10:30:01: db-sync "vuminh-home đang giữ VIP – NGỪNG", data-sync "không kéo data"; hgvm.db home vẫn file thật; web healthy; .244 ở home. C-3b XONG.
- C-3c xong: home 10:38 /usr/local/lib/hgvm-role/hgvm-handback.sh (0612fb22…, mới – quay lại: sudo rm -f …);
  .178 10:43:13 thay bản cũ (sao lưu hgvm-handback.sh.bak-20261205-104313 = 6958002a…; quay lại: sudo cp -p …bak-20261205-104313
  …/hgvm-handback.sh). Không chạy handback. C-3 XONG.

## Còn lại trước C-6 (lập 05/12/2026 10:45)
| Bước | Ai/đâu | sudo | Cần ở nhà? | Ghi chú |
|---|---|---|---|---|
| C-4 home auto_takeover=false | người dùng, home | CÓ (sửa /etc/hgvm-role.json + restart hgvm-role) | không (không ảnh hưởng người xem: hook brain không tạo lại container – đã thấy ở H-6) | Claude chuẩn bị lệnh con c3-home.sh (sao lưu json có giờ, kiểm JSON, restart, xác minh) |
| C-5a token worker "home" | người dùng chạy 1 dòng trên home: tạo trong DB đầu não hiện tại (home) qua `docker exec hgvm-movie python3 -m app.worker_api create home '{caps}'` -> ghi THẲNG file ~/hgvm-ha/worker.env (umask 077, 600), không in | không | không | DB thật (D3) – duyệt khi tới. Thu hồi: UPDATE workers SET enabled=0 (bản a71652f trên home chưa có lệnh revoke – Claude thêm `revoke` vào worker_api, có test). Token đi theo DB sang .178 ở C-6 |
| C-5b chuẩn bị runner worker | Claude (kho) + người dùng chép | – | không | drop-in systemd cho hgvm-import-runner: --channels --yt-api --brain-url https://phim.hgvm.io.vn --caps …, EnvironmentFile=worker.env. CHƯA cài – cài/restart trong C-6 |
| Kiểm trước C-6 (Claude, chỉ đọc/thử) | .178 | – | – | xác thực worker API qua Caddy .178 (HGVM_TRUSTED_PROXIES có "caddy"; Caddy .178 = 172.18.0.3 mạng hgvm) – chỉ thử được khi web không standby -> thử bằng container tạm, không đụng web thật |
| Kịch bản C-6 viết sẵn | Claude | – | – | thứ tự: bảo trì -> dừng runner cũ home -> `sudo hgvm-handback.sh` trên .178 (đóng băng home, kéo DB + data cuối, đổi lease) -> .178 brain -> VIP sang .178 sau ~120 s -> bật runner worker home -> kiểm; kèm điểm quay lại từng bước |
| **C-6 HANDBACK** | người dùng (.178 sudo + home sudo) | CÓ | **CÓ – tối cuối tuần, giờ vắng** | chặn ghi ~3–5 phút, luồng phát ngắt 2 lần |
| C-7 (sau ≥1 ngày) | người dùng | CÓ | không | home auto_takeover=true khi đồng bộ ngược đạt; sao lưu hgvm.db .178 lên NAS |
| C-8 luồng phát | Claude + người dùng | – | giờ vắng (web .178 khởi động lại ~20 s) | |
| C-9 ngày thử tắt home | người dùng | – | **CÓ** (tắt/bật máy) | sau 1 tuần |
- 05/12 ~11:20 chuẩn bị C-4/C-5 (duyệt): src ebbdfd1 – `worker_api revoke <tên>` / `list` (không in token), runner dùng CHUNG
  caps cho mọi client một token (lỗi tìm thấy: hello của client YouTube và client kênh ghi đè caps của nhau -> việc kênh
  cần nas_write/cloud_mounts không ai nhận). Test src: 326 đạt, 5 lỗi có sẵn. c3-home.sh: `takeover off|on` (C-4/C-7),
  `token` (C-5a) – tests/test_c3_takeover_token.sh 23 đạt. C-5b: deploy/home/runner-worker.conf (drop-in, CHƯA cài).
  Thử worker API qua Caddy .178 bằng container tạm (DB trống, không khoá): deploy/standby/test-worker-api-caddy.sh 8/8 đạt
  (IP home/NetBird qua Caddy 200; Internet 403; token sai/thiếu/đã thu hồi 401; container khác giả XFF 403). Web thật không đổi.
  Kịch bản C-6: docs/c6-runbook.md.
