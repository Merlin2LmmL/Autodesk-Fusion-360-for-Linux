#!/usr/bin/env bash
# Starts Autodesk Fusion from this installation.
ROOT="$(dirname "$(dirname "$(readlink -f "$0")")")"
export WINEPREFIX="$ROOT/prefix"
export WINE="$ROOT/wine/bin/wine" WINESERVER="$ROOT/wine/bin/wineserver"
export WINEDEBUG="${WINEDEBUG:--all,+err}"
export DXVK_LOG_LEVEL=none
# window classes the patched Wine hands to the window manager (dialogs and flyouts)
export WINE_X11_MANAGED_CLASSES="Qt683QWindowToolSaveBits,Qt683QWindowToolSaveBitsOwnDC,Qt683QWindow,Qt683QWindowOwnDCIcon"
# Fusion's own shader compiler; Wine's built-in one breaks the 3D view
export WINEDLLOVERRIDES="winemenubuilder.exe=d;d3dcompiler_47,d3dcompiler_43=n,b"
# set by VS Code terminals; makes Fusion crash at startup
unset ELECTRON_RUN_AS_NODE

production="$WINEPREFIX/drive_c/Program Files/Autodesk/webdeploy/production"
exe="$(find "$production" -maxdepth 2 -name Fusion360.exe -printf '%T@ %p\n' | sort -rn | head -n 1 | cut -d' ' -f2-)"
[ -n "$exe" ] || { echo "Fusion360.exe not found in $production" >&2; exit 1; }

# Fusion looks for this library next to its executable, but ships it in a subfolder.
dir="$(dirname "$exe")"
if [ ! -e "$dir/DeviceSettingsProvider.dll" ] && [ -f "$dir/ADPCER/DeviceSettingsProvider.dll" ]; then
    ln -sf "$dir/ADPCER/DeviceSettingsProvider.dll" "$dir/DeviceSettingsProvider.dll"
fi

# Only the first launcher shuts Wine down; a second start must not kill the running one.
exec 9>"$ROOT/.running.lock"
if flock -n 9; then
    "$WINE" "$exe" "$@" 9>&-
    "$WINESERVER" -k
else
    exec "$WINE" "$exe" "$@" 9>&-
fi
