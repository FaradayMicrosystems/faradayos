#!/usr/bin/env bash
# FaradayOS repair after update-faradayos.sh v1.16a-v1.17a: no boot or shutdown animation (black screen, then the
# login screen), and system services blocked by SELinux. That script copied FaradayOS's files with "cp -a" from a
# temporary folder, which kept the temporary folder's SELinux label (user_tmp_t) on them, and on /, /usr and /etc
# themselves. SELinux then stops Plymouth reading its theme, and confined services reading their files.
# This puts every label back to what Fedora's policy says it should be, then rebuilds the boot images.
# Run as your normal user, not with sudo (it asks for your password once):
#   curl -fsSL https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/fix/fix-labels.sh | bash
# Changes only SELinux labels and the boot images; no file contents. Takes 2-5 minutes. Safe to run again.
set -euo pipefail
# All of it is read before anything runs, so a command that reads input cannot eat the rest when piped from curl
main() {
stop() { echo "STOPPED: $1"; exit 1; }
[ "$(id -u)" -ne 0 ] || stop "run this as your normal user, not with sudo. It asks for your password itself."
grep -q FaradayOS /usr/lib/os-release || stop "this is not a FaradayOS computer."
command -v restorecon >/dev/null || stop "restorecon is missing (SELinux tools not installed)."
sudo -v || stop "no administrator password."
( while sleep 50; do sudo -n true 2>/dev/null || exit; done ) & KEEP=$!
trap 'kill $KEEP 2>/dev/null' EXIT

TH=/usr/share/plymouth/themes/faraday
bad() { sudo find / -maxdepth 0 -context '*user_tmp_t*' 2>/dev/null | wc -l; }
count() { sudo find /usr /etc -xdev -context '*user_tmp_t*' 2>/dev/null | wc -l; }
echo "== 1/3 Files with a temporary-file label: $(( $(bad) + $(count) ))"

echo "== 2/3 Putting the labels back (/, /etc, /usr; a few minutes)"
sudo restorecon -F / /boot 2>/dev/null || sudo restorecon -F /
sudo restorecon -RF /etc /usr
[ -d /var/lib/faraday-boot-backup ] && sudo restorecon -RF /var/lib/faraday-boot-backup || true
# The theme has 324 frames (frame-000 .. frame-323); older releases had more. Extra ones only make the boot image big.
sudo find "$TH" -maxdepth 1 -name 'frame-*.png' | while read -r f; do
  n=${f##*/frame-}; n=${n%.png}; [ "$((10#$n))" -le 323 ] || sudo rm -f "$f"
done
left=$(( $(bad) + $(count) ))
echo "Left with a temporary-file label: $left"
[ "$left" -eq 0 ] || echo "WARNING: some files still have the wrong label (listed by: sudo find /usr /etc -context '*user_tmp_t*')"

echo "== 3/3 Rebuilding the boot images (every installed kernel; do not switch off)"
sudo plymouth-set-default-theme faraday
sudo systemctl daemon-reload
sudo systemctl enable faraday-splash-boot.service faraday-splash-shutdown.service 2>/dev/null || true
sudo dracut -f --regenerate-all
K=$(sudo grubby --default-kernel 2>/dev/null | sed 's|.*/vmlinuz-||')
[ -n "$K" ] || K=$(uname -r)
N=$(sudo lsinitrd "/boot/initramfs-$K.img" 2>/dev/null | grep -c 'themes/faraday/frame-' || true)
echo
echo "Boot theme: $(plymouth-set-default-theme). Pictures in the boot image for $K: $N (should be 324)."
echo "SELinux label of the theme: $(ls -Z "$TH/faraday.script" | cut -d' ' -f1)"
echo "Done. Restart the computer: the animation plays at startup and shutdown again."
}
main "$@"
