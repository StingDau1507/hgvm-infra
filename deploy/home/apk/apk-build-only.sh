#!/usr/bin/env bash
# CHẠY TRÊN vuminh-home (user vuminh): CHỈ BUILD APK sửa A – KHÔNG phát hành.
#  - Chép android-phone/android-tv/tunnel/out từ /opt/docker-stack/HGVM/Movie sang thư mục tạm RIÊNG ~/hgvm-ha/apk-a/build-<TS>/
#    (cây mã thật KHÔNG bị sửa), kiểm 6 tệp gốc đúng sha bản đã phát hành (base.sha), chép đè 6 tệp mới (patch/).
#  - Build trong container JDK như build.sh nhưng: KHÔNG chép vào data/tv-app, KHÔNG ghi phone.json/app.json, KHÔNG tạo khoá ký
#    (thiếu khoá -> DỪNG). Giới hạn tải: --cpus 2, nice 19, gradle 2 worker.
#  - Canh nhiệt: không bắt đầu nếu CPU ≥ 85 °C; trong lúc build ≥ 95 °C một lần hoặc ≥ 90 °C 2 lần liên tiếp (cách 10 s)
#    -> docker stop container build, thoát lỗi.
#  - Kết quả: <thư mục>/out/hgvm-phone-<ver>.apk, hgvm-tv-<ver>.apk + sha256 + so chứng chỉ ký với APK đang phát hành.
#  Dùng: bash apk-build-only.sh [phone|tv|all]   (mặc định all)
set -euo pipefail
[ "$(hostname)" = vuminh-home ] || { echo "SAI MÁY – chạy trên vuminh-home"; exit 1; }
WHAT=${1:-all}; case "$WHAT" in phone|tv|all) ;; *) echo "phone|tv|all"; exit 2 ;; esac
HERE=$(cd "$(dirname "$0")" && pwd)
APP=${APP:-/opt/docker-stack/HGVM/Movie}; C=${C:-$HOME/.cache/hgvm-android}; REL=$APP/data/tv-app
TS=$(date +%Y%m%d-%H%M%S); B=$HERE/build-$TS; IMG=eclipse-temurin:17-jdk-jammy
temp() { sensors 2>/dev/null | awk '/^Package id 0:/{gsub(/[+°C]/,"",$4); print int($4)}'; }

[ -f "$C/hgvm-tv-keystore.properties" ] && [ -f "$C/hgvm-tv-release.jks" ] || { echo "DỪNG: thiếu khoá ký ở $C (KHÔNG tạo khoá mới)"; exit 1; }
[ -d "$C/sdk/platforms/android-35" ] || { echo "DỪNG: thiếu SDK $C/sdk"; exit 1; }
t=$(temp); t=${t:-0}; echo "nhiệt CPU lúc bắt đầu: ${t} °C"
[ "$t" -lt 85 ] || { echo "DỪNG: CPU ${t} °C ≥ 85 – chờ nguội rồi chạy lại"; exit 1; }

echo "== 1. chép mã sang $B (cây thật không đổi)"
mkdir -p "$B/tunnel" "$B/out"
for d in android-phone android-tv; do
  rsync -a --exclude build/ --exclude .gradle/ --exclude app/build/ "$APP/$d" "$B/"
done
cp -a "$APP/tunnel/out" "$B/tunnel/"
echo "== 2. kiểm 6 tệp gốc = bản đã phát hành, rồi chép đè bản sửa"
(cd "$B" && sha256sum -c --quiet "$HERE/base.sha") || { echo "DỪNG: mã gốc trên home khác bản đã đối chiếu"; exit 1; }
(cd "$HERE/patch" && find . -type f) | while read -r f; do mkdir -p "$(dirname "$B/$f")"; cp "$HERE/patch/$f" "$B/$f"; done   # tệp mới có thể ở thư mục mới (vd. res/values)
(cd "$B" && sha256sum -c --quiet "$HERE/new.sha") || { echo "DỪNG: tệp sửa chép sai"; exit 1; }

build() {   # $1 = android-phone|android-tv ; $2 = tên ra
  local d=$1 name=$2 cn="apk-a-$2-$TS" pid rc prev=0
  if [ "$d" = android-phone ]; then cp "$B/tunnel/out/hgvmtun.aar" "$B/$d/app/libs/hgvmtun.aar"; fi
  echo "== build $name (container $cn, --cpus 2, nice 19)"
  docker run --rm --name "$cn" --cpus 2 -u "$(id -u):$(id -g)" -e HOME=/c/home -e GRADLE_USER_HOME=/c/gradle-home \
    -e GRADLE_OPTS="-Dorg.gradle.workers.max=2 -Dorg.gradle.parallel=false" \
    -v "$C":/c -v "$B/$d":/src -w /src "$IMG" sh -ec '
      echo "sdk.dir=/c/sdk" > local.properties
      nice -n 19 /c/gradle-8.11.1/bin/gradle --no-daemon -q assembleRelease' &
  pid=$!
  while kill -0 $pid 2>/dev/null; do
    sleep 10; t=$(temp); t=${t:-0}
    if [ "$t" -ge 95 ] || { [ "$t" -ge 90 ] && [ "$prev" -ge 90 ]; }; then
      echo "NÓNG ${prev}->${t} °C – dừng build"; docker stop -t 5 "$cn" >/dev/null 2>&1 || true; wait $pid || true; exit 3
    fi
    prev=$t
  done
  wait $pid; rc=$?; [ $rc = 0 ] || { echo "build $name LỖI rc=$rc"; exit $rc; }
  local vn; vn=$(sed -n 's/.*versionName = "\(.*\)".*/\1/p' "$B/$d/app/build.gradle.kts")
  cp "$B/$d/app/build/outputs/apk/release/app-release.apk" "$B/out/hgvm-$name-$vn.apk"
  echo "   nhiệt đỉnh cuối: ${prev} °C"
}
[ "$WHAT" = tv ] || build android-phone phone
[ "$WHAT" = phone ] || build android-tv tv

echo "== 3. sha256 + chứng chỉ ký (phải TRÙNG bản đang phát hành, không thì máy không cài đè được)"
AS=$(ls -d "$C"/sdk/build-tools/*/ | sort -V | tail -1)apksigner
cert() { docker run --rm -u "$(id -u):$(id -g)" -v "$C":/c -v "$(dirname "$1")":/a:ro "$IMG" \
           sh -c "/c/${AS#$C/} verify --print-certs /a/$(basename "$1") 2>/dev/null | grep -m1 'SHA-256 digest' | awk '{print \$NF}'"; }
for f in "$B"/out/*.apk; do
  old=$REL/hgvm-phone.apk; case "$f" in *hgvm-tv-*) old=$REL/hgvm-tv.apk ;; esac
  n=$(cert "$f"); o=$(cert "$old")
  echo "$(sha256sum "$f" | cut -c1-64)  $(basename "$f")  $(du -h "$f" | cut -f1)  cert=${n:0:16} $([ -n "$n" ] && [ "$n" = "$o" ] && echo 'TRÙNG bản phát hành' || echo "KHÁC bản phát hành (${o:0:16}) – KHÔNG DÙNG")"
done
echo "XONG – APK ở $B/out (CHƯA phát hành: data/tv-app, phone.json, app.json không đổi). Xoá: rm -rf $B"
