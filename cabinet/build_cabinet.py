#!/usr/bin/env python3
"""Parametric tabletop pinball cabinet for Saucer Panic.

Builds four printable parts as STL files (all fit a 256 mm bed):
  base.stl     the tub: floor, walls, button holes, Pi standoffs, corner posts
  deck.stl     the sloped top with the display window (prints top-face down)
  backbox.stl  the upright head that holds the printed art (prints face down)
  leg.stl      one leg, print four

Change the numbers in the PARAMETERS block and run again:
    pip install manifold3d trimesh
    python3 cabinet/build_cabinet.py
Units are millimetres. X is across the cabinet, Y runs front to back, Z is up.
"""
import math
import os

import numpy as np
import trimesh
from manifold3d import Manifold

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "stl")

# ------------------------------------------------------------------ PARAMETERS
# display (portrait: short side across the cabinet)
GLASS_W = 100.0          # glass, short side
GLASS_L = 165.0          # glass, long side
HOLE_W = 115.0           # mounting holes, across the short side
HOLE_L = 155.0           # mounting holes, along the long side
GLASS_ABOVE_EARS = 10.0  # how far the glass face stands above the mounting ears (measured)
GLASS_FIT = 0.6          # clearance added to the window, each way

# buttons
BTN_HOLE = 28.4          # 28 mm threaded barrel plus clearance
BTN_DEPTH = 44.0         # how far a button reaches into the case

# body
W = 140.0                # outside width
L = 240.0                # outside length
H_FRONT = 62.0           # outside height at the front
H_REAR = 92.0            # outside height at the rear
WALL = 3.0
FLOOR = 3.0
DECK_T = 3.0
WINDOW_START = 38.0      # distance from the front edge to the glass, measured along the slope

# backbox
BB_H = 105.0
BB_D = 34.0
BB_FACE = 2.4
ART_W, ART_H, ART_RECESS = 124.0, 78.0, 0.8

# hardware
# backbox score display: ESP32-2432S028 "cheap yellow display" (optional)
CYD_PCB_L, CYD_PCB_W = 86.0, 50.0     # circuit board, long and short side
CYD_VIEW_L, CYD_VIEW_W = 57.6, 43.2   # lit part of the screen
CYD_VIEW_FIT = 0.5                    # window is this much bigger than the lit area, each way
CYD_SLIDE = 2.0                       # room to slide the board sideways while lining the picture up
CYD_BOSS_H = 5.0                      # height of the clamp bosses; just under the screen-plus-board thickness
CYD_TOP_GAP = 8.0                     # board's top edge below the inside of the roof

PILOT_M3 = 2.7           # M3 screw cutting its own thread into the plastic
CLEAR_M3 = 3.5
PILOT_M25 = 2.2          # Raspberry Pi standoffs
LEG_H = 24.0

ANGLE = math.atan2(H_REAR - H_FRONT, L)
SEG = 64


# ------------------------------------------------------------------ helpers
def box(sx, sy, sz, x=0.0, y=0.0, z=0.0):
    """Box centred on x, starting at y and z."""
    return Manifold.cube([sx, sy, sz]).translate([x - sx / 2.0, y, z])


def cyl_z(d, h, x, y, z=0.0, d2=None):
    r2 = (d2 if d2 is not None else d) / 2.0
    return Manifold.cylinder(h, d / 2.0, r2, SEG).translate([x, y, z])


def cyl_x(d, h, x, y, z):
    return Manifold.cylinder(h, d / 2.0, d / 2.0, SEG).rotate([0, 90, 0]).translate([x, y, z])


def cyl_y(d, h, x, y, z):
    return Manifold.cylinder(h, d / 2.0, d / 2.0, SEG).rotate([-90, 0, 0]).translate([x, y, z])


def union(parts):
    out = parts[0]
    for p in parts[1:]:
        out = out + p
    return out


def under_slope(m, lift=0.0):
    """Keep the part of a solid that lies below the sloped deck plane."""
    n = [0.0, math.sin(ANGLE), -math.cos(ANGLE)]
    return m.trim_by_plane(n, -(H_FRONT + lift) * math.cos(ANGLE))


def above_slope(m, lift=0.0):
    n = [0.0, -math.sin(ANGLE), math.cos(ANGLE)]
    return m.trim_by_plane(n, (H_FRONT + lift) * math.cos(ANGLE))


def slope_z(y):
    return H_FRONT + y * math.tan(ANGLE)


def save(m, name):
    mesh = m.to_mesh()
    tm = trimesh.Trimesh(vertices=np.asarray(mesh.vert_properties)[:, :3], faces=np.asarray(mesh.tri_verts))
    os.makedirs(OUT, exist_ok=True)
    tm.export(os.path.join(OUT, name))
    ext = tm.extents
    print("%-12s %6.1f x %6.1f x %6.1f mm   watertight=%s   volume=%.0f cm3" % (
        name, ext[0], ext[1], ext[2], tm.is_watertight, tm.volume / 1000.0))
    return tm


