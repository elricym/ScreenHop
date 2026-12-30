#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
cc -std=c11 -Wall -Wextra -Werror Tests/test.c -lm -o build/tests
build/tests
OUT=build/ScreenHop.app
mkdir -p "$OUT/Contents/"{MacOS,Resources}
cp Resources/Info.plist "$OUT/Contents/"
cp Resources/ScreenHop.icns "$OUT/Contents/Resources/"
FLAGS=(-mmacosx-version-min=14.0 -fobjc-arc -fblocks -O2 -Wall -Wextra -Wno-deprecated-declarations)
LIBS=(-framework Cocoa -framework ApplicationServices -framework Carbon -framework ScreenCaptureKit -framework ServiceManagement -framework CoreGraphics -framework QuartzCore)
BIN="$OUT/Contents/MacOS/ScreenHop"
if [[ $(uname) == Darwin ]]; then
  xcrun clang "${FLAGS[@]}" Tests/preview.m Sources/PreviewCache.m -framework Cocoa -framework CoreGraphics -o build/test-previews
  build/test-previews
  xcrun clang "${FLAGS[@]}" -arch arm64 -arch x86_64 Sources/*.m "${LIBS[@]}" -o "$BIN"
  codesign --force --sign "${IDENTITY:--}" "$OUT"
  codesign --verify --strict --verbose "$OUT"
  ditto -c -k --keepParent "$OUT" build/ScreenHop.zip
else
  : "${SDKROOT:?Set SDKROOT to a macOS 14+ SDK}"
  for arch in arm64 x86_64; do
    clang -target "$arch-apple-macos14" -isysroot "$SDKROOT" -fuse-ld=lld "${FLAGS[@]}" Sources/*.m "${LIBS[@]}" -o "build/$arch"
  done
  llvm-lipo -create build/{arm64,x86_64} -output "$BIN"
  chmod 755 "$BIN"
  rcodesign sign "$OUT"
  python3 Tests/verify_bundle.py "$OUT"
  chmod -R a+rX "$OUT"
  (cd build && zip -qr -FS ScreenHop.zip ScreenHop.app)
fi
echo "Built $OUT"
