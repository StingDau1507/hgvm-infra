# Kế hoạch HGVM trên máy 192.168.88.178 (vuminh-youtube)

Lập 04/12/2026, cập nhật lần 2 cùng ngày theo quyết định của người dùng. Phiên Claude Code chạy TRÊN máy .178.
(Bản đầu – "hệ YouTube tách riêng, chép 2,4 TB" – đã bị thay: `docs/yt-standalone-plan.v1.md`.)

## 1. Hướng đi tổng
1. **Làm phần YouTube trên .178 trước**, rồi **chuyển cả website HGVM (phim) sang .178**.
2. **.178 là máy chạy mặc định** (web, DB, tải YouTube). **vuminh-home (.242/.243, i7-13700K + RTX 3060)** chỉ làm
   những tác vụ cần nó, và các tác vụ đó **chỉ hoạt động khi vuminh-home đang bật**.
3. **Một app duy nhất** cho điện thoại, TV và Windows: mở app → kiểm tra tài khoản → màn hình chọn
   **Xem phim / YouTube / …** → vào nội dung đã chọn.
4. Dùng chung tài khoản HGVM (một bảng tài khoản, nằm ở máy đang chạy web chính).

## 2. Phân vai hai máy
| | .178 (mặc định) | vuminh-home (khi bật) |
|---|---|---|
| Web + API + DB | ✅ (sau khi chuyển web) | dự phòng (xem mục 3) |
| Tải YouTube/Facebook (runner) | ✅ tải vào `/srv/yt/media`, 7 ngày sau chuyển về Xpen240 `Media/...` | khi .178 tắt: tải thẳng Xpen (như cũ) |
| Phát video thường (remux, H.264/HEVC 8-bit) | ✅ VAAPI UHD 630 | |
| Chuyển mã nặng (HEVC 10-bit/HDR tone-map, nhiều người cùng lúc) | VAAPI nếu đủ sức | ✅ NVENC RTX 3060 (đẩy việc sang khi bật) |
| Cloud thuê (LTTA, mount rclone trên home), tải phim (auto_import), phụ đề nặng | | ✅ chỉ khi bật |
| Dọn/chuyển thư viện phim trên Xpen (Cleaner/libclean) | xem xét chuyển sau | ✅ hiện tại |
Danh sách cột phải sẽ chốt khi khảo sát mã web phim (GĐ4). Cách làm: hàng đợi việc trong DB trên .178;
"worker" ở vuminh-home nhận việc qua API khi đang bật; vuminh-home tắt → việc chờ (hoặc .178 tự làm nếu làm được).

## 3. IP ảo (VIP) và dự phòng
- VIP **192.168.88.244**, keepalived unicast, VRID 44, vrrp_script kiểm tra web thật (`deploy/keepalived/`).
  vuminh-home gắn VIP trên **enp7s0** (.242), không dùng enp5s0f0 (10G .243). preempt_delay 120 s ở máy ưu tiên.
- **Giai đoạn chuyển tiếp** (web vẫn ở vuminh-home): vuminh-home ưu tiên 150, .178 = 100.
  .178 đã cài keepalived 04/12/2026, đang ở FAULT (chưa có web) → không giữ VIP.
  vuminh-home: chk_web weight -60 (web chết 150→90: .178 khoẻ thì nhận VIP, .178 không khoẻ thì home vẫn giữ để
  các site khác không tắt). .178: chk_web không weight (không khoẻ = FAULT, không bao giờ giữ VIP).
  Bộ cài chung: deploy/keepalived/install.sh 178|home (kiểm tra ufw/iptables cho VRRP trước khi bật).
- **Sau khi chuyển web sang .178** (GĐ5): đảo ưu tiên – .178 = 150 + preempt_delay 120; vuminh-home = 100
  (dự phòng, nếu người dùng muốn – xem mục 5).
- Router (người dùng tự sửa): khi VIP chạy, chuyển cổng 80/443 và DNS sang .244. Từ đó đổi máy chỉ là đổi ưu tiên keepalived,
  không cần sửa router nữa.
