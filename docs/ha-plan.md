# Kế hoạch HGVM: .178 làm đầu não 24/7, worker, vuminh-home thế chỗ khi cần

Lập 04/12/2026 theo yêu cầu kiến trúc của người dùng. Thay mục 2–4 của `docs/yt-standalone-plan.md` (GĐ0–GĐ2 + H1 đã xong).
Trạng thái lúc lập: VIP .244 chạy (home MASTER, .178 BACKUP với web dự phòng HGVM_STANDBY), đồng bộ DB home→.178 mỗi 5 phút,
H1 xong (Caddy home dùng DNS-01). Chưa thay đổi gì khác.

## 1. Vai trò đích

| Máy | Vai trò thường ngày | Khi .178 chết |
|---|---|---|
| **.178** (i5-8500T, 6 nhân, 15 GB, UHD 630, SSD 191 GB trống, HDD 15 TB) | **ĐẦU NÃO 24/7**: Caddy, web + API app ĐT/TV/Windows, DB chính, Telegram, NetBird server + hgvm-gate + hgvm-tv, chuyển mã tương tác (VAAPI), worker tải YouTube/cloud, kho local 15 TB | — |
| **mini PC** (giống .178, không HDD, 1 LAN 1G) | WORKER tải/mạng: IP phụ chọn đường WAN, ghi thẳng NAS | vẫn worker (kéo việc từ đầu não mới) |
| **vuminh-home** .242 (i7-13700K, RTX 3060) | tắt bình thường; bật khi cần → WORKER việc nặng (NVENC, rclone LTTA/TV1K, Ollama, import runner) | **thế chỗ đầu não**: VIP .244, NetBird/hgvm-tv/gate đầy đủ như hiện nay |

Nguyên tắc: **chỉ MỘT đầu não tại một thời điểm**; **không tự trả quyền** (chỉ lệnh `hgvm-role handback` người dùng chạy);
NetBird server chỉ chạy ở đầu não; worker KHÔNG đụng file SQLite qua mạng – chỉ gọi API đầu não.

## 2. Thiết kế chính

### 2.1 Quyền đầu não (chống hai đầu não)
- **Lease + epoch trên NAS làm "nhân chứng"**: file `Xpen240 Kho-Phim/.hgvm-backup/brain/lease.json`
  `{"holder": "178"|"home", "epoch": N, "renewed_at": ...}`. Đầu não gia hạn 30 s/lần (qua `/mnt/xpen240-backup`, tài khoản hgvm-writer).
- **Dịch vụ `hgvm-role`** (systemd, mỗi máy có thể làm đầu não): trạng thái `brain` | `secondary` | `fenced`.
  - Chỉ ở `brain` mới: bật web không-standby, Telegram, scheduler, NetBird server, hgvm-tv/gate; keepalived ưu tiên cao.
  - Ở `secondary`: web HGVM_STANDBY (như .178 hiện nay), kéo bản sao từ đầu não, keepalived ưu tiên thấp, NetBird server TẮT.
- **Nhận quyền (home)** chỉ khi ĐỦ cả 3 trong 1–2 phút: (1) không gọi được .178 qua LAN (`/healthz` + ping) ;
  (2) không gọi được qua VIP .244 ; (3) lease trên NAS quá hạn > 120 s. Đọc NAS lỗi → **KHÔNG** nhận (không xác nhận được = không làm).
  Nhận quyền = ghi lease `holder=home, epoch+1` → kiểm lại đọc ra đúng → mới bật dịch vụ đầu não.
- **.178 sống lại**: đọc lease thấy `holder=home` epoch lớn hơn → vào `secondary` (không bật dịch vụ đầu não, keepalived thấp),
  kéo bản sao từ home. Không bao giờ tự giành lại.
- **`hgvm-role handback`** (người dùng chạy trên home): 503 bảo trì vài giây trên home → chép DB/NetBird/cấu hình cuối cùng
  home→.178 + integrity_check → ghi lease `holder=178, epoch+1` → .178 lên brain → home xuống secondary/worker.
- keepalived: ưu tiên do `hgvm-role` quyết (track_file), không còn cố định 150/100. Thêm **chế độ bảo trì** (file cờ) để
  khởi động lại Caddy/web có kế hoạch không làm VIP nhảy (bài học H1: Caddy home khởi động lại → VIP sang .178 ~2 phút).

