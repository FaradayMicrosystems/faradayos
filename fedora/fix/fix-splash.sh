#!/usr/bin/env bash
# FaradayOS v1.12a and older: just the logo at startup and shutdown, just the icon while the desktop loads.
# No loading bar and no "LOADING DESKTOP" text.
#   bash fix-splash.sh          apply        bash fix-splash.sh --undo   go back
# Backs up first. Only the running kernel's boot image is rebuilt; the older kernel in the boot menu is the fallback.
set -euo pipefail
COMMIT=15fd956641da6b16ddc47556787a26ab486b0f67

loading_screen() (
URL="https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/$COMMIT/fedora/quickshell/overlay/usr/share/faraday/brand"
BRAND=/usr/share/faraday/brand
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
JSON="$CFG/ryoku/brand.json"
B="$HOME/.local/state/faraday-loading-logo-backup"
stop() { echo "STOPPED: $1"; exit 1; }
[ "$(id -u)" -ne 0 ] || stop "run this without sudo. It asks for your password itself."
grep -q FaradayOS /etc/os-release || stop "this is not a FaradayOS computer."

if [ "${1:-}" = "--undo" ]; then
  [ -f "$B/complete" ] || stop "no backup found."
  while IFS= read -r f; do
    if [ -e "$B/files$f" ]; then sudo cp -a "$B/files$f" "$f"; else sudo rm -f "$f"; fi
  done < "$B/list"
  rm -rf "$B"
  echo "The old loading screen is back."; exit 0
fi

COVERS=()
for d in /usr/share/ryoku "$CFG/quickshell"; do
  [ -d "$d" ] || continue
  while IFS= read -r f; do COVERS+=("$(dirname "$f")"); done < <(find "$d" -path '*/reload-cover/ReloadCover.qml')
done
[ "${#COVERS[@]}" -gt 0 ] || stop "Ryoku's loading screen was not found. Nothing was changed."

echo "1. Downloading the logo"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
for f in loading-desktop.png wordmark.png; do
  curl -fsSL --retry 5 -o "$T/$f" "$URL/$f"
  [ "$(head -c 4 "$T/$f" | tail -c 3)" = PNG ] || stop "the download is incomplete. Nothing was changed."
done

# Prepare every change first, so a problem stops the script before anything is touched.
python3 - "$JSON" "$T" "$BRAND/loading-desktop.png" "${COVERS[@]}" <<'PY' || stop "nothing was changed."
import json, os, sys
js, tmp, img, covers = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
EDITS = {
    "ReloadCover.qml": ('visible: cover.phase !== "failed" && media.showingDefault && cover.mediaOpacity > 0', 'visible: false'),
    "ReloadMedia.qml": ('readonly property bool showingDefault: forceDefault || !customReady\n',
                        'readonly property bool showingDefault: forceDefault || (!customReady && (mediaError || !(wantsImage || wantsVideo)))\n'),
}
for i, d in enumerate(covers):
    for name, (old, new) in EDITS.items():
        s = open(os.path.join(d, name), encoding="utf-8").read()
        if old in s: s = s.replace(old, new)
        elif new not in s: sys.exit("This Ryoku version is different: " + os.path.join(d, name))
        open(os.path.join(tmp, "%d-%s" % (i, name)), "w", encoding="utf-8").write(s)
data = json.load(open(js)) if os.path.exists(js) and os.path.getsize(js) else {}
data["reloadCover"] = {"path": img, "name": "FaradayOS", "kind": "image",
                       "bytes": os.path.getsize(os.path.join(tmp, "loading-desktop.png")), "enabled": True}
json.dump(data, open(os.path.join(tmp, "brand.json"), "w"), indent=2)
PY
sudo -v

echo "2. Backing up"
if [ ! -f "$B/complete" ]; then      # a second run keeps the first, original backup
  rm -rf "$B"; mkdir -p "$B/files"
  { echo "$BRAND/loading-desktop.png"; echo "$BRAND/wordmark.png"; echo "$JSON"
    for d in "${COVERS[@]}"; do printf '%s\n' "$d/ReloadCover.qml" "$d/ReloadMedia.qml" "$d/assets/logo.png"; done; } > "$B/list"
  while IFS= read -r f; do
    if [ -e "$f" ]; then mkdir -p "$B/files$(dirname "$f")"; cp -aL "$f" "$B/files$f"; fi
  done < "$B/list"
  touch "$B/complete"
fi

echo "3. Installing"
sudo install -D -m 644 "$T/loading-desktop.png" "$BRAND/loading-desktop.png"
sudo install -D -m 644 "$T/wordmark.png" "$BRAND/wordmark.png"
for i in "${!COVERS[@]}"; do
  d="${COVERS[$i]}"
  S=sudo; case "$d" in "$HOME"/*) S= ;; esac      # your own copies stay owned by you
  $S install -m 644 "$T/$i-ReloadCover.qml" "$d/ReloadCover.qml"
  $S install -m 644 "$T/$i-ReloadMedia.qml" "$d/ReloadMedia.qml"
  $S install -D -m 644 "$T/wordmark.png" "$d/assets/logo.png"
  echo "   updated $d"
done
mkdir -p "$(dirname "$JSON")"; install -m 644 "$T/brand.json" "$JSON"
echo "Desktop loading screen: done."
)

boot_and_shutdown() (
URL="https://codeload.github.com/FaradayMicrosystems/faradayos/tar.gz/$COMMIT"
TH=/usr/share/plymouth/themes/faraday
SW=/usr/libexec/faraday/splash-wait
UD=/usr/lib/systemd/system
UNITS=(faraday-splash-boot.service faraday-splash-shutdown.service)
B=/var/lib/faraday-boot-backup
K="$(uname -r)"
stop() { echo "STOPPED: $1"; exit 1; }
[ "$(id -u)" -ne 0 ] || stop "run this without sudo. It asks for your password itself."
grep -q FaradayOS /etc/os-release || stop "this is not a FaradayOS computer."
[ -d "$TH" ] || stop "the FaradayOS boot theme is not installed."
sudo -v

rebuild() {
  echo "Rebuilding the boot image for $K (about a minute, do not switch off)"
  sudo dracut --force "/boot/initramfs-$K.img" "$K"
}

if [ "${1:-}" = "--undo" ]; then
  sudo test -f "$B/complete" || stop "no backup found."
  sudo systemctl disable "${UNITS[@]}" 2>/dev/null || true
  sudo rm -rf "$TH"; sudo cp -a "$B/theme" "$TH"
  for f in "$SW" "$UD/${UNITS[0]}" "$UD/${UNITS[1]}"; do
    if sudo test -e "$B/files/$(basename "$f")"; then sudo cp -a "$B/files/$(basename "$f")" "$f"; else sudo rm -f "$f"; fi
  done
  sudo systemctl daemon-reload
  while read -r u; do [ -z "$u" ] || sudo systemctl enable "$u"; done < <(sudo cat "$B/enabled")
  sudo restorecon -RF "$TH" /usr/libexec/faraday "$UD"/faraday-splash-*.service 2>/dev/null || true
  rebuild
  echo "The old boot screen is back."; exit 0
fi

[ -f "/boot/vmlinuz-$K" ] || stop "the running kernel is not in /boot."
[ "$(df --output=avail -m /boot | tail -n 1)" -gt 250 ] || stop "less than 250 MB free on /boot."

echo "1. Downloading the current FaradayOS boot files"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
curl -fsSL --retry 5 -o "$T/f.tgz" "$URL"
mkdir "$T/x"
tar -xzf "$T/f.tgz" -C "$T/x" --strip-components=1 --wildcards \
  "*/profile/airootfs$TH" "*/fedora/overlay$SW" "*/fedora/overlay$UD/faraday-splash-*.service"
NEW="$T/x/profile/airootfs$TH"; OV="$T/x/fedora/overlay"
[ "$(find "$NEW" -name 'frame-*.png' | wc -l)" -eq 324 ] || stop "the download is incomplete. Nothing was changed."
for f in "$NEW/faraday.script" "$OV$SW" "$OV$UD/${UNITS[0]}" "$OV$UD/${UNITS[1]}"; do [ -s "$f" ] || stop "a file is missing. Nothing was changed."; done

echo "2. Backing up the old ones"
if ! sudo test -f "$B/complete"; then      # a second run keeps the first, original backup
  sudo rm -rf "$B"; sudo mkdir -p "$B/files"
  sudo cp -a "$TH" "$B/theme"
  for f in "$SW" "$UD/${UNITS[0]}" "$UD/${UNITS[1]}"; do if [ -e "$f" ]; then sudo cp -a "$f" "$B/files/"; fi; done
  for u in "${UNITS[@]}"; do if systemctl is-enabled --quiet "$u" 2>/dev/null; then echo "$u"; fi; done | sudo tee "$B/enabled" >/dev/null
  sudo touch "$B/complete"
fi

echo "3. Installing the matching set"
sudo find "$TH" -maxdepth 1 -name 'frame-*.png' -delete      # they are in the backup
sudo install -m 644 "$NEW"/* "$TH/"
sudo install -D -m 755 "$OV$SW" "$SW"
for u in "${UNITS[@]}"; do sudo install -m 644 "$OV$UD/$u" "$UD/$u"; done
sudo restorecon -RF "$TH" "$SW" "$UD"/faraday-splash-*.service 2>/dev/null || true
sudo systemctl daemon-reload
sudo systemctl enable "${UNITS[@]}"
sudo plymouth-set-default-theme faraday
rebuild

echo; echo "== RESULT"
L="$(sudo lsinitrd "/boot/initramfs-$K.img")"
N="$(grep -c 'themes/faraday/frame-' <<<"$L" || true)"
echo "Pictures in the boot image: $N (should be 324)"
echo "Boot theme: $(plymouth-set-default-theme)"
[ "$N" -eq 324 ] || stop "the boot image is not right. Do not restart yet: send this to Claude."
echo "Startup and shutdown: done."
)

echo "== DESKTOP LOADING SCREEN"
loading_screen "$@"
echo; echo "== STARTUP AND SHUTDOWN"
boot_and_shutdown "$@"
echo; echo "Ready. Save your work and restart."
