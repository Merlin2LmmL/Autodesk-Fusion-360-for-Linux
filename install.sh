#!/usr/bin/env bash
# Installs Autodesk Fusion on Linux with a patched Wine. See README.md.
#
#   ./install.sh                      install into ~/.local/share/fusion-linux
#   ./install.sh --dir /path          install somewhere else (new or empty folder)
#   ./install.sh --no-desktop         no app menu entry or sign-in link handler
#   ./install.sh --uninstall          remove an installation made by this script

set -uo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Pinned downloads
WINE_URL="https://github.com/designgears/Autodesk-Fusion-360-for-Linux/releases/download/prebuilt-test/fusion-wine-build.tar.gz"
WINE_SHA256="6bacc2eaae93ea93a401702fdcacd145cd44c16566db3de19801cf8a88672994"
WINETRICKS_URL="https://raw.githubusercontent.com/Winetricks/winetricks/f3890f670867b5ffbc3938726db45c0f7d16c8ba/src/winetricks"
WINETRICKS_SHA256="672a1ff4442e8691a3ffc0e6860137e201a1d1227e9b3044245f1731e9e9837e"
# Vendor downloads. Both change with every release, so they cannot be pinned.
FUSION_URL="https://dl.appstreaming.autodesk.com/production/installers/Fusion%20Admin%20Install.exe"
WEBVIEW2_URL="https://go.microsoft.com/fwlink/?linkid=2124701"

MARKER=".fusion-linux"
DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fusion-linux"
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
DESKTOP=1
UNINSTALL=0

info() { echo "==> $*"; }
warn() { echo "WARNING: $*" >&2; }
die()  { echo "ERROR: $*" >&2; exit 1; }

verify_sha256() {
    local got
    got="$(sha256sum "$1" | cut -d' ' -f1)"
    [ "$got" = "$2" ] || die "checksum mismatch for $1 (expected $2, got $got)"
}

require_windows_program() {
    [ "$(head -c 2 "$1")" = "MZ" ] || die "$1 is not a Windows program. The server may have sent an error page; check VPN or proxy and try again."
}

# fetch URL FILE: HTTPS only, never leaves a partial file under the final name
fetch() {
    [ -s "$2" ] && return 0
    info "Downloading $(basename "$2")"
    curl --fail --location --proto '=https' --proto-redir '=https' --retry 3 --progress-bar \
        --output "$2.part" "$1" || die "download failed: $1"
    mv "$2.part" "$2"
}

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --dir) [ $# -ge 2 ] || die "--dir needs a path"; DIR="$2"; shift 2 ;;
            --no-desktop) DESKTOP=0; shift ;;
            --uninstall) UNINSTALL=1; shift ;;
            -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}"; exit 0 ;;
            *) die "unknown option: $1" ;;
        esac
    done
}

