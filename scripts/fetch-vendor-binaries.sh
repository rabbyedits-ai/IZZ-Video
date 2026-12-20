#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BIN_DIR="$ROOT_DIR/Vendor/bin"
TMP_DIR="$ROOT_DIR/Vendor/tmp"

mkdir -p "$BIN_DIR" "$TMP_DIR"
cd "$TMP_DIR"

echo "▶ Downloading standalone Universal yt-dlp_macos..."
curl -fSL "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos" -o "$BIN_DIR/yt-dlp"

echo "▶ Downloading static ffmpeg (arm64 + x86_64)..."
curl -fSL "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/ffmpeg.zip" -o ffmpeg-arm64.zip
curl -fSL "https://ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffmpeg.zip" -o ffmpeg-amd64.zip
unzip -q -o ffmpeg-arm64.zip -d ffmpeg_arm64
unzip -q -o ffmpeg-amd64.zip -d ffmpeg_amd64
lipo -create ffmpeg_arm64/ffmpeg ffmpeg_amd64/ffmpeg -output "$BIN_DIR/ffmpeg"

echo "▶ Downloading static ffprobe (arm64 + x86_64)..."
curl -fSL "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/ffprobe.zip" -o ffprobe-arm64.zip
curl -fSL "https://ffmpeg.martin-riedl.de/redirect/latest/macos/amd64/release/ffprobe.zip" -o ffprobe-amd64.zip
unzip -q -o ffprobe-arm64.zip -d ffprobe_arm64
unzip -q -o ffprobe-amd64.zip -d ffprobe_amd64
lipo -create ffprobe_arm64/ffprobe ffprobe_amd64/ffprobe -output "$BIN_DIR/ffprobe"

echo "▶ Downloading Deno JS runtime (arm64 + x86_64)..."
curl -fSL "https://github.com/denoland/deno/releases/latest/download/deno-aarch64-apple-darwin.zip" -o deno-arm64.zip
curl -fSL "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-apple-darwin.zip" -o deno-x64.zip
unzip -q -o deno-arm64.zip -d deno_arm64
unzip -q -o deno-x64.zip -d deno_x64
lipo -create deno_arm64/deno deno_x64/deno -output "$BIN_DIR/deno"

chmod +x "$BIN_DIR"/*
xattr -cr "$BIN_DIR"/* || true
rm -rf "$TMP_DIR"

echo "✓ Bundled standalone Universal binaries ready in $BIN_DIR:"
file "$BIN_DIR"/*
