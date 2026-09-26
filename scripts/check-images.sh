#!/bin/sh
# Fail the build if source code references an image under mobileApp/images
# (as an S3 URL or a /static/ path) that is not in the given image directories.
# Usage: check-images.sh <repo root> <images dir>...
set -eu
ROOT="$1"; shift
refs=$(mktemp); have=$(mktemp)
trap 'rm -f "$refs" "$have"' EXIT

{ grep -rhoE \
    --include='*.js' --include='*.vue' --include='*.json' --include='*.styl' \
    --include='*.scss' --include='*.html' --include='*.css' \
    --exclude-dir=node_modules --exclude-dir=public --exclude-dir=dist \
    "(habitica-assets\.s3\.amazonaws\.com|/static)/mobileApp/images/[A-Za-z0-9_.-]+\.(png|gif)" \
    "$ROOT/website" || true; } | sed 's#.*/##' | sort -u > "$refs"

# Images referenced only as sprite class names are listed explicitly.
grep -vE '^(#|$)' "$(dirname "$0")/required-images.txt" | sort -u >> "$refs"
sort -u -o "$refs" "$refs"

for d in "$@"; do
  find "$d" \( -iname '*.png' -o -iname '*.gif' \) -exec basename {} \;
done | sort -u > "$have"

# Every Mount_Icon_X.png needs a stable_Mount_Icon_X.png (used as a class name
# `stable_Mount_Icon_${key}` in the client, so not detectable as a URL).
grep '^Mount_Icon_' "$have" | sed 's/^/stable_/' >> "$refs"
sort -u -o "$refs" "$refs"

missing=$(comm -23 "$refs" "$have")
if [ -n "$missing" ]; then
  echo "ERROR: referenced images are missing from habitica-images and habitica-images-missing:" >&2
  echo "$missing" | sed 's/^/  /' >&2
  echo "Add them to habitica-images-missing/ (same layout as habitica-images)." >&2
  exit 1
fi
echo "Image check passed: $(wc -l < "$refs") referenced images present."