- HTTPS: cả hai máy có chứng chỉ phim.vuminh.online + phim.hgvm.io.vn qua DNS-01 Cloudflare (hỏi trước khi cần token).
- LƯU Ý: router chuyển CẢ cổng 80/443 sang VIP → mọi site trong Caddyfile vuminh-home (home/hgvm.io.vn, nas240/250,
  phim, netbird) đi theo VIP. Caddy ở .178 phải có đủ các site đó: phim.* chạy thật; site khác (phụ thuộc vuminh-home)
  trả trang "máy chính đang tắt" khi .178 giữ VIP; GĐ5 thì .178 reverse-proxy về vuminh-home. NetBird 3478/udp giữ trỏ .242.
- Kiểm tra web gọi qua IP LAN của máy (`hgvm-web-check.sh <IP>`): gọi 127.0.0.1 bị Caddy chặn 403 (đã thử 04/12/2026).
- Image Caddy chung: `deploy/caddy/Dockerfile` → `hgvm-caddy:2.11.2-cf` (2.11.2 + caddy-dns/cloudflare), build trên .178.
- Chế độ dự phòng: đăng nhập + xem được; khoá quản trị/đăng ký/duyệt tải; DB máy chính sao chép sang máy dự phòng mỗi 5 phút.

## 4. Giai đoạn
- **GĐ0 – Phần cứng/OS** ✅ 04/12/2026.
- **GĐ1 – Nền** ✅ 04/12/2026: Docker, ffmpeg + VAAPI, yt-dlp, NAS ro, `/srv/yt`, cron sao lưu, SMART, keepalived (chờ).
- **GĐ2 – VIP**: keepalived + Caddy/chứng chỉ trên vuminh-home (hỏi từng việc) → báo người dùng "VIP sẵn sàng" → router trỏ .244.
- **GĐ3 – YouTube chạy trên .178**: dựng mã HGVM trên .178 (đề xuất: MỘT mã nguồn chung cho cả web, bật dần từng phần);
  runner tải YouTube/Facebook/Phim bộ chạy ở .178 vào `/srv/yt/media`; bước chuyển 7 ngày về Xpen240 `Kho-Phim/Media`
  bằng tài khoản SMB riêng chỉ ghi được thư mục đó (chưa có → hỏi); runner YouTube ở vuminh-home chỉ chạy khi .178 tắt.
  Dữ liệu YouTube cũ 2,4 TB ở lại Xpen240 (đọc ro). Test pytest cho phần đã làm.
- **GĐ4 – Khảo sát + tách tác vụ vuminh-home**: liệt kê chức năng cần vuminh-home (NVENC, LTTA, auto_import…), làm hàng đợi
  việc + worker; thử .178 tắt/bật, vuminh-home tắt/bật.
- **GĐ5 – Chuyển website sang .178**: DB `hgvm.db` chuyển về .178 (bản gốc), web phim chạy ở .178, đảo ưu tiên VIP,
  web ở vuminh-home thành dự phòng/worker. Chạy song song, đối chiếu, rồi chuyển hẳn.
- **GĐ6 – App hợp nhất**: một app (Android điện thoại, Android TV, Windows) – đăng nhập → chọn Xem phim / YouTube / … .
  Khảo sát app hiện có trước khi chọn công nghệ.

## 5. Còn chờ người dùng quyết
1. Khi .178 đã là máy chính: nếu .178 chết, vuminh-home có thay .178 chạy web không (khuyên: có)?
2. Một mã nguồn chung cho cả web (khuyên) hay giữ hệ YouTube tách riêng rồi ghép sau.
3. Tài khoản SMB riêng trên Xpen240 chỉ ghi `Kho-Phim/Media` (người dùng tạo).
4. Bản 2,4 TB YouTube cũ trên Xpen240: giữ nguyên tại chỗ (mặc định theo hướng mới).

## 6. Quy tắc an toàn
- Trả lời tiếng Việt, ghi rõ lệnh chạy ở đâu. Từng bước; hỏi trước MỖI thay đổi trên vuminh-home hoặc Xpen240.
- Xpen240/250 gắn **ro** trên .178; ghi duy nhất `Kho-Phim/Media` qua tài khoản riêng (khi có). Không đụng router.
- Không đọc `data/yt-cookies.txt` (chỉ chép file khi cần). Không in API key/token. Không tạo phiên/token trong DB thật.
- Bản kế hoạch đầu (tách riêng + rsync 2,4 TB): `docs/yt-standalone-plan.v1.md`.
