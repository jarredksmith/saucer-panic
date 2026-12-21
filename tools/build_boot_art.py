#!/usr/bin/env python3
"""Draws the loading screen: pi/boot/splash_{0,90,270}.png for the Pi's boot (empty bar, the boot
fills it) and assets/art/loading.png for the game's own first seconds (full bar).
To use your own art, replace pi/boot/custom.png (600x1024, portrait) and run this again."""
import glob, json, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
W, H = 600, 1024
BAR = (90, 912, 510, 932)            # the loading bar, in portrait pixels; pi/boot/pinball.script uses the same box
AMBER = (255, 190, 70)


def font(name, size):
    return ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", name), size)


def centre(d, y, text, f, fill):
    w = d.textlength(text, font=f)
    d.text(((W - w) / 2, y), text, font=f, fill=fill)


def base():
    custom = os.path.join(ROOT, "pi", "boot", "custom.png")
    if os.path.exists(custom):
        return Image.open(custom).convert("RGB").resize((W, H), Image.LANCZOS)
    im = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(im)
    centre(d, 70, "PINBALL", font("Bungee.ttf", 104), AMBER)
    # every table's backglass, in the order the game lists them
    src = open(os.path.join(ROOT, "scripts", "main.gd")).read()
    block = src[src.index("const TABLES"):src.index("]", src.index("const TABLES"))]
    paths = [p.split('"')[0] for p in block.split('res://')[1:]]
    tw, th, gap = 120, 205, 14
    cols = 4
    x0 = (W - cols * tw - (cols - 1) * gap) // 2
    for i, p in enumerate(paths):
        folder = os.path.dirname(p)
        art = os.path.join(ROOT, folder, "art" if folder == "assets" else "", "backglass.jpg")
        t = Image.open(art).convert("RGB").resize((tw, th), Image.LANCZOS)
        x = x0 + (i % cols) * (tw + gap)
        y = 262 + (i // cols) * (th + gap)
        im.paste(t, (x, y))
        d.rectangle((x - 2, y - 2, x + tw + 1, y + th + 1), outline=(120, 90, 40), width=2)
    return im


def finish(im, full):
    im = im.copy()
    d = ImageDraw.Draw(im)
    centre(d, BAR[1] - 44, "LOADING", font("PressStart2P.ttf", 20), (235, 235, 235))
    d.rectangle((BAR[0] - 4, BAR[1] - 4, BAR[2] + 3, BAR[3] + 3), outline=(150, 150, 150), width=2)
    if full:
        d.rectangle(BAR, fill=AMBER)
    return im


b = base()
out = os.path.join(ROOT, "pi", "boot")
empty = finish(b, False)
empty.save(os.path.join(out, "splash_0.png"))
empty.rotate(-90, expand=True).save(os.path.join(out, "splash_90.png"))      # same turn as the game: clockwise
empty.rotate(90, expand=True).save(os.path.join(out, "splash_270.png"))
Image.new("RGB", (8, 8), AMBER).save(os.path.join(out, "fill.png"))
finish(b, True).save(os.path.join(ROOT, "assets", "art", "loading.png"))
print("boot art written")
