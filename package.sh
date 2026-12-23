#!/bin/bash
# Build the Apple silicon release in a new directory. Never overwrite a release.
set -euo pipefail
umask 077
cd "$(dirname "$0")"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Expected a numeric x.y.z version in Info.plist" >&2
    exit 1
fi
out="${1:-dist/$version}"
name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleName' Info.plist)
stem="XiuXiXiuXi-$version-arm64"
if [[ -e "$out" || -L "$out" ]]; then
    echo "Choose a new output directory. Already exists: $out" >&2
    exit 1
fi
export COPYFILE_DISABLE=1
tmp="$(mktemp -d -t XiaoXieRelease)"
trap 'rm -rf "$tmp"' EXIT
./build.sh "$tmp/volume"
app="$tmp/volume/$name.app"
chmod -R u=rwX,go=rX "$app"
codesign --verify --deep --strict "$app"
cmp LICENSE "$app/Contents/Resources/LICENSE"
[[ "$(lipo -archs "$app/Contents/MacOS/XiaoXie")" == arm64 ]]

ditto -c -k --keepParent --norsrc --noextattr --noacl "$app" "$tmp/$stem.zip"
unzip -tq "$tmp/$stem.zip"
ditto -x -k "$tmp/$stem.zip" "$tmp/unpacked"
diff -qr "$app" "$tmp/unpacked/$name.app"
codesign --verify --deep --strict "$tmp/unpacked/$name.app"

ln -s /Applications "$tmp/volume/Applications"
hdiutil create -quiet -volname "$name" -format UDZO -fs HFS+ \
    -srcfolder "$tmp/volume" "$tmp/$stem.dmg"
hdiutil verify -quiet "$tmp/$stem.dmg"
(
    cd "$tmp"
    shasum -a 256 "$stem.dmg" "$stem.zip" > SHA256SUMS.txt
)
mkdir -p "$(dirname "$out")"
mkdir "$out"
cp "$tmp/$stem.dmg" "$tmp/$stem.zip" "$tmp/SHA256SUMS.txt" "$out/"
(cd "$out" && shasum -a 256 -c SHA256SUMS.txt)
echo "Created $out"
