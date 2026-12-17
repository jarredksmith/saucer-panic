#!/usr/bin/env python3
"""Print templates for the cabinet artwork.

Every outline, hole and seam is computed from the same numbers that build the printed
parts (cabinet/build_cabinet.py), then checked against slices of the real solids.

    pip install manifold3d trimesh shapely cairosvg
    python3 tools/build_art_template.py

Writes cabinet/art_template/:
  panels/<name>.svg .pdf .png   one file per panel, 1:1, trim box plus bleed
  masks/<name>_mask.png         white where artwork shows, black where it is cut away
  overview.pdf .png             every panel on one sheet with dimensions
  panels.csv                    sizes and trim-box positions in mm and pixels
"""
import csv
import math
import os
import sys

import cairosvg
from shapely.geometry import Point, Polygon, box as sbox
from shapely.ops import unary_union

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "cabinet"))
import build_cabinet as cab  # noqa: E402

OUT = os.path.join(ROOT, "cabinet", "art_template")
PX_PER_MM = 12            # 304.8 dpi: one millimetre is exactly 12 pixels
BLEED = 2.0
SAFE = 3.0
BTN_RIM = 33.0            # outside diameter of the button collar that sits on the artwork
TAN = math.tan(cab.ANGLE)
COS = math.cos(cab.ANGLE)
DECK_V = cab.DECK_T / COS           # deck thickness measured straight up
TOP = cab.slope_z(cab.L) + cab.BB_H  # top of the backbox
BB_Y0 = cab.BB_Y0

COL = {"bleed": "#e6007e", "cut": "#e30613", "safe": "#009640", "keep": "#0064c8", "seam": "#f39200", "note": "#333333"}


def circle(x, y, d):
    return Point(x, y).buffer(d / 2.0, 64)


class Panel:
    """Geometry is given in panel millimetres: x to the right, y DOWN, origin at the top-left of the trim box."""

    def __init__(self, name, title, view, w, h, outline=None):
        self.name, self.title, self.view, self.w, self.h = name, title, view, w, h
        self.outline = Polygon(outline) if outline else sbox(0, 0, w, h)
        self.holes = []      # (kind, params, label): cut right through
        self.keep = []       # (kind, params, label): covered by hardware, or a groove in the print
        self.seams = []      # ((x1, y1), (x2, y2), label)
        self.dims = []       # extra notes for the overview

    def hole_circle(self, x, y, d, label):
        self.holes.append(("c", (x, y, d), label))

    def hole_rect(self, x, y, w, h, label):
        self.holes.append(("r", (x, y, w, h), label))

    def keep_circle(self, x, y, d, label):
        self.keep.append(("c", (x, y, d), label))

    def keep_rect(self, x, y, w, h, label):
        self.keep.append(("r", (x, y, w, h), label))

    @staticmethod
    def _geom(item):
        kind, p, _ = item
        return circle(*p) if kind == "c" else sbox(p[0], p[1], p[0] + p[2], p[1] + p[3])

    def hole_union(self):
        return unary_union([self._geom(h) for h in self.holes]) if self.holes else Polygon()

    def printable(self):
        return self.outline.difference(self.hole_union())

    def safe_area(self):
        inner = self.outline.buffer(-SAFE, join_style=2)
        blocked = [self._geom(h).buffer(SAFE, join_style=1) for h in self.holes]
        blocked += [self._geom(k).buffer(1.0) for k in self.keep if k[0] == "c"]
        return inner.difference(unary_union(blocked)) if blocked else inner

    def canvas(self):
        """Canvas in whole millimetres; the trim box starts BLEED in from the top-left."""
        return math.ceil(self.w + 2 * BLEED - 1e-6), math.ceil(self.h + 2 * BLEED - 1e-6)


