#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIGURATION="${CONFIGURATION:-Debug}"
BUILD_DIR="$ROOT/build/$CONFIGURATION"

IME_SOURCE="$BUILD_DIR/InputMethod.bundle"
SETTINGS_SOURCE="$BUILD_DIR/InputMethodSettings.app"
MENUBAR_SOURCE="$BUILD_DIR/MenuBarApp.app"

APPS_DEST="$HOME/Applications"
IME_DEST="$HOME/Library/Input Methods/InputMethod.bundle"
SETTINGS_DEST="$APPS_DEST/InputMethodSettings.app"
MENUBAR_DEST="$APPS_DEST/MenuBarApp.app"

for source in "$IME_SOURCE" "$SETTINGS_SOURCE" "$MENUBAR_SOURCE"; do
  if [[ ! -e "$source" ]]; then
    echo "找不到构建产物：$source" >&2
    echo "请先以 CONFIGURATION=$CONFIGURATION 构建对应 target。" >&2
    exit 1
  fi
done

mkdir -p "$APPS_DEST" "$(dirname "$IME_DEST")"
rm -rf "$IME_DEST" "$SETTINGS_DEST" "$MENUBAR_DEST"

cp -R "$IME_SOURCE" "$IME_DEST"
cp -R "$SETTINGS_SOURCE" "$SETTINGS_DEST"
cp -R "$MENUBAR_SOURCE" "$MENUBAR_DEST"

xattr -cr "$IME_DEST" "$SETTINGS_DEST" "$MENUBAR_DEST"

open "$SETTINGS_DEST"
open "$MENUBAR_DEST"

echo "已安装输入法到 $IME_DEST"
echo "已安装设置 App 到 $SETTINGS_DEST"
echo "已安装菜单栏 App 到 $MENUBAR_DEST"
echo "请在 系统设置 → 键盘 → 输入法 中添加「InputMethod」输入源。"
