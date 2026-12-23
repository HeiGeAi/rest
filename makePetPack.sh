#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
source Tools/macos-sdk.sh
tmp="$(mktemp -d -t XiaoXiePet)"
trap 'rm -rf "$tmp"' EXIT
swiftc -sdk "$SDKROOT" -swift-version 5 -target arm64-apple-macosx14.0 -whole-module-optimization \
    -Onone -warnings-as-errors -D TESTING Sources/*.swift Tests/MimiPetPack.swift -o "$tmp/render"
"$tmp/render" "$tmp"
cwebp -lossless -m 6 -quiet "$tmp/sheet.png" -o "$tmp/spritesheet.webp"
swift -sdk "$SDKROOT" Tests/VerifyPetPack.swift "$tmp"
mkdir -p "Assets/咪咪.codex-pet"
cp "$tmp/pet.json" "$tmp/spritesheet.webp" "Assets/咪咪.codex-pet/"
