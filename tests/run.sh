#!/usr/bin/env bash
# Safety checks that run without installing anything.
cd "$(dirname "$0")/.." || exit 1
fail=0
ok()  { echo "ok   - $1"; }
bad() { echo "FAIL - $1"; fail=1; }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT

for f in install.sh files/launch.sh files/signin.sh; do
    bash -n "$f" 2>/dev/null && ok "syntax $f" || bad "syntax $f"
done

grep -q 'Value="OnlyTrustedServers"' files/NMachineSpecificOptions.xml \
    && ! grep -q TrustAllServers files/NMachineSpecificOptions.xml \
    && ok "settings verify the server" || bad "settings verify the server"

if [ -f install.sh ] && ! grep -vE '^\s*(#|echo|die|warn|info)' install.sh | grep -qE '(^|[;&|]\s*)(sudo|pkexec|apt|apt-get|snap|dpkg) '; then
    ok "installer never changes system packages"; else bad "installer never changes system packages"; fi

mkdir -p "$t/busy"; echo keep > "$t/busy/file"
out=$(bash install.sh --dir "$t/busy" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -f "$t/busy/file" ] && grep -q 'not empty' <<<"$out" && ok "refuses a non-empty folder" || bad "refuses a non-empty folder"

out=$(bash install.sh --dir "$HOME" 2>&1); rc=$?
[ $rc -ne 0 ] && grep -q 'home folder' <<<"$out" && ok "refuses the home folder" || bad "refuses the home folder"

out=$(bash install.sh --uninstall --dir "$t/busy" 2>&1); rc=$?
[ $rc -ne 0 ] && [ -f "$t/busy/file" ] && ok "uninstall leaves unknown folders alone" || bad "uninstall leaves unknown folders alone"

echo data > "$t/blob"
( source ./install.sh --source-only 2>/dev/null; verify_sha256 "$t/blob" 0000 ) >/dev/null 2>&1 \
    && bad "rejects a wrong checksum" || ok "rejects a wrong checksum"
( source ./install.sh --source-only && verify_sha256 "$t/blob" "$(sha256sum "$t/blob" | cut -d' ' -f1)" ) >/dev/null 2>&1 \
    && ok "accepts a right checksum" || bad "accepts a right checksum"
echo '<html>Access Denied</html>' > "$t/fake.exe"
( source ./install.sh --source-only 2>/dev/null; require_windows_program "$t/fake.exe" ) >/dev/null 2>&1 \
    && bad "rejects an error page saved as .exe" || ok "rejects an error page saved as .exe"

mkdir -p "$t/p/a"; printf '<x Value="TrustAllServers"/>' > "$t/p/a/NMachineSpecificOptions.xml"
printf '<y Value="TrustAllServers"/>' | iconv -f utf-8 -t utf-16 > "$t/p/NMachineSpecificOptions.xml"
python3 -I tools/fix_server_verification.py "$t/p" >/dev/null 2>&1
grep -q OnlyTrustedServers "$t/p/a/NMachineSpecificOptions.xml" \
    && iconv -f utf-16 -t utf-8 "$t/p/NMachineSpecificOptions.xml" | grep -q OnlyTrustedServers \
    && ok "repair tool fixes both file encodings" || bad "repair tool fixes both file encodings"
# Wine only runs these installers correctly from a Linux path inside drive_c.
grep -q '"$WINE" "$(prefix_downloads)/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"' install.sh \
    && grep -q 'setup="$(prefix_downloads)/FusionClientInstaller.exe"' install.sh \
    && ok "starts Windows installers from inside drive_c" || bad "starts Windows installers from inside drive_c"
grep -q '|| die "WebView2' install.sh && ok "stops if WebView2 is missing" || bad "stops if WebView2 is missing"
# winetricks replaces WINEDLLOVERRIDES, so this also has to be set inside the prefix.
grep -q '^    override winemenubuilder.exe ""$' install.sh && grep -q 'FileOpenAssociations. /v Enable /t REG_SZ /d N' install.sh \
    && ok "keeps Wine out of your file associations" || bad "keeps Wine out of your file associations"
exit $fail
