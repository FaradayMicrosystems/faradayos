#!/usr/bin/env python3
"""Boots a FaradayOS live ISO in QEMU and starts the installer the way the desktop icon does.

Checks that the live desktop survives the installer starting, and saves screenshots and logs.
Usage: live-installer-test.py ISO OUTDIR [--mem MiB] [--minutes N]
Needs: qemu-system-x86_64, 7z, python3-pil. Uses KVM when /dev/kvm is usable.
"""
import argparse, json, os, re, socket, subprocess, sys, time

ap = argparse.ArgumentParser()
ap.add_argument("iso")
ap.add_argument("out")
ap.add_argument("--mem", type=int, default=4096)
ap.add_argument("--minutes", type=int, default=6, help="how long to watch after the installer starts")
ap.add_argument("--boot-timeout", type=int, default=1500)
ap.add_argument("--compositor", default="kwin_wayland", help="compositor process name (pgrep -x)")
ap.add_argument("--shell", default="plasmashell", help="desktop shell process name of liveuser (pgrep -x pattern)")
ap.add_argument("--shell-cmdline", action="store_true", help="match --shell against the full command line (pgrep -f)")
ap.add_argument("--launcher-entry", action="store_true",
                help="the desktop has no desktop icons: the installer must be listed in the app launcher "
                     "(liveuser's liveinst.desktop without NoDisplay=true or Hidden=true)")
ap.add_argument("--account-page", action="store_true",
                help="the installer itself must ask for the user account: its 'Create account' page must not be "
                     "hidden (nothing else on the installed system creates a user)")
ap.add_argument("--no-stuck-popup", action="store_true",
                help="fail if a notification card (layer ryoku-notifications) is still on screen 30 s after the desktop settles")
ap.add_argument("--login-screen", action="store_true",
                help="after the installer test, start the installed system's login screen (SDDM) and check its greeter runs")
ap.add_argument("--prep", default="", help="shell command to run as root in the live system before the installer starts")
a = ap.parse_args()
COMP, SHELL = a.compositor, a.shell
SHOPT = "-f" if a.shell_cmdline else "-x"

os.makedirs(a.out, exist_ok=True)
W = os.path.abspath(a.out)
LOG = open(os.path.join(W, "serial.log"), "wb")
kvm = os.access("/dev/kvm", os.R_OK | os.W_OK)
mult = 1 if kvm else 6  # software emulation is much slower


def say(*m):
    print(time.strftime("%H:%M:%S"), *m, flush=True)


# Kernel, initrd and boot options from the ISO itself
subprocess.run(["7z", "x", "-y", f"-o{W}/boot", a.iso, "images/pxeboot/vmlinuz", "images/pxeboot/initrd.img",
                "EFI/BOOT/grub.cfg"], check=True, stdout=subprocess.DEVNULL)
cfg = open(f"{W}/boot/EFI/BOOT/grub.cfg").read()
cmdline = re.search(r"^\s*linux\s+/images/pxeboot/vmlinuz\s+(.*)$", cfg, re.M).group(1)
cmdline = re.sub(r"\b(quiet|rhgb|rd\.live\.check)\b", "", cmdline)
cmdline = " ".join(cmdline.split()) + " console=tty0 console=ttyS0,115200"
say("boot options:", cmdline)

disk = f"{W}/disk.qcow2"
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", disk, "64G"], check=True)
for s in ("serial.sock", "qmp.sock"):
    if os.path.exists(f"{W}/{s}"):
        os.unlink(f"{W}/{s}")
qemu = subprocess.Popen([
    "qemu-system-x86_64", "-machine", "q35", "-accel", "kvm" if kvm else "tcg",
    "-cpu", "host" if kvm else "max", "-smp", "4", "-m", str(a.mem),
    "-device", "virtio-vga", "-display", "none",
    "-device", "qemu-xhci", "-device", "usb-tablet", "-device", "usb-kbd",
    "-drive", f"file={a.iso},media=cdrom,readonly=on,if=none,id=cd", "-device", "ide-cd,drive=cd",
    "-drive", f"file={disk},if=virtio",
    "-netdev", "user,id=n0", "-device", "virtio-net-pci,netdev=n0",
    "-kernel", f"{W}/boot/images/pxeboot/vmlinuz", "-initrd", f"{W}/boot/images/pxeboot/initrd.img",
    "-append", cmdline,
    "-serial", f"unix:{W}/serial.sock,server=on,wait=off",
    "-qmp", f"unix:{W}/qmp.sock,server=on,wait=off",
], stdout=open(f"{W}/qemu.log", "w"), stderr=subprocess.STDOUT)
say("QEMU started, KVM" if kvm else "QEMU started, software emulation (slow)")


