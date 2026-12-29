#!/usr/bin/env python3
"""Turn a Ryotunes 2 source tree into CafePlay, FaradayOS's music app.

Ryotunes is GPL-3.0 by Ryoku-dev. Its NOTICE adds a GPLv3 section 7(e) term: a modified
version must not be called Ryotunes or use the Ryoku or Ryotunes marks. So this script:
  - renames the app, its binaries, sockets, services, data folders and app id to CafePlay,
  - swaps the Ryoku mark drawn in the app for the CafePlay mark (cup + play button),
  - swaps the app icon for fedora/cafeplay/icons/cafeplay.svg,
  - locks the colours to the FaradayOS palette (faraday.go, faraday-palette.json),
  - turns off the built-in updater (CafePlay updates come with FaradayOS),
  - keeps LICENSE, NOTICE, THIRD_PARTY_NOTICES and the upstream credits untouched.

Usage: rebrand.py <source-tree>
"""
import os
import pathlib
import re
import shutil
import sys

HERE = pathlib.Path(__file__).resolve().parent
UPSTREAM_URL = "https://github.com/Ryoku-dev/ryotunes"
# Credits name Ryotunes on purpose; the placeholder keeps the renaming pass off them.
UP = "@@UPSTREAM_NAME@@"
UP_URL = "@@UPSTREAM_URL@@"
CREDITS = ["Ryotunes by Ryoku-dev", "Based on Ryotunes", UPSTREAM_URL]
FARADAY_URL = "https://github.com/FaradayMicrosystems/faradayos"
ICON_PNG_URL = "https://raw.githubusercontent.com/FaradayMicrosystems/faradayos/main/fedora/cafeplay/icons/cafeplay-512.png"

# Kept word for word: licences, credits and upstream history.
KEEP = {"LICENSE", "NOTICE", "THIRD_PARTY_NOTICES", "CHANGELOG.md", "UPSTREAM.md"}
KEEP_DIRS = {".git", "docs", ".github", "assets"}


def die(message):
    sys.exit(f"rebrand.py: {message}")


def edit(root, rel, pairs):
    """Replace each old text (which must be there) in one file."""
    path = root / rel
    text = path.read_text()
    for old, new in pairs:
        if old not in text:
            die(f"{rel}: expected text not found: {old[:70]!r}")
        text = text.replace(old, new)
    path.write_text(text)


