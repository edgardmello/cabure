#!/usr/bin/env bash
# Renders Resources/icon-src/cabure-icon.svg into Resources/AppIcon.icns and
# Resources/icon-src/cabure-menubar.svg into Resources/MenuBarIcon.pdf.
# Needs rsvg-convert (brew install librsvg).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/Resources/icon-src/cabure-icon.svg"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
trap 'rm -rf "$(dirname "$ICONSET")"' EXIT

command -v rsvg-convert >/dev/null || { echo "rsvg-convert not found: brew install librsvg" >&2; exit 1; }

for size in 16 32 128 256 512; do
    rsvg-convert -w "$size" -h "$size" "$SOURCE" -o "$ICONSET/icon_${size}x${size}.png"
    rsvg-convert -w $((size * 2)) -h $((size * 2)) "$SOURCE" -o "$ICONSET/icon_${size}x${size}@2x.png"
done

iconutil -c icns "$ICONSET" -o "$ROOT/Resources/AppIcon.icns"
echo "icon: $ROOT/Resources/AppIcon.icns"

rsvg-convert -f pdf "$ROOT/Resources/icon-src/cabure-menubar.svg" -o "$ROOT/Resources/MenuBarIcon.pdf"
echo "menu bar icon: $ROOT/Resources/MenuBarIcon.pdf"
