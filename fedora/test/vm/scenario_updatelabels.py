#!/usr/bin/env python3
"""In-place update on an installed system, and the boot/shutdown animation afterwards (v1.18a).
update-faradayos.sh v1.16a-v1.17a copied FaradayOS's files with the temporary folder's SELinux label (user_tmp_t), so
Plymouth could no longer read its theme: black screen, then the login screen. This installs the release, records a
startup, runs the OLD update script (UPDATE_OLD_REF), records shutdown + startup, runs fix-labels.sh and the NEW
update script (this checkout's commit), and records shutdown + startup after each.
Pictures: QMP screendumps about twice a second, compared with the animation's frames 192 (OS lit) and 323 (tagline)."""
import os, sys, threading, time
from PIL import Image, ImageChops, ImageStat
import vmlib
from vmlib import VM, say, install_unattended

iso, out = sys.argv[1], sys.argv[2]
ROOT = os.environ.get("GITHUB_WORKSPACE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../..")
THEME = f"{ROOT}/profile/airootfs/usr/share/plymouth/themes/faraday"
REF = {n: Image.open(f"{THEME}/frame-{n:03d}.png").convert("L") for n in (192, 323)}
OLD = os.environ.get("UPDATE_OLD_REF", "f266f58d72fead6408cc8b9e4bef74f482fe9c10")   # main with v1.16a's script
NEW = os.environ.get("GITHUB_SHA") or os.popen(f"git -C {ROOT} rev-parse HEAD").read().strip()
RAW = "https://raw.githubusercontent.com/FaradayMicrosystems/faradayos"
PW = "faraday"
# The installed system boots like a real one (rhgb quiet: the animation, not boot text); a serial console would
# make Plymouth show text instead, so it ignores that
vmlib.KS_INSTALL = vmlib.KS_INSTALL.replace('--append="console=tty0 console=ttyS0,115200"',
                                            '--append="console=tty0 console=ttyS0,115200 rhgb quiet plymouth.ignore-serial-consoles"')
vm = VM(out, iso=iso, gpu="std")


def looks_like(im, n):
    s = min(im.width / 1920, im.height / 1080, 1)
    ref = REF[n].resize((int(1280 * s), int(276 * s)))
    x, y = int((im.width - 1920 * s) / 2 + 320 * s), int((im.height - int(1080 * s)) / 2 + 432 * s)
    crop = im.convert("L").crop((x, y, x + ref.width, y + ref.height))
    return ImageStat.Stat(ImageChops.difference(crop, ref), mask=ref.point(lambda v: 255 if v > 60 else 0)).mean[0]


class Recorder(threading.Thread):
    def __init__(self, name, frames):
        super().__init__(daemon=True)
        self.tag, self.on, self.n, self.last = name, True, 0, None
        self.best = {k: (999, 0) for k in frames}

    def run(self):
        t0 = time.time(); ppm = f"{vm.W}/rec-{self.tag}.ppm"
        while self.on:
            t = time.time() - t0
            try:
                vm.qmp("screendump", filename=ppm)
                im = Image.open(ppm).convert("RGB"); im.load()
                for k in self.best:
                    d = looks_like(im, k)
                    if d < self.best[k][0]:
                        self.best[k] = (round(d, 1), round(t, 1))
                small = im.resize((480, 270))
                if self.last is None or ImageStat.Stat(ImageChops.difference(small, self.last)).mean[0] > 0.15:
                    small.save(f"{vm.W}/{self.tag}-{t:06.1f}s.jpg"); self.last = small
                self.n += 1
            except Exception:  # noqa: BLE001  (QEMU gone at power-off)
                if vm.qemu.poll() is not None:
                    break
            time.sleep(0.4)

    def finish(self):
        self.on = False; self.join(10)
        ok = all(b[0] < 40 for b in self.best.values())
        say("RESULT", self.tag, "animation shown:", ok, "best match (difference, seconds):", self.best, "pictures", self.n)
        return ok


def boot(tag):
    vm.start(live=False)
    r = Recorder(tag, (192, 323)); r.start()
    vm.login_root(user="root", password=PW)
    time.sleep(15)
    ok = r.finish()
    vm.report(f"{tag}: splash journal", vm.run(
        "journalctl -b --no-pager -o short-monotonic | grep -E 'splash-wait|plymouth|faraday-splash' | cut -c1-200 | head -30; "
        "journalctl -b --no-pager | grep -c 'avc:  denied'; "
        "getent hosts raw.githubusercontent.com || echo NO-DNS; "
        "journalctl -b --no-pager | grep 'avc:  denied' | grep -oE 'comm=\"[^\"]+\"|tcontext=[^ ]+' | sort | uniq -c | sort -rn | head -12"))
    return ok


