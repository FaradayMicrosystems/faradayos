"""Watches a VM's screen and checks that the FaradayOS boot animation is really visible: takes a picture about twice a
second and compares it with the animation's own frames (the full logo, and the finished tagline)."""
import os, threading, time
from PIL import Image, ImageChops, ImageStat
from vmlib import say

ROOT = os.environ.get("GITHUB_WORKSPACE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../..")
THEME = f"{ROOT}/profile/airootfs/usr/share/plymouth/themes/faraday"
REF = {n: Image.open(f"{THEME}/frame-{n:03d}.png").convert("L") for n in (192, 323)}


def looks_like(im, n):
    """Mean difference to the logo frame where the frame is lit, for the animation centred on this screen."""
    s = min(im.width / 1920, im.height / 1080, 1)
    ref = REF[n].resize((int(1280 * s), int(276 * s)))
    x, y = int((im.width - 1920 * s) / 2 + 320 * s), int((im.height - int(1080 * s)) / 2 + 432 * s)
    crop = im.convert("L").crop((x, y, x + ref.width, y + ref.height))
    return ImageStat.Stat(ImageChops.difference(crop, ref), mask=ref.point(lambda v: 255 if v > 60 else 0)).mean[0]


class Recorder(threading.Thread):
    def __init__(self, vm, name):
        super().__init__(daemon=True); self.vm = vm
        self.tag, self.on, self.best, self.n, self.last = name, True, {192: (999, 0), 323: (999, 0)}, 0, None

    def run(self):
        t0 = time.time(); ppm = f"{self.vm.W}/rec.ppm"
        while self.on:
            t = time.time() - t0
            try:
                self.vm.qmp("screendump", filename=ppm)
                im = Image.open(ppm).convert("RGB"); im.load()
                for k in REF:
                    d = looks_like(im, k)
                    if d < self.best[k][0]:
                        self.best[k] = (round(d, 1), round(t, 1))
                small = im.resize((480, 270))
                if self.last is None or ImageStat.Stat(ImageChops.difference(small, self.last)).mean[0] > 0.15:
                    small.save(f"{self.vm.W}/{self.tag}-{t:06.1f}s.jpg"); self.last = small
                self.n += 1
            except Exception as e:  # noqa: BLE001
                say("rec", repr(e))
            time.sleep(0.4)

    def complete(self):
        """The logo and the finished tagline have both been on screen."""
        return all(b[0] < 40 for b in self.best.values())

    def finish(self):
        self.on = False; self.join(10)
        ok = self.complete()
        say("RESULT", self.tag, "logo shown to the end:", ok, "best match (difference, seconds):", self.best, "pictures", self.n)
        return ok
