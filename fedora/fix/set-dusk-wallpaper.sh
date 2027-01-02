#!/usr/bin/env bash
# Sets FaradayOS Dusk, the animated lock screen scene (ink-wash Queensland sunset, gum trees, drifting mist,
# flying foxes, the glowing Faraday Microsystems seal), as your desktop background on every screen.
# Run it as your normal user while signed in to the FaradayOS desktop (no sudo needed):
#   curl -fsSL https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/fix/set-dusk-wallpaper.sh | bash
# It downloads the 2-minute looping video (about 6 MB), checks it, and puts it in your wallpaper library,
# so you can switch back any time in the wallpaper picker.
set -euo pipefail
main() {
URL=${DUSK_URL:-https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/branding/lockscreen/faradayos-dusk.webm}
SHA=e5d93bd6c53a85399f84a2c2b148ea35b89974e650eb12586e96e1d7a8405e14
stop() { echo "STOPPED: $1"; exit 1; }

[ "$(id -u)" -ne 0 ] || stop "run this as your normal user, not with sudo."
command -v ryogami >/dev/null || stop "the FaradayOS desktop (Ryoku) is not installed on this computer."
if [ "${XDG_CURRENT_DESKTOP:-}" = KDE ]; then
  stop "you are signed in to KDE Plasma, which has no video backgrounds. Sign in to the FaradayOS session and run this again."
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
echo "== 1/3 Downloading the Dusk background"
curl -fL --retry 5 --progress-bar -o "$T/faradayos-dusk.webm" "$URL"
echo "$SHA  $T/faradayos-dusk.webm" | sha256sum -c --quiet - || stop "the download is damaged. Nothing was changed; run it again."
echo "== 2/3 Making sure video backgrounds are on"
# Ryoku plays video backgrounds unless wallpaper.video_enabled is false in ~/.config/ryoku/shell.json
CFG=${XDG_CONFIG_HOME:-$HOME/.config}/ryoku/shell.json
if [ -f "$CFG" ] && grep -q '"video_enabled": *false' "$CFG"; then
  cp "$CFG" "$CFG.before-dusk"
  sed -i 's/"video_enabled": *false/"video_enabled": true/' "$CFG"
  echo "   turned video backgrounds on (old settings kept in $CFG.before-dusk)"
fi
echo "== 3/3 Setting it on every screen"
OUT=$(ryogami wallpaper import --screen '*' "$T/faradayos-dusk.webm" 2>&1) || stop "the wallpaper service said: $OUT"
case "$OUT" in err*) stop "the wallpaper service said: $OUT" ;; esac
echo
echo "Done. FaradayOS Dusk is your desktop background. To change it back, open the wallpaper picker."
}
main "$@"