### 2.2 Đồng bộ dữ liệu theo vai trò
- DB: `db-sync` chạy ở secondary, kéo từ brain (khoá forced-command như hiện nay, hai chiều theo vai trò). Brain không bao giờ nhận đè.
- NetBird: dữ liệu management (store + cấu hình, khoá) chép theo cùng nhịp; chỉ khởi động ở brain. Chép lúc NetBird đang chạy phải
  là bản chụp nhất quán (sqlite .backup của store).
- Cấu hình/khoá (.env, Caddy data không cần – mỗi máy tự cấp DNS-01).
- Tiến độ xem phát sinh ở brain tạm (khi home thế chỗ) đi về .178 qua `handback` (chép toàn DB) – không mất.

### 2.3 Worker
- Bảng `jobs` trong DB đầu não; API `/api/worker/*` (token riêng mỗi worker, chỉ LAN/NetBird):
  `register` (khai khả năng: `gpu_nvenc`, `vaapi`, `wan_ips`, `nas_write`, `cloud_mounts`, `yt_cookies`, dung lượng tạm),
  `claim` (kéo việc khớp khả năng, có lease 2 phút), `heartbeat`, `progress`, `complete`/`fail`. Hết lease → việc về hàng đợi.
- **Đổi runner hiện tại** (`tools/import_runner.py`: Fetcher, Cleaner, YtFetcher, YtTrash, YtSeries, YtMove, SubWriter – đang đọc/ghi
  JSON trong `data/` chung ổ với web) sang kéo việc qua API. Đây là việc lớn nhất và phải xong TRƯỚC khi chuyển đầu não.
- Việc **tương tác** (đang có người xem: chuyển mã, phụ đề khi phát) luôn làm ngay trên đầu não; quá tải thì hạ chất lượng (1080→720),
  không đẩy cho worker. Việc **nền** (tải, chuyển mã lưu trữ, dịch, quét) xếp hàng, web hiện "đang chờ worker …".

### 2.4 Lưu trữ local + chuyển NAS
- Tải về `/srv/yt/media/...` (HDD 15 TB .178); thêm kho `local178` vào thư viện → xem được ngay.
- 03:00 hằng đêm: chuyển đợt lên NAS (rsync → sha256 so khớp → đổi đường dẫn DB → giữ bản local thêm 7 ngày → xoá).
- Cảnh báo Telegram: ổ HDD > 70%, file chờ chuyển > 7 ngày, chuyển lỗi checksum.
- Cần quyền ghi `hgvm-writer` vào thư mục thư viện (Media, có thể Movies/TV_Shows) – **người dùng quyết sau khi xem kế hoạch**.

### 2.5 Mạng
- Mini PC dùng IP phụ chọn WAN. **.211/.212/.213 hiện gắn trên vuminh-home (enp5s0f0)** → không được dùng trùng.
  Đề xuất: cấp dải IP mới cho mini PC (vd .221/.222/.223) + luật router tương ứng (người dùng làm), home giữ .211–.213.
- NetBird: `netbird.hgvm.io.vn` + cổng 3478/udp (và các cổng relay/signal đang chuyển) phải trỏ VIP .244 thay vì .242 –
  sửa ở router + AdGuard (người dùng làm), chỉ khi NetBird server đã chuyển sang .178.

## 3. Giai đoạn

