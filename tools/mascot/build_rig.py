#!/usr/bin/env python3
"""Cuts the mascot pictures into layers the app can move (LivingMascot.swift).

For every pose: the body with the face painted out (the plush texture is continued underneath), one sprite per eye,
mouth, brow and prop, and their places as fractions of the picture. Only the app's own pictures go in; needs PIL and
numpy. Run from the repository root:  python3 tools/mascot/build_rig.py
"""
import glob
import json
import os
import shutil

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ASSETS = "ios/App/Resources/Assets.xcassets"
OUT = f"{ASSETS}/MascotRig"
SWIFT = "ios/App/Features/Rewards/MascotRigData.swift"

# pose: {part: (x0, y0, x1, y1)} in pixels of the source picture.
FACES = {
    "welcome": {"eyeL": (362, 224, 413, 280), "eyeR": (498, 204, 557, 256), "mouth": (431, 246, 494, 284)},
    "happy": {"eyeL": (155, 132, 214, 173), "eyeR": (255, 117, 308, 151), "mouth": (211, 150, 273, 202)},
    "excited": {"eyeL": (186, 114, 243, 172), "eyeR": (279, 102, 328, 157), "mouth": (246, 141, 294, 187)},
    "eat": {"eyeL": (261, 220, 358, 272), "eyeR": (408, 200, 494, 250), "mouth": (357, 255, 420, 303)},
    "flex": {"eyeL": (257, 223, 309, 277), "eyeR": (386, 197, 451, 249), "mouth": (315, 246, 397, 322)},
    "lift": {"eyeL": (247, 210, 297, 260), "eyeR": (374, 177, 434, 223), "mouth": (314, 217, 379, 261)},
    "sleep": {"eyeL": (276, 238, 363, 282), "eyeR": (410, 214, 488, 259)},
    "streak": {"eyeL": (244, 205, 305, 262), "eyeR": (370, 176, 430, 233), "mouth": (299, 220, 391, 302)},
    "trophy": {"eyeL": (182, 253, 257, 303), "eyeR": (298, 239, 363, 279), "mouth": (246, 274, 326, 358)},
    "water": {"eyeL": (250, 233, 346, 286), "eyeR": (409, 214, 499, 262)},
    "worried": {"eyeL": (260, 247, 334, 323), "eyeR": (398, 233, 470, 306), "browL": (253, 206, 323, 262),
                "browR": (394, 196, 464, 242), "mouth": (341, 294, 410, 330)},
}
# Painted out and drawn by the app instead (a bubble, a drop of sweat).
ERASE = {"sleep": [(372, 268, 416, 316), (386, 244, 462, 308)], "worried": [(488, 220, 532, 281)]}
FILES = {"welcome": "mascot-welcome", "happy": "happy", "excited": "excited", "eat": "mascot-eat", "flex": "mascot-flex",
         "lift": "mascot-lift", "sleep": "mascot-sleep", "streak": "mascot-streak", "trophy": "mascot-trophy",
         "water": "mascot-water", "worried": "mascot-worried", "cool": "cool"}


def load(pose):
    path = next(p for p in glob.glob(f"{ASSETS}/Mascot*/*.png") if os.path.basename(p) == FILES[pose] + ".png")
    return np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)


def grow(mask, radius):
    image = Image.fromarray((mask * 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.MaxFilter(2 * radius + 1))) > 127