def specific_edits(root):
    # About page: CafePlay's own description and links, with the required notice that
    # this is a modified version of Ryotunes (GPLv3 section 5a), and the upstream notice.
    edit(root, "internal/client/ui/pages/settings/about.go", [
        ('installedLicensesURL = "file:///usr/share/licenses/ryotunes/"',
         'installedLicensesURL = "file:///usr/share/licenses/cafeplay/"'),
        ('{label: "Website", url: "https://github.com/ryoku-dev/ryotunes"}',
         f'{{label: "FaradayOS", url: "{FARADAY_URL}"}}'),
        ('{label: "Issues", url: "https://github.com/ryoku-dev/ryotunes/issues"}',
         f'{{label: "Issues", url: "{FARADAY_URL}/issues"}}'),
        ('{label: "Ryoku", url: "https://github.com/ryoku-dev/ryoku"}',
         f'{{label: "Based on {UP}", url: "{UP_URL}"}}'),
        ('i18n.T("A focused Ryoku desktop music instrument: your library, local media, queue, lyrics and playback engine in one surface that wears the desktop\'s look.")',
         f'i18n.T("FaradayOS\'s music app: your library, local media, queue, lyrics and playback in one place. A modified version of {UP} by Ryoku-dev and contributors, under the GNU GPL version 3.")'),
    ])
    # Ryoku names in the Appearance page and the CLI: FaradayOS's own words.
    edit(root, "internal/client/ui/pages/settings/appearance.go", [
        ('"The shape of every Ryoku app: Lithic, Material, Adwaita or Fluent"',
         '"The shape of every FaradayOS app: Lithic, Material, Adwaita or Fluent"'),
        ('"Ryoku\'s own colours, or the desktop\'s from your wallpaper"',
         '"CafePlay wears the FaradayOS colours"'),
        ('claims[claimColours] = "Ryoku"', 'claims[claimColours] = "FaradayOS"'),
        ('title:    "Ryoku Settings"', 'title:    "FaradayOS Settings"'),
        ('"The look is the desktop\'s: change it once in Style and every Ryoku app follows"',
         '"The shape follows the desktop: change it once in Style and every FaradayOS app follows"'),
        ('i18n.T("Open Ryoku Settings")', 'i18n.T("Open Settings")'),
        ('i18n.T("Your Ryoku palette\'s accent")', 'i18n.T("FaradayOS orange")'),
    ])
    edit(root, "internal/i18n/word.go", [
        ('case "The shape of every Ryoku app: Lithic, Material, Adwaita or Fluent":\n\t\treturn T("The shape of every Ryoku app: Lithic, Material, Adwaita or Fluent")',
         'case "The shape of every FaradayOS app: Lithic, Material, Adwaita or Fluent":\n\t\treturn T("The shape of every FaradayOS app: Lithic, Material, Adwaita or Fluent")'),
        ('case "Ryoku\'s own colours, or the desktop\'s from your wallpaper":\n\t\treturn T("Ryoku\'s own colours, or the desktop\'s from your wallpaper")',
         'case "CafePlay wears the FaradayOS colours":\n\t\treturn T("CafePlay wears the FaradayOS colours")'),
    ])
    edit(root, "internal/client/ui/pages/settings/handoff.go", [
        ('i18n.T("Could not open Ryoku Settings")', 'i18n.T("Could not open Settings")'),
    ])
    edit(root, "cmd/ryotunes-cli/main.go", [
        ("its colours come from Ryoku Settings › Style.", "its colours are the FaradayOS colours."),
    ])
    # Discord shows the CafePlay icon, not the Ryoku mark.
    edit(root, "internal/integrations/discord/discord.go", [
        ('"https://raw.githubusercontent.com/Ryoku-dev/ryotunes/cf7e43ebec8eaa4421b2742eb5cf01cbb1613c37/assets/discord/ryoku-mark.png"',
         f'"{ICON_PNG_URL}"'),
    ])
    # The Ryoku mark (a trademark) becomes the CafePlay mark: a cup with a handle and steam
    # in the ink colour, and an orange play button on the cup. Same 556x482 frame.
    edit(root, "internal/client/ui/look/mark.go", [
        ('"M482 92H317L345 10H288L258 92H176L131 142H242C227 193 205 254 170 316C154 343 138 361 123 372H195C229 332 253 269 276 207L299 142H454Z M405 156H459V385L390 472H321L405 365Z M188 380H114C83 414 47 449 10 472C59 463 108 441 150 414C169 402 182 390 188 380Z"',
         '"M40 150H420V330C420 412 356 472 274 472H186C104 472 40 412 40 330Z '
         'M420 190H462C516 190 546 230 546 282C546 334 516 374 462 374H412L420 334H460C490 334 504 310 504 282C504 254 490 230 460 230H420Z '
         'M130 20H166L150 120H114Z M214 8H250L234 120H198Z M298 20H334L318 120H282Z"'),
        ('"M499 92H545L523 142H470Z"', '"M178 222L318 311L178 400Z"'),
        ("// RyokuMark draws the current Ryoku cut-stone mark.",
         "// RyokuMark draws the CafePlay mark (FaradayOS): a cup with an orange play button."),
    ])
    # The play button sits on the cup, so it is cut out in the page colour first and drawn
    # orange inside: draw the tip after the bone (already the order), nothing else to do.

    # No Japanese glosses or Ryoku's motto ("力と美のために"): FaradayOS keeps the app in plain
    # English, as rebrand-ryoku.py does for the desktop. Every gloss and the motto read
    # Theme.Desktop.Gloss, so it is kept off whatever the desktop says.
    edit(root, "internal/client/ui/look/theme.go", [
        ("\ttheme.Desktop = desktop\n\ttheme.fit()\n",
         "\ttheme.Desktop = desktop\n\ttheme.Desktop.Gloss = false\n\ttheme.fit()\n"),
        ("func newTheme(base *libtheme.Theme, desktop palette.Desktop, density libtheme.Density, provider []model.Provider) *Theme {\n",
         "func newTheme(base *libtheme.Theme, desktop palette.Desktop, density libtheme.Density, provider []model.Provider) *Theme {\n"
         "\tdesktop.Gloss = false\n"),
        # Exact FaradayOS orange for selection and action (faraday-look.go).
        ("func NewThemeFor(desktop palette.Desktop, density libtheme.Density, provider ...model.Provider) *Theme {\n",
         "func NewThemeFor(desktop palette.Desktop, density libtheme.Density, provider ...model.Provider) *Theme {\n"
         "\tdesktop.Roles = faradayRoles(desktop.Roles)\n"),
        ("func (theme *Theme) SetDesktop(desktop palette.Desktop) {\n",
         "func (theme *Theme) SetDesktop(desktop palette.Desktop) {\n"
         "\tdesktop.Roles = faradayRoles(desktop.Roles)\n"),
        ("func (theme *Theme) SetRoles(roles palette.Roles) {\n",
         "func (theme *Theme) SetRoles(roles palette.Roles) {\n"
         "\troles = faradayRoles(roles)\n"),
    ])

    # Updates come with FaradayOS (dnf), never from Ryoku's releases.
    edit(root, "internal/update/update.go", [
        ("func Check(ctx context.Context) (model.UpdateInfo, error) {\n",
         "func Check(ctx context.Context) (model.UpdateInfo, error) {\n"
         "\tif faradayManaged {\n"
         "\t\treason := \"CafePlay updates come with FaradayOS updates.\"\n"
         "\t\treturn model.UpdateInfo{CurrentVersion: version.Version, UnsupportedReason: &reason}, nil\n"
         "\t}\n"),
        ("func Install(ctx context.Context, requested string) (model.UpdateResult, error) {\n",
         "func Install(ctx context.Context, requested string) (model.UpdateResult, error) {\n"
         "\tif faradayManaged {\n"
         "\t\treturn model.UpdateResult{}, errors.New(\"CafePlay updates come with FaradayOS updates.\")\n"
         "\t}\n"),
    ])
    with open(root / "internal/update/update.go", "a") as f:
        f.write("\n// faradayManaged: CafePlay is updated by FaradayOS, not by this updater.\nconst faradayManaged = true\n")

    # The accent is FaradayOS orange unless the listener picks another source.
    edit(root, "internal/client/state/prefs.go", [
        ("// AccentMode returns the stored accent source; missing or unknown means art.",
         "// AccentMode returns the stored accent source; missing or unknown means the\n// desktop palette (FaradayOS orange in CafePlay)."),
        ("\tcase AccentSource, AccentDesktop:\n\t\treturn p.Accent\n\tdefault:\n\t\treturn AccentArt\n",
         "\tcase AccentSource, AccentArt:\n\t\treturn p.Accent\n\tdefault:\n\t\treturn AccentDesktop\n"),
    ])
    # Desktop entry and app metadata.
    edit(root, "release/linux/ryotunes.desktop", [
        ("Comment=Ryoku's main music app for discovering, streaming, and enjoying your music collection",
         "Comment=FaradayOS's music app for discovering, streaming, and enjoying your music collection"),
        ("player;ryoku;lyrics;", "player;faradayos;cafe;lyrics;"),
    ])
    edit(root, "release/linux/dev.ryoku.ryotunes.metainfo.xml", [
        ("<summary>Ryoku's main music app</summary>", "<summary>FaradayOS's music app</summary>"),
        ('<developer id="dev.ryoku">\n    <name>Ryoku-dev</name>',
         f'<developer id="dev.faraday">\n    <name>Faraday Microsystems (based on {UP} by Ryoku-dev)</name>'),
        ("and the live Ryoku palette in a native Lithic interface.",
         "and the FaradayOS colours in a native Lithic interface."),
    ])
    # Radio station directory: identify as CafePlay.
    path = root / "internal/provider/radio/radio.go"
    path.write_text(path.read_text().replace("https://github.com/ashmitvoid/ryotunes", FARADAY_URL))


