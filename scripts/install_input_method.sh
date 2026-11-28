#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIGURATION="${CONFIGURATION:-Debug}"
SOURCE="$ROOT/build/$CONFIGURATION/InputMethod.bundle"
DEST="$HOME/Library/Input Methods/InputMethod.bundle"

xcodebuild -project "$ROOT/InputMethodProduct.xcodeproj" \
  -target InputMethod \
  -configuration "$CONFIGURATION" \
  -destination 'generic/platform=macOS' \
  build

rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
cp -R "$SOURCE" "$DEST"

echo "已安装输入法到 $DEST"
echo "请在 系统设置 → 键盘 → 输入法 中添加「InputMethod」输入源。"
