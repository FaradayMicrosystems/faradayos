#!/usr/bin/python3
"""Turns painted layers (render.js) into the skin's art/ files.
   python3 make_art.py LAYERS_DIR SKIN_ART_DIR LOGO_PNG
The sky, far hills and Glass House Mountains never move against each other, so they are flattened into one JPEG.
The gum trees and flying fox sprite are one colour of ink, stored as grey+alpha PNGs to stay small."""
import sys
import numpy as np
from PIL import Image, ImageFilter

src, dst, logo = sys.argv[1], sys.argv[2], sys.argv[3]
sky = Image.open(src + "/sky.jpg").convert("RGBA")
for n in ("far", "mid"):
    sky.alpha_composite(Image.open("%s/%s.png" % (src, n)))
sky.convert("RGB").save(dst + "/backdrop.jpg", quality=90, optimize=True, progressive=True)
Image.open(src + "/mist.png").resize((1280, 720), Image.LANCZOS).save(dst + "/mist.png", optimize=True)
for n in ("gums", "bat"):
    im = Image.open("%s/%s.png" % (src, n))
    Image.merge("LA", (Image.new("L", im.size, 10), im.getchannel("A"))).save("%s/%s.png" % (dst, n), optimize=True)

# The logo (used unaltered, only scaled) and its glow: orange, tight, mostly around the circuit lines.
lg = Image.open(logo).convert("RGBA")
lg = lg.crop(lg.getbbox())
W = 960
H = round(lg.height * W / lg.width)
lg = lg.resize((W, H), Image.LANCZOS)
lg.save(dst + "/logo.png", optimize=True)
pad = 80
a = np.array(lg).astype(float)
r, g, b, al = (a[..., i] for i in range(4))
circuit = ((r > 180) & (g < 170) & (b < 110) & (al > 60)).astype(float)
m = np.zeros((H + 2 * pad, W + 2 * pad))
m[pad:pad + H, pad:pad + W] = circuit + (al / 255) * 0.18
mi = Image.fromarray((np.clip(m, 0, 1) * 255).astype("uint8"))
g1 = np.array(mi.filter(ImageFilter.GaussianBlur(6))).astype(float) / 255
g2 = np.array(mi.filter(ImageFilter.GaussianBlur(18))).astype(float) / 255
A = np.clip(g1 * 1.3 + g2 * 0.9, 0, 1) * 0.9
out = np.zeros((H + 2 * pad, W + 2 * pad, 4), dtype="uint8")
out[..., 0], out[..., 1], out[..., 2], out[..., 3] = 255, 118, 40, (A * 255).astype("uint8")
Image.fromarray(out).save(dst + "/logo-glow.png", optimize=True)

# Soft dark shade behind the password line, so it reads over the bright sky.
yy, xx = np.mgrid[0:512, 0:1024]
d = np.sqrt(((xx - 512) / 512) ** 2 + ((yy - 256) / 256) ** 2)
S = np.zeros((512, 1024, 4), dtype="uint8")
S[..., 0], S[..., 1], S[..., 2] = 12, 6, 16
S[..., 3] = (np.clip(1 - d, 0, 1) ** 1.6 * 150).astype("uint8")
Image.fromarray(S).save(dst + "/shade.png", optimize=True)
