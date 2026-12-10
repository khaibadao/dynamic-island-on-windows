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

# Helper that reads "now playing" from every app (Edge, Chrome, YouTube…). Needs cmake
# (brew install cmake); without it the app still works, but only with Spotify / Apple Music.
if command -v cmake >/dev/null; then
  MRA=.build/mediaremote-adapter
  [ -d "$MRA" ] || git clone -q https://github.com/ungive/mediaremote-adapter.git "$MRA"
  (cd "$MRA" && git fetch -q && git checkout -q 9e9dcbe4f05e322a35e818c256b3e960c3a74f28 && cmake -S . -B build >/dev/null && cmake --build build >/dev/null)
  mkdir -p "$APP/Contents/Frameworks"
  cp -R "$MRA/build/MediaRemoteAdapter.framework" "$APP/Contents/Frameworks/"
  cp "$MRA/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/"
  cp "$MRA/LICENSE" "$APP/Contents/Resources/mediaremote-adapter-LICENSE.txt"
else
  echo "  (không có cmake: bỏ qua phần đọc nhạc từ trình duyệt)"
fi
codesign --force --deep --sign - "$APP"

# Replace a running / installed copy
pkill -x DynamicIsland 2>/dev/null || true
rm -rf /Applications/DynamicIsland.app
cp -R "$APP" /Applications/
open /Applications/DynamicIsland.app
echo "✓ Xong! Dynamic Island đang chạy. Đưa chuột lên tai thỏ để mở."
