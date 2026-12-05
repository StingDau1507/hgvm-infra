#!/usr/bin/env bash
# CHẠY TRÊN .178: gói M1 app ĐT 0.9.21 (nhánh src app-m1, commit 06c4211) -> ~/hgvm-ha/apk-m1.tgz.
# Cây mã trên home = bản 0.9.19 = src 19d8e2f (đã đối chiếu sha 05/12) -> gói gồm sửa A + M1. Không có tệp app TV.
set -euo pipefail
D=android-phone/app/src/main/java/vn/hgvm/phone
COMMIT=${COMMIT:-06c4211} BASE=19d8e2f NAME=apk-m1 OUT=$HOME/hgvm-ha/apk-m1.tgz \
FILES="android-phone/app/build.gradle.kts $D/MainActivity.kt $D/PlayerActivity.kt $D/Net.kt $D/YouTube.kt $D/Sections.kt" \
  exec bash "$(dirname "$0")/make-apk-bundle.sh"
