#!/bin/zsh
# 卸载开机自启
PLIST="$HOME/Library/LaunchAgents/cn.local.integra.bar.plist"
launchctl unload "$PLIST" 2>/dev/null || true
rm -f "$PLIST"
pkill -f "MacOS/PointsBar" 2>/dev/null || true
pkill -f "MacOS/IntegraBar" 2>/dev/null || true
echo "已移除开机自启"
