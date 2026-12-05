#!/usr/bin/env bash
# Test GĐ C (C-3a): db-export.sh / data-export.sh (forced command phía đầu não) + db-sync.sh / data-sync.sh (phía dự phòng).
# Không mạng: "ssh" giả chạy forced command tại chỗ với SSH_ORIGINAL_COMMAND như sshd. rrsync/rsync/sqlite3 thật.
set -uo pipefail
R=$(cd "$(dirname "$0")/.." && pwd)/deploy/standby
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { echo "  ĐẠT: $1"; pass=$((pass+1)); }
ko() { echo "  HỎNG: $1"; fail=$((fail+1)); }
chk() { if eval "$2"; then ok "$1"; else ko "$1"; fi; }

echo '{"role": "brain"}' > "$T/brain.json"; echo '{"role": "secondary"}' > "$T/sec.json"
SRC="$T/src"; mkdir -p "$SRC/subs/a" "$SRC/import/yt" "$SRC/cache/images/m_1" "$SRC/cache/hls" "$SRC/db-slots"
echo P > "$SRC/cache/images/m_1/poster_342.webp"; echo H > "$SRC/cache/hls/x.m4s"
echo s1 > "$SRC/subs/a/x.srt"; echo q > "$SRC/import/yt/delete.json"; echo c > "$SRC/yt-cookies.json"
echo L > "$SRC/import/run-20261205-1.log"; echo L > "$SRC/import/yt/a.log"; echo '{}' > "$SRC/import/status.json"
echo BIG > "$SRC/cache/poster.jpg"; echo secret > "$SRC/db-slots/hgvm-1.db"; echo x > "$SRC/import/.q.json.tmp"
sqlite3 "$SRC/hgvm.db" "CREATE TABLE t(a); INSERT INTO t VALUES (42);"

echo "== data-export.sh (forced command)"
mkdir -p "$T/fk"; printf '#!/bin/sh\necho "RRSYNC $* | $SSH_ORIGINAL_COMMAND"\n' > "$T/fk/rrsync"; chmod +x "$T/fk/rrsync"
de() { SSH_ORIGINAL_COMMAND="$1" HGVM_DATA="$SRC" HGVM_STATE="${2:-$T/brain.json}" RRSYNC="$T/fk/rrsync" sh "$R/data-export.sh" 2>&1; }
chk "cho phép cache/images" '[[ "$(de "rsync --server --sender -e.LsfxC . cache/images/")" == RRSYNC* ]]'
chk "rsync đọc mục cho phép" '[[ "$(de "rsync --server --sender -logDtpre.iLsfxCIvu . subs import yt-cookies.json")" == "RRSYNC -ro $SRC | rsync --server --sender -logDtpre.iLsfxCIvu . subs import yt-cookies.json" ]]'
chk "mục cho phép nhưng chưa có -> bỏ khỏi lệnh" '[[ "$(de "rsync --server --sender -e.LsfxC . subs vi-detect")" == *"| rsync --server --sender -e.LsfxC . subs" ]]'
chk "không mục nào tồn tại -> từ chối" '[[ "$(de "rsync --server --sender -e.LsfxC . vi-detect")" == *"từ chối"* ]]'
for bad in "rsync --server -logDtpre.iLsfxCIvu . subs" "bash" "" "rsync --server --sender -e.LsfxC . subs; id" \
           "rsync --server --sender -e.LsfxC . hgvm.db" "rsync --server --sender -e.LsfxC . db-slots" \
           "rsync --server --sender -e.LsfxC . cache" "rsync --server --sender -e.LsfxC . subs/../hgvm.db" \
           "rsync --server --sender -e.LsfxC . ../etc" "rsync --server --sender -e.LsfxC . cache/hls" \
           "rsync --server --sender -e.LsfxC . cache/images/../../hgvm.db" "rsync --server --sender -e.LsfxC . cache/imagesX" "rsync --server --sender -e.LsfxC . subs \$(id)"; do
  out=$(de "$bad"); chk "từ chối: '${bad:-<trống>}'" '[[ "$out" == *"từ chối"* && "$out" != RRSYNC* ]]'
done
chk "từ chối khi máy này không phải đầu não" '[[ "$(de "rsync --server --sender -e.LsfxC . subs" "$T/sec.json")" == *"không phải ĐẦU NÃO"* ]]'

