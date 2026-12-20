# Crops rendered 1920x1080 frames to the area the animation ever draws in and saves them as palette PNGs
# for the Plymouth theme: frame-000.png .. frame-NNN.png
import sys, glob
from PIL import Image
SRC, OUT = sys.argv[1], sys.argv[2]
BOX = (320, 432, 1600, 708)   # x0, y0, x1, y1 in the 1920x1080 frame (union of drawn pixels, plus a margin)
for i, f in enumerate(sorted(glob.glob(SRC + '/f*.png'))):
    im = Image.open(f).convert('RGB').crop(BOX)
    im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(f'{OUT}/frame-{i:03d}.png', optimize=False)
print(i + 1, 'frames')
