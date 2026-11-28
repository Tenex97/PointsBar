#!/bin/zsh
# 重新生成 README 里的面板截图。
#
# 用的是 Sources/Demo.swift 里的虚构数据（POINTSBAR_DEMO），
# 不会读本机 workbuddy.db / audit-log，也不会请求计费接口，
# 所以截图里不会出现真实余额、会话名或用量。
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/PointsBar.app"
OUT="/tmp/pointsbar-panel-$$.png"

echo "==> 编译"
./build.sh >/dev/null

echo "==> 渲染（2x）"
POINTSBAR_DEMO="$OUT" "$APP/Contents/MacOS/PointsBar" >/dev/null 2>&1 &
PID=$!
for _ in {1..40}; do
  [ -f "$OUT" ] && break
  sleep 0.3
done
wait $PID 2>/dev/null || true

if [ ! -f "$OUT" ]; then
  echo "渲染失败：没有生成 $OUT" >&2
  exit 1
fi

cp "$OUT" docs/panel.png
rm -f "$OUT"
echo "已更新 docs/panel.png"
sips -g pixelWidth -g pixelHeight docs/panel.png | tail -2
