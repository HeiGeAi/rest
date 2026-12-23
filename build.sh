#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
source Tools/macos-sdk.sh
out="${1:-build}"
name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' Info.plist)
if [[ -z "$name" || "$name" == */* || "$name" != "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' Info.plist)" ]]; then
    echo "Expected one valid app name in Info.plist" >&2
    exit 1
fi
bundle="$out/$name.app"
if [[ -e "$bundle" || -L "$bundle" ]]; then
 echo "构建目录中已有成品，请选择新目录。"; exit 1
fi
export COPYFILE_DISABLE=1
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Info.plist "$bundle/Contents/"
cp LICENSE "$bundle/Contents/Resources/"
cp Assets/AppIcon.icns "$bundle/Contents/Resources/"
cp Assets/mimi.png "$bundle/Contents/Resources/"
mkdir "$bundle/Contents/Resources/咪咪.codex-pet"
cp "Assets/咪咪.codex-pet/pet.json" "Assets/咪咪.codex-pet/spritesheet.webp" "$bundle/Contents/Resources/咪咪.codex-pet/"
swiftc -sdk "$SDKROOT" -O -whole-module-optimization -swift-version 5 -target arm64-apple-macosx14.0 -module-name XiaoXie Sources/*.swift -o "$bundle/Contents/MacOS/XiaoXie"
codesign --sign - --options runtime --timestamp=none "$bundle"
codesign --verify --strict --verbose=2 "$bundle"
plutil -lint "$bundle/Contents/Info.plist"