echo "== db-export.sh"
out=$(HGVM_DB="$SRC/hgvm.db" HGVM_STATE="$T/sec.json" TMPDIR_EXPORT="$T" sh "$R/db-export.sh" 2>&1); rc=$?
chk "dự phòng: từ chối (exit 3)" '[ $rc = 3 ] && [[ "$out" == *"từ chối"* ]]'
HGVM_DB="$SRC/hgvm.db" HGVM_STATE="$T/brain.json" TMPDIR_EXPORT="$T" sh "$R/db-export.sh" > "$T/x.gz"; rc=$?
chk "đầu não: xuất gzip sqlite đọc được" '[ $rc = 0 ] && [ "$(gunzip -c "$T/x.gz" > "$T/x.db"; sqlite3 "$T/x.db" "SELECT a FROM t")" = 42 ]'
chk "không để lại file tạm" '[ -z "$(ls "$T" | grep hgvm-sync)" ]'

# ssh giả: "ssh [tuỳ chọn] host lệnh..." -> chạy FORCED (forced command) với SSH_ORIGINAL_COMMAND = lệnh
mkdir -p "$T/bin"; cat > "$T/bin/ssh" <<'S'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do case "$1" in -i|-o|-p|-l) shift 2;; -*) shift;; *) shift; break;; esac; done
SSH_ORIGINAL_COMMAND="$*" exec sh "$FORCED"
S
chmod +x "$T/bin/ssh"
printf '#!/bin/sh\necho "lo UNKNOWN 127.0.0.1/8"\n' > "$T/bin/ip"; chmod +x "$T/bin/ip"   # không giữ VIP (cô lập với máy thật)

