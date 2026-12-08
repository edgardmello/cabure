#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/raycast"
command -v npm >/dev/null || { echo 'Node.js 22 and npm are required.' >&2; exit 1; }
npm ci --no-audit --no-fund
npm run typecheck
INSTALLED="$HOME/.config/raycast/extensions/cabure"
# The extension was called oil-find before the rename; archive it so Raycast doesn't list both.
LEGACY="$HOME/.config/raycast/extensions/oil-find"
mkdir -p "$(dirname "$INSTALLED")"
WORK="$(mktemp -d "$(dirname "$INSTALLED")/.cabure-build.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
# Build before replacing anything; an explicit output also avoids stale commands/maps.
./node_modules/.bin/ray build -e dev -o "$WORK/cabure"
ARCHIVE="$ROOT/.local-archive/raycast/$(date +%Y%m%d-%H%M%S)-$$"
if [[ -e "$INSTALLED" ]]; then
    mkdir -p "$ARCHIVE"
    mv "$INSTALLED" "$ARCHIVE/cabure"
    printf 'Previous extension archived: %s\n' "$ARCHIVE"
fi
if [[ -e "$LEGACY" ]]; then
    mkdir -p "$ARCHIVE"
    mv "$LEGACY" "$ARCHIVE/oil-find"
    printf 'Old oil-find extension archived: %s\n' "$ARCHIVE"
fi
if ! mv "$WORK/cabure" "$INSTALLED"; then
    if [[ -d "$ARCHIVE/cabure" ]]; then mv "$ARCHIVE/cabure" "$INSTALLED"; fi
    exit 1
fi
printf '%s\n' 'Raycast extension installed. Run Search Files with Caburé in Raycast.'
