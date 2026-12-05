#!/usr/bin/env bash
# CHẠY TRÊN .178: gói tệp app (từ ~/hgvm-yt/src commit $COMMIT) + apk-build-only.sh -> $OUT
# Trong gói: apk-build-only.sh, base.sha (tệp GỐC = cây mã trên home, lấy ở commit $BASE), new.sha (tệp sửa), patch/<đường dẫn>.
# BASE (mặc định $COMMIT~1) = commit có đúng cây mã đang nằm trên home; tệp MỚI (không có ở $BASE) không vào base.sha.
# Sửa A (05/12): COMMIT=fc07aa3 (BASE fc07aa3~1). M1 (0.9.21): COMMIT=06c4211 BASE=19d8e2f FILES="<5 tệp ĐT + Sections.kt>"
#   OUT=~/hgvm-ha/apk-m1.tgz (cây home = bản 0.9.19 = 19d8e2f; gói gồm cả sửa A + M1).
set -euo pipefail
SRC=${SRC:-$HOME/hgvm-yt/src}; COMMIT=${COMMIT:-fc07aa3}; BASE=${BASE:-$COMMIT~1}; OUT=${OUT:-$HOME/hgvm-ha/apk-a.tgz}
NAME=${NAME:-apk-a}   # thư mục trong gói (giải nén ra ~/hgvm-ha/$NAME/)
FILES=${FILES:-"android-phone/app/build.gradle.kts android-phone/app/src/main/java/vn/hgvm/phone/MainActivity.kt
android-phone/app/src/main/java/vn/hgvm/phone/PlayerActivity.kt android-tv/app/build.gradle.kts
android-tv/app/src/main/java/vn/hgvm/tv/MainActivity.kt android-tv/app/src/main/java/vn/hgvm/tv/PlayerActivity.kt"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir -p "$T/$NAME/patch"
cp "$(dirname "$0")/apk-build-only.sh" "$T/$NAME/"
for f in $FILES; do
  if git -C "$SRC" cat-file -e "$BASE:$f" 2>/dev/null; then
    echo "$(git -C "$SRC" show "$BASE:$f" | sha256sum | cut -c1-64)  $f" >> "$T/$NAME/base.sha"
  else echo "  (tệp MỚI, không có ở $BASE: $f)"; fi
  mkdir -p "$T/$NAME/patch/$(dirname "$f")"; git -C "$SRC" show "$COMMIT:$f" > "$T/$NAME/patch/$f"
  echo "$(sha256sum < "$T/$NAME/patch/$f" | cut -c1-64)  $f" >> "$T/$NAME/new.sha"
done
mkdir -p "$(dirname "$OUT")"; tar -czf "$OUT" -C "$T" "$NAME"
echo "$OUT $(sha256sum < "$OUT" | cut -c1-16)"; tar -tzf "$OUT" | grep -v '/$'
