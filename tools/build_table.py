#!/usr/bin/env python3
"""Builds every table: its definition (table.json), playfield texture and art crops.

Physics, 3D meshes and the printed inserts are all driven by table.json, so the
art always lines up with what the ball hits.

Units are inches. x runs left->right (-10..10), y runs from the top of the
table (0) to the player (40). Gravity pulls toward +y.

Usage:  python3 tools/build_table.py            (all tables)
        python3 tools/build_table.py backrooms  (one table)
"""
import json, math, os, sys, wave
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = lambda *p: os.path.join(ROOT, "assets", *p)

C = -0.7            # centre line of the playfield (the plunger lane eats the right edge)
LW, RW = -10.0, 8.6  # playfield side walls
TW, TH = 1024, 2048
PPU = TW / 20.0


def mx(x):
    """Mirror an x position around the playfield centre line."""
    return 2 * C - x


def px(p):
    return ((p[0] + 10) * PPU, p[1] * PPU)


def font(name, size):
    return ImageFont.truetype(A("fonts", name + ".ttf"), size)


class Table:
    def __init__(self, tid):
        self.id = tid
        self.segs, self.circles, self.inserts, self.sensors = [], [], [], []
        self.ramps, self.bumpers, self.lane_x = [], [], []
        self.dark, self.holes, self.captions = [], [], []
        self.underlays = []          # painted shapes that go under the inserts: (points, fill, outline, width)
        self.decals = []             # functions (draw, overlay image) that paint extra art under the inserts
        self.more_flippers = []      # upper flippers, on top of the usual pair
        self.extra = {}

    # ---- geometry primitives
    def seg(self, a, b, k="wall", h=1.0, e=0.45, one=0, vis=1):
        self.segs.append({"a": [round(a[0], 3), round(a[1], 3)], "b": [round(b[0], 3), round(b[1], 3)],
                          "k": k, "h": h, "e": e, "one": one, "vis": vis})

    def poly(self, pts, **kw):
        for p, q in zip(pts[:-1], pts[1:]):
            self.seg(p, q, **kw)

    def post(self, c, r=0.25, k="post", e=0.7):
        self.circles.append({"c": [round(c[0], 3), round(c[1], 3)], "r": r, "k": k, "e": e})

    def insert(self, iid, p, r, col, label="", shape="circle"):
        self.inserts.append({"id": iid, "p": [p[0], p[1]], "r": r, "col": list(col), "label": label, "shape": shape})

    def sensor(self, sid, p, r):
        self.sensors.append({"id": sid, "p": [p[0], p[1]], "r": r})

    # ---- parts every table shares
    def shell(self):
        self.seg((LW, 40), (LW, 10))
        arc = [(10 * math.cos(math.radians(t)), 10 - 10 * math.sin(math.radians(t))) for t in np.linspace(180, 0, 29)]
        self.poly(arc)
        self.seg((10, 10), (10, 40))
        self.seg((RW, 40), (RW, 9.0))                       # plunger lane wall
        self.post((RW, 9.0), 0.15)
        self.seg((RW, 38.2), (10, 38.2), k="plunger", e=0.15, vis=0)
        # One-way gates. A gate only collides with balls on the side its normal points to.
        self.seg((10, 7.6), (RW, 9.0), k="gate", one=1, e=0.3, h=0.5)       # lane exit: no way back in
        self.seg((-4.7, 3.1), (-4.2, 0.75), k="gate", one=1, e=0.25, h=0.5)  # stops a launched ball over the lanes

    def guides(self):
        lg = [(-8.3, 17.5), (-8.3, 10.0), (-8.1, 8.0), (-7.4, 6.0), (-6.3, 4.5), (-5.2, 3.5), (-4.7, 3.1)]
        rg = [(7.0, 17.5), (7.0, 10.0), (6.8, 8.0), (6.2, 6.2), (5.2, 4.6), (4.0, 3.5), (3.3, 3.1)]
        for g in (lg, rg):
            self.poly(g)
            self.post(g[0], 0.22)
            self.post(g[-1], 0.22)

    def top_lanes(self, labels, col=(0.3, 1.0, 0.3)):
        edges = [-4.7, -2.05, 0.65, 3.3]
        for x in edges[1:-1]:
            self.seg((x, 3.4), (x, 5.2), h=0.7)
            self.post((x, 3.4), 0.2)
            self.post((x, 5.2), 0.2)
        for i in range(3):
            lx = (edges[i] + edges[i + 1]) / 2
            self.lane_x.append(lx)
            self.sensor("lane%d" % i, (lx, 4.3), 0.7)
            self.insert("lane%d" % i, (lx, 6.15), 0.5, col, labels[i])

    def pop_bumpers(self, pts):
        self.bumpers = [list(p) for p in pts]
        for i, b in enumerate(pts):
            self.circles.append({"c": list(b), "r": 1.1, "k": "bumper%d" % i, "e": 0.9})

    def ramp_lane(self, m, s, path=None, col=(1.0, 0.25, 0.2)):
        """Entry lane of a ramp plus its wireform path back to the inlane."""
        self.seg((m(-6.5), 15.6), (m(-6.5), 18.6))
        self.seg((m(-4.3), 14.9), (m(-4.3), 18.4))
        self.post((m(-6.5), 18.6), 0.2)
        self.post((m(-4.3), 18.45), 0.2)
        pts = [(-5.4, 17.8, 0.0), (-5.4, 15.4, 1.5), (-5.9, 12.8, 2.6), (-7.4, 11.1, 3.0), (-9.0, 11.9, 3.0),
               (-9.3, 15.0, 2.9), (-9.3, 22.0, 2.4), (-8.9, 26.0, 1.6), (-7.75, 28.2, 0.6), (-7.75, 29.3, 0.0)]
        x0, x1 = sorted((m(-6.5), m(-4.3)))
        self.ramps.append({"id": s, "zone": [x0, 15.6, x1, 18.0],
                           "path": [list(q) for q in path] if path else [[m(x), y, h] for x, y, h in pts]})
        self.insert("ramp_" + s, (m(-5.4), 20.4), 0.75, col, shape="arrow")

    def lower_side(self, m, s):
        """Orbit lamp, exit deflector, slingshot and the in/out lanes for one side."""
        self.insert("orbit_" + s, (m(-9.15), 19.4), 0.6, (0.3, 0.6, 1.0), shape="arrow")
        self.sensor("orbit_" + s, (m(-9.15), 12.0), 0.8)
        self.seg((m(LW), 22.0), (m(-8.75), 24.2), k="rubber", e=0.5, h=0.7)
        self.post((m(-8.75), 24.2), 0.2)
        T, BL, BR = (m(-7.0), 27.3), (m(-7.0), 31.5), (m(-4.7), 32.75)
        self.seg(T, BL, h=0.8)
        self.seg(BL, BR, h=0.8)
        self.seg(BR, T, k="sling_" + s, e=0.6, h=0.8)
        for p in (T, BL, BR):
            self.post(p, 0.25)
        self.dark.append(([T, BL, BR], (12, 10, 26, 235)))
        self.seg((m(-8.5), 28.6), (m(-8.5), 32.51), h=0.7)
        self.post((m(-8.5), 28.6), 0.25)
        self.seg((m(-8.5), 32.51), (m(-4.26), 34.80), h=0.7)
        self.sensor("inlane_" + s, (m(-7.75), 30.2), 0.55)
        self.sensor("outlane_" + s, (m(-9.25), 31.0), 0.55)
        self.insert("inlane_" + s, (m(-7.75), 30.2), 0.42, (1.0, 1.0, 1.0))
        self.insert("outlane_" + s, (m(-9.25), 31.0), 0.42, (1.0, 0.2, 0.2))

    def lower_playfield(self, letters, letter_col=(1.0, 0.55, 0.1), extra_pos=None):
        for m, s in ((lambda x: x, "l"), (mx, "r")):
            self.lower_side(m, s)
        self.sensor("spinner", (-9.15, 14.6), 0.7)
        for i, ch in enumerate(letters):
            x = C + (i - 2) * 1.7
            y = 30.3 - 0.35 * (2 - abs(i - 2))
            self.insert("earth%d" % i, (x, y), 0.68, letter_col, ch)
        for i in range(4):
            self.insert("bx%d" % (i + 2), (C + (i - 1.5) * 1.5, 27.0), 0.45, (1.0, 1.0, 1.0), "%dX" % (i + 2))
        self.insert("extra", extra_pos or (C, 24.4), 0.8 if extra_pos is None else 0.62, (1.0, 0.3, 0.8), "EXTRA\nBALL")
        self.insert("again", (C, 33.6), 0.7, (1.0, 0.85, 0.2), "SHOOT\nAGAIN")

    def data(self):
        flippers = [
            {"side": "l", "pivot": [C - 3.55, 35.2], "len": 3.0, "rest": 30.0, "up": -28.0, "r0": 0.42, "r1": 0.28},
            {"side": "r", "pivot": [C + 3.55, 35.2], "len": 3.0, "rest": 30.0, "up": -28.0, "r0": 0.42, "r1": 0.28},
        ]
        flippers += self.more_flippers
        d = {
            "id": self.id, "center": C, "walls": [LW, RW], "ball_r": 0.53, "gravity": 44.0,
            "plunger": [9.3, 37.6], "drain_y": 39.3, "bumpers": self.bumpers, "lane_x": self.lane_x,
            "segs": self.segs, "circles": self.circles, "flippers": flippers,
            "inserts": self.inserts, "sensors": self.sensors, "ramps": self.ramps,
        }
        d.update(self.extra)
        return d