def shutdown(tag):
    r = Recorder(tag, (192,)); r.start()
    vm.shutdown(timeout=240)
    return r.finish()


def labels(tag):
    vm.report(f"{tag}: SELinux", vm.run(
        "getenforce; ls -Zd / /usr /etc /usr/share/plymouth/themes/faraday/faraday.script /usr/libexec/faraday/splash-wait; "
        "echo user_tmp_t files: $(find / /usr /etc -xdev -context '*user_tmp_t*' 2>/dev/null | wc -l); "
        "cat /usr/share/faraday/version; ls -la /boot/initramfs-*", 600))


def as_tester(script, ref, log, timeout=5400, local=False):
    if local:  # this checkout's copy, over the test's own file server (no DNS needed: the broken labels can stop it)
        vm.write_file(f"/home/tester/{script}", open(f"{ROOT}/fedora/fix/{script}").read())
        cmd = (f"chown tester: /home/tester/{script} && runuser -u tester -- env HOME=/home/tester USER=tester LOGNAME=tester "
               f"bash /home/tester/{script} < /dev/null > /root/{log} 2>&1; echo rc=$?")
        r = vm.run(cmd, timeout)
        vm.report(f"{script} (this checkout)", r + "\n" + vm.run(f"tail -n 40 /root/{log}"))
        return "rc=0" in r
    cmd = (f"nm-online -q -t 90; curl -fsSL --retry 5 --retry-delay 5 --retry-all-errors -o /home/tester/{script} {RAW}/{ref}/fedora/fix/{script} && chown tester: /home/tester/{script} && "
           f"runuser -u tester -- env HOME=/home/tester USER=tester LOGNAME=tester FARADAY_REF={ref} "
           f"bash /home/tester/{script} < /dev/null > /root/{log} 2>&1; echo rc=$?")
    r = vm.run(cmd, timeout)
    vm.report(f"{script} @ {ref[:9]}", r + "\n" + vm.run(f"tail -n 40 /root/{log}"))
    return "rc=0" in r


res = {}
try:
    vm.start(live=True, extra_append="plymouth.ignore-serial-consoles")
    vm.login_root()
    install_unattended(vm)
    res["1 boot, fresh install"] = boot("1-boot-installed")
    # sudo without a password for tester, so the scripts run unattended (a person types the password once instead)
    # (sudo -v asks anyway while the wheel rule also matches, unless verifypw=any; zz- so no later file overrides it)
    vm.run("printf 'Defaults:tester verifypw=any\\ntester ALL=(ALL) NOPASSWD: ALL\\n' > /etc/sudoers.d/zz-vmtest; "
           "chmod 440 /etc/sudoers.d/zz-vmtest; runuser -u tester -- sudo -n -v && echo SUDO-OK")
    labels("fresh install")
    res["old update script ran"] = as_tester("update-faradayos.sh", OLD, "update-old.log")
    labels("after old update script")
    res["2 shutdown, after old update"] = shutdown("2-shutdown-after-old-update")
    res["3 boot, after old update"] = boot("3-boot-after-old-update")
    res["fix-labels ran"] = as_tester("fix-labels.sh", NEW, "fix-labels.log", 1800, local=True)
    labels("after fix-labels")
    res["4 shutdown, after fix-labels"] = shutdown("4-shutdown-after-fix")
    res["5 boot, after fix-labels"] = boot("5-boot-after-fix")
    res["new update script ran"] = as_tester("update-faradayos.sh", NEW, "update-new.log")
    labels("after new update script")
    res["6 shutdown, after new update"] = shutdown("6-shutdown-after-new-update")
    res["7 boot, after new update"] = boot("7-boot-after-new-update")
finally:
    vm.stop()
    vm.report("summary", "\n".join(f"{k}: {v}" for k, v in res.items()))
must = [k for k in res if k[0] in "14567" or k.endswith("ran")]
sys.exit(0 if must and all(res[k] for k in must) and len(res) == 13 else 1)