# positions shared between parts
POST = 8.0                                   # corner post size
POST_X = W / 2.0 - WALL - POST / 2.0
POST_Y = [WALL + POST / 2.0, L - WALL - POST / 2.0]
FLIP_Y, FLIP_Z = 76.0, 30.0                  # flipper buttons, on the sides
FRONT_X, FRONT_Z = 36.0, 31.0                # start (left) and launch (right), on the front
LEG_POS = [(sx * 54.0, y) for sx in (-1, 1) for y in (20.0, L - 20.0)]


# ------------------------------------------------------------------ base tub
def make_base():
    outer = box(W, L, H_REAR + 5)
    inner = box(W - 2 * WALL, L - 2 * WALL, H_REAR + 10, y=WALL, z=FLOOR)
    tub = outer - inner
    adds = []
    for sx in (-1, 1):
        for py in POST_Y:
            adds.append(box(POST, POST, H_REAR + 5, x=sx * POST_X, y=py - POST / 2.0, z=FLOOR - 0.01))
    # Raspberry Pi 4 standoffs: 58 x 49 mm hole pattern, board lying across the cabinet
    pi_x0, pi_y0 = -42.5, 150.0
    pi_holes = [(pi_x0 + 3.5 + dx, pi_y0 + 3.5 + dy) for dx in (0.0, 58.0) for dy in (0.0, 49.0)]
    for (hx, hy) in pi_holes:
        adds.append(cyl_z(7.0, 5.0, hx, hy, FLOOR - 0.01))
    tub = union([tub] + adds)
    tub = under_slope(tub, lift=-DECK_T / math.cos(ANGLE))   # the deck sits on the rim

    cuts = []
    for sx in (-1, 1):
        cuts.append(cyl_x(BTN_HOLE, WALL + 2, sx * (W / 2.0) - (WALL + 1 if sx > 0 else 1), FLIP_Y, FLIP_Z))
        cuts.append(cyl_y(BTN_HOLE, WALL + 2, sx * FRONT_X, -1.0, FRONT_Z))
        for py in POST_Y:
            cuts.append(cyl_z(PILOT_M3, 16.0, sx * POST_X, py, slope_z(py) - DECK_T - 16.0 - 1.0 + 3.0))
    for (hx, hy) in pi_holes:
        cuts.append(cyl_z(PILOT_M25, 8.0, hx, hy, FLOOR + 0.5))
    for (lx, ly) in LEG_POS:
        cuts.append(cyl_z(CLEAR_M3, FLOOR + 2, lx, ly, -1.0))
    # power cable slot and cooling slots in the rear wall, more slots in the floor under the Pi
    cuts.append(box(15.0, WALL + 2, 9.0, x=45.0, y=L - WALL - 1, z=8.0))
    for i in range(7):
        cuts.append(box(3.0, WALL + 2, 26.0, x=-36.0 + i * 9.0, y=L - WALL - 1, z=40.0))
    for i in range(8):
        cuts.append(box(40.0, 3.0, FLOOR + 2, x=0.0, y=158.0 + i * 6.5, z=-1.0))
    return tub - union(cuts)


# ------------------------------------------------------------------ deck
DECK_L = L / math.cos(ANGLE)


def deck_u(y):
    """Distance along the slope for a point that is y behind the front of the base."""
    return y / math.cos(ANGLE)


def make_deck():
    """Modelled as it prints: the outside face is on the bed (z = 0), the inside faces up."""
    plate = box(W, DECK_L, DECK_T)
    gx = GLASS_W + GLASS_FIT
    gl = GLASS_L + GLASS_FIT
    win_c = WINDOW_START + GLASS_L / 2.0
    boss_h = max(GLASS_ABOVE_EARS - DECK_T, 0.0)
    adds, cuts = [], []
    for sx in (-1, 1):
        for sl in (-1, 1):
            bx, bu = sx * HOLE_W / 2.0, win_c + sl * HOLE_L / 2.0
            if boss_h > 0.05:
                adds.append(cyl_z(8.0, boss_h + 0.01, bx, bu, DECK_T - 0.01))
            cuts.append(cyl_z(PILOT_M3, boss_h + DECK_T - 1.0, bx, bu, 1.0))
        for py in POST_Y:
            cuts.append(cyl_z(CLEAR_M3 + 0.3, DECK_T + 2, sx * POST_X, deck_u(py), -1.0))
    # screw heads for the front pair sit in a shallow counterbore on the outside face
    for sx in (-1, 1):
        cuts.append(cyl_z(6.4, 1.6, sx * POST_X, deck_u(POST_Y[0]), -0.01))
    cuts.append(box(gx, gl, DECK_T + 2, y=win_c - gl / 2.0, z=-1.0))
    # cable pass-through into the backbox for a speaker
    cuts.append(box(14.0, 8.0, DECK_T + 2, x=0.0, y=deck_u(L - 20.0) - 4.0, z=-1.0))
    return union([plate] + adds) - union(cuts)


