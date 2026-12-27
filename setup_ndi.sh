#!/bin/bash
# Fetch the official NDI Runtime for Mac and extract the universal
# libndi.dylib (x86_64 + arm64) into vendor/.
set -euo pipefail
cd "$(dirname "$0")"

TMP="$(mktemp -d /tmp/pptndi-ndi-setup.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

URL="https://downloads.ndi.tv/SDK/NDI_SDK_Mac/libNDI_for_Mac.pkg"
echo "==> 下载 NDI Runtime for Mac: $URL"
curl -fL --max-time 300 "$URL" -o "$TMP/libNDI_for_Mac.pkg"

echo "==> 展开 pkg"
pkgutil --expand "$TMP/libNDI_for_Mac.pkg" "$TMP/expanded"
mkdir -p "$TMP/payload"
gzip -dc "$TMP/expanded/libNDIComponent.pkg/Payload" > "$TMP/payload_raw"
(cd "$TMP/payload" && cpio -idm < "$TMP/payload_raw" 2>/dev/null)

mkdir -p vendor
cp "$TMP/payload/libndi.dylib" vendor/libndi.dylib
cp "$TMP/payload/libndi_licenses.txt" vendor/libndi_licenses.txt
echo "==> 完成"
lipo -info vendor/libndi.dylib
