#!/usr/bin/env bash
# Install CafePlay for this account only (no password): ~/.local/bin, ~/.local/share and
# ~/.config/systemd/user. For machines that do not have CafePlay in /usr yet.
# Usage: install-user.sh [cafeplay-<version>-x86_64.tar.gz]   (default: the one next to this script)
#        install-user.sh --remove
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bin=$HOME/.local/bin
share=${XDG_DATA_HOME:-$HOME/.local/share}
units=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user

if [ "${1:-}" = --remove ]; then
  systemctl --user disable --now cafeplayd.socket cafeplayd.service 2>/dev/null || true
  rm -f "$bin"/cafeplay "$bin"/cafeplayd "$bin"/cafeplay-cli "$bin"/cafeplay-sync "$bin"/cafeplay-diagnostics
  rm -f "$units"/cafeplayd.socket "$units"/cafeplayd.service "$share"/applications/cafeplay.desktop
  rm -f "$share"/icons/hicolor/*/apps/cafeplay.png "$share"/icons/hicolor/scalable/apps/cafeplay.svg
  rm -rf "$share"/licenses/cafeplay "$share"/doc/cafeplay
  systemctl --user daemon-reload || true
  echo "CafePlay removed (your library in ~/.local/share/dev.faraday.cafeplay is kept)."
  exit 0
fi

tarball=${1:-$(ls "$here"/cafeplay-*-x86_64.tar.gz 2>/dev/null | sort -V | tail -n1)}
[ -f "$tarball" ] || { echo "No cafeplay-*-x86_64.tar.gz found next to $0" >&2; exit 1; }
if [ -f "$here/SHA256SUMS" ]; then
  (cd "$(dirname "$tarball")" && grep " $(basename "$tarball")\$" "$here/SHA256SUMS" | sha256sum -c --quiet -)
fi
for lib in libmpv.so.2; do
  ldconfig -p | grep "$lib" >/dev/null || echo "Warning: $lib is missing (install mpv-libs); CafePlay cannot play without it." >&2
done

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
tar -C "$stage" -xzf "$tarball"
mkdir -p "$bin" "$units" "$share/applications"
install -m0755 "$stage"/usr/bin/* "$bin/"
for unit in cafeplayd.socket cafeplayd.service; do
  sed "s|/usr/bin/|$bin/|g" "$stage/usr/lib/systemd/user/$unit" > "$units/$unit"
done
sed "s|^Exec=cafeplay|Exec=$bin/cafeplay|" "$stage/usr/share/applications/cafeplay.desktop" > "$share/applications/cafeplay.desktop"
cp -r "$stage"/usr/share/icons "$share/"
mkdir -p "$share/licenses" "$share/doc"
cp -r "$stage"/usr/share/licenses/cafeplay "$share/licenses/"
cp -r "$stage"/usr/share/doc/cafeplay "$share/doc/"
gtk-update-icon-cache -q -t "$share/icons/hicolor" 2>/dev/null || true
update-desktop-database -q "$share/applications" 2>/dev/null || true
systemctl --user daemon-reload
systemctl --user enable --now cafeplayd.socket
echo "CafePlay installed for $USER. Open it from the app launcher, or run: cafeplay"
