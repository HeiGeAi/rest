#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")"
tmp="$(mktemp -d -t MimiFrames)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p Checks
source Tools/macos-sdk.sh
swiftc -whole-module-optimization -Onone -swift-version 5 -target arm64-apple-macosx14.0 -sdk "$SDKROOT" -D TESTING \
    Sources/*.swift Tests/MimiPreview.swift Tests/MimiStrollPreview.swift Tests/MimiDeskPreview.swift Tests/PondPreview.swift -o "$tmp/MimiPreview"
render_preview() {
    local name="$1"
    shift
    "$tmp/MimiPreview" "$@" | ffmpeg -nostdin -v error -f image2pipe -framerate 30 -vcodec png -i pipe:0 \
        -an -pix_fmt yuv420p -c:v libx264 -threads 3 -crf 16 -movflags +faststart "$tmp/$name.mp4"
    ffmpeg -nostdin -v error -xerror -i "$tmp/$name.mp4" -f null -
    ffprobe -v error -select_streams v:0 -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$tmp/$name.mp4"
    mv "$tmp/$name.mp4" "Checks/$name.mp4"
}
render_preview 咪咪起身提醒 stand
render_preview 咪咪桌面助手 desk
render_preview 咪咪散步 stroll
render_preview 咪咪手势演示 gestures
render_preview 咪咪动作预览
"$tmp/MimiPreview" pond "$tmp" | ffmpeg -nostdin -v error -f image2pipe -framerate 30 -vcodec png -i pipe:0 \
    -an -pix_fmt yuv420p -c:v libx264 -threads 3 -crf 16 -movflags +faststart "$tmp/pond.mp4"
ffmpeg -nostdin -v error -i "$tmp/pond.mp4" -f s16le -ar 44100 -ac 1 -i "$tmp/game.pcm" \
    -c:v copy -c:a aac -b:a 128k -movflags +faststart "$tmp/咪咪捞月.mp4"
ffmpeg -nostdin -v error -xerror -i "$tmp/咪咪捞月.mp4" -f null -
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,duration,nb_frames "$tmp/咪咪捞月.mp4"
mv "$tmp/咪咪捞月.mp4" "Checks/咪咪捞月.mp4"
