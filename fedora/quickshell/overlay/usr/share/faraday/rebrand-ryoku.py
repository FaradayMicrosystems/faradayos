#!/usr/bin/python3
"""FaradayOS Quickshell edition: put FaradayOS branding over the Ryoku desktop.

Ryoku (https://ryoku.dev, GPL-3.0) provides the shell. This script changes only
what a person sees: names in menus, settings and messages, logos, the default
wallpaper, the bar mark and fastfetch. Commands, file names, package names and
QML module names stay "ryoku", so Ryoku updates and tools keep working.

Runs at ISO build (kickstart %post) and after every dnf transaction
(zz-faraday-rebrand-ryoku.actions), because Ryoku updates put their files back.
Safe to run any number of times.

  rebrand-ryoku.py          apply
  rebrand-ryoku.py --check  list user-visible "Ryoku" left over; exit 1 if any
"""
import glob
import json
import os
import pwd
import re
import shutil
import subprocess
import sys

NAME = "FaradayOS"
BRAND = "/usr/share/faraday/brand"
MARK_PNG = BRAND + "/mark.png"
MARK_SVG = BRAND + "/mark.svg"
WORDMARK = BRAND + "/wordmark.png"
WALL = BRAND + "/wall.webp"
TOUR_FIGURE = BRAND + "/tour-figure.webp"

SHARE = "/usr/share/ryoku"
QML_ROOTS = [SHARE + "/config", SHARE + "/lockscreen", SHARE + "/reload-cover",
             SHARE + "/nomarchy"] + glob.glob("/usr/lib*/qt6/qml/Ryoku")
CATALOG_DIRS = [SHARE + "/i18n"] + glob.glob("/home/*/.local/share/ryoku/i18n")

# "Ryoku" as a word (also with a suffix: Ryoku's, Finnish Ryokun), but never a
# QML module path such as Ryoku.Ui, an identifier (RyokuPower) or a URL/owner
# (github.com/Ryoku-dev; ryoku.dev is lower case and never matches).
WORD = re.compile(r"(?<![A-Za-z0-9_@/.-])Ryoku(?![.][A-Za-z]|[A-Z0-9_]|-dev)")
# Ryoku's app store, shown as "Ryostore" (the command "ryostore" is lower case).
STORE = re.compile(r"(?<![A-Za-z0-9_@/.-])Ryo[sS]tore(?![A-Za-z0-9_])")
STORE_NAME = NAME + " Store"
STORE_UP = re.compile(r"(?<![A-Za-z0-9_@/.$-])RYOSTORE(?![A-Za-z0-9_])")
# Upper-case labels made of more than the bare word ("RYOKU FEDORA", "OPEN IN RYOKU HUB", "BROWSE RYOSTORE").
# Labels like these were left in the shell settings header and buttons (VM test, v0.91e). The bare "RYOKU" stays
# (an option value code compares against), except where it is assigned to a text property.
DISTRO_LABEL = re.compile(r"^RYOKU (FEDORA|ARCH|CACHYOS|VOID)$")
# Upper-case labels ("RYOKU", "RYOKU DEFAULT"). Catalog values only: in QML an
# upper-case "RYOKU" is also an option value code compares against.
WORD_UP = re.compile(r"(?<![A-Za-z0-9_@/.$-])RYOKU(?![A-Za-z0-9_])")

# The first-run tour. Its window title is a catalog string ("Welcome to Ryoku"),
# and Ryoku's niri config floats it by that exact title. Once the title says
# FaradayOS that rule no longer matches and niri tiles the tour into a column
# instead (off-centre, next to empty black space). This rule floats it again.
WELCOME_TITLE = "Welcome to " + NAME
NIRI_MARK = "// faradayos: first-run tour"
NIRI_RULE = NIRI_MARK + """ (managed by /usr/share/faraday/rebrand-ryoku.py)
window-rule {
    match title="^%s$"
    open-floating true
    default-column-width { fixed 1180; }
    default-window-height { fixed 760; }
}
""" % WELCOME_TITLE
# Faraday Quick Start's first-sign-in window (/usr/share/faraday/quickstart-welcome), styled like the tour:
# float it the same way.
QS_MARK = "// faradayos: quick start welcome"
QS_RULE = QS_MARK + """ (managed by /usr/share/faraday/rebrand-ryoku.py)
window-rule {
    match title="^Faraday Quick Start$"
    open-floating true
    default-column-width { fixed 980; }
    default-window-height { fixed 640; }
}
"""

# String literals that are not shown as text: notification app ids, a virtual
# camera/mic/hotspot name other code matches on, log messages, paths.
SKIP_LITERAL = re.compile(r"notify-send|app-name|Phone|Hotspot|Equalizer|did not load|"
                          r"://|~/|/usr/|Ryoku[.][A-Za-z]|Ryoku_|^Ryoku$")

changed = []


def write_if_changed(path, new, old):
    if new != old:
        with open(path, "w", encoding="utf-8") as f:
            f.write(new)
        changed.append(path)


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except (OSError, UnicodeDecodeError):
        return None


def brand_text(s):
    return STORE.sub(STORE_NAME, WORD.sub(NAME, s))


def brand_label(s):
    return STORE_UP.sub(NAME.upper() + " STORE", WORD_UP.sub(NAME.upper(), brand_text(s)))


