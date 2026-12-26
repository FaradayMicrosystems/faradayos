#!/usr/bin/env python3
"""Boot animation on the live USB: takes a picture of the screen about twice a second while it boots and checks that
the FARADAY logo and the finished tagline are really visible (not hidden behind another console).
Boots the default menu entry. The media check itself is skipped (vmlib)."""
import os, sys, threading, time
from PIL import Image, ImageChops, ImageStat
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
ROOT = os.environ.get("GITHUB_WORKSPACE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../..")
THEME = f"{ROOT}/profile/airootfs/usr/share/plymouth/themes/faraday"
REF = {n: Image.open(f"{THEME}/frame-{n:03d}.png").convert("L") for n in (192, 323)}
vm = VM(out, iso=iso, gpu="std")


def looks_like(im, n):
    """Mean difference to the logo frame where the frame is lit, for the animation centred on this screen."""
    s = min(im.width / 1920, im.height / 1080, 1)
    ref = REF[n].resize((int(1280 * s), int(276 * s)))
    x, y = int((im.width - 1920 * s) / 2 + 320 * s), int((im.height - int(1080 * s)) / 2 + 432 * s)
    crop = im.convert("L").crop((x, y, x + ref.width, y + ref.height))
    return ImageStat.Stat(ImageChops.difference(crop, ref), mask=ref.point(lambda v: 255 if v > 60 else 0)).mean[0]


class Recorder(threading.Thread):
    def __init__(self, name):
        super().__init__(daemon=True)
        self.tag, self.on, self.best, self.n, self.last = name, True, {192: (999, 0), 323: (999, 0)}, 0, None

    def run(self):
        t0 = time.time(); ppm = f"{vm.W}/rec.ppm"
        while self.on:
            t = time.time() - t0
            try:
                vm.qmp("screendump", filename=ppm)
                im = Image.open(ppm).convert("RGB"); im.load()
                for k in REF:
                    d = looks_like(im, k)
                    if d < self.best[k][0]:
                        self.best[k] = (round(d, 1), round(t, 1))
                small = im.resize((480, 270))
                if self.last is None or ImageStat.Stat(ImageChops.difference(small, self.last)).mean[0] > 0.15:
                    small.save(f"{vm.W}/{self.tag}-{t:06.1f}s.jpg"); self.last = small
                self.n += 1
            except Exception as e:  # noqa: BLE001
                say("rec", repr(e))
            time.sleep(0.4)

    def finish(self):
        self.on = False; self.join(10)
        ok = all(b[0] < 40 for b in self.best.values())
        say("RESULT", self.tag, "logo shown to the end:", ok, "best match (difference, seconds):", self.best, "pictures", self.n)
        return ok


ok = False
try:
    # A serial console makes Plymouth show text instead of the animation, so tell it to ignore that
    vm.start(live=True, extra_append="plymouth.ignore-serial-consoles")
    r = Recorder("live"); r.start()
    vm.login_root(); time.sleep(20)
    ok = r.finish()
    vm.report("splash", vm.run("cat /proc/cmdline; journalctl -b --no-pager -o short-monotonic | grep -E 'splash-wait|plymouth' | cut -c1-200 | head -40"))
    if not ok:
        vm.note("live USB, default menu entry: boot animation not visible")
finally:
    vm.stop()
sys.exit(0 if ok else 1)
