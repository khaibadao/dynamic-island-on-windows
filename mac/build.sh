#!/bin/bash
# Builds Dynamic Island for Mac on this Mac and puts it in /Applications.
# Needs Apple's command line tools once:  xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(tr -d '[:space:]' < VERSION)

echo "→ Đang build Dynamic Island $VERSION cho Mac…"
swift build -c release

APP=build/DynamicIsland.app
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/DynamicIsland" "$APP/Contents/MacOS/DynamicIsland"
sed "s/__VERSION__/$VERSION/g" Support/Info.plist > "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"

# Replace a running / installed copy
pkill -x DynamicIsland 2>/dev/null || true
rm -rf /Applications/DynamicIsland.app
cp -R "$APP" /Applications/
open /Applications/DynamicIsland.app
echo "✓ Xong! Dynamic Island đang chạy. Đưa chuột lên tai thỏ để mở."
