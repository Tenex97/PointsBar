#!/bin/zsh
# 构建 PointsBar（通用二进制：Apple Silicon + Intel）
set -e
cd "$(dirname "$0")"

APP_NAME="PointsBar"
BIN_NAME="PointsBar"
OUT="build/${APP_NAME}.app"
ARCHS=(arm64 x86_64)

rm -rf build/bin
mkdir -p build/bin
for ARCH in $ARCHS; do
  echo "compiling ${ARCH}…"
  swiftc -O -target "${ARCH}-apple-macos12.0" \
    Sources/Core.swift Sources/Billing.swift Sources/Demo.swift Sources/UI.swift Sources/main.swift \
    -o "build/bin/${BIN_NAME}-${ARCH}"
done
lipo -create -output "build/${BIN_NAME}" build/bin/${BIN_NAME}-*

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp "build/${BIN_NAME}" "$OUT/Contents/MacOS/${BIN_NAME}"
cp Info.plist "$OUT/Contents/Info.plist"
if [ -f "AppIcon.icns" ]; then
  cp AppIcon.icns "$OUT/Contents/Resources/AppIcon.icns"
fi

# 版本号注入：必须在签名之前写，签完再改 Info.plist 会让签名失效
if [ -n "${VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "$OUT/Contents/Info.plist"
fi
if [ -n "${BUILD_NUMBER:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "$OUT/Contents/Info.plist"
fi

# 签名：默认 ad-hoc（本机/未签名发布即可用）；设置 SIGN_IDENTITY 则用 Developer ID 并开启 hardened runtime
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
SIGN_ARGS=(--force --sign "$SIGN_IDENTITY")
if [ "$SIGN_IDENTITY" != "-" ]; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi
codesign "${SIGN_ARGS[@]}" "$OUT" 2>/dev/null || true

echo "built: $OUT"
lipo -info "build/${BIN_NAME}"
