#!/usr/bin/env python3
"""Claude Desktop from Quick Start: installs it with the Quick Start helper (as root, like the Install button),
then checks the app menu entry and opens the app as the desktop user. First on the live system, then on a fresh
install (signed in on the login screen)."""
import sys, time
from vmlib import VM, say, install_unattended

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso)
PW = "faraday"


def install_and_open(user, uid, how):
    r = vm.run("/usr/libexec/faraday/quickstart-system claudedesk 2>&1 | grep -vE '^ *[0-9]+ +[0-9.]+[KMG]? ' | tail -25", 1500)
    vm.report(f"{how}: Quick Start install", r)
    vm.report(f"{how}: files", vm.run(
        "ls -l /usr/bin/claude-desktop /usr/lib/claude-desktop/chrome-sandbox /usr/share/applications/com.anthropic.Claude.desktop; "
        "ls /usr/share/icons/hicolor/*/apps/claude-desktop* | head; "
        "ldd /usr/lib/claude-desktop/claude-desktop | grep 'not found'; echo ldd-done; df -h / /usr | tail -2"))
    vm.report(f"{how}: menu entry seen by user", vm.as_user(
        "for d in ${XDG_DATA_DIRS:-/usr/share}; do ls $d/applications 2>/dev/null | grep -i claude; done; echo XDG_DATA_DIRS=$XDG_DATA_DIRS",
        user=user, uid=uid))
    vm.as_user("nohup gtk-launch com.anthropic.Claude >/tmp/claude-gtk-launch.log 2>&1 &", user=user, uid=uid)
    time.sleep(10)
    vm.as_user("nohup /usr/bin/claude-desktop >/tmp/claude-direct.log 2>&1 &", user=user, uid=uid)
    time.sleep(50)
    vm.shot(f"{how}-claude-60s", user=None if how == "live" else user, uid=uid)
    w = vm.as_user("niri msg windows", user=user, uid=uid)
    vm.report(f"{how}: windows + logs", w + "\n--- ps\n" + vm.run(f"pgrep -u {user} -a claude | cut -c1-200 | head") +
              "\n--- gtk-launch\n" + vm.run("tail -40 /tmp/claude-gtk-launch.log") +
              "\n--- direct\n" + vm.run("tail -60 /tmp/claude-direct.log") +
              "\n--- journal\n" + vm.run("journalctl -b --no-pager -o cat | grep -iE 'claude|coredump|segfault' | tail -30"))
    ok = "Claude" in w or "anthropic" in w.lower()
    say("RESULT", how, "Claude window open:", ok)
    if not ok:
        vm.note(f"{how}: Claude Desktop window did not open")
    return ok


ok = []
try:
    vm.start(live=True)
    vm.login_root()
    vm.wait_desktop()
    vm.report("version", vm.run("cat /etc/faradayos-release /usr/share/faraday/VERSION 2>/dev/null; grep -i version /etc/os-release"))
    ok.append(install_and_open("liveuser", 1000, "live"))
    vm.run("pkill -u liveuser -f claude-desktop; rm -rf /usr/lib/claude-desktop /usr/bin/claude-desktop", 60)
    install_unattended(vm)
    vm.start(live=False)
    time.sleep(90)
    vm.login_root(user="root", password=PW)
    vm.run("printf '[Last]\\nSession=/usr/share/wayland-sessions/faradayos.desktop\\nUser=tester\\n' > /var/lib/sddm/state.conf; "
           "chown sddm:sddm /var/lib/sddm/state.conf; systemctl restart sddm.service; sleep 40", 200)
    vm.type(PW); vm.key("enter")
    time.sleep(90)
    vm.shot("installed-desktop", user="tester")
    ok.append(install_and_open("tester", vm.run("id -u tester").strip(), "installed"))
finally:
    vm.stop()
sys.exit(0 if len(ok) == 2 and all(ok) else 1)
