#!/usr/bin/env bash
# SAO LƯU DB ĐẦU NÃO ĐỊNH KỲ LÊN NAS (thiết kế 05/12/2026 – trước C-7). Cron mỗi giờ (phút 17) trên CẢ .178 và home;
# chỉ chạy khi máy này là BRAIN (/run/hgvm-role/state.json) -> sau handback vẫn có sao lưu.
# Chỉ ĐỌC DB nguồn (sqlite3 -readonly .backup). Bản sao: journal DELETE -> integrity_check -> gzip -> chép NAS (.part, so
# sha256, đổi tên). Tầng giữ: hourly 48, daily 30 (lần đầu sau 04:00 mỗi ngày), weekly 12 (Chủ nhật). Dọn CHỈ trong 3 thư
# mục đó, theo số bản, CHỈ sau khi bản mới ĐẠT. NAS hỏng -> giữ cục bộ $LOCAL (24 bản) + cảnh báo.
# Mỗi Chủ nhật lần đầu: thử khôi phục bản weekly mới nhất (gunzip + integrity + đếm titles).
# Cảnh báo Telegram (bot trong DB settings, token KHÔNG in) khi lỗi, hoặc khi bản hourly mới nhất trên NAS > STALE_H giờ.
# Trạng thái: $STATUS (1 dòng). Biến thử: SRC OUT LOCAL TMPD STATE STATUS FORCE_BRAIN=1 NO_ALERT=1 NOW_H NOW_DOW TODAY NAS_FS_CHECK=0 STALE_H LOG TEST_ALERT=1.
set -uo pipefail
SRC=${SRC:-}; OUT=${OUT:-/mnt/xpen240-backup/db-snapshots}; STATE=${STATE:-/run/hgvm-role/state.json}
H=$(hostname -s)
case "$H" in vuminh-youtube) SRC=${SRC:-/home/vuminh/hgvm-data/hgvm.db}; LOCAL=${LOCAL:-/srv/yt/backup/db}; TMPD=${TMPD:-/srv/yt/tmp} ;;
             *) SRC=${SRC:-/opt/docker-stack/HGVM/Movie/data/hgvm.db}; LOCAL=${LOCAL:-$HOME/hgvm-ha/db-backup}; TMPD=${TMPD:-$HOME/hgvm-ha/tmp} ;; esac
STATUS=${STATUS:-$(dirname "$LOCAL")/db-backup.status}
KEEP_H=${KEEP_H:-48}; KEEP_D=${KEEP_D:-30}; KEEP_W=${KEEP_W:-12}; KEEP_L=${KEEP_L:-24}; STALE_H=${STALE_H:-3}
NOW_H=${NOW_H:-$(date +%H)}; NOW_DOW=${NOW_DOW:-$(date +%u)}
# nhật ký: tự ghi + tự cắt (không cần logrotate/sudo): > 512 KB thì giữ 2000 dòng cuối. LOG=- -> in ra màn hình.
LOG=${LOG:-$(dirname "$LOCAL")/db-backup.log}
if [ "$LOG" != - ]; then
  mkdir -p "$(dirname "$LOG")"
  if [ "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 524288 ]; then tail -n 2000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; fi
  exec >>"$LOG" 2>&1
fi
# toàn bộ lượt chạy ưu tiên thấp (CPU + đĩa), không phụ thuộc dòng cron
renice -n 10 -p $$ >/dev/null 2>&1 || true; ionice -c3 -p $$ >/dev/null 2>&1 || true
log() { echo "$(date '+%F %T') $*"; }
alert() {   # $1 = nội dung; token/chat đọc từ DB settings, không in
  log "CẢNH BÁO: $1"; [ "${NO_ALERT:-0}" = 1 ] && return 0
  python3 - "$SRC" "[$H] sao lưu DB: $1" <<'P' || log "gửi Telegram lỗi"
import json, sqlite3, sys, urllib.parse, urllib.request
c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
g = lambda k: (lambda r: json.loads(r[0]) if r else None)(c.execute("SELECT value FROM settings WHERE key=?", (k,)).fetchone())
tok, chat = g("telegram_token"), g("telegram_chat")
if tok and chat:
    d = urllib.parse.urlencode({"chat_id": chat, "text": "HGVM " + sys.argv[2][:3500]}).encode()
    urllib.request.urlopen(f"https://api.telegram.org/bot{tok}/sendMessage", d, timeout=15).read()
P
}
status() { echo "$(date '+%F %T') $*" > "$STATUS.tmp" && mv "$STATUS.tmp" "$STATUS"; }

# thử cảnh báo (lúc cài): TEST_ALERT=1 -> gửi 1 tin Telegram rồi thoát, không sao lưu
if [ "${TEST_ALERT:-0}" = 1 ]; then alert "tin THỬ lúc cài – sao lưu DB lên NAS mỗi giờ (phút 17)"; log "đã gửi tin thử"; exit 0; fi
# 1. chỉ khi brain
if [ "${FORCE_BRAIN:-0}" != 1 ]; then
  role=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("role",""))' "$STATE" 2>/dev/null || true)
  if [ "$role" != brain ]; then
    # máy KHÔNG phải brain canh hộ: bản hourly mới nhất trên NAS cũ hơn STALE_H giờ -> cảnh báo (tối đa 1 lần / STALE_H giờ)
    last=$(ls -1t "$OUT/hourly"/hgvm-2*.db.gz 2>/dev/null | head -1)
    age=$(( $(date +%s) - $( [ -n "$last" ] && stat -c %Y "$last" || echo 0) ))
    stamp="$(dirname "$STATUS")/.db-backup-stale.alert"
    if [ -d "$OUT/hourly" ] && [ $age -gt $(( STALE_H * 3600 )) ] && [ -z "$(find "$stamp" -mmin -$(( STALE_H * 60 )) 2>/dev/null)" ]; then
      touch "$stamp"; alert "bản hourly mới nhất trên NAS đã $(( age / 3600 )) giờ ($(basename "${last:-không có}")) – kiểm máy đầu não"
    fi
    log "vai trò '${role:-?}' – không phải brain, chỉ canh (bản mới nhất cách $(( age / 60 )) phút)"; exit 0
  fi
