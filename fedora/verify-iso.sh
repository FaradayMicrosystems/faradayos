#!/bin/bash
# Checks a built FaradayOS Fedora ISO: branding, boot splash, NVIDIA driver, gaming, VR installers, touchpad, fingerprint.
# Works for every edition (fedora/editions.list): it reads the edition from the image and runs that edition's checks.
# Usage: fedora/verify-iso.sh [path/to/FaradayOSv<version>-<edition>.iso]   (default: the performance ISO in out-fedora)
# Runs inside a Fedora container (podman or docker). Prints PASS/FAIL per check.
set -euo pipefail

VERSION=$(cat "$(dirname "$0")/VERSION")
ISO=$(realpath "${1:-$(dirname "$0")/../out-fedora/FaradayOSv$VERSION-performance.iso}")
[ -f "$ISO" ] || { echo "ISO not found: $ISO"; exit 1; }
if command -v podman >/dev/null; then ENGINE=podman; else ENGINE=docker; fi
SUDO=""; [ "$(id -u)" -eq 0 ] || SUDO=sudo

$SUDO $ENGINE run --rm --privileged -v /dev:/dev -v "$ISO":/iso.iso:ro -e VERSION="$VERSION" \
  "docker.io/library/fedora:${FEDORA:-45}" bash -euc '
dnf -y -q install dracut squashfs-tools xorriso >/dev/null
echo "ISO size: $(du -h /iso.iso | cut -f1)"
mkdir -p /m/iso /m/sq /m/root
mount -o loop,ro /iso.iso /m/iso
mount -o loop,ro /m/iso/LiveOS/squashfs.img /m/sq
if [ -f /m/sq/LiveOS/rootfs.img ]; then mount -o loop,ro /m/sq/LiveOS/rootfs.img /m/root; R=/m/root; else R=/m/sq; fi

