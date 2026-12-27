#!/usr/bin/env python3
"""Installer opens by itself on the live USB; Hardened picked on its first page ends up on the installed system;
trust/untrust and going back to Standard work. On an ISO older than v1.14a, this checkout's files are put in first."""
import io, os, sys, tarfile, time
import vmlib
from vmlib import VM, say, install_unattended

iso, out = sys.argv[1], sys.argv[2]
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
vm = VM(out, iso=iso)
bad = []


def check(name, ok, detail=""):
    say(("PASS  " if ok else "FAIL  ") + name, detail if not ok else "")
    if not ok:
        bad.append(name); vm.note(name + " " + str(detail)[-600:])


def overlay():
    """The files this feature adds, as a tar for older ISOs."""
    b = io.BytesIO()
    exe = ("usr/bin/", "dispatcher.d/", "livesys-ryoku")
    def f(t):
        t.uid = t.gid = 0; t.uname = t.gname = "root"
        t.mode = 0o755 if t.isdir() or any(x in t.name for x in exe) else 0o644
        return t
    with tarfile.open(fileobj=b, mode="w:gz") as t:
        for root, paths in (("fedora/overlay", ["usr/bin/faraday-harden", "usr/bin/faraday-install", "usr/bin/faraday-vr-check", "usr/share/faraday/hardened",
                             "usr/lib/systemd/system/faraday-harden-pending.service", "etc/xdg/autostart/faraday-install-live.desktop",
                             "usr/share/anaconda/post-scripts/92-faraday-hardened.ks"]),
                            ("fedora/quickshell/overlay", ["usr/share/faraday/installer-welcome", "usr/libexec/livesys/sessions.d/livesys-ryoku"])):
            for p in paths:
                t.add(f"{REPO}/{root}/{p}", p, filter=f)
    return b.getvalue()


def windows():
    return vm.as_user("niri msg windows")


