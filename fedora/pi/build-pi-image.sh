#!/bin/bash
# Builds FaradayOS Touch for the Raspberry Pi 4 family (Pi 400, Pi 4B, CM4): a flashable disk image.
# How: takes Fedora's official Minimal aarch64 image (it already boots on these Pis), grows it, and adds the
# FaradayOS Touch desktop inside it with chroot + dnf. Boot support stays Fedora's.
#   sudo ./fedora/pi/build-pi-image.sh
# Must run on a 64-bit ARM (aarch64) Linux machine, e.g. GitHub's ubuntu-24.04-arm runner or a Pi itself.
# Needs: curl, xz, sfdisk, losetup, blkid, btrfs-progs/e2fsprogs/xfsprogs (whatever the Fedora image uses).
# Output: out-pi/FaradayOSv<version>-pi.raw.xz (+ .sha256). Write it to an SD card or USB SSD (see fedora/pi/README.md).
# Settings (optional): FEDORA=45  GROW=5G  FARADAY_OUT=<folder>  FEDORA_IMAGE_URL=<url of a Fedora *.aarch64.raw.xz>
set -euo pipefail

REPO=$(cd "$(dirname "$0")/../.." && pwd)
PI=$REPO/fedora/pi
[ "$(uname -m)" = aarch64 ] || { echo "Run this on a 64-bit ARM (aarch64) Linux machine."; exit 1; }
[ "$(id -u)" -eq 0 ] || exec sudo env FEDORA="${FEDORA:-}" GROW="${GROW:-}" FARADAY_OUT="${FARADAY_OUT:-}" FEDORA_IMAGE_URL="${FEDORA_IMAGE_URL:-}" "$0" "$@"

FEDORA=${FEDORA:-45}
GROW=${GROW:-5G}
VERSION=$(tr -d '[:space:]' < "$REPO/fedora/VERSION")
OUT=$(realpath -m "${FARADAY_OUT:-$REPO/out-pi}")
NAME=FaradayOSv$VERSION-pi
IMG=$OUT/$NAME.raw
MNT=$OUT/root
SUMMARY=$OUT/summary.md
mkdir -p "$OUT"
: > "$SUMMARY"
say() { echo "== $*"; }
note() { echo "$*" | tee -a "$SUMMARY"; }

LOOP=
cleanup() {
  set +e
  if [ -L "$MNT/etc/resolv.conf.faraday" ] || [ -e "$MNT/etc/resolv.conf.faraday" ]; then
    rm -f "$MNT/etc/resolv.conf"; mv "$MNT/etc/resolv.conf.faraday" "$MNT/etc/resolv.conf"
  fi
  mountpoint -q "$MNT" && umount -R "$MNT"
  [ -n "$LOOP" ] && losetup -d "$LOOP"
}
trap cleanup EXIT

# 1. Fedora's Minimal image for aarch64 (official, boots on the Raspberry Pi 4 family)
BASE=https://dl.fedoraproject.org/pub/fedora/linux/releases/$FEDORA
URL=${FEDORA_IMAGE_URL:-}
SUMS=
if [ -z "$URL" ]; then
  for DIR in Spins/aarch64/images Server/aarch64/images; do
    LIST=$(curl -fsSL --retry 3 "$BASE/$DIR/") || continue
    F=$(grep -oE "Fedora-Minimal-$FEDORA-[0-9.]+\.aarch64\.raw\.xz" <<<"$LIST" | sort -uV | tail -1)
    [ -n "$F" ] || continue
    URL=$BASE/$DIR/$F
    C=$(grep -oE '[A-Za-z0-9._-]+-CHECKSUM' <<<"$LIST" | sort -u | head -1)
    [ -n "$C" ] && SUMS=$BASE/$DIR/$C
    break
  done
fi
[ -n "$URL" ] || { echo "Could not find Fedora $FEDORA Minimal aarch64 image under $BASE"; exit 1; }
say "Fedora image: $URL"
note "- Base image: \`$(basename "$URL")\`"
XZ=$OUT/$(basename "$URL")
[ -s "$XZ" ] || curl -fL --retry 3 -o "$XZ" "$URL"
if [ -n "$SUMS" ]; then
  WANT=$(curl -fsSL --retry 3 "$SUMS" | sed -n "s/^SHA256 ($(basename "$URL")) = //p")
  [ -n "$WANT" ] && echo "$WANT  $XZ" | sha256sum -c -
fi

