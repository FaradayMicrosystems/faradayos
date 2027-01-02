#!/usr/bin/env bash
# Brings an installed FaradayOS computer up to the latest FaradayOS release in place, without reinstalling:
# system and Ryoku updates, the FaradayOS files and settings of the newest ISO, and a fresh Ryoku config for your
# account (fixes Settings pages that stay empty with "Cannot assign to non-existent property" errors after an update).
# Run as your normal user, not with sudo (it asks for your password once):
#   curl -fsSL https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/fix/update-faradayos.sh | bash
# Your files and settings stay. Your old Ryoku config is kept in ~/.local/state/faraday-update-backup-<date>.
set -euo pipefail
# All of it is read before anything runs, so a command that reads input cannot eat the rest when piped from curl
main() {
REF=${FARADAY_REF:-main}
REPO=FaradayMicrosystems/faradayos
stop() { echo "STOPPED: $1"; exit 1; }
step() { echo; echo "== $*"; }

[ "$(id -u)" -ne 0 ] || stop "run this as your normal user, not with sudo. It asks for your password itself."
grep -q FaradayOS /usr/lib/os-release || stop "this is not a FaradayOS computer."
[ "$USER" != liveuser ] && ! findmnt -n -o FSTYPE / | grep -qE 'overlay|squashfs' || stop "this is the live USB. Install FaradayOS first."
OLD=$(cat /usr/share/faraday/version 2>/dev/null || echo unknown)
ED=$(cat /usr/share/faraday/edition 2>/dev/null || echo performance)
sudo -v || stop "no administrator password."
( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) & KEEP=$!
T=$(mktemp -d); trap 'kill $KEEP 2>/dev/null; rm -rf "$T"' EXIT

step "1/7 Downloading the latest FaradayOS ($REF)"
curl -fsSL --retry 5 -o "$T/src.tar.gz" "https://codeload.github.com/$REPO/tar.gz/$REF"
tar -xzf "$T/src.tar.gz" -C "$T"
S=$(echo "$T"/faradayos-*)
[ -f "$S/fedora/VERSION" ] || stop "the download is incomplete. Nothing was changed."
NEW=$(tr -d '[:space:]' < "$S/fedora/VERSION")
echo "This computer: v$OLD ($ED edition). Latest: v$NEW."

step "2/7 System and Ryoku updates (takes a while)"
# v1.02a: Ryoku v2 needs Fedora's ffmpeg-free; full codecs come from RPM Fusion's libavcodec-freeworld
if rpm -q ffmpeg >/dev/null 2>&1 && ! rpm -q ffmpeg-free >/dev/null 2>&1; then
  sudo dnf -y swap ffmpeg ffmpeg-free --allowerasing || true
fi
ok=0
for i in 1 2 3; do
  if sudo dnf -y upgrade --refresh; then ok=1; break; fi
  echo "Update failed (attempt $i of 3), usually a mirror being down. Trying again in 20 s."; sleep 20
done
[ "$ok" = 1 ] || stop "the system update failed 3 times. Check the internet connection and run this again."
sudo dnf -y install gnome-keyring-pam libavcodec-freeworld || true

step "3/7 FaradayOS files (the same as a fresh install of v$NEW)"
# The boot theme has 324 frames now; frames left from older releases only make the boot image big
sudo find /usr/share/plymouth/themes/faraday -maxdepth 1 -name 'frame-*.png' -delete 2>/dev/null || true
sudo bash "$S/fedora/apply-branding.sh" / "$S" >/dev/null
sudo cp -a --no-preserve=ownership,context "$S/fedora/quickshell/overlay/." /
# Files copied from the download folder must get the SELinux labels of where they now are. v1.16a-v1.17a missed this:
# everything kept the temporary folder's label, and SELinux then blocked the boot animation and other services.
echo "Setting SELinux labels (a few minutes)"
sudo restorecon -F /
sudo restorecon -RF /etc /usr
sudo chmod 755 /usr/libexec/livesys/sessions.d/livesys-ryoku /usr/share/faraday/rebrand-ryoku.py \
  /usr/libexec/faraday/tty-session /usr/libexec/faraday/desktop-session /usr/libexec/faraday/niri-session \
  /usr/libexec/faraday/ryogami-quiet /usr/libexec/faraday/loading-cover /usr/share/faraday/no-ghost-popups.py
echo "$ED" | sudo tee /usr/share/faraday/edition >/dev/null
# Quick Start list: only the categories meant for this edition (as the installer does)
awk -v ed="$ED" 'BEGIN { keep=1 }
  /^\[/ { keep=1; p=index($0, "|"); if (p) { e=substr($0, p+1); sub(/\].*/, "", e); keep=0; n=split(e, w, " "); for (i=1; i<=n; i++) if (w[i] == ed) keep=1 } }
  keep' /usr/share/faraday/quickstart.list > "$T/quickstart.list"
sudo install -m644 "$T/quickstart.list" /usr/share/faraday/quickstart.list
if [ "$ED" = workplace ]; then
  sudo rm -f /usr/bin/faraday-install-vr /usr/bin/faraday-steamvr-setup /usr/bin/faraday-vr-trackers-setup \
    /usr/libexec/faraday/addon-vr-alvr-trackers /usr/bin/faraday-vr-check /usr/libexec/faraday/install-vr-system \
    /usr/share/applications/faraday-install-vr.desktop /usr/share/applications/faraday-steamvr-setup.desktop \
    /usr/share/applications/faraday-vr-check.desktop /etc/xdg/autostart/faraday-vr-check.desktop \
    /usr/lib/systemd/system/faraday-vr-setup.service /usr/lib/firewalld/services/faradayos-vr.xml \
    /usr/lib/udev/rules.d/70-faradayos-vr.rules /etc/yum.repos.d/_copr-xr-sig-xrizer.repo /etc/sysctl.d/99-faraday-gaming.conf
  sudo rm -rf /usr/share/faraday/vr
fi
# Settings icons (Material Symbols Sharp/Outlined, v1.0a+)
MS=https://raw.githubusercontent.com/google/material-design-icons/27e9ef1dbeedc13d682fece4a58e1eda4cb0961a/variablefont
curl -fsSL --retry 5 -o "$T/MaterialSymbolsSharp.ttf" "$MS/MaterialSymbolsSharp%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
curl -fsSL --retry 5 -o "$T/MaterialSymbolsOutlined.ttf" "$MS/MaterialSymbolsOutlined%5BFILL%2CGRAD%2Copsz%2Cwght%5D.ttf"
(cd "$T" && sha256sum -c - <<'SUMS') && sudo install -m644 "$T"/MaterialSymbols*.ttf /usr/share/fonts/ && sudo fc-cache -f /usr/share/fonts >/dev/null
bba8366123ef0fba2b05b57acc33f9395215ddc67dd30f4421ab106cb91232f6  MaterialSymbolsSharp.ttf
3e0cb55ec6ac697b2f47609f4efdf9a016e7672b719061bc6ab57bbce6e3eea3  MaterialSymbolsOutlined.ttf
SUMS

# CafePlay, FaradayOS's music app (v1.17a): the same pinned, checksummed release the ISO installs (read from the
# downloaded faradayos.ks, so this always matches the latest release)
CPURL=$(sed -n 's/^CP=//p' "$S/fedora/faradayos.ks" | head -1)
CPFILE=$(grep -o 'cafeplay-[0-9.]*-x86_64\.tar\.gz' "$S/fedora/faradayos.ks" | head -1)
CPSUM=$(grep -oE '^echo "[0-9a-f]{64}  /tmp/cafeplay\.tar\.gz"' "$S/fedora/faradayos.ks" | grep -oE '[0-9a-f]{64}' | head -1)
if [ -n "$CPURL" ] && [ -n "$CPFILE" ] && [ -n "$CPSUM" ]; then
  echo "Installing CafePlay ($CPFILE)"
  sudo dnf -y install mpv-libs yt-dlp >/dev/null || true
  curl -fsSL --retry 5 -o "$T/cafeplay.tar.gz" "$CPURL/$CPFILE"
  echo "$CPSUM  $T/cafeplay.tar.gz" | sha256sum -c - >/dev/null || stop "the CafePlay download is damaged. Run this again."
  sudo tar -C / --no-same-owner -xzf "$T/cafeplay.tar.gz"
  sudo restorecon -RF /usr 2>/dev/null || true
  [ -e /usr/bin/ryotunes ] || sudo ln -s cafeplay /usr/bin/ryotunes
  sudo systemctl --global enable cafeplayd.socket 2>&1 | grep -v '^Created symlink' || true
  sudo gtk-update-icon-cache -q -f /usr/share/icons/hicolor || true
else
  echo "(CafePlay is not in this release yet; skipped)"
fi

step "4/7 Services"
sudo systemctl daemon-reload
sudo systemctl enable faraday-rebrand.service faraday-splash-boot.service faraday-splash-shutdown.service \
  faraday-desktop-preload.service 2>&1 | grep -v '^Created symlink' || true
sudo systemctl --global enable ryoku-shell.service ryogami.service faraday-loading-cover.service 2>&1 | grep -v '^Created symlink' || true
sudo systemctl --global disable ryoku-bootstrap.service 2>/dev/null || true
sudo plymouth-set-default-theme faraday

step "5/7 Your Ryoku config (Settings, bar, shell)"
B="$HOME/.local/state/faraday-update-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$B"
[ -d "$HOME/.config/quickshell" ] && cp -a "$HOME/.config/quickshell" "$B/"
[ -f "$HOME/.local/state/ryoku/materialized" ] && cp -a "$HOME/.local/state/ryoku/materialized" "$B/"
ryoku materialize || stop "ryoku materialize failed. Your old config is in $B"
echo "Old config kept in $B"

step "6/7 FaradayOS branding and version"
sudo FARADAY_NO_MKCONFIG=1 /usr/share/faraday/rebrand-ryoku.py
sudo /usr/share/faraday/rebrand-fedora.sh >/dev/null
/usr/share/faraday/rebrand-ryoku.py --check || echo "(the lines above are cosmetic leftovers, not errors)"

step "7/7 Boot animation (boot images for every installed kernel)"
sudo dracut -f --regenerate-all >/dev/null 2>&1 || echo "Boot image rebuild failed; the boot animation stays as it was. Everything else is done."

# Settings opens fresh with the new files next time
pkill -u "$USER" -f 'qs -c hub' 2>/dev/null || true
echo
echo "Done: FaradayOS v$OLD -> v$(cat /usr/share/faraday/version). Restart the computer to finish."
}
main "$@"
