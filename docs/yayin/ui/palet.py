#!/usr/bin/env python3
"""The palettes, worked out in OKLCH and checked for contrast. "son" is the one that ships, the rest are the candidates.
palet.py swift  → Swift source of "son"              palet.py sheet OUT.png  → swatches"""
import math, sys

def rgb(L, C, H):
    """OKLCH to sRGB; chroma gives way until the colour exists on every screen."""
    while True:
        a, b = C * math.cos(math.radians(H)), C * math.sin(math.radians(H))
        l, m, s = (L + .3963377774*a + .2158037573*b)**3, (L - .1055613458*a - .0638541728*b)**3, (L - .0894841775*a - 1.291485548*b)**3
        lin = (4.0767416621*l - 3.3077115913*m + .2309699292*s, -1.2684380046*l + 2.6097574011*m - .3413193965*s, -.0041960863*l - .7034186147*m + 1.707614701*s)
        if all(-1e-4 <= v <= 1.0001 for v in lin) or C <= 0:
            return tuple(round(255 * (12.92*v if v <= .0031308 else 1.055*v**(1/2.4) - .055)) for v in (min(1, max(0, x)) for x in lin))
        C -= .002
def lum(c):
    f = lambda v: v/12.92 if v <= .03928 else ((v+.055)/1.055)**2.4
    r, g, b = (f(v/255) for v in c); return .2126*r + .7152*g + .0722*b
def con(a, b):
    a, b = lum(a), lum(b); return (max(a, b)+.05)/(min(a, b)+.05)
def mix(a, b, t): return tuple(round(x*t + y*(1-t)) for x, y in zip(a, b))

def fg(H, C, grounds, dark, start):
    """A foreground tone: starts at the wanted lightness and moves until it holds 4.5 on every ground and on its own 16 % chip."""
    L = start
    while True:
        c = rgb(L, C, H)
        if all(con(c, g) >= 4.6 and con(c, mix(c, g, .16)) >= 4.55 for g in grounds): return c
        L += .005 if dark else -.005

# ground hue and chroma, action (L, C, H), earned, done, warning, error, levels as (hue, chroma), food, water, protein, carbs, fat
C = {
 "son":      dict(white=True, ground=(0, 0), base=.150, ladder=(.68, .75, .75, .77, .77, .85), fill=(1, 0, 0), earned=(88, .115), done=(0, 0), warn=(70, .12), error=(27, .15),
                  levels=[(0, 0), (232, .085), (290, .09), (348, .115), (46, .12), (86, .125)], food=(0, 0), water=(230, .10), protein=(290, .09), carbs=(88, .115), fat=(20, .11)),
 "visne":    dict(ground=(25, .004), base=.155, ladder=(.70, .75, .75, .77, .77, .85), fill=(.455, .145, 14), earned=(88, .115), done=(222, .075), warn=(70, .12), error=(40, .16),
                  levels=[(25, .004), (232, .085), (290, .09), (348, .115), (46, .12), (86, .125)], food=(16, .12), water=(230, .10), protein=(345, .11), carbs=(88, .115), fat=(48, .105)),
 "yesil":   dict(ground=(170, .015), base=.155, ladder=(.70, .74, .76, .78, .83, .85), fill=(.500, .095, 168), earned=(88, .115), done=(138, .13), warn=(62, .12), error=(22, .14),
                  levels=[(170, .012), (290, .085), (238, .095), (168, .10), (124, .13), (84, .125)], food=(130, .12), water=(230, .10), protein=(168, .10), carbs=(88, .115), fat=(48, .105)),
 "nar":      dict(ground=(15, .012), fill=(.505, .170, 14), earned=(88, .115), done=(150, .10), warn=(70, .12), error=(42, .15),
                  levels=[(20, .012), (230, .08), (170, .08), (88, .115), (50, .12), (8, .13)], food=(135, .11), water=(230, .10), protein=(8, .12), carbs=(88, .115), fat=(50, .11)),
 "cam":      dict(ground=(170, .012), fill=(.500, .095, 168), earned=(48, .105), done=(140, .12), warn=(85, .12), error=(22, .14),
                  levels=[(170, .012), (230, .08), (168, .095), (105, .11), (48, .11), (350, .11)], food=(130, .12), water=(230, .10), protein=(168, .10), carbs=(90, .115), fat=(48, .105)),
 "patlican": dict(ground=(325, .016), fill=(.490, .155, 350), earned=(112, .125), done=(158, .10), warn=(75, .12), error=(32, .15),
                  levels=[(325, .012), (235, .08), (165, .085), (112, .125), (60, .12), (350, .13)], food=(135, .115), water=(230, .10), protein=(350, .12), carbs=(80, .115), fat=(45, .11)),
}