# 2. Unpack and make room for the desktop
say "Unpacking"
rm -f "$IMG"
xz -dc "$XZ" | dd of="$IMG" bs=4M conv=sparse status=none
truncate -s "+$GROW" "$IMG"
LAST=$(sfdisk -l -o Device "$IMG" | grep -c "^$IMG")
echo ', +' | sfdisk --no-reread --no-tell-kernel -q -N "$LAST" "$IMG"
LOOP=$(losetup -fP --show "$IMG")
udevadm settle 2>/dev/null || sleep 2
blkid "$LOOP"p* || true

# 3. Find the root file system (the partition holding etc/os-release) and mount it
mkdir -p "$MNT"
ROOTDEV= ; ROOTFS= ; SUBVOL=
for P in "$LOOP"p*; do
  T=$(blkid -o value -s TYPE "$P" 2>/dev/null || true)
  case "$T" in
    btrfs)
      mount -o subvolid=5 "$P" "$MNT"
      if [ -f "$MNT/root/etc/os-release" ]; then SUBVOL=root; elif [ -f "$MNT/etc/os-release" ]; then SUBVOL=; else umount "$MNT"; continue; fi
      umount "$MNT"; ROOTDEV=$P; ROOTFS=btrfs; break ;;
    ext4|xfs)
      mount "$P" "$MNT"
      if [ -f "$MNT/etc/os-release" ]; then umount "$MNT"; ROOTDEV=$P; ROOTFS=$T; break; fi
      umount "$MNT" ;;
    LVM2_member) echo "This Fedora image uses LVM, which this script does not handle. Use the Minimal image."; exit 1 ;;
  esac
done
[ -n "$ROOTDEV" ] || { echo "No root file system found in the image"; exit 1; }
[ "$ROOTDEV" = "${LOOP}p$LAST" ] || echo "Warning: root is not the last partition, so it could not grow."
say "Root: $ROOTDEV ($ROOTFS${SUBVOL:+, subvolume $SUBVOL})"
if [ "$ROOTFS" = btrfs ]; then
  mount -o subvolid=5 "$ROOTDEV" "$MNT"; btrfs filesystem resize max "$MNT" >/dev/null; umount "$MNT"
  mount -o "${SUBVOL:+subvol=$SUBVOL,}compress=zstd:1" "$ROOTDEV" "$MNT"
elif [ "$ROOTFS" = ext4 ]; then
  e2fsck -fy "$ROOTDEV" >/dev/null || true; resize2fs "$ROOTDEV" >/dev/null; mount "$ROOTDEV" "$MNT"
else
  mount "$ROOTDEV" "$MNT"; xfs_growfs "$MNT" >/dev/null
fi
# The rest of the image's own mounts (/boot, /boot/efi, /home ...): from its fstab if it has one, shallowest first.
# Fedora 45's image has no fstab (systemd finds partitions by type), so then: the EFI (vfat) partition goes on
# /boot/efi and a partition holding kernels or a boot loader goes on /boot.
mount_boot_parts() {
  local P T
  for P in "$LOOP"p*; do
    [ "$P" = "$ROOTDEV" ] && continue
    T=$(blkid -o value -s TYPE "$P" 2>/dev/null || true)
    case "$T" in
      ext4|xfs|btrfs)
        mkdir -p "$OUT/probe"; mount "$P" "$OUT/probe"
        if ls "$OUT/probe" | grep -qE '^(loader|grub2|efi|vmlinuz-|config-|initramfs-)'; then
          umount "$OUT/probe"; mkdir -p "$MNT/boot"; mount "$P" "$MNT/boot"; note "- /boot: $P ($T)"
        else
          umount "$OUT/probe"
        fi ;;
    esac
  done
  for P in "$LOOP"p*; do
    T=$(blkid -o value -s TYPE "$P" 2>/dev/null || true)
    if [ "$T" = vfat ]; then mkdir -p "$MNT/boot/efi"; mount "$P" "$MNT/boot/efi"; note "- /boot/efi: $P"; fi
  done
}
if [ -f "$MNT/etc/fstab" ] && grep -qE '^[^#].*[[:space:]]/boot' "$MNT/etc/fstab"; then
  awk '$1 !~ /^#/ && $2 ~ /^\// && $2 != "/" && $3 != "swap" {print $2, $1, $3, $4}' "$MNT/etc/fstab" | sort | \
  while read -r MP DEV _FS OPTS; do
    case "$DEV" in UUID=*) D=$(blkid -U "${DEV#UUID=}");; LABEL=*) D=$(blkid -L "${DEV#LABEL=}");; *) D=$DEV;; esac
    [ -b "$D" ] || { echo "Skipping $MP ($DEV not in image)"; continue; }
    O=$(tr ',' '\n' <<<"$OPTS" | grep -E '^(subvol|subvolid)=' | paste -sd, - || true)
    mkdir -p "$MNT$MP"; mount ${O:+-o "$O"} "$D" "$MNT$MP"
  done