# ------------------------------------------------------------------ the panels
def side(name, title, left):
    L, zt = cab.L, TOP
    fx = (lambda y: L - y) if left else (lambda y: y)       # seen from outside: front is on the right for the left side
    fz = lambda z: zt - z
    P = lambda y, z: (fx(y), fz(z))
    pts = [P(0, 0), P(L, 0), P(L, zt), P(BB_Y0, zt), P(BB_Y0, cab.slope_z(BB_Y0)), P(0, cab.H_FRONT)]
    p = Panel(name, title, "seen from outside, %s" % ("front of the cabinet on the right" if left else "front of the cabinet on the left"),
              L, zt, pts)
    x, y = P(cab.FLIP_Y, cab.FLIP_Z)
    p.hole_circle(x, y, cab.BTN_HOLE, "flipper button hole %.1f" % cab.BTN_HOLE)
    p.keep_circle(x, y, BTN_RIM, "button collar %.0f" % BTN_RIM)
    p.seams.append((P(0, cab.H_FRONT - DECK_V), P(L, cab.slope_z(L) - DECK_V), "base / deck joint"))
    p.seams.append((P(BB_Y0, cab.slope_z(BB_Y0)), P(L, cab.slope_z(L)), "deck / backbox joint"))
    p.dims = ["base wall %.1f high at the front, %.1f at the back" % (cab.H_FRONT - DECK_V, cab.slope_z(L) - DECK_V),
              "backbox side %.0f wide" % cab.BB_D]
    return p


def front():
    h = cab.H_FRONT
    p = Panel("front", "Front", "seen from the player's position", cab.W, h)
    for sx, label in ((-1, "start"), (1, "launch")):
        x, y = cab.W / 2.0 + sx * cab.FRONT_X, h - cab.FRONT_Z
        p.hole_circle(x, y, cab.BTN_HOLE, "%s button hole %.1f" % (label, cab.BTN_HOLE))
        p.keep_circle(x, y, BTN_RIM, "button collar %.0f" % BTN_RIM)
    p.seams.append(((0, DECK_V), (cab.W, DECK_V), "base / deck joint"))
    return p


def rear():
    h = cab.slope_z(cab.L)
    p = Panel("rear", "Rear of the base", "seen from behind (the backbox above it is open at the back)", cab.W, h)
    fx = lambda x: cab.W / 2.0 - x                     # mirrored: we are looking from behind
    p.hole_rect(fx(45.0) - 7.5, h - 17.0, 15.0, 9.0, "power cable slot")
    for i in range(7):
        p.hole_rect(fx(-36.0 + i * 9.0) - 1.5, h - 66.0, 3.0, 26.0, "cooling slot")
    p.seams.append(((0, DECK_V), (cab.W, DECK_V), "base / deck joint"))
    return p


def deck():
    vis = BB_Y0 / COS                                   # the backbox covers the deck behind this line
    p = Panel("deck", "Deck (around the screen)", "seen from above, front edge at the bottom", cab.W, vis)
    gx, gl = cab.GLASS_W + cab.GLASS_FIT, cab.GLASS_L + cab.GLASS_FIT
    u0 = cab.WINDOW_START + cab.GLASS_L / 2.0 - gl / 2.0
    p.hole_rect(cab.W / 2.0 - gx / 2.0, vis - (u0 + gl), gx, gl, "screen window %.1f x %.1f" % (gx, gl))
    for sx in (-1, 1):
        p.hole_circle(cab.W / 2.0 + sx * cab.POST_X, vis - cab.deck_u(cab.POST_Y[0]), 6.4, "screw head 6.4")
    p.dims = ["border: %.1f at the front, %.1f each side, %.1f at the back" % (u0, (cab.W - gx) / 2.0, vis - u0 - gl)]
    return p


def backbox_front():
    z0 = cab.slope_z(BB_Y0)
    h = TOP - z0
    p = Panel("backbox_front", "Backbox front", "seen from the player's position", cab.W, h)
    cz = TOP - cab.WALL - cab.CYD_TOP_GAP - cab.CYD_PCB_W / 2.0
    ww, wh = cab.CYD_VIEW_L + 2 * cab.CYD_VIEW_FIT, cab.CYD_VIEW_W + 2 * cab.CYD_VIEW_FIT
    grow = 3.2 * 1.0 / 1.6                              # how much the bevel has widened the window at the outer surface
    ow, oh = ww + grow, wh + grow
    p.hole_rect(cab.W / 2.0 - ow / 2.0, TOP - cz - oh / 2.0, ow, oh, "score display window %.1f x %.1f" % (ow, oh))
    for i in range(9):
        p.hole_rect(cab.W / 2.0 - 24.0 + i * 6.0 - 1.2, TOP - (cab.slope_z(cab.L) + 7.0 + 12.0), 2.4, 12.0, "speaker slot")
    p.keep_rect(cab.W / 2.0 - (ww + 18.0) / 2.0, TOP - cz - (wh + 18.0) / 2.0, ww + 18.0, wh + 18.0,
                "groove in the print, 1.5 wide (outer edge)")
    p.keep_rect(cab.W / 2.0 - (ww + 15.0) / 2.0, TOP - cz - (wh + 15.0) / 2.0, ww + 15.0, wh + 15.0,
                "groove (inner edge)")
    p.dims = ["lit screen area inside the window: %.1f x %.1f" % (cab.CYD_VIEW_L, cab.CYD_VIEW_W)]
    return p