# ====================================================================== tables
def saucer_panic():
    t = Table("saucer")
    t.shell()
    t.guides()
    t.top_lanes("RAY")
    t.pop_bumpers([(-3.0, 9.0), (1.6, 9.0), (-0.7, 11.7)])
    scoop = (C, 15.5)
    t.poly([(-2.85, 17.3), (-2.85, 14.4), (C, 13.5), (mx(-2.85), 14.4), (mx(-2.85), 17.3)])
    t.post((C, 13.5), 0.2)
    dw = (mx(-2.85) - -2.85) / 3
    for i in range(3):
        t.seg((-2.85 + dw * i, 17.3), (-2.85 + dw * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
    t.post((-2.85, 17.3), 0.15)
    t.post((mx(-2.85), 17.3), 0.15)
    t.sensor("scoop", scoop, 0.6)
    t.dark.append(([(-2.85, 17.3), (-2.85, 14.4), (C, 13.5), (mx(-2.85), 14.4), (mx(-2.85), 17.3)], (5, 20, 8, 170)))
    t.holes.append((scoop, (120, 255, 90)))
    for m, s in ((lambda x: x, "l"), (mx, "r")):
        t.seg((m(-2.85), 14.4), (m(-6.5), 15.6))                    # sloped roof sheds balls outward
        t.ramp_lane(m, s)
        t.seg((m(-4.2), 18.3), (m(-2.95), 17.55), k="stand_" + s, h=0.9, e=0.6)
        t.insert("stand_" + s, (m(-3.55), 19.5), 0.5, (1.0, 0.9, 0.2), "2X")
        t.dark.append(([(m(-2.85), 14.4), (m(-6.5), 15.6), (m(-6.5), 18.6), (m(-4.3), 18.4), (m(-4.2), 18.3),
                        (m(-2.95), 17.55), (m(-2.85), 17.3)], (10, 8, 30, 190)))
    t.lower_playfield("EARTH")
    for i in range(3):
        t.insert("hit%d" % i, (C + (i - 1) * 1.25, 21.9), 0.45, (1.0, 0.15, 0.15), str(i + 1))
    t.insert("saucer", (C, 19.9), 0.95, (0.4, 1.0, 0.3), shape="arrow")
    t.captions = [
        ("ROCKET RAMP", (-5.4, 22.2), 22, (255, 240, 120)), ("ROCKET RAMP", (mx(-5.4), 22.2), 22, (255, 240, 120)),
        ("HIT THE SAUCER", (C, 23.0), 24, (150, 255, 120)), ("DEFEND", (C, 28.55), 30, (255, 240, 120)),
        ("ATOMIC REACTORS", (C, 7.15), 22, (255, 200, 80)),
    ]
    art = "res://assets/art/"
    t.extra = {
        "title": ["SAUCER", "PANIC!"], "name": "SAUCER PANIC",
        "scoop": list(scoop), "scoop_eject": [C, 18.6],
        "theme": {
            "playfield": art + "playfield.jpg", "backglass": art + "backglass.jpg", "backwall": art + "backwall.jpg",
            "env": art + "env.jpg", "sling": art + "sling.jpg", "corner": art + "corner.jpg", "apron": art + "apron.jpg",
            "bumper_model": "res://assets/models/bumper.glb", "toy": "saucer",
            "music": "res://assets/music/theme.mp3", "audio_dir": "",
            "title_color": [1.0, 0.88, 0.2], "title_outline": [0.75, 0.08, 0.05],
            "rubber": [0.9, 0.08, 0.07], "trim": [1.0, 0.82, 0.35], "apron_color": [0.5, 0.03, 0.05],
            "bumper_glow": [1.0, 0.5, 0.1], "beam": [0.25, 1.0, 0.2],
        },
        "text": {}, "features": {}, "sfx": {}, "voice": {},
    }
    out = {"json": A("table.json"), "dir": A("art"), "raw_dir": A("art", "raw"),
           "lane_strip": (8, 10, 24, 225), "chevron": (255, 190, 40, 200)}
    return t, out


def backrooms():
    t = Table("backrooms")
    t.shell()
    t.guides()
    t.top_lanes("RUN", col=(1.0, 0.95, 0.5))
    t.pop_bumpers([(-3.4, 9.0), (0.6, 8.2), (-1.0, 11.9)])
    ident = lambda x: x
    # left: vent ramp with a light-switch target on the block beside it
    t.seg((-2.9, 14.3), (-6.5, 15.6))
    t.ramp_lane(ident, "l")
    t.seg((-2.9, 14.3), (-2.9, 17.5))
    t.post((-2.9, 14.3), 0.18)
    t.seg((-4.2, 18.3), (-2.95, 17.55), k="stand_l", h=0.9, e=0.6)
    t.insert("stand_l", (-3.55, 19.5), 0.5, (1.0, 0.95, 0.6), "OFF")
    t.dark.append(([(-2.9, 14.3), (-6.5, 15.6), (-6.5, 18.6), (-4.3, 18.4), (-4.2, 18.3), (-2.95, 17.55), (-2.9, 17.5)],
                   (20, 16, 4, 200)))
    # centre: the noclip hole, sheltered from above, between two pillars
    noclip = (-0.45, 15.7)
    t.poly([(-1.25, 14.2), (-0.45, 13.7), (0.35, 14.2)], h=0.8)
    t.post((-0.45, 13.7), 0.18)        # only the peak has a post: one at the foot of either slope gave a ball somewhere to perch
    t.sensor("noclip", noclip, 0.5)
    t.holes.append((noclip, (255, 240, 150)))
    t.insert("noclip", (-0.45, 18.5), 0.7, (0.6, 0.9, 1.0), shape="arrow")
    # right: the exit, behind three doors
    exit_c = (4.2, 15.6)
    x0, x1 = 2.05, 6.35
    roof_y = lambda x: 14.6 - (x - x0) * (1.4 / (7.0 - x0))
    t.seg((x0, 14.6), (7.0, 13.2))
    t.seg((x0, 14.6), (x0, 17.3))
    t.seg((x1, roof_y(x1)), (x1, 17.3))
    t.seg((x1, 17.3), (7.0, 17.5))
    dw = (x1 - x0) / 3
    for i in range(3):
        t.seg((x0 + dw * i, 17.3), (x0 + dw * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
    t.post((x0, 17.3), 0.15)
    t.post((x1, 17.3), 0.15)
    t.post((x0, 14.8), 0.18)        # just under the roof's low corner, so a ball rolling off the roof has nothing to perch against
    t.sensor("scoop", exit_c, 0.6)
    t.holes.append((exit_c, (255, 70, 60)))
    t.seg((x0 - 0.16, 14.9), (x0 - 0.16, 17.0), k="stand_r", h=0.9, e=0.6)
    t.insert("stand_r", (1.0, 18.3), 0.5, (1.0, 0.95, 0.6), "OFF")
    t.dark.append(([(x0, 14.6), (7.0, 13.2), (7.0, 17.5), (x1, 17.3), (x0, 17.3)], (25, 4, 4, 190)))
    t.insert("saucer", (4.2, 19.9), 0.95, (1.0, 0.25, 0.2), shape="arrow")
    for i in range(3):
        t.insert("hit%d" % i, (4.2 + (i - 1) * 1.25, 21.9), 0.45, (1.0, 0.15, 0.15), str(i + 1))
    t.lower_playfield("ALONE", letter_col=(1.0, 0.9, 0.45))
    t.captions = [
        ("VENT", (-5.4, 22.2), 24, (255, 245, 190)), ("NOCLIP", (-0.45, 20.2), 24, (170, 230, 255)),
        ("EXIT", (4.2, 23.1), 28, (255, 90, 80)), ("YOU ARE", (C, 28.55), 28, (255, 245, 190)),
        ("FAULTY LIGHTS", (-1.2, 6.95), 22, (255, 245, 190)),
    ]
    base = "res://assets/tables/backrooms/"
    t.extra = {
        "title": ["THE", "BACKROOMS"], "name": "THE BACKROOMS",
        "scoop": list(exit_c), "scoop_eject": [4.2, 18.6],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "exit",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.95, 0.6], "title_outline": [0.12, 0.1, 0.02],
            "rubber": [0.92, 0.88, 0.7], "trim": [0.85, 0.75, 0.3], "apron_color": [0.42, 0.36, 0.1],
            "bumper_glow": [1.0, 0.95, 0.6], "beam": [1.0, 0.15, 0.1], "flicker": True,
        },
        "text": {
            "intro": ["THE BACKROOMS", "FIND THE EXIT"], "shield_down": ["DOORS UNLOCKED", "FIND THE EXIT"],
            "hit": "EXIT FOUND", "destroyed": "IT FOUND YOU", "multiball": ["MULTIBALL", "RUN"],
            "wave": "LEVEL %d", "ramp": "VENT CRAWL", "letters_done": ["EXTRA BALL", "YOU ARE NOT ALONE"],
            "letters_again": "NOT ALONE", "x2": ["LIGHTS OUT", "2X SCORING"],
            "noclip": ["NOCLIPPED", "10,000"], "mover": "IT SAW YOU",
        },
        "features": {
            "lights_out": True,
            "noclip": {"exit": [-0.7, 2.3], "vel": [2.0, 6.0]},
            "mover": {"r": 0.8, "speed": 2.6, "path": [[-4.4, 23.4], [2.8, 22.6], [0.6, 25.6], [-3.2, 26.0]]},
        },
        "sfx": {"bumper": "zap", "drop": "door", "saucer_hit": "elevator", "ramp": "footsteps", "target": "switch"},
        "voice": {"start": "v_welcome", "noclip": "v_noclip", "x2": "v_lights", "mover": "v_sees", "hit": "v_exit",
                  "multiball": "v_multiball", "extra": "v_extra", "gameover": "v_gameover", "jackpot": "v_jackpot",
                  "tilt": "v_tilt", "saved": "v_saved"},
    }
    d = A("tables", "backrooms")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (14, 12, 4, 225), "chevron": (255, 235, 150, 200)}
    return t, out


def oklahoma():
    """OKLAHOMA! Tornado Alley. Three bays between the ramps (oil, twister, whale), bison bumpers
    upper left, the Bedlam stadium targets upper right, the state map in the open centre."""
    t = Table("oklahoma")
    t.shell()
    t.guides()
    # two top lanes, split by the scissortail's tail
    t.seg((C, 3.2), (C, 5.5), h=0.7)
    t.post((C, 3.2), 0.2)
    t.post((C, 5.5), 0.2)
    for i, lx in enumerate((-2.7, 1.3)):
        t.lane_x.append(lx)
        t.sensor("lane%d" % i, (lx, 3.9), 1.2)
        t.insert("lane%d" % i, (lx, 6.1), 0.48, (0.3, 1.0, 0.35), "2X")
    t.pop_bumpers([(3.2, 8.8), (0.5, 8.1), (1.9, 11.2)])       # the bison range, upper right
    # Bedlam: three standup targets on a sloping wall, upper left, in the upper flipper's line of fire
    sa, sb = (-4.3, 11.0), (-7.0, 9.4)
    for i, key in enumerate("abc"):
        p = [(sa[0] + (sb[0] - sa[0]) * f, sa[1] + (sb[1] - sa[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
        t.seg(p[0], p[1], k="stand_" + key, h=0.9, e=0.6)
        t.insert("yard%d" % i, ((p[0][0] + p[1][0]) / 2 + 0.5, (p[0][1] + p[1][1]) / 2 - 0.9), 0.36, (1.0, 0.85, 0.2))
    t.post(sa, 0.2)
    t.post(sb, 0.2)
    t.insert("td", (-2.2, 9.6), 0.55, (1.0, 0.3, 0.15), "TD")
    # One long roof sheds every ball from the upper playfield to the left, down the alley
    # and onto the upper flipper (the mirror image of The Last Resort's arrangement).
    roof = lambda x: 13.9 + (5.1 - x) * 0.18
    t.seg((7.0, 13.6), (5.1, 13.9))
    t.seg((5.1, 13.9), (-4.3, roof(-4.3)))
    t.seg((5.1, 13.9), (5.1, 15.6))
    t.post((-4.3, roof(-4.3) + 0.24), 0.2)       # sits below the roof line so it cannot cradle a ball
    t.ramp_lane(mx, "r")                                      # Land Run
    x_oil, x_tor, x_wh = -3.1, C, 1.7
    for x in (-1.9, 0.5):
        t.seg((x, roof(x)), (x, 17.3))
        t.post((x, 17.3), 0.18)
    t.seg((-4.3, roof(-4.3)), (-4.3, 17.3))
    t.post((-4.3, 17.3), 0.2)
    for i in range(3):                                       # O-I-L drop targets across the oil bay
        t.seg((-4.3 + 0.8 * i, 17.3), (-4.3 + 0.8 * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
    t.sensor("oilhole", (x_oil, 16.25), 0.5)
    t.sensor("tornado", (x_tor, 15.9), 0.6)
    t.sensor("whale", (x_wh, 15.7), 0.6)
    t.holes += [((x_oil, 16.25), (255, 200, 40)), ((x_tor, 15.9), (140, 255, 90)), ((x_wh, 15.7), (90, 200, 255))]
    t.dark.append(([(-4.3, roof(-4.3)), (-1.9, roof(-1.9)), (-1.9, 17.3), (-4.3, 17.3)], (16, 12, 4, 215)))
    t.dark.append(([(-1.9, roof(-1.9)), (0.5, roof(0.5)), (0.5, 17.3), (-1.9, 17.3)], (30, 10, 50, 205)))
    t.dark.append(([(0.5, roof(0.5)), (2.9, roof(2.9)), (2.9, 17.3), (0.5, 17.3)], (6, 40, 70, 205)))
    t.dark.append(([(2.9, roof(2.9)), (5.1, 13.9), (5.1, 18.6), (2.9, 18.4)], (60, 14, 10, 150)))
    # Captive ball on the far right: the storm cellar. Hitting it arms the Lucky Horseshoe kickback.
    t.seg((5.1, 15.9), (7.0, 15.9), k="stand_cap", h=0.9, e=0.7)
    t.dark.append(([(7.0, 13.6), (5.1, 13.9), (5.1, 15.9), (7.0, 15.9)], (30, 20, 10, 220)))
    t.insert("cap", (6.05, 18.8), 0.5, (1.0, 0.8, 0.2), "KICK")
    # Upper flipper at the foot of the left alley. It shoots the stadium and the Route 66 ramp.
    t.more_flippers.append({"side": "l", "pivot": [-7.9, 17.7], "len": 2.5, "rest": 30.0, "up": -28.0, "r0": 0.4, "r1": 0.27})
    t.post((-7.9, 17.7), 0.2)
    side = [(1.1, 12.2, 0.0), (0.2, 10.6, 1.4), (0.2, 8.4, 2.6), (2.4, 6.7, 3.0), (5.8, 7.2, 3.0), (7.9, 10.5, 3.0),
            (7.9, 15.0, 2.9), (7.9, 22.0, 2.4), (7.5, 26.0, 1.6), (6.35, 28.2, 0.6), (6.35, 29.3, 0.0)]
    t.ramps.append({"id": "l", "zone": [mx(2.3), 11.2, mx(-0.1), 13.0], "dir": [0.55, -0.83],
                    "path": [[mx(q[0]), q[1], q[2]] for q in side]})
    t.insert("ramp_l", (mx(1.1), 13.7), 0.5, (1.0, 0.3, 0.25), "66")
    t.insert("oil", (x_oil, 19.1), 0.7, (1.0, 0.8, 0.15), shape="arrow")
    t.insert("tornado", (x_tor, 19.1), 0.8, (0.45, 1.0, 0.3), shape="arrow")
    t.insert("whale", (x_wh, 19.1), 0.7, (0.3, 0.75, 1.0), shape="arrow")
    t.insert("alley", (-5.7, 20.6), 0.6, (1.0, 0.85, 0.3), shape="arrow")
    for i in range(2):                                       # balls the whale is holding
        t.insert("lock%d" % i, (x_wh - 0.5 + i, 20.4 - 0.0), 0.3, (0.3, 0.75, 1.0))
    ef_cols = [(0.4, 1.0, 0.4), (0.7, 1.0, 0.3), (1.0, 0.9, 0.2), (1.0, 0.55, 0.15), (1.0, 0.25, 0.3), (0.8, 0.3, 1.0)]
    for i in range(6):
        t.insert("ef%d" % i, (C + (i - 2.5) * 0.95, 21.25), 0.34, ef_cols[i], "EF%d" % i)
    for i in range(6):                                       # Route 66 stops down the left side
        t.insert("road%d" % i, (-6.9, 21.4 + i * 0.85), 0.34, (1.0, 0.3, 0.25))
    for i in range(5):                                       # Land Run claim stakes down the right
        t.insert("claim%d" % i, (mx(-7.45), 19.3 + i * 0.95), 0.36, (1.0, 0.6, 0.15))
    # the state map: outline from the real border, cities nudged apart so the lamps do not overlap
    border = [(-103.0, 37.0), (-94.62, 37.0), (-94.62, 36.5), (-94.43, 35.4), (-94.43, 33.64), (-95.2, 33.95),
              (-96.0, 33.85), (-96.6, 33.85), (-97.2, 33.75), (-97.7, 33.95), (-98.4, 34.1), (-99.2, 34.3),
              (-99.7, 34.4), (-100.0, 34.56), (-100.0, 36.5), (-103.0, 36.5)]
    kx, ky = 8.2 / 8.57, (8.2 / 8.57) / math.cos(math.radians(35.5))
    geo = lambda lon, lat: (C + (lon + 98.7) * kx, 24.45 - (lat - 35.3) * ky)
    t.underlays.append(([geo(*q) for q in border], (38, 170, 165, 215), (255, 244, 214, 255), 7))
    cities = [("tulsa", -96.1, 36.0), ("okc", -97.75, 35.5), ("catoosa", -95.2, 36.45), ("arcadia", -97.05, 35.95),
              ("wichita", -98.9, 34.75), ("stillwater", -97.0, 36.6), ("norman", -97.45, 34.85), ("panhandle", -101.5, 36.75)]
    for cid, lon, lat in cities:
        t.insert("map_" + cid, geo(lon, lat), 0.34, (1.0, 0.95, 0.5))
    t.lower_playfield("STORM", letter_col=(0.75, 0.45, 1.0), extra_pos=(C, 32.0))
    t.captions = [
        ("ROUTE 66", (mx(1.1), 14.6), 16, (255, 235, 200)), ("LAND RUN", (mx(-5.6), 21.55), 20, (255, 235, 200)),
        ("OIL", (x_oil, 18.05), 20, (255, 215, 80)), ("TWISTER", (x_tor, 18.05), 20, (190, 255, 150)),
        ("WHALE", (x_wh, 18.05), 20, (150, 220, 255)), ("BISON RANGE", (4.6, 12.9), 16, (255, 235, 200)),
        ("BEDLAM", (-6.4, 11.6), 17, (255, 235, 200)), ("STORM CELLAR", (6.05, 17.0), 13, (255, 235, 200)),
        ("ALLEY", (-6.3, 15.4), 15, (255, 235, 200)),
    ]
    base = "res://assets/tables/oklahoma/"
    t.extra = {
        "title": ["OKLAHOMA!", "TORNADO ALLEY"], "name": "OKLAHOMA!",
        "scoop": [x_tor, 15.9], "scoop_eject": [x_tor, 17.9],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "oklahoma",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.93, 0.72], "title_outline": [0.6, 0.08, 0.06],
            "rubber": [0.85, 0.12, 0.1], "trim": [0.95, 0.8, 0.45], "apron_color": [0.55, 0.08, 0.06],
            "bumper_glow": [1.0, 0.75, 0.3], "beam": [1.0, 0.8, 0.15],
        },
        "text": {"intro": ["OKLAHOMA!", "WELCOME TO TORNADO ALLEY"], "letters_done": ["EXTRA BALL", "STORM SPOTTED"],
                 "letters_again": "STORM SPOTTED", "multiball": ["MULTIBALL", "ALL SHOTS SCORE JACKPOTS"]},
        "features": {"rules": "oklahoma"},
        "ok": {"oil": [x_oil, 16.25], "tornado": [x_tor, 15.9], "whale": [x_wh, 15.7], "blowhole": [-1.5, 6.9],
               "derrick": [-2.9, 14.6], "stadium": [-6.6, 9.9], "roof_peak": [C, 13.2],
               "truck": [4.6, roof(4.6), 1.2, roof(1.2)], "captive": [6.05, 16.6]},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_gameover", "saved": "v_saved", "multiball": "v_multiball",
                  "dirt": "v_dirt", "oil": "v_oil", "cow": "v_cow", "whale": "v_whale", "route": "v_route",
                  "touchdown": "v_touchdown", "cloud": "v_cloud", "chasers": "v_chasers", "barn": "v_barn",
                  "breezy": "v_breezy", "blowover": "v_blowover", "underground": "v_underground",
                  "cowfine": "v_cowfine", "stampede": "v_stampede"},
    }
    d = A("tables", "oklahoma")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (70, 12, 10, 225), "chevron": (255, 225, 150, 210)}
    return t, out


def lastresort():
    """THE LAST RESORT. A haunted hotel on the same skeleton as Oklahoma: three bays between the
    ramps (luggage, elevator, reception bell), laboratory jars upper left, the lounge's piano
    keys upper right, and the hotel clock in the open centre."""
    t = Table("lastresort")
    t.shell()
    t.guides()
    t.seg((C, 3.2), (C, 5.5), h=0.7)
    t.post((C, 3.2), 0.2)
    t.post((C, 5.5), 0.2)
    for i, lx in enumerate((-2.7, 1.3)):
        t.lane_x.append(lx)
        t.sensor("lane%d" % i, (lx, 3.9), 1.2)
        t.insert("lane%d" % i, (lx, 6.1), 0.48, (1.0, 0.3, 0.25), "VAC")
    t.pop_bumpers([(-4.6, 8.8), (-1.9, 8.1), (-3.3, 11.2)])
    # Phantom Lounge: three piano keys on a sloping wall, upper right, in the upper flipper's line of fire
    sa, sb = (2.9, 11.0), (5.6, 9.4)
    for i, key in enumerate("abc"):
        p = [(sa[0] + (sb[0] - sa[0]) * f, sa[1] + (sb[1] - sa[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
        t.seg(p[0], p[1], k="stand_" + key, h=0.9, e=0.6)
        t.insert("note%d" % i, ((p[0][0] + p[1][0]) / 2 - 0.5, (p[0][1] + p[1][1]) / 2 - 0.9), 0.38, (0.5, 1.0, 0.6))
    t.post(sa, 0.2)
    t.post(sb, 0.2)
    # One long roof over the left side sheds every ball from the upper playfield to the right,
    # down the alley and onto the upper flipper.
    roof = lambda x: 13.9 + (x + 6.5) * 0.18
    t.seg((-8.3, 13.6), (-6.5, 13.9))
    t.seg((-6.5, 13.9), (2.9, roof(2.9)))
    t.seg((-6.5, 13.9), (-6.5, 15.6))
    t.post((2.9, roof(2.9) + 0.24), 0.2)         # sits below the roof line so it cannot cradle a ball
    ident = lambda x: x
    t.ramp_lane(ident, "l")                                   # Room Service
    x_bag, x_el, x_bell = -3.1, C, 1.7
    for x in (-1.9, 0.5):
        t.seg((x, roof(x)), (x, 17.3))
        t.post((x, 17.3), 0.18)
    t.seg((2.9, roof(2.9)), (2.9, 17.3))                     # the reception desk block
    t.post((2.9, 17.3), 0.2)
    for i in range(3):                                       # B-A-G drop targets across the luggage bay
        t.seg((-4.3 + 0.8 * i, 17.3), (-4.3 + 0.8 * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
    t.sensor("bag", (x_bag, 15.9), 0.55)
    t.sensor("elevator", (x_el, 15.9), 0.6)
    t.seg((0.5, 17.3), (2.9, 17.3), k="stand_bell", h=0.9, e=0.75)     # the reception bell: a bash target
    t.holes += [((x_bag, 15.9), (255, 200, 40)), ((x_el, 15.9), (170, 110, 255))]
    t.dark.append(([(-4.3, roof(-4.3)), (-1.9, roof(-1.9)), (-1.9, 17.3), (-4.3, 17.3)], (40, 20, 8, 215)))
    t.dark.append(([(-1.9, roof(-1.9)), (0.5, roof(0.5)), (0.5, 17.3), (-1.9, 17.3)], (24, 8, 44, 215)))
    t.dark.append(([(0.5, roof(0.5)), (2.9, roof(2.9)), (2.9, 17.3), (0.5, 17.3)], (60, 44, 10, 235)))
    t.dark.append(([(-4.3, roof(-4.3)), (-6.5, 13.9), (-6.5, 18.6), (-4.3, 18.4)], (70, 10, 20, 150)))
    # Captive ball: a dead-end lane on the far left. Hitting it lights the kickback.
    t.seg((-8.3, 15.9), (-6.5, 15.9), k="stand_cap", h=0.9, e=0.7)
    t.dark.append(([(-8.3, 13.6), (-6.5, 13.9), (-6.5, 15.9), (-8.3, 15.9)], (20, 30, 20, 220)))
    t.insert("cap", (-7.4, 19.0), 0.5, (0.4, 1.0, 0.5), "KICK")
    # Upper flipper at the foot of the alley. It shoots the piano keys and the Housekeeping ramp.
    t.more_flippers.append({"side": "r", "pivot": [6.5, 17.7], "len": 2.5, "rest": 30.0, "up": -28.0, "r0": 0.4, "r1": 0.27})
    t.post((6.5, 17.7), 0.2)
    side = [(1.1, 12.2, 0.0), (0.2, 10.6, 1.4), (0.2, 8.4, 2.6), (2.4, 6.7, 3.0), (5.8, 7.2, 3.0), (7.9, 10.5, 3.0),
            (7.9, 15.0, 2.9), (7.9, 22.0, 2.4), (7.5, 26.0, 1.6), (6.35, 28.2, 0.6), (6.35, 29.3, 0.0)]
    t.ramps.append({"id": "r", "zone": [-0.1, 11.2, 2.3, 13.0], "dir": [-0.55, -0.83], "path": [list(q) for q in side]})
    t.insert("ramp_r", (1.1, 13.7), 0.5, (0.7, 0.4, 1.0), "RAMP")
    t.insert("bag", (x_bag, 19.1), 0.7, (1.0, 0.75, 0.2), shape="arrow")
    t.insert("elevator", (x_el, 19.1), 0.8, (0.7, 0.45, 1.0), shape="arrow")
    t.insert("bell", (x_bell, 19.1), 0.7, (1.0, 0.85, 0.25), shape="arrow")
    t.insert("alley", (4.3, 20.6), 0.6, (0.5, 1.0, 0.6), shape="arrow")
    for i in range(2):                                       # balls in luggage storage
        t.insert("lock%d" % i, (x_bag - 0.5 + i, 20.4), 0.32, (1.0, 0.75, 0.2))
    for i in range(5):                                       # room service doors down the left
        t.insert("door%d" % i, (-5.4, 21.5 + i * 0.85), 0.34, (1.0, 0.3, 0.25), str(201 + i)[-1])
    for i in range(4):                                       # housekeeping messes down the right
        t.insert("mess%d" % i, (mx(-7.45), 21.6 + i * 0.85), 0.34, (0.7, 0.4, 1.0))
    for i in range(3):                                       # bathtub fill level, beside the left orbit
        t.insert("tub%d" % i, (-9.15, 21.2 + i * 0.9), 0.34, (0.35, 1.0, 0.4))
    # the hotel clock, with the six golden room keys beside it
    cc, cr = (C, 23.9), 2.35

    def clock(d, ov):
        cx, cy = px(cc)
        r = cr * PPU
        for i in range(24):                                  # sunburst behind the face
            a = math.radians(i * 15)
            d.line([(cx, cy), (cx + math.cos(a) * r * 1.32, cy + math.sin(a) * r * 1.32)], fill=(214, 170, 70, 150), width=5)
        d.ellipse([cx - r * 1.1, cy - r * 1.1, cx + r * 1.1, cy + r * 1.1], fill=(120, 84, 22, 255))
        d.ellipse([cx - r * 1.04, cy - r * 1.04, cx + r * 1.04, cy + r * 1.04], fill=(232, 190, 90, 255))
        d.ellipse([cx - r * 0.94, cy - r * 0.94, cx + r * 0.94, cy + r * 0.94], fill=(244, 236, 214, 255))
        d.ellipse([cx - r * 0.56, cy - r * 0.56, cx + r * 0.56, cy + r * 0.56], outline=(200, 170, 110, 255), width=3)
        numerals = ["XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI"]
        for i, n in enumerate(numerals):
            a = math.radians(i * 30 - 90)
            d.text((cx + math.cos(a) * r * 0.75, cy + math.sin(a) * r * 0.75), n, font=font("Oswald-Bold", 21),
                   fill=(40, 26, 12, 255), anchor="mm")
            d.line([(cx + math.cos(a) * r * 0.9, cy + math.sin(a) * r * 0.9),
                    (cx + math.cos(a) * r * 0.94, cy + math.sin(a) * r * 0.94)], fill=(40, 26, 12, 255), width=4)
        # midnight to six is the night shift: shade that half of the dial
        d.pieslice([cx - r * 0.54, cy - r * 0.54, cx + r * 0.54, cy + r * 0.54], -90, 90, fill=(60, 30, 100, 70))

    t.decals.append(clock)
    for i in range(6):
        side = -1 if i < 3 else 1
        ang = [-28, 0, 28][i % 3]
        kxp = cc[0] + side * 3.35 * math.cos(math.radians(ang))
        kyp = cc[1] + 3.35 * math.sin(math.radians(ang))
        t.insert("key%d" % i, (kxp, kyp), 0.44, (1.0, 0.82, 0.25), "KEY")
    t.lower_playfield("HOTEL", letter_col=(1.0, 0.8, 0.3), extra_pos=(C, 32.0))
    t.captions = [
        ("HOUSEKEEPING", (1.1, 14.6), 14, (255, 235, 200)), ("MINI BAR", (-7.4, 17.0), 14, (190, 255, 190)),
        ("LUGGAGE", (x_bag, 18.05), 17, (255, 215, 120)), ("ELEVATOR", (x_el, 18.05), 17, (215, 180, 255)),
        ("RING BELL", (x_bell, 18.05), 17, (255, 230, 140)), ("LABORATORY", (-5.9, 12.6), 16, (190, 255, 190)),
        ("LOUNGE", (5.2, 11.3), 16, (190, 255, 190)), ("ALLEY", (4.6, 15.4), 15, (190, 255, 190)),
    ]
    base = "res://assets/tables/lastresort/"
    t.extra = {
        "title": ["THE LAST", "RESORT"], "name": "THE LAST RESORT",
        "scoop": [x_el, 15.9], "scoop_eject": [x_el, 17.9],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "lastresort",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.86, 0.45], "title_outline": [0.18, 0.05, 0.25],
            "rubber": [0.6, 0.1, 0.16], "trim": [0.95, 0.78, 0.35], "apron_color": [0.05, 0.05, 0.06],
            "bumper_glow": [0.75, 0.4, 1.0], "beam": [1.0, 0.8, 0.3],
        },
        "text": {"intro": ["THE LAST RESORT", "YOUR SHIFT BEGINS"], "letters_done": ["EXTENDED STAY", "EXTRA BALL"],
                 "letters_again": "EXTENDED STAY", "multiball": ["MULTIBALL", "ALL SHOTS SCORE JACKPOTS"]},
        "features": {"rules": "lastresort"},
        "lr": {"bag": [x_bag, 15.9], "elevator": [x_el, 15.9], "bell": [x_bell, 16.4], "clock": [cc[0], cc[1], cr],
               "captive": [-7.4, 16.6], "tub": [-7.4, 14.4],
               "top_exit": [4.3, 6.9], "roof_peak": [C, 13.2]},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_gameover", "saved": "v_insurance", "multiball": "v_multiball",
                  "housekeeping": "v_housekeeping", "luggage": "v_luggage", "elevator": "v_elevator",
                  "complaint": "v_complaint", "pool": "v_pool", "charged": "v_charged", "furniture": "v_furniture",
                  "breakfast": "v_breakfast", "reservation": "v_reservation", "shift": "v_shift"},
    }
    d = A("tables", "lastresort")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (40, 8, 14, 230), "chevron": (240, 200, 110, 210)}
    return t, out


def deadair():
    """DEAD AIR. A haunted 1957 broadcast station with a layout of its own: a horseshoe loop in the
    centre (the REC shot) with the haunted television inside it, one long PLAY ramp that crosses the
    table from the right to the left flipper, an angled bank of Ghost Callers on the left beside the
    gap that feeds the bumpers, and the microphone in a pocket on the right. No upper flipper."""
    t = Table("deadair")
    t.shell()
    t.guides()
    t.seg((C, 3.2), (C, 5.5), h=0.7)
    t.post((C, 3.2), 0.2)
    t.post((C, 5.5), 0.2)
    for i, lx in enumerate((-2.7, 1.3)):
        t.lane_x.append(lx)
        t.sensor("lane%d" % i, (lx, 3.9), 1.2)
        t.insert("lane%d" % i, (lx, 6.1), 0.48, (1.0, 0.25, 0.2), ("ON", "AIR")[i])
    t.pop_bumpers([(-3.2, 7.6), (1.8, 7.6), (5.0, 11.0)])              # the transmitter's beacons
    # The horseshoe: up one leg, round the top, down the other. The island in the middle holds the TV.
    hc, ro, ri = (C, 13.5), 3.6, 1.4
    arc = lambda r, n: [(hc[0] + r * math.cos(math.radians(a)), hc[1] - r * math.sin(math.radians(a)))
                        for a in np.linspace(180, 0, n)]
    t.poly([(C - ro, 18.4)] + arc(ro, 19) + [(C + ro, 18.4)])
    t.post((C - ro, 18.4), 0.2)
    t.post((C + ro, 18.4), 0.2)
    x_tv = C
    t.poly([(C - ri, 17.3)] + arc(ri, 11) + [(C + ri, 17.3)])           # the island
    t.poly([(C - ri, 17.3), (C - 0.9, 17.3), (C - 0.9, 15.7), (C + 0.9, 15.7), (C + 0.9, 17.3), (C + ri, 17.3)])
    for x in (C - ri, C - 0.9, C + 0.9, C + ri):
        t.post((x, 17.3), 0.15)
    t.sensor("tv", (x_tv, 16.4), 0.55)
    t.sensor("loop", (C, hc[1] - 2.5), 0.9)
    t.holes += [((x_tv, 16.4), (120, 230, 255))]
    lane = [(C - ro, 18.4)] + arc(ro, 19) + [(C + ro, 18.4), (C + ri, 17.3)] + arc(ri, 11)[::-1] + [(C - ri, 17.3)]
    t.dark.append((lane, (60, 8, 16, 150)))
    t.dark.append(([(C - ri, 17.3)] + arc(ri, 11) + [(C + ri, 17.3)], (8, 20, 44, 225)))
    # The PLAY ramp: in on the right, over the top of everything and back to the LEFT flipper.
    play = [(4.0, 17.8, 0.0), (4.0, 15.4, 1.5), (3.7, 12.6, 2.6), (2.0, 9.6, 3.2), (-2.0, 8.2, 3.4), (-6.0, 9.2, 3.2),
            (-8.7, 12.0, 3.0), (-9.3, 15.0, 2.9), (-9.3, 22.0, 2.4), (-8.9, 26.0, 1.6), (-7.75, 28.2, 0.6), (-7.75, 29.3, 0.0)]
    t.seg((7.0, 13.6), (5.1, 13.9))
    t.seg((5.1, 13.9), (5.1, 15.6))
    t.seg((5.1, 15.6), (5.1, 18.6))
    t.post((5.1, 18.6), 0.2)
    x0, x1 = C + ro, 5.1
    t.ramps.append({"id": "r", "zone": [x0, 15.6, x1, 18.0], "path": [list(q) for q in play]})
    t.insert("ramp_r", (4.0, 20.4), 0.75, (0.25, 1.0, 0.35), shape="arrow")
    # The microphone: a bash target in the pocket on the far right.
    t.seg((5.1, 15.9), (7.0, 15.9), k="stand_mic", h=0.9, e=0.75)
    t.dark.append(([(7.0, 13.6), (5.1, 13.9), (5.1, 15.9), (7.0, 15.9)], (50, 30, 60, 235)))
    t.dark.append(([(C + ro, 14.0), (5.1, 13.9), (5.1, 18.6), (C + ro, 18.4)], (10, 60, 20, 150)))
    # Ghost Callers: an angled bank of three drop targets on the left. Its slope sheds balls from the
    # bumpers out through the gap beside it, and the same gap is the shot up to the transmitter.
    da_, db_ = (-8.3, 15.3), (-6.05, 16.65)
    for i in range(3):
        p = [(da_[0] + (db_[0] - da_[0]) * f, da_[1] + (db_[1] - da_[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
        t.seg(p[0], p[1], k="drop%d" % i, h=1.1, e=0.35)
    t.post(db_, 0.2)
    t.insert("ramp_l", (C - 2.5, 19.6), 0.7, (1.0, 0.25, 0.2), shape="arrow")
    t.insert("loop_r", (C + 2.5, 19.6), 0.7, (1.0, 0.25, 0.2), shape="arrow")
    t.insert("tv", (x_tv, 18.9), 0.62, (0.45, 0.9, 1.0), shape="arrow")
    t.insert("gap", (-5.2, 19.2), 0.6, (1.0, 0.9, 0.3), shape="arrow")
    t.insert("mic", (6.05, 18.2), 0.6, (1.0, 0.9, 0.3), shape="arrow")
    t.insert("cap", (-7.3, 18.5), 0.5, (1.0, 0.9, 0.3), "KICK")
    for i in range(2):                                       # balls locked in the tape vault
        t.insert("lock%d" % i, (x_tv - 0.5 + i, 20.3), 0.32, (1.0, 0.4, 0.7))
    for i in range(3):                                       # stored recordings down the left
        t.insert("tape%d" % i, (-5.6, 21.9 + i * 1.0), 0.42, (1.0, 0.3, 0.25), "T%d" % (i + 1))
    for i in range(2):                                       # rewinds in hand down the right
        t.insert("rw%d" % i, (mx(-7.45), 22.0 + i * 1.1), 0.44, (0.45, 0.9, 1.0), "RW")
    for i in range(3):                                       # the tower's charge, beside the left orbit
        t.insert("tower%d" % i, (-9.15, 21.2 + i * 0.9), 0.34, (1.0, 0.9, 0.3))
    # the channel selector: seven channels round a big tuning knob
    cc, cr = (C, 23.7), 1.55

    def knob(d, ov):
        cx, cy = px(cc)
        r = cr * PPU
        d.ellipse([cx - r * 2.05, cy - r * 2.05, cx + r * 2.05, cy + r * 2.05], fill=(20, 8, 34, 190),
                  outline=(245, 225, 170, 255), width=5)
        for i in range(28):
            a = math.radians(i * 360 / 28.0)
            d.line([(cx + math.cos(a) * r * 1.02, cy + math.sin(a) * r * 1.02),
                    (cx + math.cos(a) * r * 1.16, cy + math.sin(a) * r * 1.16)], fill=(245, 225, 170, 255), width=3)
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(60, 30, 80, 255), outline=(245, 225, 170, 255), width=5)
        d.ellipse([cx - r * 0.78, cy - r * 0.78, cx + r * 0.78, cy + r * 0.78], fill=(244, 232, 200, 255))
        d.rounded_rectangle([cx - r * 0.14, cy - r * 0.86, cx + r * 0.14, cy + r * 0.86], radius=8, fill=(190, 40, 60, 255),
                            outline=(40, 16, 30, 255), width=3)
        d.text((cx, cy + r * 1.52), "CHANNEL", font=font("Bungee", 17), fill=(245, 225, 170, 255), anchor="mm")

    t.decals.append(knob)
    chans = ["02", "03", "05", "07", "09", "11", "13"]
    for i, ch in enumerate(chans):
        a = math.radians(-90 + (i - 3) * 40)
        t.insert("ch%d" % i, (cc[0] + math.cos(a) * 3.05, cc[1] + math.sin(a) * 2.5 + 0.35), 0.46,
                 (1.0, 0.25, 0.2) if i == 6 else (0.45, 0.9, 1.0), ch)
    t.lower_playfield("GHOST", letter_col=(0.5, 0.95, 1.0), extra_pos=(C, 32.0))
    t.captions = [
        ("REC LOOP", (C - 2.5, 18.55), 13, (255, 150, 140)), ("REC LOOP", (C + 2.5, 18.55), 13, (255, 150, 140)),
        ("PLAY", (4.0, 19.1), 17, (170, 255, 190)), ("CALL IN", (6.05, 17.1), 13, (255, 235, 150)),
        ("GHOST CALLERS", (-7.3, 17.4), 11, (255, 170, 215)), ("TRANSMITTER", (-5.2, 20.1), 11, (255, 235, 150)),
    ]
    base = "res://assets/tables/deadair/"
    t.extra = {
        "title": ["DEAD", "AIR"], "name": "DEAD AIR",
        "scoop": [x_tv, 16.4], "scoop_eject": [x_tv, 18.5],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "deadair",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.93, 0.72], "title_outline": [0.75, 0.25, 0.05],
            "rubber": [0.85, 0.1, 0.45], "trim": [0.85, 0.85, 0.92], "apron_color": [0.07, 0.03, 0.1],
            "bumper_glow": [1.0, 0.25, 0.2], "beam": [0.45, 0.9, 1.0],
        },
        "text": {"intro": ["DEAD AIR", "YOU'RE ON THE AIR"], "letters_done": ["GHOST SPELLED", "EXTRA BALL"],
                 "letters_again": "GHOST SPELLED", "multiball": ["MULTIBALL", "ALL SHOTS SCORE JACKPOTS"]},
        "features": {"rules": "deadair"},
        "da": {"vault": [x_tv, 13.75], "tv": [x_tv, 16.4], "mic": [6.05, 16.4],
               "tower": [-8.9, 4.2], "eddie": [4.6, 4.6], "knob": [cc[0], cc[1], cr],
               "rec": [-5.65, 20.0], "play": [5.85, 12.9]},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_gameover", "saved": "v_rewind", "multiball": "v_interrupt",
                  "rolling": "v_rolling", "play": "v_play", "double": "v_double", "rewind": "v_rewind",
                  "lost": "v_lost", "waiting": "v_waiting", "caller": "v_caller", "ratings": "v_ratings",
                  "beyond": "v_beyond", "overload": "v_overload", "orchestra": "v_orchestra", "thirteen": "v_thirteen"},
    }
    d = A("tables", "deadair")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (44, 8, 52, 230), "chevron": (255, 120, 190, 210)}
    return t, out


def badmedicine():
    """BAD MEDICINE. A 1974 snake-oil medicine show on the Oklahoma skeleton: the Venom ramp off
    the upper left flipper, the Moonshine ramp on the right, the pharmacy bumpers upper right, and
    three bays under the roof (the townsfolk in front of the antidote, the wagon, the cash box)."""
    t = Table("badmedicine")
    t.shell()
    t.guides()
    t.seg((C, 3.2), (C, 5.5), h=0.7)
    t.post((C, 3.2), 0.2)
    t.post((C, 5.5), 0.2)
    for i, lx in enumerate((-2.7, 1.3)):
        t.lane_x.append(lx)
        t.sensor("lane%d" % i, (lx, 3.9), 1.2)
        t.insert("lane%d" % i, (lx, 6.1), 0.48, (0.45, 1.0, 0.3), "Rx")
    t.pop_bumpers([(3.2, 8.8), (0.5, 8.1), (1.9, 11.2)])       # the pharmacy, upper right
    names = ["BUCK", "ZEKE", "LOU", "DAISY", "DOC", "EARL"]
    # three of the townsfolk are standups on a sloping wall, upper left, for the upper flipper
    sa, sb = (-4.3, 11.0), (-7.0, 9.4)
    for i, key in enumerate("abc"):
        p = [(sa[0] + (sb[0] - sa[0]) * f, sa[1] + (sb[1] - sa[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
        t.seg(p[0], p[1], k="stand_" + key, h=0.9, e=0.6)
    t.post(sa, 0.2)
    t.post(sb, 0.2)
    roof = lambda x: 13.9 + (5.1 - x) * 0.18
    t.seg((7.0, 13.6), (5.1, 13.9))
    t.seg((5.1, 13.9), (-4.3, roof(-4.3)))
    t.seg((5.1, 13.9), (5.1, 15.6))
    t.post((-4.3, roof(-4.3) + 0.24), 0.2)
    t.ramp_lane(mx, "r")                                      # the Moonshine ramp
    x_ant, x_wag, x_cash = -3.1, C, 1.7
    for x in (-1.9, 0.5):
        t.seg((x, roof(x)), (x, 17.3))
        t.post((x, 17.3), 0.18)
    t.seg((-4.3, roof(-4.3)), (-4.3, 17.3))
    t.post((-4.3, 17.3), 0.2)
    for i in range(3):                                       # the other three townsfolk are drop targets
        t.seg((-4.3 + 0.8 * i, 17.3), (-4.3 + 0.8 * (i + 1), 17.3), k="drop%d" % i, h=1.1, e=0.35)
    t.sensor("antidote", (x_ant, 16.25), 0.5)
    t.sensor("wagon", (x_wag, 15.9), 0.6)
    t.sensor("cash", (x_cash, 15.7), 0.6)
    t.holes += [((x_ant, 16.25), (120, 255, 90)), ((x_wag, 15.9), (255, 200, 60)), ((x_cash, 15.7), (255, 150, 40))]
    t.dark.append(([(-4.3, roof(-4.3)), (-1.9, roof(-1.9)), (-1.9, 17.3), (-4.3, 17.3)], (10, 36, 14, 215)))
    t.dark.append(([(-1.9, roof(-1.9)), (0.5, roof(0.5)), (0.5, 17.3), (-1.9, 17.3)], (60, 12, 10, 215)))
    t.dark.append(([(0.5, roof(0.5)), (2.9, roof(2.9)), (2.9, 17.3), (0.5, 17.3)], (50, 30, 6, 215)))
    t.dark.append(([(2.9, roof(2.9)), (5.1, 13.9), (5.1, 18.6), (2.9, 18.4)], (90, 50, 6, 150)))
    # Captive ball on the far right. Hitting it lights the kickback.
    t.seg((5.1, 15.9), (7.0, 15.9), k="stand_cap", h=0.9, e=0.7)
    t.dark.append(([(7.0, 13.6), (5.1, 13.9), (5.1, 15.9), (7.0, 15.9)], (40, 24, 8, 220)))
    t.insert("cap", (6.05, 18.8), 0.5, (1.0, 0.8, 0.2), "KICK")
    # Upper flipper at the foot of the left alley. It shoots the townsfolk and the Venom ramp.
    t.more_flippers.append({"side": "l", "pivot": [-7.9, 17.7], "len": 2.5, "rest": 30.0, "up": -28.0, "r0": 0.4, "r1": 0.27})
    t.post((-7.9, 17.7), 0.2)
    side = [(1.1, 12.2, 0.0), (0.2, 10.6, 1.4), (0.2, 8.4, 2.6), (2.4, 6.7, 3.0), (5.8, 7.2, 3.0), (7.9, 10.5, 3.0),
            (7.9, 15.0, 2.9), (7.9, 22.0, 2.4), (7.5, 26.0, 1.6), (6.35, 28.2, 0.6), (6.35, 29.3, 0.0)]
    t.ramps.append({"id": "l", "zone": [mx(2.3), 11.2, mx(-0.1), 13.0], "dir": [0.55, -0.83],
                    "path": [[mx(q[0]), q[1], q[2]] for q in side]})
    t.insert("ramp_l", (mx(1.1), 13.7), 0.5, (0.45, 1.0, 0.3), "VENOM")
    t.insert("antidote", (x_ant, 19.1), 0.7, (0.45, 1.0, 0.3), shape="arrow")
    t.insert("wagon", (x_wag, 19.1), 0.8, (1.0, 0.8, 0.2), shape="arrow")
    t.insert("cash", (x_cash, 19.1), 0.7, (1.0, 0.55, 0.15), shape="arrow")
    t.insert("alley", (-5.7, 20.6), 0.6, (0.45, 1.0, 0.3), shape="arrow")
    for i in range(3):                                       # the three bottles on the wagon roof
        t.insert("bot%d" % i, (C + (i - 1) * 1.25, 20.9), 0.5, (0.5, 1.0, 0.35))
    # the waiting room: three townsfolk down each side, clear of the doctor's face
    for i in range(6):
        t.insert("pat%d" % i, (-6.75 if i < 3 else mx(-6.75) - 0.35, 22.0 + (i % 3) * 1.3), 0.58,
                 (1.0, 0.55, 0.15) if i < 3 else (0.3, 0.85, 1.0), names[i])
    for i in range(2):                                       # resurrections in hand
        t.insert("res%d" % i, (-7.3 + i * 1.1, 26.05), 0.42, (0.8, 0.6, 1.0), "RIP")
    for i in range(3):                                       # the cash box filling
        t.insert("cash%d" % i, (mx(-6.75) - 1.2 + i * 0.85, 26.05), 0.36, (1.0, 0.8, 0.2), "$")
    t.lower_playfield("TONIC", letter_col=(0.5, 1.0, 0.35), extra_pos=(C, 32.0))
    t.captions = [
        ("VENOM", (mx(1.1), 14.7), 15, (200, 255, 170)), ("KICKBACK", (6.05, 17.0), 13, (255, 235, 150)),
        ("ANTIDOTE", (x_ant, 18.05), 15, (200, 255, 170)), ("MIRACLE DUST", (x_wag, 18.05), 14, (255, 235, 150)),
        ("CASH BOX", (x_cash, 18.05), 15, (255, 210, 150)), ("PHARMACY", (4.5, 12.6), 15, (255, 235, 200)),
        ("TOWNSFOLK", (-6.3, 11.6), 14, (255, 235, 200)), ("ALLEY", (-6.0, 15.4), 15, (200, 255, 170)),
        ("MOONSHINE", (mx(-5.4), 19.2), 14, (255, 190, 150)), ("VENOM", (-8.6, 20.6), 12, (200, 255, 170)), ("CACTUS JUICE", (mx(-8.0), 20.6), 11, (200, 255, 170)),
        ("WAITING ROOM", (-6.75, 21.05), 11, (255, 235, 200)), ("WAITING ROOM", (mx(-6.75) - 0.35, 21.05), 11, (255, 235, 200)),
    ]
    base = "res://assets/tables/badmedicine/"
    t.extra = {
        "title": ["BAD", "MEDICINE"], "name": "BAD MEDICINE",
        "scoop": [x_wag, 15.9], "scoop_eject": [x_wag, 17.9],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "badmedicine",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.92, 0.6], "title_outline": [0.8, 0.2, 0.05],
            "rubber": [0.75, 0.12, 0.08], "trim": [0.93, 0.75, 0.3], "apron_color": [0.1, 0.28, 0.3],
            "bumper_glow": [1.0, 0.75, 0.3], "beam": [0.5, 1.0, 0.3],
        },
        "text": {"intro": ["BAD MEDICINE", "STEP RIGHT UP"], "letters_done": ["TONIC SPELLED", "EXTRA BALL"],
                 "letters_again": "TONIC SPELLED", "multiball": ["MULTIBALL", "ALL SHOTS SCORE JACKPOTS"]},
        "features": {"rules": "badmedicine"},
        "bm": {"antidote": [x_ant, 16.25], "wagon": [x_wag, 15.9], "cash": [x_cash, 15.7], "captive": [6.05, 16.6],
               "snake": [-4.6, 5.2], "viper": [x_wag, 13.6], "stands": [[-4.75, 10.73], [-5.65, 10.2], [-6.55, 9.67]],
               "names": names},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_soon", "saved": "v_changed", "multiball": "v_bonus",
                  "tested": "v_tested", "bonus": "v_bonus", "doctors": "v_doctors", "changed": "v_changed",
                  "fda": "v_fda", "soon": "v_soon", "deal": "v_deal"},
    }
    d = A("tables", "badmedicine")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (20, 70, 76, 230), "chevron": (255, 200, 90, 210)}
    return t, out


def slingshot():
    """SLINGSHOT. The solar system as one journey. The middle of the table is an open gravity well
    with a planet floating over it; there are no inner orbit walls, so a ball sent up either side
    rides the outer arch right round the top. Hyperdrive ramp on the left (it ends in the well),
    Gravity Assist ramp on the right (it wraps the planet), an upper flipper on the right, a bank
    of four drop targets tucked into the upper left corner, bumpers upper right, and wormholes in
    the two side channels."""
    t = Table("slingshot")
    t.shell()
    t.top_lanes("SUN", col=(1.0, 0.8, 0.2))
    W, RR = (C, 13.6), 4.3
    arc = lambda r, a0, a1, n: [(W[0] + r * math.cos(math.radians(a)), W[1] - r * math.sin(math.radians(a)))
                                for a in np.linspace(a0, a1, n)]
    left, right = arc(RR, 120, 200, 11), arc(RR, 60, -20, 11)
    for rail in (left, right):
        t.poly(rail, h=0.8)
        t.post(rail[0], 0.2)
        t.post(rail[-1], 0.2)
    t.pop_bumpers([(-3.4, 7.7), (2.0, 7.7), (5.7, 8.9)])            # two flank the way into the well from the lanes
    # four drop targets hugging the upper left of the arch: the left orbit and the upper flipper hit them
    bank = [(9.55 * math.cos(math.radians(a)), 10 - 9.55 * math.sin(math.radians(a))) for a in np.linspace(172, 153, 5)]
    for i in range(4):
        t.seg(bank[i], bank[i + 1], k="drop%d" % i, h=1.1, e=0.35)
    t.post(bank[0], 0.18)
    t.post(bank[-1], 0.18)
    # the two ramp lanes
    for x0, x1 in ((-8.6, -6.4), (4.5, 6.7)):
        for x in (x0, x1):
            t.seg((x, 16.5), (x, 19.5))
            if x in (-8.6, 6.7):                             # no post where a target bank meets the wall: a ball would perch on it
                t.post((x, 16.5), 0.18)
            t.post((x, 19.5), 0.2)
    hyper = [(-7.5, 19.0, 0.0), (-7.5, 16.6, 1.4), (-7.6, 13.5, 2.6), (-6.9, 10.8, 3.0), (-5.0, 9.0, 3.0),
             (-2.9, 9.2, 2.4), (-1.9, 10.7, 1.2), (-2.5, 12.3, 0.3)]
    assist = [(5.6, 19.0, 0.0), (5.6, 16.6, 1.4), (5.5, 13.6, 2.6), (3.9, 9.9, 3.2), (-0.7, 8.2, 3.4), (-5.3, 9.9, 3.2),
              (-7.2, 13.6, 3.0), (-8.6, 17.0, 2.8), (-9.3, 22.0, 2.4), (-8.9, 26.0, 1.6), (-7.75, 28.2, 0.6), (-7.75, 29.3, 0.0)]
    t.ramps.append({"id": "l", "zone": [-8.6, 16.9, -6.4, 19.3], "path": [list(q) for q in hyper]})
    t.ramps.append({"id": "r", "zone": [4.5, 16.9, 6.7, 19.3], "path": [list(q) for q in assist]})
    t.insert("ramp_l", (-7.5, 21.1), 0.75, (1.0, 0.55, 0.1), shape="arrow")
    t.insert("ramp_r", (5.6, 21.1), 0.75, (0.6, 0.85, 1.0), shape="arrow")
    # satellites (left) and spare parts (right): standup banks closing the gaps beside the well
    for key, a, b in (("abc", left[-1], (-6.4, 16.5)), ("def", right[-1], (4.5, 16.5))):
        for i, ch in enumerate(key):
            p = [(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
            t.seg(p[0], p[1], k="stand_" + ch, h=0.9, e=0.6)
            mid = ((p[0][0] + p[1][0]) / 2, (p[0][1] + p[1][1]) / 2)
            sgn = 1 if key == "abc" else -1
            t.insert("st_" + ch, (mid[0] + 0.55 * sgn, mid[1] + 0.95), 0.3,
                     (0.6, 0.85, 1.0) if key == "abc" else (1.0, 0.8, 0.2))
    # upper flipper on the right: it fires across the top of the well at the drop targets
    t.more_flippers.append({"side": "r", "pivot": [7.9, 13.6], "len": 2.4, "rest": 30.0, "up": -28.0, "r0": 0.4, "r1": 0.27})
    t.post((7.9, 13.6), 0.2)
    # asteroids: only solid in the Asteroid Belt (the rules switch them on)
    rocks = [(-4.6, 21.9), (-2.6, 20.6), (-0.7, 22.0), (1.2, 20.6), (3.2, 21.9)]
    for i, (rx, ry) in enumerate(rocks):
        q = 0.62
        t.poly([(rx - q, ry), (rx, ry - q), (rx + q, ry), (rx, ry + q), (rx - q, ry)], k="rock%d" % i, h=0.8, e=0.55, vis=0)
    # wormholes: in up one side channel, out high on the other side
    t.sensor("worm_l", (-9.3, 17.8), 0.6)
    t.sensor("worm_r", (7.65, 17.8), 0.6)
    t.sensor("well", W, 3.3)

    def well(d, ov):
        cx, cy = px(W)
        for rr_, col, wd in ((4.15, (10, 12, 34, 235), 0), (3.7, (250, 200, 90, 255), 3), (2.9, (255, 120, 60, 230), 3),
                             (2.1, (250, 200, 90, 220), 2), (1.3, (150, 200, 255, 200), 2)):
            r = rr_ * PPU
            if wd == 0:
                d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col)
            else:
                d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=wd)
        for i in range(48):
            a = math.radians(i * 7.5)
            r0, r1 = 3.72 * PPU, (3.95 if i % 4 == 0 else 3.84) * PPU
            d.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1)],
                   fill=(250, 235, 190, 255), width=3)

    t.decals.append(well)
    for i in range(16):
        a = math.radians(i * 22.5)
        t.insert("w%d" % i, (W[0] + 3.3 * math.cos(a), W[1] - 3.3 * math.sin(a)), 0.27,
                 (1.0, 0.8, 0.2) if i % 2 == 0 else (1.0, 0.3, 0.2))
    t.insert("well", (C, 19.4), 0.8, (0.6, 0.85, 1.0), shape="arrow")
    worlds = ["EARTH", "MOON", "MERC", "VENUS", "MARS", "BELT", "JUP", "SAT", "URA", "NEP", "PLUTO", "DEEP"]
    cols = [(0.3, 0.6, 1.0), (0.85, 0.85, 0.85), (0.9, 0.7, 0.5), (1.0, 0.8, 0.3), (1.0, 0.4, 0.2), (0.7, 0.6, 0.5),
            (1.0, 0.6, 0.3), (1.0, 0.85, 0.5), (0.5, 0.95, 0.95), (0.3, 0.5, 1.0), (0.9, 0.85, 0.8), (0.8, 0.5, 1.0)]
    for i in range(12):
        t.insert("pl%d" % i, (C + (i - 5.5) * 1.12, 25.0 - 0.5 * math.sin(math.pi * i / 11.0)), 0.44, cols[i], worlds[i])
    for i in range(5):
        t.insert("fuel%d" % i, (-6.0 + i * 0.85, 23.2), 0.3, (1.0, 0.55, 0.1))
    for i in range(4):
        t.insert("vel%d" % i, (2.05 + i * 0.85, 23.2), 0.3, (0.6, 0.85, 1.0))
    t.insert("sat", (C, 23.6), 0.42, (1.0, 0.8, 0.2), "SAT")
    t.lower_playfield("ORBIT", letter_col=(1.0, 0.6, 0.15), extra_pos=(C, 32.0))
    t.captions = [
        ("HYPERDRIVE", (-7.5, 22.3), 13, (255, 200, 130)), ("GRAVITY ASSIST", (5.6, 22.3), 11, (190, 225, 255)),
        ("GRAVITY WELL", (C, 18.3), 14, (190, 225, 255)), ("FUEL", (-4.3, 22.5), 11, (255, 200, 130)),
        ("VELOCITY", (3.3, 22.5), 11, (190, 225, 255)), ("WORMHOLE", (-9.2, 21.0), 9, (220, 170, 255)),
        ("WORMHOLE", (7.7, 21.0), 9, (220, 170, 255)),
    ]
    base = "res://assets/tables/slingshot/"
    t.extra = {
        "title": ["SLINGSHOT"], "name": "SLINGSHOT",
        "scoop": [W[0], W[1]], "scoop_eject": [W[0], 18.6],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "slingshot",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.94, 0.78], "title_outline": [0.9, 0.35, 0.05],
            "rubber": [0.85, 0.2, 0.1], "trim": [0.9, 0.9, 0.95], "apron_color": [0.04, 0.06, 0.16],
            "bumper_glow": [1.0, 0.7, 0.3], "beam": [0.6, 0.85, 1.0],
        },
        "text": {"intro": ["SLINGSHOT", "NINE WORLDS  ONE BALL  NO BRAKES"], "letters_done": ["ORBIT SPELLED", "EXTRA BALL"],
                 "letters_again": "ORBIT SPELLED", "multiball": ["MULTIBALL", "ALL SHOTS SCORE JACKPOTS"]},
        "features": {"rules": "slingshot"},
        "sl": {"well": [W[0], W[1]], "rocks": [list(r) for r in rocks], "hyper_end": [hyper[-1][0], hyper[-1][1]],
               "worm_out_l": [-9.3, 15.4], "worm_out_r": [7.55, 11.0], "orrery": [-6.3, 8.2]},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_off", "multiball": "v_multi", "orbit": "v_orbit",
                  "window": "v_window", "transfer": "v_transfer", "decay": "v_decay", "flare": "v_flare", "alone": "v_alone",
                  "p1": "v_p1", "p2": "v_p2", "p3": "v_p3", "p4": "v_p4", "p5": "v_p5", "p6": "v_p6", "p7": "v_p7",
                  "p8": "v_p8", "p9": "v_p9", "p10": "v_p10", "resume": "v_resume"},
    }
    d = A("tables", "slingshot")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (8, 12, 40, 230), "chevron": (255, 170, 60, 210)}
    return t, out


