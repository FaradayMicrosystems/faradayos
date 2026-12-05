# FaradayOS Touch (Raspberry Pi)

A touch-first FaradayOS for the **Raspberry Pi 4 family** (Pi 400, Pi 4B, CM4), made for a large touchscreen
(first target: a screen built into a van wall, with the Pi 400 as its keyboard). Runs Linux and Android apps.
Mouse and keyboard work as on any Linux; touch comes first. Landscape only.

Built since v1.01a. Status: **experimental, untested on real hardware yet.**

## What you get
- **niri** window manager: every app opens full width; scroll between apps with the bar's arrows, a swipe or Mod+Left/Right.
- **FaradayOS Touch shell** (Quickshell, `overlay/etc/xdg/quickshell/faraday-touch/shell.qml`): a bar of big buttons
  (Apps, back, Overview, forward, Keyboard, Close, clock) and a full-screen app grid.
- **On-screen keyboard** (wvkbd): the Keyboard button shows and hides it.
- **Android apps** (Waydroid): tap **Set up Android apps** once (downloads about 1 GB). Each Android app opens as its own window.
- Signs in by itself on boot (user `faraday`, password `faraday`: change it with `passwd`). SSH is off.
- Grows to fill the SD card or SSD on first boot. Wi-Fi: **Wi-Fi** in Apps.
- Not included (x86 only or too heavy): KDE Plasma, Ryoku, NVIDIA, Steam, VR, Wine, Faraday Quick Start.

## Install
1. Download `FaradayOSv<version>-pi.raw.xz` from the release (or the `FaradayOS-Pi-Image` artifact of the
   "Build Raspberry Pi image" workflow).
2. Write it to a microSD card or USB SSD (16 GB+): Raspberry Pi Imager ("Use custom"), balenaEtcher, or
   `xzcat FaradayOSv<version>-pi.raw.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync`
3. Boot the Pi. The first boot takes a few minutes (it grows the disk, and may relabel SELinux and reboot once).

## How it is built
`build-pi-image.sh` takes Fedora's official **Minimal aarch64** image (it already boots on these Pis), grows it,
and installs `packages.list` plus `overlay/` inside it with chroot + dnf. Boot support stays Fedora's.
It needs a 64-bit ARM Linux machine; CI uses GitHub's free `ubuntu-24.04-arm` runner (`.github/workflows/fedora-pi.yml`).
quickshell comes from Fedora or the errornointernet/quickshell COPR; wvkbd from Fedora or built from source.
The build prints whether the kernel has what Waydroid needs (binder, 4K memory pages).

## Known limits
- The Pi 400 has 4 GB of RAM: Android apps work, but keep only a few open.
- No screen dimming or sleep yet, no swipe gestures yet (tap the arrows), no van status tiles yet.
- The Pi 5 is not supported yet (Fedora's Pi 5 support is still minimal).
