#!/usr/bin/env python3
"""All seven cabinet artwork panels nested on one print sheet.

    python3 tools/build_art_sheet.py

Writes cabinet/art_template/sheets/: an SVG, PDF, 300 dpi PNG, mask PNG and a placement
table for each sheet size. The side panels are stacked and the smaller panels sit in the empty corners above them.
"""
import csv
import os
import sys

import cairosvg
from shapely import affinity
from shapely.ops import unary_union

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_art_template as t  # noqa: E402

OUT = os.path.join(t.OUT, "sheets")
SHEETS = [("16x20in", 16 * 25.4, 20 * 25.4, 3.0), ("18x24in", 18 * 25.4, 24 * 25.4, 6.0)]   # name, w, h, gap between pieces
DPI = 300


def layout(sw, sh, gap):
    """The two sides are mirror images, so they cannot interlock. They are stacked, and the
    empty corner above each sloping body holds smaller panels."""
    P = {p.name: p for p in t.all_panels()}
    step = 2 * t.BLEED + gap
    L, H, W = t.cab.L, t.TOP, t.cab.W
    total_w, total_h = L + step + W, 2 * H + step
    ox, oy = (sw - total_w) / 2.0, (sh - total_h) / 2.0
    y2 = oy + H + step
    places = [
        ("side_left", ox, oy, 0),
        ("rear", ox + L - W, oy, 0),                                   # in the corner above the left side's body
        ("side_right", ox, y2, 0),
        ("backbox_top", ox, y2, 0),                                    # in the corner above the right side's body
        ("front", ox, y2 + P["backbox_top"].h + step, 0),
        ("deck", ox + L + step, oy, 0),
        ("backbox_front", ox + L + step, oy + P["deck"].h + step, 0),
    ]
    return P, places, (total_w + 2 * t.BLEED, total_h + 2 * t.BLEED)


def placed(p, x, y, rot, geom):
    g = affinity.rotate(geom, rot, origin=(p.w / 2.0, p.h / 2.0)) if rot else geom
    return affinity.translate(g, x, y)


def tf(p, x, y, rot):
    return "translate(%.3f,%.3f)%s" % (x, y, " rotate(180,%.3f,%.3f)" % (p.w / 2.0, p.h / 2.0) if rot else "")


def build(name, sw, sh, gap):
    P, places, used = layout(sw, sh, gap)
    # checks: nothing overlaps, everything is on the sheet
    bleeds = [placed(P[n], x, y, r, P[n].outline.buffer(t.BLEED, join_style=2)) for n, x, y, r in places]
    for i in range(len(bleeds)):
        for j in range(i + 1, len(bleeds)):
            assert bleeds[i].distance(bleeds[j]) >= gap - 0.6, (places[i][0], places[j][0], bleeds[i].distance(bleeds[j]))
    b = unary_union(bleeds).bounds
    margin = min(b[0], b[1], sw - b[2], sh - b[3])
    assert margin > 2.0, "does not fit: margin %.1f" % margin
    head = '<svg xmlns="http://www.w3.org/2000/svg" width="%.2fmm" height="%.2fmm" viewBox="0 0 %.2f %.2f">' % (sw, sh, sw, sh)
    body = ['<title>Cabinet artwork, all panels, %s, 1:1 in millimetres</title>' % name, '<g id="ARTWORK-goes-here"></g>']
    for n, x, y, r in places:
        body.append('<g id="%s" transform="%s">%s</g>' % (n, tf(P[n], x, y, r), t.guides(P[n])))
    svg = head + "\n".join(body) + "</svg>"
    mask = head + '<rect width="%.2f" height="%.2f" fill="#000"/>' % (sw, sh) + "".join(
        '<path transform="%s" d="%s" fill="#fff" fill-rule="evenodd"/>' % (tf(P[n], x, y, r), t.path_of(P[n].printable()))
        for n, x, y, r in places) + "</svg>"
    os.makedirs(OUT, exist_ok=True)
    base = os.path.join(OUT, "all_panels_" + name)
    pw, ph = round(sw / 25.4 * DPI), round(sh / 25.4 * DPI)
    open(base + ".svg", "w").write(svg)
    cairosvg.svg2pdf(bytestring=svg.encode(), write_to=base + ".pdf")
    cairosvg.svg2png(bytestring=svg.encode(), write_to=base + ".png", output_width=pw, output_height=ph)
    cairosvg.svg2png(bytestring=mask.encode(), write_to=base + "_mask.png", output_width=pw, output_height=ph)
    with open(base + "_placement.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["panel", "trim_left_mm", "trim_top_mm", "trim_w_mm", "trim_h_mm", "turned_deg", "trim_left_px", "trim_top_px", "trim_w_px", "trim_h_px"])
        k = DPI / 25.4
        for n, x, y, r in places:
            bb = placed(P[n], x, y, r, P[n].outline).bounds
            wr.writerow([n, "%.2f" % bb[0], "%.2f" % bb[1], "%.2f" % (bb[2] - bb[0]), "%.2f" % (bb[3] - bb[1]), r,
                         "%.1f" % (bb[0] * k), "%.1f" % (bb[1] * k), "%.1f" % ((bb[2] - bb[0]) * k), "%.1f" % ((bb[3] - bb[1]) * k)])
    print("%-8s sheet %.1f x %.1f mm, %d x %d px. Panels with bleed use %.1f x %.1f mm; %.1f mm between pieces; %.1f mm smallest margin"
          % (name, sw, sh, pw, ph, used[0], used[1], gap, margin))


if __name__ == "__main__":
    for s in SHEETS:
        build(*s)