NAMES = [
    ("github.com/ryoku-dev/ryotunes", "github.com/faradaymicrosystems/cafeplay"),
    ("github.com/Ryoku-dev/ryotunes", "github.com/FaradayMicrosystems/cafeplay"),
    ("dev.ryoku.ryotunes", "dev.faraday.cafeplay"),
    ("RyoTunes", "CafePlay"),
    ("Ryotunes", "CafePlay"),
    ("RYOTUNES", "CAFEPLAY"),
    ("ryotunes", "cafeplay"),
]


def rename_everywhere(root):
    for dirpath, dirnames, filenames in os.walk(root):
        rel = pathlib.Path(dirpath).relative_to(root)
        if rel.parts and rel.parts[0] in KEEP_DIRS:
            dirnames[:] = []
            continue
        dirnames[:] = [d for d in dirnames if not (not rel.parts and d in KEEP_DIRS)]
        for name in filenames:
            if not rel.parts and name in KEEP:
                continue
            if name.endswith(".md"):
                continue
            path = pathlib.Path(dirpath) / name
            try:
                text = path.read_text()
            except (UnicodeDecodeError, IsADirectoryError):
                continue
            new = text
            for old, repl in NAMES:
                new = new.replace(old, repl)
            new = new.replace(UP, "Ryotunes").replace(UP_URL, UPSTREAM_URL)
            if new != text:
                path.write_text(new)
    # Rename files and folders, deepest first.
    for path in sorted(root.rglob("*"), key=lambda p: len(p.parts), reverse=True):
        if path.relative_to(root).parts[0] in KEEP_DIRS - {"assets"}:
            continue
        if "ryotunes" in path.name:
            name = path.name
            for old, repl in NAMES:
                name = name.replace(old, repl)
            path.rename(path.with_name(name))


