#!/bin/bash
# FaradayOS fix for Claude Desktop on v1.09a and older, without reinstalling. Run as your normal user (not sudo):
#   curl -fsSL https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/fix/fix-claude-desktop.sh | bash
# 1. Live USB: liveuser has no password, so its keyring could never open and Claude Desktop stayed blank behind a
#    "New keyring password" prompt. Gives liveuser an open keyring with no password (live USB only).
# 2. Installed machines: makes sure the keyring opens with your sign-in password (gnome-keyring-pam, missing before
#    v1.07a) and starts Claude with GNOME Keyring named explicitly, so it stops warning "With no system keyring".
# 3. Installs Claude Desktop with the current FaradayOS add-on.
set -euo pipefail
[ "$(id -u)" -ne 0 ] || { echo "Run this as your normal user, not with sudo."; exit 1; }
RAW=https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main
K=$HOME/.local/share/keyrings
if [ "$USER" = liveuser ] && [ ! -e "$K/default" ]; then
  echo "== Live USB: opening a keyring with no password"
  pkill -u "$USER" -x claude-desktop 2>/dev/null || true
  mkdir -p "$K"; chmod 700 "$K"
  printf '[keyring]\ndisplay-name=Default keyring\nctime=0\nmtime=0\nlock-on-idle=false\nlock-after=false\n' > "$K/Default_keyring.keyring"
  printf 'Default_keyring' > "$K/default"
  chmod 600 "$K/Default_keyring.keyring" "$K/default"
  pkill -u "$USER" -f gnome-keyring-daemon 2>/dev/null || true   # starts again by itself, now with this keyring
  sleep 2
fi
NEED_SIGNOUT=0
if [ "$USER" != liveuser ]; then
  if ! rpm -q gnome-keyring-pam >/dev/null 2>&1; then
    echo "== Adding the part that opens your keyring when you sign in (asks for your password)"
    sudo dnf -y install gnome-keyring-pam
    NEED_SIGNOUT=1
  fi
  P=/etc/pam.d/login
  if [ -f $P ] && ! grep -q pam_gnome_keyring $P; then
    sudo sed -i -e '/^auth[[:space:]].*include.*postlogin/i -auth      optional     pam_gnome_keyring.so' \
                -e '/^session[[:space:]].*include.*postlogin/i -session   optional     pam_gnome_keyring.so auto_start' $P
  fi
  [ -e "$K/login.keyring" ] || NEED_SIGNOUT=1
fi
echo "== Installing Claude Desktop (asks for your password)"
T=$(mktemp); trap 'rm -f "$T"' EXIT
curl -fsSL --retry 5 -o "$T" "$RAW/fedora/overlay/usr/libexec/faraday/addon-claude-desktop"
sudo install -m 755 "$T" /usr/libexec/faraday/addon-claude-desktop
sudo /usr/libexec/faraday/addon-claude-desktop
pkill -x claude-desktop 2>/dev/null || true
if (( NEED_SIGNOUT )); then
  echo "Done. Sign out and sign back in with your PASSWORD (not fingerprint) once, then open Claude from the app menu."
else
  echo "Done. Open Claude from the app menu."
fi
