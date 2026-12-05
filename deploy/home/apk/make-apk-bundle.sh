#!/usr/bin/env bash
# CHẠY TRÊN .178: gói sửa A (6 tệp app ĐT + TV từ ~/hgvm-yt/src commit $COMMIT) + apk-build-only.sh -> ~/hgvm-ha/apk-a.tgz
# Trong gói: apk-build-only.sh, base.sha (6 tệp GỐC = bản đang phát hành), new.sha (6 tệp sửa), patch/<đường dẫn>.
set -euo pipefail
SRC=${SRC:-$HOME/hgvm-yt/src}; COMMIT=${COMMIT:-fc07aa3}; OUT=${OUT:-$HOME/hgvm-ha/apk-a.tgz}
FILES="android-phone/app/build.gradle.kts android-phone/app/src/main/java/vn/hgvm/phone/MainActivity.kt
android-phone/app/src/main/java/vn/hgvm/phone/PlayerActivity.kt android-tv/app/build.gradle.kts
android-tv/app/src/main/java/vn/hgvm/tv/MainActivity.kt android-tv/app/src/main/java/vn/hgvm/tv/PlayerActivity.kt"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir -p "$T/apk-a/patch"
cp "$(dirname "$0")/apk-build-only.sh" "$T/apk-a/"
for f in $FILES; do
  echo "$(git -C "$SRC" show "$COMMIT~1:$f" | sha256sum | cut -c1-64)  $f" >> "$T/apk-a/base.sha"
  mkdir -p "$T/apk-a/patch/$(dirname "$f")"; git -C "$SRC" show "$COMMIT:$f" > "$T/apk-a/patch/$f"
  echo "$(sha256sum < "$T/apk-a/patch/$f" | cut -c1-64)  $f" >> "$T/apk-a/new.sha"
done
mkdir -p "$(dirname "$OUT")"; tar -czf "$OUT" -C "$T" apk-a
echo "$OUT $(sha256sum < "$OUT" | cut -c1-16)"; tar -tzf "$OUT" | grep -v '/$'