def faraday_files(root):
    # FaradayOS palette, applied before the window reads the desktop's look.
    shutil.copy(HERE / "faraday.go", root / "cmd/cafeplay/faraday.go")
    shutil.copy(HERE / "faraday-palette.json", root / "cmd/cafeplay/faraday-palette.json")
    shutil.copy(HERE / "faraday-look.go", root / "internal/client/ui/look/faraday.go")
    # App icon.
    icons = root / "assets/icons"
    for old in icons.glob("*"):
        old.unlink()
    shutil.copy(HERE / "icons/cafeplay.svg", icons / "cafeplay.svg")
    for size in (32, 64, 128, 256, 512):
        shutil.copy(HERE / f"icons/cafeplay-{size}.png", icons / f"{size}x{size}.png")
    (icons / "README.md").write_text(
        "The CafePlay icon belongs to FaradayOS (fedora/cafeplay/icons in the FaradayOS repository).\n")
    discord = root / "assets/discord"
    if discord.exists():
        shutil.rmtree(discord)
    (root / "FARADAYOS.md").write_text(
        "# CafePlay\n\n"
        "CafePlay is FaradayOS's music app. It is a modified version of Ryotunes\n"
        f"({UPSTREAM_URL}), Copyright (C) 2026 Ryoku-dev and contributors, under the GNU\n"
        "General Public License version 3 (see LICENSE, NOTICE and THIRD_PARTY_NOTICES).\n\n"
        "FaradayOS changed: the name, binaries, services, data folders and app id; the app\n"
        "icon and in-app mark (Ryoku's marks are not used, as NOTICE requires); the colours,\n"
        "locked to the FaradayOS palette; and the built-in updater, which is off.\n"
        f"The changes are made by fedora/cafeplay/rebrand.py in {FARADAY_URL}.\n")


def check(root):
    leftovers = []
    for path in root.rglob("*"):
        rel = path.relative_to(root)
        if rel.parts[0] in KEEP_DIRS or path.name in KEEP or path.suffix == ".md" or not path.is_file():
            continue
        try:
            text = path.read_text()
        except UnicodeDecodeError:
            continue
        for credit in CREDITS:
            text = text.replace(credit, "")
        if re.search(r"ryotunes", text, re.I) or "ryotunes" in path.name.lower():
            leftovers.append(str(rel))
    if leftovers:
        die("Ryotunes name left in: " + ", ".join(sorted(leftovers)[:20]))


def main():
    if len(sys.argv) != 2:
        die("usage: rebrand.py <source-tree>")
    root = pathlib.Path(sys.argv[1]).resolve()
    if not (root / "cmd/ryotunes").is_dir():
        die(f"{root} is not a Ryotunes 2 source tree")
    specific_edits(root)
    rename_everywhere(root)
    faraday_files(root)
    check(root)
    print(f"rebrand.py: {root} is now CafePlay")


if __name__ == "__main__":
    main()