def deck_in_place(deck):
    """Move the printed deck into its assembled position on the base."""
    m = deck.mirror([0, 0, 1]).translate([0, 0, DECK_T])        # outside face up
    m = m.rotate([math.degrees(ANGLE), 0, 0])
    return m.translate([0, 0, H_FRONT - DECK_T / math.cos(ANGLE)])


# ------------------------------------------------------------------ backbox
BB_Y0 = L - BB_D            # front face of the backbox


def make_backbox_in_place(cyd=False):
    z0 = H_FRONT - 2.0
    top = slope_z(L) + BB_H
    shell = box(W, BB_D, top - z0, y=BB_Y0, z=z0)
    cavity = box(W - 2 * WALL, BB_D - BB_FACE + 1, top - z0 - WALL, y=BB_Y0 + BB_FACE, z=z0 - 1)
    body = shell - cavity
    # a solid foot so the screws have something to clamp
    foot = box(W, BB_D, 30.0, y=BB_Y0, z=slope_z(BB_Y0) - 1.0)
    foot = under_slope(foot, lift=4.0 / math.cos(ANGLE)) - box(W - 40.0, BB_D - BB_FACE - 6.0, 40.0, y=BB_Y0 + BB_FACE + 6.0,
                                                               z=slope_z(BB_Y0) - 2.0)
    body = above_slope(body + foot)
    cuts = []
    art_z = top - WALL - 6.0 - ART_H
    if not cyd:
        cuts.append(box(ART_W, ART_RECESS + 1, ART_H, y=BB_Y0 - 1.0, z=art_z))
    else:
        cz = top - WALL - CYD_TOP_GAP - CYD_PCB_W / 2.0          # centre of the screen
        ww, wh = CYD_VIEW_L + 2 * CYD_VIEW_FIT, CYD_VIEW_W + 2 * CYD_VIEW_FIT
        # window, widening toward the front so the edge does not shade the picture
        inner = box(ww, 0.01, wh, y=BB_Y0 + BB_FACE + 0.5, z=cz - wh / 2.0)
        mid = box(ww, 0.01, wh, y=BB_Y0 + 1.0, z=cz - wh / 2.0)
        outer = box(ww + 3.2, 0.01, wh + 3.2, y=BB_Y0 - 0.6, z=cz - wh / 2.0 - 1.6)
        cuts.append(Manifold.batch_hull([inner, mid]))
        cuts.append(Manifold.batch_hull([mid, outer]))
        # a shallow frame line around the window, for looks
        frame = box(ww + 18.0, 0.5 + 1.0, wh + 18.0, y=BB_Y0 - 1.0, z=cz - wh / 2.0 - 9.0) \
            - box(ww + 15.0, 3.0, wh + 15.0, y=BB_Y0 - 1.5, z=cz - wh / 2.0 - 7.5)
        cuts.append(frame)
        bx = CYD_PCB_L / 2.0 + CYD_SLIDE + 4.0                    # bosses sit just past the ends of the board
        for sx in (-1, 1):
            for sz in (-1, 1):
                body = body + cyl_y(8.0, CYD_BOSS_H + 0.2, sx * bx, BB_Y0 + BB_FACE - 0.2, cz + sz * 12.0)
                cuts.append(cyl_y(PILOT_M3, CYD_BOSS_H + BB_FACE - 1.0, sx * bx, BB_Y0 + 1.0 + 0.01, cz + sz * 12.0))
    for i in range(9):                                            # speaker grille
        cuts.append(box(2.4, BB_FACE + 2, 12.0, x=-24.0 + i * 6.0, y=BB_Y0 - 1.0, z=slope_z(L) + 7.0))
    for sx in (-1, 1):
        py = POST_Y[1]
        cuts.append(cyl_z(CLEAR_M3 + 0.3, 40.0, sx * POST_X, py, slope_z(py) - 5.0))        # screw into the base
        cuts.append(cyl_z(7.0, 200.0, sx * POST_X, py, slope_z(py) + 4.0 / math.cos(ANGLE)))  # driver access from above
    cuts.append(box(14.0, 9.0, 12.0, x=0.0, y=L - 24.5, z=slope_z(L - 20.0) - 2.0))          # speaker cable
    return body - union(cuts)