else
  mount_boot_parts
fi
findmnt -R "$MNT" -o TARGET,SOURCE,FSTYPE
for D in proc sys dev dev/pts run; do mkdir -p "$MNT/$D"; mount --bind "/$D" "$MNT/$D"; done
# Name lookups inside the image: the host's real DNS servers (not a 127.0.0.53 stub that is not running in there)
mv "$MNT/etc/resolv.conf" "$MNT/etc/resolv.conf.faraday" 2>/dev/null || true
if [ -s /run/systemd/resolve/resolv.conf ]; then cp /run/systemd/resolve/resolv.conf "$MNT/etc/resolv.conf"; else cp -L /etc/resolv.conf "$MNT/etc/resolv.conf"; fi
in_root() { chroot "$MNT" "$@"; }

# 4. Software
say "Updating Fedora inside the image"
in_root dnf -y upgrade --refresh
PKGS=$(grep -vE '^\s*(#|$)' "$PI/packages.list" | tr '\n' ' ')
# Quickshell (the desktop shell): Fedora's own package if there is one, otherwise its maintainer's COPR
if ! in_root dnf -q repoquery --available quickshell 2>/dev/null | grep -q quickshell; then
  say "quickshell not in Fedora $FEDORA: adding the errornointernet/quickshell COPR"
  cat > "$MNT/etc/yum.repos.d/_copr-errornointernet-quickshell.repo" <<'EOF'
[copr:copr.fedorainfracloud.org:errornointernet:quickshell]
name=Copr repo for quickshell owned by errornointernet
baseurl=https://download.copr.fedorainfracloud.org/results/errornointernet/quickshell/fedora-$releasever-$basearch/
type=rpm-md
gpgcheck=1
gpgkey=https://download.copr.fedorainfracloud.org/results/errornointernet/quickshell/pubkey.gpg
repo_gpgcheck=0
enabled=1
EOF
  note "- quickshell: from the errornointernet/quickshell COPR"
else
  note "- quickshell: from Fedora"
fi
say "Installing: $PKGS"
in_root dnf -y --setopt=install_weak_deps=False install $PKGS
# The setup wizard asks for a user on the console at first boot; this image makes the user itself
in_root dnf -y remove initial-setup initial-setup-gui 2>/dev/null || true

# On-screen keyboard (wvkbd): Fedora's package if there is one, otherwise built from source
if in_root dnf -y --setopt=install_weak_deps=False install wvkbd 2>/dev/null; then
  note "- wvkbd: from Fedora"
else
  say "wvkbd not in Fedora: building it from source"
  DEPS="gcc make pkgconf-pkg-config wayland-devel libxkbcommon-devel cairo-devel pango-devel harfbuzz-devel"
  in_root dnf -y --setopt=install_weak_deps=False install $DEPS
  rm -rf "$MNT/tmp/wvkbd"; mkdir -p "$MNT/tmp/wvkbd"
  for B in master main; do
    curl -fsSL "https://github.com/jjsullivan5196/wvkbd/archive/refs/heads/$B.tar.gz" | tar -xz -C "$MNT/tmp/wvkbd" --strip-components=1 && break
  done
  in_root make -C /tmp/wvkbd wvkbd-mobintl   # binary only (the man page needs scdoc)
  install -m755 "$MNT/tmp/wvkbd/wvkbd-mobintl" "$MNT/usr/bin/wvkbd-mobintl"
  rm -rf "$MNT/tmp/wvkbd"
  in_root dnf -y remove gcc make wayland-devel libxkbcommon-devel cairo-devel pango-devel harfbuzz-devel 2>/dev/null || true
  note "- wvkbd: built from source (jjsullivan5196/wvkbd)"
fi