check_target() {
    case "$DIR" in /*) ;; *) die "--dir must be an absolute path" ;; esac
    DIR="$(realpath -m "$DIR")"
    [ "$DIR" != "$(realpath -m "$HOME")" ] && [ "$DIR" != "/" ] || die "refusing to use the home folder or / itself"
    case "$DIR" in *[\"\'\$\`\\%]*) die "the path must not contain quotes, \$, %, backticks or backslashes" ;; esac
    if [ -d "$DIR" ] && [ -n "$(ls -A "$DIR")" ] && [ ! -f "$DIR/$MARKER" ]; then
        die "$DIR is not empty and was not created by this installer"
    fi
}

uninstall() {
    check_target
    [ -f "$DIR/$MARKER" ] || die "$DIR was not created by this installer; nothing removed"
    local answer
    read -r -p "Delete $DIR and everything in it, including local Fusion settings and offline data? [y/N] " answer
    [[ "$answer" == [Yy] ]] || die "cancelled"
    local f
    for f in "$APPS/fusion-linux.desktop" "$APPS/fusion-linux-signin.desktop"; do
        # only remove menu entries that point into this installation
        if [ -f "$f" ] && grep -qF "$DIR/" "$f"; then rm -f "$f"; fi
    done
    rm -rf -- "$DIR"
    info "Removed."
}

preflight() {
    [ "$(uname -m)" = "x86_64" ] || die "only x86_64 is supported"
    [ "$(id -u)" -ne 0 ] || die "do not run this as root"
    local missing=() cmd
    for cmd in curl wine cabextract 7z wbinfo xdg-mime update-desktop-database sha256sum python3; do
        command -v "$cmd" >/dev/null || missing+=("$cmd")
    done
    { ldconfig -p 2>/dev/null || /sbin/ldconfig -p; } | grep -q 'libXdamage\.so\.1 ' || missing+=("libXdamage")
    if [ ${#missing[@]} -gt 0 ]; then
        echo "Missing: ${missing[*]}" >&2
        echo "On Ubuntu 24.04 you can install them with:" >&2
        echo "  sudo apt install curl wine cabextract p7zip-full winbind xdg-utils desktop-file-utils libxdamage1 python3" >&2
        die "install the missing packages, then run this again"
    fi
    if ! grep -q '^VERSION_ID="24.04"' /etc/os-release 2>/dev/null; then
        warn "only tested on Ubuntu 24.04"
    fi
    if command -v lspci >/dev/null && ! lspci | grep -E 'VGA|3D|Display' | grep -qE 'AMD|ATI'; then
        warn "only tested with AMD graphics"
    fi
    local parent="$DIR"
    while [ ! -d "$parent" ]; do parent="$(dirname "$parent")"; done
    local free
    free=$(df -Pk "$parent" | awk 'NR==2 {print int($4/1024/1024)}')
    [ "$free" -ge 25 ] || die "need at least 25 GB free in $parent, found $free GB"
}

install_wine() {
    if [ ! -x "$DIR/wine/bin/wine" ]; then
        fetch "$WINE_URL" "$DIR/downloads/wine.tar.gz"
        verify_sha256 "$DIR/downloads/wine.tar.gz" "$WINE_SHA256"
        mkdir -p "$DIR/wine"
        tar -xzf "$DIR/downloads/wine.tar.gz" -C "$DIR/wine" --strip-components=1 || die "could not unpack Wine"
    fi
    "$DIR/wine/bin/wine" --version >/dev/null || die "the patched Wine does not start"
}

# run LOGNAME COMMAND...: send output to a log file and stop on failure
run() {
    local log="$DIR/logs/$1.log"; shift
    "$@" >>"$log" 2>&1 || die "step failed, see $log"
}

tricks() {
    "$DIR/bin/winetricks" -q "$@" >>"$DIR/logs/winetricks.log" 2>&1 \
        || die "a Windows component failed to install, see $DIR/logs/winetricks.log. The .NET step can fail on one run and work on the next: run ./install.sh again."
}
override() { run "registry" "$WINE" reg add 'HKCU\Software\Wine\DllOverrides' /v "$1" /t REG_SZ /d "$2" /f; }

create_prefix() {
    info "Creating the Windows environment"
    run "wineboot" "$DIR/wine/bin/wineboot" --init
    "$WINESERVER" -w
    # Stop Wine from writing menu entries and file associations. This has to live in the
    # registry because winetricks replaces WINEDLLOVERRIDES while installing .NET.
    override winemenubuilder.exe ""
    run "registry" "$WINE" reg add 'HKCU\Software\Wine\FileOpenAssociations' /v Enable /t REG_SZ /d N /f
    # removes the Z: drive and the links into your home folder
    tricks sandbox
    local user_dir="$WINEPREFIX/drive_c/users/$USER"
    [ -d "$user_dir" ] || die "unexpected Wine user folder: $user_dir"
    rm -rf -- "$user_dir/Downloads"
    ln -s "$DIR/downloads" "$user_dir/Downloads"
}

install_components() {
    info "Installing Windows components (slow: often 20 to 40 minutes)"
    tricks atmlib gdiplus corefonts cjkfonts dotnet20 dotnet48 msxml4 msxml6 vcrun2022 fontsmooth=rgb winhttp win10
    tricks win11

    override adpclientservice.exe native
    override AdCefWebBrowser.exe builtin
    override msvcp140 native
    override mfc140u native
    override bcp47langs ""
    local v
    for v in Managed Decorated; do
        run "registry" "$WINE" reg add 'HKCU\Software\Wine\X11 Driver' /v "$v" /t REG_SZ /d Y /f
    done

    info "Installing Microsoft Edge WebView2"
    "$WINE" "$(prefix_downloads)/MicrosoftEdgeWebView2RuntimeInstallerX64.exe" /silent /install >>"$DIR/logs/webview2.log" 2>&1
    find "$WINEPREFIX/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application" -name msedgewebview2.exe 2>/dev/null | grep -q . \
        || die "WebView2 was not installed, see $DIR/logs/webview2.log"

    info "Installing DXVK (graphics through Vulkan)"
    tricks dxvk
    cp "$SRC/files/DXVK.reg" "$DIR/downloads/DXVK.reg"
    run "registry" "$WINE" regedit.exe "C:\\users\\$USER\\Downloads\\DXVK.reg"
}

# The Windows Downloads folder as a Linux path. It links to $DIR/downloads.
prefix_downloads() { echo "$WINEPREFIX/drive_c/users/$USER/Downloads"; }

find_fusion() {
    find "$WINEPREFIX/drive_c/Program Files/Autodesk/webdeploy/production" -maxdepth 2 -name Fusion360.exe 2>/dev/null | head -n 1
}

install_fusion() {
    info "Installing Autodesk Fusion (about 10 minutes)"
    local setup
    setup="$(prefix_downloads)/FusionClientInstaller.exe"
    # Autodesk's installer often does not exit by itself, so the timeouts are expected.
    # Success is checked by looking for Fusion360.exe afterwards.
    timeout -k 10m 30m "$WINE" "$setup" --quiet >>"$DIR/logs/fusion-install-1.log" 2>&1
    sleep 5
    timeout -k 5m 1m "$WINE" "$setup" --quiet >>"$DIR/logs/fusion-install-2.log" 2>&1
    [ -n "$(find_fusion)" ] || die "Fusion was not installed, see $DIR/logs/fusion-install-1.log"
}

write_settings() {
    local base="$WINEPREFIX/drive_c/users/$USER" sub
    for sub in "AppData/Roaming" "AppData/Local" "Application Data"; do
        mkdir -p "$base/$sub/Autodesk/Neutron Platform/Options"
        cp "$SRC/files/NMachineSpecificOptions.xml" "$base/$sub/Autodesk/Neutron Platform/Options/" || die "could not write settings"
    done
}

install_desktop() {
    info "Adding the app menu entry and sign-in link handler"
    mkdir -p "$APPS"
    cat >"$APPS/fusion-linux.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Autodesk Fusion
Comment=3D CAD, CAM and PCB design
Exec="$DIR/bin/launch.sh"
Icon=applications-engineering
Categories=Graphics;Engineering;
StartupWMClass=fusion360.exe
Terminal=false
EOF
    cat >"$APPS/fusion-linux-signin.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Autodesk Fusion sign-in
Exec="$DIR/bin/signin.sh" %u
MimeType=x-scheme-handler/adskidmgr;
NoDisplay=true
Terminal=false
EOF
    update-desktop-database "$APPS" 2>/dev/null || true
    xdg-mime default fusion-linux-signin.desktop x-scheme-handler/adskidmgr || warn "could not register the sign-in link handler"
}

main() {
    parse_args "$@"
    if [ "$UNINSTALL" -eq 1 ]; then uninstall; return; fi
    check_target
    preflight

    mkdir -p "$DIR/downloads" "$DIR/logs" "$DIR/bin"
    touch "$DIR/$MARKER"
    export WINEPREFIX="$DIR/prefix"
    [ -z "$(find_fusion)" ] || die "Fusion is already installed in $DIR"

    export WINE="$DIR/wine/bin/wine" WINESERVER="$DIR/wine/bin/wineserver"
    export WINEARCH=win64
    # keeps Wine and Autodesk's installer from writing their own menu entries and file associations
    export WINEDLLOVERRIDES="winemenubuilder.exe=d"

    # download and check everything before the long steps
    install_wine
    fetch "$WINETRICKS_URL" "$DIR/bin/winetricks"
    verify_sha256 "$DIR/bin/winetricks" "$WINETRICKS_SHA256"
    chmod +x "$DIR/bin/winetricks"
    fetch "$FUSION_URL" "$DIR/downloads/FusionClientInstaller.exe"
    require_windows_program "$DIR/downloads/FusionClientInstaller.exe"
    fetch "$WEBVIEW2_URL" "$DIR/downloads/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"
    require_windows_program "$DIR/downloads/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"

    # a half-finished environment from an earlier run cannot be resumed reliably
    rm -rf -- "$WINEPREFIX"
    create_prefix
    install_components
    install_fusion
    write_settings

    install -m 755 "$SRC/files/launch.sh" "$SRC/files/signin.sh" "$DIR/bin/"
    [ "$DESKTOP" -eq 1 ] && install_desktop

    timeout 120 "$WINESERVER" -w || "$WINESERVER" -k || true
    rm -f "$DIR/downloads/wine.tar.gz" "$DIR/downloads/FusionClientInstaller.exe" \
        "$DIR/downloads/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"

    info "Done. Start Fusion from the app menu, or run: $DIR/bin/launch.sh"
}

if [ "${1:-}" != "--source-only" ]; then main "$@"; fi