| GĐ | Nội dung | Thay đổi trên home? | Điều kiện xong |
|---|---|---|---|
| **A. Vai trò + lease** | `hgvm-role` (brain/secondary/fenced), lease trên NAS, keepalived theo vai trò, chế độ bảo trì, lệnh `handback`. Giai đoạn này home vẫn là brain (giữ nguyên hiện trạng), .178 secondary. | cài `hgvm-role` + đổi keepalived (hỏi từng việc) | thử: tắt home → .178 lên brain; bật home → home secondary, không giành; `handback` ngược lại; NAS mất → không ai giành quyền |
| **B. Worker API** | bảng jobs + `/api/worker/*`; chuyển từng khối runner sang API (YouTube trước, rồi Fetcher/Cleaner/Sub…), giữ chế độ cũ chạy song song tới khi thay xong; test pytest cho mỗi khối | đưa mã mới lên home (hỏi) | runner trên home chạy qua API, không còn đọc JSON chung |
| **C. Đầu não sang .178** | `handback` lần đầu: DB chính + web không-standby + Telegram + scheduler chạy trên .178; home thành secondary + worker (NVENC, rclone, Ollama, import). **Kèm xem lại luồng phát (mục 8)** | đổi vai trò home | 1 tuần chạy thật ổn; ngày thử home tắt (mục 5) đạt |
| **D. NetBird + hgvm-tv + gate** | chuyển 3 dịch vụ sang .178, dữ liệu NetBird đồng bộ theo vai trò, DNS/cổng NetBird → .244 | dừng bản trên home khi .178 nhận | app ĐT/TV kết nối được khi home tắt |
| **E. Kho local + chuyển NAS** | kho `local178`, mover 03:00 có checksum, giữ 7 ngày, cảnh báo 70%/7 ngày | — | cần quyền ghi thư viện của hgvm-writer (người dùng quyết) |
| **F. Mini PC worker** | cài OS/Docker, worker client, IP phụ WAN mới, ghi NAS | — | tải qua đủ các đường WAN, bot-wall 30 phút vẫn đúng |
| **G. App hợp nhất** | (GĐ6 cũ) một app ĐT/TV/Windows: đăng nhập → chọn Phim/YouTube/… | — | — |

Mỗi GĐ: làm trên .178 trước, test, rồi mới hỏi đưa lên home. A và B làm song song được; C cần A + B.

## 4. Rủi ro

| # | Rủi ro | Hậu quả | Giảm thiểu |
|---|---|---|---|
| R1 | Hai đầu não (split-brain) khi mạng LAN chập chờn hoặc lệch giờ | 2 DB ghi song song, NetBird 2 nơi | lease+epoch trên NAS làm nhân chứng, hạn lease tính theo giờ NAS/monotonic (mục 7), chrony; nhận quyền cần đủ 3 điều kiện; NAS không đọc được → không nhận; không tự trả quyền |
| R2 | NAS (nhân chứng) tắt/treo | không ai nhận quyền được khi .178 chết | chấp nhận (an toàn hơn split-brain); cảnh báo Telegram; lệnh `hgvm-role force-takeover` cho người dùng khi chắc chắn |
| R3 | Mất dữ liệu ghi trong ≤ 5 phút cuối khi .178 chết đột ngột (bản sao trên home cũ tối đa 5 phút) | mất tiến độ xem/yêu cầu mới vài phút | chấp nhận; có thể rút xuống 2 phút sau khi đo tải |
| R4 | Đổi runner sang API làm hỏng luồng tải/dọn/chuyển đang chạy thật | tải lỗi, dọn sai | chuyển từng khối, chạy song song, test pytest, giữ nút quay lại cũ |
| R5 (đã giảm) | UHD 630 không đủ chuyển mã khi nhiều người xem HEVC 10-bit/HDR | giật, chậm | Người dùng thử 04/12: HEVC 10-bit 1080p → H.264 720p VAAPI **16,1x** (cần `format=nv12` sau `scale_vaapi`, iHD 24.1.0). Direct play tối đa (mục 8), MAX_TRANSCODES 3, đo tải ở ngày thử. (QSV cần `libmfx1` cho Gen9 – dùng VAAPI) |
| R6 | 15 GB RAM cho web + NetBird + Caddy + tải + ffmpeg | hết RAM, OOM | giới hạn bộ nhớ từng container, theo dõi; tải nặng đẩy sang mini PC |
| R7 | Một ổ HDD 15 TB không RAID, UDMA_CRC=15 (kiểm tra dây SATA – mục 7) | mất file chưa chuyển NAS (≤ 1 ngày + 7 ngày giữ) | mover hằng đêm có checksum; theo dõi SMART hằng tuần, cảnh báo khi CRC tăng |
| R8 | Chép dữ liệu NetBird không nhất quán | peer mất kết nối, phải đăng ký lại | sqlite .backup store, chỉ chạy ở brain, thử ở GĐ D với 1–2 thiết bị trước |
| R9 | DNS ở 2 nơi (router + AdGuard), quên sửa một nơi | một số máy vào sai máy | danh sách kiểm DNS trong mỗi bước đổi; ghi ở CLAUDE.md |
| R10 | Trùng IP WAN .211–.213 giữa home và mini PC | mất mạng chập chờn | cấp dải IP mới cho mini PC |
| R11 | Khởi động lại dịch vụ có kế hoạch làm VIP nhảy (đã gặp ở H1) | 2 phút chạy dự phòng | chế độ bảo trì trong `hgvm-role` |
| R12 | Cookie YouTube Premium/khoá phải có ở nhiều worker | lộ khoá | chỉ chép tới worker cần (khai `yt_cookies`), quyền 600, không in |
| R13 | Tên miền vuminh.online hết hạn 06/2027 | mất tên phụ | việc dọn trước 06/2027 đã ghi CLAUDE.md; chk_web chỉ dùng phim.hgvm.io.vn |
| R14 | .178 một card mạng 2,5G, một nguồn điện | .178 chết = dựa vào home bật | home có thể bật từ xa (Wake-on-LAN qua router/mini PC – cân nhắc) |