def upper_label(s):
    """An upper-case QML label with RYOKU/RYOSTORE in it (never the bare option value "RYOKU")."""
    return s != "RYOKU" and (WORD_UP.search(s) or STORE_UP.search(s)) and s == s.upper()


# 1. Translation catalogs: change the shown text (values), keep the lookup keys.
def catalogs():
    for d in CATALOG_DIRS:
        for path in glob.glob(d + "/*.json"):
            if path.endswith("/langs.json"):
                continue
            old = read(path)
            if old is None or ("Ryoku" not in old and "RYOKU" not in old and "Ryostore" not in old
                                and "RyoStore" not in old and "RYOSTORE" not in old):
                continue
            try:
                data = json.loads(old)
            except ValueError:
                continue
            if not isinstance(data, dict):
                continue
            new = {k: brand_label(v) if isinstance(v, str) else v for k, v in data.items()}
            if new != data:
                write_if_changed(path, json.dumps(new, ensure_ascii=False, indent=2) + "\n", old)


# 1b. English. Ryoku 2's I18n never opens en.json (it maps every string to itself): in English tr() shows the
#     key as written, so "Welcome to Ryoku" stayed on the first-run tour although step 1 had changed en.json.
#     I18n does lay ~/.config/ryoku/i18n/<language>.json over every language, English too, so the branded
#     English strings go there: in the seed Ryoku copies into each new account (SHARE/config mirrors ~/.config),
#     and in each account that already exists. Strings a person put in that file themselves stay.
EN_OVERLAY = "ryoku/i18n/en.json"


def en_overlay_files():
    return [SHARE + "/config/" + EN_OVERLAY] + [d + "/" + EN_OVERLAY[len("ryoku/"):]
                                                for d in glob.glob("/home/*/.config/ryoku")]


def en_overlay_strings():
    try:
        data = json.loads(read(SHARE + "/i18n/en.json") or "{}")
    except ValueError:
        return {}
    keys = data.keys() if isinstance(data, dict) else []
    return {k: brand_label(k) for k in keys if brand_label(k) != k}


def en_overlay():
    ours = en_overlay_strings()
    if not ours:
        return
    for path in en_overlay_files():
        old = read(path)
        try:
            data = json.loads(old) if old else {}
        except ValueError:
            continue                # not ours to repair
        if not isinstance(data, dict):
            continue
        new = dict(data)
        for k, v in ours.items():
            if new.get(k, k) == k:  # missing, or still the Ryoku text
                new[k] = v
        if new == data:
            continue
        top = os.path.dirname(os.path.dirname(path))     # .../ryoku
        if not os.path.isdir(os.path.dirname(path)):
            os.makedirs(os.path.dirname(path))
            if path.startswith("/home/"):
                st = os.stat(top)
                os.chown(os.path.dirname(path), st.st_uid, st.st_gid)
        write_if_changed(path, json.dumps(new, ensure_ascii=False, indent=2, sort_keys=True) + "\n", old or "")
        if path.startswith("/home/"):
            st = os.stat(top)
            os.chown(path, st.st_uid, st.st_gid)


# 2. QML/JS: user-visible string literals that are not looked up in a catalog,
#    and the brand defaults (name and bar mark).
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')


def qml_literal(m, text):
    s = m.group(1)
    before = text[max(0, m.start() - 9):m.start()]
    if s == "Ryoku" and before.endswith(("? ", "author: ")):
        return '"%s"' % NAME       # shown values: style ? "Ryoku" : ..., author: "Ryoku"
    if s == "RYOKU" and before.endswith("text: "):
        return '"%s"' % NAME.upper()   # QS Bar settings header: text: "RYOKU"
    if DISTRO_LABEL.match(s):
        return '"%s"' % NAME.upper()   # Settings header "RYOKU FEDORA" (also a catalog key: shown as is)
    if upper_label(s) and not before.endswith(("tr(", ".t(")):
        return '"' + brand_label(s) + '"'  # upper-case labels outside the catalogs (catalog keys: step 1)
    if ("Ryoku" not in s and "Ryostore" not in s and "RyoStore" not in s) or SKIP_LITERAL.search(s):
        return m.group(0)
    if before.endswith("tr(") or before.endswith(".t("):
        return m.group(0)          # catalog key: translated through step 1
    return '"' + brand_text(s) + '"'


def qml():
    for root in QML_ROOTS:
        for dirpath, _, files in os.walk(root):
            for fn in files:
                if not fn.endswith((".qml", ".js", ".mjs")) or ".test." in fn:
                    continue
                path = os.path.join(dirpath, fn)
                old = read(path)
                if old is None or ("Ryoku" not in old and "Ryostore" not in old and "RyoStore" not in old
                                   and "RYOKU" not in old and "RYOSTORE" not in old
                                   and "markImage" not in old and "launcherLogoTextLabel" not in old):
                    continue
                new = LITERAL.sub(lambda m: qml_literal(m, old), old)
                # Notification titles: notify-send ... 'Ryoku' (the -a/--app-name ids stay)
                new = re.sub(r"(notify-send(?: -i [\w-]+)? )'Ryoku'", r"\1'%s'" % NAME, new)
                # First-run tour: the bar a new account really gets (QS Bar) is the one marked as the default
                if fn == "PageBars.qml" and '{ id: "qsbar"' in new and "recommended: true" in new:
                    new = new.replace(", recommended: true }", " }")
                    new = re.sub(r'(\{ id: "qsbar",[^\n]*?) \}', r'\1, recommended: true }', new, count=1)
                new = re.sub(r'(property string name:\s*)"Ryoku"', r'\1"%s"' % NAME, new)
                new = re.sub(r'(property string markImage:\s*)""', r'\1"%s"' % MARK_PNG, new)
                # QS Bar's launcher button spells the logo id in capitals: "ryoku" -> RYOKU.
                new = re.sub(r'(function launcherLogoTextLabel\(id\) \{\s*return )String\(id\)\.toUpperCase\(\)',
                             r'\1id === "ryoku" ? "%s" : String(id).toUpperCase()' % NAME.upper(), new)
                write_if_changed(path, new, old)


