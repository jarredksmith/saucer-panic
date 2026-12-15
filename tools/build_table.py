#!/usr/bin/env python3
"""Builds the table definition, the playfield texture and the sound effects.

Everything in the game (physics, 3D meshes, printed inserts) is driven by
assets/table.json, so the art always lines up with what the ball hits.

Units are inches. x runs left->right (-10..10), y runs from the top of the
table (0) to the player (40). Gravity pulls toward +y.

Usage:  python3 tools/build_table.py [raw_playfield.png] [raw_backglass.png]
"""
import json, math, os, sys, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = lambda *p: os.path.join(ROOT, "assets", *p)

C = -0.7            # centre line of the playfield (the plunger lane eats the right edge)
LW, RW = -10.0, 8.6  # playfield side walls
segs, circles, inserts, sensors = [], [], [], []


def mx(x):
    """Mirror an x position around the playfield centre line."""
    return 2 * C - x


def seg(a, b, k="wall", h=1.0, e=0.45, one=0, vis=1):
    segs.append({"a": [round(a[0], 3), round(a[1], 3)], "b": [round(b[0], 3), round(b[1], 3)],
                 "k": k, "h": h, "e": e, "one": one, "vis": vis})


def poly(pts, **kw):
    for p, q in zip(pts[:-1], pts[1:]):
        seg(p, q, **kw)


def post(c, r=0.25, k="post", e=0.7):
    circles.append({"c": [round(c[0], 3), round(c[1], 3)], "r": r, "k": k, "e": e})


def both(fn):
    """Run a builder for the left side and again mirrored for the right."""
    fn(lambda x: x, "l")
    fn(mx, "r")


# ---------------------------------------------------------------- outer shell
seg((LW, 40), (LW, 10))
arc = [(10 * math.cos(math.radians(t)), 10 - 10 * math.sin(math.radians(t)))
       for t in np.linspace(180, 0, 29)]
poly(arc)
seg((10, 10), (10, 40))
seg((RW, 40), (RW, 9.0))                       # plunger lane wall
post((RW, 9.0), 0.15)
seg((RW, 38.2), (10, 38.2), k="plunger", e=0.15, vis=0)
# One-way gates. A gate only collides with balls on the side its normal points to.
seg((10, 7.6), (RW, 9.0), k="gate", one=1, e=0.3, h=0.5)       # lane exit: no way back in
seg((-4.7, 3.1), (-4.2, 0.75), k="gate", one=1, e=0.25, h=0.5)  # stops a launched ball over the lanes

# ---------------------------------------------------------------- orbit guides
L_GUIDE = [(-8.3, 17.5), (-8.3, 10.0), (-8.1, 8.0), (-7.4, 6.0), (-6.3, 4.5), (-5.2, 3.5), (-4.7, 3.1)]
R_GUIDE = [(7.0, 17.5), (7.0, 10.0), (6.8, 8.0), (6.2, 6.2), (5.2, 4.6), (4.0, 3.5), (3.3, 3.1)]
for g in (L_GUIDE, R_GUIDE):
    poly(g)
    post(g[0], 0.22)
    post(g[-1], 0.22)

# ---------------------------------------------------------------- top lanes
LANE_X = []
edges = [-4.7, -2.05, 0.65, 3.3]
for x in edges[1:-1]:
    seg((x, 3.4), (x, 5.2), h=0.7)
    post((x, 3.4), 0.2)
    post((x, 5.2), 0.2)
for i in range(3):
    lx = (edges[i] + edges[i + 1]) / 2
    LANE_X.append(lx)
    sensors.append({"id": "lane%d" % i, "p": [lx, 4.3], "r": 0.7})
    inserts.append({"id": "lane%d" % i, "p": [lx, 6.15], "r": 0.5, "col": [0.3, 1.0, 0.3], "label": "RAY"[i]})

