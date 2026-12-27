#!/usr/bin/env python3
"""Config Backup on the real desktop: back up, change the setup, use the backup, undo. Puts this checkout's files in first
when the ISO does not have them (older than v1.15a)."""
import io, json, os, sys, tarfile, time
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
vm = VM(out, iso=iso)
bad = []
S = "/home/liveuser/.config/ryoku/shell.json"


def check(name, ok, detail=""):
    say(("PASS  " if ok else "FAIL  ") + name, "" if ok else detail)
    if not ok:
        bad.append(name); vm.note(name + " " + str(detail)[-600:])


def fc(*a, timeout=300):
    t = vm.as_user("faraday-config " + " ".join(a), timeout=timeout)
    vm.report("faraday-config " + a[0], t)
    try:
        return json.loads([l for l in t.split("\n") if l.startswith("{")][-1])
    except (IndexError, ValueError):
        return {"error": t}


try:
    vm.start(live=True); vm.login_root()
    check("desktop starts", vm.wait_desktop())
    time.sleep(50)      # the loading picture covers the screen for up to 45 s on a slow computer
    if "NEW" not in vm.run("test -x /usr/bin/faraday-config && echo N''EW"):
        b = io.BytesIO()
        with tarfile.open(fileobj=b, mode="w:gz") as t:
            for p in ("usr/bin/faraday-config", "usr/share/faraday/config-backup", "usr/share/applications/faraday-config.desktop"):
                t.add(f"{REPO}/fedora/quickshell/overlay/{p}", p)
        vm.write_file("/root/c.tgz", b.getvalue())
        vm.run("tar -xzf /root/c.tgz -C / --no-same-owner; chmod 755 /usr/bin/faraday-config")
    vm.run("pkill -f 'qs -c welcome'; pkill -f installer-welcome"); time.sleep(3)
    vm.as_user("nohup faraday-config >/tmp/cb.log 2>&1 &"); time.sleep(12)
    w = vm.as_user("niri msg windows"); check("window opens", "Config Backup" in w, w + vm.run("cat /tmp/cb.log"))
    vm.shot("config-backup-window")
    vm.run("pkill -f config-backup")
    vm.as_user("echo 'font_size 13' >> ~/.config/kitty/kitty.conf")
    wall = "cat /home/liveuser/.local/state/ryoku-wallpaper 2>/dev/null; cat /home/liveuser/.cache/ryogami/outputs.json 2>/dev/null"
    vm.report("wallpaper before", vm.run(wall))
    b = fc("backup"); check("backup is made", "path" in b, b)
    z = "~/Config*/*.zip"
    vm.report("zip", vm.as_user("python3 -m zipfile -l ~/Config*/*.zip"))
    c = fc("check", z); check("backup opens", "Wallpaper" in c.get("parts", []), c)
    h0 = vm.run(f"python3 -c \"import json;d=json.load(open('{S}'));print(json.dumps(d,sort_keys=True))\" | md5sum")
    # a different setup: another wallpaper, another window gap, another terminal font size
    vm.as_user("cp $(ls /usr/share/wallpapers/*/contents/images/*.png /usr/share/ryoku/**/*.jpg /usr/share/backgrounds/*/*/*.png 2>/dev/null | tail -1) /tmp/other.png; ryogami wallpaper set --screen '*' /tmp/other.png")
    vm.as_user("sed -i 's/font_size 13/font_size 21/' ~/.config/kitty/kitty.conf"); time.sleep(8)
    changed = vm.run(wall); vm.shot("changed-setup")
    a = fc("apply", z); check("backup is used", a.get("ok") is True, a)
    time.sleep(25); vm.shot("after-apply")
    check("desktop is running after it", vm.wait_desktop(tries=24))
    now = vm.run(wall); vm.report("wallpaper after", now)
    check("wallpaper came back", "faradayos-setup" in now and now != changed, now)
    check("terminal settings came back", "13" in vm.run("grep font_size /home/liveuser/.config/kitty/kitty.conf"))
    check("window manager settings are valid", "valid" in vm.as_user("niri validate"))
    u = fc("undo"); check("undo works", u.get("ok") is True, u)
    time.sleep(20); vm.shot("after-undo")
    check("undo brought the changed setup back", "21" in vm.run("grep font_size /home/liveuser/.config/kitty/kitty.conf"))
    check("desktop is running after undo", vm.wait_desktop(tries=24))
    say("RESULT:", "PASS" if not bad else "FAILED: " + "; ".join(bad))
finally:
    vm.stop()
sys.exit(1 if bad else 0)
