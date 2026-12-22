#!/usr/bin/env python3
"""Screens side by side: row.py OUT.png SCALE PICTURE..."""
import sys
from PIL import Image
out, scale, files = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
ims = [Image.open(f).convert("RGB") for f in files]
sizes = [(int(i.width * scale), int(i.height * scale)) for i in ims]
sheet = Image.new("RGB", (sum(w for w, _ in sizes) + 20 * (len(ims) - 1), max(h for _, h in sizes)), (60, 60, 60))
x = 0
for im, size in zip(ims, sizes):
    sheet.paste(im.resize(size, Image.LANCZOS), (x, 0))
    x += size[0] + 20
sheet.save(out)