def founding():
    """FOUNDING FATHERS: Stop the Presses! A 1776 print shop. The press and its PRINT scoop stand
    in the centre; right of it a lane leads up into a small horseshoe loop round the bell; the
    amber VOTE ramp (left) crosses the whole table to the right flipper, the blue SIGN ramp is on the right;
    bumpers upper left; a bank of four type targets on each side of the lower field."""
    t = Table("founding")
    t.shell()
    t.guides()
    t.top_lanes("INK", col=(1.0, 0.8, 0.2))
    t.pop_bumpers([(-5.9, 6.7), (-3.5, 8.4), (-6.3, 9.7)])
    # the press: a solid block with a pointed top, and the PRINT scoop let into its foot
    t.poly([(-2.1, 16.6), (-2.1, 11.2), (C, 10.2), (0.7, 11.2), (0.7, 16.6)])
    t.poly([(-2.1, 16.6), (-1.6, 16.6), (-1.6, 14.9), (0.2, 14.9), (0.2, 16.6), (0.7, 16.6)])
    for x in (-2.1, -1.6, 0.2, 0.7):
        t.post((x, 16.6), 0.15)
    t.post((C, 10.2), 0.18)
    t.sensor("print", (C, 15.75), 0.55)
    t.holes.append(((C, 15.75), (255, 220, 120)))
    t.dark.append(([(-2.1, 16.6), (-2.1, 11.2), (C, 10.2), (0.7, 11.2), (0.7, 16.6)], (40, 22, 10, 235)))
    # the bell loop: up the lane right of the press, round the bell and down the far side
    hc, ro, ri = (3.5, 11.3), 2.3, 0.6
    arc = lambda r, n: [(hc[0] + r * math.cos(math.radians(a)), hc[1] - r * math.sin(math.radians(a)))
                        for a in np.linspace(180, 0, n)]
    t.poly([(hc[0] - ro, 13.6)] + arc(ro, 15) + [(hc[0] + ro, 13.6)])
    t.post((hc[0] - ro, 13.6), 0.18)
    t.post((hc[0] + ro, 13.6), 0.18)
    t.seg((6.7, 7.6), (C - 0.45, 10.0))                                   # a roof over the loop, running out just past the press's peak
    t.seg((4.65, 9.31), (7.0, 10.0))                                      # and the gap beside the loop is closed top and bottom
    t.seg((hc[0] + ro, 13.6), (7.0, 14.4))
    t.poly([(hc[0] - ri, 13.0)] + arc(ri, 9) + [(hc[0] + ri, 13.0), (hc[0] - ri, 13.0)])
    for x in (hc[0] - ri, hc[0] + ri):
        t.post((x, 13.0), 0.15)
    t.sensor("bell", (hc[0], hc[1] - 1.45), 0.75)
    t.sensor("bell_in", (hc[0] - 1.45, 12.3), 0.7)
    lane = [(hc[0] - ro, 13.6)] + arc(ro, 15) + [(hc[0] + ro, 13.6), (hc[0] + ri, 13.0)] + arc(ri, 9)[::-1] + [(hc[0] - ri, 13.0)]
    t.dark.append((lane, (90, 60, 8, 150)))
    vote = [(-5.4, 17.8, 0.0), (-5.4, 15.4, 1.5), (-5.6, 12.6, 2.6), (-4.0, 10.0, 3.2), (-0.7, 8.4, 3.5), (3.2, 8.0, 3.5),
            (6.4, 9.4, 3.3), (7.9, 12.5, 3.0), (7.9, 22.0, 2.4), (7.5, 26.0, 1.6), (6.35, 28.2, 0.6), (6.35, 29.3, 0.0)]
    t.ramp_lane(lambda x: x, "l", path=vote, col=(1.0, 0.65, 0.1))
    t.ramp_lane(mx, "r", col=(0.3, 0.55, 1.0))                # SIGN stays on its own side and feeds the right flipper too
    # type cases: a bank of four standups on each side
    for side, m in (("l", lambda x: x), ("r", mx)):
        a, b = (m(-8.3), 18.9), (m(-7.4), 21.9)
        for i in range(4):
            p = [(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f) for f in (i / 4.0, (i + 1) / 4.0)]
            t.seg(p[0], p[1], k="stand_%s%d" % (side, i), h=0.9, e=0.6)
            mid = ((p[0][0] + p[1][0]) / 2, (p[0][1] + p[1][1]) / 2)
            t.insert("bank_%s%d" % (side, i), (mid[0] + (0.8 if side == "l" else -0.8), mid[1] + 0.2), 0.27, (1.0, 0.95, 0.75))
        t.post(b, 0.18)
    t.insert("print", (C, 18.6), 0.8, (1.0, 0.85, 0.2), shape="arrow")
    t.insert("bell", (1.8, 20.2), 0.65, (1.0, 0.85, 0.2), shape="arrow")
    for i in range(4):
        t.insert("batch%d" % i, (C + (-2.15, -1.3, 1.3, 2.15)[i], 18.45 - 0.25 * (i in (0, 3))), 0.3, (1.0, 0.95, 0.75), str(50 * (i + 1)))
    seat_cols = [(0.3, 0.55, 1.0), (1.0, 0.25, 0.2), (1.0, 0.85, 0.2), (1.0, 0.25, 0.2), (0.3, 0.55, 1.0)]
    for i in range(5):
        t.insert("seat%d" % i, (C + (i - 2) * 1.5, 23.3 + 0.35 * abs(i - 2)), 0.62, seat_cols[i], shape="arrow")
    for i, lab in enumerate(("JUL 2", "JUL 4", "AUG 2")):
        t.insert("date%d" % i, (C + (i - 1) * 2.6, 25.5), 0.72, (1.0, 0.92, 0.6), lab)
    t.lower_playfield("PRESS", letter_col=(1.0, 0.85, 0.3), extra_pos=(C, 32.0))
    t.captions = [
        ("VOTE", (-5.4, 19.2), 17, (255, 215, 140)), ("SIGN", (mx(-5.4), 19.2), 17, (170, 205, 255)),
        ("PRINT", (C, 17.5), 16, (255, 235, 170)), ("BELL", (1.8, 21.1), 13, (255, 235, 170)),
        ("COMMITTEE OF FIVE", (C, 24.45), 11, (255, 235, 200)), ("TYPE", (-7.0, 23.0), 12, (255, 235, 200)),
        ("TYPE", (mx(-7.0), 23.0), 12, (255, 235, 200)),
    ]
    base = "res://assets/tables/founding/"
    t.extra = {
        "title": ["FOUNDING", "FATHERS"], "name": "FOUNDING FATHERS",
        "scoop": [C, 15.75], "scoop_eject": [C, 17.6],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "sling_r": base + "sling_r.jpg",
            "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "founding",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.95, 0.78], "title_outline": [0.85, 0.2, 0.1],
            "rubber": [0.8, 0.12, 0.1], "trim": [0.95, 0.78, 0.35], "apron_color": [0.06, 0.14, 0.24],
            "bumper_glow": [1.0, 0.75, 0.3], "beam": [1.0, 0.9, 0.5],
        },
        "text": {"intro": ["FOUNDING FATHERS", "STOP THE PRESSES"], "letters_done": ["PRESS SPELLED", "EXTRA BALL"],
                 "letters_again": "PRESS SPELLED", "tilt_warn": "EASY! THAT'S MOVABLE TYPE!", "multiball": ["EXTRA! EXTRA!", "INK THE PRESS ON A RAMP  THEN PRINT"]},
        "features": {"rules": "founding", "players": 4},
        "ff": {"press": [C, 13.4], "bell": [hc[0], hc[1]], "print": [C, 15.75]},
        "sfx": {},
        "voice": {"start": "v_welcome", "gameover": "v_night", "multiball": "v_extra",
                  "eagle": "v_eagle", "shift": "v_shift", "jul2": "v_jul2", "jul4": "v_jul4", "aug2": "v_aug2",
                  "five": "v_five", "goddard": "v_goddard", "stop": "v_stop", "story": "v_story",
                  "q0": "v_q0", "q1": "v_q1", "q2": "v_q2", "q3": "v_q3", "tilt": "v_tilt"},
    }
    d = A("tables", "founding")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (12, 28, 60, 230), "chevron": (255, 200, 90, 210)}
    return t, out


