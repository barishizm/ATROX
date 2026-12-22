#!/usr/bin/env python3
"""Contact sheet of pictures: sheet.py OUT.jpg WIDTH FILE... (WIDTH = width of one picture in points)."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
out, width, files = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
shots = []
for f in files:
    im = Image.open(f).convert("RGB"); im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS); shots.append((Path(f).stem, im))
gap, top = 14, 22
sheet = Image.new("RGB", (len(shots) * (width + gap) + gap, max(i.height for _, i in shots) + top + gap), (70, 70, 74))
draw = ImageDraw.Draw(sheet)
for n, (name, im) in enumerate(shots):
    x = gap + n * (width + gap); draw.text((x, 6), name, fill="white"); sheet.paste(im, (x, top))
sheet.save(out, quality=88)
