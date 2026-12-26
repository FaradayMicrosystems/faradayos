#!/usr/bin/env python3
"""Boot animation on the live USB: takes a picture of the screen about twice a second while it boots and checks that
the FARADAY logo and the finished tagline are really visible (not hidden behind another console).
Boots the default menu entry. The media check itself is skipped (vmlib)."""
import sys, time
from bootwatch import Recorder
from vmlib import VM

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso, gpu="std")
ok = False
try:
    # A serial console makes Plymouth show text instead of the animation, so tell it to ignore that
    vm.start(live=True, extra_append="plymouth.ignore-serial-consoles")
    r = Recorder(vm, "live"); r.start()
    vm.login_root(); time.sleep(20)
    ok = r.finish()
    vm.report("splash", vm.run("cat /proc/cmdline; journalctl -b --no-pager -o short-monotonic | grep -E 'splash-wait|plymouth' | cut -c1-200 | head -40"))
    if not ok:
        vm.note("live USB, default menu entry: boot animation not visible")
finally:
    vm.stop()
sys.exit(0 if ok else 1)
