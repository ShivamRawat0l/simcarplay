#!/bin/zsh
# Builds the simcarplay helpers from source with the selected Xcode (xcode-select -p).
# Rerun after updating Xcode.
set -euo pipefail
ROOT=${0:A:h}
SRC=$ROOT/src
OUT=$ROOT/build
rm -rf "$OUT"; mkdir -p "$OUT"

echo "Using $(xcodebuild -version | head -1) at $(xcode-select -p)"

# 1. Host helper (macOS)
xcrun clang -fobjc-arc -O2 -framework Foundation "$SRC/simcarplayctl.m" -o "$OUT/simcarplayctl"

# 2. CarPlay Viewer.app (macOS)
APP="$OUT/CarPlay Viewer.app"
mkdir -p "$APP/Contents/MacOS"
xcrun clang -fobjc-arc -O2 -framework AppKit "$SRC/CarPlayViewer.m" -o "$APP/Contents/MacOS/CarPlayViewer"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.simcarplay.viewer</string>
  <key>CFBundleName</key><string>CarPlay Viewer</string>
  <key>CFBundleExecutable</key><string>CarPlayViewer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
EOF

# 3. cpfix.dylib (runs inside the iOS simulator)
SIMSDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator clang -target arm64-apple-ios26.0-simulator -isysroot "$SIMSDK" \
  -fobjc-arc -O2 -dynamiclib -framework Foundation "$SRC/cpfix.m" -o "$OUT/cpfix.dylib"

codesign -s - -f "$OUT/simcarplayctl" "$APP" "$OUT/cpfix.dylib" >/dev/null 2>&1
echo "Built into $OUT"
