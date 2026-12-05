#!/usr/bin/env bash
# CHẠY TRÊN .178: gói các file mã đổi từ bản chụp (750575e) tới HEAD + bảng sha256 của bản chụp (để home tự kiểm
# không lệch) -> ~/hgvm-yt/deploy/home/out/code-<commit>.tgz. Không gồm tests, __pycache__, dữ liệu, .env.
set -euo pipefail
S=/home/vuminh/hgvm-yt/src; O=/home/vuminh/hgvm-yt/deploy/home/out; BASE=${BASE:-750575e}   # bản đang chạy trên home (sau H-3: a71652f)
cd "$S"; [ -z "$(git status --porcelain)" ] || { echo "src có thay đổi chưa commit – commit trước"; exit 1; }
H=$(git rev-parse --short HEAD); T=$(mktemp -d); mkdir -p "$O"
git diff --name-only --diff-filter=AM $BASE HEAD | grep -Ev '^tests/|__pycache__|\.pyc$|^\.gitignore$' > "$T/files.txt"
git diff --name-only --diff-filter=D $BASE HEAD | grep -Ev '__pycache__|\.pyc$' > "$T/deleted.txt" || true
[ ! -s "$T/deleted.txt" ] || { echo "có file bị xoá so với bản chụp – xử lý tay:"; cat "$T/deleted.txt"; exit 1; }
mkdir "$T/new" "$T/base"
git archive HEAD $(cat "$T/files.txt") | tar -x -C "$T/new"
# sha256 bản chụp của các file sẽ thay (file mới thêm: phải CHƯA có trên home)
while read -r f; do
  if git cat-file -e "$BASE:$f" 2>/dev/null; then echo "$(git show "$BASE:$f" | sha256sum | cut -d' ' -f1)  $f"; else echo "NEW  $f"; fi
done < "$T/files.txt" > "$T/base.sha"
echo "$H" > "$T/commit"
tar -czf "$O/code-$H.tgz" -C "$T" new files.txt base.sha commit
rm -rf "$T"; sha256sum "$O/code-$H.tgz"; tar -tzf "$O/code-$H.tgz" | grep -c '^new/.*[^/]$' | xargs echo "số file:"