def cushions():
    """BETWEEN THE CUSHIONS: the inside of a couch. King Fluffington III and the stolen remote are
    walled off across the top left; the zipper pull and the sock monster share a roofed pocket in
    the centre; three button bumpers sit left of it; the measuring-tape ramp runs up the far left
    edge; the right ramp climbs into the button whirlpool, top right; the pocket lane and the
    loose-change bank are on the right."""
    t = Table("cushions")
    t.shell()
    # the left edge is the mouth of the tape ramp; a guide wall divides it from the buttons
    t.poly([(-8.3, 19.4), (-8.3, 10.4), (-8.0, 9.9)])
    t.post((-8.3, 19.4), 0.22)
    t.seg((LW, 10.7), (-8.3, 10.4))
    # the King's lair: his two targets, the remote, and a wall up to the arch
    # (the King's two targets face the passage left of the pocket; the remote, with its power
    # button at the far end, faces the passage right of it)
    t.seg((-8.0, 9.9), (-4.5, 8.7), k="stand_king0", h=1.0, e=0.6)
    t.seg((-4.5, 8.7), (-1.0, 7.5), k="stand_king1", h=1.0, e=0.6)
    t.seg((-1.0, 7.5), (1.4, 6.9))
    t.seg((1.4, 6.9), (2.4, 0.3))
    t.seg((1.4, 6.9), (6.0, 7.8), k="stand_remote", h=0.9, e=0.6)
    for p in ((-8.0, 9.9), (-1.0, 7.5), (1.4, 6.9)):          # no post on the remote's low end: a ball rolling off its back must not perch
        t.post(p, 0.2)
    # three sewing-button bumpers
    t.pop_bumpers([(-6.6, 12.0), (-5.0, 14.4), (-6.8, 16.6)])
    # the pocket: zipper pull on the left, sock monster on the right, one pointed roof over both
    t.poly([(-1.95, 16.6), (-1.95, 13.8), (0.45, 12.2), (2.85, 13.8), (2.85, 16.6)])
    t.poly([(-1.95, 16.6), (-1.75, 16.6), (-1.75, 14.9), (-0.05, 14.9), (-0.05, 16.6), (0.95, 16.6),
            (0.95, 14.9), (2.65, 14.9), (2.65, 16.6), (2.85, 16.6)])
    for x in (-1.85, -0.05, 0.95, 2.75):
        t.post((x, 16.6), 0.15)
    t.post((0.45, 12.2), 0.18)
    t.sensor("zip", (-0.9, 15.75), 0.55)
    t.sensor("sock", (1.8, 15.75), 0.55)
    t.holes.append(((-0.9, 15.75), (255, 220, 120)))
    t.holes.append(((1.8, 15.75), (255, 90, 80)))
    t.dark.append(([(-1.95, 16.6), (-1.95, 13.8), (0.45, 12.2), (2.85, 13.8), (2.85, 16.6)], (12, 30, 34, 235)))
    # when somebody sits down the zipper seam and the tape ramp close (rules switch these on)
    t.seg((-1.75, 16.6), (-0.05, 16.6), k="press_zip", vis=0)
    t.seg((LW, 19.7), (-8.3, 19.4), k="press_tape", vis=0)
    # the measuring-tape ramp: up the left edge, round the top and back down to the left inlane
    tape = [(-9.15, 18.8, 0.0), (-9.2, 16.4, 1.4), (-9.3, 13.4, 2.4), (-9.1, 11.2, 2.9), (-8.4, 10.1, 3.0),
            (-7.6, 11.0, 3.0), (-7.5, 14.0, 2.8), (-7.5, 21.0, 2.3), (-7.6, 26.0, 1.5), (-7.75, 28.2, 0.6), (-7.75, 29.3, 0.0)]
    t.ramps.append({"id": "l", "zone": [-9.95, 17.0, -8.4, 19.4], "path": [list(q) for q in tape]})
    # the right ramp climbs into the button whirlpool
    whirl = (6.4, 4.9)
    up = [(5.5, 17.8, 0.0), (5.5, 15.4, 1.5), (5.6, 12.8, 2.6), (6.3, 10.6, 3.2), (7.6, 9.2, 3.4), (8.2, 7.4, 3.4),
          (7.8, 5.4, 3.3), (whirl[0], whirl[1], 3.2)]
    t.ramp_lane(lambda x: mx(x) + 1.5, "r", path=up, col=(0.2, 0.85, 0.8))   # one lane right of the usual place: the gap is the remote's passage
    # the pocket lane on the right edge, closed at the top by the pockets themselves
    t.seg((7.0, 17.5), (7.0, 11.9))
    t.post((7.0, 17.5), 0.22)
    t.seg((7.0, 11.9), (RW, 10.9), k="stand_pocket", h=1.0, e=0.5)
    t.post((7.0, 11.9), 0.2)
    # loose change: three coin targets
    a, b = (6.9, 18.9), (6.0, 21.9)
    for i in range(3):
        q = [(a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f) for f in (i / 3.0, (i + 1) / 3.0)]
        t.seg(q[0], q[1], k="stand_c%d" % i, h=0.9, e=0.6)
        mid = ((q[0][0] + q[1][0]) / 2, (q[0][1] + q[1][1]) / 2)
        t.insert("coin%d" % i, (mid[0] - 0.85, mid[1] + 0.2), 0.3, (1.0, 0.85, 0.25))
    t.post(b, 0.18)
    gold, teal, red = (1.0, 0.8, 0.2), (0.2, 0.85, 0.8), (1.0, 0.3, 0.25)
    t.insert("king", (-2.9, 19.4), 0.7, (0.75, 0.45, 1.0), shape="arrow")
    t.insert("remote", (3.6, 19.3), 0.7, (1.0, 0.25, 0.2), shape="arrow")
    t.insert("zip", (-0.9, 18.5), 0.75, gold, shape="arrow")
    t.insert("sock", (1.8, 18.5), 0.75, red, shape="arrow")
    for i in range(4):
        t.insert("z%d" % i, (-2.1 + i * 0.8, 20.35), 0.27, gold)
    for i in range(3):
        t.insert("s%d" % i, (1.0 + i * 0.8, 20.0), 0.27, red)
    for i, lab in enumerate(("TUN", "?", "LOCK", "JP")):
        t.insert("wp%d" % i, (2.4 + i * 0.95, 22.6), 0.4, (1.0, 0.6, 0.15), lab)
    for i in range(6):
        t.insert("m%d" % i, (C + (i - 2.5) * 1.45, 23.6 + 0.3 * abs(i - 2.5)), 0.55, (1.0, 0.92, 0.6), str(i + 1))
    t.lower_playfield("COUCH", letter_col=(1.0, 0.75, 0.25), extra_pos=(C, 32.0))
    t.captions = [
        ("TAPE", (-8.6, 21.0), 13, (255, 235, 120)), ("KING", (-2.9, 20.6), 12, (225, 190, 255)),
        ("REMOTE", (3.6, 20.5), 11, (255, 190, 180)),
        ("ZIPPER", (-0.9, 17.4), 13, (255, 235, 170)), ("SOCK", (1.8, 17.4), 13, (255, 190, 180)),
        ("BUTTON", (5.5, 21.3), 13, (170, 245, 240)), ("POCKETS", (7.6, 21.0), 11, (255, 235, 200)),
        ("WHIRLPOOL", (3.8, 23.5), 10, (255, 205, 140)), ("MISSIONS", (C, 25.1), 11, (255, 235, 200)),
    ]
    base = "res://assets/tables/cushions/"
    t.extra = {
        "title": ["BETWEEN THE", "CUSHIONS"], "name": "BETWEEN THE CUSHIONS",
        "scoop": [-0.9, 15.75], "scoop_eject": [-0.9, 17.6],
        "theme": {
            "playfield": base + "playfield.jpg", "backglass": base + "backglass.jpg", "backwall": base + "backwall.jpg",
            "env": base + "env.jpg", "sling": base + "sling.jpg", "corner": base + "corner.jpg", "apron": base + "apron.jpg",
            "bumper_model": base + "bumper.glb", "toy": "cushions",
            "music": base + "audio/music.mp3", "audio_dir": base + "audio/",
            "title_color": [1.0, 0.86, 0.3], "title_outline": [0.15, 0.25, 0.5],
            "rubber": [0.95, 0.45, 0.1], "trim": [0.95, 0.8, 0.45], "apron_color": [0.1, 0.18, 0.36],
            "bumper_glow": [1.0, 0.8, 0.35], "beam": [1.0, 0.9, 0.6],
        },
        "text": {"intro": ["BETWEEN THE CUSHIONS", "EVERY COUCH HAS ITS SECRETS"], "letters_done": ["COUCH SPELLED", "EXTRA BALL"],
                 "letters_again": "COUCH SPELLED", "multiball": ["UNDER THE UPHOLSTERY", "MULTIBALL"]},
        "features": {"rules": "cushions"},
        "bc": {"king": [-2.8, 5.9], "remote": [3.5, 7.2], "zip_top": [-0.9, 7.6], "zip_end": [-0.9, 14.2], "sock": [1.8, 14.3],
               "whirl": [whirl[0], whirl[1]], "pip": [-4.2, 26.4], "pocket": [7.8, 13.2], "nozzle": [C, 9.0], "suction": [C, 20.5],
               "lint": [[-2.6, 22.0], [1.6, 24.6], [-5.0, 21.2], [3.6, 25.4]], "tape": [list(q) for q in tape[:6]]},
        "sfx": {},
        "voice": {"butt": "v_butt", "king": "v_king", "ouch": "v_ouch", "crown": "v_crown", "vacuum": "v_vacuum",
                  "store": "v_store", "start": "v_start", "bald": "v_bald"},
    }
    d = A("tables", "cushions")
    out = {"json": os.path.join(d, "table.json"), "dir": d, "raw_dir": os.path.join(d, "raw"),
           "lane_strip": (20, 36, 70, 230), "chevron": (255, 170, 60, 210)}
    return t, out


