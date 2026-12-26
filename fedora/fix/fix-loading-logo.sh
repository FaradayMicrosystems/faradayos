#!/usr/bin/env bash
# FaradayOS v1.12a and older: makes the screen after sign-in just the FaradayOS logo (no "LOADING DESKTOP").
#   bash fix-loading-logo.sh          apply        bash fix-loading-logo.sh --undo   go back
set -euo pipefail
COMMIT=ca4f51854f0600291fb0cf0f06b47642b95b46d0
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
  echo "The old loading screen is back. Sign out and in to see it."; exit 0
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
echo "Ready. Sign out and back in to see it."
