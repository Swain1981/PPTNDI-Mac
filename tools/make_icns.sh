#!/bin/bash
# Convert a 512x512+ PNG into resources/AppIcon.icns via macOS iconutil.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="${1:-}"
if [ -z "$SRC" ]; then
  echo "用法: $0 <icon.png>" >&2
  exit 1
fi

TMP="$(mktemp -d /tmp/pptndi-iconset.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"

sizes=(
  "16:icon_16x16.png"
  "32:icon_16x16@2x.png"
  "32:icon_32x32.png"
  "64:icon_32x32@2x.png"
  "128:icon_128x128.png"
  "256:icon_128x128@2x.png"
  "256:icon_256x256.png"
  "512:icon_256x256@2x.png"
  "512:icon_512x512.png"
  "1024:icon_512x512@2x.png"
)
for entry in "${sizes[@]}"; do
  px="${entry%%:*}"
  name="${entry#*:}"
  sips -z "$px" "$px" "$SRC" --out "$ICONSET/$name" >/dev/null
done

mkdir -p resources
iconutil -c icns "$ICONSET" -o resources/AppIcon.icns
echo "==> 已生成 resources/AppIcon.icns"
ls -lh resources/AppIcon.icns