# ====================================================================== texture
def jewel(r, col, arrow=False):
    """A faceted, glossy lens with a chrome bezel, drawn as its own RGBA tile."""
    n = int(r * 2.9) | 1
    c = n / 2.0
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = (xx - c + 0.5) / r, (yy - c + 0.5) / r
    rr = np.hypot(dx, dy)
    th = np.arctan2(dy, dx)
    if arrow:
        m = Image.new("L", (n, n), 0)
        pts = [(c, c - r * 1.25), (c + r, c + r * 0.55), (c + r * 0.42, c + r * 0.55), (c + r * 0.42, c + r * 1.25),
               (c - r * 0.42, c + r * 1.25), (c - r * 0.42, c + r * 0.55), (c - r, c + r * 0.55)]
        ImageDraw.Draw(m).polygon(pts, fill=255)
        inside = np.asarray(m.filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255.0
        edge = np.asarray(m.filter(ImageFilter.GaussianBlur(r * 0.16)), np.float32) / 255.0
        depth = np.clip((edge - 0.5) * 2.4, 0, 1)
        bez = np.asarray(m.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255.0
    else:
        inside = np.clip((1.0 - rr) * r * 0.9, 0, 1)
        depth = np.clip(1.0 - rr, 0, 1) ** 0.55
        bez = np.clip((1.12 - rr) * r * 0.9, 0, 1)
    facets = 0.5 + 0.5 * np.cos(th * 12.0 + rr * 5.0)
    rings = 0.5 + 0.5 * np.cos(rr * 15.0)
    shade = 0.34 + 0.30 * depth + 0.10 * facets * depth + 0.06 * rings
    shade *= 1.0 - 0.28 * np.clip(dy * 0.8 + 0.2, 0, 1)            # darker toward the player
    spec = np.exp(-(((dx + 0.33) / 0.42) ** 2 + ((dy + 0.48) / 0.2) ** 2)) * 0.6 * inside
    out = np.zeros((n, n, 4), np.float32)
    for i in range(3):
        lens = np.clip(col[i] * shade * 0.78 + 0.05 + spec, 0, 1)
        ring = np.clip(0.82 - 0.5 * (dy * 0.5 + 0.5) + 0.25 * np.cos(th * 2.0 - 1.0), 0.15, 1.0)   # chrome bezel
        out[..., i] = ring * (1 - inside) + lens * inside
    out[..., 3] = bez
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def shadow(mask, dxp, dyp, blur, strength):
    M = np.float32([[1, 0, dxp], [0, 1, dyp]])
    sh = cv2.warpAffine(mask, M, (TW, TH))
    small = cv2.resize(sh, (TW // 4, TH // 4), interpolation=cv2.INTER_AREA)
    small = cv2.GaussianBlur(small, (0, 0), blur / 4.0)
    return cv2.resize(small, (TW, TH), interpolation=cv2.INTER_LINEAR).astype(np.float32) / 255.0 * strength


def render(t, out):
    raw = lambda n: os.path.join(out["raw_dir"], n)
    dst = lambda n: os.path.join(out["dir"], n)
    art = Image.open(raw("playfield_raw.png")).convert("RGB")
    w, h = art.size
    cw = int(h * 0.5)
    art = art.crop(((w - cw) // 2, 0, (w - cw) // 2 + cw, h)).resize((TW, TH), Image.LANCZOS)
    pf = ImageEnhance.Brightness(art).enhance(0.92).convert("RGBA")
    ov = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    # plunger lane strip with chevrons
    d.rectangle([px((RW, 9))[0], px((RW, 9))[1], TW, TH], fill=out["lane_strip"])
    for i in range(14):
        cx, cy = px((9.3, 11 + i * 2))
        d.polygon([(cx - 18, cy + 14), (cx, cy - 10), (cx + 18, cy + 14), (cx + 10, cy + 14), (cx, cy + 2), (cx - 10, cy + 14)],
                  fill=out["chevron"])
    for pts, fill, outline, width in t.underlays:
        d.polygon([px(p) for p in pts], fill=fill)
        d.line([px(p) for p in pts] + [px(pts[0])], fill=outline, width=width, joint="curve")
    for fn in t.decals:
        fn(d, ov)
    for pts, col in t.dark:                      # closed-off areas, so the walls read clearly
        d.polygon([px(p) for p in pts], fill=col)
    for (hc, col) in t.holes:
        sx, sy = px(hc)
        d.ellipse([sx - 42, sy - 42, sx + 42, sy + 42], fill=(0, 0, 0, 255), outline=col + (255,), width=5)
    for b in t.bumpers:
        bx, by = px(b)
        d.ellipse([bx - 74, by - 74, bx + 74, by + 74], fill=(10, 10, 30, 150), outline=(255, 210, 60, 230), width=5)
    for ins in t.inserts:
        x, y = px(ins["p"])
        r = ins["r"] * PPU
        tile = jewel(r, ins["col"], ins.get("shape") == "arrow")
        ov.alpha_composite(tile, (int(x - tile.width / 2), int(y - tile.height / 2)))
        lab = ins.get("label", "")
        if lab:
            size = int(r * (0.62 if "\n" in lab else (1.15 if len(lab) == 1 else (0.85 if len(lab) == 2 else 0.6))))
            d.multiline_text((x, y), lab, font=font("Oswald-Bold", max(12, size)), fill=(255, 255, 255, 255), anchor="mm",
                             align="center", spacing=0, stroke_width=2, stroke_fill=(0, 0, 0, 255))
    for text, p, size, fill in t.captions:
        d.text(px(p), text, font=font("Bungee", size), fill=fill + (255,), anchor="mm", stroke_width=4,
               stroke_fill=(10, 10, 30, 255))
    pf = Image.alpha_composite(pf, ov).convert("RGB")

    # Baked contact shadows: everything standing on the playfield darkens the art
    # beside it, which is most of what makes flat geometry read as solid.
    near = np.zeros((TH, TW), np.uint8)
    for s_ in t.segs:
        if not s_["vis"]:
            continue
        a_, b_ = px(s_["a"]), px(s_["b"])
        cv2.line(near, (int(a_[0]), int(a_[1])), (int(b_[0]), int(b_[1])), 255, 12 if s_["k"] != "gate" else 4, cv2.LINE_AA)
    for c_ in t.circles:
        cx_, cy_ = px(c_["c"])
        cv2.circle(near, (int(cx_), int(cy_)), int(c_["r"] * PPU * (1.12 if c_["k"].startswith("bumper") else 1.0)), 255, -1,
                   cv2.LINE_AA)
    for m in (lambda x: x, mx):
        tri = np.array([px((m(-7.0), 27.3)), px((m(-7.0), 31.5)), px((m(-4.7), 32.75))], np.int32)
        cv2.fillPoly(near, [tri], 255, cv2.LINE_AA)
    far = np.zeros((TH, TW), np.uint8)
    for r_ in t.ramps:
        pts_ = np.array([px((p[0], p[1])) for p in r_["path"]], np.int32)
        cv2.polylines(far, [pts_], False, 255, 62, cv2.LINE_AA)
    sc = t.extra["scoop"]
    sx_, sy_ = px((sc[0], sc[1] + 0.5))
    cv2.circle(far, (int(sx_), int(sy_)), int(2.0 * PPU), 255, -1, cv2.LINE_AA)
    dark = np.clip(shadow(near, 9, 13, 11, 0.62) + shadow(near, 0, 0, 5, 0.25) + shadow(far, 20, 30, 26, 0.34), 0, 0.8)
    arr = np.asarray(pf, np.float32) * (1.0 - dark[..., None])
    Image.fromarray(arr.astype(np.uint8)).save(dst("playfield.jpg"), quality=90)

    # backglass, cropped to the same portrait shape as the screen, and a strip for the back wall
    bg = Image.open(raw("backglass_raw.png")).convert("RGB")
    w, h = bg.size
    ch = int(w * 1024 / 600)
    bg.crop((0, h - ch, w, h)).resize((600, 1024), Image.LANCZOS).save(dst("backglass.jpg"), quality=90)
    if os.path.exists(raw("backwall_raw.png")):
        Image.open(raw("backwall_raw.png")).convert("RGB").resize((1024, 430), Image.LANCZOS).save(dst("backwall.jpg"), quality=88)
    else:
        bg.crop((0, 380, w, 380 + int(w * 0.42))).resize((1024, 430), Image.LANCZOS).save(dst("backwall.jpg"), quality=88)
    if os.path.exists(raw("sling_r_raw.png")):
        Image.open(raw("sling_r_raw.png")).convert("RGB").resize((512, 512), Image.LANCZOS).save(dst("sling_r.jpg"), quality=88)
    # plastics, apron card and the reflection environment used by the chrome parts
    Image.open(raw("sling_raw.png")).convert("RGB").resize((512, 512), Image.LANCZOS).save(dst("sling.jpg"), quality=88)
    Image.open(raw("corner_raw.png")).convert("RGB").resize((512, 512), Image.LANCZOS).save(dst("corner.jpg"), quality=88)
    Image.open(raw("apron_raw.png")).convert("RGB").resize((768, 430), Image.LANCZOS).save(dst("apron.jpg"), quality=90)
    env_src = raw("env_raw.png") if os.path.exists(raw("env_raw.png")) else A("art", "raw", "env_raw.png")
    env = np.asarray(Image.open(env_src).convert("RGB").resize((1024, 512), Image.LANCZOS), np.float32)
    # Chrome only looks like chrome when it has something bright to reflect, so the
    # panorama gets a studio-style glow overhead and a lifted floor.
    v = np.linspace(0.0, 1.0, 512)[:, None, None]
    env = env * 0.75 + 255.0 * (0.16 + 0.72 * np.clip(1.0 - v / 0.55, 0, 1) ** 0.8)
    Image.fromarray(np.clip(env, 0, 255).astype(np.uint8)).save(dst("env.jpg"), quality=90)
    # cut-out standees: each sheet is a 3 x 2 grid of separate figures on a transparent background
    names = {"sprites1.png": ["cow", "tractor", "barn", "mailbox", "chair", "chicken"],
             "sprites2.png": ["wagon", "truck", "bottle", "driller", "football", "ufo"]}
    if t.id == "lastresort":
        names = {"sprites1.png": ["vampire", "werewolf", "mummy", "invisible", "birthday", "bellhop"],
                 "sprites2.png": ["owner", "pianist", "witch", "sock", "duck", "manager"]}
    for sheet, ids in names.items():
        if not os.path.exists(raw(sheet)):
            continue
        im = Image.open(raw(sheet)).convert("RGBA")
        cw_, ch_ = im.width // 3, im.height // 2
        os.makedirs(dst("sprites"), exist_ok=True)
        for i, name in enumerate(ids):
            cell = im.crop(((i % 3) * cw_, (i // 3) * ch_, (i % 3 + 1) * cw_, (i // 3 + 1) * ch_))
            box = cell.split()[3].point(lambda v: 255 if v > 24 else 0).getbbox()
            cell.crop(box).save(os.path.join(dst("sprites"), name + ".png"))
    if t.id == "oklahoma":
        # streaks for the twister's skin: tileable, lighter bands on a transparent-ish ground
        rng = np.random.default_rng(3)
        base_n = rng.uniform(0, 1, (64, 16)).astype(np.float32)
        n = cv2.resize(np.tile(base_n, (2, 2)), (512, 512), interpolation=cv2.INTER_CUBIC)[128:384, 128:384]
        n = cv2.resize(n, (256, 256))
        sh = np.zeros_like(n)
        for y_ in range(256):                       # shear the rows so the bands run diagonally
            sh[y_] = np.roll(n[y_], y_ // 2)
        yy_, xx_ = np.mgrid[0:256, 0:256].astype(np.float32)
        band = 0.5 + 0.5 * np.sin((xx_ + yy_ * 0.5) / 256.0 * 2 * np.pi * 4)       # four winding bands, tileable
        v = np.clip(0.62 * band + 0.55 * (sh - 0.3), 0, 1) ** 1.3
        tw = np.zeros((256, 256, 4), np.uint8)
        tw[..., 0] = 62 + 170 * v
        tw[..., 1] = 34 + 165 * v
        tw[..., 2] = 104 + 151 * v
        tw[..., 3] = 236
        Image.fromarray(tw, "RGBA").save(dst("twister.png"))
        rb = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
        rd = ImageDraw.Draw(rb)
        bands = [(255, 60, 60), (255, 150, 40), (255, 235, 70), (90, 220, 90), (70, 150, 255), (150, 90, 230)]
        for i_, col_ in enumerate(bands):
            r_ = 250 - i_ * 13
            rd.ellipse([256 - r_, 256 - r_, 256 + r_, 256 + r_], fill=col_ + (215,))
        r_ = 250 - len(bands) * 13
        rd.ellipse([256 - r_, 256 - r_, 256 + r_, 256 + r_], fill=(0, 0, 0, 0))
        rb.filter(ImageFilter.GaussianBlur(2.5)).save(dst("rainbow.png"))
    if t.id == "lastresort":
        # brass accordion gate for the elevator doors: a diamond lattice with see-through gaps
        gt = Image.new("RGBA", (128, 512), (0, 0, 0, 0))
        gd = ImageDraw.Draw(gt)
        for k_ in range(-8, 12):
            gd.line([(0, k_ * 64), (128, k_ * 64 + 128)], fill=(235, 190, 90, 255), width=7)
            gd.line([(128, k_ * 64), (0, k_ * 64 + 128)], fill=(205, 160, 70, 255), width=7)
        gd.rectangle([0, 0, 127, 511], outline=(240, 200, 100, 255), width=9)
        gt.save(dst("gate.png"))
        # floor dial: B and 1 to 13 round a half circle
        dl = Image.new("RGBA", (680, 340), (0, 0, 0, 0))
        dd_ = ImageDraw.Draw(dl)
        dd_.pieslice([10, 10, 670, 670], 180, 360, fill=(130, 90, 26, 255))
        dd_.pieslice([24, 24, 656, 656], 180, 360, fill=(246, 238, 216, 255))
        dd_.pieslice([250, 250, 430, 430], 180, 360, fill=(130, 90, 26, 255))
        for i_ in range(14):
            a_ = math.pi - math.pi * i_ / 13.0
            x_, y_ = 340 + math.cos(a_) * 262, 340 - math.sin(a_) * 262
            y_ = min(y_, 318)
            dd_.text((x_, y_), "B" if i_ == 0 else str(i_), font=font("Oswald-Bold", 40 if i_ < 13 else 46),
                     fill=(150, 20, 20, 255) if i_ == 13 else (40, 26, 12, 255), anchor="mm")
        dl.save(dst("dial.png"))
    debug_map(t)


def debug_map(t):
    S = 20
    dbg = Image.new("RGB", (20 * S, 40 * S), (20, 20, 30))
    dd = ImageDraw.Draw(dbg)
    colk = {"wall": (220, 220, 220), "rubber": (255, 80, 80), "gate": (80, 255, 255), "plunger": (120, 120, 120)}
    for s_ in t.segs:
        dd.line([((s_["a"][0] + 10) * S, s_["a"][1] * S), ((s_["b"][0] + 10) * S, s_["b"][1] * S)],
                fill=colk.get(s_["k"], (255, 220, 60)), width=2)
    for c_ in t.circles:
        x, y, r = (c_["c"][0] + 10) * S, c_["c"][1] * S, c_["r"] * S
        dd.ellipse([x - r, y - r, x + r, y + r], outline=(255, 120, 255))
    for s_ in t.sensors:
        x, y, r = (s_["p"][0] + 10) * S, s_["p"][1] * S, s_["r"] * S
        dd.ellipse([x - r, y - r, x + r, y + r], outline=(60, 200, 60))
    for r_ in t.ramps:
        dd.line([((p[0] + 10) * S, p[1] * S) for p in r_["path"]], fill=(90, 140, 255), width=1)
    mv = t.extra.get("features", {}).get("mover")
    if mv:
        dd.line([((p[0] + 10) * S, p[1] * S) for p in mv["path"] + [mv["path"][0]]], fill=(255, 60, 60), width=1)
    os.makedirs(os.path.join(ROOT, "tools", "out"), exist_ok=True)
    dbg.save(os.path.join(ROOT, "tools", "out", "layout_%s.png" % t.id))


def shared_sprites():
    g = np.zeros((128, 128, 4), np.uint8)
    yy, xx = np.mgrid[0:128, 0:128]
    rr = np.hypot(xx - 63.5, yy - 63.5) / 63.5
    g[..., :3] = 255
    g[..., 3] = (np.clip(1.15 - rr, 0, 1) ** 1.6 * 255).astype(np.uint8)
    Image.fromarray(g).save(A("art", "glow.png"))
    s = np.zeros((64, 64, 4), np.uint8)
    yy, xx = np.mgrid[0:64, 0:64]
    rr = np.hypot(xx - 31.5, yy - 31.5) / 31.5
    s[..., 3] = (np.clip(1 - rr, 0, 1) ** 1.2 * 170).astype(np.uint8)
    Image.fromarray(s).save(A("art", "shadow.png"))
    dm = np.zeros((4, 4, 4), np.uint8)
    dm[..., 3] = 150
    dm[1:3, 1:3, 3] = 0
    dm[0, :, 3] = 190
    dm[:, 0, 3] = 190
    Image.fromarray(dm).save(A("art", "dots.png"))


# ====================================================================== sound effects
SR = 22050


def synth_sfx():
    def save(name, x):
        x = np.clip(x, -1, 1)
        fade = min(200, len(x) // 4)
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

    # Sub-bass thumps, layered under the hits for cabinets with a subwoofer. Each is a sine
    # that drops in pitch, like a solenoid slapping wood, with a short attack so it does not click.
    def thump(f0, f1, n, decay, amp):
        tt = t(n)
        f = f1 + (f0 - f1) * np.exp(-tt * 28.0)
        x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-decay * tt)
        x *= np.minimum(1.0, tt / 0.004)
        return x * amp

    save("sub_flip", thump(95, 48, 0.16, 22, 0.95))
    save("sub_sling", thump(110, 52, 0.18, 20, 0.95))
    save("sub_bump", thump(120, 44, 0.26, 14, 1.0))
    save("sub_drop", thump(80, 40, 0.22, 16, 0.9))
    save("sub_knock", thump(140, 36, 0.45, 8, 1.0))


TABLES = {"saucer": saucer_panic, "backrooms": backrooms, "oklahoma": oklahoma, "lastresort": lastresort, "deadair": deadair, "badmedicine": badmedicine, "slingshot": slingshot, "founding": founding, "cushions": cushions}

if __name__ == "__main__":
    want = sys.argv[1:] or list(TABLES)
    shared_sprites()
    synth_sfx()
    for name in want:
        t, out = TABLES[name]()
        os.makedirs(out["dir"], exist_ok=True)
        with open(out["json"], "w") as f:
            json.dump(t.data(), f, separators=(",", ":"))
        print("%s: %d segments, %d circles, %d inserts, %d sensors" % (
            name, len(t.segs), len(t.circles), len(t.inserts), len(t.sensors)))
        if os.path.exists(os.path.join(out["raw_dir"], "playfield_raw.png")):
            render(t, out)
        else:
            debug_map(t)
            print("  (no raw art yet, wrote the layout only)")