def connect(path):
    for _ in range(100):
        try:
            s = socket.socket(socket.AF_UNIX)
            s.connect(path)
            return s
        except OSError:
            time.sleep(0.2)
    sys.exit("cannot connect to " + path)


ser = connect(f"{W}/serial.sock")
ser.settimeout(1)
qmp = connect(f"{W}/qmp.sock")
qf = qmp.makefile("rw")
qf.readline()
qf.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); qf.flush(); qf.readline()
buf = b""


def read_until(pattern, timeout, want_hit=False):
    """Reads serial output until regex `pattern` matches; returns the text before the match."""
    global buf
    end = time.time() + timeout * mult
    rx = re.compile(pattern.encode())
    while time.time() < end:
        m = rx.search(buf)
        if m:
            out, hit, buf = buf[:m.start()], m.group(0), buf[m.end():]
            return out.decode(errors="replace") + ("\0" + hit.decode(errors="replace") if want_hit else "")
        if qemu.poll() is not None:
            raise RuntimeError("QEMU exited")
        try:
            d = ser.recv(65536)
        except socket.timeout:
            continue
        LOG.write(d); LOG.flush()
        buf += d
    raise TimeoutError(pattern)


def send(text):
    ser.sendall(text.encode())


n = 0


def run(cmd, timeout=120):
    """Runs a shell command on the serial console and returns its output."""
    global n
    n += 1
    mark = f"__END{n}__"
    send(f"{cmd}; echo {mark[:5]}''{mark[5:]}\r")
    out = read_until(re.escape(mark) + r"\r?\n", timeout)
    out = re.sub(r"\x1b\][^\x07\x1b]*(\x07|\x1b\\)|\x1b\[[0-9;?]*[a-zA-Z]|\r", "", out)  # terminal escapes
    out = "\n".join(l for l in out.split("\n") if "__END" not in l).strip("\n")
    return re.sub(r"^(\$ )+", "", out)  # the shell prompt printed after the previous command


shot_n = 0


def shot(name):
    global shot_n
    shot_n += 1
    ppm = f"{W}/shot.ppm"
    qf.write(json.dumps({"execute": "screendump", "arguments": {"filename": ppm}}) + "\n"); qf.flush()
    while True:
        r = json.loads(qf.readline())
        if "return" in r or "error" in r:
            break
    try:
        from PIL import Image
        from PIL import ImageStat
        im = Image.open(ppm)
        im.save(f"{W}/{shot_n:02d}-{name}.png")
        return round(ImageStat.Stat(im.convert("L")).mean[0])  # 0 = black screen
    except Exception as e:  # noqa: BLE001
        say("screenshot failed:", e)


def report(title, text):
    open(f"{W}/{re.sub(r'[^a-z0-9]+', '-', title.lower()).strip('-')}.txt", "w").write(text)
    print(f"::group::{title}\n{text}\n::endgroup::", flush=True)


result = {"booted": False, "desktop": False, "installer_window": False, "session_survived": False,
          "installer_calm": False}
if a.launcher_entry:
    result["installer_in_launcher"] = False
if a.account_page:
    result["installer_asks_for_user"] = False
if a.login_screen:
    result["login_screen"] = False
if a.no_stuck_popup:
    result["no_stuck_popup"] = False
    result["ghost_fix_in_session"] = False
    result["wallpaper_toast_off"] = False
