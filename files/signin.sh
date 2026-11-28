#!/usr/bin/env bash
# Receives the adskidmgr: link from the browser after sign-in and passes it to Fusion.
ROOT="$(dirname "$(dirname "$(readlink -f "$0")")")"
export WINEPREFIX="$ROOT/prefix"
export WINESERVER="$ROOT/wine/bin/wineserver"
handler="$(find "$WINEPREFIX/drive_c/Program Files/Autodesk" -name AdskIdentityManager.exe -printf '%T@ %p\n' | sort -rn | head -n 1 | cut -d' ' -f2-)"
[ -n "$handler" ] || exit 1
exec "$ROOT/wine/bin/wine" "$handler" "$1"
