#!/usr/bin/env python3
"""App Store screenshots from raw simulator pictures: compose.py RAW_DIR OUT_DIR   (raw pictures: tools/store/shoot.sh)

Per page and language one 1320 x 2868 picture (6.9-inch iPhone) and the same at 1206 x 2622 in LANGUAGE/6.3 (the size App
Store Connect requires), both without alpha: a headline over a dimmed photograph from the app,
and the real screen under it. White and neutral greys, as in the app (KARARLAR 16j, 16k): colour only comes from the screen.
The words state what the screen shows; nothing here is a rating, a user count or a promise.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "ios/App/Resources/Assets.xcassets"
W, H = 1320, 2868
MEDIUM = (1206, 2622)
MARGIN, SCREEN_W, TOP = 96, 1010, 742
INK, QUIET, GLOW = (255, 255, 255), (190, 190, 190), (150, 150, 150)

# raw picture, photograph, {language: (headline lines, second line)}
PAGES = [
    ("analysis", "TrainChalk", {
        "en": (["Know how strong", "you really are"], "Your Strength Score, 0 to 100, among lifters\nof your sex, age and body weight."),
        "tr": (["Gerçekte ne kadar", "güçlüsün?"], "0–100 arası Güç Skorun: cinsiyetin, yaşın ve\nkilondaki ağırlık çalışanlar arasında."),
    }),
    ("workout-live-rest", "TrainPush", {
        "en": (["One tap", "per set"], "Your next target is already filled in,\nand the rest starts by itself."),
        "tr": (["Set başına", "tek dokunuş"], "Sıradaki hedefin yazılı gelir,\ndinlenme kendiliğinden başlar."),
    }),
    ("workout-summary-1", "TrainClap", {
        "en": (["Every workout", "adds up"], "Totals, records and the change in your score,\nright after the last set."),
        "tr": (["Her antrenman", "sayılır"], "Toplamın, rekorların ve skorundaki değişim\nson setin hemen ardından."),
    }),
    ("analysis-score-1", "TrainDeadlift", {
        "en": (["See what the next", "level takes"], "In kilograms or pounds, lift by lift.\nThen set it as your goal."),
        "tr": (["Bir sonraki seviye", "kaç kilo?"], "Hareket hareket, kilogram ya da pound olarak.\nSonra kendine hedef koy."),
    }),
    ("coach", "TrainRack", {
        "en": (["A coach that has", "read your log"], "AI suggestions. Your program changes only\nwhen you say yes. Needs a free account."),
        "tr": (["Kayıtlarını", "okuyan bir koç"], "Yapay zekâ önerir; programın yalnızca sen\nonaylayınca değişir. Ücretsiz hesap gerekir."),
    }),
    ("workout-exercise-history", "TrainPull", {
        "en": (["Watch every", "lift move"], "Weight, volume and estimated 1RM\nfor every exercise."),
        "tr": (["Her hareketin", "gelişimini gör"], "Ağırlık, hacim ve tahmini 1TM,\nher hareket için."),
    }),
    ("nutrition", "MealLunchPhoto", {
        "en": (["Food and water,", "same place"], "A diary with a barcode scanner, recipes\nand a target worked out from your profile."),
        "tr": (["Yemek ve su", "aynı yerde"], "Barkod okuyucu, tarifler ve profilinden\nhesaplanan hedefle günlük."),
    }),
    ("workout", "TrainLocker", {
        "en": (["Open it and", "start lifting"], "Today's workout is ready. Logging works\noffline and without an account."),
        "tr": (["Aç ve", "başla"], "Bugünün antrenmanı hazır. Kayıt internetsiz\nve hesapsız çalışır."),
    }),
]


def font(size, weight, width=100):
    face = ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", size)
    face.set_variation_by_axes([width, min(96, max(17, size)), 400, weight])
    return face


def cover(image, width, height, focus=0.35):
    scale = max(width / image.width, height / image.height)
    image = image.resize((round(image.width * scale), round(image.height * scale)), Image.LANCZOS)
    left, top = (image.width - width) // 2, round((image.height - height) * focus)
    return image.crop((left, top, left + width, top + height))


def ramp(height, stops):
    """A one-pixel-wide vertical ramp of alpha values, stretched to the canvas width."""
    column = Image.new("L", (1, height))
    for y in range(height):
        t = y / height
        for (a, va), (b, vb) in zip(stops, stops[1:]):
            if a <= t <= b:
                column.putpixel((0, y), round(va + (vb - va) * (t - a) / (b - a)))
                break
    return column.resize((W, height))


def background(photo):
    canvas = Image.new("RGB", (W, H), (10, 10, 10))
    picture = cover(Image.open(next((ART / f"{photo}.imageset").glob("*.jpg"))).convert("RGB"), W, 1500)
    canvas.paste(picture, (0, 0), ramp(1500, [(0, 92), (0.35, 74), (1, 0)]))
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((-120, 760, W + 120, 2500), fill=46)
    canvas.paste(Image.new("RGB", (W, H), GLOW), (0, 0), glow.filter(ImageFilter.GaussianBlur(220)))
    return canvas


def rounded(size, radius):
    big = Image.new("L", (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size[0] * 2 - 1, size[1] * 2 - 1), radius * 2, fill=255)
    return big.resize(size, Image.LANCZOS)


def phone(canvas, raw):
    screen = Image.open(raw).convert("RGB")
    height = round(screen.height * SCREEN_W / screen.width)
    screen = screen.resize((SCREEN_W, height), Image.LANCZOS)
    x, bezel = (W - SCREEN_W) // 2, 20
    body = (SCREEN_W + 2 * bezel, height + 2 * bezel)
    shadow = Image.new("L", (W, H), 0)
    shadow.paste(190, (x - bezel, TOP - bezel + 30), rounded(body, 150))
    canvas.paste((0, 0, 0), (0, 0), shadow.filter(ImageFilter.GaussianBlur(46)))
    edge = (body[0] + 6, body[1] + 6)
    canvas.paste((98, 98, 98), (x - bezel - 3, TOP - bezel - 3), rounded(edge, 153))
    canvas.paste((12, 12, 12), (x - bezel, TOP - bezel), rounded(body, 150))
    canvas.paste(screen, (x, TOP), rounded((SCREEN_W, height), 130))


def headline(canvas, lines, note):
    draw = ImageDraw.Draw(canvas)
    size = 146
    while max(draw.textlength(line, font=font(size, 700)) for line in lines) > W - 2 * MARGIN:
        size -= 4
    face, y = font(size, 700), 150
    for line in lines:
        draw.text((MARGIN, y), line, font=face, fill=INK, anchor="la")
        y += round(size * 1.12)
    draw.multiline_text((MARGIN, y + 34), note, font=font(46, 500), fill=QUIET, spacing=16)


def main(raw, out):
    for language in ("en", "tr"):
        folder = Path(out) / language
        (folder / "6.3").mkdir(parents=True, exist_ok=True)
        for number, (name, photo, words) in enumerate(PAGES, 1):
            canvas = background(photo)
            phone(canvas, Path(raw) / language / f"{name}.png")
            headline(canvas, *words[language])
            canvas.save(folder / f"{number}-{name}.jpg", quality=90, subsampling=0)
            canvas.resize(MEDIUM, Image.LANCZOS).save(folder / "6.3" / f"{number}-{name}.jpg", quality=90, subsampling=0)
        print(language, len(PAGES), "pictures")


if __name__ == "__main__":
    main(*sys.argv[1:3])