def backbox_top():
    p = Panel("backbox_top", "Backbox top", "seen from above, front edge at the bottom", cab.W, cab.BB_D)
    for sx in (-1, 1):
        p.hole_circle(cab.W / 2.0 + sx * cab.POST_X, cab.BB_D - (cab.POST_Y[1] - BB_Y0), 7.0, "screwdriver hole 7.0")
    return p


def all_panels():
    return [side("side_left", "Left side", True), side("side_right", "Right side", False),
            front(), rear(), deck(), backbox_front(), backbox_top()]


# ------------------------------------------------------------------ checks against the real solids
def slab_area(solid, axis, at, t=0.1):
    """Area of the solid in a thin slab across one axis."""
    big = 1000.0
    size = [big, big, big]
    pos = [-big / 2.0, -big / 2.0, -big / 2.0]
    size[axis], pos[axis] = t, at - t / 2.0
    from manifold3d import Manifold
    return (solid ^ Manifold.cube(size).translate(pos)).volume() / t


def verify(panels):
    P = {p.name: p for p in panels}
    base, dk, bb = cab.make_base(), cab.make_deck(), cab.make_backbox_in_place(cyd=True)
    hole = lambda p: p.hole_union().area
    pi = math.pi
    rows = []
    # base, side wall: the template's lower part (below the base / deck joint) minus the button hole
    want = (cab.H_FRONT - DECK_V) * cab.L + TAN * cab.L ** 2 / 2.0 - pi * (cab.BTN_HOLE / 2.0) ** 2
    rows.append(("base side wall", slab_area(base, 0, cab.W / 2.0 - 1.5), want))
    y = 1.5
    want = cab.W * (cab.slope_z(y) - DECK_V) - hole(P["front"])
    rows.append(("base front wall", slab_area(base, 1, y), want))
    y = cab.L - 1.5
    want = cab.W * (cab.slope_z(y) - DECK_V) - hole(P["rear"])
    rows.append(("base rear wall", slab_area(base, 1, y), want))
    # deck as printed: everything the template shows, plus the parts hidden under the backbox
    gx, gl = cab.GLASS_W + cab.GLASS_FIT, cab.GLASS_L + cab.GLASS_FIT
    want = cab.W * cab.DECK_L - gx * gl - 2 * pi * 3.2 ** 2 - 2 * pi * ((cab.CLEAR_M3 + 0.3) / 2.0) ** 2 - 14.0 * 8.0
    rows.append(("deck", slab_area(dk, 2, 0.5), want))
    # backbox front, just inside the outer surface (groove and bevelled window)
    y = BB_Y0 + 0.05
    ww, wh = cab.CYD_VIEW_L + 2 * cab.CYD_VIEW_FIT, cab.CYD_VIEW_W + 2 * cab.CYD_VIEW_FIT
    g = 3.2 * (1.0 - 0.05) / 1.6
    groove = (ww + 18.0) * (wh + 18.0) - (ww + 15.0) * (wh + 15.0)
    want = cab.W * (TOP - cab.slope_z(y)) - (ww + g) * (wh + g) - groove - 9 * 2.4 * 12.0
    rows.append(("backbox front", slab_area(bb, 1, y), want))
    want = cab.W * cab.BB_D - hole(P["backbox_top"])
    rows.append(("backbox top", slab_area(bb, 2, TOP - 1.5), want))
    want = cab.BB_D * (TOP - cab.H_FRONT) - TAN * (cab.L ** 2 - BB_Y0 ** 2) / 2.0
    rows.append(("backbox side", slab_area(bb, 0, cab.W / 2.0 - 1.5), want))
    ok = True
    for name, got, want in rows:
        err = abs(got - want) / want * 100.0
        good = err < 0.05
        ok = ok and good
        print("  %-16s solid %10.2f mm2   template %10.2f mm2   diff %.3f%%  %s" % (name, got, want, err, "ok" if good else "MISMATCH"))
    # spot checks: every hole centre is empty in the solid and the material starts just past its edge
    from manifold3d import Manifold
    probe = lambda s, x, y, z: (s ^ Manifold.cube([0.2, 0.2, 0.2]).translate([x - 0.1, y - 0.1, z - 0.1])).volume() > 1e-6
    r = cab.BTN_HOLE / 2.0
    spots = [
        ("left flipper hole", base, (-cab.W / 2.0 + 1.5, cab.FLIP_Y, cab.FLIP_Z), (-cab.W / 2.0 + 1.5, cab.FLIP_Y + r + 0.4, cab.FLIP_Z)),
        ("right flipper hole", base, (cab.W / 2.0 - 1.5, cab.FLIP_Y, cab.FLIP_Z), (cab.W / 2.0 - 1.5, cab.FLIP_Y, cab.FLIP_Z + r + 0.4)),
        ("start hole", base, (-cab.FRONT_X, 1.5, cab.FRONT_Z), (-cab.FRONT_X - r - 0.4, 1.5, cab.FRONT_Z)),
        ("launch hole", base, (cab.FRONT_X, 1.5, cab.FRONT_Z), (cab.FRONT_X + r + 0.4, 1.5, cab.FRONT_Z)),
        ("power slot", base, (45.0, cab.L - 1.5, 12.5), (45.0 + 7.5 + 0.4, cab.L - 1.5, 12.5)),
        ("score window", bb, (0.0, BB_Y0 + 1.5, TOP - cab.WALL - cab.CYD_TOP_GAP - cab.CYD_PCB_W / 2.0),
         (ww / 2.0 + 0.4, BB_Y0 + 1.5, TOP - cab.WALL - cab.CYD_TOP_GAP - cab.CYD_PCB_W / 2.0)),
    ]
    for name, solid, inside, outside in spots:
        good = (not probe(solid, *inside)) and probe(solid, *outside)
        ok = ok and good
        print("  %-16s centre empty, edge solid: %s" % (name, "ok" if good else "MISMATCH"))
    return ok


