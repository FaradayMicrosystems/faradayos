#!/bin/sh
# Re-applies FaradayOS identity on Fedora after updates overwrite it.
# ID=fedora is kept so dnf, RPM Fusion and Fedora tools keep working.
# VERSION_ID stays Fedora's release number: dnf uses it to pick repos.
O=/usr/lib/os-release
FV=$(cat /usr/share/faraday/version 2>/dev/null)
if [ -f $O ]; then
  sed -i 's/^NAME=.*/NAME="FaradayOS"/; s/^LOGO=.*/LOGO=faradayos/; s/^ANSI_COLOR=.*/ANSI_COLOR="38;5;208"/' $O
  grep -q '^LOGO=' $O || echo 'LOGO=faradayos' >> $O
  # Shown by "About this PC" and system info tools: FaradayOS's own name and links, not Fedora KDE's (VM test, v0.93e).
  # VARIANT_ID is left alone (the installer picks its colours by it).
  # (Lines are added when the edition's Fedora release has none, e.g. no VARIANT in the workplace edition.)
  sed -i '/^VARIANT=/d; /^HOME_URL=/d; /^SUPPORT_URL=/d; /^BUG_REPORT_URL=/d; /^DOCUMENTATION_URL=/d' $O
  printf '%s\n' 'VARIANT="FaradayOS desktop"' 'HOME_URL="https://github.com/FaradayMicrosystems/faradayos"' \
    'SUPPORT_URL="https://github.com/FaradayMicrosystems/faradayos/issues"' \
    'BUG_REPORT_URL="https://github.com/FaradayMicrosystems/faradayos/issues"' \
    'DOCUMENTATION_URL="https://github.com/FaradayMicrosystems/faradayos/tree/main/docs"' >> $O
  # Machine name when none was chosen (login prompt, terminal): "faradayos", not systemd's fallback "fedora"
  sed -i '/^DEFAULT_HOSTNAME=/d' $O; echo 'DEFAULT_HOSTNAME=faradayos' >> $O
  if [ -n "$FV" ]; then
    FEDV=$(sed -n 's/^VERSION_ID=//p' $O)
    sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"FaradayOS v$FV\"/; s/^VERSION=.*/VERSION=\"$FV (Fedora $FEDV)\"/; /^IMAGE_ID=/d; /^IMAGE_VERSION=/d" $O
    printf 'IMAGE_ID=faradayos\nIMAGE_VERSION=%s\n' "$FV" >> $O
  else
    sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="FaradayOS"/' $O
  fi
fi
# Boot menu: every GRUB entry is named FaradayOS
/usr/share/faraday/grub-titles.sh
# Boot splash
mkdir -p /etc/plymouth && printf '[Daemon]\nTheme=faraday\nShowDelay=0\n' > /etc/plymouth/plymouthd.conf
# KDE theme, lock screen and splash defaults
T=/usr/share/faraday/theme
if [ -d $T ]; then
  install -Dm644 $T/kdeglobals /etc/xdg/kdeglobals
  install -Dm644 $T/kdeglobals /etc/skel/.config/kdeglobals
  install -Dm644 $T/kscreenlockerrc /etc/xdg/kscreenlockerrc
  grep -q '^Theme=org.faraday.desktop' /etc/skel/.config/ksplashrc 2>/dev/null || \
    printf '[KSplash]\nEngine=KSplashQML\nTheme=org.faraday.desktop\n' > /etc/skel/.config/ksplashrc
fi
# Installer colours: use the FaradayOS branding whatever the variant, and open it in dark mode
V=$(. /usr/lib/os-release 2>/dev/null; echo "$VARIANT_ID")
C=/usr/share/cockpit/branding
if [ -n "$V" ] && [ "$V" != kde ] && [ -d $C/fedora-kde ]; then ln -sfn fedora-kde "$C/fedora-$V"; fi
# With no VARIANT_ID (our case) the installer uses branding/fedora, Fedora's blue theme: put ours there too.
# rm first: Fedora's logo.png is a symlink to a system logo, and copying through it would overwrite that logo.
if [ -z "$V" ] && [ -d $C/fedora-kde ]; then
  mkdir -p $C/fedora
  for F in branding.css logo.png; do rm -f "$C/fedora/$F"; install -m644 "$C/fedora-kde/$F" "$C/fedora/$F"; done
fi
for U in /usr/share/anaconda/firefox-theme/*/user.js; do
  [ -f "$U" ] || continue
  grep -q ui.systemUsesDarkTheme "$U" || printf '%s\n' 'user_pref("ui.systemUsesDarkTheme", 1);' 'user_pref("layout.css.prefers-color-scheme.content-override", 0);' >> "$U"
done
# Text sign-in (TTY2/TTY4): open the password storage (keyring) with the sign-in password, like the login screen does
P=/etc/pam.d/login
if [ -f $P ] && ! grep -q pam_gnome_keyring $P; then
  sed -i -e '/^auth[[:space:]].*include.*postlogin/i -auth      optional     pam_gnome_keyring.so' \
         -e '/^session[[:space:]].*include.*postlogin/i -session   optional     pam_gnome_keyring.so auto_start' $P
fi
true