try:
    vm.start(live=True)
    vm.login_root()
    old = "NEW" not in vm.run("test -x /usr/bin/faraday-harden && echo N''EW")
    say("ISO already has the feature:", not old)
    check("desktop starts", vm.wait_desktop())
    if old:
        vm.write_file("/root/overlay.tgz", overlay())
        vm.run("setenforce 0; tar -xzf /root/overlay.tgz -C / --no-same-owner; restorecon -RF /usr/bin/faraday-* /usr/share/faraday /etc/xdg/autostart; "
               "install -d -o liveuser -g liveuser /run/faraday; pkill -f 'qs -c welcome'")
        vm.run("grep -q faraday-harden /usr/share/anaconda/interactive-defaults.ks || cat /usr/share/anaconda/post-scripts/9?-faraday-*.ks >> /usr/share/anaconda/interactive-defaults.ks")
        time.sleep(3)
        # inside the signed-in session, like the autostart entry (elsewhere it gets no admin rights)
        vm.run("systemd-run --user -M liveuser@.host --collect -p ExitType=cgroup --unit=app-faraday-install faraday-install --live")
        vmlib.KS_INSTALL += "%post --nochroot\ntar -xzf /root/overlay.tgz -C \"${ANA_INSTALL_PATH:-/mnt/sysroot}\" --no-same-owner\n" \
                            "chroot \"${ANA_INSTALL_PATH:-/mnt/sysroot}\" systemctl enable faraday-harden-pending.service\n%end\n"
    w = ""
    for _ in range(24):
        w = windows()
        if "Install FaradayOS" in w: break
        time.sleep(5)
    check("installer page opens by itself", "Install FaradayOS" in w, w)
    time.sleep(4)
    check("first-run tour stays closed on the live USB", "Welcome to" not in w, w)
    vm.shot("installer-first-page")
    vm.key("right"); time.sleep(2); vm.shot("installer-hardened-warning")
    vm.key("enter")
    ok = False
    for _ in range(40):
        time.sleep(5)
        if "UP" in vm.run("pgrep -f bin/anaconda >/dev/null && ls /run/anaconda/backend_ready >/dev/null 2>&1 && echo UP"):
            ok = True; break
    c = vm.run("cat /run/faraday/install-profile")
    check("choice is saved", c.strip() == "hardened", c)
    check("the installer itself opens", ok, "" if ok else vm.run("cat /run/user/1000/faraday-install.log; pgrep -af liveinst; journalctl -b --no-pager | grep -iE 'pkexec|polkit|liveinst' | tail -8"))
    time.sleep(25); vm.shot("installer-open")
    # What the open installer has loaded to run after the install, from its script service's own log (it leaves scripts out
    # of GenerateKickstart). Fedora 45 silently dropped the drop-in folder, so check the real thing.
    k = vm.run("cat /tmp/*.log /tmp/anaconda*/*.log 2>/dev/null | grep -a Process_kickstart | cut -c1-6000; journalctl -b --no-pager -o cat | grep -a Process_kickstart | cut -c1-6000")
    vm.report("what the installer will run", k)
    # the log names script objects, not their text: remove-liveuser, NVIDIA and the two Hardened parts make four
    check("installer has loaded the after-install scripts", max([l.count("AnacondaKSScript object") for l in k.split("\n")] or [0]) >= 4, k)
    vm.report("live windows", windows())
    vm.run("pkill -f webui-desktop; pkill -f bin/anaconda; pkill -f liveinst; sleep 5; pkill -9 -f bin/anaconda; rm -rf /run/anaconda /tmp/anaconda*; anaconda-cleanup >/dev/null 2>&1", 180)
    # An unattended install does not read the installer's defaults file: give it the same scripts
    import glob
    vmlib.KS_INSTALL += "".join(open(f).read() for f in sorted(glob.glob(f"{REPO}/fedora/overlay/usr/share/anaconda/post-scripts/9?-faraday-*.ks")))
    check("install finishes", install_unattended(vm))

    vm.start(live=False)
    vm.login_root(user="root", password="faraday")
    for _ in range(40):          # first start: finishes the lockdown if the installer could not
        if "WAIT" not in vm.run("systemctl is-active faraday-harden-pending.service | grep -q activating && echo WAIT; systemctl is-system-running | grep -qE 'starting|initializing' && echo WAIT"): break
        time.sleep(15)
    check("NVIDIA boot options are set", "modprobe.blacklist=nouveau" in vm.run("cat /proc/cmdline"))
    vm.report("harden log", vm.run("cat /var/log/faraday-harden.log; journalctl -b -u faraday-harden-pending --no-pager | tail -30; ls /etc/faraday"))
    if "LEFT" in vm.run("test -e /etc/faraday/harden-pending && echo LEFT"): check("lockdown finished", False)
    vm.send("systemctl reboot\r"); vm.read_until("Linux version|Command line", 300); vm.buf = b""
    vm.login_root(user="root", password="faraday")
    time.sleep(40)
    st = vm.run("faraday-harden status; echo rc=$?")
    vm.report("status hardened", st)
    check("every Hardened setting is on", "rc=0" in st and "Profile: hardened" in st, st)
    fw = vm.run("firewall-cmd --get-default-zone; firewall-cmd --get-active-zones; firewall-cmd --info-zone=faraday-hardened")
    check("firewall zone in use, no ports open", "faraday-hardened" in fw.split("\n")[0] and "DROP" in fw and "faradayos-vr" not in fw, fw)
    f = vm.run("systemctl --failed --no-legend --plain")
    vm.report("failed services", f)
    for _ in range(24):
        sd = vm.run("systemctl is-active sddm; true")
        if "\nactive" in "\n" + sd: break
        time.sleep(5)
    check("login screen runs", "\nactive" in "\n" + sd, sd + vm.run("systemctl status sddm --no-pager | tail -15"))
    vm.shot("hardened-login-screen")
    n = vm.run("curl -sS -o /dev/null -w '%{http_code}' https://flathub.org; runuser -u tester -- unshare -Ur true && echo USERNS-OK", 90)
    check("internet and sandboxes still work", ("200" in n or "307" in n) and "USERNS-OK" in n, n)
    t = vm.run("faraday-harden trust; sleep 3; firewall-cmd --get-active-zones; systemctl is-active avahi-daemon", 90)
    check("trust opens this network", "is trusted" in t and "FedoraWorkstation" in t and t.strip().endswith("\nactive"), t)
    e = vm.run("faraday-vr-check --fix-system; systemctl is-enabled avahi-daemon; firewall-cmd --permanent --zone=faraday-hardened --list-services", 60)
    check("the VR helper leaves Hardened alone", "faradayos-vr" not in e and "enabled" not in e.replace("disabled", ""), e)
    t = vm.run("faraday-harden untrust; sleep 3; firewall-cmd --get-active-zones; systemctl is-active avahi-daemon", 90)
    check("untrust closes it", "no longer" in t and "FedoraWorkstation" not in t and "inactive" in t, t)
    o = vm.run("faraday-harden off; echo rc=$?; cat /etc/faraday/profile; firewall-cmd --get-default-zone; ls /etc/sysctl.d | grep hardened; "
               "grubby --info=DEFAULT | grep -o slab_nomerge; grep -o slab_nomerge /etc/default/grub; systemctl is-enabled dnf5-automatic.timer dnf-automatic.timer; systemctl is-active avahi-daemon", 180)
    vm.report("back to standard", o)
    check("back to Standard", "rc=0" in o and "standard" in o and "slab_nomerge" not in o and "99-z-faraday" not in o
          and "faraday-hardened" not in o and "\nenabled" not in o, o)
    say("RESULT:", "PASS" if not bad else "FAILED: " + "; ".join(bad))
finally:
    vm.stop()
sys.exit(1 if bad else 0)
