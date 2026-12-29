#!/usr/bin/env bash
# Build CafePlay (FaradayOS's music app, a renamed Ryotunes 2) into a tarball:
#   out/cafeplay-<version>-x86_64.tar.gz  (usr/ tree: binaries, user services, desktop file, icons, licences)
# Runs on Fedora 44 (CI uses the fedora:44 container). Needs network for the Ryotunes source and Go modules.
# Usage: fedora/cafeplay/build.sh [out-dir]
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
out=$(realpath -m "${1:-$here/out}")
# shellcheck source=/dev/null
. "$here/UPSTREAM"
version=${tag#v}

if [ "$(id -u)" = 0 ] && command -v dnf >/dev/null; then
  dnf -y -q install git golang gcc pkgconf-pkg-config wayland-devel libxkbcommon-devel \
    libxkbcommon-x11-devel libX11-devel libXcursor-devel libXfixes-devel libglvnd-devel \
    vulkan-headers mpv-devel libogg-devel libvorbis-devel flac-devel mpg123-devel alsa-lib-devel \
    desktop-file-utils python3 >/dev/null
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$work/src
git init -q "$src"
git -C "$src" fetch -q --depth=1 --no-tags https://github.com/Ryoku-dev/ryotunes.git "$commit"
[ "$(git -C "$src" rev-parse FETCH_HEAD)" = "$commit" ] || { echo "fetched commit differs from $commit" >&2; exit 1; }
git -C "$src" checkout -q FETCH_HEAD
rm -rf "$src/.git"
python3 -I "$here/rebrand.py" "$src"

cd "$src"
export GOTOOLCHAIN=auto GOFLAGS=-mod=mod CGO_ENABLED=1
mod=github.com/faradaymicrosystems/cafeplay
flags="-s -w -X $mod/internal/version.Version=$version -X $mod/internal/version.prerelease=false"
mkdir -p build
go build -trimpath -buildmode=pie -ldflags="$flags" -o build/ ./cmd/cafeplay ./cmd/cafeplayd
CGO_ENABLED=0 go build -trimpath -buildmode=pie -ldflags="$flags" -o build/ ./cmd/cafeplay-cli ./cmd/cafeplay-sync

root=$work/root
for exe in cafeplay cafeplayd cafeplay-cli cafeplay-sync; do
  install -Dm0755 "build/$exe" "$root/usr/bin/$exe"
done
install -Dm0755 release/diagnostics.sh "$root/usr/bin/cafeplay-diagnostics"
install -Dm0644 release/linux/cafeplayd.socket "$root/usr/lib/systemd/user/cafeplayd.socket"
install -Dm0644 release/linux/cafeplayd.service "$root/usr/lib/systemd/user/cafeplayd.service"
install -Dm0644 release/linux/90-cafeplay.preset "$root/usr/lib/systemd/user-preset/90-cafeplay.preset"
install -Dm0644 release/linux/cafeplay.desktop "$root/usr/share/applications/cafeplay.desktop"
install -Dm0644 release/linux/dev.faraday.cafeplay.metainfo.xml "$root/usr/share/metainfo/dev.faraday.cafeplay.metainfo.xml"
for size in 32 64 128 256 512; do
  install -Dm0644 "assets/icons/${size}x${size}.png" "$root/usr/share/icons/hicolor/${size}x${size}/apps/cafeplay.png"
done
install -Dm0644 assets/icons/cafeplay.svg "$root/usr/share/icons/hicolor/scalable/apps/cafeplay.svg"
install -Dm0644 -t "$root/usr/share/licenses/cafeplay" LICENSE NOTICE THIRD_PARTY_NOTICES
install -Dm0644 -t "$root/usr/share/doc/cafeplay" FARADAYOS.md README.md UPSTREAM.md
command -v desktop-file-validate >/dev/null && desktop-file-validate "$root/usr/share/applications/cafeplay.desktop"

mkdir -p "$out"
tarball=$out/cafeplay-$version-x86_64.tar.gz
tar -C "$root" --owner=0 --group=0 --sort=name -czf "$tarball" usr
# GPL: the exact source of these binaries goes next to them
tar -C "$work" --owner=0 --group=0 --sort=name --transform "s,^src,cafeplay-$version," -czf "$out/cafeplay-$version-source.tar.gz" src
cp "$here/install-user.sh" "$out/"
(cd "$out" && sha256sum "cafeplay-$version-x86_64.tar.gz" "cafeplay-$version-source.tar.gz" > SHA256SUMS)
echo "build.sh: $tarball"
