#!/usr/bin/python3
"""FaradayOS Dusk as an animated desktop background: the lock screen's scene (mist, flying foxes, glowing
Faraday Microsystems seal) without clock or prompt, as a seamless 2-minute loop.
   python3 make_wallpaper.py SKIN_DIR OUT.webm [WIDTH HEIGHT FPS SECONDS]
Needs ffmpeg with libvpx-vp9. Same art as the lock screen; motion as in Main.qml, made to loop exactly:
both mist sheets drift on one cycle per loop, the glow breathes 23 times per loop, and the flying foxes come
in a fixed random schedule (random gaps and group sizes, never more than 6 on screen)."""
import math, random, subprocess, sys
import numpy as np
from PIL import Image

skin, out = sys.argv[1], sys.argv[2]
W, H, FPS, SECS = (int(a) for a in (sys.argv[3:7] if len(sys.argv) >= 7 else (1920, 1080, 30, 120)))
N = FPS * SECS
s = H / 1440
art = skin + "/art/"


def cover(im, w, h):
    """Scale to cover w x h, centred crop (QML PreserveAspectCrop)."""
    k = max(w / im.width, h / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    x, y = (im.width - w) // 2, (im.height - h) // 2
    return im.crop((x, y, x + w, y + h))


back = cover(Image.open(art + "backdrop.jpg").convert("RGBA"), W, H)
gums = cover(Image.open(art + "gums.png").convert("RGBA"), W, H)
mist = Image.open(art + "mist.png").convert("RGBA").resize((round(W * 1.16), H), Image.LANCZOS)
mist_a = np.array(mist)
mist_b = np.array(mist.transpose(Image.FLIP_LEFT_RIGHT))
bat_sheet = Image.open(art + "bat.png").convert("RGBA")
bat_frames = [bat_sheet.crop((i * 220, 0, (i + 1) * 220, 220)) for i in range(8)]

# the seal, placed exactly as Main.qml places it
aspect = 960 / 439
sw = min(W * 0.19, math.sqrt(aspect * W * H / 20))
sh = sw / aspect
sx, sy = W * 0.045, H - sh - H * 0.066
logo = np.array(Image.open(art + "logo.png").convert("RGBA").resize((round(sw), round(sh)), Image.LANCZOS))
gw, gh = round(sw * 1120 / 960), round(sh * 599 / 439)
glow = np.array(Image.open(art + "logo-glow.png").convert("RGBA").resize((gw, gh), Image.LANCZOS))
gx, gy = round(sx + sw / 2 - gw / 2), round(sy + sh / 2 - gh / 2)

# flying fox schedule: groups of 1-6 at random gaps, never more than 6 in the air at once
rng = random.Random(20270102)
T = SECS
bats = []


def airborne(t):
    return sum(1 for b in bats if (t - b["start"]) % T < b["dur"])


t = rng.uniform(2, 8)
while t < T - 4:
    n = 1 + int((rng.random() ** 1.8) * 6)
    ltr = rng.random() < 0.5
    band = rng.uniform(0.10, 0.42) * H
    depth = rng.uniform(0.28, 0.55)
    dur = rng.uniform(16, 26) * (0.45 / depth)
    group = [dict(start=t + (0 if i == 0 else rng.uniform(0.15, 2.6) * i), ltr=ltr,
                  y0=band + rng.uniform(-0.07, 0.07) * H, drift=rng.uniform(-0.10, 0.06) * H,
                  size=220 * s * depth * rng.uniform(0.8, 1.15), dur=dur * rng.uniform(0.9, 1.12),
                  flap=rng.uniform(0.085, 0.125), bob=rng.uniform(0.006, 0.018) * H, phase=rng.uniform(0, 6.28))
             for i in range(n)]
    saved = list(bats)
    bats.extend(group)
    if max(airborne(x / 4) for x in range(int(T * 4))) > 6:
        bats[:] = saved                       # would put more than 6 up at once: skip this group
    t += rng.uniform(6, 40) * 0.6             # a little busier than the lock screen, since the loop repeats
print("flying foxes in the loop:", len(bats), file=sys.stderr)
sprites = {}


def put(frame, layer, x, y, opacity=1.0):
    """Alpha-blend an RGBA numpy layer into the float RGB frame at (x, y), clipped to the frame."""
    h, w = layer.shape[:2]
    x0, y0, x1, y1 = max(0, x), max(0, y), min(W, x + w), min(H, y + h)
    if x0 >= x1 or y0 >= y1:
        return
    l = layer[y0 - y:y1 - y, x0 - x:x1 - x].astype(np.float32)
    a = l[..., 3:4] / 255.0 * opacity
    frame[y0:y1, x0:x1] = frame[y0:y1, x0:x1] * (1 - a) + l[..., :3] * a


base = np.array(back.convert("RGB")).astype(np.float32)
fg = np.array(gums)
ff = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                       "-r", str(FPS), "-i", "-", "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "33", "-row-mt", "1",
                       "-cpu-used", "4", "-pix_fmt", "yuv420p", "-an", out], stdin=subprocess.PIPE)
for f in range(N):
    tt = f / FPS
    ph = 2 * math.pi * f / N
    frame = base.copy()
    put(frame, mist_a, round(-W * 0.08 + math.sin(ph) * W * 0.06), 0, 0.85 + math.sin(2 * ph) * 0.15)
    put(frame, mist_b, round(-W * 0.08 - math.sin(ph + 1.3) * W * 0.05), round(H * 0.02), 0.35 + math.sin(3 * ph) * 0.15)
    for i, b in enumerate(bats):
        d = (tt - b["start"]) % T
        if d >= b["dur"]:
            continue
        p = d / b["dur"]
        span = W + 2 * b["size"]
        x = -b["size"] + p * span if b["ltr"] else W - p * span
        y = b["y0"] + b["drift"] * p + math.sin(p * 18 + b["phase"]) * b["bob"]
        k = (i, int(d / b["flap"]) % 8)
        if k not in sprites:
            sz = max(8, round(b["size"]))
            sprites[k] = np.array(bat_frames[k[1]].resize((sz, sz), Image.LANCZOS))
        put(frame, sprites[k], round(x), round(y))
    put(frame, fg, 0, 0)
    put(frame, glow, gx, gy, 0.55 + math.sin(23 * ph) * 0.30)
    put(frame, logo, round(sx), round(sy))
    ff.stdin.write(np.clip(frame, 0, 255).astype(np.uint8).tobytes())
    if f % 300 == 0:
        print(f"frame {f}/{N}", file=sys.stderr, flush=True)
ff.stdin.close()
sys.exit(ff.wait())