# ------------------------------------------------------------------ drawing
def path_of(geom):
    polys = [geom] if geom.geom_type == "Polygon" else list(getattr(geom, "geoms", []))
    d = []
    for poly in polys:
        if poly.is_empty:
            continue
        for ring in [poly.exterior] + list(poly.interiors):
            c = list(ring.coords)
            d.append("M" + " L".join("%.3f,%.3f" % (x, y) for x, y in c[:-1]) + " Z")
    return " ".join(d)


def shape_svg(item, style):
    kind, p, _ = item
    if kind == "c":
        return '<circle cx="%.3f" cy="%.3f" r="%.3f" %s/>' % (p[0], p[1], p[2] / 2.0, style)
    return '<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" %s/>' % (p[0], p[1], p[2], p[3], style)


def guides(p, lw=0.2, notes=True):
    """SVG for one panel's guide layers, in panel millimetres."""
    s = []
    st = lambda c, w=lw, dash=None: 'fill="none" stroke="%s" stroke-width="%.2f"%s' % (
        c, w, ' stroke-dasharray="%s"' % dash if dash else "")
    s.append('<g id="guide-bleed"><path d="%s" %s/></g>' % (path_of(p.outline.buffer(BLEED, join_style=2)), st(COL["bleed"])))
    s.append('<g id="guide-safe"><path d="%s" %s/></g>' % (path_of(p.safe_area()), st(COL["safe"], lw, "1.2,0.8")))
    seams = "".join('<line x1="%.3f" y1="%.3f" x2="%.3f" y2="%.3f" %s/>' % (a[0], a[1], b[0], b[1], st(COL["seam"], lw, "3,1.2"))
                    for a, b, _ in p.seams)
    s.append('<g id="guide-seams">%s</g>' % seams)
    s.append('<g id="guide-covered">%s</g>' % "".join(shape_svg(k, st(COL["keep"], lw, "0.6,0.6")) for k in p.keep))
    cut = '<path d="%s" %s/>' % (path_of(p.outline), st(COL["cut"], lw * 1.25))
    cut += "".join(shape_svg(h, st(COL["cut"], lw * 1.25)) for h in p.holes)
    s.append('<g id="guide-cut">%s</g>' % cut)
    if notes:
        s.append('<g id="notes" font-family="DejaVu Sans" font-size="2.6" fill="%s"><text x="%.2f" y="%.2f">%s: %s</text></g>'
                 % (COL["note"], SAFE + 1.0, p.h - SAFE - 1.2, p.title.upper(), p.view))
    return "\n".join(s)