# 2a. Settings broken after a Ryoku update (FaradayOS v1.16a, Aurora's desktop Dec 2026). Each account runs its own
#     copy of the shell and Settings (~/.config/quickshell/<part>), laid by `ryoku materialize`. A plain dnf update
#     brought Ryoku 2.1.0 but refreshed only quickshell/shell: quickshell/hub stayed the 2.0 copy from the first
#     sign-in, which the 2.1.0 Ryoku.Ui library no longer fits ("Cannot assign to non-existent property def"), so
#     nearly every Settings page stayed empty. An account whose copy is missing a file the package ships gets the
#     config laid again, the way Ryoku's own updater does it (as that user; quickshell/ is never kept as an edit).
STATE_REL = ".local/state/ryoku/materialized"


def stale_accounts():
    base = SHARE + "/config/quickshell"
    if not os.path.isdir(base):
        return []
    shipped = [os.path.relpath(os.path.join(d, f), base) for d, _, fs in os.walk(base) for f in fs]
    out = []
    for home in glob.glob("/home/*"):
        mine = os.path.join(home, ".config/quickshell")
        if not os.path.isfile(os.path.join(home, STATE_REL)) or not os.path.isdir(mine):
            continue                # never signed in to the FaradayOS desktop: its first sign-in lays it
        if any(not os.path.exists(os.path.join(mine, rel)) for rel in shipped):
            out.append(home)
    return out


def stale_configs():
    if not shutil.which("ryoku"):
        return
    for home in stale_accounts():
        st = os.stat(home)
        try:
            user = pwd.getpwuid(st.st_uid).pw_name
        except KeyError:
            continue
        env = ["HOME=" + home, "XDG_CONFIG_HOME=" + home + "/.config", "USER=" + user, "LOGNAME=" + user,
               "PATH=/usr/local/bin:/usr/bin:/bin"]
        run = "/run/user/%d" % st.st_uid
        if os.path.isdir(run):
            env.append("XDG_RUNTIME_DIR=" + run)
        if os.geteuid() == 0:
            cmd = ["runuser", "-u", user, "--", "env", "-i"] + env + ["ryoku", "materialize"]
        elif os.getuid() == st.st_uid:
            cmd = ["ryoku", "materialize"]
        else:
            continue
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300)
        print("rebrand-ryoku: %s: Ryoku config laid again (%s)" % (home, "ok" if r.returncode == 0 else
              "failed: " + r.stdout.decode(errors="replace").strip()[-300:]))
        changed.append(home + "/.config/quickshell")


# 2b. Shell helpers: notification titles, and the shortcut hint that never closed on its own (VM test, v0.93e).
INTRO = "/usr/bin/ryoku-session-intro"
HINT_OLD = 'env "${qml_env[@]}" qs -c keys-hint &'
HINT_NEW = 'timeout 90 env "${qml_env[@]}" qs -c keys-hint &'


def scripts():
    for path in glob.glob("/usr/bin/ryoku*"):
        old = read(path)
        if old is None or not old.startswith("#!") or "notify-send" not in old:
            continue
        new = re.sub(r'(notify-send(?: -[ai] [\w-]+)* )"Ryoku"', r'\1"%s"' % NAME, old)
        write_if_changed(path, new, old)
    old = read(INTRO)
    if old and HINT_OLD in old and HINT_NEW not in old:
        write_if_changed(INTRO, old.replace(HINT_OLD, HINT_NEW), old)


# 3. Launcher entries.
def desktop_files():
    for path in glob.glob("/usr/share/applications/*.desktop"):
        old = read(path)
        if old is None or ("Ryoku" not in old and "Ryostore" not in old):
            continue
        new = re.sub(r"^((?:Name|GenericName|Comment|Keywords)(?:\[[^]]*\])?=.*)$",
                     lambda m: brand_text(m.group(1)), old, flags=re.M)
        write_if_changed(path, new, old)


# 3b. FaradayOS Store: its own icon (the launcher entry kept Ryoku's, Icon=ryostore).
#     Ryoku v1's store read the v1 catalogue from ryostore main after it moved to the "old" branch, so it showed
#     only Flathub apps; v1.02a's first fix pointed ~/.config/ryoku/ryostore-base at "old". Ryoku v2 (FaradayOS
#     v1.02a) reads its own catalogue from main, so that pointer would now break it: remove it. Other sources stay.
STORE_DESKTOP = "/usr/share/applications/ryostore.desktop"
STORE_ICON = "faradayos-store"
STORE_BASE_V1 = "https://raw.githubusercontent.com/ryoku-dev/ryostore/old"


