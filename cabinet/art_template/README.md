# Cabinet artwork template

Print-ready templates for the outside of the tabletop pinball cabinet. Every outline and
hole is computed from the same numbers that build the printed parts, and the script checks
them against the real solids before it writes anything.

Rebuild after changing the cabinet: `python3 tools/build_art_template.py`

## What is here

| File | Use |
|---|---|
| `overview.pdf` / `.png` | All seven panels on one sheet with sizes and hole positions. Start here. |
| `panels/<name>.svg` | Layered vector template, 1:1 in millimetres. Opens in Illustrator, Affinity, Inkscape, Figma. |
| `panels/<name>.pdf` | The same, for print shops. |
| `panels/<name>.png` | The same as a transparent overlay, 12 pixels per millimetre (304.8 dpi). |
| `masks/<name>_mask.png` | White where artwork shows, black where it is cut away. Same pixel size as the panel PNG. |
| `panels.csv` | Every size in millimetres and pixels. |

## The panels

| Panel | Trim size (mm) | PNG size (px) |
|---|---|---|
| side_left, side_right | 240 x 197 | 2928 x 2412 |
| front | 140 x 62 | 1728 x 792 |
| rear | 140 x 92 | 1728 x 1152 |
| deck | 140 x 207.6 | 1728 x 2544 |
| backbox_front | 140 x 109.25 | 1728 x 1368 |
| backbox_top | 140 x 34 | 1728 x 456 |

In every panel file the trim box starts 2 mm (24 px) in from the top-left corner. The
canvas is rounded up to a whole millimetre, so any spare fraction is extra bleed on the
right and bottom.

## The lines

- **Red, solid**: cut line. The panel edge and every hole that goes right through.
- **Magenta**: bleed, 2 mm outside the cut. Run the background out to here.
- **Green, dashed**: safe area, 3 mm inside every cut. Keep lettering and faces inside it.
- **Blue, dotted**: hidden or uneven. The 33 mm button collars sit on top of the artwork
  here, and on the backbox front it marks a 1.5 mm groove in the print around the score display.
- **Orange, dashed**: a joint between two printed parts.

In the SVG each of these is its own group (`guide-cut`, `guide-bleed`, `guide-safe`,
`guide-covered`, `guide-seams`, `notes`), with an empty `ARTWORK-goes-here` group underneath.
Hide or delete the guide groups before printing, or keep `guide-cut` for a cutting machine.

## Notes

- Each panel is drawn as you see it from outside the cabinet. The left and right sides are
  mirror images, so text must be set separately on each.
- The side panels cover the base, the edge of the deck and the side of the backbox in one
  piece. A one-piece decal seals those joints. Cut along the orange lines if you want to be
  able to lift the deck or the backbox off later.
- The deck slopes; its panel is measured along the slope, so it prints flat at the size shown.
- The back of the backbox is open and has no panel. The underside and the legs have none either.
- The cabinet's outside corners are square, so panels meet edge to edge. Trim to the red line.
- 3D prints vary by a few tenths of a millimetre. Measure one printed panel before a large print run.

## All panels on one sheet

`sheets/` holds every panel laid out on a single print sheet, built by
`python3 tools/build_art_sheet.py`:

| File | Sheet | Gap between pieces |
|---|---|---|
| `all_panels_16x20in` | 16 x 20 in (406.4 x 508 mm), 4800 x 6000 px at 300 dpi | 3 mm |
| `all_panels_18x24in` | 18 x 24 in (457.2 x 609.6 mm), 5400 x 7200 px at 300 dpi | 6 mm |

Each comes as SVG, PDF, PNG, a mask PNG and a `_placement.csv` giving every panel's
trim box in millimetres and pixels. The panels need 391 x 405 mm including bleed. The two
sides are mirror images and cannot interlock, so they are stacked and the rear, front and
backbox top sit in the empty corners above them. No panel is turned.