def make_cyd_clamp():
    """Flat bar that holds one end of the display board. Two needed."""
    bar = box(18.0, 34.0, 3.0, x=0.0, y=-17.0)
    holes = [cyl_z(CLEAR_M3, 5.0, 4.0, sy * 12.0, -1.0) for sy in (-1, 1)]
    return bar - union(holes)


def cyd_solid(top):
    """The display board, screen, parts on its back and a USB plug below it, for the clash check."""
    cz = top - WALL - CYD_TOP_GAP - CYD_PCB_W / 2.0
    y = BB_Y0 + BB_FACE
    return union([
        box(70.0, 4.6, CYD_PCB_W, y=y, z=cz - CYD_PCB_W / 2.0),                       # screen
        box(CYD_PCB_L + 2 * CYD_SLIDE, 1.6 + 8.0, CYD_PCB_W, y=y + 4.6, z=cz - CYD_PCB_W / 2.0),   # board and parts
        box(CYD_PCB_L, 8.0, 34.0, y=y + 6.2, z=cz - CYD_PCB_W / 2.0 - 34.0),          # plug and cable bend below
    ])


def backbox_for_print(bb):
    return bb.rotate([90, 0, 0]).translate([0, 0, -BB_Y0])   # front face down on the bed


# ------------------------------------------------------------------ leg
def make_leg():
    """Printed wide end down. The wide end goes against the floor of the base."""
    leg = Manifold.cylinder(LEG_H, 9.0, 5.5, 4).rotate([0, 0, 45])
    return leg - cyl_z(PILOT_M3, 14.0, 0, 0, -1.0)


def main():
    base = make_base()
    deck = make_deck()
    bb = make_backbox_in_place()
    leg = make_leg()
    save(base, "base.stl")
    save(deck, "deck.stl")
    save(backbox_for_print(bb), "backbox.stl")
    bb_cyd = make_backbox_in_place(cyd=True)
    save(backbox_for_print(bb_cyd), "backbox_display.stl")
    save(make_cyd_clamp(), "display_clamp.stl")
    top = slope_z(L) + BB_H
    cyd = cyd_solid(top)
    for name, other in (("backbox", bb_cyd), ("deck", deck_in_place(deck)), ("base", base)):
        v = (cyd ^ other).volume()
        if v > 1.0:
            print("CLASH: backbox display and the %s overlap by %.0f mm3" % (name, v))
    whole_cyd = union([base, deck_in_place(deck), bb_cyd] + [leg.mirror([0, 0, 1]).translate([lx, ly, 0]) for (lx, ly) in LEG_POS])
    save(whole_cyd.translate([0, 0, LEG_H]), "assembled_preview_display.stl")
    save(leg, "leg.stl")
    # the assembled model, for checking and for pictures
    parts = [base, deck_in_place(deck), bb]
    for (lx, ly) in LEG_POS:
        parts.append(leg.mirror([0, 0, 1]).translate([lx, ly, 0]))
    whole = union(parts)
    save(whole.translate([0, 0, LEG_H]), "assembled_preview.stl")
    # interference checks between the printed parts and the things they hold
    barrel = 28.0
    solids = {
        "left flipper": cyl_x(barrel, BTN_DEPTH, -W / 2.0, FLIP_Y, FLIP_Z),
        "right flipper": cyl_x(barrel, BTN_DEPTH, W / 2.0 - BTN_DEPTH, FLIP_Y, FLIP_Z),
        "start": cyl_y(barrel, BTN_DEPTH, -FRONT_X, 0.0, FRONT_Z),
        "launch": cyl_y(barrel, BTN_DEPTH, FRONT_X, 0.0, FRONT_Z),
    }
    win_c = WINDOW_START + GLASS_L / 2.0
    disp = box(HOLE_W + 8.0, GLASS_L + 2.0, 12.0, y=win_c - GLASS_L / 2.0 - 1.0, z=DECK_T)   # 12 mm thick display stack
    disp = deck_in_place(disp.mirror([0, 0, 1]).translate([0, 0, DECK_T + 12.0 + DECK_T]))
    solids["display"] = disp
    solids["pi"] = box(85.0, 56.0, 22.0, x=0.0, y=150.0, z=FLOOR + 5.0)
    names = list(solids)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            v = (solids[a] ^ solids[b]).volume()
            if v > 1.0:
                print("CLASH: %s and %s overlap by %.0f mm3" % (a, b, v))
    walls = base - union([cyl_x(BTN_HOLE, W + 2, -W / 2.0 - 1, FLIP_Y, FLIP_Z)])
    for n in ("display", "pi"):
        v = (solids[n] ^ walls).volume()
        if v > 1.0:
            print("CLASH: %s and the base overlap by %.0f mm3" % (n, v))
    print("slope %.1f degrees, deck %.1f mm long" % (math.degrees(ANGLE), DECK_L))


if __name__ == "__main__":
    main()
