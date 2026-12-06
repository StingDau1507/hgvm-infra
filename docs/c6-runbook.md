# C-6 – TRẢ QUYỀN ĐẦU NÃO: home -> .178 (kịch bản, lập 05/12/2026)

Giờ do người dùng chọn: **tối cuối tuần, ở nhà, giờ vắng**. Mỗi bước MỘT dòng, chạy xong báo kết quả rồi mới sang bước sau.
Tổng thời gian dự kiến: ~25–35 phút (chuẩn bị 10, chuyển quyền 3–5, kiểm 10–15).
Ảnh hưởng: **chặn ghi ~3–5 phút** (đăng nhập/xem vẫn được, không lưu tiến độ xem, không duyệt/quản trị), **luồng phát
ngắt 2 lần** (web home chuyển dự phòng ~20 s; web .178 khởi động lại + VIP sang .178 ~20–60 s).

## Chuẩn bị D-2/D-3 TRƯỚC giờ hẹn (mỗi bước người dùng duyệt, MỘT dòng)
Thiết kế (05/12): gate KHÔNG trỏ cứng sang .178 – nó trỏ vào bộ chuyển tiếp hgvm-fwd trên home (127.0.0.1:8093 cho cổng 80;
8092 giữ 127.0.0.1:8092), hook vai trò của home đổi bảng chuyển tiếp: home brain -> 8093 tới web home, hgvm-tv home chạy;
home secondary -> dừng hgvm-tv home, fwd 0.0.0.0:8092 + 127.0.0.1:8093 tới .178 (8092 TV, 8090 web). Nhờ vậy: gate đổi MỘT
lần trước C-6 (không đổi hành vi), handback ngược / home thế chỗ tự quay về, không phải sửa gate lần nữa.
| # | Ở đâu | Lệnh | Ảnh hưởng | Quay lại |
|---|---|---|---|---|
| P-1 | .178 (Claude, không sudo) | tạo lại web .178 (dự phòng) với cổng 192.168.88.178:8090 + tin proxy .242/.243 | không (web .178 dự phòng) | image/compose cũ |
| P-2 | .178 (sudo) | cài role-tv.sh mới (giữ TV đang chạy, có fwd) – sao lưu có giờ | không | bản sao lưu |
| P-3 | .178 -> home (không sudo) | chép gói c3 mới, kiểm sha | không | – |
| P-4 | home (sudo) | `sudo bash ~/hgvm-ha/c3/c3-home.sh d2` – cài role-tv/fwd-run/hgvm-fwd/hgvm-ctl/hook/tv.env, sao lưu | không (không khởi động gì) | dòng in ra |
| P-5 | home (không sudo) | `bash ~/hgvm-ha/c3/c3-home.sh d2-fwd` – bật hgvm-fwd bảng brain; hgvm-tv home giữ nguyên | không (chưa ai dùng 8093) | `bash /usr/local/lib/hgvm-role/fwd-run.sh stop` |
| P-6 | home (không sudo, giờ vắng) | `bash ~/hgvm-ha/c3/c3-home.sh d3-gate` – gate cổng 80 -> 127.0.0.1:8093, tạo lại gate | app qua NetBird ngắt vài giây (gate kết nối lại) | dòng in ra |
| P-7 | Claude + người dùng | thử app ĐT qua NetBird vẫn vào được (cổng 80 qua fwd), TV LAN vẫn xem | – | – |

## Điều kiện trước (Claude kiểm, chỉ đọc – ngay trước giờ hẹn)
- C-4 xong (home auto_takeover=false) và C-5a xong (`~/hgvm-ha/worker.env` 600 trên home, DB home có worker `home` bật).
- home brain/prio 50, .178 secondary/prio 0, `.244` ở home, lease_anomaly null cả hai máy.
- db-sync .178 chạy đều (lượt cuối < 6 phút, integrity ok); data-sync .178 "data ok".
- .178: `/cloud` đọc được 5 nguồn; web .178 healthy (standby); Caddy .178 khoẻ; thử worker API qua Caddy đạt
  (`deploy/standby/test-worker-api-caddy.sh`, đã đạt 8/8 ngày 05/12 với mã ebbdfd1).
- **Không có phim đang nhập**: `data/import/status.json` trên home không chạy auto_import (runner dừng chờ tối đa 1 giờ
  – TimeoutStopSec=3600). Có thì chờ xong hoặc dời giờ.
- Không ai đang xem (`/healthz` sessions = 0) – nếu có thì chờ.
- Mã web .178 = mã mới nhất (có `revoke`); nếu chưa: Claude build lại image .178 (standby, không ảnh hưởng ai) trước giờ hẹn.

## Các bước
| # | Ở đâu | Lệnh (dự kiến) | Thời gian | Kiểm đạt | Quay lại |
|---|---|---|---|---|---|
| 0 | home | `bash ~/hgvm-ha/c3/c3-home.sh precheck` (chỉ đọc, không sudo; 10 mục, test 6 ca) | 1' | dòng cuối "KẾT QUẢ precheck: SẴN SÀNG" (exit 0). "CHỜ" (exit 3: đang nhập/tải, có người xem) = chạy lại sau ít phút; "CHƯA SẴN SÀNG" (exit 1) = KHÔNG làm C-6 | – |
| 1 | home (sudo) | `sudo systemctl stop hgvm-import-runner` | ≤1' (lâu hơn = đang nhập phim → chờ) | `systemctl is-active` = inactive | `sudo systemctl start hgvm-import-runner` |
| 2 | .178 (sudo) | `sudo /usr/local/lib/hgvm-role/hgvm-handback.sh` | 2–4' | in "XONG: 178 là ĐẦU NÃO" | trước bước 4 của script: script TỰ quay lại (mở băng home, tắt bảo trì). Sau bước 4: xem mục "Sau điểm không quay lại" |
| 3 | Claude kiểm (chỉ đọc) | – | 3' | .178 brain/prio 50, web .178 không standby, healthz qua VIP ok không standby; **hgvm-tv .178 chạy :8092** (hook brain); home fenced→secondary, web home standby, **hgvm-tv home đã dừng, hgvm-fwd bảng secondary** (hook home: freeze ở bước 2.2 đã dừng TV home); `.244` ở .178 (≤2'); Telegram chỉ .178 poll | – |
| 3b | người dùng + Claude | TV LAN (.190) xem 1 phim qua .243:8092 (fwd -> TV .178); app ĐT qua NetBird đăng nhập + xem; tiến độ ghi vào DB .178 | 5' | `progress` mới trên .178; log hgvm-tv .178 thấy IP khách đúng (10.77.x qua gate, .243 cho LAN) | handback ngược (mục dưới) |
| 4 | home (sudo) | cài drop-in worker: `sudo install -D -m 0644 ~/hgvm-ha/c3/runner-worker.conf /etc/systemd/system/hgvm-import-runner.service.d/worker.conf && sudo systemctl daemon-reload && sudo systemctl start hgvm-import-runner` | 1' | journal runner: hello 200, không 401/403; DB .178 `workers.home.last_seen_at` mới, last_ip .242/.243 | `sudo rm -f …/worker.conf && sudo systemctl daemon-reload` (runner để DỪNG cho tới khi sửa) |
| 5 | người dùng + Claude | thử thật: xem 1 phim, mở trang YouTube, duyệt 1 video YouTube (worker home tải), quản trị mở được | 5–10' | việc `yt.fetch` running→done trên .178, file vào Media/ qua runner home | – |
| 6 | Claude kiểm | cron: home db-sync/data-sync bắt đầu KÉO từ .178 (lượt */5 kế), .178 db-sync/data-sync "đầu não – bỏ qua" | 5' | home `hgvm.db` thành symlink db-slots, integrity ok | `crontab ~/hgvm-ha/crontab.bak-20261205-102658` (home) |

