# Composite RGBA renders onto the brand ink and build a contact sheet. Args: out.png files...
import sys
from PIL import Image
out, files = sys.argv[1], sys.argv[2:]
ims = []
for f in files:
    im = Image.open(f).convert("RGBA"); bg = Image.new("RGBA", im.size, (0x16, 0x18, 0x1D, 255)); bg.alpha_composite(im)
    bg.convert("RGB").save(f.replace(".png", "_ink.png")); ims.append(bg.convert("RGB"))
W = sum(i.width for i in ims); c = Image.new("RGB", (W, ims[0].height)); x = 0
for i in ims: c.paste(i, (x, 0)); x += i.width
c.resize((W // 2, ims[0].height // 2)).save(out)
