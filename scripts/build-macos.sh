#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD="$PWD/build"
mkdir -p "$BUILD/cache"
APP="$BUILD/SpaceSweep.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/LICENSE.txt"
for ARCH in arm64 x86_64; do
  swiftc -module-cache-path "$BUILD/cache" -target "$ARCH-apple-macosx12.0" -framework AppKit Sources/Scanner.swift Sources/main.swift -o "$BUILD/SpaceSweep-$ARCH"
done
lipo -create "$BUILD/SpaceSweep-arm64" "$BUILD/SpaceSweep-x86_64" -output "$APP/Contents/MacOS/SpaceSweep"
xattr -cr "$APP"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
