#!/usr/bin/env python3
"""Builds the artwork and font tables for the backbox display firmware (backbox/firmware/src/art.h).
Each table gets a 320x176 picture cut from its backglass, with the title painted on."""
import json, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = lambda *p: os.path.join(ROOT, "assets", *p)
OUT = os.path.join(ROOT, "backbox", "firmware", "src", "art.h")
W, H = 320, 176

# table json, backglass, top of the 600x330 crop, lamp colour of the score panel
TABLES = [
    (A("table.json"), A("art", "backglass.jpg"), 205, (255, 150, 30)),
    (A("tables", "backrooms", "table.json"), A("tables", "backrooms", "backglass.jpg"), 330, (235, 215, 90)),
    (A("tables", "oklahoma", "table.json"), A("tables", "oklahoma", "backglass.jpg"), 300, (255, 120, 60)),
    (A("tables", "lastresort", "table.json"), A("tables", "lastresort", "backglass.jpg"), 400, (240, 190, 80)),
    (A("tables", "deadair", "table.json"), A("tables", "deadair", "backglass.jpg"), 360, (255, 110, 180)),
    (A("tables", "badmedicine", "table.json"), A("tables", "badmedicine", "backglass.jpg"), 380, (255, 190, 60)),
    (A("tables", "slingshot", "table.json"), A("tables", "slingshot", "backglass.jpg"), 330, (255, 150, 50)),
    (A("tables", "founding", "table.json"), A("tables", "founding", "backglass.jpg"), 300, (255, 200, 110)),
    (A("tables", "cushions", "table.json"), A("tables", "cushions", "backglass.jpg"), 150, (255, 200, 80)),
]


def rgb565(im):
    out = bytearray()
    for r, g, b in im.convert("RGB").get_flattened_data():
        v = ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3)
        out += bytes((v >> 8, v & 255))          # high byte first, the order the panel wants
    return bytes(out)


def paletted(im):
    """One byte a pixel and a 256-colour palette of its own: half the size of 16-bit colour, so
    the display's memory holds twice as many tables. Returns (palette as RGB565 bytes, indices)."""
    q = im.convert("RGB").quantize(256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG)
    pal = q.getpalette()[:768]
    pal += [0] * (768 - len(pal))
    out = bytearray()
    for i in range(256):
        r, g, b = pal[i * 3:i * 3 + 3]
        v = ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3)
        out += bytes((v >> 8, v & 255))
    return bytes(out), q.tobytes(), q


def c_array(name, data, typ="uint8_t"):
    rows = []
    for i in range(0, len(data), 24):
        rows.append(",".join(str(b) for b in data[i:i + 24]))
    return "static const %s %s[] PROGMEM = {\n%s\n};\n" % (typ, name, ",\n".join(rows))


def picture(table, glass, top):
    im = Image.open(glass).convert("RGB").crop((0, top, 600, top + 330)).resize((W, H), Image.LANCZOS)
    th = table["theme"]
    fill = tuple(int(255 * c) for c in th.get("title_color", [1, 0.9, 0.2]))
    edge = tuple(int(255 * c) for c in th.get("title_outline", [0.6, 0.1, 0.05]))
    text = table.get("name", " ".join(table.get("title", [])))
    size = 34
    while True:
        font = ImageFont.truetype(A("fonts", "Bungee.ttf"), size)
        box = font.getbbox(text, stroke_width=3)
        if box[2] - box[0] <= W - 16 or size <= 14:
            break
        size -= 1
    d = ImageDraw.Draw(im)
    x = (W - (box[2] - box[0])) // 2 - box[0]
    d.text((x + 2, 8 + 3), text, font=font, fill=(0, 0, 0), stroke_width=3, stroke_fill=(0, 0, 0))
    d.text((x, 8), text, font=font, fill=fill, stroke_width=3, stroke_fill=edge)
    return im


def glyphs():
    """8x8 bitmaps for ASCII 32..95 from the score font."""
    font = ImageFont.truetype(A("fonts", "PressStart2P.ttf"), 8)
    out = bytearray()
    for code in range(32, 96):
        im = Image.new("L", (8, 8), 0)
        ImageDraw.Draw(im).text((0, 0), chr(code), font=font, fill=255)
        for y in range(8):
            row = 0
            for x in range(8):
                if im.getpixel((x, y)) > 127:
                    row |= 0x80 >> x
            out.append(row)
    return bytes(out)


def main():
    parts = ["// Made by tools/build_backbox_art.py. Do not edit by hand.\n#pragma once\n#include <stdint.h>\n"
             "#ifndef PROGMEM\n#define PROGMEM\n#endif\n#define ART_W %d\n#define ART_H %d\n" % (W, H)]
    names, lamps = [], []
    for i, (tj, glass, top, lamp) in enumerate(TABLES):
        table = json.load(open(tj))
        im = picture(table, glass, top)
        pal, idx, shown = paletted(im)
        shown.convert("RGB").save(os.path.join(ROOT, "tools", "out", "backbox_art_%d.png" % i))
        parts.append(c_array("PAL_%d" % i, pal))
        parts.append(c_array("ART_%d" % i, idx))
        names.append(table.get("name", "TABLE %d" % (i + 1)))
        lamps.append(lamp)
    parts.append(c_array("FONT8", glyphs()))
    parts.append("#define TABLE_COUNT %d\n" % len(TABLES))
    parts.append("static const uint8_t *const ART[] = {%s};\n" % ", ".join("ART_%d" % i for i in range(len(TABLES))))
    parts.append("static const uint8_t *const PAL[] = {%s};\n" % ", ".join("PAL_%d" % i for i in range(len(TABLES))))
    parts.append("static const char *const TABLE_NAME[] = {%s};\n" % ", ".join('"%s"' % n for n in names))
    parts.append("static const uint8_t LAMP[][3] = {%s};\n" % ", ".join("{%d,%d,%d}" % l for l in lamps))
    open(OUT, "w").write("".join(parts))
    print("wrote", OUT, os.path.getsize(OUT) // 1024, "KB of source")


if __name__ == "__main__":
    main()