def store_base_files():
    return glob.glob("/home/*/.config/ryoku")


def store():
    old = read(STORE_DESKTOP)
    if old:
        new = re.sub(r"^Icon=.*$", "Icon=" + STORE_ICON, old, flags=re.M)
        write_if_changed(STORE_DESKTOP, new, old)
    for d in store_base_files():
        path = os.path.join(d, "ryostore-base")
        if (read(path) or "").strip().rstrip("/") == STORE_BASE_V1:
            os.remove(path)
            changed.append(path)


# 3c. Ryoku v2 draws its 力 mark as a vector shape (RyokuMark, inside the compiled Lithic plugin), not from
#     brand.json: Settings' top-left corner, the Welcome tour, badges. Each use in the shipped QML becomes an
#     Image of the FaradayOS mark that keeps RyokuMark's ink/accent properties, so the code that sets them still
#     works. Shipped files and each account's copy are patched the same, so `ryoku doctor` sees no drift.
MARK_QML = ('Image { property color ink; property color accent; source: "file://%s"; '
            'fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; sourceSize.height: 256; ' % MARK_SVG)
MARK_USE = re.compile(r"(?<![\w.])RyokuMark\s*\{")


def mark_files():
    return [p for root in [SHARE + "/config/quickshell"] + glob.glob("/home/*/.config/quickshell")
            for p in glob.glob(root + "/**/*.qml", recursive=True)]


def marks():
    for path in mark_files():
        old = read(path)
        if not old or not MARK_USE.search(old) or "import QtQuick" not in old:
            continue
        write_if_changed(path, MARK_USE.sub(lambda m: MARK_QML, old), old)


# 4b. The screen between sign-in and the desktop shows the FaradayOS logo and nothing else. Ryoku writes
#     "LOADING DESKTOP" / "SHELL RELOADING" under its small default logo, and shows that default for a moment
#     while our picture (loading-desktop.png, set by libexec/faraday/loading-cover) is still being read. The label
#     goes, and the default logo only appears if there is no picture or it cannot be read. The "failed" text stays.
#     Shipped files and each account's copy are patched the same.
COVER_EDITS = {
    "ReloadCover.qml": ('visible: cover.phase !== "failed" && media.showingDefault && cover.mediaOpacity > 0',
                        'visible: false'),
    "ReloadMedia.qml": ('readonly property bool showingDefault: forceDefault || !customReady\n',
                        'readonly property bool showingDefault: forceDefault || (!customReady'
                        ' && (mediaError || !(wantsImage || wantsVideo)))\n'),
}


def cover_files():
    return [p for p in mark_files() if "/reload-cover/" in p and os.path.basename(p) in COVER_EDITS]


def loading_cover():
    for path in cover_files():
        old = read(path)
        if old:
            write_if_changed(path, old.replace(*COVER_EDITS[os.path.basename(path)]), old)


# 4. Logos: any Ryoku logo file gets the FaradayOS one, same file name.
def same(a, b):
    try:
        with open(a, "rb") as x, open(b, "rb") as y:
            return x.read() == y.read()
    except OSError:
        return False


def put(src, dst):
    if os.path.exists(src) and not same(src, dst):
        shutil.copyfile(src, dst)
        changed.append(dst)


def logos():
    roots = [SHARE] + glob.glob("/usr/lib*/qt6/qml/Ryoku")
    for root in roots:
        for dirpath, _, files in os.walk(root):
            for fn in files:
                path = os.path.join(dirpath, fn)
                if fn in ("logo-mark.png", "logo-mark-v2.png", "fastfetch-emblem.png") or \
                        (fn == "icon.png" and dirpath.endswith("/brand")):
                    put(MARK_PNG, path)
                elif fn == "logo.png" and "reload-cover" in dirpath:
                    put(WORDMARK, path)
                elif fn.endswith(".svg") and fn.startswith("logo"):
                    if "Ryoku logo" in (read(path) or "") or fn == "logo-mark.svg":
                        put(MARK_SVG, path)
    # app icons: Ryoku installs its logo as the icon of its own apps (Hub and others)
    for path in glob.glob("/usr/share/icons/hicolor/*/apps/*.svg"):
        head = (read(path) or "")[:600]
        if "Ryoku logo" in head or os.path.basename(path) == "ryoku-hub.svg":
            put(MARK_SVG, path)
    if os.path.isdir("/usr/share/icons/hicolor"):
        subprocess.run(["gtk-update-icon-cache", "-qtf", "/usr/share/icons/hicolor"],
                       stderr=subprocess.DEVNULL, check=False)


# 4c. First-run tour: Ryoku's own artwork. Each page stands a photographed figure (the Hannya demon mask, statues)
#     next to a faint kanji (力 is Ryoku's name). The figures become the FaradayOS logo (same file names, so the
#     tour's code is untouched), their photo credits go, and the kanji are not drawn. Seed and each account's
#     copy are patched the same, so `ryoku doctor` sees no drift.
TOUR_FIGURES = ["hannya.webp", "zeus.webp", "hercules.webp", "rikishi.webp", "general.webp"]
TOUR_EDITS = {
    # file: (Ryoku's text, FaradayOS text)
    "parts/Hero.qml": ("readonly property bool _credited: root.creditShown && root.art !== null\n",
                       "readonly property bool _credited: root.creditShown && root.art !== null && root.art.credit !== \"\"\n"),
    "parts/Tategaki.qml": ("readonly property var glyphs: Array.from(root.text)\n",
                           "readonly property var glyphs: []  // FaradayOS: no Ryoku kanji\n"),
}
TOUR_CREDIT = re.compile(r'(\n\s*credit: )"[^"\n]*"')


