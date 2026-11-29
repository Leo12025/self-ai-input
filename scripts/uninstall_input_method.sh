#!/usr/bin/env bash
set -euo pipefail

APPS_DEST="$HOME/Applications"
IME_DEST="$HOME/Library/Input Methods/InputMethod.bundle"
SETTINGS_DEST="$APPS_DEST/InputMethodSettings.app"
MENUBAR_DEST="$APPS_DEST/MenuBarApp.app"

rm -rf "$IME_DEST" "$SETTINGS_DEST" "$MENUBAR_DEST"

echo "已卸载输入法：$IME_DEST"
echo "已卸载设置 App：$SETTINGS_DEST"
echo "已卸载菜单栏 App：$MENUBAR_DEST"
echo "如需彻底移除输入源，请在 系统设置 → 键盘 → 输入法 中删除「InputMethod」。"
