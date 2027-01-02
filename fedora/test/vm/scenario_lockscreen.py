#!/usr/bin/env python3
"""FaradayOS Dusk lock screen + sign-in screen (v1.19a). Boots the live ISO, lays this checkout's skin and
rebrand-ryoku.py over it (so a release ISO can test a branch), then:
  lock: liveuser locks with `ryoku-shell lock`; screenshots idle (painting only), after a mouse move (prompt),
        after a wrong password (message) and after the right one (unlocked, lock client gone);
  sign-in: like an installed PC (login screen on, no live user): the greeter shows Dusk; wrong then right
        password signs a new user in.
Run twice: gpu std tests the sign-in screen, gpu virgl the lock screen (Ryoku needs 3D)."""
import io, os, sys, tarfile, time
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso)
PW = "faraday"
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
OV = REPO + "/fedora/quickshell/overlay"
ok = {}


def send_checkout_files():
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as t:
        t.add(OV + "/usr/share/faraday/lockscreen", "usr/share/faraday/lockscreen")
        t.add(OV + "/usr/share/faraday/rebrand-ryoku.py", "usr/share/faraday/rebrand-ryoku.py")
    open(f"{vm.W}/xfer/lock.tgz", "wb").write(buf.getvalue())
    vm.report("lay skin", vm.run(
        f"curl -sf http://10.0.2.2:{vm.http_port}/lock.tgz | tar -xzf - --no-same-owner -C / && "
        "chmod 755 /usr/share/faraday/rebrand-ryoku.py && restorecon -RF /usr/share/faraday; "
        "FARADAY_NO_MKCONFIG=1 /usr/share/faraday/rebrand-ryoku.py --verbose 2>&1 | grep -iE 'qylock|sddm|lock|error|rebrand-ryoku:' ; "
        "/usr/share/faraday/rebrand-ryoku.py --check; echo check=$?; "
        "grep -H Name= /usr/share/sddm/themes/ryoku/theme/metadata.desktop; cat /usr/share/sddm/themes/ryoku/theme.conf; "
        "ls -la /home/liveuser/.local/share/qylock/themes/ /etc/skel/.local/share/qylock/themes/; "
        "grep -H . /home/liveuser/.config/qylock/theme /etc/skel/.config/qylock/theme", 300))


def lock_client():
    return vm.run("P=$(pgrep -f 'lock_shell|quickshell-lockscreen' | tail -1); if [ -n \"$P\" ]; then ps -o pid,args -p $P; "
                  "tr '\\0' '\\n' < /proc/$P/environ | grep -E '^QS_THEME'; else echo NONE; fi")