## 4b. Checklist GĐ D (ghi 05/12/2026)
- [ ] Khi NetBird server chuyển sang .178: sửa `TV_NETBIRD_IP` (deploy/hgvm-178/tv-run.sh, mặc định 192.168.88.242 – hgvm-tv
      .178 phân giải netbird.hgvm.io.vn bằng --add-host vì DNS công cộng trả IP WAN, hairpin treo) + `extra_hosts` của gate.
- [ ] Trỏ app ĐT/TV sang .244:8092 + luật router IoT (192.168.40.0/24 -> .244:8092); bỏ bộ chuyển tiếp hgvm-fwd trên home.
- [ ] Bỏ tin proxy .242/.243 ở web/TV .178 khi gate không còn qua home.

## 5. Danh sách kiểm tra – ngày thử vuminh-home TẮT (sau GĐ C, D)

**Chuẩn bị (hôm trước)**
- [ ] .178 đang là brain (lease holder=178), home secondary; bản sao DB trên home mới < 5 phút.
- [ ] Sao lưu DB .178 + bundle src lên NAS trong ngày; ghi lại số liệu: số user, title, yêu cầu đang chờ.
- [ ] Danh sách DNS (router + AdGuard): phim.*, netbird.* → .244. Cổng 80/443/3478 (+ NetBird) → .244.
- [ ] Thông báo người nhà (Telegram) giờ bắt đầu/kết thúc.

**Tắt home (tắt máy hẳn, không chỉ dừng dịch vụ)**
- [ ] VIP .244 vẫn ở .178; keepalived .178 không đổi trạng thái; lease không đổi.
- [ ] Web: đăng nhập, trang chủ, tìm kiếm, ảnh poster, phụ đề – trong nhà (LAN) và qua NetBird; ngoài nhà vẫn 403 đúng quy tắc.
- [ ] Phát: H.264 (remux), HEVC 8-bit, HEVC 10-bit/HDR (chuyển mã VAAPI), VP9; tua; 3 người xem cùng lúc – ghi CPU/GPU/RAM.
- [ ] YouTube: Video / Âm nhạc / Karaoke / Phim bộ phát được; yêu cầu tải mới → admin duyệt → worker (.178/mini PC) tải → xem được ngay từ kho local.
- [ ] App ĐT (4G qua NetBird), app TV, app Windows: đăng nhập + phát.
- [ ] NetBird: thiết bị mới đăng ký qua hgvm-gate được; thiết bị cũ không phải đăng ký lại.
- [ ] Telegram: thông báo + nút duyệt hoạt động (chỉ .178 gửi).
- [ ] Việc cần home (NVENC, LTTA/TV1K, Ollama dịch): hiện "đang chờ worker", không lỗi, không treo web.
- [ ] Bị chặn bot YouTube → nghỉ 30 phút (nếu gặp).
- [ ] 03:00: mover chuyển NAS có checksum; db-sync/backup-src/backup-db chạy; log không lỗi.
- [ ] Cảnh báo: thử giả ổ > 70% / file chờ > 7 ngày (môi trường thử).

**Thử sự cố trong ngày**
- [ ] Rút mạng .178 2 phút khi home TẮT: không ai nhận quyền (đúng); cắm lại → .178 tiếp tục brain, không mất dữ liệu.
- [ ] Bật home khi .178 khoẻ: home chép bản sao, thấy .178 → chỉ làm worker; nhận việc NVENC/rclone đang chờ.
- [ ] (Tuỳ chọn) Tắt .178 khi home đang bật: home nhận quyền trong 1–2 phút; VIP + NetBird lên ở home; bật lại .178 → secondary;
      `hgvm-role handback` → về .178, tiến độ xem phát sinh trên home có ở .178.

