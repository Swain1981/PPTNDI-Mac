#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="build/PPTNDI-Mac.app"
VERSION="$(tr -d '[:space:]' < VERSION)"
echo "==> 版本 $VERSION"
rm -rf "$APP" build/obj
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Resources" build/obj

SOURCES=(Sources/App/*.m Sources/CNDI/ndi_bridge.c)
FRAMEWORKS=(-framework AppKit -framework Foundation -framework UniformTypeIdentifiers -framework CoreImage)

build_arch() {
  local arch="$1"
  echo "==> 编译 $arch"
  clang -O2 -fobjc-arc -arch "${arch}" -target "${arch}-apple-macos12.0" \
    "${FRAMEWORKS[@]}" "${SOURCES[@]}" -o "build/PPTNDI-Mac-${arch}"
}

build_arch arm64
build_arch x86_64

lipo -create -output "$APP/Contents/MacOS/PPTNDI-Mac" \
  build/PPTNDI-Mac-arm64 build/PPTNDI-Mac-x86_64
cp vendor/libndi.dylib "$APP/Contents/Frameworks/libndi.dylib"
cp vendor/libndi_licenses.txt "$APP/Contents/Resources/libndi_licenses.txt"
cp resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>PPT-NDI Mac</string>
  <key>CFBundleDisplayName</key><string>PPT-NDI Mac</string>
  <key>CFBundleIdentifier</key><string>local.pptndi.mac</string>
  <key>CFBundleExecutable</key><string>PPTNDI-Mac</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>__VERSION__</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

sed -i '' "s/__VERSION__/${VERSION}/g" "$APP/Contents/Info.plist"

codesign --force --deep --sign - "$APP" 2>/dev/null || true
echo "==> 完成：$APP"
lipo -info "$APP/Contents/MacOS/PPTNDI-Mac"
lipo -info "$APP/Contents/Frameworks/libndi.dylib"