def tour_dirs():
    return [d for d in [SHARE + "/config/quickshell/welcome"] + glob.glob("/home/*/.config/quickshell/welcome")
            if os.path.isdir(d)]


def tour_art():
    for d in tour_dirs():
        for fn in TOUR_FIGURES:
            if os.path.exists(os.path.join(d, "art", fn)):
                put(TOUR_FIGURE, os.path.join(d, "art", fn))
        for rel, (old_t, new_t) in TOUR_EDITS.items():
            path = os.path.join(d, rel)
            old = read(path)
            if old and old_t in old:
                write_if_changed(path, old.replace(old_t, new_t), old)
        path = os.path.join(d, "parts/art.js")
        old = read(path)
        if old:
            write_if_changed(path, TOUR_CREDIT.sub(r'\1""', old), old)


# 5. Looks ("rices"): FaradayOS wallpaper on the default look, FaradayOS name and
#    mark in every look's brand layer, fastfetch text and logo.
def rices():
    put(WALL, SHARE + "/rices/default/wall.webp")
    for path in glob.glob(SHARE + "/rices/*/rice.json"):
        old = read(path)
        try:
            data = json.loads(old)
        except (TypeError, ValueError):
            continue
        brand = (data.get("layers") or {}).get("brand")
        if isinstance(brand, dict):
            if brand.get("name") in (None, "", "Ryoku"):
                brand["name"] = NAME
            if not brand.get("markImage"):
                brand["markImage"] = MARK_PNG
            write_if_changed(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n", old)
    # brand.json files: Ryoku's defaults only, a person's own choice is kept
    for path in glob.glob(SHARE + "/config/ryoku/brand.json") + glob.glob("/home/*/.config/ryoku/brand.json"):
        old = read(path)
        try:
            data = json.loads(old)
        except (TypeError, ValueError):
            continue
        if data.get("name") in (None, "", "Ryoku") and not data.get("markImage"):
            data["name"] = NAME
            data["markImage"] = MARK_PNG
            write_if_changed(path, json.dumps(data, ensure_ascii=False, indent=2) + "\n", old)
    ff = glob.glob(SHARE + "/rices/*/fastfetch.jsonc") + glob.glob(SHARE + "/config/fastfetch/*.jsonc")
    for path in ff:
        old = read(path)
        if old is None:
            continue
        new = re.sub(r'"source":\s*"[^"]*fastfetch-emblem\.png"', '"source": "%s"' % MARK_PNG, old)
        # "RYOKU · 力 · a hand-built ... desktop" -> "FARADAYOS · a hand-built ... desktop"
        new = re.sub(r"RYOKU (\\u00b7|·) (\\u529b|力) (\\u00b7|·) ", r"FARADAYOS \1 ", new)
        new = re.sub(r"Ryoku \$\(ryoku version --pretty[^)]*\)",
                     r"FaradayOS v$(cat /usr/share/faraday/version 2>/dev/null)", new)
        write_if_changed(path, new, old)


# 6. niri: float the first-run tour under its FaradayOS title. user.kdl is the
#    file niri reads last; Ryoku seeds it once per account from SHARE/config.
def niri_user_files():
    return glob.glob(SHARE + "/config/niri/user.kdl") + glob.glob("/home/*/.config/niri/user.kdl")


def niri():
    for path in niri_user_files():
        old = read(path)
        if old is None:
            continue
        new = old
        if NIRI_MARK not in new:
            new = new.rstrip("\n") + "\n\n" + NIRI_RULE
        if QS_MARK not in new:
            new = new.rstrip("\n") + "\n\n" + QS_RULE
        write_if_changed(path, new, old)


# 7. KDE-only helpers that autostart in niri. niri-session starts systemd's
#    xdg-desktop-autostart.target, so /etc/xdg/autostart entries run in niri too.
#    KDE's "Wayland to X11 Video Bridge" (xwaylandvideobridge) has no OnlyShowIn;
#    KWin hides its window, niri cannot, so it shows as an empty black window.
KDE_ONLY_AUTOSTART = ["/etc/xdg/autostart/*xwaylandvideobridge*.desktop"]


def kde_only_files():
    return [p for g in KDE_ONLY_AUTOSTART for p in glob.glob(g)]


def kde_only():
    for path in kde_only_files():
        old = read(path)
        if old is None or re.search(r"^OnlyShowIn=", old, flags=re.M):
            continue
        new = re.sub(r"^\[Desktop Entry\]\n", "[Desktop Entry]\nOnlyShowIn=KDE;\n", old, count=1, flags=re.M)
        write_if_changed(path, new, old)


# 7a. Quiet first sign-in. Ryoku's wallpaper daemon (Ryogami) sends a "Wallpaper changed" notification
#     whenever it applies a wallpaper, also when the first sign-in sets the default one, so a fresh
#     desktop opened with a toast at the top right. Default it off (the seed every new user gets, and
#     users who still have Ryogami's default); a user can turn it on in the wallpaper picker.
RYOGAMI_KEY = ("general", "notifyOnWallpaperChange")


def ryogami_files():
    return [SHARE + "/config/ryoku/ryogami.json"] + glob.glob("/home/*/.config/ryoku/ryogami.json")


def quiet_wallpaper():
    for path in ryogami_files():
        if not os.path.isdir(os.path.dirname(path)):
            continue
        old = read(path)
        try:
            data = json.loads(old) if old else {}
        except ValueError:
            continue
        if not isinstance(data, dict):
            continue
        section = data.setdefault(RYOGAMI_KEY[0], {})
        if not isinstance(section, dict) or RYOGAMI_KEY[1] in section:
            continue                # the user's own choice stays
        section[RYOGAMI_KEY[1]] = False
        write_if_changed(path, json.dumps(data, indent=2) + "\n", old or "")
        if path.startswith("/home/"):
            st = os.stat(os.path.dirname(path))
            os.chown(path, st.st_uid, st.st_gid)


# 7b. Login screen: offer only "FaradayOS" and "KDE Plasma" (faradayos*.desktop, both through
#     /usr/libexec/faraday/desktop-session). The packages' own entries (niri, Hyprland, Plasma,
#     Plasma X11) start the same desktops without FaradayOS's setup, so the login screen hides them.
SESSION_GLOBS = ["/usr/share/wayland-sessions/*.desktop", "/usr/share/xsessions/*.desktop"]


def other_sessions():
    return [p for g in SESSION_GLOBS for p in sorted(glob.glob(g))
            if not os.path.basename(p).startswith("faradayos")]


def login_sessions():
    for path in other_sessions():
        old = read(path)
        if old is None or re.search(r"^NoDisplay=true", old, flags=re.M):
            continue
        new = re.sub(r"^NoDisplay=.*\n", "", old, flags=re.M)
        new = re.sub(r"^\[Desktop Entry\]\n", "[Desktop Entry]\nNoDisplay=true\n", new, count=1, flags=re.M)
        write_if_changed(path, new, old)


# 7d. Lock screen and sign-in screen: FaradayOS Dusk (v1.19a), a qylock skin in /usr/share/faraday/lockscreen.
#     Ryoku's lock (ryoku-qylock-lock) and its SDDM greeter both draw the skin named in ~/.config/qylock/theme
#     from ~/.local/share/qylock/themes, and the greeter copy lives in /usr/share/sddm/themes/ryoku/theme.
#     Every account (and /etc/skel) gets a link to the skin and picks it once; after that the choice in
#     Settings > Lockscreen is kept. Ryoku's installer lays its stock Orbital skin at the greeter on updates, so
#     a greeter showing Orbital (or an older Dusk) is switched to the current Dusk.
LOCK_ROOT = "/usr/share/faraday/lockscreen"
LOCK_SLUG = "faradayos/dusk"
LOCK_SKIN = LOCK_ROOT + "/" + LOCK_SLUG
LOCK_MARK = ".faradayos-lock-skin"
GREETER_DIR = "/usr/share/sddm/themes/ryoku"
GREETER_INSTALL = SHARE + "/lockscreen/qylock/sddm-host/install-greeter-theme"


def lock_homes():
    return ["/etc/skel"] + sorted(h for h in glob.glob("/home/*") if os.path.isdir(h) and not os.path.islink(h))


def _mkdirs_owned(base, rel, uid, gid):
    path = base
    for part in rel.split("/"):
        path = os.path.join(path, part)
        if not os.path.isdir(path):
            os.mkdir(path, 0o755)
            os.lchown(path, uid, gid)
    return path


def lock_skin_files(home):
    return (os.path.join(home, ".local/share/qylock/themes", LOCK_SLUG.split("/")[0]),
            os.path.join(home, ".config/qylock/theme"), os.path.join(home, ".config/qylock", LOCK_MARK))


def tree_differs(a, b):
    for d, _, fs in os.walk(a):
        for f in fs:
            src = os.path.join(d, f)
            if not same(src, os.path.join(b, os.path.relpath(src, a))):
                return True
    return False


def greeter_needs_dusk():
    meta = read(GREETER_DIR + "/theme/metadata.desktop")
    if meta is None or not os.path.isfile(GREETER_DIR + "/Main.qml"):
        return False                # no Ryoku greeter here (yet): the kickstart / Ryoku lay it first
    if "FaradayOS Dusk" in meta:
        return tree_differs(LOCK_SKIN, GREETER_DIR + "/theme")
    return bool(re.search(r"^Name=clockwork\s*$", meta, flags=re.M))   # Ryoku's stock Orbital


def lock_skin():
    if not os.path.isfile(LOCK_SKIN + "/Main.qml"):
        return
    target = os.path.dirname(LOCK_SKIN)
    for home in lock_homes():
        st = os.stat(home)
        uid, gid = (0, 0) if home == "/etc/skel" else (st.st_uid, st.st_gid)
        if os.geteuid() != 0 and os.getuid() != uid:
            continue
        link, pref, mark = lock_skin_files(home)
        if os.path.islink(link) or not os.path.exists(link):
            if not os.path.islink(link) or os.readlink(link) != target:
                _mkdirs_owned(home, ".local/share/qylock/themes", uid, gid)
                if os.path.islink(link):
                    os.unlink(link)
                os.symlink(target, link)
                os.lchown(link, uid, gid)
                changed.append(link)
        if not os.path.exists(mark):
            cur = (read(pref) or "").strip()
            _mkdirs_owned(home, ".config/qylock", uid, gid)
            if cur in ("", "clockwork/orbital"):
                with open(pref, "w") as f:
                    f.write(LOCK_SLUG + "\n")
                os.chown(pref, uid, gid)
                changed.append(pref)
            with open(mark, "w") as f:
                f.write("FaradayOS chose its lock screen here once. Pick another in Settings > Lockscreen.\n")
            os.chown(mark, uid, gid)
        if os.geteuid() == 0 and shutil.which("restorecon") and home != "/etc/skel":
            subprocess.run(["restorecon", "-RF", os.path.join(home, ".config/qylock"),
                            os.path.join(home, ".local/share/qylock")], stderr=subprocess.DEVNULL, check=False)
    if os.geteuid() == 0 and os.access(GREETER_INSTALL, os.X_OK) and greeter_needs_dusk():
        m = re.search(r"^clock24h=(true|false)\s*$", read(GREETER_DIR + "/theme.conf") or "", flags=re.M)
        r = subprocess.run([GREETER_INSTALL, LOCK_SKIN, GREETER_DIR, m.group(1) if m else "false"],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        if r.returncode:
            print("rebrand-ryoku: sign-in screen skin: " + r.stdout.strip()[-300:], file=sys.stderr)
        else:
            if shutil.which("restorecon"):
                subprocess.run(["restorecon", "-RF", GREETER_DIR], check=False)
            changed.append(GREETER_DIR)


# 8. Boot: keep the FaradayOS splash and a GRUB menu with only FaradayOS entries.
#    ryoku-desktop's update script re-themes both; undo that.
# 7c. No "ghost" notification cards: a popup card that outlived its notification stayed at the top
#     right as an empty box with an X (v0.89e-v0.91e). no-ghost-popups.py patches Ryoku's popup list.
#     Ryoku v2 moved that list to NotificationColumn.qml; no-ghost-popups.py patches either layout (v1.02a).
GHOST = "/usr/share/faraday/no-ghost-popups.py"


def ghost_popups():
    if os.path.exists(GHOST):
        r = subprocess.run([sys.executable, GHOST], capture_output=True, text=True)
        if r.returncode:
            print("rebrand-ryoku: " + (r.stdout + r.stderr).strip(), file=sys.stderr)


def boot():
    stamp = "/var/lib/ryoku/plymouth-theme.stamp"
    if not os.path.exists(stamp):
        # ryoku-plymouth-apply leaves a theme alone once this exists and the
        # default theme is not "ryoku" (the FaradayOS one is set elsewhere).
        os.makedirs(os.path.dirname(stamp), exist_ok=True)
        with open(stamp, "w") as f:
            f.write("faradayos\n")
    grub_default = read("/etc/default/grub") or ""
    if "themes/ryoku/" in grub_default and os.access("/usr/bin/ryoku-grub-menu", os.X_OK):
        subprocess.run(["/usr/bin/ryoku-grub-menu", "purge"], check=False)
        if os.path.exists("/boot/grub2/grub.cfg") and not os.environ.get("FARADAY_NO_MKCONFIG"):
            subprocess.run(["grub2-mkconfig", "-o", "/boot/grub2/grub.cfg"],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        changed.append("/etc/default/grub")
    snap = "/etc/grub.d/15_ryoku_snapshots"     # a "Ryoku snapshots" GRUB submenu
    if os.path.exists(snap) and os.stat(snap).st_mode & 0o111:
        os.chmod(snap, 0o644)
        changed.append(snap)


# --check: what a person could still read as "Ryoku".
def check():
    left = []
    if os.path.isfile(LOCK_SKIN + "/Main.qml"):
        if greeter_needs_dusk():
            left.append(GREETER_DIR + ": sign-in screen still shows Ryoku's own skin, not FaradayOS Dusk")
        if not os.path.islink(lock_skin_files("/etc/skel")[0]):
            left.append("/etc/skel: new accounts would not get the FaradayOS lock screen")
    for home in stale_accounts():
        left.append("%s: Settings/shell copy is older than the installed Ryoku (run: ryoku materialize)" % home)
    for d in CATALOG_DIRS[:1]:
        for path in glob.glob(d + "/*.json"):
            if path.endswith("/langs.json"):
                continue
            try:
                data = json.load(open(path, encoding="utf-8"))
            except (OSError, ValueError):
                continue
            n = sum(1 for v in data.values() if isinstance(v, str) and
                    (WORD.search(v) or WORD_UP.search(v) or STORE.search(v)))
            if n:
                left.append("%s: %d translated strings" % (path, n))
    seed_en = SHARE + "/config/" + EN_OVERLAY
    if os.path.isfile(SHARE + "/i18n/en.json") and en_overlay_strings():
        try:
            got = json.loads(read(seed_en) or "{}")
        except ValueError:
            got = {}
        n = sum(1 for k, v in en_overlay_strings().items() if got.get(k) != v)
        if n:
            left.append("%s: %d English strings still say Ryoku (first-run tour, settings)" % (seed_en, n))
    for path in glob.glob("/usr/share/applications/*.desktop"):
        for line in (read(path) or "").splitlines():
            if re.match(r"(Name|GenericName|Comment)(\[[^]]*\])?=", line) and \
                    (WORD.search(line) or STORE.search(line)):
                left.append("%s: %s" % (path, line))
    for path in mark_files():
        if path.startswith(SHARE) and MARK_USE.search(read(path) or ""):
            left.append("%s: Ryoku mark" % path)
    for path in cover_files():
        if path.startswith(SHARE) and COVER_EDITS[os.path.basename(path)][1] not in (read(path) or ""):
            left.append("%s: loading screen is not just the logo" % path)
    for d in [x for x in tour_dirs() if x.startswith(SHARE)]:
        for fn in TOUR_FIGURES:
            f = os.path.join(d, "art", fn)
            if os.path.exists(f) and os.path.exists(TOUR_FIGURE) and not same(TOUR_FIGURE, f):
                left.append("%s: Ryoku artwork in the first-run tour" % f)
        for rel, (old_t, _) in TOUR_EDITS.items():
            if old_t in (read(os.path.join(d, rel)) or ""):
                left.append("%s: Ryoku %s in the first-run tour" % (os.path.join(d, rel),
                                                                    "kanji" if "Tategaki" in rel else "photo credit"))
        if TOUR_CREDIT.search(re.sub(r'credit: ""', "", read(os.path.join(d, "parts/art.js")) or "")):
            left.append("%s: Ryoku photo credits in the first-run tour" % os.path.join(d, "parts/art.js"))
    sd = read(STORE_DESKTOP)
    if sd and not re.search(r"^Icon=%s$" % STORE_ICON, sd, flags=re.M):
        left.append("%s: Ryoku store icon" % STORE_DESKTOP)
    for path in glob.glob(SHARE + "/rices/*/rice.json"):
        brand = ((json.load(open(path)).get("layers") or {}).get("brand")) or {}
        if brand.get("name") == "Ryoku":
            left.append("%s: brand name" % path)
    for root in QML_ROOTS:
        for dirpath, _, files in os.walk(root):
            for fn in files:
                if fn.endswith(".qml"):
                    t = read(os.path.join(dirpath, fn)) or ""
                    if re.search(r'property string name:\s*"Ryoku"', t):
                        left.append("%s: default brand name" % os.path.join(dirpath, fn))
                    if re.search(r'function launcherLogoTextLabel\(id\) \{\s*return String\(id\)', t):
                        left.append("%s: bar launcher label" % os.path.join(dirpath, fn))
                    if re.search(r'text: "RYOKU"|"RYOKU (?:FEDORA|ARCH|CACHYOS|VOID)"', t):
                        left.append("%s: upper-case RYOKU label" % os.path.join(dirpath, fn))
                    if re.search(r"notify-send(?: -i [\w-]+)? 'Ryoku'", t):
                        left.append("%s: notification title" % os.path.join(dirpath, fn))
    seeds = glob.glob(SHARE + "/config/niri/user.kdl")
    if os.path.isdir(SHARE) and glob.glob(SHARE + "/config/niri/*.kdl") and not seeds:
        left.append(SHARE + "/config/niri/user.kdl: missing, first-run tour would tile")
    for path in seeds:
        if NIRI_MARK not in (read(path) or ""):
            left.append("%s: first-run tour float rule" % path)
    for path in kde_only_files():
        if not re.search(r"^OnlyShowIn=", read(path) or "", flags=re.M):
            left.append("%s: autostarts outside KDE (black window in niri)" % path)
    seed = SHARE + "/config/ryoku/ryogami.json"
    if os.path.isdir(os.path.dirname(seed)):
        try:
            on = json.loads(read(seed) or "{}").get(RYOGAMI_KEY[0], {}).get(RYOGAMI_KEY[1], True)
        except (ValueError, AttributeError):
            on = True
        if on is not False:
            left.append("%s: wallpaper-change notification on (toast at first sign-in)" % seed)
    for path in other_sessions():
        if not re.search(r"^NoDisplay=true", read(path) or "", flags=re.M):
            left.append("%s: shown on the login screen" % path)
    if os.path.exists(GHOST) and subprocess.run([sys.executable, GHOST, "--check"], capture_output=True).returncode:
        left.append("notification popups (NotificationPopups/NotificationColumn.qml): ghost-card fix not applied")
    for path in glob.glob("/usr/bin/ryoku*"):
        t = read(path) or ""
        if t.startswith("#!") and re.search(r'notify-send(?: -[ai] [\w-]+)* "Ryoku"', t):
            left.append("%s: notification title" % path)
    if HINT_OLD in (read(INTRO) or "") and HINT_NEW not in (read(INTRO) or ""):
        left.append(INTRO + ": shortcut hint never closes")
    for line in left:
        print("still Ryoku:", line)
    return 1 if left else 0


def main():
    if "--check" in sys.argv:
        sys.exit(check())
    if not os.path.isdir(SHARE):
        return                      # Ryoku is not installed: nothing to do
    for step in (catalogs, en_overlay, qml, stale_configs, scripts, desktop_files, store, marks, loading_cover, logos, tour_art, rices, niri, kde_only, quiet_wallpaper, login_sessions, ghost_popups, lock_skin, boot):
        try:
            step()
        except Exception as e:      # one failed step must not stop the others or dnf
            print("rebrand-ryoku: %s: %s" % (step.__name__, e), file=sys.stderr)
    if "--verbose" in sys.argv:
        print("\n".join(changed))
    print("rebrand-ryoku: %d files updated" % len(changed))


main()