**Kết thúc**
- [ ] So số liệu với lúc chuẩn bị; đọc log lỗi cả ngày; ghi kết quả vào CLAUDE.md.

## 6. Quyết định của người dùng (04/12/2026 – kế hoạch ĐÃ DUYỆT, bắt đầu GĐ A + B song song, làm/thử trên .178 trước)
1. Quyền ghi thư viện cho hgvm-writer: chỉ thêm khi tới GĐ E, đầu tiên CHỈ Media.
2. IP WAN mini PC: .221–.223 (người dùng làm luật router).
3. Wake-on-LAN cho vuminh-home: làm; bước đầu chỉ bật thủ công qua router.
4. Mất tối đa 5 phút dữ liệu khi .178 chết đột ngột; xem lại sau GĐ C.

## 7. Bổ sung (04/12/2026)
- **Đồng bộ giờ**: chrony trên mọi máy (.178, home, mini PC) cùng nguồn NTP; cảnh báo khi lệch > 1 s.
  Hiện trạng: .178 + home dùng systemd-timesyncd, NTPSynchronized=yes; lệch NAS–.178 < 0,03 s.
- **Hạn lease theo giờ NAS**: không so với đồng hồ máy. Tuổi lease = mtime(file thăm dò vừa ghi) − mtime(lease.json),
  cả hai mtime do NAS đặt. Cần xác minh ở GĐ A rằng mtime là do NAS (SMB server) đặt, không phải client gửi lên
  (thử làm lệch giờ một máy trong môi trường thử). Nếu không chắc → thêm bộ đếm `seq` tăng dần trong lease, bên xem
  coi lease "chết" khi seq không đổi trong N lần đọc liên tiếp cách nhau đo bằng đồng hồ đơn điệu (monotonic) của chính nó.
- **Ổ 15 TB**: kiểm tra/thay dây SATA (UDMA_CRC_Error_Count=15) – việc phần cứng của người dùng; sau đó theo dõi CRC
  hằng tuần (smartctl), cảnh báo khi tăng. Ghi số hiện tại làm mốc: 15 (04/12/2026).

## 8. Luồng phát – direct play (thêm 04/12/2026, làm trong GĐ C)
Nguyên tắc: **copy video/âm thanh khi được, chỉ chuyển mã khi bắt buộc.**
- **App/trình duyệt khai khả năng** mỗi lần phát: codec video (h264/hevc/av1/vp9), 10-bit, HDR (HDR10/HLG/DV), độ phân giải tối đa,
  codec âm thanh (aac/ac3/eac3/dts/truehd, số kênh), phụ đề dạng ảnh (PGS) hiển thị được không, băng thông đo được.
  Hiện có: `decide()` (app/stream/manager.py) đã dùng `hevc`, `hevc10`, `maxh` → mở rộng thêm âm thanh, HDR, av1/vp9, PGS, băng thông.
- **Chỉ chuyển mã khi**: thiết bị không giải mã được; mạng yếu (4G/hầm, Wi-Fi 2.4 GHz – băng thông đo < bitrate gốc × hệ số);
  phụ đề PGS phải đốt vào hình (thiết bị không vẽ được); trình duyệt không hỗ trợ (vd HEVC trên Chrome/Firefox không có giải mã phần cứng).
  Âm thanh: copy nếu hỗ trợ, nếu không chỉ chuyển âm thanh (AAC) và vẫn copy video.
- **Luồng VAAPI phần cứng trọn vẹn** (hiện đang giải mã CPU rồi `hwupload`): `-hwaccel vaapi -hwaccel_output_format vaapi
  -extra_hw_frames N` → `scale_vaapi=w=-2:h=H:format=nv12` (10-bit → 8-bit) → `h264_vaapi`. HDR: tone-map (tonemap_vaapi nếu
  driver hỗ trợ, không thì đường CPU zscale hiện tại).
- **Lỗi "Cannot allocate memory" cuối luồng**: tái hiện trên pipeline HLS thật (fMP4, -copyts, seek, hết file), thử
  `-extra_hw_frames` (16/32/64) và `hwupload=extra_hw_frames=`; ghi lại phiên bản ffmpeg/driver; thêm test.
- Đo ở ngày thử: số luồng chuyển mã đồng thời UHD 630 chịu được (1080p/720p, có/không HDR) → chỉnh MAX_TRANSCODES.
