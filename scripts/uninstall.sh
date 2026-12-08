#!/bin/bash
set -euo pipefail
[[ $# -eq 0 ]] || { printf '%s\n' 'Usage: scripts/uninstall.sh' >&2; exit 2; }

APP="/Applications/Caburé.app"
DOMAIN="com.edgardmello.local.cabure"
DATA=("$HOME/Library/Application Support/Cabure Local" "$HOME/Library/Caches/Cabure Local")

printf '%s\n' 'The following will be deleted:' "$APP" "${DATA[@]}" "Settings: $DOMAIN" \
    'Legacy authorization item: com.oiloil.find.trial'
read -r -p 'Continue? [y/N] ' confirmation
[[ "$confirmation" == y ]] || exit 0

if pgrep -x CabureApp >/dev/null; then
    osascript -e "quit app id \"$DOMAIN\"" &
    QUIT_REQUEST_PID=$!
    for ((attempt = 0; attempt < 50; attempt++)); do
        if ! pgrep -x CabureApp >/dev/null; then break; fi
        sleep 0.1
    done
    if kill -0 "$QUIT_REQUEST_PID" 2>/dev/null; then kill "$QUIT_REQUEST_PID" 2>/dev/null || true; fi
    wait "$QUIT_REQUEST_PID" 2>/dev/null || true
    if pgrep -x CabureApp >/dev/null; then
        printf '%s\n' 'Caburé did not quit within 5 seconds.' >&2
        exit 1
    fi
fi

rm -rf "$APP" "${DATA[@]}"
defaults delete "$DOMAIN" >/dev/null 2>&1 || true
security delete-generic-password -s com.oiloil.find.trial >/dev/null 2>&1 || true
if [[ -d "$HOME/Library/Application Support/Oil Find" ]]; then
    printf '%s\n' "Data from Oil Find, the app's previous name, was kept: $HOME/Library/Application Support/Oil Find"
fi
