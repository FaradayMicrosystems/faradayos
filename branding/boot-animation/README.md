# FaradayOS boot animation

Source for the Plymouth boot and shutdown splash (theme `faraday`).

- `faradayos-boot.html`: the animation itself. Open it in a browser to watch it; tap to replay. Fonts are embedded, so it works offline.
- `capture.py`: renders it to 1920x1080 frames at 30 fps in headless Chrome.
- `make_frames.py`: crops those frames to the drawn area (x 320-1600, y 432-708) and writes `frame-000.png` ... as palette PNGs.

To change the animation, edit the HTML, then:

```
python3 capture.py /tmp/frames 10.8
python3 make_frames.py /tmp/frames ../../profile/airootfs/usr/share/plymouth/themes/faraday
```

If the frame count, crop or length changes, update `FRAMES` and `CROP_*` in `faraday.script`, `ANIM` in
`fedora/overlay/usr/libexec/faraday/splash-wait`, and the last-frame check in `fedora/verify-iso.sh`.

Sequence (about 10.8 s): black screen; FARADAY fades in; the orange circuit line starts just before the fade
ends, snaps across and slows into OS; OS warms up from the bottom like a heater, from ember red to orange;
then the tagline rains in as matrix code and locks into white. The last frame holds.
