#!/usr/bin/env python3
"""Release test: start the ISO the way a person does. It is attached like a USB stick, the computer's own firmware and
the ISO's boot menu start it, and no key is pressed. Passes when the FARADAY logo plays to the end and a desktop
appears. (The other scenarios skip the firmware and the boot menu, which is how v1.03a to v1.10a went out without a
logo.) The ISO file is never changed. Usage: scenario_realboot.py ISO OUTDIR [minutes]"""
import os, sys, time
from PIL import Image, ImageStat
from bootwatch import Recorder
from vmlib import VM, say

iso, out = os.path.abspath(sys.argv[1]), sys.argv[2]
limit = float(sys.argv[3]) * 60 if len(sys.argv) > 3 else 600
vm = VM(out, iso=iso, gpu="std")
vm.disk = f"{iso},format=raw,snapshot=on"
logo = desktop = False
try:
    vm.start(live=False)
    r = Recorder(vm, "boot"); r.start()
    t0 = time.time()
    while time.time() - t0 < limit and not desktop:
        time.sleep(3)
        im = r.last                     # the wallpaper fills the screen; the boot screens are mostly black
        desktop = im is not None and sum(ImageStat.Stat(im.convert("L")).mean) > 45
    time.sleep(10)
    logo = r.finish()
    if r.last:
        r.last.save(f"{vm.W}/end.jpg")
    say("RESULT realboot: logo", logo, "desktop", desktop, "after", round(time.time() - t0), "s")
    if not logo:
        vm.note("started like a USB stick, nothing pressed: the boot animation was not visible to the end")
    if not desktop:
        vm.note(f"started like a USB stick, nothing pressed: no desktop after {limit / 60:.0f} minutes")
finally:
    vm.stop()
sys.exit(0 if logo and desktop else 1)
