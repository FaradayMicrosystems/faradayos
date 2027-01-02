#!/usr/bin/env python3
"""FaradayOS Dusk animated desktop background (v1.21a): runs this checkout's fedora/fix/set-dusk-wallpaper.sh as
the live user (the video is served from this checkout instead of GitHub) and takes screenshots of the desktop.
Run with gpu virgl (the FaradayOS desktop needs 3D)."""
import os, sys, time
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso)
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
ok = False
try:
    vm.start(live=True)
    vm.login_root()
    vm.wait_desktop()
    vm.shot("desktop before")
    import shutil
    shutil.copy(REPO + "/branding/lockscreen/faradayos-dusk.webm", f"{vm.W}/xfer/faradayos-dusk.webm")
    vm.write_file("/usr/local/bin/set-dusk-wallpaper", open(REPO + "/fedora/fix/set-dusk-wallpaper.sh").read())
    vm.run("chmod 755 /usr/local/bin/set-dusk-wallpaper")
    r = vm.as_user(f"DUSK_URL=http://10.0.2.2:{vm.http_port}/faradayos-dusk.webm set-dusk-wallpaper < /dev/null", timeout=300)
    vm.report("script", r)
    time.sleep(20)
    b1 = vm.shot("desktop with Dusk")
    time.sleep(15)
    vm.shot("desktop with Dusk 15s later")
    vm.report("ryogami", vm.as_user("ls -la ~/Videos ~/Pictures/Wallpapers ~/Videos/Wallpapers 2>&1 | head -30; "
                                    "journalctl --user -b --no-pager -o cat | grep -iE 'ryogami|video|wallpaper' | tail -30"))
    ok = "Done." in r
finally:
    vm.stop()
say("RESULT script", "PASS" if ok else "FAIL")
sys.exit(0 if ok else 1)
