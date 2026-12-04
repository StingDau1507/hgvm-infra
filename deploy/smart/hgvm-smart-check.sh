#!/usr/bin/env bash
# Kiểm tra SMART ổ 15 TB (/dev/sda, .178) hằng tuần: so UDMA_CRC với mốc, sector xấu > 0, kết quả PASSED.
# Báo Telegram (chỉ sendMessage, không đọc getUpdates) nếu có /etc/hgvm-alert.env (TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID).
# Chạy bằng root (systemd timer hgvm-smart-check.timer). Ghi nhật ký /var/log/hgvm-smart.log.
set -uo pipefail
DEV=${DEV:-/dev/sda}; CRC_BASE=${CRC_BASE:-15}; LOG=/var/log/hgvm-smart.log
out=$(smartctl -H -A "$DEV" 2>&1)
attr() { awk -v id="$1" '$1==id {print $10}' <<<"$out" | head -1; }
health=$(grep -oE 'test result: [A-Z]+' <<<"$out" | awk '{print $3}')
crc=$(attr 199); realloc=$(attr 5); pend=$(attr 197); unc=$(attr 198); temp=$(attr 194)
msg="SMART $(hostname) $DEV: health=${health:-?} CRC=${crc:-?} (mốc $CRC_BASE) realloc=${realloc:-?} pending=${pend:-?} uncorrect=${unc:-?} temp=${temp:-?}C"
bad=()
[ "${health:-}" = PASSED ] || bad+=("health=${health:-không đọc được}")
[ -n "$crc" ] && [ "$crc" -gt "$CRC_BASE" ] && bad+=("UDMA_CRC tăng $CRC_BASE→$crc (dây/khay SATA)")
for kv in "realloc:$realloc" "pending:$pend" "uncorrect:$unc"; do v=${kv#*:}; [ -n "$v" ] && [ "$v" -gt 0 ] && bad+=("${kv%%:*}=$v"); done
echo "$(date '+%F %T') $msg ${bad[*]:+CẢNH BÁO: ${bad[*]}}" >> "$LOG"
if [ ${#bad[@]} -gt 0 ] && [ -r /etc/hgvm-alert.env ]; then
  . /etc/hgvm-alert.env
  curl -sS --max-time 15 -o /dev/null "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
    --data-urlencode "chat_id=${TELEGRAM_CHAT_ID}" --data-urlencode "text=⚠️ HGVM: $msg — ${bad[*]}" || echo "gửi Telegram lỗi" >> "$LOG"
fi
[ ${#bad[@]} -eq 0 ]