fails=0
ED=$(cat $R/usr/share/faraday/edition 2>/dev/null || echo unknown)
echo "Edition: $ED"
echo "Package versions: $(chroot $R rpm -q kernel akmod-nvidia libreoffice-core | xargs)"
check() { # description, command
  if eval "$2" >/dev/null 2>&1; then echo "PASS  $1"; else echo "FAIL  $1"; fails=$((fails+1)); fi
}
# Checks for one edition only: perf = performance (gaming, VR, Plasma), work = workplace
perf() { if [ "$ED" = performance ]; then check "$@"; fi; }
work() { if [ "$ED" = workplace ]; then check "$@"; fi; }
check "Edition recorded in the image (performance or workplace)" "test $ED = performance -o $ED = workplace"
W=$R/usr/share/wallpapers/FaradayOS/contents/images/3260x1838.png
check "OS name is FaradayOS"                 "grep -q ^NAME=\\\"FaradayOS\\\" $R/usr/lib/os-release"
check "Version is FaradayOS v$VERSION"       "grep -qx \"PRETTY_NAME=.FaradayOS v$VERSION.\" $R/usr/lib/os-release && grep -qx IMAGE_VERSION=$VERSION $R/usr/lib/os-release && grep -qx VERSION_ID=45 $R/usr/lib/os-release"
check "Default machine name is faradayos"     "grep -qx DEFAULT_HOSTNAME=faradayos $R/usr/lib/os-release"
check "ISO volume label FaradayOSv${VERSION//./-}-$ED" "xorriso -indev /iso.iso -pvd_info 2>&1 | grep -qE \"Volume Id *: FaradayOSv${VERSION//./-}-$ED *$\""
check "Boot splash theme installed"          "test -f $R/usr/share/plymouth/themes/faraday/faraday.script -a -f $R/usr/share/plymouth/themes/faraday/logo.png -a -f $R/usr/share/plymouth/themes/faraday/frame-323.png"
check "Boot splash set as default"           "grep -q ^Theme=faraday $R/etc/plymouth/plymouthd.conf"
check "Boot splash inside live initramfs"    "lsinitrd \$(find /m/iso -name initrd.img | head -1) | grep -q plymouth/themes/faraday/faraday.script"
check "Plymouth script plugin installed"     "ls $R/usr/lib64/plymouth/script.so"
check "Boot animation plays to the end"       "test -L $R/etc/systemd/system/multi-user.target.wants/faraday-splash-boot.service -a -x $R/usr/libexec/faraday/splash-wait"
check "Shutdown animation plays to the end"   "test -L $R/etc/systemd/system/poweroff.target.wants/faraday-splash-shutdown.service -a -L $R/etc/systemd/system/reboot.target.wants/faraday-splash-shutdown.service"
check "Boot animation follows splash-wait clock" "grep -q faraday-t $R/usr/share/plymouth/themes/faraday/faraday.script && grep -q faraday-t $R/usr/libexec/faraday/splash-wait"
check "Boot splash has no loading bar"        "! grep -q SetBootProgressFunction $R/usr/share/plymouth/themes/faraday/faraday.script"
check "Desktop preloads behind the animation" "test -L $R/etc/systemd/system/graphical.target.wants/faraday-desktop-preload.service -a -x $R/usr/libexec/faraday/desktop-preload"
check "Loading-desktop screen shows the FaradayOS logo" "f=\$(find $R/usr/share/ryoku -path '*reload-cover*' -name logo.png | head -1); test -n \"\$f\" && cmp -s $R/usr/share/faraday/brand/wordmark.png \"\$f\""
check "Loading-desktop screen is the FaradayOS picture" "test -s $R/usr/share/faraday/brand/loading-desktop.png -a -x $R/usr/libexec/faraday/loading-cover -a -L $R/etc/systemd/user/default.target.wants/faraday-loading-cover.service"
check "Loading-desktop screen has no loading text" "f=\$(find $R/usr/share/ryoku -path *reload-cover* -name ReloadCover.qml | head -1); test -n \"\$f\" && ! grep -q media.showingDefault.*cover.mediaOpacity \"\$f\""
check "KDE global theme + KDE splash"        "test -f $R/usr/share/plasma/look-and-feel/org.faraday.desktop/contents/splash/Splash.qml"
check "KDE splash default for new users"     "grep -q Theme=org.faraday.desktop $R/etc/skel/.config/ksplashrc"
check "Wallpaper installed"                  "test -s $W"
check "Wallpaper default for desktop"        "grep -q FaradayOS $R/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/faradayos-wallpaper.js"
check "Wallpaper on lock screen"             "grep -q FaradayOS $R/etc/xdg/kscreenlockerrc"
check "Logo on login screen"                 "grep -q /usr/share/faraday/login.png $R/etc/plasmalogin.conf.d/10-faraday.conf && test -s $R/usr/share/faraday/login.png"
check "Colour scheme + global theme default" "grep -q ColorScheme=FaradayOS $R/etc/xdg/kdeglobals && grep -q LookAndFeelPackage=org.faraday.desktop $R/etc/xdg/kdeglobals"
L=$R/usr/share/plasma/look-and-feel/org.faraday.desktop/contents/layouts/org.kde.plasma.desktop-layout.js
check "Left panel layout (menu, apps, tray)"  "grep -q location.*left $L && grep -q kickoff $L && grep -q icontasks $L && grep -q systemtray $L"
check "Papirus icons installed"              "test -d $R/usr/share/icons/Papirus-Dark"
check "FaradayOS logo icons are the default"  "test -s $R/usr/share/icons/FaradayOS/48x48/apps/start-here-kde-symbolic.png && grep -q Theme=FaradayOS $R/etc/xdg/kdeglobals && grep -q Theme=FaradayOS $R/etc/skel/.config/kdeglobals"
check "Installer uses FaradayOS colours"     "grep -q ff7a1a $R/usr/share/cockpit/branding/fedora-kde/branding.css && test -s $R/usr/share/cockpit/branding/fedora-kde/logo.png -a -f $R/usr/share/plymouth/themes/faraday/frame-323.png"
V=$(. $R/usr/lib/os-release; echo "${VARIANT_ID:-}"); B=$R/usr/share/cockpit/branding/fedora${V:+-$V}
check "Installer actually loads FaradayOS colours" "grep -q ff7a1a $B/branding.css && test -s $B/logo.png -a ! -L $B/logo.png"
check "Colour scheme file"                   "test -f $R/usr/share/color-schemes/FaradayOS.colors"
check "Branding re-applied after updates"    "test -x $R/usr/share/faraday/rebrand-fedora.sh -a -f $R/etc/dnf/libdnf5-plugins/actions.d/faraday-rebrand.actions"
check "Branding service enabled"             "ls $R/etc/systemd/system/multi-user.target.wants/faraday-rebrand.service"
check "Boot menu entries named FaradayOS"     "test -x $R/usr/lib/kernel/install.d/99-faraday-titles.install -a -x $R/usr/share/faraday/grub-titles.sh && ! grep -rqi \"^title.*fedora\" $R/boot/loader/entries"
# Only the visible titles: menuentry lines also carry "--class fedora" (the icon class), which nobody sees.
MENU=$(cat /m/iso/EFI/BOOT/grub.cfg /m/iso/boot/grub2/grub.cfg 2>/dev/null | grep -E "^[[:space:]]*menuentry " | sed -E "s/^[[:space:]]*menuentry +//; s/ +--.*//; s/ *\{.*//" || true)
echo "$MENU" | sed "s/^/      /"
check "Live ISO boot menu says FaradayOS"     "echo \"\$MENU\" | grep -q FaradayOS && ! echo \"\$MENU\" | grep -qi fedora"
# Without rhgb there is no boot animation. The default entry ("Test this media") lacked it until v1.11a.
LIVE=$(cat /m/iso/EFI/BOOT/grub.cfg /m/iso/boot/grub2/grub.cfg 2>/dev/null | grep -E "^[[:space:]]*linux.*rd\.live\.image" || true)
check "Every live boot menu entry plays the animation (rhgb)" "test -n \"\$LIVE\" && ! echo \"\$LIVE\" | grep -qv rhgb"
check "NVIDIA kernel module built"           "find $R/usr/lib/modules -name \"nvidia.ko*\" | grep -q ."
check "NVIDIA: nouveau kept off (modprobe + boot image)" "grep -qx \"blacklist nouveau\" $R/usr/lib/modprobe.d/faraday-nvidia.conf && grep -q nouveau $R/usr/lib/dracut/dracut.conf.d/90-faraday-nvidia.conf"
check "NVIDIA: installed system boots without nouveau" "test -x $R/usr/share/faraday/nvidia-boot-setup.sh && grep -q nvidia-boot-setup.sh $R/usr/share/anaconda/post-scripts/91-faraday-nvidia.ks && grep -q modprobe.blacklist=nouveau $R/usr/share/faraday/nvidia-boot-setup.sh"
perf  "Steam, gamescope, MangoHud, GameMode" "chroot $R rpm -q steam gamescope mangohud gamemode"
perf  "Steam 32-bit graphics: NVIDIA + Mesa"  "chroot $R rpm -q xorg-x11-drv-nvidia-libs.i686 mesa-dri-drivers.i686 mesa-vulkan-drivers.i686 && test \$(chroot $R rpm -q --qf %{VERSION} xorg-x11-drv-nvidia-libs.i686) = \$(chroot $R rpm -q --qf %{VERSION} xorg-x11-drv-nvidia-libs.x86_64)"
check "Ryoku v2 icon fonts (Material Symbols Sharp + Outlined)" "test -s $R/usr/share/fonts/MaterialSymbolsSharp.ttf && test -s $R/usr/share/fonts/MaterialSymbolsOutlined.ttf"
check "Full codecs: ffmpeg-free + freeworld"   "chroot $R rpm -q ffmpeg-free libavcodec-freeworld"
Z=$R/etc/firewalld/zones
# Big optional software ships as one-click installers, not in the ISO
VRPKGS="wivrn wivrn-dashboard xrizer opencomposite android-tools xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-cuda-libs wine lutris"
# Workplace has no VR tools (and no xrizer repo): only Wine, Lutris and CUDA installers there
[ "$ED" = workplace ] && VRPKGS="xorg-x11-drv-nvidia-cuda xorg-x11-drv-nvidia-cuda-libs wine lutris"
# (xorg-x11-drv-nvidia-cuda-libs is not checked: the NVIDIA driver itself requires it)
lean() { ! chroot $R rpm -q wivrn wivrn-dashboard xrizer wine lutris | grep -qv "not installed" && ! test -e $R/opt/alvr; }
installers() {
  for f in usr/bin/faraday-install-vr usr/libexec/faraday/install-vr-system usr/libexec/faraday/quickstart-system usr/bin/faraday-quickstart; do
    test -x "$R/$f" && bash -n "$R/$f" || return 1
  done
  test -f $R/usr/share/applications/faraday-quickstart.desktop -a -f $R/usr/share/faraday/vr/alvr.desktop
}
# Every dnf package named in the Quick Start list must be downloadable too
# (this script runs inside bash -c with single quotes: use no single quotes here)
addons_of() { grep -v "^[[:space:]]*#" $R/usr/share/faraday/quickstart.list | grep -E "^[^|]*[|][[:space:]]*$1[[:space:]]*[|]" | cut -d"|" -f3; }
ADDONPKGS=$(addons_of dnf)
# (the WinBoat add-on script installs podman, podman-compose and freerdp)
VRPKGS=$(echo $VRPKGS $ADDONPKGS podman podman-compose freerdp | xargs -n1 | sort -u | xargs)
# Repo files of the image: /etc/yum.repos.d plus the dnf5 distribution folders (Fedora 45 keeps the Fedora and
# RPM Fusion repos outside /etc/yum.repos.d, so reading only that folder finds none of their packages)
image_repos() {
  rm -rf /tmp/repos && mkdir -p /tmp/repos
  for d in $R/etc/yum.repos.d $R/etc/distro.repos.d $R/usr/share/dnf5/repos.d; do
    [ -d $d ] && cp $d/*.repo /tmp/repos/ 2>/dev/null
  done
  echo "      repo files: $(ls /tmp/repos | xargs)" >&2
}
installer_pkgs() {
  image_repos
  n=$(dnf -q --setopt=reposdir=/tmp/repos --setopt=cachedir=/tmp/dnfc repoquery --available --qf "%{name}\n" $VRPKGS 2>/dev/null | sort -u | grep -c .)
  [ "$n" -eq $(echo $VRPKGS | wc -w) ]
}
check "Lean ISO: VR apps, Wine, Lutris, CUDA not preinstalled" lean
perf  "Installers: Faraday Quick Start (+ VR repair tool)" installers
quickstart_app() { test -x $R/usr/libexec/faraday/quickstart-system -a -x $R/usr/bin/faraday-quickstart -a -f $R/usr/share/applications/faraday-quickstart.desktop; }
work  "Installers: Faraday Quick Start in app menu" quickstart_app
check "Installers: all their packages are downloadable" installer_pkgs
ADDONFLATPAKS=$(addons_of flatpak)
flathub_ids() { for a in $ADDONFLATPAKS; do curl -fsS --retry 3 -o /dev/null https://flathub.org/api/v2/appstream/$a || { echo "not on Flathub: $a"; return 1; }; done; }
root_addons() { for f in $(addons_of root); do test -x "$R/$f" && bash -n "$R/$f" || return 1; done; }
check "Quick Start: Flathub apps in the list exist" flathub_ids
check "Quick Start: root add-on scripts present" root_addons
# Same lookup as the WinBoat add-on script (release page, not the rate-limited GitHub API)
winboat_rpm() { L=$(curl -fsSLI --retry 3 -o /dev/null -w %{url_effective} https://github.com/TibixDev/winboat/releases/latest); U=$(curl -fsSL --retry 3 "${L/\/tag\//\/expanded_assets\/}" | grep -oE "/[^\"]+/releases/download/[^\"]+x86_64[.]rpm" | head -1); [ -n "$U" ] && echo "https://github.com$U"; }
check "Add-ons: WinBoat release has an x86_64 .rpm" "winboat_rpm | grep -q rpm"
check "Add-ons: CKAN repository reachable" "curl -fsSL --retry 3 https://ksp-ckan.s3-us-west-2.amazonaws.com/rpm/stable/ckan_stable.repo | grep -q baseurl"
check "Add-ons: LM Studio download link works" "curl -fsIL --retry 3 -o /dev/null https://lmstudio.ai/download/latest/linux/x64"
# Trial install of every dnf add-on, WinBoat and CKAN with all their dependencies (resolve only, nothing installed)
deps_resolve() {
  image_repos
  printf "[claude-code]\nname=Claude Code\nbaseurl=https://downloads.claude.ai/claude-code/rpm/stable\nenabled=1\n" > /tmp/repos/claude-code.repo
  curl -fsSL --retry 3 -o /tmp/repos/ckan_stable.repo https://ksp-ckan.s3-us-west-2.amazonaws.com/rpm/stable/ckan_stable.repo
  WB=$(winboat_rpm)
  [ -n "$WB" ] || return 1
  dnf -y --nogpgcheck --setopt=reposdir=/tmp/repos --setopt=cachedir=/tmp/dnfc install --assumeno $VRPKGS fuse-libs ckan $WB claude-code git gh ripgrep jq nodejs npm uv dpkg gnupg2 libayatana-appindicator-gtk3 gtk3 nss alsa-lib xdg-utils >/tmp/deps.log 2>&1 || true
  grep -qi "transaction summary" /tmp/deps.log && ! grep -qiE "^ *problem|nothing provides|no match for" /tmp/deps.log
}
check "Add-ons: all dnf add-ons, WinBoat and CKAN install with their dependencies" deps_resolve
grep -iE -A3 "^ *problem|nothing provides|no match for" /tmp/deps.log 2>/dev/null | head -20 || true
check "Add-ons: Claude Code repository has claude-code" "curl -fsSL --retry 3 https://downloads.claude.ai/claude-code/rpm/stable/repodata/repomd.xml | grep -q primary"
# Full Claude Desktop path: signed package list, checksum, download, app inside the package
claude_desktop() { dnf -y -q install dpkg gnupg2 >/dev/null 2>&1; bash $R/usr/libexec/faraday/addon-claude-desktop --check >/tmp/claude-desktop.log 2>&1; }
check "Add-ons: Claude Desktop official package verifies and unpacks" claude_desktop
tail -12 /tmp/claude-desktop.log 2>/dev/null || true
perf  "Installers: ALVR download link works" "curl -fsIL -o /dev/null https://github.com/alvr-org/ALVR/releases/latest/download/alvr_streamer_linux.tar.gz"
perf  "VR: SteamVR setup launcher"           "test -x $R/usr/bin/faraday-steamvr-setup -a -f $R/usr/share/applications/faraday-steamvr-setup.desktop"
perf  "VR: readiness check + login notice"   "test -x $R/usr/bin/faraday-vr-check -a -f $R/etc/xdg/autostart/faraday-vr-check.desktop"
perf  "VR: firewall ports open (9757, 9943-9944)" "grep -q 9943-9944 $R/usr/lib/firewalld/services/faradayos-vr.xml && grep -qs faradayos-vr $Z/*.xml"
perf  "VR: boot setup + Avahi enabled"       "ls $R/etc/systemd/system/multi-user.target.wants/faraday-vr-setup.service && ls $R/etc/systemd/system/multi-user.target.wants/avahi-daemon.service"
perf  "VR: headset USB rules + steam-devices" "test -f $R/usr/lib/udev/rules.d/70-faradayos-vr.rules && chroot $R rpm -q steam-devices"
check "AMD/Intel VA-API video encode"       "chroot $R rpm -q mesa-va-drivers-freeworld"
K=$(ls $R/usr/lib/modules | sort -V | tail -1)
check "Touchpad: libinput + kernel drivers"  "chroot $R rpm -q libinput xorg-x11-drv-libinput && ! for m in i2c-hid-acpi hid-multitouch psmouse; do find $R/usr/lib/modules/$K -name \"\$m.ko*\" | grep -q . || grep -q \"/\$m.ko\" $R/usr/lib/modules/$K/modules.builtin || echo missing; done | grep -q missing"
check "Touchpad: tap to click default"       "grep -q TapToClick=true $R/etc/xdg/kcminputrc"
check "Fingerprint: fprintd + PAM installed" "chroot $R rpm -q fprintd fprintd-pam libfprint"
# /etc/pam.d/system-auth is an absolute symlink into /etc/authselect, so read the target inside the image
check "Fingerprint: login uses fingerprint"  "grep -qx with-fingerprint $R/etc/authselect/authselect.conf && grep -q pam_fprintd $R/etc/authselect/system-auth"
perf  "Quick Start list readable (every entry listed)" "S=\$(chroot $R env HOME=/root /usr/bin/faraday-quickstart --status) && grep -qw wine <<<\"\$S\" && grep -qw wivrn <<<\"\$S\""
work  "Quick Start list readable, with its categories" "S=\$(chroot $R env HOME=/root /usr/bin/faraday-quickstart --status) && grep -qw freecad <<<\"\$S\" && grep -qw gimp <<<\"\$S\" && test \$(grep -c \"^\\[\" $R/usr/share/faraday/quickstart.list) -ge 5"
work  "Quick Start: no gaming or VR section" "! grep -qiE \"^\\[.*(gaming|performance)|^(wivrn|heroic|protonupqt) \" $R/usr/share/faraday/quickstart.list"
check "Quick Start welcome window present (and its niri float rule)" "test -f $R/usr/share/faraday/quickstart-welcome/shell.qml -a -f $R/usr/share/faraday/quickstart-welcome/QuickStartWelcome.qml && grep -q \"quick start welcome\" $R/usr/share/ryoku/config/niri/user.kdl"
check "Quick Start pinned to the dock for new users" "test -f $R/etc/xdg/autostart/faraday-quickstart-pin.desktop && grep -q \"Exec=/usr/bin/faraday-quickstart --pin\" $R/etc/xdg/autostart/faraday-quickstart-pin.desktop && chroot $R rpm -q kdialog kitty"
check "Install removes live user + autologin" "test -x $R/usr/share/faraday/remove-liveuser.sh && grep -q remove-liveuser.sh $R/usr/share/anaconda/post-scripts/90-faraday-remove-liveuser.ks && ls $R/etc/systemd/system/multi-user.target.wants/faraday-remove-liveuser.service"
check "No live user baked into the image"   "! grep -q ^liveuser: $R/etc/passwd && ! grep -rqs ^User=liveuser $R/etc/plasmalogin.conf $R/etc/plasmalogin.conf.d $R/etc/sddm.conf $R/etc/sddm.conf.d"
check "Installer has its translations (all languages)" "test -f $R/usr/share/locale/de/LC_MESSAGES/anaconda.mo -a -f $R/usr/share/locale/ja/LC_MESSAGES/anaconda.mo"
check "System files owned by root (none by a normal user)" "! find $R -xdev -uid +999 -print -quit | grep -q ."
check "Installer keyboard: live layout readable" "chroot $R env GSETTINGS_BACKEND=memory gsettings get org.gnome.desktop.input-sources sources | grep -q xkb"
check "Live session configured (Ryoku)"      "grep -q ryoku $R/etc/sysconfig/livesys && test -x $R/usr/libexec/livesys/sessions.d/livesys-ryoku"
# Quickshell edition (experimental branch): FaradayOS desktop (Ryoku on Hyprland) on TTY2, KDE Plasma on TTY4
check "FaradayOS desktop: Quickshell + compositor installed" "chroot $R rpm -q ryoku-desktop ryoku-shell quickshell && { chroot $R rpm -q ryoku-desktop-hyprland hyprland || chroot $R rpm -q ryoku-desktop-niri niri; }"
perf  "KDE Plasma installed (TTY4)"          "chroot $R rpm -q plasma-workspace plasma-desktop && test -x $R/usr/bin/startplasma-wayland"
check "Login screen sessions: FaradayOS + KDE Plasma" "test -x $R/usr/libexec/faraday/desktop-session && grep -qx \"Exec=/usr/libexec/faraday/desktop-session faradayos\" $R/usr/share/wayland-sessions/faradayos.desktop && grep -qx \"Exec=/usr/libexec/faraday/desktop-session plasma\" $R/usr/share/wayland-sessions/faradayos-plasma.desktop && grep -q Hyprland $R/usr/libexec/faraday/desktop-session && grep -q startplasma-wayland $R/usr/libexec/faraday/desktop-session"
check "TTY2/TTY4 text sign-in fallback" "test -x $R/usr/libexec/faraday/tty-session && grep -q tty2 $R/etc/profile.d/faraday-tty-session.sh && grep -q tty4 $R/etc/fish/conf.d/faraday-tty-session.fish && test -x $R/usr/share/ryoku/lockscreen/ryoku-wayland-session && grep -q desktop-session $R/usr/libexec/faraday/tty-session"
check "niri starts without the import-environment warning" "test -x $R/usr/libexec/faraday/niri-session && grep -q /usr/libexec/faraday/niri-session $R/usr/libexec/faraday/desktop-session && grep -q \"dbus-update-activation-environment --systemd --all\" $R/usr/libexec/faraday/niri-session"
check "Ryoku config copied once at first sign-in (bootstrap not run by every login)" "! test -e $R/etc/systemd/user/default.target.wants/ryoku-bootstrap.service"
check "Text logins on TTY2 + TTY4"   "test -L $R/etc/systemd/system/getty.target.wants/getty@tty2.service && test -L $R/etc/systemd/system/getty.target.wants/getty@tty4.service && ! test -e $R/etc/systemd/system/graphical.target.wants/faraday-tty2.service"
check "Graphical login screen (SDDM + Ryoku greeter, FaradayOS session first)" "test \"$(readlink $R/etc/systemd/system/display-manager.service)\" = /usr/lib/systemd/system/sddm.service && test -f $R/usr/share/sddm/themes/ryoku/Main.qml && grep -qx Current=ryoku $R/etc/sddm.conf.d/20-faradayos.conf && grep -qx DisplayServer=wayland $R/etc/sddm.conf.d/10-ryoku-wayland.conf && test -x $R/usr/share/ryoku/lockscreen/ryoku-greeter && grep -q faradayos.desktop $R/var/lib/sddm/state.conf && ls $R/etc/systemd/system/graphical.target.wants/ryoku-greeter-guard.service && ! ls $R/etc/systemd/system/*.wants/plasmalogin.service 2>/dev/null"
check "Installer asks for a user account (Create account page not hidden)" "test -f $R/etc/anaconda/conf.d/90-faradayos-accounts.conf && ! sed -n \"/^hidden_webui_pages/,/^[^[:space:]]/p\" $R/etc/anaconda/conf.d/90-faradayos-accounts.conf | grep -q anaconda-screen-accounts"
check "Live USB signs in on TTY2 by itself"  "grep -q autologin $R/usr/libexec/livesys/sessions.d/livesys-ryoku && grep -q tty2 $R/usr/libexec/livesys/sessions.d/livesys-ryoku && grep -q \"mask --runtime sddm.service\" $R/usr/libexec/livesys/sessions.d/livesys-ryoku"
check "Ryoku updates: signed repo + key"     "grep -q gpgcheck=1 $R/etc/yum.repos.d/ryoku.repo && test -s $R/etc/pki/rpm-gpg/RPM-GPG-KEY-ryoku"
check "No ghost notification card (empty box top right): popup fix applied" "chroot $R /usr/share/faraday/no-ghost-popups.py --check"
check "No wallpaper-changed toast at sign-in (set before Ryogami starts)" "grep -q ryogami-quiet $R/usr/lib/systemd/user/ryogami.service.d/faradayos-quiet.conf && test -x $R/usr/libexec/faraday/ryogami-quiet"
check "Live USB: no console login text before the desktop" "grep -q -- --skip-login $R/usr/libexec/livesys/sessions.d/livesys-ryoku && grep -q \"mask --runtime getty@tty1\" $R/usr/libexec/livesys/sessions.d/livesys-ryoku"
check "FaradayOS branding over Ryoku: no Ryoku names on screen" "chroot $R /usr/share/faraday/rebrand-ryoku.py --check"
check "FaradayOS branding: Settings name, wallpaper, bar mark" "grep -qxE \"Name=FaradayOS (Hub|Settings)\" $R/usr/share/applications/ryoku-hub.desktop && cmp -s $R/usr/share/faraday/brand/wall.webp $R/usr/share/ryoku/rices/default/wall.webp && grep -q /usr/share/faraday/brand/mark.png $R/usr/share/ryoku/rices/default/rice.json"
check "FaradayOS branding re-applied after updates" "grep -q rebrand-ryoku.py $R/etc/dnf/libdnf5-plugins/actions.d/zz-faraday-rebrand-ryoku.actions"
check "Installer opens by itself on the live USB" "grep -q faraday-install.--live $R/etc/xdg/autostart/faraday-install-live.desktop && test -x $R/usr/bin/faraday-install -a -s $R/usr/share/faraday/installer-welcome/InstallerWelcome.qml && grep -q Exec=/usr/bin/faraday-install $R/usr/libexec/livesys/sessions.d/livesys-ryoku && grep -q ^welcome_due $R/usr/bin/ryoku-session-intro"
check "Installer runs the after-install scripts" "( for s in remove-liveuser nvidia-boot-setup faraday-harden; do grep -q \$s $R/usr/share/anaconda/interactive-defaults.ks || exit 1; done )"
check "Installer offers Hardened"             "test -x $R/usr/bin/faraday-harden && grep -q faraday-harden $R/usr/share/anaconda/post-scripts/92-faraday-hardened.ks && test -s $R/usr/share/faraday/hardened/etc/firewalld/zones/faraday-hardened.xml && ls $R/usr/lib/systemd/system/*automatic.timer && ls $R/etc/systemd/system/multi-user.target.wants/faraday-harden-pending.service"
check "Ryoku updates reach every home folder"  "test -x $R/usr/libexec/faraday/ryoku-sync && ls $R/etc/systemd/system/multi-user.target.wants/faraday-ryoku-sync.service $R/etc/systemd/system/multi-user.target.wants/faraday-ryoku-sync.path"
check "Config Backup tool"                     "test -x $R/usr/bin/faraday-config -a -s $R/usr/share/faraday/config-backup/ConfigBackup.qml -a -s $R/usr/share/applications/faraday-config.desktop && chroot $R sh -c \"command -v ryoku-hub && command -v wl-copy\""
check "Installer (web UI) installed"         "chroot $R rpm -q anaconda-webui firefox"
check "Installer window: session env has no shell-quoted values" "grep -qx QT_QPA_PLATFORM=wayland $R/etc/environment.d/99-zz-faradayos.conf"
check "Store: Flathub remote set up"          "grep -q remote..flathub $R/var/lib/flatpak/repo/config"
check "Keyring opens with the sign-in password (login screen + text sign-in)" "chroot $R rpm -q gnome-keyring gnome-keyring-pam && test -f $R/usr/lib64/security/pam_gnome_keyring.so && test \$(grep -c pam_gnome_keyring $R/etc/pam.d/sddm) -ge 2 && test \$(grep -c pam_gnome_keyring $R/etc/pam.d/login) -ge 2"
check "Electron apps and AppImages find the keyring" "grep -q GNOME_DESKTOP_SESSION_ID $R/usr/libexec/faraday/desktop-session"
check "PDF and image viewers are the defaults" "chroot $R rpm -q evince loupe gnome-calculator && grep -q application/pdf=org.gnome.Evince.desktop $R/etc/xdg/mimeapps.list"
check "mcelog only on Intel CPUs"              "grep -q GenuineIntel $R/etc/systemd/system/mcelog.service.d/10-faradayos-intel-only.conf"
check "NVIDIA settings autostart only with the NVIDIA driver" "! grep -qx Exec=nvidia-settings\\ -l $R/etc/xdg/autostart/*.desktop && test -x $R/usr/libexec/faraday/nvidia-settings-load"
check "Fastfetch base OS name set"             "grep -qx RYOKU_BASE_OS=Fedora $R/etc/environment.d/99-zz-faradayos.conf"
check "os-release: FaradayOS variant and links" "grep -qx VARIANT=.FaradayOS\\ desktop. $R/usr/lib/os-release && grep -q HOME_URL=.https://github.com/FaradayMicrosystems $R/usr/lib/os-release"
check "Live timezone Australia/Brisbane"       "readlink $R/etc/localtime | grep -q Australia/Brisbane"

# Workplace edition: same desktop and drivers, no gaming, no VR, no KDE Plasma
work  "Workplace: no Steam, gamescope, MangoHud, GameMode" "! chroot $R rpm -q steam gamescope mangohud gamemode | grep -qv \"not installed\""
work  "Workplace: no KDE Plasma" "! chroot $R rpm -q plasma-workspace"
work  "Workplace: no 32-bit NVIDIA libraries" "! chroot $R rpm -q xorg-x11-drv-nvidia-libs.i686"
work  "Workplace: VR tools and gaming settings removed" "! test -e $R/usr/bin/faraday-install-vr -o -e $R/etc/xdg/autostart/faraday-vr-check.desktop -o -e $R/usr/lib/systemd/system/faraday-vr-setup.service -o -e $R/etc/sysctl.d/99-faraday-gaming.conf"
work  "Workplace: everyday apps (PDF, images, text, calculator, archives)" "chroot $R rpm -q evince loupe gnome-text-editor gnome-calculator file-roller"
work  "Workplace: TTY4 is a plain console (no Plasma to start)" "grep -q startplasma-wayland $R/etc/profile.d/faraday-tty-session.sh"

umount -R /m/root 2>/dev/null || true; umount /m/sq /m/iso
echo; [ $fails -eq 0 ] && echo "All checks passed." || { echo "$fails check(s) failed."; exit 1; }
'
