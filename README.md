# FaradayOS

FaradayOS is a gaming- and VR-ready Linux system for work and play, built on **Fedora 45**. Desktop: the FaradayOS (Quickshell) desktop on TTY2, KDE Plasma on TTY4. It is a normal, writable Fedora: install software with `dnf` as usual, nothing is locked down.

Two editions, same base and look (plus the experimental **FaradayOS Touch** for Raspberry Pi 4 / 400: a touch-first niri desktop with Android apps, see [`fedora/pi/README.md`](fedora/pi/README.md)):
- **Performance:** gaming, VR and engineering (Steam, VR tools, KDE Plasma on TTY4).
- **Workplace:** lighter, for office, CAD and design work. No gaming, VR or Plasma; a software catalog of about 80 apps by category (office, CAD, design, communication, PDF, development, remote access) installs what you tick.

Current version: **v1.01a**, an alpha (set in `fedora/VERSION`). Versions use the format `vX.YY`, with an `e` suffix for experimental releases (v0.88, v0.89e, ...) and an `a` suffix for alpha releases (v1.0a). Earlier releases named `v0.0.<number>` used the wrong format.

**Status: alpha.** v0.76 was the first release that works fully out of the box: it installs, boots and runs on real hardware, including NVIDIA graphics (confirmed on a real NVIDIA PC). Some rough edges remain.

## Get FaradayOS
**Easiest: the FaradayOS Builder app.** Download `FaradayOS-Builder-v<version>-x86_64.AppImage` from the [latest release](https://github.com/FaradayMicrosystems/faradayos/releases/latest), make it executable (`chmod +x FaradayOS-Builder-*.AppImage`), open it, and press **Build Performance** or **Build Workplace**. You sign in once (password, or fingerprint if set up); the ISO lands in `~/FaradayOS-ISOs`. Works on any 64-bit Linux PC with podman (the app offers to install it), about 45 GB free and about 1 hour per edition. Source: [`builder/`](builder/).

**Or download a ready ISO** from the [latest release](https://github.com/FaradayMicrosystems/faradayos/releases/latest):
1. Download every `.part` file of ONE edition, e.g. `FaradayOSv0.90e-workplace.iso.part*` (each part under 2 GB). Fastest: `aria2c -Z -x16 -s16 <part URLs>` (the release notes have the full command).
2. Join the parts in the download folder:
   - Linux: `cat FaradayOSv0.90e-workplace.iso.part* > FaradayOSv0.90e-workplace.iso`
   - Windows (Command Prompt): `copy /b FaradayOSv0.90e-workplace.iso.part0 + FaradayOSv0.90e-workplace.iso.part1 FaradayOSv0.90e-workplace.iso`
3. Write the ISO to a USB stick (8 GB+) with Fedora Media Writer or balenaEtcher.
4. Turn off Secure Boot (the NVIDIA driver is not signed), boot the USB, and open **Install to Hard Drive**.

Every push to `main` builds both editions on GitHub Actions, checks them, and publishes them with the Builder app as a release.

## What you get
- **Desktop:** KDE Plasma, Firefox, LibreOffice, KDE apps, Papirus icons, floating left panel
- **Gaming:** Steam (Proton), GameMode, gamescope, MangoHud
- **Graphics:** AMD and Intel (Mesa), NVIDIA (RPM Fusion driver, prebuilt in the ISO), hybrid laptops (`switcheroo-control`), full codecs and hardware video decoding
- **Laptops:** touchpad (tap-to-click, disable while typing), fingerprint login (`fprintd`), touchscreen, pen and screen rotation
- **Faraday Quick Start:** one click installs the standard app set, see [below](#faraday-quick-start)
- **VR ready:** firewall ports, headset USB access and the **VR readiness check** (`faraday-vr-check`) are in the ISO; WiVRn installs with Faraday Quick Start
- **FaradayOS look:** animated boot screen, KDE splash, wallpaper, colour scheme (black `#0B0B0B`, orange `#FF7A1A`, yellow `#FFC53D`, jade `#00A86B`), lock and login screens, logo icons. Branding is re-applied after updates.
- After install, the computer starts at the login screen; the live user is removed.

## Faraday Quick Start
Big optional software is not in the ISO, so the download stays small. After installing FaradayOS, click **Faraday Quick Start** on the dock. It lists every app it is about to install (Aurora's standard set) and installs them all in a terminal window after one password prompt:
- Apps you already have are skipped; running it again is safe.
- Download progress shows live, and everything is also saved to `~/.local/state/faraday/quickstart.log`.
- When everything has installed, Quick Start leaves the dock and Discover takes its place, for anything else you want.

Sources match what Discover would pick: desktop apps from Flathub, system parts from Fedora, and vendor apps (1Password, Claude Code, Claude Desktop, LM Studio, WinBoat) from the vendor's own repository. The full list, by category, is in [`fedora/overlay/usr/share/faraday/quickstart.list`](fedora/overlay/usr/share/faraday/quickstart.list); the Gaming and VR category (Heroic, ProtonUp-Qt, WiVRn, and SteamVR for a Quest 3 with Vive trackers: ALVR + OpenVR Space Calibrator) is only in the Performance edition.

**Adding an app:** add one line under its `[Category]` in that file. `[Category | performance]` limits a category to some editions. The edition probe workflow checks in minutes that every app exists, and each ISO build checks that every app can still be downloaded.

## Build it yourself
Use the Builder app (above), or the command line, see [fedora/README.md](fedora/README.md):
- `./fedora/build-iso.sh` builds the Performance ISO, `./fedora/build-iso.sh workplace` the Workplace ISO, in a Fedora container (podman or docker, about 40 GB free disk, 30 to 90 minutes). Result: `out-fedora/FaradayOSv<version>-<edition>.iso`.
- `./fedora/verify-iso.sh out-fedora/FaradayOSv<version>-<edition>.iso` checks it.
- Editions are listed in [`fedora/editions.list`](fedora/editions.list); `#@if <edition>` blocks in `fedora/faradayos.ks` hold what differs.

## Repository layout
- `fedora/`: the FaradayOS build (kickstart `faradayos.ks`, `editions.list`, `VERSION`, build and check scripts, Fedora-only files in `overlay/`)
- `builder/`: the FaradayOS Builder app (Go + Fyne, packaged as an AppImage by `build-appimage.sh`)
- `profile/airootfs/`: branding shared with the Fedora build (Plymouth boot animation, KDE global theme `org.faraday.desktop`, colour scheme, wallpaper, icons)
- `assets/`: logo and splash source images
- `.github/workflows/`: ISO build, release publishing, ISO check and size report
- `docs/`: full project documentation ([FARADAYOS.md](docs/FARADAYOS.md)) and the handover file ([HANDOVER.md](docs/HANDOVER.md))

## Legacy CachyOS build
FaradayOS started on CachyOS (Arch). **Do not use it**: that build (`build.sh`, `profile/`, `aur-packages.txt`) is no longer developed (its desktop launchers were removed in v0.90e; use the Builder app); FaradayOS moved to Fedora for stability. Its files stay because the Fedora build reuses the branding in `profile/airootfs/`.
