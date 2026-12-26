#!/bin/bash
# FaradayOS v1.10a and older: no logo while the computer starts. Run on that computer:
#   curl -fsSL https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/fix/fix-live-boot-logo.sh | sudo bash
# Live USB: the boot menu started "Test this media", which has the boot animation switched off. This changes one
# character on the USB stick (set default="1" -> "0"), so it starts "Start FaradayOS" by itself. Nothing else is
# touched. "Test this media" will report an error on this stick afterwards, because the stick has been changed.
# Installed system: adds the boot animation option (rhgb) to the boot entries if it is missing.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run this with sudo."; exit 1; }
if ! grep -q rd.live.image /proc/cmdline; then
  if grep -qw rhgb /proc/cmdline; then echo "Installed system: the boot animation is already switched on."; exit 0; fi
  grubby --update-kernel=ALL --args="rhgb quiet"
  echo "Done. Restart to see the logo."; exit 0
fi
P=$(findmnt -no SOURCE /run/initramfs/live)
D=$(lsblk -no PKNAME "$P" | head -1); D=/dev/${D:-$(basename "$P")}
echo "Live USB: $D ($(lsblk -dno SIZE,MODEL "$D" | xargs))"
python3 - "$D" $(lsblk -lnpo NAME,TYPE "$D" | awk '$2 == "part" {print $1}') <<'PY'
import os, struct, sys
disk, parts = sys.argv[1], sys.argv[2:]
OLD, NEW = b'set default="1"', b'set default="0"'
f = open(disk, "rb")
def rd(off, n):
    f.seek(off); return f.read(n)
pvd = rd(16 * 2048, 2048)
if pvd[1:6] != b"CD001" or not pvd[40:72].startswith(b"FaradayOS"):
    sys.exit("This does not look like a FaradayOS USB stick written directly from the ISO. Nothing changed.")
def ls(lba, size):
    d, i = rd(lba * 2048, size), 0
    while i < size:
        n = d[i]
        if n == 0:
            i = (i // 2048 + 1) * 2048; continue
        name = d[i + 33:i + 33 + d[i + 32]].split(b";")[0].upper()
        yield name, struct.unpack("<I", d[i + 2:i + 6])[0], struct.unpack("<I", d[i + 10:i + 14])[0]
        i += n
def find(path):
    e = (struct.unpack("<I", pvd[158:162])[0], struct.unpack("<I", pvd[166:170])[0])
    for part in path.split("/"):
        e = next(((l, s) for n, l, s in ls(*e) if n == part.encode()), None)
        if e is None: return None
    return e
regions = [(l * 2048, s) for l, s in filter(None, (find("EFI/BOOT/GRUB.CFG"), find("BOOT/GRUB2/GRUB.CFG"), find("IMAGES/EFIBOOT.IMG")))]
for p in parts:                                     # the small EFI partition holds its own copy of the menu
    b = "/sys/class/block/" + os.path.basename(p)
    start, size = (int(open(f"{b}/{k}").read()) * 512 for k in ("start", "size"))
    if size <= 300 << 20: regions.append((start, size))
todo, done = set(), 0
for off, size in regions:
    d = rd(off, size); done += d.count(NEW); i = d.find(OLD)
    while i >= 0:
        if b"rd.live.check" in d[i:i + 6000]: todo.add(off + i + len(OLD) - 2)
        i = d.find(OLD, i + 1)
if not todo:
    sys.exit("Already fixed." if done else "Boot menu not found. Nothing changed.")
w = os.open(disk, os.O_RDWR)
for o in sorted(todo):
    assert os.pread(w, 1, o) == b"1"
    os.pwrite(w, b"0", o)
os.fsync(w); os.close(w)
print(f"Fixed: {len(todo)} copies of the boot menu now start 'Start FaradayOS'.")
PY
sync
echo "Done. Restart, leave the boot menu alone, and watch for the logo."
