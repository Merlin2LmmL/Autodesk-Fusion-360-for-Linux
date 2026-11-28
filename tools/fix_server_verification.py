#!/usr/bin/env python3
"""Turn server certificate verification back on in an existing Fusion install.

Other Linux installers ship Fusion with Server-Verification=TrustAllServers.
Close Fusion first, then run:  python3 -I tools/fix_server_verification.py WINEPREFIX
"""
import pathlib
import sys

if len(sys.argv) != 2 or not pathlib.Path(sys.argv[1]).is_dir():
    sys.exit("usage: fix_server_verification.py WINEPREFIX")

found = fixed = 0
for path in pathlib.Path(sys.argv[1]).rglob("NMachineSpecificOptions.xml"):
    raw = path.read_bytes()
    encoding = "utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8"
    text = raw.decode(encoding)
    found += 1
    if 'Value="TrustAllServers"' in text:
        path.write_bytes(text.replace('Value="TrustAllServers"', 'Value="OnlyTrustedServers"').encode(encoding))
        fixed += 1
        print("fixed", path)

if not found:
    sys.exit("no Fusion settings files found, is this the right folder?")
print(f"checked {found} file(s), changed {fixed}")
