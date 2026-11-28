#!/bin/zsh
# 打包 PointsBar 发布件：universal .app → zip + dmg + SHA256SUMS
#
# 用法：
#   VERSION=1.2.0 ./scripts/package.sh
#   VERSION=1.2.0 SIGN_IDENTITY="Developer ID Application: XXX (TEAMID)" ./scripts/package.sh
#
# 可选环境变量：
#   VERSION            版本号（默认取 Info.plist 现值）
#   BUILD_NUMBER       构建号，默认当前时间戳
#   SIGN_IDENTITY      签名证书；缺省 ad-hoc
#   APPLE_ID / APPLE_TEAM_ID / APPLE_APP_PASSWORD
#                      三者齐备才做公证（notarize），否则跳过
#   SKIP_DMG=1         只出 zip（hdiutil 在部分环境不可用）
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="PointsBar"
APP="build/${APP_NAME}.app"
DIST="dist"

VERSION="${VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(date +%Y%m%d%H%M)}"
export VERSION BUILD_NUMBER

echo "==> 编译（universal, version=${VERSION}, build=${BUILD_NUMBER}, sign=${SIGN_IDENTITY:--}）"
./build.sh

# ---------- 校验 ----------
echo "==> 校验产物"
plutil -lint "$APP/Contents/Info.plist" >/dev/null
ARCHS_ALL="$(lipo -archs "$APP/Contents/MacOS/${APP_NAME}")"
echo "    archs: $ARCHS_ALL"
for want in arm64 x86_64; do
  case " $ARCHS_ALL " in
    *" $want "*) ;;
    *) echo "缺少架构 $want，构建失败"; exit 1 ;;
  esac
done
codesign --verify --deep --strict "$APP" && echo "    codesign: ok"

STAMPED="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
if [ "$STAMPED" != "$VERSION" ]; then
  echo "版本号注入失败：包装里是 $STAMPED，期望 $VERSION"; exit 1
fi
echo "    version: $STAMPED (build $BUILD_NUMBER)"

# ---------- 打包 ----------
rm -rf "$DIST"
mkdir -p "$DIST"

echo "==> 生成 zip"
# ditto 而非 zip：保留可执行权限与符号链接；
# --norsrc/--noextattr/--noqtn 去掉扩展属性（隔离属性、Finder 标签），否则包里会多出 ._ 幽灵文件
ditto -c -k --keepParent --norsrc --noextattr --noqtn "$APP" "$DIST/${APP_NAME}-${VERSION}.zip"

if [ "${SKIP_DMG:-0}" != "1" ]; then
  echo "==> 生成 dmg"
  STAGE="$(mktemp -d)/dmg"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"   # 拖拽安装的落点
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO \
    -quiet "$DIST/${APP_NAME}-${VERSION}.dmg"
  rm -rf "$(dirname "$STAGE")"
  [ -n "${SIGN_IDENTITY:-}" ] && [ "${SIGN_IDENTITY:--}" != "-" ] \
    && codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DIST/${APP_NAME}-${VERSION}.dmg"
fi

# ---------- 公证（可选） ----------
if [ -n "${APPLE_ID:-}" ] && [ -n "${APPLE_TEAM_ID:-}" ] && [ -n "${APPLE_APP_PASSWORD:-}" ] \
   && [ -n "${SIGN_IDENTITY:-}" ] && [ "${SIGN_IDENTITY:--}" != "-" ]; then
  echo "==> 公证"
  xcrun notarytool submit "$DIST/${APP_NAME}-${VERSION}.dmg" \
    --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" \
    --password "$APPLE_APP_PASSWORD" --wait
  xcrun stapler staple "$DIST/${APP_NAME}-${VERSION}.dmg"
  echo "    公证完成，dmg 已 staple"
else
  echo "==> 跳过公证（未配置 Apple 凭据）"
fi

# ---------- 校验和 ----------
(cd "$DIST" && shasum -a 256 * > SHA256SUMS.txt)

echo
echo "==> 产物"
ls -lh "$DIST"
echo
cat "$DIST/SHA256SUMS.txt"
