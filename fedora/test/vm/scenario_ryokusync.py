#!/usr/bin/env python3
"""Old desktop files in the home folder after a Ryoku update: fix-desktop.sh repairs them, and ryoku-sync does it by itself."""
import os, sys, time
from vmlib import VM, say
iso, out = sys.argv[1], sys.argv[2]
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
vm = VM(out, iso=iso); bad = []
H = "/home/liveuser"; Q = H + "/.config/quickshell"; S = "/usr/share/ryoku/config/quickshell"


def check(name, ok, detail=""):
    say(("PASS  " if ok else "FAIL  ") + name, "" if ok else detail)
    if not ok: bad.append(name); vm.note(name + " " + str(detail)[-700:])


def left():
    t = vm.run(f"diff -rq {S} {Q} | wc -l").strip()
    return int(t) if t.isdigit() else -1


try:
    vm.start(live=True); vm.login_root()
    check("desktop starts", vm.wait_desktop())
    time.sleep(50)      # the loading picture covers the screen for up to 45 s on a slow computer
    vm.report("before", vm.run(f"rpm -q ryoku-desktop; diff -rq {S} {Q} | head"))
    # What the update left behind: an old set that no longer loads, plus a file the new version does not have
    vm.run(f"sed -i '1i import Not.There 1.0' {Q}/shell/ShellBody.qml {Q}/hub/shell.qml; echo x > {Q}/stage/Old.qml")
    vm.as_user("systemctl --user restart ryoku-shell.service"); time.sleep(12)
    n = left(); check("desktop files are out of step", n >= 3, n); vm.shot("broken")
    vm.run(f"echo mine > {H}/.config/ryoku/keepme.json; chown liveuser {H}/.config/ryoku/keepme.json")
    vm.write_file("/tmp/fix-desktop.sh", open(f"{REPO}/fedora/fix/fix-desktop.sh").read())
    r = vm.as_user("bash /tmp/fix-desktop.sh; echo rc=$?", timeout=300); vm.report("fix-desktop", r)
    check("fix-desktop.sh repairs it", "Ready." in r and "rc=0" in r, r)
    check("settings are kept", "mine" in vm.run(f"cat {H}/.config/ryoku/keepme.json"))
    vm.shot("repaired")
    vm.as_user("nohup qs -c hub >/tmp/hub.log 2>&1 &"); time.sleep(15)
    w = vm.as_user("niri msg windows"); vm.shot("settings-open"); vm.report("windows", w)
    check("Settings opens", "hub" in w.lower() or "settings" in w.lower(), w + vm.run("tail -5 /tmp/hub.log"))
    u = vm.as_user("bash /tmp/fix-desktop.sh --undo; echo rc=$?", timeout=120)
    check("undo puts the old files back", "rc=0" in u and left() >= 3, u)
    base = f"{REPO}/fedora/quickshell/overlay"
    vm.write_file("/usr/libexec/faraday/ryoku-sync", open(base + "/usr/libexec/faraday/ryoku-sync").read()); vm.run("chmod 755 /usr/libexec/faraday/ryoku-sync")
    for f in ("faraday-ryoku-sync.path", "faraday-ryoku-sync-update.service", "faraday-ryoku-sync.service"):
        vm.write_file("/usr/lib/systemd/system/" + f, open(f"{base}/usr/lib/systemd/system/{f}").read())
    vm.run("restorecon -RF /usr/libexec/faraday /usr/lib/systemd/system; mkdir -p /var/lib/faraday; echo old > /var/lib/faraday/ryoku-synced; systemctl daemon-reload; systemctl start faraday-ryoku-sync.path")
    # any package change, as Discover or dnf would make
    vm.report("package change", vm.run("rpm -e --nodeps --justdb memtest86+; echo rc=$?"))
    for _ in range(24):
        time.sleep(5)
        if left() == 0: break
    time.sleep(10)
    vm.report("ryoku-sync", vm.run("journalctl -b -u faraday-ryoku-sync-update --no-pager | tail -20; cat /var/lib/faraday/ryoku-synced"))
    check("an update repairs it by itself", left() == 0, left())
    check("desktop runs after it", vm.wait_desktop(tries=24)); vm.shot("after-sync")
    say("RESULT:", "PASS" if not bad else "FAILED: " + "; ".join(bad))
finally:
    vm.stop()
sys.exit(1 if bad else 0)