def lock_test():
    vm.run(f"echo liveuser:{PW} | chpasswd")
    vm.shot("desktop before lock")
    # The live USB runs no ryoku-shell daemon ("ryoku-shell lock" answers "daemon not reachable"), so start the lock
    # launcher the daemon would start (same lock client, same skin lookup).
    # The live USB never lays Ryoku's in-session lock for liveuser (installed PCs get it at first sign-in): lay it.
    vm.report("lay in-session lock", vm.as_user(
        "test -x ~/.local/share/quickshell-lockscreen/lock.sh || RYOKU_QYLOCK_USER_ONLY=1 RYOKU_QYLOCK_MODE=live "
        "/usr/share/ryoku/lockscreen/install-qylock 2>&1 | tail -15; ls -la ~/.local/share/quickshell-lockscreen/lock.sh "
        "~/.local/share/qylock/themes/; cat ~/.config/qylock/theme", timeout=300))
    sid = vm.run("loginctl list-sessions --no-legend | awk '$3==\"liveuser\" && $4==\"seat0\" {print $1; exit}'").strip()
    vm.report("shell daemon", vm.as_user("systemctl --user --no-pager status ryoku-shell.service 2>&1 | head -15; ls /run/user/1000/"))
    vm.as_user(f"(export XDG_SESSION_ID={sid}; ryoku-shell lock >/tmp/lock.log 2>&1 || setsid ryoku-qylock-lock >>/tmp/lock.log 2>&1 &)")
    time.sleep(10)
    running = lock_client()
    vm.report("lock client after ryoku-shell lock", running)
    b_idle = vm.shot("locked idle (painting only)")
    time.sleep(25)
    vm.shot("locked 35s later (mist, flying foxes?)")
    vm.move(700, 400); time.sleep(0.3); vm.move(960, 560); time.sleep(1.5)
    vm.shot("locked after mouse move (prompt)")
    vm.type("wrongpass"); time.sleep(0.5)
    vm.shot("locked typing")
    vm.key("enter"); time.sleep(6)
    vm.shot("locked wrong password")
    vm.type(PW); vm.key("enter"); time.sleep(10)
    vm.shot("after right password (desktop)")
    after = lock_client()
    vm.report("lock log", vm.run("cat /tmp/lock.log | tail -60; journalctl -b --no-pager -o cat | grep -iE 'qylock|lockscreen|theme' | tail -40"))
    vm.report("lock client after unlock", after)
    ok["locked with Dusk"] = "QS_THEME=faradayos/dusk" in running
    ok["unlocked by the right password"] = "NONE" in after
    ok["lock screen not black"] = (b_idle or 0) > 20


def greeter_test():
    vm.run("systemctl stop getty@tty2.service; loginctl terminate-user liveuser; sleep 5; rm -rf /run/systemd/system/getty@tty2.service.d; "
           "systemctl unmask --runtime sddm.service ryoku-greeter-guard.service getty@tty1.service; userdel -rf liveuser; systemctl daemon-reload", 90)
    vm.run(f"useradd -m -G wheel -c 'Greta Tester' greta; echo 'greta:{PW}' | chpasswd; "
           "printf '[Last]\\nSession=/usr/share/wayland-sessions/faradayos.desktop\\nUser=greta\\n' > /var/lib/sddm/state.conf; "
           "chown sddm:sddm /var/lib/sddm/state.conf; systemctl restart sddm.service; sleep 40", 200)
    vm.report("new account got the skin", vm.run("ls -la /home/greta/.local/share/qylock/themes/; cat /home/greta/.config/qylock/theme"))
    b = vm.shot("sign-in screen idle")
    time.sleep(20)
    vm.shot("sign-in screen 20s later")
    vm.move(700, 400); time.sleep(0.3); vm.move(960, 560); time.sleep(1.5)
    vm.shot("sign-in screen after mouse move")
    vm.type("wrongpass"); vm.key("enter"); time.sleep(6)
    vm.shot("sign-in screen wrong password")
    vm.type(PW); vm.key("enter"); time.sleep(60)
    vm.shot("after sign-in", user="greta", uid=int(vm.run("id -u greta").strip() or 1001))
    s = vm.run("loginctl list-sessions --no-pager; journalctl -b -u sddm --no-pager -o cat | tail -30")
    vm.report("sessions", s)
    ok["sign-in screen not black"] = (b or 0) > 20
    ok["signed in from the sign-in screen"] = "greta" in s.split("journalctl")[0] if s else False


try:
    vm.start(live=True)
    vm.login_root()
    vm.wait_desktop()
    send_checkout_files()
    # gpu std: no 3D, so the FaradayOS session starts KDE Plasma (desktop-session) and there is no Ryoku lock to test,
    # but screendump shows the sign-in screen. virgl: niri + Ryoku run, screenshots come from grim.
    if vm.gpu == "std":
        greeter_test()
    else:
        lock_test()
finally:
    vm.stop()
for k, v in ok.items():
    say("RESULT", k, "PASS" if v else "FAIL")
    if not v:
        vm.note(k + ": failed")
sys.exit(0 if ok and all(ok.values()) else 1)
