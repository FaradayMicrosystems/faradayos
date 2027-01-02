# FaradayOS Dusk (lock screen and sign-in screen)

Source for the FaradayOS lock screen and sign-in screen, idea and direction by Aurora: a Queensland sunset
painted like a Chinese ink landscape, with gum trees, the Glass House Mountains in mist, and flying foxes that
cross now and then (random times, random group sizes, never more than 6 on screen). The Faraday Microsystems
logo sits lower left where a painter's seal goes, softly glowing, at most 1/16 of the screen, lighting nothing.

The skin itself is `fedora/quickshell/overlay/usr/share/faraday/lockscreen/faradayos/dusk/`:

- `Main.qml`: the screen (SDDM theme API, so both Ryoku's in-session lock and its SDDM greeter load it).
- `art/`: backdrop (sky, hills and mountains flattened), mist, gum trees, flying fox sprite (8 frames of
  220 px), logo, logo glow, shade behind the password line.
- `font/`: Exo 2 italic (SIL Open Font License, `OFL.txt`), cut to static weights and Latin letters.
- `preview.gif`: what Settings > Lockscreen shows.

## Changing the painting

Everything is painted by code from a fixed seed, so the same files come out every time.

```
node render.js /tmp/layers                          # paint.html -> sky, far, mid, mist, gums, bat layers
python3 make_art.py /tmp/layers ../../fedora/quickshell/overlay/usr/share/faraday/lockscreen/faradayos/dusk/art \
  ../../assets/faraday-microsystems-logo.png
```

In `paint.html`: `SUN` (position/size), `mountains()` (the peaks: `x`, `w` width, `h` height, `k` shape),
`trees()` (which gums, where, how tall), `bats()` (the flying fox drawing), `seed` (a different painting).

## Looking at it without a VM

```
pip install PySide6-Essentials
QT_QUICK_BACKEND=software python3 preview.py <skin dir> /tmp/out 1920 1080 lock shots
```

`preview.py` stands in for SDDM/the lock: the password `right` unlocks, anything else is refused.
The motion lives in `Main.qml`: mist (140 s and 190 s cycles), logo glow (5.2 s), flying foxes (`launchGroup`).

## Animated desktop background

`faradayos-dusk.webm` is the same scene as a seamless 2-minute loop for the desktop (no clock or prompt):
1920x1080, 30 fps, VP9, about 6 MB. Made with

```
python3 make_wallpaper.py ../../fedora/quickshell/overlay/usr/share/faraday/lockscreen/faradayos/dusk faradayos-dusk.webm
```

(needs ffmpeg with libvpx-vp9, about 12 minutes). Set it on a computer with
`fedora/fix/set-dusk-wallpaper.sh` (update the SHA in it when the video changes). It is not in the ISO.
