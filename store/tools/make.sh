#!/bin/zsh
# Regenerates the Glycosport logo set and app icons (macOS, Swift toolchain).
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
swiftc -O store/tools/logo.swift -o $T/logo
$T/logo store/logo/glycosport-round.png 2048 2048 lockup circle white 0.56
$T/logo store/logo/glycosport-square.png 2048 2048 lockup rect white 0.6
$T/logo store/logo/glycosport-vertical.png 2048 3000 lockup rect white 0.84
$T/logo store/logo/glycosport-mark.png 2048 2048 icon none white 1
$T/logo ios/App/Glycosport/Assets.xcassets/AppIcon.appiconset/AppIcon.png 1024 1024 icon opaque white 1
$T/logo store/app-store-icon-1024.png 1024 1024 icon opaque white 1
$T/logo store/play-icon-512.png 512 512 icon opaque white 1
# Web: a round white favicon, and a white square for iPhone home screens (iOS rounds it itself).
$T/logo web/img/icon-32.png 32 32 icon circle ink 1.25
$T/logo web/img/icon-180.png 180 180 icon opaque ink 1
for d in mdpi:108 hdpi:162 xhdpi:216 xxhdpi:324 xxxhdpi:432; do
  $T/logo android/app/src/main/res/mipmap-${d%%:*}/ic_launcher_foreground.png ${d##*:} ${d##*:} icon none white 0.76
done
