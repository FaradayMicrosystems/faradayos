#!/usr/bin/env python3
"""Password storage (keyring): a new user signs in with their password, on the login screen and on the TTY2 text
sign-in, and an app must be able to save and read a secret with no question asked. Runs from the live ISO."""
import json, sys, time, urllib.request
from vmlib import VM, say

iso, out = sys.argv[1], sys.argv[2]
vm = VM(out, iso=iso)
PW = "faraday"

STATE = """#!/bin/bash
# Run as the signed-in user, inside their session's D-Bus
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
echo "daemons:"; pgrep -u "$(id -u)" -a 'gnome-keyring|kwalletd|ksecretd|kded'
echo "owner:"; busctl --user list --no-pager | grep -iE 'secret|kwallet|keyring'
echo "default:"; timeout 20 gdbus call --session -d org.freedesktop.secrets -o /org/freedesktop/secrets -m org.freedesktop.Secret.Service.ReadAlias default
echo "locked:"; timeout 20 gdbus call --session -d org.freedesktop.secrets -o /org/freedesktop/secrets/aliases/default -m org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked
echo "store:"; printf s3cret | timeout 25 secret-tool store --label=vmtest app vmtest; echo "rc=$?"
echo "read: $(timeout 20 secret-tool lookup app vmtest)"
echo "files:"; ls -la ~/.local/share/keyrings ~/.local/share/kwalletd 2>&1
echo "electron (what AppImages use):"
env $(systemctl --user show-environment | grep -E '^(XDG_CURRENT_DESKTOP|DESKTOP_SESSION|GNOME_DESKTOP_SESSION_ID)=') \\
    WAYLAND_DISPLAY=$(ls $XDG_RUNTIME_DIR | grep -E '^wayland-[0-9]+$' | head -1) \\
    timeout -k 5 40 /opt/electron/electron --no-sandbox --ozone-platform=wayland /opt/electron-test </dev/null >/tmp/electron-$(id -u).out 2>/tmp/electron-$(id -u).err
pkill -9 -u "$(id -u)" -x electron
grep '^KEYRING' /tmp/electron-$(id -u).out || echo "no answer (waiting on a prompt?)"
systemctl --user show-environment | grep -E 'DESKTOP|KEYRING|SSH_AUTH'
"""


def check(user, how):
    uid = vm.run(f"id -u {user}").strip()
    vm.write_file("/usr/local/bin/keyring-state", STATE)
    s = vm.run(f"chmod 755 /usr/local/bin/keyring-state; runuser -u {user} -- env XDG_RUNTIME_DIR=/run/user/{uid} "
               f"HOME=/home/{user} /usr/local/bin/keyring-state 2>&1", 320)
    vm.report(f"{how} {user}", s)
    vm.shot(f"{how}-{user}", user=user, uid=uid)
    ok = "read: s3cret" in s and "available=true" in s
    say("RESULT", how, user, "saves a secret with no prompt:", ok)
    if not ok:
        vm.note(f"{how}: app could not save a secret without a prompt")
    return ok


def add_electron():
    """The runtime most AppImages carry: its safeStorage says whether an app sees a usable keyring."""
    v = json.load(urllib.request.urlopen("https://registry.npmjs.org/electron/latest"))["version"]
    urllib.request.urlretrieve(f"https://github.com/electron/electron/releases/download/v{v}/electron-v{v}-linux-x64.zip",
                               f"{vm.W}/xfer/electron.zip")
    vm.run("mkdir -p /opt/electron /opt/electron-test")
    vm.write_file("/opt/electron-test/package.json", '{"name":"keyringtest","version":"1.0.0","main":"main.js"}')
    vm.write_file("/opt/electron-test/main.js", """const { app, safeStorage } = require('electron');
app.whenReady().then(() => {
  const ok = safeStorage.isEncryptionAvailable();
  console.log('KEYRING desktop=' + process.env.XDG_CURRENT_DESKTOP + ' available=' + ok + ' backend=' + safeStorage.getSelectedStorageBackend());
  app.exit(0);
});
""")
    say("electron", v, vm.run(f"curl -sf http://10.0.2.2:{vm.http_port}/electron.zip -o /var/tmp/e.zip && "
                              "python3 -m zipfile -e /var/tmp/e.zip /opt/electron && chmod -R a+rX /opt/electron && "
                              "chmod 755 /opt/electron/electron /opt/electron/chrome_crashpad_handler; rm -f /var/tmp/e.zip; ls /opt/electron | wc -l", 300))


def new_user(user):
    vm.run(f"useradd -m -G wheel {user}; echo '{user}:{PW}' | chpasswd")


def greeter_sign_in(user):
    vm.run(f"printf '[Last]\\nSession=/usr/share/wayland-sessions/faradayos.desktop\\nUser={user}\\n' > /var/lib/sddm/state.conf; "
           "chown sddm:sddm /var/lib/sddm/state.conf; systemctl restart sddm.service; sleep 40", 200)
    vm.shot(f"greeter-{user}", user=user)
    vm.type(PW); vm.key("enter")
    time.sleep(75)
    vm.report(f"sessions {user}", vm.run("loginctl list-sessions --no-pager; journalctl -b --no-pager -o short-monotonic | "
              "grep -iE 'keyring|kwallet|sddm-helper|pam_' | cut -c1-240 | tail -40"))


def text_sign_in(user):
    vm.run("systemctl stop sddm.service; systemctl restart getty@tty2.service; chvt 2; sleep 6", 60)
    vm.type(user + "\n"); time.sleep(4); vm.type(PW + "\n")
    time.sleep(75)


def end_user(user):
    vm.run(f"loginctl terminate-user {user}; sleep 8", 60)


ok = []
try:
    vm.start(live=True)
    vm.login_root()
    vm.wait_desktop()
    vm.report("packages", vm.run("rpm -qa | grep -iE 'keyring|kwallet|ksecret|libsecret|gcr|seahorse|portal|^pam' | sort"))
    vm.report("pam", vm.run("grep -nE 'keyring|kwallet' /etc/pam.d/* /usr/lib/pam.d/* 2>/dev/null; echo ---; cat /etc/pam.d/sddm; echo --- login; "
                            "cat /etc/pam.d/login; ls /usr/lib64/security | grep -E 'keyring|kwallet'"))
    vm.report("services", vm.run("grep -l 'secrets\\|Secret' /usr/share/dbus-1/services/* /usr/share/xdg-desktop-portal/portals/*; "
                                 "grep -H . /usr/share/xdg-desktop-portal/*portals.conf /etc/xdg/xdg-desktop-portal/* 2>/dev/null; "
                                 "grep -H 'Exec\\|OnlyShowIn' /etc/xdg/autostart/*keyring*; systemctl --global --no-pager list-unit-files | grep -iE 'keyring|kwallet|secret'"))
    # Like an installed PC: no live user, login screen on
    vm.run("systemctl stop getty@tty2.service; loginctl terminate-user liveuser; sleep 5; rm -rf /run/systemd/system/getty@tty2.service.d; "
           "systemctl unmask --runtime sddm.service ryoku-greeter-guard.service getty@tty1.service; userdel -rf liveuser; systemctl daemon-reload", 90)
    add_electron()
    new_user("greta"); greeter_sign_in("greta"); ok.append(check("greta", "greeter")); end_user("greta")
    # Second sign-in: the same keyring must open again
    greeter_sign_in("greta"); ok.append(check("greta", "greeter-again")); end_user("greta")
    new_user("terry"); text_sign_in("terry"); ok.append(check("terry", "text"))
finally:
    vm.stop()
sys.exit(0 if len(ok) == 3 and all(ok) else 1)
