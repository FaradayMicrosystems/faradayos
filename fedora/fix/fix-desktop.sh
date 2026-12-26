#!/usr/bin/env bash
# FaradayOS: repairs the desktop after a Ryoku update left old files in your home folder
# (Settings will not open, or "Desktop failed to load").
#   bash fix-desktop.sh          repair        bash fix-desktop.sh --undo   go back
# Your settings (layout, dock, wallpaper, shortcuts) stay. It backs up first and deletes nothing.
set -euo pipefail
SRC=/usr/share/ryoku/config/quickshell
C="${XDG_CONFIG_HOME:-$HOME/.config}"
LAST="$HOME/.local/state/faraday/fix-desktop-last"
stop() { echo "STOPPED: $1"; exit 1; }
[ "$(id -u)" -ne 0 ] || stop "run this without sudo. It asks for your password itself."
grep -q FaradayOS /etc/os-release || stop "this is not a FaradayOS computer."
[ -f "$SRC/shell/shell.qml" ] || stop "the desktop's own files are missing from the system. Send this to Claude."
command -v ryoku >/dev/null || stop "ryoku is not installed. Send this to Claude."
differ() { diff -rq "$SRC" "$C/quickshell" 2>/dev/null | wc -l || true; }
shell_down() { systemctl --user stop ryoku-shell.service 2>/dev/null || true; pkill -u "$(id -u)" -f 'qs -c hub' 2>/dev/null || true; }
shell_up() { systemctl --user daemon-reload; systemctl --user reset-failed ryoku-shell.service 2>/dev/null || true; systemctl --user start ryoku-shell.service; }

if [ "${1:-}" = "--undo" ]; then
  B=$(cat "$LAST" 2>/dev/null) || stop "no backup found."
  [ -f "$B/complete" ] || stop "no backup found."
  N="$B/replaced-by-undo-$(date +%H%M%S)"; mkdir "$N"
  shell_down
  for d in quickshell ryoku niri; do
    [ -d "$B/$d" ] || continue
    if [ -d "$C/$d" ]; then mv "$C/$d" "$N/"; fi
    cp -a "$B/$d" "$C/$d"
  done
  shell_up; echo "Your files are back as they were before the repair."; exit 0
fi

echo "Computer: $(uname -n)"
echo "Ryoku: $(rpm -q --qf '%{VERSION}-%{RELEASE}' ryoku-desktop)"
before=$(differ); echo "Files in your home folder that do not match it: $before"

echo "1. Backing up"
B="$HOME/faraday-desktop-backup-$(date +%Y%m%d-%H%M%S)"; mkdir "$B"
for d in quickshell ryoku niri; do if [ -d "$C/$d" ]; then cp -a --reflink=auto "$C/$d" "$B/"; fi; done
touch "$B/complete"; mkdir -p "$(dirname "$LAST")"; echo "$B" > "$LAST"

echo "2. Putting FaradayOS names and logos back on the system's copy"
if [ -x /usr/share/faraday/rebrand-ryoku.py ]; then sudo /usr/share/faraday/rebrand-ryoku.py || echo "   (skipped: it reported a problem)"; fi

echo "3. Refreshing your copy (the desktop goes away for a moment)"
shell_down
ryoku materialize || { shell_up; stop "Ryoku could not refresh the files. To go back: bash $0 --undo"; }
Q="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/qmlcache"
if [ -d "$Q" ]; then mv "$Q" "$B/qmlcache"; fi
shell_up

echo "4. Checking"
sleep 15
after=$(differ)
log=$(ls -t "/run/user/$(id -u)"/quickshell/by-id/*/log.log 2>/dev/null | head -n 1 || true)
ok=1
if [ "$after" -eq 0 ]; then echo "   OK    all desktop files match"; else echo "   CHECK $after files still do not match:"; diff -rq "$SRC" "$C/quickshell" | head -n 5 || true; ok=0; fi
if systemctl --user is-active -q ryoku-shell.service; then echo "   OK    the desktop is running"; else echo "   CHECK the desktop is not running"; ok=0; fi
if [ -n "$log" ] && grep -q 'Configuration Loaded' "$log"; then echo "   OK    the desktop loaded without errors"; else echo "   CHECK no sign that the desktop loaded:"; [ -z "$log" ] || grep -i error "$log" | tail -n 5 || true; ok=0; fi
if [ "$ok" = 1 ]; then echo "Ready. Open Settings to check it."; else stop "copy everything above and send it to Claude. To go back: bash $0 --undo"; fi