echo "== data-sync.sh (dự phòng kéo qua data-export.sh + rrsync thật)"
DST="$T/dst"; mkdir -p "$DST/subs"; echo giu > "$DST/subs/chi-o-dich.srt"
ds() { PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" \
       DATA="$DST" SRC=x KEY=/dev/null STATE="${1:-$T/sec.json}" bash "$R/data-sync.sh" 2>&1; }
out=$(ds); rc=$?
chk "kéo được (exit 0)" '[ $rc = 0 ] && [[ "$out" == *"data ok"* ]]'
chk "có subs/import/yt-cookies" '[ -f "$DST/subs/a/x.srt" ] && [ -f "$DST/import/yt/delete.json" ] && [ -f "$DST/yt-cookies.json" ]'
chk "kéo cache/images, KHÔNG kéo phần khác của cache/" '[ -f "$DST/cache/images/m_1/poster_342.webp" ] && [ ! -e "$DST/cache/poster.jpg" ] && [ ! -e "$DST/cache/hls" ] && [[ "$out" == *"images ok"* ]]'
chk "KHÔNG kéo db-slots/hgvm.db/*.tmp" '[ ! -e "$DST/cache/poster.jpg" ] && [ ! -e "$DST/db-slots" ] && [ ! -e "$DST/hgvm.db" ] && [ ! -e "$DST/import/.q.json.tmp" ]'
chk "không xoá file chỉ có ở máy này" '[ -f "$DST/subs/chi-o-dich.srt" ]'
chk "KHÔNG kéo *.log (cả thư mục con), vẫn kéo *.json trạng thái" '[ ! -e "$DST/import/run-20261205-1.log" ] && [ ! -e "$DST/import/yt/a.log" ] && [ -f "$DST/import/status.json" ]'
cat > "$T/bin/rsync-ghi" <<'X'
#!/bin/sh
echo "$*" > "$ARGLOG"; exec rsync "$@"
X
chmod +x "$T/bin/rsync-ghi"
PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" ARGLOG="$T/args" RSYNC="$T/bin/rsync-ghi" \
  DATA="$DST" SRC=x KEY=/dev/null STATE="$T/sec.json" bash "$R/data-sync.sh" >/dev/null 2>&1
chk "bwlimit mặc định 10240, không --delete" 'grep -q -- "--bwlimit=10240" "$T/args" && ! grep -q -- "--delete" "$T/args"'
PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" ARGLOG="$T/args" RSYNC="$T/bin/rsync-ghi" \
  BWLIMIT=500 DRY=1 DATA="$DST" SRC=x KEY=/dev/null STATE="$T/sec.json" bash "$R/data-sync.sh" >/dev/null 2>&1
chk "BWLIMIT đổi được; DRY=1 thêm --dry-run" 'grep -q -- "--bwlimit=500" "$T/args" && grep -q -- "--dry-run" "$T/args"'

out=$(ds "$T/brain.json"); chk "máy này là đầu não -> không kéo" '[[ "$out" == *"không kéo data"* ]]'
out=$(PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/sec.json" DATA="$DST" SRC=x KEY=/dev/null STATE="$T/sec.json" bash "$R/data-sync.sh" 2>&1); rc=$?
chk "nguồn không phải đầu não -> lỗi, không kéo" '[ $rc != 0 ]'

echo P2 > "$SRC/cache/images/m_1/backdrop_780.webp"; out=$(ds)
chk "ảnh: trong IMG_EVERY phút không kéo lại" '[[ "$out" != *"images ok"* ]] && [ ! -e "$DST/cache/images/m_1/backdrop_780.webp" ]'
out=$(PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" DATA="$DST" SRC=x KEY=/dev/null \
      STATE="$T/sec.json" FORCE=1 bash "$R/data-sync.sh" 2>&1)
chk "ảnh: FORCE=1 (handback) luôn kéo" '[[ "$out" == *"images ok"* ]] && [ -f "$DST/cache/images/m_1/backdrop_780.webp" ]'
echo giu > "$DST/cache/images/m_1/chi-o-dich.webp"; rm -f "$DST/.img-sync.stamp"; out=$(ds)
chk "ảnh: không xoá ảnh chỉ có ở máy này" '[ -f "$DST/cache/images/m_1/chi-o-dich.webp" ]'
rm -f "$DST/.img-sync.stamp"; echo P3 > "$SRC/cache/images/m_1/logo_300.webp"
out=$(PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" DATA="$DST" SRC=x KEY=/dev/null \
      STATE="$T/sec.json" IMAGES=0 bash "$R/data-sync.sh" 2>&1)
chk "ảnh: IMAGES=0 tắt" '[[ "$out" != *"images"* ]] && [ ! -e "$DST/cache/images/m_1/logo_300.webp" ]'
out=$(PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" DATA="$DST" SRC=x KEY=/dev/null \
      STATE="$T/sec.json" DRY=1 bash "$R/data-sync.sh" 2>&1)
chk "ảnh: DRY=1 không ghi, không đặt mốc" '[ ! -e "$DST/cache/images/m_1/logo_300.webp" ] && [ ! -e "$DST/.img-sync.stamp" ]'
mv "$SRC/cache/images" "$SRC/cache/images.x"; rm -f "$DST/.img-sync.stamp"; out=$(ds); rc=$?
chk "ảnh: lỗi phần ảnh không làm hỏng lượt thường" '[ $rc = 0 ] && [[ "$out" == *"data ok"* && "$out" == *"images LỖI"* ]]'
out=$(PATH="$T/bin:$PATH" FORCED="$R/data-export.sh" HGVM_DATA="$SRC" HGVM_STATE="$T/brain.json" DATA="$DST" SRC=x KEY=/dev/null \
      STATE="$T/sec.json" FORCE=1 bash "$R/data-sync.sh" 2>&1); rc=$?
chk "ảnh: lỗi phần ảnh khi FORCE=1 -> exit khác 0" '[ $rc != 0 ]'
mv "$SRC/cache/images.x" "$SRC/cache/images"

echo "== db-sync.sh (lần đầu: file thật -> sao lưu rồi symlink)"
H="$T/home"; mkdir -p "$H"; sqlite3 "$H/hgvm.db" "CREATE TABLE t(a); INSERT INTO t VALUES (7);"
dbs() { PATH="$T/bin:$PATH" FORCED="$R/db-export.sh" HGVM_DB="$SRC/hgvm.db" HGVM_STATE="$T/brain.json" TMPDIR_EXPORT="$T" \
        DATA="$H" SRC=x KEY=/dev/null STATE="${1:-$T/sec.json}" bash "$R/db-sync.sh" 2>&1; }
out=$(dbs); rc=$?
chk "đồng bộ được" '[ $rc = 0 ] && [[ "$out" == *" ok "* ]]'
chk "hgvm.db nay là symlink tới bản mới (42)" '[ -L "$H/hgvm.db" ] && [ "$(sqlite3 "$H/hgvm.db" "SELECT a FROM t")" = 42 ]'
pre=$(ls "$H"/db-slots/hgvm-pre-symlink-*.db 2>/dev/null | head -1)
chk "bản file thật cũ được giữ (7)" '[ -n "$pre" ] && [ "$(sqlite3 "$pre" "SELECT a FROM t")" = 7 ]'
for i in 1 2 3 4; do sleep 1; dbs >/dev/null; done
chk "dọn chỉ giữ 3 bản, KHÔNG xoá bản pre-symlink" '[ $(ls "$H"/db-slots/hgvm-2*.db | wc -l) = 3 ] && [ -f "$pre" ]'
out=$(dbs "$T/brain.json"); chk "máy này là đầu não -> không kéo" '[[ "$out" == *"ĐẦU NÃO"* ]]'

echo "KẾT QUẢ: $pass đạt, $fail hỏng"; [ $fail = 0 ]
