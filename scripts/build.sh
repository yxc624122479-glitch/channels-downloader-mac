#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/dist"
app="$out/视频号下载器.app"
arch="$(uname -m)"
case "$arch" in
    arm64|x86_64) ;;
    *) printf '不支持的构建架构：%s\n' "$arch" >&2; exit 1 ;;
esac

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$root/.build/module-cache"
cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/Downloader.icns" "$app/Contents/Resources/Downloader.icns"
xcrun swiftc -module-cache-path "$root/.build/module-cache" \
    -O -target "$arch-apple-macos13.0" "$root/Sources/main.swift" \
    -o "$app/Contents/MacOS/ChannelsDownloader"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

printf '构建完成：%s\n' "$app"
