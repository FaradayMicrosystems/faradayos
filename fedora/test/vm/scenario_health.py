#!/usr/bin/env python3
"""FaradayOS Health on the live USB: the clean result, then with planted problems like those on Aurora's desktop
(20 stale Ryoku shell files from another version, one using a "motion enabled" setting; a failed system service
and a failed user service). Screenshots the window (checks and report pages), runs the shell fix, and checks that
the sign-in check opens the window by itself when something is red."""
import sys, time
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso)
H = "/usr/bin/faraday-health"
ok = True
try:
    vm.start(live=True)
    vm.login_root()
    vm.wait_desktop()
    vm.report("version", vm.run("cat /usr/share/faraday/version; rpm -q ryoku ryoku-desktop quickshell"))
    vm.report("clean: --check", vm.as_user(f"{H} --check", timeout=240))
    vm.report("clean: ryoku doctor --check (raw)", vm.as_user("ryoku doctor --check 2>&1 | tail -40", timeout=240))
    vm.as_user(f"niri msg action spawn -- {H}")
    time.sleep(40)
    vm.shot("health-clean")
    vm.report("windows", vm.as_user("niri msg windows"))
    vm.run("pkill -u liveuser -f 'qs -p /usr/share/faraday/health'")

    # Plant problems
    vm.run("Q=/home/liveuser/.config/quickshell; S=/usr/share/ryoku/config/quickshell; ls -d $Q || cp -r $S $Q; "
           "find $S -name '*.qml' | head -20 | while read f; do r=${f#$S/}; mkdir -p $Q/$(dirname $r); "
           "cp $f $Q/$r; printf '\\n// stale copy\\nproperty bool motionEnabled: true\\n' >> $Q/$r; done; "
           "d=$(dirname $(find $S -name '*.qml' | head -1)); cp $(find $S -name '*.qml' | head -1) $Q/${d#$S/}/OldPanel.qml; "
           "chown -R liveuser:liveuser $Q; "
           "printf '[Service]\\nExecStart=/bin/false\\n' > /etc/systemd/system/faraday-test-broken.service; "
           "mkdir -p /etc/systemd/user; printf '[Service]\\nExecStart=/bin/false\\n' > /etc/systemd/user/faraday-test-userfail.service; "
           "systemctl daemon-reload; systemctl start faraday-test-broken.service; echo planted", 120)
    vm.as_user("systemctl --user daemon-reload; systemctl --user start faraday-test-userfail.service; true")
    r = vm.as_user(f"{H} --check", timeout=240)
    vm.report("planted: --check", r)
    if "Desktop shell files" not in r or "faraday-test-broken" not in r:
        ok = False; vm.note("planted problems not all found")
    vm.as_user(f"niri msg action spawn -- {H}")
    time.sleep(40)
    vm.shot("health-red")
    vm.run("pkill -u liveuser -f 'qs -p /usr/share/faraday/health'")
    vm.as_user(f"niri msg action spawn -- env FARADAY_HEALTH_PAGE=report {H}")
    time.sleep(40)
    vm.shot("health-report")
    vm.run("pkill -u liveuser -f 'qs -p /usr/share/faraday/health'")
    rep = vm.as_user(f"{H} --report", timeout=240)
    vm.report("report text", rep)
    host = vm.run("hostname").strip()
    if host and host not in ("faradayos", "localhost", "localhost-live") and host in rep:
        ok = False; vm.note("hostname left in report")

    # Fixes
    r = vm.as_user(f"{H} --fix shell-restore; {H} --fix restart-user:faraday-test-userfail.service; {H} --check", timeout=300)
    vm.report("after shell fix: --check", r)
    if "Match the version FaradayOS ships" not in r:
        ok = False; vm.note("shell restore did not make the files match")

    # Sign-in check opens the window by itself when something is red
    vm.run("rm -f /home/liveuser/.local/state/faraday/health-shown")
    vm.as_user(f"niri msg action spawn -- env FARADAY_HEALTH_DELAY=1 {H} --login")
    time.sleep(90)
    vm.shot("health-at-sign-in")
    w = vm.as_user("niri msg windows")
    vm.report("sign-in: windows", w + "\n" + vm.run("cat /home/liveuser/.local/state/faraday/health.log"))
    if "FaradayOS Health" not in w:
        ok = False; vm.note("sign-in check did not open the window")
    vm.report("qs errors", vm.run("journalctl -b --no-pager -o cat | grep -iE 'health|qml' | grep -iE 'error|warn|unavailable|not a type' | tail -30"))
finally:
    vm.stop()
say("RESULT", "health", ok)
sys.exit(0 if ok else 1)
