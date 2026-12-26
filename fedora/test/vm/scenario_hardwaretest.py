#!/usr/bin/env python3
"""Checks faraday-hardware-test itself: a normal live start must pass, a start without rhgb must fail, and the report
must not contain the user or computer name."""
import os, re, sys, time
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../overlay/usr/bin/faraday-hardware-test")
vm = VM(out, iso=iso, gpu="std")
res = {}


def go(tag, logo):
    vm.start(live=True, extra_append="plymouth.ignore-serial-consoles")
    vm.login_root(); vm.wait_desktop(tries=30); time.sleep(10)
    vm.write_file("/tmp/hwtest", open(SRC).read())
    vm.run("chmod 755 /tmp/hwtest")
    t = vm.as_user(f"HOME=/home/liveuser /tmp/hwtest --logo {logo} && echo exit=0 || echo exit=1")
    vm.report(tag, t)
    vm.report(tag + " privacy", vm.run("grep -nE \"liveuser|$(hostname)|UUID|serial\" /home/liveuser/faraday-hardware-test.txt && echo LEAK || echo CLEAN"))
    vm.stop()
    return t


try:
    res["normal"] = go("normal", "yes")
    cfg = f"{vm.W}/boot/EFI/BOOT/grub.cfg"
    old = open(cfg).read()
    open(cfg, "w").write(re.sub(r" rhgb\b", "", old))
    res["norhgb"] = go("no rhgb", "no")
finally:
    vm.stop()
ok = "exit=0" in res.get("normal", "") and "exit=1" in res.get("norhgb", "") and "no rhgb" in res.get("norhgb", "")
say("RESULT hardwaretest", ok)
if not ok:
    vm.note("faraday-hardware-test gave the wrong verdict")
sys.exit(0 if ok else 1)