def panel_svg(p):
    cw, ch = p.canvas()
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%dmm" height="%dmm" viewBox="0 0 %d %d">\n'
            '<title>%s artwork template, 1:1, millimetres. Trim box starts %.0f mm in from the top-left.</title>\n'
            '<g id="ARTWORK-goes-here"></g>\n<g id="guides" transform="translate(%.1f,%.1f)">\n%s\n</g>\n</svg>\n'
            % (cw, ch, cw, ch, p.title, BLEED, BLEED, BLEED, guides(p)))


def mask_svg(p):
    cw, ch = p.canvas()
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%dmm" height="%dmm" viewBox="0 0 %d %d">'
            '<rect width="%d" height="%d" fill="#000"/><g transform="translate(%.1f,%.1f)">'
            '<path d="%s" fill="#fff" fill-rule="evenodd"/></g></svg>'
            % (cw, ch, cw, ch, cw, ch, BLEED, BLEED, path_of(p.printable())))


def dim_h(x0, x1, y, text, up=True):
    t = y - 1.6 if up else y + 4.2
    return ('<g stroke="#555" stroke-width="0.25" fill="none"><line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/>'
            '<line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/><line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/></g>'
            '<text x="%.2f" y="%.2f" text-anchor="middle" font-size="3.4" fill="#222">%s</text>'
            % (x0, y, x1, y, x0, y - 1.5, x0, y + 1.5, x1, y - 1.5, x1, y + 1.5, (x0 + x1) / 2.0, t, text))


def dim_v(x, y0, y1, text):
    return ('<g stroke="#555" stroke-width="0.25" fill="none"><line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/>'
            '<line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/><line x1="%.2f" y1="%.2f" x2="%.2f" y2="%.2f"/></g>'
            '<text transform="translate(%.2f,%.2f) rotate(-90)" text-anchor="middle" font-size="3.4" fill="#222">%s</text>'
            % (x, y0, x, y1, x - 1.5, y0, x + 1.5, y0, x - 1.5, y1, x + 1.5, y1, x - 1.8, (y0 + y1) / 2.0, text))