def soft(mask, radius):
    image = Image.fromarray((np.clip(mask, 0, 1) * 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255


def largest(mask):
    """The biggest connected blob of `mask`, with its holes filled."""
    height, width = mask.shape
    seen = np.zeros_like(mask)
    best = []
    for y, x in zip(*np.nonzero(mask)):
        if seen[y, x]:
            continue
        stack, blob = [(y, x)], []
        seen[y, x] = True
        while stack:
            cy, cx = stack.pop()
            blob.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < height and 0 <= nx < width and mask[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    stack.append((ny, nx))
        if len(blob) > len(best):
            best = blob
    result = np.zeros_like(mask)
    for y, x in best:
        result[y, x] = True
    outside = np.zeros_like(mask)
    stack = [(0, x) for x in range(width)] + [(height - 1, x) for x in range(width)]
    stack += [(y, 0) for y in range(height)] + [(y, width - 1) for y in range(height)]
    while stack:
        y, x = stack.pop()
        if 0 <= y < height and 0 <= x < width and not outside[y, x] and not result[y, x]:
            outside[y, x] = True
            stack += [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]
    return ~outside


def feature_mask(rgb):
    red, green, blue = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    dark = (rgb.max(axis=-1) < 150) & (green < np.maximum(red, blue) + 12)
    tongue = (red > blue * 1.25) & (red > 130)
    white = rgb.min(axis=-1) > 195
    return dark | tongue | white


def inpaint(rgb, mask):
    """Smooth colour from the rim (Laplace), plus plush grain borrowed from clean fur nearby."""
    result = rgb.copy()
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min() - 2, ys.max() + 3, xs.min() - 2, xs.max() + 3
    region, hole = result[y0:y1, x0:x1].copy(), mask[y0:y1, x0:x1]
    region[hole] = region[~hole].mean(axis=0)
    for _ in range(2500):
        mean = (np.roll(region, 1, 0) + np.roll(region, -1, 0) + np.roll(region, 1, 1) + np.roll(region, -1, 1)) / 4
        region[hole] = mean[hole]
    blurred = np.stack([np.asarray(Image.fromarray(rgb[..., c].astype(np.uint8)).filter(ImageFilter.GaussianBlur(4))) for c in range(3)], -1).astype(np.float32)
    grain = rgb - blurred
    height, width = mask.shape
    size, best = 44, None
    for y in range(0, height - size, 8):
        for x in range(0, width - size, 8):
            colour, detail = rgb[y:y + size, x:x + size], np.abs(grain[y:y + size, x:x + size])
            if mask[y:y + size, x:x + size].any() or detail.max() > 45:
                continue
            fur = (colour[..., 2] > colour[..., 0] + 80) & (colour[..., 2] > 170)
            distance = np.hypot(y + size / 2 - ys.mean(), x + size / 2 - xs.mean())
            if fur.all() and (best is None or distance < best[0]):
                best = (distance, grain[y:y + size, x:x + size])
    tile = best[1]
    tile = np.concatenate([tile, tile[::-1]], 0)
    tile = np.concatenate([tile, tile[:, ::-1]], 1)
    texture = tile[np.arange(y0, y1)[:, None] % tile.shape[0], np.arange(x0, x1)[None] % tile.shape[1]]
    result[y0:y1, x0:x1][hole] = (region + texture * 0.8)[hole]
    return np.clip(result, 0, 255)


def unmix(rgb, background, mask, solid):
    """The part alone: how much of each pixel is the part, and its colour without the fur behind it."""
    distance = np.linalg.norm(rgb - background, axis=-1)
    alpha = np.clip((distance - 46) / 110, 0, 1) * grow(mask, 2)
    alpha = np.maximum(alpha, solid.astype(np.float32))
    safe = np.maximum(alpha, 0.05)[..., None]
    colour = np.clip((rgb - (1 - alpha[..., None]) * background) / safe, 0, 255)
    return np.dstack([colour, alpha * 255])


def save(name, pixels):
    folder = f"{OUT}/{name}.imageset"
    os.makedirs(folder, exist_ok=True)
    Image.fromarray(np.clip(pixels, 0, 255).astype(np.uint8)).save(f"{folder}/{name}.png", optimize=True)
    with open(f"{folder}/Contents.json", "w") as file:
        json.dump({"images": [{"filename": f"{name}.png", "idiom": "universal"}], "info": {"author": "xcode", "version": 1},
                   "properties": {"compression-type": "lossy"}}, file, indent=2)


def crop(pixels, padding=2):
    ys, xs = np.nonzero(pixels[..., 3] > 6)
    height, width = pixels.shape[:2]
    y0, y1 = max(ys.min() - padding, 0), min(ys.max() + 1 + padding, height)
    x0, x1 = max(xs.min() - padding, 0), min(xs.max() + 1 + padding, width)
    return pixels[y0:y1, x0:x1], (x0, y0, x1, y1)


def polygon(shape, points):
    image = Image.new("L", (shape[1], shape[0]), 0)
    ImageDraw.Draw(image).polygon(points, fill=255)
    return np.asarray(image) > 127


def build(pose):
    source = load(pose)
    rgb, alpha = source[..., :3], source[..., 3]
    height, width = alpha.shape
    parts, holes, solids = {}, np.zeros((height, width), bool), {}
    for part, (x0, y0, x1, y1) in FACES.get(pose, {}).items():
        mask = np.zeros((height, width), bool)
        mask[y0:y1, x0:x1] = largest(feature_mask(rgb[y0:y1, x0:x1]))
        solids[part] = mask
        holes |= grow(mask, 8)
    for x0, y0, x1, y1 in ERASE.get(pose, []):
        ellipse = Image.new("L", (width, height), 0)
        ImageDraw.Draw(ellipse).rounded_rectangle((x0, y0, x1, y1), radius=min(x1 - x0, y1 - y0) // 2, fill=255)
        holes |= np.asarray(ellipse) > 127

    if pose == "eat":  # the fork with its salad, up to the paw
        area = polygon((height, width), [(388, 262), (470, 268), (492, 345), (486, 352), (488, 398), (462, 372), (392, 352)])
        red, green, blue = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        fork = area & (rgb.max(-1) > 70) & ((green > blue * 0.98) | (red > blue * 0.9))
        fork = np.asarray(Image.fromarray((fork * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(5))) > 127
        full = largest(fork)
        solids["prop"] = full
        holes |= grow(full, 5)

    body = rgb.copy()
    if pose == "streak":  # the flame in front of the body, without the paws
        red, blue = rgb[..., 0], rgb[..., 2]
        flame = (red > 150) & (red > blue * 1.6) & (alpha > 120)
        flame[:, :200] = False
        flame[:300, :260] = False
        flame[:160, 480:] = False
        flame[190:310, 240:395] &= rgb[190:310, 240:395, 1] > 95  # not the tongue
        flame[:310, 290:390] &= polygon((height, width), [(389, 236), (390, 311), (290, 311), (330, 300), (360, 280)])[:310, 290:390]
        flame = largest(flame)
        # A rim of the flame is taken off the body, so its tongues can sway without a second, still edge behind them.
        known, layer = ~flame, np.dstack([rgb, alpha])
        band = np.arange(height)[:, None] < 380
        for _ in range(9):
            around = [(np.roll(layer, shift, axis), np.roll(known, shift, axis)) for shift, axis in ((1, 0), (-1, 0), (1, 1), (-1, 1))]
            count = sum(k.astype(np.float32) for _, k in around)
            cover = sum(l[..., 3] * k for l, k in around)
            colour = sum(l[..., :3] * (l[..., 3] * k)[..., None] for l, k in around)
            new = ~known & (count > 0) & band
            layer[new, 3] = np.where(cover[new] / count[new] > 127, 255, 0)
            layer[new, :3] = colour[new] / np.maximum(cover[new], 1)[:, None]
            known |= new
        edge = soft(flame.astype(np.float32), 1.0)
        sprite, rect = crop(np.dstack([rgb, np.minimum(alpha, edge * 255)]))
        save("RigStreakFlame", sprite)
        parts["flame"] = ("RigStreakFlame", rect)
        rgb, alpha = layer[..., :3], layer[..., 3]

    if holes.any():
        clean = inpaint(rgb, holes)
        blend = soft(holes.astype(np.float32), 1.2)[..., None]
        blend = np.maximum(blend, holes[..., None])
        body = clean * blend + rgb * (1 - blend)
        for part, solid in solids.items():
            inner = ~grow(~solid, 1)
            sprite, rect = crop(unmix(rgb, clean, solid, inner))
            name = "Rig" + pose.capitalize() + part[0].upper() + part[1:]
            save(name, sprite)
            parts[part] = (name, rect)

    body_alpha = alpha.copy()
    if pose == "lift":  # the raised arm and its dumbbell; a stub stays under the seam
        arm = polygon((height, width), [(432, 20), (639, 20), (639, 246), (520, 246), (480, 230), (456, 190), (432, 165)])
        arm &= ~polygon((height, width), [(380, 140), (440, 140), (456, 188), (440, 236), (380, 236)])
        fade = np.clip((246 - np.arange(height)) / 16, 0, 1)[:, None]
        sprite, rect = crop(np.dstack([rgb, alpha * arm * fade]))
        save("RigLiftArm", sprite)
        parts["arm"] = ("RigLiftArm", rect)
        cut = arm & (np.arange(height)[:, None] < 200)
        body_alpha = alpha * (1 - soft(cut.astype(np.float32), 1.5) * grow(cut, 2))
        body_alpha[cut] = 0
        stub = arm & (np.arange(height)[:, None] < 224) & grow(alpha < 30, 4)
        body_alpha[stub] = 0

    # The yellow marks, the star and the drops of water stand free beside the body.
    free = {"happy": (315, 15, 424, 160), "excited": (300, 20, 424, 140), "flex": (500, 85, 640, 198), "cool": (325, 50, 424, 135),
            "streak": (430, 0, 640, 153), "water": (537, 165, 640, 238)}.get(pose)
    if free:
        x0, y0, x1, y1 = free
        window = np.zeros((height, width), bool)
        window[y0:y1, x0:x1] = True
        if pose == "water":
            free_mask = window
        else:
            yellow = (rgb[..., 0] > 170) & (rgb[..., 0] > rgb[..., 2] * 1.7) & (alpha > 60)
            free_mask = window & grow(yellow & window, 3)
        sprite, rect = crop(np.dstack([rgb, alpha * free_mask]))
        name = "Rig" + pose.capitalize() + "Accent"
        save(name, sprite)
        parts["accent"] = (name, rect)
        body_alpha = np.where(free_mask, 0, body_alpha)

    name = "Rig" + pose.capitalize() + "Body"
    save(name, np.dstack([body, body_alpha]))
    return width, height, name, parts


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    with open(f"{OUT}/Contents.json", "w") as file:
        json.dump({"info": {"author": "xcode", "version": 1}}, file, indent=2)
    lines = ["// Written by tools/mascot/build_rig.py. Do not edit by hand.", "import CoreGraphics", "",
             "extension MascotRig {", "    static let all: [MascotPose: MascotRig] = ["]
    for pose in FILES:
        width, height, body, parts = build(pose)
        lines.append(f"        .{pose}: MascotRig(")
        lines.append(f'            body: "{body}", aspect: {width / height:.4f},')
        entries = []
        for part, (name, (x0, y0, x1, y1)) in parts.items():
            frame = f"CGRect(x: {x0 / width:.4f}, y: {y0 / height:.4f}, width: {(x1 - x0) / width:.4f}, height: {(y1 - y0) / height:.4f})"
            entries.append(f'                .{part}: Sprite(image: "{name}", frame: {frame})')
        lines.append("            parts: [\n" + ",\n".join(entries) + "\n            ]")
        lines.append("        ),")
        print(pose, list(parts))
    lines[-1] = lines[-1].rstrip(",")
    lines += ["    ]", "}", ""]
    with open(SWIFT, "w") as file:
        file.write("\n".join(lines))


if __name__ == "__main__":
    main()
