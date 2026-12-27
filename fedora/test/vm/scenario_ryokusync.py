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


PAGES = """ryoku-account style bar dock launcher window-style fonts-icons animations lock-screen subshells subshell-settings parts desktop-dock quick-settings notifications sounds clipboard game-bar window-behaviour shortcuts app-rules window-manager hyprdrive displays keyboard mouse-touchpad wifi ethernet vpn dns bluetooth phone ryoku-apps oni-helper installed-apps default-apps startup-apps terminal screen-capture voice-typing add-ons users sign-in power graphics performance time-language backup-import system-check about updates""".split()
BROKEN = r"unavailable|is not a type|non-existent|Syntax error|is not installed|Failed to load|Expected token|not a function"


def pages(tag, shots=()):
    """Opens every page of Settings. Returns the pages that did not open and the load errors Settings logged."""
    vm.as_user("nohup qs -c hub >/tmp/hub.log 2>&1 &"); time.sleep(15)
    miss = []
    for p in PAGES:
        vm.as_user(f"qs -c hub ipc call nav open {p}"); time.sleep(1.5)
        if p not in vm.as_user("qs -c hub ipc call nav section"): miss.append(p)
        if p in shots: time.sleep(2); vm.shot(f"{tag}-{p}")
    e = vm.run(f"grep -aE '{BROKEN}' /tmp/hub.log | sed -E 's/\\x1b\\[[0-9;]*m//g' | sort -u | cut -c1-300 | head -40")
    vm.report(f"settings pages {tag}", f"did not open: {miss}\n{e}"); vm.run("pkill -f 'qs -c hub'"); time.sleep(3)
    return miss, {l for l in e.split("\n") if l.strip()}


def left():
    t = vm.run(f"diff -rq {S} {Q} | wc -l").strip()
    return int(t) if t.isdigit() else -1


try:
    vm.start(live=True); vm.login_root()
    check("desktop starts", vm.wait_desktop())
    time.sleep(50)      # the loading picture covers the screen for up to 45 s on a slow computer
    vm.report("before", vm.run(f"rpm -q ryoku-desktop; diff -rq {S} {Q} | head"))
    good_miss, good_err = pages("new")
    # What yesterday's half repair left behind: the real Settings of Ryoku 1.1 in the home folder, on a 2.1 system, plus
    # shell files that no longer load and one the new version does not have
    vm.report("old settings", vm.run("cd /root && curl -fsSL https://codeload.github.com/Ryoku-dev/ryoku/tar.gz/v1.1.0 | tar -xz && "
              f"mv {Q}/hub /root/hub-new && cp -r ryoku-1.1.0/ryoku/hub/quickshell {Q}/hub && chown -R liveuser: {Q}/hub && ls {Q}/hub/pages | head -5", 300))
    vm.as_user("nohup qs -c hub >/tmp/hub-old.log 2>&1 &"); time.sleep(15); vm.shot("old-settings")
    vm.report("old settings log", vm.run("tail -40 /tmp/hub-old.log")); vm.run("pkill -f 'qs -c hub'")
    vm.run(f"sed -i '1i import Not.There 1.0' {Q}/shell/ShellBody.qml; echo x > {Q}/stage/Old.qml")
    vm.as_user("systemctl --user restart ryoku-shell.service"); time.sleep(12)
    n = left(); check("desktop files are out of step", n >= 3, n); vm.shot("broken")
    vm.run(f"echo mine > {H}/.config/ryoku/keepme.json; chown liveuser {H}/.config/ryoku/keepme.json")
    vm.write_file("/tmp/fix-desktop.sh", open(f"{REPO}/fedora/fix/fix-desktop.sh").read())
    # not on the console itself: sudo clears what is waiting there
    vm.as_user("nohup bash /tmp/fix-desktop.sh </dev/null >/tmp/fix.log 2>&1 &"); time.sleep(75); r = vm.run("cat /tmp/fix.log"); vm.report("fix-desktop", r)
    check("fix-desktop.sh repairs it", "Ready." in r, r)
    check("settings are kept", "mine" in vm.run(f"cat {H}/.config/ryoku/keepme.json"))
    vm.shot("repaired")
    miss, err = pages("repaired", ("animations", "shortcuts", "window-manager", "displays", "graphics", "launcher"))
    check("every Settings page opens after the repair", set(miss) <= set(good_miss), miss)
    check("no Settings page has load errors after the repair", err <= good_err, sorted(err - good_err))
    vm.report("errors a clean FaradayOS has too", "\n".join(sorted(good_err)) + f"\npages: {good_miss}")
    vm.as_user("nohup bash /tmp/fix-desktop.sh --undo </dev/null >/tmp/undo.log 2>&1 &"); time.sleep(40); u = vm.run("cat /tmp/undo.log")
    check("undo puts the old files back", "as they were" in u and left() >= 3, u)
    base = f"{REPO}/fedora/quickshell/overlay"
    vm.write_file("/usr/libexec/faraday/ryoku-sync", open(base + "/usr/libexec/faraday/ryoku-sync").read()); vm.run("chmod 755 /usr/libexec/faraday/ryoku-sync")
    for f in ("faraday-ryoku-sync.path", "faraday-ryoku-sync-update.service", "faraday-ryoku-sync.service"):
        vm.write_file("/usr/lib/systemd/system/" + f, open(f"{base}/usr/lib/systemd/system/{f}").read().replace("ConditionKernelCommandLine=!rd.live.image\n", ""))   # this test runs on the live system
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
