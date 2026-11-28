# Autodesk Fusion on Linux

A small installer for running Autodesk Fusion on Linux with a patched Wine.

This is a community setup. Autodesk does not support Fusion on Linux.

## Tested on

- Ubuntu 24.04, GNOME on Wayland (Fusion runs through XWayland)
- AMD Ryzen 5 4500U with integrated Radeon graphics, 14 GB RAM
- Patched Wine 11.17, Fusion installed in November 2026

A fresh install with this script (into a spare folder, without menu entries) reached the Autodesk sign-in window. The setting that keeps Wine out of your file associations was added after that run and checked separately, not with another full install.

**Not tested yet:** signing in and modelling on an install made by this script, its app menu entry and sign-in link, Intel or NVIDIA graphics, other distributions, and a machine that never had Wine installed. Run one Fusion installation at a time.

## Requirements

- x86_64, at least 25 GB free (the finished install uses roughly 13 GB or more)
- These packages (the installer checks for them and never installs anything itself):

```
sudo apt install curl wine cabextract p7zip-full winbind xdg-utils desktop-file-utils libxdamage1 python3
```

An existing Wine (for example WineHQ staging) is fine. It is not changed or removed. It is listed because it brings the libraries the patched Wine needs.

## Install

```
git clone https://github.com/Merlin2LmmL/Autodesk-Fusion-360-for-Linux.git fusion-linux
cd fusion-linux
./install.sh
```

Expect 30 to 60 minutes, mostly the Microsoft .NET components. Windows may pop up; leave them open. Do not run it with `sudo`.

The .NET step does not succeed every time under Wine. If the installer stops there, run `./install.sh` again; it reuses finished downloads.

Then start **Autodesk Fusion** from the app menu and sign in. If the browser asks whether to open the Autodesk sign-in link, allow it.

| Option | Effect |
|---|---|
| `--dir /absolute/path` | install somewhere else (new or empty folder) |
| `--no-desktop` | no app menu entry and no sign-in link handler (for test installs) |
| `--uninstall` | remove an installation made by this script (add `--dir` if you used it) |

Everything lives in `~/.local/share/fusion-linux`, plus two menu entries. winetricks also keeps a download cache in `~/.cache/winetricks`, which you can delete.

## Security: if you used another Linux installer

The installers this one is based on ship Fusion with **server verification turned off** (`Server-Verification = TrustAllServers`). Fusion then does not warn when something intercepts its connection, for example on an untrusted network.

This installer sets `OnlyTrustedServers`. To repair an existing install, close Fusion and run this with the path of its Wine prefix:

```
python3 -I tools/fix_server_verification.py ~/.autodesk_fusion/wineprefixes/default
```

After the repair, Fusion restarted, kept the setting and reported its cloud hub as ready. Blocking of a real interception has not been tested. If you are behind a company proxy that inspects HTTPS, Fusion may now refuse to connect; ask your IT department for a proper certificate setup rather than switching verification off.

## What you are trusting

- **The patched Wine is a prebuilt binary** from the [designgears fork](https://github.com/designgears/Autodesk-Fusion-360-for-Linux). The release used here (`prebuilt-test`) was uploaded by GitHub's build bot, from the fork's build workflow (Wine patches as of commit `da565cb`). The download must match a fixed SHA-256 checksum. Neither the binary nor the patches have been security reviewed. The patches are in [`patches/`](patches/).
- **winetricks** is fixed to one commit and checksum. It downloads further components from Microsoft and other sites.
- **Autodesk's installer and Microsoft's WebView2** change with every release, so they have no fixed checksum. They are fetched over HTTPS from the vendor, and the installer only checks that each is a Windows program.
- The Wine environment has no `Z:` drive and no links into your home folder. This prevents accidents. It is **not a security sandbox**: Windows programs still run as your user.

## What was left out

Compared with the designgears installer:

- no code that installs, replaces or removes system packages, Wine or Firefox
- no second run of the Asian fonts step (it skipped everything as already installed)
- no replacement `siappdll.dll` (SpaceMouse patch). Fusion did not ship the file and had not loaded it. SpaceMouse support is untested.
- no update check against a third-party server at every start
- no Proton or Steam support, extensions or multi-distribution logic

The other Windows components, including both .NET 2.0 and 4.8, are kept as they were in the working setup. Removing them has not been tested.

## Performance

Graphics go through DXVK (Vulkan), and Fusion detected the Radeon GPU through the Mesa RADV driver.

Measured on the test laptop, with an existing install:

| Measurement | Result |
|---|---|
| Startup with saved sign-in (single runs) | about 28 to 33 s |
| Memory used by Fusion and its helper processes | about 6 to 7 GB |
| Whole-system CPU while idle | 5 to 6 % |

Smoothness while modelling has not been measured, and no extra performance tweaks are applied. With 16 GB RAM or less, close memory-hungry programs while using Fusion.

## Development

```
bash tests/run.sh
```

These check the safety rules without installing anything. After changing install steps, also do a full install into a spare folder with `--dir` and `--no-desktop`.

## Credits and license

Built on the work of [Steve Zabka (cryinkfly)](https://codeberg.org/cryinkfly/Autodesk-Fusion-360-on-Linux) and its contributors, and the [designgears fork](https://github.com/designgears/Autodesk-Fusion-360-for-Linux), which provides the patched Wine build and the patches. The installer steps and settings files are derived from those projects, under the MIT license in [LICENSE.md](LICENSE.md). The files in `patches/` modify Wine, which is licensed under the LGPL 2.1 or later.

Autodesk and Fusion are trademarks of Autodesk, Inc. This project is not affiliated with Autodesk.
