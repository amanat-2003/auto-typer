#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/AutoTyper.app"
MIN_MACOS="13.0"
BUILD_TMP="$(mktemp -d)"
trap 'rm -rf "$BUILD_TMP"' EXIT

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$DIR/Info.plist" "$APP/Contents/Info.plist"

BIN_OUT="$APP/Contents/MacOS/AutoTyper"

if swiftc -O -swift-version 5 \
    -target "arm64-apple-macos${MIN_MACOS}" \
    -framework Cocoa \
    -framework ApplicationServices \
    -framework Carbon \
    "$DIR/main.swift" \
    -o "$BUILD_TMP/AutoTyper-arm64" 2>/dev/null && \
   swiftc -O -swift-version 5 \
    -target "x86_64-apple-macos${MIN_MACOS}" \
    -framework Cocoa \
    -framework ApplicationServices \
    -framework Carbon \
    "$DIR/main.swift" \
    -o "$BUILD_TMP/AutoTyper-x86_64" 2>/dev/null; then
  lipo -create -output "$BIN_OUT" \
    "$BUILD_TMP/AutoTyper-arm64" \
    "$BUILD_TMP/AutoTyper-x86_64"
  ARCH_LABEL="universal (arm64 + x86_64)"
else
  HOST_ARCH="$(uname -m)"
  swiftc -O -swift-version 5 \
    -target "${HOST_ARCH}-apple-macos${MIN_MACOS}" \
    -framework Cocoa \
    -framework ApplicationServices \
    -framework Carbon \
    "$DIR/main.swift" \
    -o "$BIN_OUT"
  ARCH_LABEL="${HOST_ARCH}"
fi

codesign --force --deep --sign - "$APP"
echo "Built: $APP ($ARCH_LABEL, macOS ${MIN_MACOS}+)"