Trong bước 2 (script hgvm-handback.sh trên .178), theo thứ tự:
1. kiểm: lease của home, .178 secondary, điều khiển được home (khoá hgvmctl);
2. bảo trì cả hai máy 15' (VIP không nhảy), **đóng băng home** (hgvm-ctl freeze: dừng hgvm-tv home + fwd sang .178,
   web home -> dự phòng, chặn ghi) – ~20 s. TV/app ngắt từ đây tới khi .178 lên brain (~1–2'): fwd trỏ .178:8092 chưa chạy;
3. kéo DB cuối + integrity_check (~7 s), kéo data/ (~5 s);
4. **đổi lease -> 178 (điểm không quay lại)**;
5. hgvm-role .178 -> brain (≤10 s) -> hook brain: web .178 bỏ standby (container tạo lại ~20 s), rồi hgvm-tv .178 chạy
   (:8092, netbird qua --add-host .242); home thấy lease mới ->
   fenced -> secondary; tắt bảo trì -> keepalived: .178 150 > home 100 -> `.244` sang .178.
   Thời điểm VIP chuyển: cả hai máy đặt `preempt_delay 120` -> VIP có thể sang NGAY hoặc sau tới ~2 phút (trong lúc
   chờ, VIP còn ở home: web home dự phòng – xem được, chặn ghi). Bước 3 chờ tối đa 3 phút; quá thì báo Claude, KHÔNG
   restart keepalived.

## Sau điểm không quay lại (lease đã thuộc .178) mà có sự cố
- Web .178 lỗi: **không** đổi lease bằng tay. Chạy handback NGƯỢC trên home (`sudo /usr/local/lib/hgvm-role/hgvm-handback.sh`
  trên home – kéo DB .178 về, lease -> home). Đã cài sẵn ở C-3c, khoá dbsync178/datasync178/hgvmctl178 đã thử (B-2).
- TV/app lỗi sau C-6: kiểm `docker inspect hgvm-fwd` trên home (bảng secondary), `hgvm-tv` trên .178 healthy; tạm thời
  có thể chạy tay trên home `bash /usr/local/lib/hgvm-role/role-tv.sh secondary` (chỉ đặt lại fwd, không đổi vai trò).
- Runner worker lỗi: gỡ drop-in (cột "Quay lại" bước 4), runner dừng – việc tải chờ trong hàng đợi .178, không mất.
- Mất tối đa: tiến độ xem/ghi trong vài giây giữa bước 2.3 và 2.4 (đã chặn ghi nên thực tế 0).

## Dọn sau C-6
- 2 file `.lock` rỗng trong `/opt/docker-stack/HGVM/Movie/data` trên home (tạo lúc B-5b, khoá của db-sync/data-sync):
  GIỮ NGUYÊN – cron home dùng lại chúng (flock) sau C-6. Vô hại, không cần xoá.

## Sau C-6
C-7 (≥ 1 ngày, đồng bộ ngược ổn): home auto_takeover=true (`sudo bash ~/hgvm-ha/c3/c3-home.sh takeover on` – lúc đó
home là secondary nên lệnh này cần sửa điều kiện "brain/prio 50" trước khi dùng; Claude làm ở C-7). `auto_takeover` của
.178 hiện `false` (P-1): khi .178 là đầu não giá trị này không tác dụng; nó chỉ có tác dụng khi lease thuộc home (vd sau
khi chạy handback ngược hoặc home tự nhận quyền). C-7 bật `true` cho .178 cùng lúc với home (sửa /etc/hgvm-role.json .178
+ restart hgvm-role .178, sudo) để hai chiều đối xứng. Sao lưu
hgvm.db .178 lên NAS. Thu hồi token worker khi cần (trên .178): `docker exec hgvm-movie python3 -m app.worker_api revoke home`.

## Nhận xét NX1–NX3 (05/12/2026) – kết quả kiểm chỉ đọc
**NX1 – đường runner home -> đầu não.** Home: enp7s0 .242 (+VIP .244), enp5s0f0 .243 (+.211/.212/.213 WAN), enp5s0f1 .151;
DNS 8.8.8.8/1.1.1.1 -> `phim.hgvm.io.vn` = 1.53.142.47 (IP WAN FPT). Gọi thử `/api/worker/hello` (không token) từ home:
qua tên miền (DNS công cộng) -> **treo 15 s (hairpin hỏng)**; `--resolve …:192.168.88.244` -> 401 (VIP ở home, đúng);
`--resolve …:192.168.88.178` -> **503 dự phòng** (đúng, không 403; route home -> .178 đi enp5s0f0 nguồn .243).
Caddy .178 KHÔNG có luật riêng cho worker API: luật phim.* là 403 ngoài 192.168.88.0/24, 192.168.40.0/24, 100.64.0.0/10;
app kiểm HGVM_ADMIN_CIDRS (192.168.88.0/24, 100.64.0.0/10) – .242/.243/.151 đều qua. Sửa: client worker có
`HGVM_BRAIN_CONNECT` (nối TCP thẳng IP, SNI/Host/chứng chỉ theo tên; src eb9e390, test); drop-in đặt
`HGVM_BRAIN_CONNECT=192.168.88.244` (VIP đi theo đầu não). Không đổi DNS/hosts của home.
**NX2 – app ĐT/TV (CHẶN C-6).** `hgvm-tv` (host network :8092, HGVM_TV_MAIN=http://127.0.0.1:8090 = web home, gắn
data/ của home) GHI THẲNG DB home: phiên đăng nhập TV, tiến độ xem (`/tv/s/<id>/progress`, 284 lần/24 h), tunnel_requests/
devices; gọi NetBird API 127.0.0.1:8081. Khách 24 h: 192.168.88.190 (1.431 yêu cầu), .183, 192.168.40.81, NetBird 10.77.x.
`hgvm-gate` (NetBird userspace): 8092 -> 127.0.0.1:8092 (hgvm-tv home), 80 -> 127.0.0.1:8090 (web home TRỰC TIẾP, không VIP).
Sau C-6: web home dự phòng + DB home bị thay bằng bản .178 mỗi 5 phút -> TV mất phiên/tiến độ, đăng nhập/duyệt thiết bị
mới hỏng, ghi bị đè. => Phải làm trước (hoặc cùng) C-6 phần GĐ D: D-1…D-3 (đề xuất trong trả lời cho người dùng).
**NX3** – `c3-home.sh precheck` thêm: drop-in có HGVM_BRAIN_CONNECT; worker API -> .244 = 401, -> .178 = 503 (403 = SAI);
hgvm-tv còn HGVM_TV_MAIN=127.0.0.1 -> SAI; hgvm-gate còn 127.0.0.1 -> SAI. Chỉ đọc đúng 2 biến đó (không in Env khác).
- D-1b 05/12 ~12:00 XONG: deploy/hgvm-178/test-tv-d1.sh (bản sao DB, mạng docker --internal, TV nghe 127.0.0.1 trong netns riêng, NAS ro, không nạp khoá) 12/12 đạt: healthz; phiên TV đúng 200 / sai 401; proxy /api/home 200; H.264 copy (remux) + HEVC 10-bit chuyển mã h264_vaapi /dev/dri/renderD128; progress vào bản sao, DB thật không có user thử; enroll không NetBird -> 503 gọn; không ra Internet, 0 dòng Telegram/NetBird; web .178 thật không khởi động lại; dọn sạch. Phiên TV tạo thẳng trong bản sao (không thử luồng ghép mã /tv/pair).
- D-1c 05/12 12:35 XONG (người dùng sudo): .178 cài role-tv.sh 49c35361, hgvm-ctl.sh 81b04f05, hooks brain 2622c6c4/secondary fe398983/fenced aab756be, /etc/hgvm-role/tv.env ac4bdd96 (trỏ ~/hgvm-yt/deploy/hgvm-178/tv-run.sh). Sao lưu /usr/local/lib/hgvm-role/bak-d1c-20261205-123342 (quay lại: cp -p brain/secondary/fenced về /etc/hgvm-role/hooks, hgvm-ctl.sh về /usr/local/lib/hgvm-role, rm role-tv.sh + tv.env). Kiểm 12:36: sha khớp kho, bash/sh -n ok, chạy khô role-tv/hook đúng thứ tự, .178 secondary prio 0, web standby (StartedAt không đổi), không có hgvm-tv, không nghe 8092, .244 ở home, 0 lần chạy hook.
- P-1 XONG 05/12 13:30 (Claude, .178): web .178 tạo lại (image 8ced2c90 không đổi, tag hgvm-movie:178-pre-d3), cổng 127.0.0.1:8090 + 192.168.88.178:8090, HGVM_TRUSTED_PROXIES thêm .242/.243; healthz .178:8090 (từ .178 và từ home) {"ok":true,...,"standby":true}. Quay lại: git -C ~/hgvm-yt checkout 12a588b~1 -- deploy/hgvm-178/docker-compose.yml && HGVM_STANDBY=1 HGVM_SCHEDULER=0 docker compose -f ~/hgvm-yt/deploy/hgvm-178/docker-compose.yml up -d --no-build hgvm-movie
- P-2 XONG 05/12 13:45:45 (người dùng, .178): role-tv.sh 8b8061c7… (sao lưu role-tv.sh.bak-p2-20261205-134545); precheck-178 SẴN SÀNG (2 lưu ý).
- (a) SỬA 05/12: TCP thô ở 0.0.0.0:8092 làm mọi khách thành .243 (LAN + quản trị) và cho giả X-Forwarded-For -> hgvm-fwd chế độ
  "http+" cho 8092: nối IP thật vào CUỐI X-Forwarded-For, bỏ X-Real-IP/Forwarded, Connection: close, header lạ -> 400, hạn
  header 30 s. Thử thật với uvicorn web .178 (khách 172.17.x, nguồn fwd được tin): http+ giả XFF 192.168.88.5 -> lan=False;
  tcp thô -> lan=True (tái hiện lỗi); Range 206 khớp từng byte; 2 yêu cầu dồn -> chỉ 1 tới đích. 8093 (gate, 127.0.0.1) giữ TCP thô.
- P-3 XONG 14:16:27 (gói c3-5e2e51d, sao lưu ~/hgvm-ha/c3.bak-p3-20261205-141627). P-4 XONG 14:19:21 (sao lưu bak-d2-20261205-141921,
  không container nào tạo lại). P-5 XONG 14:28 (hgvm-fwd bảng brain, hgvm-tv giữ nguyên). precheck home 14:28: chỉ còn SAI D-3 gate (P-6).

## Việc dồn lại – làm khi người dùng VỀ NHÀ (quyết định 05/12/2026 ~15:10: C-6 chạy khi người dùng ở ngoài, chỉ qua terminal Tailscale)
- [ ] TV LAN (192.168.40.80 – không phải .190): xem 1 phim qua .243:8092 (sau C-6 đi hgvm-fwd http+ -> hgvm-tv .178), tiến độ xem ghi vào DB .178, log hgvm-tv .178 thấy IP .190 (không phải .243).
- [ ] App ĐT qua NetBird (4G): đăng nhập, phát 1 phim remux + 1 phim transcode; trình duyệt http://10.77.173.220/ (cổng 80 -> hgvm-fwd 8093 -> web; CHƯA có client thật nào thử đường này).
- [ ] Router: kiểm .244 (VIP) – NAT/hairpin/WAN pinning khi VIP ở .178 (nghi vấn tốc độ ngoài mạng: WAN pinning .244 hoặc Cloudflare proxy).
- [ ] Đo tốc độ 4G trước/sau (mở app tới trang chủ; bấm phát tới hình đầu – cùng 1 phim remux + 1 tập VP9 transcode; 3 lần mỗi mục), kèm log máy chủ cùng phút.
- [ ] Tốc độ qua hgvm-gate (userspace netstack): đo MB/s + byte đầu qua 10.77.173.220:8092 so LAN .243:8092 (261–269 MB/s, đo 05/12) – cần một peer NetBird (client tạm, người dùng duyệt) hoặc đo từ điện thoại. Peer ĐT Direct hay Relayed lúc xem: chưa xác định.
- [ ] hgvm-videtect trên home (Whisper large-v3 CPU, 8 luồng, ~790% CPU, 05/12 15:38 load 10,5 / 78–86 °C): ghi kết quả vào
  home data/vi-detect; SAU C-6 data-sync chỉ kéo .178 -> home nên kết quả mới KHÔNG tới web .178 (phí CPU, có thể bị ghi đè).
  ĐÃ DỪNG TAY 05/12/2026 16:05:31 (người dùng, `docker stop hgvm-videtect`, exit 143) sau các đỉnh 93/97/96 °C (15:54–16:00,
  đáy lên 84 °C). KHÔNG BẬT LẠI cho tới khi có kế hoạch: giới hạn --threads/--cpus, chỉ chạy đêm, hoặc chuyển GPU / .178
  (restart=unless-stopped -> khởi động lại máy cũng không tự bật; bật lại = `docker start hgvm-videtect`). Phim đang nhận
  diện dở (Fist of the North Star) sẽ làm lại từ đầu.
  (Trước đó) QUYẾT 05/12: KHÔNG dừng trước C-6 (chỉ dừng khẩn cấp `docker stop hgvm-videtect` nếu CPU home > 90 °C – Claude theo dõi).
  NGAY SAU C-6 (xong bước 6 + kiểm): đề xuất người dùng dừng videtect. GĐ sau – chọn một: (a) đồng bộ 2 chiều riêng
  data/vi-detect (home đẩy kết quả lên .178, khoá rrsync ghi giới hạn đúng thư mục đó) hoặc (b) chuyển videtect sang .178
  (đọc DB đầu não, CPU i5-8500 yếu hơn -> threads thấp/chạy đêm) hoặc (c) chạy như việc worker qua API (kết quả gửi về đầu não).
- [ ] Giới hạn runner worker home (đề xuất 05/12, chưa làm): drop-in Nice=10, IOSchedulingClass=best-effort 7, CPUWeight=50,
  CPUQuota=800%; giữ 2 khe YouTube (.211/.213). QUYẾT 05/12: để lúc người dùng về nhà; cài cùng bước 4 nếu người dùng có mặt.

## Dừng runner ở bước 1 – đã xác minh graceful (05/12/2026)
- systemd home: KillMode=mixed, KillSignal=SIGTERM, TimeoutStopSec=1h (sau 1 giờ mới SIGKILL), Restart=always.
- import_runner.loop (cả bản đang chạy trong bộ nhớ 0b390adc/8cbd86e lẫn bản mới): SIGTERM -> thoát vòng sau lượt hiện tại;
  yt-dlp terminate (lần sau tải tiếp phần dở); rclone terminate + wait (file dở chép lại); script nhập phim nhận SIGINT ->
  "dừng an toàn sau phim hiện tại" + wait -> không bị giết giữa chừng (trừ khi quá 1 giờ).
- Điều kiện bắt đầu C-6 (người dùng nới 05/12): không SAI, 0 người xem, CHỜ chỉ gồm tải YouTube + tải cloud pha copying
  (tự tải tồn đọng chạy liên tục ~20 việc/giờ, không bao giờ rảnh). Lệnh bước 1 tự kiểm status.json ngay trước khi dừng:
  đang nhập phim thì KHÔNG dừng.
- [ ] Tản nhiệt home: sau khi dừng videtect (16:05) load ~1,8 mà CPU vẫn TB 75 °C (16:10–16:15, 21 mẫu, max 91, min 47 –
  nhảy rất nhanh 47↔91 trong 15 s). Kiểm quạt CPU/bụi/keo tản nhiệt, cảm biến (`sensors`, BIOS fan curve).

## C-6 lần 1 – 05/12/2026 (người dùng ở ngoài, qua SSH Tailscale)
- 16:19 bước 1 (runner home dừng êm, status idle). 16:21:50–16:22:14 bước 2 handback trên .178: exit 0, lease 178 epoch 2.
- 16:22:54–16:31 web .178 TREO hai đợt (16:23:11–16:25:07, 16:26:03–16:30:34): healthz dồn hàng rồi trả cùng lúc = vòng
  xử lý uvicorn bị chặn. Nghi: youtube.prewarm làm nóng 59 kênh x 3 tab yt-dlp cùng lúc (khởi động lạnh) giành GIL, trùng
  quét nhanh + ảnh tập (521 s). VIP về home lúc web hỏng (chk_web), sang lại .178 khi web khoẻ. Bằng chứng ~/hang-web178-*/.
  Bản vá (src 179f1b8, CHƯA cài): HGVM_YT_PREWARM_DELAY=240 s, HGVM_YT_PREWARM_PARALLEL=2.
- 16:34 handback ngược trên home: exit 1 ở bước 3 – data-sync rsync mã 23 (chgrp file root:root
  data/import/crontab-root.bak-20261122-235341 trên home); script tự quay lại, lease vẫn 178. Người dùng quyết: GIỮ .178
  làm đầu não, runner home TẮT. Sửa: data-sync.sh --no-owner --no-group (b228a4c).
- BÀI HỌC: đường quay lại (handback ngược) phải thử được TRƯỚC bước 2 ở lần C-6 sau: precheck home nay kiểm data-sync.sh có
  --no-owner --no-group + liệt kê file trong mục đồng bộ không thuộc vuminh; khi .178 là đầu não chạy thêm trên home
  `DRY=1 ~/hgvm-ha/data-sync.sh` (chỉ liệt kê) phải exit 0.
- [ ] (dồn lại) home data/hgvm.db-wal (176 MB) + hgvm.db-shm sót từ 16:21:54 cạnh symlink hgvm.db: vô hại khi là symlink,
  NGUY HIỂM nếu chép DB thật vào tên hgvm.db -> chuyển chỗ khi người dùng ở nhà hoặc khi container web home tạo lại.

## Sau C-6 lần 1 – kết quả thử ở nhà (05/12/2026 18:00–18:15)
C-6 ĐẠT VỀ CHỨC NĂNG: web .178 (trình duyệt trong nhà, Quản trị), app ĐT qua NetBird 4G, TV LAN; IP thật ghi đúng trong DB
(plays/sessions: ĐT 10.77.205.102, TV 192.168.40.80, PC 192.168.88.70). hgvm-fwd thêm ~1 ms, phát dần (không gom).
- TV THẬT là **192.168.40.80** (XGIMI ELFIN, dải IoT 192.168.40.0/24), không phải .190 – sửa mọi chỗ ghi .190.
Còn thiếu (chưa sửa, chờ duyệt):
- [ ] POSTER: 10 phim thêm 14:18–16:19 (lúc home còn đầu não) + ảnh tập của 5 bộ – ảnh chỉ ở home cache/images
  (home 21.858 thư mục, .178 20.400; .178 chỉ chép 1 lần ngày 04/12). Không có cơ chế tự tạo lại (path_for chỉ 404;
  scanner bỏ qua khi marker local: không đổi) – ghi chú "tự tạo lại" trong data-export.sh SAI. Phim nhập sau 16:22 thì
  đầu não .178 tự lưu ảnh (đã thấy m_H48iFbcx8N). Cần: kéo bù 1 lần + đưa cache/images vào data-sync (cả hai chiều).
- [ ] HIỆU NĂNG TRANSCODE: app giải mã bằng CPU rồi hwupload, chỉ mã hoá VAAPI. Thử VP9 1080p: giải mã CPU 2,3 s tới đoạn
  đầu, 13 s CPU/30 s video; giải mã VAAPI 1,0–1,3 s, ~1 s CPU. Đề xuất -hwaccel vaapi (trừ HDR tone-map/AV1) – chưa vá.
- [ ] App ĐT: "Tiết kiệm dữ liệu 4G" (mặc định BẬT) gửi maxh=720 khi 4G -> karaoke 1080p bị transcode thay vì remux.
- [x] Log uvicorn chỉ thấy IP proxy: QUYẾT 05/12 – KHÔNG bật --proxy-headers; ghi IP thật vào log app = ưu tiên thấp.
- [ ] Web .178 chậm 1–2 s mỗi ~60 s (scheduler) – bản vá prewarm src 179f1b8 chưa cài.

### Sau thử ở nhà – việc đã làm/chuẩn bị (05/12/2026 tối)
- Poster: ĐÃ kéo bù 1 lần (rsync --ignore-existing, không --delete) home -> .178 ~/hgvm-data/cache/images: 1.558 thư mục,
  10.162 file, 534 MB; .178 nay 22.009 thư mục; 15/15 ảnh từng 404 có lại. Đồng bộ định kỳ: nhánh img-sync (5109fb9,
  43 test, CHƯA cài – cron .178 chạy thẳng file kho nên KHÔNG gộp vào main trước khi duyệt).
- Gói stream (src 19d8e2f, gồm prewarm 179f1b8): giải mã VAAPI + đường lùi CPU, phát gốc khi bitrate ≤ 3000 kb/s.
  Image thử hgvm-movie:178-hw / hgvm-tv:178-hw – CHƯA triển khai. Đo: VP9 1080p 1,9 -> 1,2 s, VP9 720p 1,85 -> 0,9 s,
  HEVC10 2,1 -> 1,0 s, karaoke ĐT 4G transcode -> remux 0,14 s; AV1 giữ CPU; đường lùi thật (ép AV1) chạy lại CPU +3,3 s.

### Đo 4G/Wi‑Fi 18:42–18:47 và quyết định 05/12/2026 ~20:40
- .190 = điện thoại S25 Ultra trên Wi‑Fi (không phải TV; TV = 192.168.40.80). Điện thoại 4G đi NetBird **Relayed** (relay trên home),
  đường hầm dựng khi mở app (không nằm trên đường bấm phát).
- VP9 7–9 s: (a) giải mã CPU + tua trong file 6,6 h; (b) app lấy vị trí xem tiếp lúc nạp màn hình, không gửi `start` -> máy chủ
  cắt từ đoạn khác đoạn app xin -> chạy lại ffmpeg (+2,8–3 s, 4/6 lượt). Karaoke 4G chậm hơn Wi‑Fi ~2 s = tải đoạn đầu 3,2 MB.
- QUYẾT: (1) triển khai gói stream (VAAPI + lùi CPU, giữ bản gốc < 3000 kb/s, prewarm 179f1b8) tối 05/12; (2) sửa A (app gửi
  `start`, lấy vị trí mới lúc bấm) – CHỈ chuẩn bị APK, chưa phát hành; (3) B (đoạn remux đầu ngắn) và C (gzip m3u8) – đợt sau;
  (4) đồng bộ ảnh định kỳ – chưa duyệt.
- Ưu tiên THẤP (ghi lại, chưa làm):
  - hgvm-tv: bấm dừng khi app còn xin đoạn -> `FileNotFoundError .../eN/out.mp4` (500 + traceback trong log). Vô hại với người
    xem; nên trả 410/404 lặng lẽ khi phiên đã dừng.
  - `--proxy-headers`: KHÔNG bật; ghi IP thật vào log app (IP đã đúng trong DB plays/audit).

## ⚠ QUY TẮC tạo lại container web/tv trên .178 (bài học 05/12/2026 20:44)
- Triển khai gói stream lúc 20:44 bằng `docker compose up -d hgvm-movie` TRỰC TIẾP -> web lên **HGVM_STANDBY=1** (mặc định
  của compose .178) dù .178 là đầu não: khoá quản trị, không scheduler, worker API 503 (runner home mất việc). Người xem
  và hgvm-tv không ảnh hưởng, VIP không nhảy (healthz vẫn 200). Sửa: `bash /usr/local/lib/hgvm-role/role-web.sh brain`.
- **Web .178: CHỈ** `bash /usr/local/lib/hgvm-role/role-web.sh <vai trò hiện tại>` (brain nếu `/run/hgvm-role/state.json`
  role=brain, ngược lại secondary). role-web.sh đặt HGVM_STANDBY/HGVM_SCHEDULER rồi `compose up -d --no-build`.
  KHÔNG gọi `docker compose up` trực tiếp. **TV .178: CHỈ** `bash ~/hgvm-yt/deploy/hgvm-178/tv-run.sh` (đúng lệnh hook brain).
- Ngược chiều ở HOME: compose home mặc định HGVM_STANDBY=0 -> gọi compose up trực tiếp khi home là SECONDARY sẽ ra web
  GHI ĐƯỢC + scheduler + Telegram (hai đầu não ghi). Trên home cũng chỉ dùng role-web.sh <vai trò>.
- KIỂM SAU MỌI LẦN TẠO LẠI CONTAINER WEB (bắt buộc, cả hai máy):
  `docker exec hgvm-movie sh -c 'env | grep -E "^HGVM_(STANDBY|SCHEDULER)="'` phải khớp vai trò
  (brain: STANDBY=0 SCHEDULER=1; secondary: STANDBY=1 SCHEDULER=0) + `docker inspect -f '{{.Image}}' hgvm-movie` đúng image.

### Gói stream (src 19d8e2f) – lệnh ĐÚNG (.178, vuminh, mỗi dòng một lệnh)
Triển khai:
1. `python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json maint on 15m`
2. `docker tag hgvm-movie:178 hgvm-movie:178-pre-hw` ; `docker tag hgvm-tv:178 hgvm-tv:178-pre-hw` (đã làm 20:44: pre-hw = 8ced2c90 / 82ddb5fb)
3. `docker tag hgvm-movie:178-hw hgvm-movie:178` ; `docker tag hgvm-tv:178-hw hgvm-tv:178`
4. `bash /usr/local/lib/hgvm-role/role-web.sh brain`   (in `web: brain (HGVM_STANDBY=0) health=healthy`)
5. `bash ~/hgvm-yt/deploy/hgvm-178/tv-run.sh`         (in `health=healthy`)
6. Kiểm STANDBY/SCHEDULER/image như trên, theo dõi 15 phút, rồi `... maint off`.
Lùi:
1. `... maint on 15m`
2. `docker tag hgvm-movie:178-pre-hw hgvm-movie:178` ; `docker tag hgvm-tv:178-pre-hw hgvm-tv:178`
3. `bash /usr/local/lib/hgvm-role/role-web.sh brain`
4. `bash ~/hgvm-yt/deploy/hgvm-178/tv-run.sh`
5. Kiểm STANDBY/SCHEDULER/image, rồi `... maint off`.
Tắt nhanh từng tính năng (vẫn image mới): HGVM_VAAPI_HWDEC=0 / HGVM_SAVER_REMUX_KBPS=0 – cần tạo lại container (qua role-web.sh / tv-run.sh).

### Đối chiếu các chỗ còn gọi compose up trực tiếp (05/12/2026)
- docs/gd-c-plan.md C-2 "Quay lại" (dòng 67, 78): LỊCH SỬ, đúng lúc đó (.178 secondary, có `HGVM_STANDBY=1` tường minh).
  NAY KHÔNG DÙNG – .178 là brain; lùi image web theo mục trên (role-web.sh).
- docs/c6-runbook.md P-1 (D-3): lịch sử, làm khi .178 secondary.
- deploy/home/deploy-code-home.sh:31 và rollback-code-home.sh:11 (H-3 trên home): gọi `docker compose up -d hgvm-movie`
  trực tiếp, compose home mặc định STANDBY=0 -> NAY home là SECONDARY: chạy lại 2 script này sẽ ra web home ghi được.
  KHÔNG DÙNG cho tới khi sửa thành role-web.sh <vai trò> (chờ duyệt – việc trên home).
- deploy/h1-home/{apply,rollback}-h1.sh (Caddy), c3-home.sh (hgvm-gate): compose up dịch vụ KHÁC web, không có cờ STANDBY – không ảnh hưởng.
- deploy/role/role-web.sh: chỗ hợp lệ duy nhất (sha 795595df… = bản cài /usr/local/lib/hgvm-role).

## Gói stream ĐÃ TRIỂN KHAI 05/12/2026 (20:44 tạo lại, 20:47:59 web đúng vai trò brain)
- Image: hgvm-movie:178 = bf89729e0e32, hgvm-tv:178 = 79c4d49c9238 (src 19d8e2f: VAAPI giải mã + lùi CPU, giữ bản gốc
  < 3000 kb/s, prewarm 179f1b8). Image cũ: hgvm-movie:178-pre-hw 8ced2c90e309, hgvm-tv:178-pre-hw 82ddb5fbdadc.
- Sự cố: lệnh triển khai Claude đưa gọi `docker compose up` trực tiếp -> web STANDBY=1 trên đầu não (20:44–20:47, worker
  API 503). Sửa: `role-web.sh brain` (20:47:59). Quy tắc mới ở mục "QUY TẮC tạo lại container web/tv".
- Theo dõi 15 phút (56 mẫu, 20:49–21:03): 0 SAI; healthz chậm nhất 0,2 s; worker API 401; runner home ≤ 3 s; prewarm
  bắt đầu +257 s, 2 kênh/phút. VP9 S01E05 máy thật 20:55 (-hwaccel vaapi): đoạn đầu 2,0 s (trước 2,8–3,1), đoạn 2 2,36 s
  (trước 3,6–4,3), nhịp 0,35–0,45 s/đoạn (trước 0,6–0,7). HDR tone-map/AV1 vẫn CPU; karaoke remux (cả ĐT tiết kiệm 4G).
- maint off ~21:10 (người dùng). Phát hiện: 2 kênh "Topic" không có tab videos -> prewarm thử lại MỖI PHÚT (6 lượt YouTube/
  phút, chiếm cả 2 chỗ) – đề xuất hoãn kênh lỗi 6 h (chờ duyệt).
- DB: bản chụp đầu tiên lên NAS 21:09 `.hgvm-backup/db-snapshots/hgvm-20261205-210904-vuminh-youtube.db.gz` (76 MB,
  scripts/db-snapshot.sh). Sao lưu ĐỊNH KỲ: chưa cài (phải xong trước C-7).
- Nhiệt home: 71–85 °C trước đây là lúc runner nhập phim (1 nhân nóng), không phải tản nhiệt kém -> ưu tiên thấp.
- Log docker .178 < 1 MB; giới hạn log Caddy làm cùng lần sửa compose sau.

## Sửa A – APK ĐÃ PHÁT HÀNH trên .178 (05/12/2026)
- Điện thoại 0.9.20 / versionCode 35 (sha b918d8b8…c89) lúc 21:59:54; TV 1.8.4 / versionCode 45 (sha 25d30138…9c7) lúc 22:14:14.
  Thư mục phục vụ: .178 ~/hgvm-data/tv-app/ (hgvm-tv /data/tv-app). data-sync home kéo tv-app về
  /opt/docker-stack/HGVM/Movie/data/tv-app/ mỗi 5 phút (không xoá). Đã thử: OPPO (Wi‑Fi, adb), TV XGIMI (adb), S25 (4G, tự cập nhật).
- Bản cũ giữ ở .178 ~/hgvm-ha/: hgvm-phone-0.9.19.apk (5b36a5d7…), phone-0.9.19.json, hgvm-tv-1.8.3.apk (0b22be7a…),
  app-1.8.3.json (da8a0765…). Bản mới: ~/hgvm-ha/hgvm-phone-0.9.20.apk, hgvm-tv-1.8.4.apk.
- LÙI (.178, mỗi dòng một lệnh) – chỉ NGỪNG mời cập nhật; máy đã lên bản mới giữ nguyên:
  `cd ~/hgvm-data/tv-app`
  TV: `cp -p ~/hgvm-ha/hgvm-tv-1.8.3.apk hgvm-tv.apk.tmp` -> `mv hgvm-tv.apk.tmp hgvm-tv.apk` -> `cp -p ~/hgvm-ha/app-1.8.3.json app.json`
  ĐT: `cp -p ~/hgvm-ha/hgvm-phone-0.9.19.apk hgvm-phone.apk.tmp` -> `mv hgvm-phone.apk.tmp hgvm-phone.apk` -> `cp -p ~/hgvm-ha/phone-0.9.19.json phone.json`
  Kiểm: `curl -s http://127.0.0.1:8092/tv/app` (44/1.8.3), `curl -s http://127.0.0.1:8092/phone/app` (34/0.9.19). Home tự kéo bản cũ ở lượt data-sync sau.
- Đưa MỘT thiết bị về bản cũ: versionCode cũ thấp hơn -> phải GỠ rồi cài lại (MẤT đăng nhập):
  `adb -s <thiết bị> uninstall vn.hgvm.tv` + `adb -s <thiết bị> install ~/hgvm-ha/hgvm-tv-1.8.3.apk` (ĐT: vn.hgvm.phone / hgvm-phone-0.9.19.apk).

## App ĐT 0.9.22 (37) – ĐÃ PHÁT HÀNH trên .178 06/12/2026 11:24 (Y1–Y2: Trang chủ/Kênh/Thư viện, chữ to)
- Mã: src nhánh `app-y2` aebbdb3 (từ app-m1 86d664b). Build home `~/hgvm-ha/apk-y2/build-20261206-105718/out/` (cert trùng bản
  phát hành). Thử OPPO (adb) đạt mọi điểm kiểm, kết nối .244, IP thật 192.168.88.183 trong log. Người dùng duyệt phát hành.
- APK sha e4c833167df419c733df4fd7d646e3555ac287d370b6725583805e9ca8a37731, 37.643.720 byte; bản mới ~/hgvm-ha/hgvm-phone-0.9.22.apk.
  hgvm-phone.apk thay 11:24:05 (.tmp -> mv), phone.json (37 / 0.9.22, sha/size do hgvm-tv tự điền) ngay sau;
  `curl http://127.0.0.1:8092/phone/app` = 37, sha e4c83316…. app.json / hgvm-tv.apk KHÔNG đổi (TV 45).
- Bản cũ giữ ở .178 ~/hgvm-ha/: hgvm-phone-0.9.20.apk (b918d8b8…c89), phone-0.9.20.json (cp -p).
- LÙI (.178, mỗi dòng một lệnh) – chỉ NGỪNG mời cập nhật; máy đã lên 0.9.22 giữ nguyên:
  `cd ~/hgvm-data/tv-app`
  `cp -p ~/hgvm-ha/hgvm-phone-0.9.20.apk hgvm-phone.apk.tmp` -> `mv hgvm-phone.apk.tmp hgvm-phone.apk`
  `cp -p ~/hgvm-ha/phone-0.9.20.json phone.json.tmp` -> `mv phone.json.tmp phone.json`
  Kiểm: `curl -s http://127.0.0.1:8092/phone/app` (35 / 0.9.20, sha b918d8b8…). Home tự kéo bản cũ ở lượt data-sync sau.
- Đưa MỘT máy về 0.9.20: versionCode thấp hơn -> GỠ rồi cài lại (MẤT đăng nhập):
  `adb -s <máy> uninstall vn.hgvm.phone` + `adb -s <máy> install ~/hgvm-ha/hgvm-phone-0.9.20.apk`.
- Việc sau (người dùng 06/12): Y3 (trang xem) + Y5 (chế độ đơn giản) CHỈ sau phản hồi của người nhà (được viết mã trên nhánh con,
  chưa build). Gói máy chủ sau: thay câu lỗi gốc yt-dlp bằng câu tiếng Việt chung trước khi trả về app.

## App TV 1.9.2 (48) – ĐÃ PHÁT HÀNH trên .178 06/12/2026 14:56 (giao diện Video mới, Xem sau / Đã xem, giữ OK)
- Mã: src nhánh `tv-190` f9c3341 (1.9.0 2299937 -> 1.9.1 1952608/509f525 -> 1.9.2). Build home
  `~/hgvm-ha/apk-tv192/build-20261206-143233/out/` (cert 30f3ed7ca6d552bf trùng). 1.9.0 và 1.9.1 CHƯA TỪNG phát hành.
- Thử trên XGIMI (192.168.40.80, adb + điều khiển thật, phiên .242): B1, B8, B6, B11, C1, C2, C4, C5 đạt; người dùng duyệt.
  XGIMI đã cài 1.9.2 qua adb (không cần cập nhật lại).
- APK sha 39900a24fe4b780523c7256497c2aae216af082ce155e12229f736b8c8fc846e, 36.076.058 byte; bản mới ~/hgvm-ha/hgvm-tv-1.9.2.apk.
  hgvm-tv.apk thay 14:56 (.tmp -> mv), app.json (48 / 1.9.2, sha, size) qua .tmp -> mv ngay sau;
  `curl http://127.0.0.1:8092/tv/app` = 48, sha 39900a24…. phone.json / hgvm-phone.apk KHÔNG đổi (ĐT 37).
- Bản cũ giữ ở .178 ~/hgvm-ha/: hgvm-tv-1.8.4.apk (25d30138…9c7, có sẵn từ 05/12 22:14 – sha trùng bản đang phát hành nên không
  chép đè), app-1.8.4.json (cp -p 14:56).
- LÙI (.178, mỗi dòng một lệnh) – chỉ NGỪNG mời cập nhật; TV đã lên 1.9.2 giữ nguyên:
  `cd ~/hgvm-data/tv-app`
  `cp -p ~/hgvm-ha/hgvm-tv-1.8.4.apk hgvm-tv.apk.tmp` -> `mv hgvm-tv.apk.tmp hgvm-tv.apk`
  `cp -p ~/hgvm-ha/app-1.8.4.json app.json.tmp` -> `mv app.json.tmp app.json`
  Kiểm: `curl -s http://127.0.0.1:8092/tv/app` (45 / 1.8.4, sha 25d30138…). Home tự kéo bản cũ ở lượt data-sync sau.
- Đưa MỘT TV về 1.8.4: versionCode thấp hơn -> GỠ rồi cài lại (MẤT ghép đôi/đăng nhập, phải ghép lại bằng mã QR):
  `adb -s 192.168.40.80:5555 uninstall vn.hgvm.tv` + `adb -s 192.168.40.80:5555 install ~/hgvm-ha/hgvm-tv-1.8.4.apk`
  (chạy ở máy có adb tới dải IoT, vd. .242; chép APK sang trước). `install -r -d` có thể bị Android từ chối với bản phát hành.
- Thử sau: C4 (giữ OK ≥ 3 s; cổng phím tự mở sau 15 s – chấp nhận).
- 1.9.3 (ghi, chưa build): (a) thanh trên mục Phim lệch trái (chữ H của "HGVM" bị cắt) sau khi bấm "Video" rồi quay lại;
  (b) mục Xem sau trống: thanh trái mở rộng che nửa đầu câu hướng dẫn.
- Gói máy chủ sau: tối ưu /api/home (hero_items dùng LIKE, p50 ~0,66 s); sửa test phụ thuộc giờ
  test_subtr::test_translate_rotate_pause_resume (lỗi trong 1 giờ trước nửa đêm Los Angeles ≈ 15:00 VN, cả mã cũ).

## C-9 ngày thử TẮT home – app ĐT/TV/Windows KHÔNG được kiểm (ghi 05/12/2026)
- App ĐT ghi cứng `Conn.HOME = http://192.168.88.243:8092` (Net.kt); app TV mặc định `SERVER_URL` .243:8092 (đổi được trong
  Cài đặt TV); app Windows tải/kết nối qua .243:8092 + NetBird. .243 = home -> home tắt thì:
  - ĐT ở nhà: thăm dò .243/healthz hỏng -> app coi là "ở ngoài" -> dựng đường hầm NetBird -> NetBird server + hgvm-gate
    ở home -> HỎNG. ĐT ở ngoài (4G): HỎNG (NetBird ở home).
  - TV (IoT 192.168.40.x) -> .243:8092 HỎNG. (.244:8092 trả lời từ LAN 192.168.88.x – thử 05/12 22:15 từ .178 và home,
    200; từ dải IoT CHƯA thử, cần luật router 192.168.40.0/24 -> .244:8092 – việc của người dùng, checklist GĐ D.)
- => Ngày thử C-9 chỉ kiểm WEB (trình duyệt LAN qua phim.* -> .244) + YouTube/tải/Telegram. Phần app làm ở GĐ D
  (đổi địa chỉ app sang danh sách có dự phòng .244 -> .243 + chuyển NetBird/gate sang .178).

## M1 – app ĐT 0.9.21 (36): build thử, CHƯA cài/phát hành (05/12/2026)
- Mã: src nhánh `app-m1` 06c4211 (mục Phim/YouTube nhớ lựa chọn; HOMES=[.244, .243]; token chỉ .244/.243/LOCAL). Gói:
  kho hạ tầng nhánh `app-m1` cbdafaf – `bash ~/hgvm-yt/deploy/home/apk/make-apk-m1.sh` (.178) -> ~/hgvm-ha/apk-m1.tgz ->
  home `~/hgvm-ha/apk-m1/apk-build-only.sh phone` (không ghi data/tv-app, phone.json, app.json).
- LÙI build (home): `rm -rf ~/hgvm-ha/apk-m1 ~/hgvm-ha/apk-m1.tgz` – không ảnh hưởng gì đang chạy.
- LÙI máy đã cài thử (OPPO): 0.9.21 -> 0.9.20 có versionCode thấp hơn -> PHẢI GỠ rồi cài lại (MẤT đăng nhập):
  `adb -s <OPPO> uninstall vn.hgvm.phone` + `adb -s <OPPO> install <đường dẫn>/hgvm-phone-0.9.20.apk`
  (.178 ~/hgvm-ha/hgvm-phone-0.9.20.apk; home ~/hgvm-ha/apk-a/build-20261205-211853/out/hgvm-phone-0.9.20.apk). Đăng nhập lại.
- ⚠ Kho hạ tầng ~/hgvm-yt đang ở nhánh `app-m1` (chỉ khác master 2 script apk; tệp cron giống hệt). Xong M1 -> gộp vào master
  hoặc `git checkout master` (hỏi trước).
- LỖI M1 lần 1 (05/12 ~22:45, build 20261205-223149, sha b0ff7a60…): OPPO luôn chọn .243 – network_security_config.xml
  app ĐT chỉ cho HTTP tới 127.0.0.1 và .243 -> Android chặn yêu cầu tới .244 trong app (không ra mạng, không log),
  pickHome coi là "không trả lời". Mạng không lỗi (Chrome OPPO mở .244:8092/healthz = ok). Test M1 khi đó chỉ kiểm mã Kotlin.
  Sửa: src 85854f3 (thêm 192.168.88.244, giữ mặc định cấm). Bản build lỗi: XOÁ sau khi build mới đạt
  (`rm -rf ~/hgvm-ha/apk-m1/build-20261205-223149` trên home); OPPO đang cài bản đó -> cài đè bản mới (cùng 0.9.21/36: `adb install -r`).
- Bổ sung M1 (05/12, yêu cầu người dùng): chọn Phim thì chỉ hiện phim (bỏ hàng/thẻ YouTube: trang chủ, hero, Xem tiếp, Tìm kiếm,
  Danh sách, Xem tất cả – lọc ở app, máy chủ không đổi), chọn YouTube thì chỉ hiện YouTube (src 081754c).
- ⚠ QUY TẮC: mọi địa chỉ máy chủ MỚI trong app (điện thoại VÀ TV) phải có test kiểm network_security_config.xml cho phép
  HTTP tới đúng địa chỉ đó (và không mở thêm) – như tests/test_app_m1.py::test_cleartext_allows_every_home. App TV hiện cho
  phép HTTP mọi nơi (base-config true): M2 thu hẹp + thêm test. Việc M2 (TV): token so tiền tố chuỗi, địa chỉ mặc định .243.

## Gói ổn định (05/12/2026 đêm) – web .178 đứng -> chk_web lỗi -> VIP chuyển máy. CHƯA TRIỂN KHAI
Nguyên nhân (đo trên bản sao DB /srv/yt/tmp/ondinh, container tạm, NAS ro):
- Web = 1 tiến trình uvicorn; handler async gọi db.x() TRÊN vòng sự kiện, busy_timeout 30 s -> khi luồng nền giữ khoá ghi,
  MỌI request (kể cả /healthz) đứng. /healthz tự nó không đụng DB.
- (a) chỉ mục cloud (12 giờ/lần, 11:08/23:08): 1 giao dịch DELETE cả nguồn + INSERT lại; cloud_names thiếu chỉ mục item_id ->
  CASCADE quét cả bảng: TV1K giữ khoá 13,5 s, LTTA_Meback ~60 s -> 23:10:38 "database is locked" (quét + worker API 500).
- (b) quét nhanh TOÀN thư viện sau MỖI phim nhập xong (importer._watch): substr(rel_path,…) không dùng chỉ mục ->
  514 s/lượt, các lượt nối nhau (22:33→23:10) = 1 luồng 100% CPU liên tục.
- 19:27–19:36 (VIP sang home 19:31:45–19:36:51): log web mất; cùng loại (runner nhập liên tục). 16:22–16:32: prewarm (đã vá).
Mã: src nhánh `on-dinh` 8f1e9f8 (từ master fc07aa3; phần máy chủ = 19d8e2f đang chạy):
(b) truy vấn khoảng (walk 514 s -> 14,8 s); (a) chỉ mục cloud_names_item (migration 26) + so khác biệt lô 200, nghỉ 0,05 s
(luồng ghi khác chờ tối đa 46 ms, 0 locked); (c) worker last_seen ghi ≤ 1 lần/30 s; (d) app/loopwatch.py: vòng đứng ≥ 1 s ->
WARNING "vòng sự kiện đứng" + ngăn xếp; /healthz (LAN) có lag_ms/max_lag_ms/stalls. tests/test_stability.py 12 (có repro);
toàn bộ 366 đạt, 5 lỗi có sẵn. (e) nới chk_web: KHÔNG trong gói này (phân tích + duyệt riêng). Không cài py-spy.
TV (hgvm-tv) không dùng mã đã sửa -> KHÔNG build lại/không tạo lại TV trong gói này.
Rủi ro: migration 26 thêm chỉ mục (IF NOT EXISTS, 0,02 s); image cũ vẫn chạy với DB user_version 26 (SCHEMA[26:] rỗng) ->
lùi KHÔNG cần đụng DB. home (secondary, mã cũ) nhận DB v26 qua db-sync: không ảnh hưởng.

### Lịch đề xuất sáng 06/12 (sau kiểm sao lưu 04:17, TRƯỚC 11:08) – .178, vuminh, chờ duyệt TỪNG bước
0. Build (không đụng container đang chạy): `git -C ~/hgvm-yt/src checkout on-dinh` ;
   `docker build -q -t hgvm-movie:178-od --label hgvm.src=8f1e9f8 ~/hgvm-yt/src` (Claude kiểm label + test trong image).
1. `python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json maint on 15m`
2. `docker tag hgvm-movie:178 hgvm-movie:178-pre-od`   (= bf89729e0e32)
3. `docker tag hgvm-movie:178-od hgvm-movie:178`
4. `bash /usr/local/lib/hgvm-role/role-web.sh brain`   (in `web: brain (HGVM_STANDBY=0) health=healthy`)
5. Kiểm: STANDBY=0 SCHEDULER=1, image = 178-od, `sqlite3 -readonly ~/hgvm-data/hgvm.db 'pragma user_version'` = 26,
   healthz LAN có lag_ms. Theo dõi 15 phút (healthz mỗi 2 s, log "vòng sự kiện đứng"), rồi `... maint off`.
**Chỉnh 06/12 (người dùng duyệt 07:1x):** Bước 1 dùng `maint on 10m` (không 15m); KHÔNG giữ bảo trì suốt lúc theo dõi:
   sau Bước 4 kiểm nhanh (env STANDBY/SCHEDULER, image a69e0596…, user_version 26, healthz có lag_ms) -> `maint off` ngay,
   rồi theo dõi 15 phút với chk_web chạy thật. Bắt đầu chỉ khi lượt quét trước đã done và chưa có lượt mới.
   Bước 0 XONG 06/12 07:0x: image hgvm-movie:178-od = sha256:a69e0596ede1dad6d31ffa6c7d730d9f211ceb7d13125a0a4592825753b64720,
   label hgvm.src=8f1e9f8; test trong image: 366 đạt + 5 lỗi cũ (test_stability 12/12).
   Kiểm sáng 06/12: sao lưu 04:17 daily+weekly+thử khôi phục ok (22278 titles); đêm 23:14→07:00 chk_web failed 1 lần
   (04:40:34, 6 s, trong lượt quét 6742 dài 626 s), không Entering BACKUP, không database is locked.
6. (tuỳ chọn, duyệt riêng) chạy "làm mới chỉ mục cloud" trong Quản trị lúc đang theo dõi thay vì chờ 11:08.
Lùi: `... maint on 15m` ; `docker tag hgvm-movie:178-pre-od hgvm-movie:178` ; `bash /usr/local/lib/hgvm-role/role-web.sh brain` ;
kiểm STANDBY/SCHEDULER/image ; `... maint off`. Chỉ mục cloud_names_item giữ lại (vô hại).

### Gói ổn định 1 – ĐÃ TRIỂN KHAI 06/12/2026 07:22 (người dùng quyết KHÔNG lùi)
Bước 1–5 theo lịch (maint on 10m 07:15:52 -> tag 178-pre-od = bf89729e0e32 -> tag 178 = a69e0596… -> role-web.sh brain
"health=healthy" -> kiểm nhanh -> maint off ~07:23). Theo dõi 15 phút chk_web thật (07:23:44–07:38:44): chk_web failed 0,
Entering 0, VIP ở .178, database is locked 0, ERROR 0, healthz qua VIP 425 mẫu luôn 200, p50 48 ms, **p99 1,37 s, max 4,78 s**.
Quét nhanh 6748: 14 s (trước 520–630 s). Loopwatch: 11 lần đứng – 1 lần 4,1 s lúc khởi động (viet.ingest_detect) và ~1 lần/phút
1,1–1,7 s (youtube.tick -> _api_state đọc 1.535 việc yt.fetch), 07:27 4,5 s (cloud.sync_state) = vòng scheduler chạy tác vụ đồng bộ
trên vòng sự kiện (có từ trước, gói 1 không đụng). -> p99 không đạt C-7 -> gói ổn định 2. Đồng hồ C-7 tính lại từ lúc gói 2 xong.

### Gói ổn định 2 (06/12/2026) – src nhánh `on-dinh-2` (từ 8f1e9f8), CHƯA commit/CHƯA triển khai
Mã: app/main.py `minute_tasks()` (16 tác vụ mỗi phút, tuần tự như cũ) chạy bằng `await asyncio.to_thread(minute_tasks)`;
youtube._api_state chỉ đọc việc running/done/failed của yêu cầu approved/downloading/importing (json_extract payload.id);
youtube.tick ghi có điều kiện trạng thái (importing/downloading/error/rejected/ready); tệp JSON tạm riêng mỗi luồng
(youtube._write_json, cloud.export_queue, subnas.export). Test tests/test_stability2.py 9 ca: trên mã CŨ 7 đỏ (repro healthz
1,46 s), mã MỚI 9 xanh; toàn bộ 375 đạt + 5 lỗi cũ. Đo bản sao dữ liệu thật (DB 06/12 07:4x, không mạng, 1 CPU, 6 phút mỗi bản,
healthz mỗi 0,2 s): CŨ max 4,60 s, 3 mẫu ≥ 1 s, 5 lần đứng (tick/_read_json, cloud.sync_state); MỚI max 0,18 s, 0 mẫu ≥ 1 s, 1 lần
đứng 1,5 s TRƯỚC khi phục vụ (lifespan genres.normalize_all – lúc khởi động, maint che).
Bảng tác vụ (an toàn luồng): xem báo cáo 06/12 – chuyển hết 16 tác vụ; GIỮ trên vòng sự kiện: quyết định quét (scanner.start
chỉ tạo luồng, đọc asyncio loop time). Không tác vụ nào dùng asyncio; DB theo luồng (db._local); cờ/khoá chung đã có từ trước.
Rủi ro: (1) tick chạy xen handler quản trị -> đã thêm điều kiện trạng thái; ghi nhiều bước không giao dịch (yt_series/yt_trash)
có thể bị handler đọc giữa chừng vài ms (như luồng quét đã có); (2) JSON tạm cùng tên -> đã tách theo luồng; (3) tắt web lúc
tác vụ đang chạy: luồng chạy nốt (tối đa vài giây, NAS treo thì lâu hơn – stop_grace_period 15 s rồi bị kill, như cũ).
Lùi: như gói 1 (`docker tag hgvm-movie:178-pre-od2 hgvm-movie:178` + role-web.sh brain); không đổi DB (không migration).
Triển khai: chiều 06/12 lúc người dùng ngồi trước máy, Bước 0–5 như gói 1 (image hgvm-movie:178-od2, tag lùi 178-pre-od2 =
a69e0596…, maint on 10m, maint off ngay sau kiểm nhanh, theo dõi 15 phút chk_web thật). Cần duyệt commit trên on-dinh-2 trước Bước 0.
- Nhánh: src ĐANG ở `on-dinh-2` (gói 1 = on-dinh 8f1e9f8, đã chạy trên .178). Sau gói 2: hỏi rồi mới gộp on-dinh-2 + app-m1 vào master.
- 06/12 08:0x người dùng DUYỆT: commit gói 2 = **src 1197fc6** (on-dinh-2); triển khai HÔM NAY, Bước 1 khung 08:45–09:00 sau một
  lượt quét (dự kiến ~08:55, sau lượt ~08:54 – quét nay 14 s), tránh 11:08. **TRIỂN KHAI 06/12 09:06–09:07**: maint on 10m (tới 09:16:17), tag 178-pre-od2 = a69e0596…, tag 178 = 39331b706482
(label hgvm.src=1197fc6, test trong image 375 + 5 lỗi cũ), role-web.sh brain healthy, container start 09:06:52.
**MỐC C-7 MỚI: 06/12/2026 09:07** (C-7 sớm nhất 07/12 09:07). Kiểm nhanh 09:07:35: STANDBY=0 SCHEDULER=1, image 39331b70…,
user_version 26, healthz lag_ms có (max_lag 489 ms, stalls 0 – không còn đứng 4 s lúc khởi động), qua VIP 200 0,05 s, TV không đổi.
maint off ~09:10. Theo dõi 15 phút chk_web thật (09:10:35–09:25:35): healthz qua VIP 435 mẫu luôn 200, p50 48 ms, **p99 68 ms,
max 0,27 s** (gói 1: p99 1,37 s, max 4,78 s); chk_web failed 0, Entering 0, VIP ở .178, database is locked 0, loopwatch đứng 0,
ERROR 0; quét 6752 (09:07:01) 11 s. GÓI 2 ĐẠT – giữ. Runner home: sớm nhất 10:07 (≥ 1 giờ), người dùng quyết.
- **5g (sửa 409 runner) – viết + test, CHƯA commit, CHƯA đưa lên home** (cất trong `git -C ~/hgvm-yt/src stash list`:
  "5g sua 409 runner" – cất để build gói 2 không lẫn tools/ chưa commit; lấy lại: `git stash pop` SAU Bước 0).
  tools/hgvm_worker.py: JobGone (lớp con WorkerError) khi complete/fail/release nhận 409/404; import_runner.tick_api: JobGone -> bỏ
  việc khỏi api_jobs (log stderr), WorkerError khác -> giữ việc đó, đi tiếp việc khác (không thoát cả lượt). tests/test_runner_409.py
  5 ca, WorkerClient THẬT + đầu não giả HTTP (complete lần đầu ghi nhận rồi trả lời chậm -> timeout -> gửi lại 409): mã cũ 5 đỏ,
  mới 5 xanh. Đưa lên home + restart runner: duyệt riêng sau khi gói 2 ổn ≥ 1 giờ.
- **c7-probe.sh** (kho hạ tầng deploy/c7/, CHƯA commit, CHƯA cài cron): `mark "<giờ>"` / `probe [600]` (healthz qua VIP mỗi 2 s
  + đếm chk_web failed/Entering BACKUP từ mốc qua journalctl, database is locked/loopwatch qua docker logs, VIP) -> 1 dòng
  ~/hgvm-ha/c7-healthz.log / `report` (ĐẠT | CHƯA ĐẠT | CHƯA ĐỦ 24 GIỜ | THIẾU LẦN ĐO). tests/test_c7_probe.sh 15/15; chạy thử
  thật 6 s vào thư mục tạm ok. Cron đề xuất (người dùng tự cài, duyệt riêng): `50 */2 * * * ~/hgvm-yt/deploy/c7/c7-probe.sh probe 600 >/dev/null 2>&1`.

### Runner home bật lại 10:12 (5g) -> web đứng lại -> gói ổn định 3 (06/12/2026)
- 5g lên home (runner-bak-20261206-094949.tgz), runner start 10:12:10. Theo dõi 10:14–10:44: yt.fetch 397 -> 515 xong, 0 lỗi 409,
  0 chk_web/Entering/locked, nhiệt home đỉnh 68 °C. NHƯNG 10:37:41 vượt ngưỡng dừng: loopwatch 7 lần/10 phút, healthz p99 1,0 s,
  max 2,31 s – claim 1,4–3,8 s, channel pull 1,0–1,9 s, admin requests_all 2,3 s chạy trên vòng sự kiện, cùng lúc luồng quét giữ CPU:
  runner tải cloud ~2 phút/lượt -> importer._watch quét nhanh CẢ thư viện sau MỖI lượt (16 lượt 10:14–10:50). Người dùng dừng runner
  10:50:59 (giữ dừng tới sau gói 3 + theo dõi ổn).
- Gói 3 = src nhánh `on-dinh-3` **abee60c** (từ 1197fc6): route() nhận hàm thường -> kiểm quyền + handler chạy run_in_threadpool
  (12 API GET trang Quản trị tự làm mới); API worker + kênh: body trên vòng sự kiện, DB/tệp trên luồng phụ (claim vẫn BEGIN IMMEDIATE,
  kết nối riêng mỗi luồng); importer._watch gom lượt nhập tự động (cloud/cron) tối đa 1 lượt quét / 600 s (HGVM_IMPORT_SCAN_GAP),
  người bấm -> quét ngay. tests/test_stability3.py 11 ca (6 luồng/300 việc và 3 worker API/90 việc không trùng; repro claim/pull/
  quản trị): mã cũ 8 đỏ, mới 11 xanh; toàn bộ 386 + 5 lỗi cũ (cả trong image).
- Đo bản sao dữ liệu thật (/srv/yt/tmp/ondinh3, DB 06/12 11:0x, không mạng, 1 CPU, 10 phút, 3 worker giả + "nhập cloud" mỗi 120 s):
  CŨ healthz p99 0,284 s max 1,598 s, 5 mẫu ≥ 1 s, đứng 10 (claim 4, pull 4), 6 lượt quét cả thư viện; MỚI p99 0,101 s max 0,514 s,
  0 mẫu ≥ 1 s, đứng 1 (khởi động, genres), 2 lượt quét; locked 0/0; claim p99 0,925 -> 0,653 s, pull p99 0,580 -> 0,202 s
  (claim max phía worker 2,1 s – chờ trên luồng phụ, không chặn vòng sự kiện). Bản sao đã xoá.
- **TRIỂN KHAI 06/12 11:35–11:36** (người dùng duyệt trước có điều kiện; không bước nào cần sudo): build hgvm-movie:178-od3 =
  2db299aa88ae… (label hgvm.src=abee60c); maint on 10m 11:35:51; tag 178-pre-od3 = 39331b706482 (1197fc6); tag 178 = 2db299aa…;
  role-web.sh brain healthy 11:36:08; kiểm: STANDBY=0 SCHEDULER=1, user_version 26, healthz lag_ms (max 493 ms, stalls 0), VIP 200
  0,057 s, TV không đổi (79c4d49c), /phone/app 37; maint off 11:36:18. **MỐC C-7 MỚI: 06/12/2026 11:36:08** (c7-mark đặt lại;
  đủ 24 giờ 07/12 11:36:08). Số đo c7-healthz.log TRƯỚC mốc (10:50) không tính (report lọc theo mốc). Cron c7-probe giữ nguyên.
- LÙI: `python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json maint on 10m` ;
  `docker tag hgvm-movie:178-pre-od3 hgvm-movie:178` ; `bash /usr/local/lib/hgvm-role/role-web.sh brain` ; kiểm STANDBY/SCHEDULER/image ;
  `... maint off`. Không đổi DB.

## Gói ổn định 4 (06/12/2026) – /api/home + GET danh mục ra luồng phụ
- Nguyên nhân: 12:24:47 vòng sự kiện đứng 1,1 s trong /api/home (catalog.home -> hero_items -> db.q) khi TV gọi /api/home liên tục.
- Mã: src nhánh `on-dinh-4` e8368db (từ abee60c): async -> def (web.route chạy kiểm quyền + hàm ở threadpool) cho catalog
  categories/hot/home/browse/search/title_detail/my_list/history/request_search/requests_list/theatrical_list, explore,
  explore_detail, profiles.list_profiles, youtube.my_requests. tests/test_stability4.py 6 ca; test_stability3 claim nhiều luồng thêm
  sleep(0.001) (hết chập chờn). Toàn bộ trong image 178-od4 lúc 15:01: 392 đạt, 5 lỗi cũ (lượt 14:27 có thêm
  test_subtr::test_translate_rotate_pause_resume – phụ thuộc giờ, cũng lỗi trên abee60c; sửa ở gói máy chủ sau).
- Đo bản sao DB thật (/srv/yt/tmp/ondinh4, không mạng):
  - 1 CPU, 3 khách gọi liên tục: healthz p99 4,634 -> 0,219 s, ≥ 1 s 193 -> 0, đứng 216 -> 1; NHƯNG /api/home p50 1,85 -> 10,2 s,
    tổng lượt 966 -> 600 (luồng tranh 1 CPU; vòng sự kiện không còn bị chặn nên healthz được ưu tiên).
  - 3 CPU, mỗi đường 1 khách cách 1 s (sát thực tế; container thật không giới hạn CPU, 6 nhân): healthz p99 0,675 -> 0,014 s,
    max 2,0 -> 0,183 s, đứng 25 -> 0, locked 0/0; /api/home p50 0,663 -> 0,675 s, p99 1,169 -> 1,645 s, max 2,009 -> 1,857 s;
    /api/titles p50 0,663 -> 0,12 s; /api/search p50 0,662 -> 0,299 s.
- **TRIỂN KHAI 06/12 15:04** (duyệt trước có điều kiện; không sudo; 0 người xem): image hgvm-movie:178-od4 = 093eeeeff24b…
  (label hgvm.src=e8368db); maint on 10m 15:04:31; tag 178-pre-od4 = 2db299aa88ae… (abee60c); tag 178 = 093eeeef…;
  role-web.sh brain healthy 15:04:49; kiểm: STANDBY=0 SCHEDULER=1, healthz LAN + VIP ok (max_lag 497 ms lúc khởi động, stalls 0),
  VIP ở .178, TV không đổi (79c4d49c), /phone/app 37, /tv/app 48; maint off 15:05:01.
  **MỐC C-7 MỚI: 06/12/2026 15:04:49** (~/hgvm-ha/c7-mark = 1796544289, bản cũ c7-mark.bak-od4; đủ 24 giờ 07/12 15:04:49).
- LÙI: `python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json maint on 10m` ;
  `sg docker -c 'docker tag hgvm-movie:178-pre-od4 hgvm-movie:178'` ; `sg docker -c 'bash /usr/local/lib/hgvm-role/role-web.sh brain'` ;
  kiểm STANDBY/SCHEDULER/image ; `... maint off`. Không đổi DB. (role-web.sh cần nhóm docker – chạy trong `sg docker`.)
- Gói máy chủ sau: tối ưu /api/home (hero_items dùng LIKE, p50 ~0,66 s – nay chỉ chậm chính nó, không chặn vòng sự kiện).

### Điều kiện C-7 (người dùng chấp nhận 05/12/2026) – đồng hồ tính từ lúc gói ổn định chạy (bước 4)
**Mốc đồng hồ C-7: Bước 4 xong lúc 07:22 06/12/2026** (container hgvm-movie start 07:21:43, image a69e0596…, healthy;
STANDBY=0 SCHEDULER=1, user_version 26, cloud_names_item có, TV không đổi). C-7 sớm nhất: 07:22 07/12/2026.
Loopwatch bắt ngay 1 lần đứng 4,1 s lúc khởi động (07:21:53): scheduler gọi viet.ingest_detect() đồng bộ trên vòng sự kiện
(đọc lại cả vi-detect/results.jsonl, UPDATE từng dòng) – chỉ khi khởi động/khi file đổi (videtect đang dừng). Việc để sau:
chuyển các tác vụ scheduler đồng bộ sang luồng (asyncio.to_thread) – duyệt riêng.
24 giờ LIÊN TỤC: không `VRRP_Script(chk_web) failed` (.178), không "Entering BACKUP" (.178), không "database is locked"
(log web), healthz p99 < 1 s (đo 10 phút mỗi 2 giờ); cộng các điều kiện cũ (lease, sao lưu NAS, runner, nhiệt, nhật ký).
**06/12: đồng hồ C-7 tính lại từ lúc gói ổn định 2 triển khai xong (Bước 4); mốc 07:22 bỏ.** Runner nhập home giữ dừng tới khi gói 2 chạy ổn ≥ 1 giờ (người dùng quyết).
Runner nhập trên home: người dùng DỪNG trong lúc chờ gói (hàng đợi giữ nguyên) -> bật lại sau khi gói chạy ổn ≥ 1 giờ
(để đồng hồ C-7 có cả tải thật).

### App 0.9.21 (cập nhật 05/12 đêm)
src app-m1 86d664b: + hàng "Xem tiếp" ở mục Video (thẻ video của hàng continue /api/home), Y0: mục YouTube hiển thị "Video",
bỏ YtLogo và chữ "YouTube" trong giao diện. Gói ~/hgvm-ha/apk-m1.tgz sha 3d935c62…, base.sha khớp cây home (8 tệp, kiểm
chỉ đọc). Vẫn 0.9.21/36. CHƯA build/cài/phát hành.
- Nhánh kho src (05/12 đêm): `~/hgvm-yt/src` ĐANG ở `on-dinh` (cho Bước 0 build gói ổn định). Mã app 0.9.21 ở nhánh `app-m1`
  (86d664b). SAU khi gói ổn định triển khai xong + ổn: hỏi người dùng rồi mới gộp `on-dinh` và `app-m1` vào master
  (hoặc `git -C ~/hgvm-yt/src checkout master`). Kho hạ tầng `~/hgvm-yt` đang ở nhánh `app-m1` (master dd01abf) – gộp/chuyển cũng hỏi trước.
- Runner nhập trên home: người dùng ĐÃ DỪNG (05/12 đêm), giữ dừng tới khi gói ổn định chạy ổn ≥ 1 giờ; người dùng quyết bật lại.

### Runner home bật lại 17:02 -> dừng 18:36 do nhiệt (06/12/2026)
- 17:02:18 người dùng bật runner (duyệt kèm điều kiện dừng: nhiệt CPU home ≥ 85 °C, hgvm-tv/hgvm-fwd lỗi hoặc chậm).
- 17:02–18:33: web p99 ≤ 0,19 s, TV 0 lỗi, chk_web/locked/đứng 0; ~41+ video xong, ~950 chờ. Nhiệt home dao động 72–81 °C.
- 18:33:17 nhiệt Package 86 °C (đo lại 72/77/85 °C), ffmpeg runner ~110% CPU -> CHẠM ĐIỀU KIỆN DỪNG. 18:36:52 người dùng dừng
  runner; 18:38 nhiệt 44–45 °C, không còn ffmpeg. Web/TV không bị ảnh hưởng. Hàng đợi giữ nguyên.
- Trước khi bật lại: cần giới hạn CPU ffmpeg của runner (vd. CPUQuota/nice, ít luồng hơn, hoặc chỉ chạy giờ mát) – đề xuất,
  người dùng duyệt.

## Trạng thái bàn giao 06/12 tối (ghi 22:40, phiên Claude có thể dừng)

### Đang chạy
| Máy | Dịch vụ | Ghi chú |
|---|---|---|
| .178 (đầu não, giữ VIP .244, prio 150) | hgvm-movie (hgvm-movie:178 = gói 4, e8368db), hgvm-tv, caddy, keepalived, hgvm-role | STANDBY=0, SCHEDULER=1, CLOUD_AUTO=1, YT_TRANSPORT=api, kênh worker fetch/yt-admin/subs/import đều running |
| .178 | rclone ltta/ltta2024/lttameback/tv1k/tv1k1 (ro) | nhập cloud tự động bật; LTTA_2024 vướng quota Google tới 19:13 (tự hết) |
| .178 cron | db-sync */5, data-sync 2-59/5, backup-db 03:30, backup-src 03:45, db-backup-nas :17, c7-probe 50 */2 | không đổi |
| home (secondary) | **hgvm-import-runner – BẬT LẠI 22:25:51** (người dùng), hgvm-role, keepalived, hgvm-fwd, hgvm-gate, NetBird, web home chờ, rclone ×5, cron db/data-sync */5 | runner đang tải yt.fetch: 633 xong, 2119 chờ (22:37); nhiệt 42–48 °C |

### Đang tắt
- **hgvm-videtect (container trên home, Whisper CPU)** – dừng tay 05/12 16:05 vì CPU home 97 °C. **GIỮ TẮT**: chưa có kế hoạch
  giới hạn nhiệt; runner đang chạy cùng máy (18:33 đã chạm 86 °C khi chỉ có runner); khi bật, web .178 viet.ingest_detect đọc
  lại cả vi-detect/results.jsonl (đứng vài giây lúc khởi động/khi file đổi). Nếu sau này bật: trên home `docker start hgvm-videtect`,
  dừng `docker stop hgvm-videtect`; chỉ bật khi runner dừng và có người canh nhiệt.
- Không có dịch vụ cloud / YouTube / worker nào khác bị tắt trong ngày (đã kiểm 22:34: systemd, cron, container, settings DB).

### Sự cố 22:28–22:30 (KHÔNG do runner)
- Vòng sự kiện web .178 đứng 74,3 s và 34,3 s; chk_web lỗi 1 lần 22:30:05 (hồi 22:30:08, VIP KHÔNG chuyển).
- Nguyên nhân (stack loopwatch): một yêu cầu web "lưu video của kênh" (youtube.save_channel_videos -> _save_batch ->
  export_queue -> worker_api.enqueue từng việc) chạy NGAY TRÊN vòng sự kiện; hàng chờ yt.fetch tăng ~950 -> 2125.
- Từ 22:30:13 sạch: healthz qua VIP p50 0,048 s p99 0,084 s (3 phút, 87 mẫu), locked 0, 401/403 0, 409 2 (việc 622 mất lease
  sau lần dừng 18:36 – vô hại).
- ⚠ C-7 (mốc 06/12 15:04:49): có sự cố này -> NGƯỜI DÙNG quyết có tính lại mốc hay không (Claude không sửa c7-mark).
- Việc sau C-7: đưa save_channel_videos/export_queue ra luồng phụ + chèn việc theo lô (gói máy chủ mới).

### Điều kiện dừng khẩn cấp (giữ nguyên)
chk_web lỗi lặp lại / VIP chuyển, "database is locked", vòng sự kiện đứng > 5 s lặp lại (không phải do thao tác lưu kênh),
healthz p99 xấu đi rõ (> 0,5 s), nhiệt CPU home ≥ 85 °C, hgvm-tv/hgvm-fwd lỗi hoặc chậm khi đang xem TV.

### Lệnh dừng / lùi
- Runner (home): `ssh -t home sudo systemctl stop hgvm-import-runner` ; bật lại `... start ...` ; xem `ssh home systemctl status hgvm-import-runner`.
  Hàng đợi giữ nguyên trong DB khi dừng.
- Nhiệt home: `ssh home "sensors | grep 'Package id 0'"`.
- Sức khoẻ web: `curl -s http://192.168.88.178:8090/healthz` (stalls, max_lag_ms); loopwatch: `sg docker -c 'docker logs --since 10m hgvm-movie' | grep loopwatch`.
- Lùi gói 4 (trên .178, chỉ khi web lỗi do gói): `python3 /usr/local/lib/hgvm-role/hgvm_role.py --config /etc/hgvm-role.json maint on 10m` ;
  `sg docker -c 'docker tag hgvm-movie:178-pre-od4 hgvm-movie:178'` ; `sg docker -c 'bash /usr/local/lib/hgvm-role/role-web.sh brain'` ;
  kiểm `docker exec hgvm-movie env | grep -m1 '^HGVM_STANDBY='` (=0) và SCHEDULER=1 ; `... maint off`. KHÔNG `docker compose up`.

### Việc chờ
- C-7 đủ 24 giờ sớm nhất 07/12 15:04:49 (nếu người dùng không tính lại vì sự cố 22:28). Trước đó KHÔNG triển khai gói máy chủ.
- Sau C-7 (hỏi người dùng từng việc): gộp nhánh vào master; save_channel_videos ra luồng phụ; /api/home bỏ LIKE; xếp hạng
  /api/search (phim trước video); test phụ thuộc giờ test_subtr; câu lỗi yt-dlp tiếng Việt; giới hạn CPU ffmpeg runner.
- App TV 1.9.5 (51, sha 22348ade…, nhánh tv-190 13471da) chờ thử: ~/hgvm-ha/tv-test/request-1.9.5.md (home); chưa phát hành.
- Yêu cầu yt 13739 (người thử bấm nhầm Lưu) – người dùng từ chối ở Quản trị.
- Kế hoạch nhiệt cho hgvm-videtect.
