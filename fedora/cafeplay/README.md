# CafePlay

FaradayOS's music app: YouTube Music, Spotify, SoundCloud, TIDAL, internet radio and local files,
with lyrics, queue, downloads and media keys. It is a renamed, recoloured build of
[Ryotunes 2](https://github.com/Ryoku-dev/ryotunes) by Ryoku-dev (GPL-3.0).

| File | What it does |
|---|---|
| `UPSTREAM` | The Ryotunes release (tag + commit) CafePlay is built from |
| `rebrand.py` | Turns that source into CafePlay: name, binaries, services, data folders, icon, in-app mark, no Japanese glosses or Ryoku motto, updater off |
| `faraday.go`, `faraday-palette.json` | Locks the colours to the FaradayOS palette (navy surfaces) |
| `faraday-look.go` | Exact FaradayOS orange (#FF7A1A) for selection and buttons |
| `icons/` | The CafePlay icon (SVG + PNGs) |
| `build.sh` | Fetches, rebrands and builds; writes the tarball, its source and SHA256SUMS to `out/` |
| `install-user.sh` | Installs a tarball for one account (no password) into `~/.local`; `--remove` takes it out |

Licence: Ryotunes' NOTICE forbids calling a modified version Ryotunes or using the Ryoku/Ryotunes
marks, so none are used. LICENSE, NOTICE and THIRD_PARTY_NOTICES ship in
/usr/share/licenses/cafeplay, and each release carries the exact source (GPL).

New Ryotunes release: change `UPSTREAM`, run the "Build CafePlay" workflow (or `build.sh` on
Fedora), check the screenshot it uploads (raise `build=` in `UPSTREAM` for a new release of the
same Ryotunes version; CI publishes `cafeplay-<version>-<build>`), then update the release URL and
sha256 in `fedora/faradayos.ks` (CafePlay block in `%post`) and bump `fedora/VERSION`.

Already installed machines: download the release's tarball, `install-user.sh` and `SHA256SUMS`
into one folder and run `bash install-user.sh` (per account, no password).
