#!/bin/zsh
# 安装并注册开机自启（当前用户，无需 root）
set -e
cd "$(dirname "$0")"

SRC="$(pwd)/build/PointsBar.app"
DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/PointsBar.app"
# 兼容旧版本目录名
LEGACY1="$DEST_DIR/IntegraBar.app"
LEGACY2="$DEST_DIR/积分状态栏.app"
PLIST="$HOME/Library/LaunchAgents/cn.local.integra.bar.plist"
UID_NUM="$(id -u)"

if [ ! -x "$SRC/Contents/MacOS/PointsBar" ]; then
  echo "未找到构建产物，先执行 ./build.sh"
  exit 1
fi

pkill -f "MacOS/PointsBar" 2>/dev/null || true
pkill -f "MacOS/IntegraBar" 2>/dev/null || true
mkdir -p "$DEST_DIR" "$HOME/Library/LaunchAgents"
rm -rf "$DEST" "$LEGACY1" "$LEGACY2"
cp -R "$SRC" "$DEST"

cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>cn.local.integra.bar</string>
    <key>ProgramArguments</key>
    <array>
        <string>${DEST}/Contents/MacOS/PointsBar</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
</dict>
</plist>
PLISTEOF

launchctl bootout "gui/${UID_NUM}" "$PLIST" 2>/dev/null || true
if launchctl bootstrap "gui/${UID_NUM}" "$PLIST" 2>/dev/null; then
  echo "已注册开机自启：$PLIST"
else
  echo "LaunchAgent 注册失败，改为直接启动（下次登录需手动打开）"
  open "$DEST"
fi
