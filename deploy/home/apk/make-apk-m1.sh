#!/usr/bin/env bash
# CHẠY TRÊN .178: gói M1 app ĐT 0.9.21 (nhánh src app-m1, commit 86d664b) -> ~/hgvm-ha/apk-m1.tgz.
# 86d664b = 081754c + mục Video: hàng Xem tiếp, Y0 bỏ tên/logo thương hiệu (MainActivity/PlayerActivity/Sections/Ui/YouTube).
# 081754c = 06c4211 (mục + HOMES + token) + 85854f3 (HTTP tới .244) + mục Phim chỉ hiện phim (Models/Ui).
# Y1–Y2 (0.9.22, 06/12): COMMIT=aebbdb3 NAME=apk-y2 (nhánh app-y2; thêm tệp mới YtTabs.kt – không có ở BASE).
# Cây mã trên home = bản 0.9.19 = src 19d8e2f (đã đối chiếu sha 05/12) -> gói gồm sửa A + M1. Không có tệp app TV.
set -euo pipefail
D=android-phone/app/src/main/java/vn/hgvm/phone
COMMIT=${COMMIT:-86d664b} BASE=19d8e2f NAME=${NAME:-apk-m1} OUT=${OUT:-$HOME/hgvm-ha/$NAME.tgz} \
FILES="android-phone/app/build.gradle.kts $D/MainActivity.kt $D/PlayerActivity.kt $D/Net.kt $D/YouTube.kt $D/Sections.kt \
$D/Models.kt $D/Ui.kt $D/YtTabs.kt android-phone/app/src/main/res/xml/network_security_config.xml" \
  exec bash "$(dirname "$0")/make-apk-bundle.sh"