def build(p, dark):
    gh, gc = p["ground"]; b = p.get("base", .135); k = 1 if dark else .45
    if dark:
        t = dict(background=rgb(b, gc*.9, gh), surface=rgb(b+.055, gc*1.1, gh), surfaceRaised=rgb(b+.112, gc*1.3, gh), surfaceOverlay=rgb(.300, gc*1.4, gh),
                 separator=rgb(.310, gc*1.4, gh), surfaceTop=rgb(b+.087, gc*1.25, gh), edgeTop=rgb(.365, gc*1.5, gh), edgeBottom=rgb(.215, gc*1.2, gh),
                 textPrimary=rgb(.965, gc*.35, gh), textSecondary=rgb(.775, gc*.8, gh), textTertiary=rgb(.690, gc*.9, gh))
    else:
        t = dict(background=rgb(.965, gc*k, gh), surface=(255, 255, 255), surfaceRaised=rgb(.945, gc*k*1.3, gh), surfaceOverlay=rgb(.915, gc*k*1.6, gh),
                 separator=rgb(.875, gc*k*1.8, gh), surfaceTop=(255, 255, 255), edgeTop=rgb(.875, gc*k*1.8, gh), edgeBottom=rgb(.875, gc*k*1.8, gh),
                 textPrimary=rgb(.205, gc*1.6, gh), textSecondary=rgb(.420, gc*1.5, gh), textTertiary=rgb(.475, gc*1.5, gh))
    g = [t["background"], t["surface"], t["surfaceRaised"]]
    s = .78 if dark else .50
    ink = rgb(.205, gc*1.6, gh)
    f = lambda hc, L=s: fg(hc[0], hc[1], g, dark, L)
    fill = rgb(*p["fill"])
    t |= dict(accent=f((p["fill"][2], p["fill"][1]*.72), .79 if dark else .47), accentFill=fill, onAccent=(255, 255, 255),
              highlight=f(p["earned"], .83 if dark else .50), highlightFill=rgb(.83, p["earned"][1], p["earned"][0]), onHighlight=ink,
              flame=f((43, .19), .72 if dark else .50), flameTip=rgb(.63, .235, 29), flameFill=rgb(.72, .19, 47), flameCore=rgb(.87, .17, 88),
              ice=f((215, .10), .80 if dark else .50), iceTip=rgb(.96, .03, 205), iceFill=rgb(.80, .11, 215), iceDeep=rgb(.60, .13, 235),
              xp=f((255, .16), .72 if dark else .50), xpFill=rgb(.66 if dark else .58, .19, 255),
              success=f(p["done"]), warning=f(p["warn"], .82 if dark else .50), error=f(p["error"], .74 if dark else .47),
              food=f(p["food"], .81 if dark else .50), water=f(p["water"]), waterDeep=rgb(.50 if dark else .60, .10, p["water"][0]+8),
              protein=f(p["protein"], .77 if dark else .48), carbs=f(p["carbs"], .83 if dark else .50), fat=f(p["fat"], .74 if dark else .47),
              levels=[f(x, (p.get("ladder") or (.72, .77, .78, .84, .77, .75))[i] if dark else (.46, .50, .50, .50, .48, .46)[i]) for i, x in enumerate(p["levels"])])
    # The same steps as shapes (dots, bars, rings): never words, so on the light ground they stay clear colours.
    t["levelFills"] = t["levels"] if dark else [rgb(.60 if i == 0 else .74, c*1.05, h) for i, (h, c) in enumerate(p["levels"])]
    if p.get("white"):  # the action has no hue: white on the night ground, ink on the light one
        ink = (17, 17, 17); on, off = ((255, 255, 255), ink) if dark else (ink, (255, 255, 255))
        t |= dict(accent=on, accentFill=on, onAccent=off, success=on, food=on); fill = on
    for name, a, b in [("onAccent/fill", t["onAccent"], fill), ("ink/highlightFill", ink, t["highlightFill"]), ("ink/food", ink, t["food"] if dark else rgb(.8, .1, 135)), ("ink/water", ink, t["water"] if dark else rgb(.78, .1, 230))]:
        if con(a, b) < 4.5: print("LOW", name, round(con(a, b), 2), file=sys.stderr)
    for x in ("textPrimary", "textSecondary", "textTertiary"):
        for y in g:
            if con(t[x], y) < 4.5: print("LOW", x, round(con(t[x], y), 2), file=sys.stderr)
    return t

hx = lambda c: "%02X%02X%02X" % c
if sys.argv[1] == "swift":
    for name, p in [("son", C["son"])]:
        for dark in (True, False):
            t = build(p, dark)
            print(f"    public static let {'dark' if dark else 'light'} = Palette(")
            rows = [f"        {k}: RGB(hex: 0x{hx(v)})" for k, v in t.items() if not k.startswith("level")]
            rows += [f"        {k}: [" + ",\n                 ".join(", ".join(f"RGB(hex: 0x{hx(v)})" for v in t[k][i:i+3]) for i in (0, 3)) + "]" for k in ("levels", "levelFills")]
            print(",\n".join(rows) + "\n    )")
else:
    from PIL import Image, ImageDraw
    im = Image.new("RGB", (1500, len(C)*300), (90, 90, 90)); d = ImageDraw.Draw(im); y = 0
    for name, p in C.items():
        for dark in (True, False):
            t = build(p, dark); d.rectangle((0, y, 1500, y+146), fill=t["background"]); d.text((8, y+4), name + (" dark" if dark else " light"), fill=t["textPrimary"])
            cs = [(k, v) for k, v in t.items() if not k.startswith("level")] + [("L%d" % i, v) for i, v in enumerate(t["levels"])]
            for i, (k, v) in enumerate(cs):
                x, yy = 8 + (i % 16)*93, y + 20 + (i // 16)*62
                d.rectangle((x, yy, x+88, yy+44), fill=v); d.text((x, yy+46), k[:9] + " " + hx(v), fill=t["textSecondary"])
            y += 150
    im.save(sys.argv[2])