fi
mkdir -p "$TMPD"; exec 9>"$TMPD/.db-backup.lock"
flock -n 9 || { log "lượt trước còn chạy – bỏ qua"; exit 0; }

# 2. chụp + kiểm cục bộ
T=$(date +%Y%m%d-%H%M%S); N="hgvm-$T-$H.db"; F="$TMPD/$N"
trap 'rm -f "$F" "$F.gz" "$F-wal" "$F-shm"' EXIT
t0=$(date +%s)
if ! sqlite3 -readonly "$SRC" ".timeout 15000" ".backup '$F'"; then alert "LỖI .backup"; status "LỖI backup"; exit 1; fi
sqlite3 "$F" 'PRAGMA journal_mode=DELETE;' >/dev/null
chk=$(sqlite3 -readonly "$F" 'PRAGMA integrity_check;' | head -1)
[ "$chk" = ok ] || { alert "LỖI integrity_check bản sao: $chk"; status "LỖI integrity"; exit 1; }
gzip -1 "$F"; sha=$(sha256sum < "$F.gz" | cut -c1-64)

# 3. lên NAS (hourly) – lỗi thì giữ cục bộ
put() {   # $1 = thư mục đích; chép .part, so sha, đổi tên
  mkdir -p "$1" && cp "$F.gz" "$1/$N.gz.part" && [ "$(sha256sum < "$1/$N.gz.part" | cut -c1-64)" = "$sha" ] \
    && mv "$1/$N.gz.part" "$1/$N.gz" || { rm -f "$1/$N.gz.part"; return 1; }
}
prune() { ls -1t "$1"/hgvm-2*.db.gz 2>/dev/null | tail -n +$(( $2 + 1 )) | while read -r x; do rm -f "$x"; done; }
nas_ok=1
fs=$(stat -f -c %T "$(dirname "$OUT")" 2>/dev/null || true)          # phải là ổ mạng (cifs/smb2), không lỡ ghi vào SSD
if [ "${NAS_FS_CHECK:-1}" = 1 ] && ! [[ "$fs" =~ ^(cifs|smb|smb2)$ ]]; then nas_ok=0; else put "$OUT/hourly" || nas_ok=0; fi
if [ $nas_ok = 0 ]; then
  put "$LOCAL" && prune "$LOCAL" "$KEEP_L"
  alert "KHÔNG ghi được NAS ($OUT) – giữ cục bộ $LOCAL/$N.gz"; status "LỖI NAS, giữ cục bộ $N.gz"; exit 1
fi
prune "$OUT/hourly" "$KEEP_H"
# daily: bản đầu tiên từ 04:00 trong ngày; weekly: bản daily của Chủ nhật
today=${TODAY:-$(date +%Y%m%d)}
if [ "$NOW_H" -ge 4 ] && ! ls "$OUT/daily"/hgvm-"$today"-*.db.gz >/dev/null 2>&1; then
  put "$OUT/daily" && prune "$OUT/daily" "$KEEP_D" || alert "LỖI chép bản daily"
  if [ "$NOW_DOW" = 7 ]; then
    put "$OUT/weekly" && prune "$OUT/weekly" "$KEEP_W" || alert "LỖI chép bản weekly"
    # thử khôi phục bản weekly mới nhất
    w=$(ls -1t "$OUT/weekly"/hgvm-2*.db.gz | head -1); R="$TMPD/restore-test.db"
    if gunzip -c "$w" > "$R" && [ "$(sqlite3 -readonly "$R" 'PRAGMA integrity_check;' | head -1)" = ok ]; then
      log "thử khôi phục $(basename "$w"): ok, $(sqlite3 -readonly "$R" 'SELECT count(*) FROM titles') titles"
    else alert "THỬ KHÔI PHỤC LỖI: $(basename "$w")"; fi
    rm -f "$R"
  fi
fi
msg="ok $N.gz $(( $(stat -c %s "$OUT/hourly/$N.gz") / 1048576 ))MB sha=${sha:0:12} trong $(( $(date +%s) - t0 ))s"
log "$msg"; status "$msg"
exit 0