# ---------------------------------------------------------------- pop bumpers
BUMPERS = [(-3.0, 9.0), (1.6, 9.0), (-0.7, 11.7)]
for i, b in enumerate(BUMPERS):
    circles.append({"c": list(b), "r": 1.1, "k": "bumper%d" % i, "e": 0.9})

# ---------------------------------------------------------------- saucer pocket
SCOOP = (C, 15.5)
poly([(-2.85, 17.3), (-2.85, 14.4), (C, 13.5), (mx(-2.85), 14.4), (mx(-2.85), 17.3)])
post((C, 13.5), 0.2)
dw = (mx(-2.85) - -2.85) / 3
for i in range(3):
    seg((-2.85 + dw * i, 17.3), (-2.85 + dw * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
post((-2.85, 17.3), 0.15)
post((mx(-2.85), 17.3), 0.15)
sensors.append({"id": "scoop", "p": list(SCOOP), "r": 0.6})


# ---------------------------------------------------------------- ramps + standups
def ramp_side(m, s):
    seg((m(-2.85), 14.4), (m(-6.5), 15.6))                    # sloped roof sheds balls outward
    seg((m(-6.5), 15.6), (m(-6.5), 18.6))                     # outer ramp wall
    seg((m(-4.3), 14.9), (m(-4.3), 18.4))                     # inner ramp wall
    post((m(-6.5), 18.6), 0.2)
    post((m(-4.3), 18.45), 0.2)
    seg((m(-4.2), 18.3), (m(-2.95), 17.55), k="stand_" + s, h=0.9, e=0.6)
    inserts.append({"id": "stand_" + s, "p": [m(-3.55), 19.5], "r": 0.5, "col": [1.0, 0.9, 0.2], "label": "2X"})
    inserts.append({"id": "ramp_" + s, "p": [m(-5.4), 20.4], "r": 0.75, "col": [1.0, 0.25, 0.2], "shape": "arrow",
                    "label": ""})
    inserts.append({"id": "orbit_" + s, "p": [m(-9.15), 19.4], "r": 0.6, "col": [0.3, 0.6, 1.0], "shape": "arrow",
                    "label": ""})
    sensors.append({"id": "orbit_" + s, "p": [m(-9.15), 12.0], "r": 0.8})
    # orbit exit deflector, steers a falling ball toward the inlane
    seg((m(LW), 22.0), (m(-8.75), 24.2), k="rubber", e=0.5, h=0.7)
    post((m(-8.75), 24.2), 0.2)
    # slingshot
    T, BL, BR = (m(-7.0), 27.3), (m(-7.0), 31.5), (m(-4.7), 32.75)
    seg(T, BL, h=0.8)
    seg(BL, BR, h=0.8)
    seg(BR, T, k="sling_" + s, e=0.6, h=0.8)
    for p in (T, BL, BR):
        post(p, 0.25)
    # inlane / outlane divider and the guide feeding the flipper
    seg((m(-8.5), 28.6), (m(-8.5), 32.51), h=0.7)
    post((m(-8.5), 28.6), 0.25)
    seg((m(-8.5), 32.51), (m(-4.26), 34.80), h=0.7)
    sensors.append({"id": "inlane_" + s, "p": [m(-7.75), 30.2], "r": 0.55})
    sensors.append({"id": "outlane_" + s, "p": [m(-9.25), 31.0], "r": 0.55})
    inserts.append({"id": "inlane_" + s, "p": [m(-7.75), 30.2], "r": 0.42, "col": [1.0, 1.0, 1.0], "label": ""})
    inserts.append({"id": "outlane_" + s, "p": [m(-9.25), 31.0], "r": 0.42, "col": [1.0, 0.2, 0.2], "label": ""})


both(ramp_side)
sensors.append({"id": "spinner", "p": [-9.15, 14.6], "r": 0.7})

RAMP_L = [(-5.4, 17.8, 0.0), (-5.4, 15.4, 1.5), (-5.9, 12.8, 2.6), (-7.4, 11.1, 3.0), (-9.0, 11.9, 3.0),
          (-9.3, 15.0, 2.9), (-9.3, 22.0, 2.4), (-8.9, 26.0, 1.6), (-7.75, 28.2, 0.6), (-7.75, 29.3, 0.0)]
ramps = [
    {"id": "l", "zone": [-6.5, 15.6, -4.3, 18.0], "path": [list(p) for p in RAMP_L]},
    {"id": "r", "zone": [mx(-4.3), 15.6, mx(-6.5), 18.0], "path": [[mx(x), y, h] for x, y, h in RAMP_L]},
]

# ---------------------------------------------------------------- flippers
flippers = [
    {"side": "l", "pivot": [C - 3.55, 35.2], "len": 3.0, "rest": 30.0, "up": -28.0, "r0": 0.42, "r1": 0.28},
    {"side": "r", "pivot": [C + 3.55, 35.2], "len": 3.0, "rest": 30.0, "up": -28.0, "r0": 0.42, "r1": 0.28},
]

# ---------------------------------------------------------------- printed inserts
for i, ch in enumerate("EARTH"):
    x = C + (i - 2) * 1.7
    y = 30.3 - 0.35 * (2 - abs(i - 2))
    inserts.append({"id": "earth%d" % i, "p": [x, y], "r": 0.68, "col": [1.0, 0.55, 0.1], "label": ch})
for i in range(4):
    inserts.append({"id": "bx%d" % (i + 2), "p": [C + (i - 1.5) * 1.5, 27.0], "r": 0.45, "col": [1.0, 1.0, 1.0],
                    "label": "%dX" % (i + 2)})
for i in range(3):
    inserts.append({"id": "hit%d" % i, "p": [C + (i - 1) * 1.25, 21.9], "r": 0.45, "col": [1.0, 0.15, 0.15],
                    "label": str(i + 1)})
inserts.append({"id": "saucer", "p": [C, 19.9], "r": 0.95, "col": [0.4, 1.0, 0.3], "shape": "arrow", "label": ""})
inserts.append({"id": "extra", "p": [C, 24.4], "r": 0.8, "col": [1.0, 0.3, 0.8], "label": "EXTRA\nBALL"})
inserts.append({"id": "again", "p": [C, 33.6], "r": 0.7, "col": [1.0, 0.85, 0.2], "label": "SHOOT\nAGAIN"})

table = {
    "center": C, "walls": [LW, RW], "ball_r": 0.53, "gravity": 44.0,
    "plunger": [9.3, 37.6], "drain_y": 39.3, "scoop": list(SCOOP), "scoop_eject": [C, 18.6],
    "bumpers": [list(b) for b in BUMPERS], "lane_x": LANE_X,
    "segs": segs, "circles": circles, "flippers": flippers,
    "inserts": inserts, "sensors": sensors, "ramps": ramps,
}
with open(A("table.json"), "w") as f:
    json.dump(table, f, separators=(",", ":"))
print("table.json: %d segments, %d circles, %d inserts, %d sensors" % (len(segs), len(circles), len(inserts), len(sensors)))

# ================================================================ playfield texture
TW, TH = 1024, 2048
PPU = TW / 20.0


def px(p):
    return ((p[0] + 10) * PPU, p[1] * PPU)


def font(name, size):
    return ImageFont.truetype(A("fonts", name + ".ttf"), size)


raw_pf = sys.argv[1] if len(sys.argv) > 1 else A("art", "playfield_raw.png")
raw_bg = sys.argv[2] if len(sys.argv) > 2 else A("art", "backglass_raw.png")
art = Image.open(raw_pf).convert("RGB")
w, h = art.size
cw = int(h * 0.5)
art = art.crop(((w - cw) // 2, 0, (w - cw) // 2 + cw, h)).resize((TW, TH), Image.LANCZOS)
art = ImageEnhance.Brightness(art).enhance(0.92)
pf = art.convert("RGBA")
ov = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
d = ImageDraw.Draw(ov)

# plunger lane strip and the area under the apron
d.rectangle([px((RW, 9))[0], px((RW, 9))[1], TW, TH], fill=(8, 10, 24, 225))
for i in range(14):
    y = 11 + i * 2
    cx = px((9.3, y))[0]
    cy = y * PPU
    d.polygon([(cx - 18, cy + 14), (cx, cy - 10), (cx + 18, cy + 14), (cx + 10, cy + 14), (cx, cy + 2), (cx - 10, cy + 14)],
              fill=(255, 190, 40, 200))
# darken closed-off areas so the walls read clearly
d.polygon([px(p) for p in [(-2.85, 17.3), (-2.85, 14.4), (C, 13.5), (mx(-2.85), 14.4), (mx(-2.85), 17.3)]],
          fill=(5, 20, 8, 170))
for m in (lambda x: x, mx):
    d.polygon([px((m(-2.85), 14.4)), px((m(-6.5), 15.6)), px((m(-6.5), 18.6)), px((m(-4.3), 18.4)),
               px((m(-4.2), 18.3)), px((m(-2.95), 17.55)), px((m(-2.85), 17.3))], fill=(10, 8, 30, 190))
    d.polygon([px((m(-7.0), 27.3)), px((m(-7.0), 31.5)), px((m(-4.7), 32.75))], fill=(250, 240, 220, 235))
    d.line([px((m(-7.0), 27.3)), px((m(-7.0), 31.5)), px((m(-4.7), 32.75)), px((m(-7.0), 27.3))],
           fill=(200, 30, 30, 255), width=6)
# scoop hole
sx, sy = px(SCOOP)
d.ellipse([sx - 42, sy - 42, sx + 42, sy + 42], fill=(0, 0, 0, 255), outline=(120, 255, 90, 255), width=5)
# bumper bases
for b in BUMPERS:
    bx, by = px(b)
    d.ellipse([bx - 74, by - 74, bx + 74, by + 74], fill=(10, 10, 30, 150), outline=(255, 210, 60, 230), width=5)

lab_font = font("Oswald-Bold", 30)
for ins in inserts:
    x, y = px(ins["p"])
    r = ins["r"] * PPU
    col = tuple(int(40 + 70 * c) for c in ins["col"])
    if ins.get("shape") == "arrow":
        pts = [(x, y - r * 1.25), (x + r, y + r * 0.55), (x + r * 0.42, y + r * 0.55), (x + r * 0.42, y + r * 1.25),
               (x - r * 0.42, y + r * 1.25), (x - r * 0.42, y + r * 0.55), (x - r, y + r * 0.55)]
        d.polygon(pts, fill=col + (235,), outline=(255, 255, 255, 255))
        d.line(pts + [pts[0]], fill=(255, 255, 255, 255), width=3)
    else:
        d.ellipse([x - r, y - r, x + r, y + r], fill=col + (235,), outline=(255, 255, 255, 255), width=3)
    lab = ins.get("label", "")
    if lab:
        size = int(r * (0.62 if "\n" in lab else (1.15 if len(lab) == 1 else 0.85)))
        f = font("Oswald-Bold", max(12, size))
        d.multiline_text((x, y), lab, font=f, fill=(255, 255, 255, 255), anchor="mm", align="center", spacing=0,
                         stroke_width=2, stroke_fill=(0, 0, 0, 255))

# printed captions
cap = font("Bungee", 34)


def caption(text, p, f=cap, fill=(255, 240, 120, 255)):
    d.text(px(p), text, font=f, fill=fill, anchor="mm", stroke_width=4, stroke_fill=(10, 10, 30, 255))


caption("ROCKET RAMP", (-5.4, 22.2), font("Bungee", 22))
caption("ROCKET RAMP", (mx(-5.4), 22.2), font("Bungee", 22))
caption("HIT THE SAUCER", (C, 23.0), font("Bungee", 24), (150, 255, 120, 255))
caption("DEFEND", (C, 28.55), font("Bungee", 30))
caption("ATOMIC REACTORS", (C, 7.15), font("Bungee", 22), (255, 200, 80, 255))

pf = Image.alpha_composite(pf, ov).convert("RGB")
pf.save(A("art", "playfield.jpg"), quality=90)

# backglass, cropped to the same portrait shape as the screen
bg = Image.open(raw_bg).convert("RGB")
w, h = bg.size
ch = int(w * 1024 / 600)
bg = bg.crop((0, h - ch, w, h)).resize((600, 1024), Image.LANCZOS)
bg.save(A("art", "backglass.jpg"), quality=90)
# wide strip for the back wall of the cabinet and the ball's reflections
strip = Image.open(raw_bg).convert("RGB").crop((0, 380, w, 380 + int(w * 0.42))).resize((1024, 430), Image.LANCZOS)
strip.save(A("art", "backwall.jpg"), quality=88)

# soft glow sprite for lit inserts, and a blob for ball shadows
g = np.zeros((128, 128, 4), np.uint8)
yy, xx = np.mgrid[0:128, 0:128]
rr = np.hypot(xx - 63.5, yy - 63.5) / 63.5
a = np.clip(1.15 - rr, 0, 1) ** 1.6
g[..., :3] = 255
g[..., 3] = (a * 255).astype(np.uint8)
Image.fromarray(g).save(A("art", "glow.png"))
s = np.zeros((64, 64, 4), np.uint8)
yy, xx = np.mgrid[0:64, 0:64]
rr = np.hypot(xx - 31.5, yy - 31.5) / 31.5
s[..., 3] = (np.clip(1 - rr, 0, 1) ** 1.2 * 170).astype(np.uint8)
Image.fromarray(s).save(A("art", "shadow.png"))
# dot-matrix mask laid over the score display
dm = np.zeros((4, 4, 4), np.uint8)
dm[..., 3] = 150
dm[1:3, 1:3, 3] = 0
dm[0, :, 3] = 190
dm[:, 0, 3] = 190
Image.fromarray(dm).save(A("art", "dots.png"))

# ================================================================ debug map
S = 20
dbg = Image.new("RGB", (20 * S, 40 * S), (20, 20, 30))
dd = ImageDraw.Draw(dbg)
colk = {"wall": (220, 220, 220), "rubber": (255, 80, 80), "gate": (80, 255, 255), "plunger": (120, 120, 120)}
for s_ in segs:
    k = s_["k"]
    c = colk.get(k, (255, 220, 60))
    dd.line([((s_["a"][0] + 10) * S, s_["a"][1] * S), ((s_["b"][0] + 10) * S, s_["b"][1] * S)], fill=c, width=2)
for c_ in circles:
    x, y, r = (c_["c"][0] + 10) * S, c_["c"][1] * S, c_["r"] * S
    dd.ellipse([x - r, y - r, x + r, y + r], outline=(255, 120, 255))
for s_ in sensors:
    x, y, r = (s_["p"][0] + 10) * S, s_["p"][1] * S, s_["r"] * S
    dd.ellipse([x - r, y - r, x + r, y + r], outline=(60, 200, 60))
for r_ in ramps:
    dd.line([((p[0] + 10) * S, p[1] * S) for p in r_["path"]], fill=(90, 140, 255), width=1)
for f_ in flippers:
    sgn = 1 if f_["side"] == "l" else -1
    for ang, c in ((f_["rest"], (255, 255, 0)), (f_["up"], (120, 120, 0))):
        a_ = math.radians(ang)
        tip = (f_["pivot"][0] + sgn * math.cos(a_) * f_["len"], f_["pivot"][1] + math.sin(a_) * f_["len"])
        dd.line([((f_["pivot"][0] + 10) * S, f_["pivot"][1] * S), ((tip[0] + 10) * S, tip[1] * S)], fill=c, width=5)
os.makedirs(os.path.join(ROOT, "tools", "out"), exist_ok=True)
dbg.save(os.path.join(ROOT, "tools", "out", "layout_debug.png"))

# ================================================================ sound effects
SR = 22050


def save(name, x):
    x = np.clip(x, -1, 1)
    n = len(x)
    fade = min(200, n // 4)
    x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(A("sfx", name + ".wav"), "wb") as wv:
        wv.setnchannels(1)
        wv.setsampwidth(2)
        wv.setframerate(SR)
        wv.writeframes((x * 32000).astype(np.int16).tobytes())


def t(n):
    return np.arange(int(SR * n)) / SR


def tone(f, n, decay=8.0, kind="sine"):
    tt = t(n)
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(f, tt.shape)) / SR
    w_ = np.sin(ph) if kind == "sine" else np.sign(np.sin(ph)) * 0.6
    return w_ * np.exp(-decay * tt)


rng = np.random.default_rng(7)


def noise(n, decay=20.0):
    tt = t(n)
    return rng.uniform(-1, 1, len(tt)) * np.exp(-decay * tt)


def lp(x, k):
    return np.convolve(x, np.ones(k) / k, mode="same")


save("flipper", lp(noise(0.07, 60), 4) * 0.9 + tone(110, 0.07, 50) * 0.6)
save("bumper", tone(np.linspace(260, 90, int(SR * 0.16)), 0.16, 14) * 0.8 + lp(noise(0.16, 40), 3) * 0.5)
save("sling", tone(np.linspace(520, 180, int(SR * 0.1)), 0.1, 22, "sq") * 0.6 + noise(0.1, 55) * 0.4)
save("target", tone(880, 0.25, 12) * 0.5 + tone(1320, 0.25, 14) * 0.35)
save("drop", tone(np.linspace(400, 140, int(SR * 0.18)), 0.18, 16, "sq") * 0.5 + lp(noise(0.18, 30), 5) * 0.6)
save("lane", tone(1175, 0.18, 14) * 0.45 + tone(1568, 0.18, 14) * 0.3)
save("spinner", tone(1900, 0.05, 50, "sq") * 0.3)
save("launch", lp(noise(0.3, 9), 6) * 0.7 + tone(np.linspace(90, 320, int(SR * 0.3)), 0.3, 5) * 0.5)
save("ramp", tone(np.linspace(300, 1500, int(SR * 0.5)), 0.5, 3, "sq") * 0.35)
save("drain", tone(np.linspace(420, 70, int(SR * 0.9)), 0.9, 2.5) * 0.6)
tt = t(1.0)
save("saucer_hit", lp(noise(1.0, 4), 10) * 0.9 + tone(np.linspace(900, 60, len(tt)), 1.0, 3, "sq") * 0.4)
tt = t(1.6)
save("explode", lp(noise(1.6, 2.5), 16) * 1.0 + tone(np.linspace(160, 30, len(tt)), 1.6, 2.0) * 0.7)
tt = t(1.4)
save("multiball", np.sin(2 * np.pi * np.cumsum(600 + 500 * np.sin(2 * np.pi * 5 * tt)) / SR) * 0.4 * np.exp(-0.6 * tt))
save("extra", np.concatenate([tone(f, 0.12, 6) * 0.5 for f in (523, 659, 784, 1047, 1319)]))
save("jackpot", np.concatenate([tone(f, 0.09, 5, "sq") * 0.45 for f in (784, 988, 1175, 1568, 1175, 1568, 1976)]))
save("start", np.concatenate([tone(f, 0.1, 6, "sq") * 0.4 for f in (392, 523, 659, 784)]))
tt = t(0.9)
save("tilt", np.sign(np.sin(2 * np.pi * 70 * tt)) * 0.5 * np.exp(-2 * tt))
save("bonus", tone(1046, 0.08, 20, "sq") * 0.4)
print("done")