# The v0.72 crash: the installer's keyboard page looped, starting thousands of keyboard tasks. A normal start needs a few.
MAX_TASKS = 300
try:
    read_until(r"login: ", a.boot_timeout)
    say("serial login prompt")
    time.sleep(3)
    send("root\r")  # the live system's root account has no password
    if read_until(r"(Password: |# )", 120, want_hit=True).endswith("Password: "):
        send("\r")
        read_until(r"# ", 60)
    send("export PS1='$ ' TERM=dumb; bind 'set enable-bracketed-paste off'; stty -echo cols 250; dmesg -n 1\r")
    read_until(r"\$ ", 30)
    result["booted"] = True
    say("logged in as root on serial console")

    # Wait for the live desktop (Plasma, or the --compositor/--shell given) to be up
    for _ in range(120):
        p = run(f"pgrep -u liveuser {SHOPT} '{SHELL}' >/dev/null && pgrep -x {COMP} >/dev/null && echo UP || echo DOWN")
        if "UP" in p:
            break
        time.sleep(5)
    time.sleep(20 * mult)
    result["desktop"] = "UP" in p
    say("desktop up:", result["desktop"], "screen brightness:", shot("desktop"))
    report("before", run(
        "uname -r; free -m; cat /proc/cmdline; loginctl list-sessions; systemctl --failed --no-pager; "
        "ps -eo pid,user,rss,cmd --sort=-rss | head -25; "
        "ls -la ~liveuser/Desktop; head -3 /etc/sudoers.d/*; ls /etc/polkit-1/rules.d"))
    # How long the desktop took to come up after the TTY2 sign-in, and what it waited on
    report("session start", run(
        "journalctl -b --no-pager -o short-monotonic | grep -iE 'session opened for user liveuser|user@1000|"
        "import-environment|niri|ryoku-bootstrap|graphical-session|xdg-desktop-autostart|wireplumber|Startup finished' | "
        "grep -v audit | cut -c1-220 | head -80; "
        "systemd-analyze --user -M liveuser@.host critical-chain niri.service --no-pager 2>&1 | head -30; "
        "systemd-analyze --user -M liveuser@.host blame --no-pager 2>&1 | head -20; "
        "journalctl -b --no-pager -o short-monotonic _UID=1000 | cut -c1-220 | head -60", 300))
    # What is on screen at first sign-in: every layer surface (bar, toasts, popups) and window, the autostart
    # apps that ran, and what the shell logged about notifications. Finds stray boxes like the empty card that
    # showed at the top right of v0.89e.
    report("on screen at first sign-in", run(
        "S=$(ls /run/user/1000/niri.*.sock 2>/dev/null | head -1); "
        "for q in layers windows; do echo \"== niri msg $q\"; "
        "runuser -u liveuser -- env NIRI_SOCKET=$S XDG_RUNTIME_DIR=/run/user/1000 niri msg $q 2>&1 | head -80; done; "
        "echo '== autostart services'; "
        "systemctl --user -M liveuser@.host list-units --all --no-pager --plain 'app-*@autostart.service' 2>&1 | head -40; "
        "echo '== notifications and shell warnings'; "
        "journalctl -b --no-pager -o short-monotonic _UID=1000 | grep -iE 'notif|kdialog|qs\\[|quickshell|ryogami' | "
        "cut -c1-220 | tail -60", 300))
    if a.launcher_entry:
        # The launcher uses the first liveinst.desktop in liveuser's XDG data dirs; it skips NoDisplay/Hidden entries
        st = run("for d in ~liveuser/.local/share /usr/local/share /usr/share; do f=$d/applications/liveinst.desktop; "
                 "[ -f \"$f\" ] && { echo \"entry=$f\"; grep -E '^(Name|Exec|NoDisplay|Hidden)=' \"$f\"; "
                 "grep -qE '^(NoDisplay|Hidden)=true' \"$f\" && echo LAUNCHER=HIDDEN || echo LAUNCHER=SHOWN; break; }; done; "
                 "grep -E '^NoDisplay=' /usr/share/applications/liveinst.desktop")
        report("installer in the app launcher", st)
        result["installer_in_launcher"] = "LAUNCHER=SHOWN" in st
        say("installer listed in the app launcher:", result["installer_in_launcher"])
    kwin_before = run(f"pgrep -x {COMP}").strip()
    shell_before = run(f"pgrep -u liveuser {SHOPT} '{SHELL}'").strip()

    if a.prep:
        report("prep", run(a.prep + " 2>&1 | tail -n 30", 900))

    # Start the installer the way the desktop icon and the Welcome app do (Exec=liveinst, in the Plasma session)
    say("starting installer")
    run("date +%s > /tmp/faraday-t0")
    run("systemd-run --user -M liveuser@.host --unit=faraday-test-liveinst --collect liveinst")
    t0 = time.time()
    while time.time() - t0 < a.minutes * 60 * mult:
        time.sleep(15)
        st = run(f"echo kwin=$(pgrep -x {COMP}) shell=$(pgrep -u liveuser {SHOPT} '{SHELL}') "
                 "anaconda=$(pgrep -f -c 'bin/anaconda') win=$(pgrep -c -f 'slitherer|firefox') "
                 "mem=$(free -m | awk '/Mem:/{print $7}')MB "
                 "tasks=$(grep -o 'Localization/Task/[0-9]*' /tmp/anaconda-webui.log 2>/dev/null | tail -1 | cut -d/ -f3)")
        say(st.strip(), "screen brightness:", shot("installer"))
        if "win=0" not in st:
            result["installer_window"] = True
    st = run(f"echo kwin=$(pgrep -x {COMP}) shell=$(pgrep -u liveuser {SHOPT} '{SHELL}')")
    result["session_survived"] = bool(kwin_before and shell_before) and \
        (f"kwin={kwin_before} " in st + " " and f"shell={shell_before} " in st + " ")
    say("session survived:", result["session_survived"])
    tasks = run("grep -o 'Localization/Task/[0-9]*' /tmp/anaconda-webui.log | tail -1 | cut -d/ -f3").strip()
    result["installer_calm"] = tasks.isdigit() and int(tasks) < MAX_TASKS
    say(f"installer keyboard tasks: {tasks or 'none'} (fewer than {MAX_TASKS} expected)")
    if a.account_page:
        # The installer's final settings (profile + /etc/anaconda/conf.d) are in /run/anaconda/anaconda.conf;
        # the web installer also logs every page it leaves out
        st = run("echo profile=$(sed -n 's/^profile_id *= *//p' /run/anaconda/anaconda.conf); "
                 "sed -n '/^hidden_webui_pages/,/^[^[:space:]]/p' /run/anaconda/anaconda.conf; "
                 "echo pages_loaded=$(grep -c 'Loading initial data' /tmp/anaconda-webui.log); "
                 "echo accounts_hidden_in_log=$(grep -c \"Screen 'anaconda-screen-accounts' will not be displayed\" "
                 "/tmp/anaconda-webui.log)")
        report("installer: create account page", st)
        hidden = st.split("pages_loaded=")[0]
        result["installer_asks_for_user"] = ("hidden_webui_pages" in hidden and "anaconda-screen-accounts" not in hidden
                                             and "accounts_hidden_in_log=0" in st and "pages_loaded=0" not in st)
        say("installer asks for a user account:", result["installer_asks_for_user"])

    report("after", run(
        "free -m; loginctl list-sessions; systemctl --failed --no-pager; coredumpctl list --no-pager; "
        "ps -eo pid,user,rss,cmd --sort=-rss | head -30; systemctl --user -M liveuser@.host status faraday-test-liveinst --no-pager -l; "
        "coredumpctl info --no-pager 2>/dev/null | grep -E 'Executable:|Signal:|Timestamp:|Stack trace|^ +#([0-9]|1[0-9]) ' | head -150", 300))
    if a.login_screen:
        # The live USB turns the login screen off for itself (livesys-ryoku); an installed PC starts on it.
        # Start it the way an installed PC does and check its greeter comes up and stays up.
        st = run("systemctl unmask --runtime sddm.service ryoku-greeter-guard.service; systemctl daemon-reload; "
                 "systemctl start sddm.service; sleep 40; "
                 "echo greeter1=$(pgrep -c -f sddm-greeter); sleep 15; echo greeter2=$(pgrep -c -f sddm-greeter); "
                 "echo vt=$(cat /sys/class/tty/tty0/active); systemctl is-active sddm.service; "
                 "ps -eo pid,user,cmd | grep -E '[s]ddm|[w]eston' | cut -c1-200; "
                 "grep -H '' /usr/share/wayland-sessions/*.desktop | grep -E 'Name=|NoDisplay=|Exec='; "
                 "journalctl -b --no-pager -o short-monotonic -u sddm.service | cut -c1-220 | tail -40", 240)
        say("login screen:", shot("login-screen"))
        report("login screen", st)
        m1, m2 = re.search(r"greeter1=(\d+)", st), re.search(r"greeter2=(\d+)", st)
        result["login_screen"] = bool(m1 and m2 and int(m1.group(1)) > 0 and int(m2.group(1)) > 0)
        say("login screen greeter running:", result["login_screen"])

    if a.no_stuck_popup:
        # The empty box at the top right (v0.89e-v0.91e) was a notification card left on screen after sign-in.
        # Notifications vanish after 5 s, so 30 s after the desktop settled no card may be left: the
        # ryoku-notifications layer only exists while a card is shown.
        time.sleep(30)
        lay = run(
            "S=$(ls -t /run/user/1000/niri.*.sock 2>/dev/null | head -1); "
            "runuser -u liveuser -- env NIRI_SOCKET=$S XDG_RUNTIME_DIR=/run/user/1000 niri msg --json layers 2>&1 | "
            "python3 -c 'import json,sys; d=json.load(sys.stdin); print(\"NS=\" + \",\".join(sorted(l[\"namespace\"] for l in d)))' 2>&1",
            120)
        report("layers 30 s after sign-in", lay + "\nscreen brightness: %s" % shot("desktop-settled"))
        m = re.search(r"NS=(\S*)", lay)
        names = [x for x in (m.group(1).split(",") if m else []) if x]
        # The VM has no GPU for niri to draw with (virtio-vga, no 3D): niri then lists no layers at all and the
        # screenshot is black, so the layer test can only fail when it actually sees a card. What the VM can prove
        # is that the fixes are in what runs: every popup card list the shell can load carries the
        # ghost-card fix, and liveuser's Ryogami has the wallpaper toast off before it started.
        # Ryoku v2 moved the card list to NotificationColumn.qml (NotificationPopups.qml is only its loader):
        # in a folder that has the column, the column is the file that must carry the fix.
        fx = run(
            "F=; for d in /usr/share/ryoku/config/quickshell/shell/modules/notifications "
            "~liveuser/.config/quickshell/shell/modules/notifications /etc/xdg/quickshell/shell/modules/notifications; do "
            "if [ -f $d/NotificationColumn.qml ]; then F=\"$F $d/NotificationColumn.qml\"; "
            "elif [ -f $d/NotificationPopups.qml ]; then F=\"$F $d/NotificationPopups.qml\"; fi; done; "
            "echo FILES=$(echo $F | wc -w); for f in $F; do grep -q 'FaradayOS: no ghost cards' $f && echo FIXED $f || echo UNFIXED $f; done; "
            "grep -o '\"notifyOnWallpaperChange\": *[a-z]*' ~liveuser/.config/ryoku/ryogami.json 2>&1; "
            "journalctl -b --no-pager -o cat _UID=1000 | grep -c 'Wallpaper changed' | sed 's/^/TOASTS=/'", 120)
        report("ghost-card fix and wallpaper toast in the running session", fx)
        result["ghost_fix_in_session"] = "UNFIXED" not in fx and "FIXED " in fx
        result["wallpaper_toast_off"] = re.search(r'notifyOnWallpaperChange": *false', fx) is not None
        say("ghost-card fix in the running shell:", result["ghost_fix_in_session"],
            "wallpaper toast off:", result["wallpaper_toast_off"])
        result["no_stuck_popup"] = "ryoku-notifications" not in names
        say("no notification card left on screen:", result["no_stuck_popup"], names or "(niri lists no layers: no GPU in the VM)")

    # The job log is the only output some readers can see, so print the important parts there (filtered in the VM:
    # the serial line is too slow for the whole journal)
    pat = ("kwin|plasmashell|KCrash|dumped core|segfault|oom|Out of memory|Killed process|liveinst|pkexec|anaconda|"
           "webui|slitherer|Wayland connection|Removed session|session closed|plasmalogin|startplasma|nvidia|"
           "Failed to start|Traceback|memory pressure")
    report("journal", run(f"journalctl -b --no-pager -o short-monotonic | grep -iE '{pat}' | grep -v audit | "
                          "cut -c1-260 | tail -300", 300))
    report("oom", run("journalctl -b --no-pager -o short-monotonic -u systemd-oomd | tail -40; "
                      "dmesg | grep -iE 'oom|killed process' | tail -20", 120))
    report("anaconda.log", run("tail -n 30 /tmp/anaconda.log; ls -la /tmp", 120))
    report("installer window errors", run("grep -ihE -B2 -A6 'qt[.]qpa|platform plugin|slitherer|webui-desktop|cannot open display' /tmp/*.log 2>/dev/null | tail -60", 120))
    report("dbus.log + webui log", run("cat /tmp/dbus.log; tail -n 80 /tmp/anaconda-webui.log", 120))
    report("journal: first events after the installer started", run(
        "journalctl -b --no-pager -o short-monotonic --since=@$(cat /tmp/faraday-t0) | grep -v audit | "
        "grep -viE 'slitherer.*(Uncaught|ErrorBoundary)|^ +(Traceback|File|#)' | cut -c1-260 | head -250", 300))
    report("journal: keyboard and session", run(
        "journalctl -b --no-pager -o short-monotonic --since=@$(cat /tmp/faraday-t0) | "
        "grep -iE 'locale|kxkb|keyboard|layout|logout|ksmserver|Stopping|startplasma|plasmalogin|logind' | "
        "grep -v audit | cut -c1-260 | head -150", 300))
except Exception as e:  # noqa: BLE001
    say("test error:", repr(e))
    shot("error")
finally:
    json.dump(result, open(f"{W}/result.json", "w"), indent=1)
    say("result:", result)
    qemu.kill()

sys.exit(0 if all(result.values()) else 1)