# 5. FaradayOS files, branding and the user
say "FaradayOS files"
cp -a --no-preserve=ownership "$PI/overlay/." "$MNT/"
chmod 755 "$MNT/usr/bin/faraday-android-setup" "$MNT/usr/libexec/faraday/growroot"
A=$REPO/profile/airootfs
mkdir -p "$MNT/usr/share/wallpapers" "$MNT/usr/share/faraday" "$MNT/usr/share/pixmaps"
cp -a --no-preserve=ownership "$A/usr/share/wallpapers/FaradayOS" "$MNT/usr/share/wallpapers/"
install -m644 "$A/usr/share/pixmaps/faradayos.png" "$MNT/usr/share/pixmaps/faradayos.png"
install -m644 "$A/usr/share/faraday/logo.png" "$MNT/usr/share/faraday/logo.png"
install -m644 "$REPO/fedora/VERSION" "$MNT/usr/share/faraday/version"
O=$MNT/usr/lib/os-release
FEDV=$(sed -n 's/^VERSION_ID=//p' "$O")
sed -i '/^NAME=/d; /^PRETTY_NAME=/d; /^VERSION=/d; /^LOGO=/d; /^VARIANT=/d; /^VARIANT_ID=/d; /^IMAGE_ID=/d; /^IMAGE_VERSION=/d; /^HOME_URL=/d; /^SUPPORT_URL=/d; /^BUG_REPORT_URL=/d; /^DEFAULT_HOSTNAME=/d' "$O"
cat >> "$O" <<EOF
NAME="FaradayOS"
PRETTY_NAME="FaradayOS Touch v$VERSION"
VERSION="$VERSION (Fedora $FEDV)"
VARIANT="FaradayOS Touch (Raspberry Pi)"
VARIANT_ID=faradayos-touch
LOGO=faradayos
IMAGE_ID=faradayos-touch
IMAGE_VERSION=$VERSION
HOME_URL="https://github.com/FaradayMicrosystems/faradayos"
SUPPORT_URL="https://github.com/FaradayMicrosystems/faradayos/issues"
BUG_REPORT_URL="https://github.com/FaradayMicrosystems/faradayos/issues"
DEFAULT_HOSTNAME=faradayos
EOF
echo faradayos > "$MNT/etc/hostname"
# The user the screen signs in by itself (tty1 autologin, see overlay). Password "faraday": change it with passwd.
in_root id faraday >/dev/null 2>&1 || in_root useradd -m -c "FaradayOS" -G wheel,video,input,audio faraday
echo 'faraday:faraday' | in_root chpasswd
in_root passwd -l root >/dev/null
in_root systemctl enable faraday-growroot.service
in_root systemctl set-default multi-user.target
# No remote logins with the default password
in_root systemctl disable sshd.service 2>/dev/null || true

# 6. Checks (fail the build if the desktop would not start)
say "Checks"
in_root rpm -q niri quickshell waydroid foot swaybg firefox
test -x "$MNT/usr/bin/wvkbd-mobintl"
in_root sudo -u faraday niri validate -c /home/faraday/.config/niri/config.kdl
test -f "$MNT/etc/xdg/quickshell/faraday-touch/shell.qml"
# Waydroid needs binder and 4K memory pages in the kernel: report what this kernel has (checked on the Pi too)
KCFG=$(ls "$MNT"/boot/config-* "$MNT"/lib/modules/*/config 2>/dev/null | sort -V | tail -1 || true)
note "- Kernel config: \`${KCFG#$MNT}\`"
for K in CONFIG_ANDROID_BINDER_IPC CONFIG_ANDROID_BINDERFS CONFIG_ARM64_4K_PAGES CONFIG_ARM64_16K_PAGES; do
  V=$( [ -n "$KCFG" ] && grep -E "^$K=|^# $K is not set" "$KCFG" | head -1 )
  note "  - ${V:-$K: not found}"
done

# 7. SELinux labels (files written from outside need them, or the Pi refuses to boot properly)
say "SELinux labels"
in_root dnf clean all >/dev/null
if in_root setfiles -F -e /proc -e /sys -e /dev -e /run /etc/selinux/targeted/contexts/files/file_contexts / 2>/dev/null; then
  note "- SELinux: labelled at build time"
else
  touch "$MNT/.autorelabel"
  note "- SELinux: relabels on first boot (one extra reboot)"
fi

# 8. Pack
say "Packing"
cleanup; LOOP=
trap - EXIT
rm -f "$IMG.xz"
xz -T0 -6 "$IMG"
rm -f "$XZ"
cd "$OUT" && sha256sum "$NAME.raw.xz" > "$NAME.raw.xz.sha256"
note "- Image: \`$NAME.raw.xz\` ($(du -h "$NAME.raw.xz" | cut -f1))"
say "Done: $OUT/$NAME.raw.xz"