def overview_svg(panels):
    P = {p.name: p for p in panels}
    place = {"side_left": (22, 44), "side_right": (292, 44), "deck": (562, 44),
             "front": (22, 304), "rear": (192, 304), "backbox_front": (362, 304), "backbox_top": (562, 304)}
    sw, sh = 724, 480
    s = ['<svg xmlns="http://www.w3.org/2000/svg" width="%dmm" height="%dmm" viewBox="0 0 %d %d" font-family="DejaVu Sans">' % (sw, sh, sw, sh),
         '<rect width="%d" height="%d" fill="#fff"/>' % (sw, sh),
         '<text x="22" y="14" font-size="7" font-weight="bold" fill="#111">Tabletop pinball cabinet: artwork template</text>',
         '<text x="22" y="21" font-size="3.6" fill="#444">Scale 1:1, all sizes in millimetres. Each panel is drawn as you see it from outside the cabinet.</text>']
    for name, (ox, oy) in place.items():
        p = P[name]
        s.append('<g transform="translate(%d,%d)">' % (ox, oy))
        s.append('<path d="%s" fill="#f3f1ea" fill-rule="evenodd"/>' % path_of(p.printable()))
        s.append(guides(p, lw=0.3, notes=False))
        s.append('<text x="0" y="-9" font-size="4.6" font-weight="bold" fill="#111">%s</text>' % p.title)
        s.append('<text x="0" y="-4.6" font-size="2.9" fill="#555">%s</text>' % p.view)
        s.append(dim_h(0, p.w, p.h + 7, "%.1f" % p.w, up=False))
        s.append(dim_v(-6, 0, p.h, "%.1f" % p.h))
        ty = p.h + 17
        seen = []
        for kind, prm, label in p.holes + p.keep:
            if label in seen:
                continue
            seen.append(label)
            if kind == "c":
                pos = "centre %.1f from the left, %.1f from the top" % (prm[0], prm[1])
            else:
                pos = "%.1f from the left, %.1f from the top, %.1f x %.1f" % prm
            n = sum(1 for h in p.holes + p.keep if h[2] == label)
            s.append('<text x="0" y="%.1f" font-size="2.9" fill="#222">%s%s: %s</text>' % (
                ty, label, " (x%d, first one)" % n if n > 1 and kind == "r" else "", pos))
            ty += 4.2
        for line in p.dims:
            s.append('<text x="0" y="%.1f" font-size="2.9" fill="#222">%s</text>' % (ty, line))
            ty += 4.2
        s.append("</g>")
    lx, ly = 562, 378
    s.append('<text x="%d" y="%d" font-size="4.2" font-weight="bold" fill="#111">Key</text>' % (lx, ly))
    key = [("cut", None, "Cut line: panel edge and holes"), ("bleed", None, "Bleed: run the artwork out to here (%.0f mm)" % BLEED),
           ("safe", "1.2,0.8", "Safe area: keep text and faces inside (%.0f mm)" % SAFE),
           ("keep", "0.6,0.6", "Covered by a button collar, or a groove in the print"),
           ("seam", "3,1.2", "Joint between two printed parts")]
    for i, (c, dash, text) in enumerate(key):
        y = ly + 8 + i * 6.5
        s.append('<line x1="%d" y1="%.1f" x2="%d" y2="%.1f" stroke="%s" stroke-width="0.6"%s/>' % (
            lx, y, lx + 16, y, COL[c], ' stroke-dasharray="%s"' % dash if dash else ""))
        s.append('<text x="%d" y="%.1f" font-size="3.1" fill="#222">%s</text>' % (lx + 20, y + 1.1, text))
    notes = ["PNG files are %d pixels per millimetre (%.1f dpi)." % (PX_PER_MM, PX_PER_MM * 25.4),
             "In each panel file the trim box starts %.0f mm (%d px) in from the top-left." % (BLEED, BLEED * PX_PER_MM),
             "The side panels cover the base, the deck edge and the backbox side",
             "in one piece. Cut along the joint lines if the parts must come apart.",
             "The back of the backbox is open, so it has no panel."]
    for i, t in enumerate(notes):
        s.append('<text x="%d" y="%.1f" font-size="3.1" fill="#222">%s</text>' % (lx, ly + 48 + i * 5.2, t))
    s.append("</svg>")
    return "\n".join(s)


def main():
    panels = all_panels()
    print("Checking the template against the printed parts:")
    if not verify(panels):
        sys.exit("The template does not match the solids. Nothing written.")
    for sub in ("panels", "masks"):
        os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    rows = []
    for p in panels:
        cw, ch = p.canvas()
        svg = panel_svg(p)
        base = os.path.join(OUT, "panels", p.name)
        open(base + ".svg", "w").write(svg)
        cairosvg.svg2pdf(bytestring=svg.encode(), write_to=base + ".pdf")
        cairosvg.svg2png(bytestring=svg.encode(), write_to=base + ".png", output_width=cw * PX_PER_MM, output_height=ch * PX_PER_MM)
        cairosvg.svg2png(bytestring=mask_svg(p).encode(), write_to=os.path.join(OUT, "masks", p.name + "_mask.png"),
                         output_width=cw * PX_PER_MM, output_height=ch * PX_PER_MM)
        rows.append([p.name, p.title, "%.2f" % p.w, "%.2f" % p.h, cw, ch, cw * PX_PER_MM, ch * PX_PER_MM,
                     int(BLEED * PX_PER_MM), int(BLEED * PX_PER_MM), "%.1f" % (p.w * PX_PER_MM), "%.1f" % (p.h * PX_PER_MM)])
        print("  %-14s trim %6.2f x %6.2f mm   file %4d x %4d px" % (p.name, p.w, p.h, cw * PX_PER_MM, ch * PX_PER_MM))
    with open(os.path.join(OUT, "panels.csv"), "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["file", "panel", "trim_w_mm", "trim_h_mm", "canvas_w_mm", "canvas_h_mm", "png_w_px", "png_h_px",
                     "trim_left_px", "trim_top_px", "trim_w_px", "trim_h_px"])
        wr.writerows(rows)
    ov = overview_svg(panels)
    open(os.path.join(OUT, "overview.svg"), "w").write(ov)
    cairosvg.svg2pdf(bytestring=ov.encode(), write_to=os.path.join(OUT, "overview.pdf"))
    cairosvg.svg2png(bytestring=ov.encode(), write_to=os.path.join(OUT, "overview.png"), output_width=724 * 4)


if __name__ == "__main__":
    main()
