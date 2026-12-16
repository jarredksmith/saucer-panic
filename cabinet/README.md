# Cabinet

A 3D-printable tabletop cabinet for Saucer Panic, sized for a Bambu P1S (256 mm bed).

![Preview](preview.png)

| Part | File | Print orientation | Qty |
|------|------|-------------------|-----|
| Base | `stl/base.stl` | Floor on the bed, as exported | 1 |
| Deck | `stl/deck.stl` | Outside face on the bed, as exported | 1 |
| Backbox | `stl/backbox.stl` | Front face on the bed, as exported | 1 |
| Leg | `stl/leg.stl` (one leg) or `stl/legs_x4.stl` (all four on one plate) | Wide end on the bed, as exported | 4 |

No supports are needed. 0.2 mm layers, 3 walls, 15% infill is plenty.

## Hardware

- 4 x M3x6 screws: display ears to the deck bosses
- 2 x M3x10 screws: front of the deck into the base posts
- 2 x M3x16 screws: backbox through the deck into the rear base posts
- 4 x M3x10 screws: legs, driven from inside the base floor
- 4 x M2.5x6 screws: Raspberry Pi to its standoffs

The M3 screws cut their own thread in the printed holes.

## Assembly

1. Screw the four legs on from inside the base.
2. Fit the two front buttons (start left, launch right) and the two side flipper buttons, then wire them to the encoder.
3. Screw the Pi to its standoffs. Its power cable leaves through the slot in the rear wall.
4. Screw the display to the underside of the deck, glass showing through the window.
5. Lay the deck on the base and fit the two front screws.
6. Stand the backbox on the rear of the deck and drive the two long screws down through the access holes in its top.
7. Glue a 124 x 78 mm print of the backglass art into the recess.

## Changing it

Every dimension is a named number at the top of `build_cabinet.py`. Edit, then run
`python3 cabinet/build_cabinet.py`. `GLASS_ABOVE_EARS` is the one to measure on your own display:
it sets how tall the display bosses are, so that the glass ends up flush with the deck.

## Optional: score display in the backbox

For a 2.8" ESP32 "cheap yellow display" (86 x 50 mm board). See `backbox/README.md` for the firmware.

| Part | File | Print orientation | Qty |
|---|---|---|---|
| Backbox with display window | `stl/backbox_display.stl` (replaces `backbox.stl`) | Front face on the bed, as exported | 1 |
| Display clamp | `stl/display_clamp.stl` (one) or `stl/display_clamps_x2.stl` (both on one plate) | Flat | 2 |

Extra hardware: 4 x M3x8 screws.

1. Lay the backbox face down. Put the display in screen-down so the picture shows through the window, with the USB sockets on the edge toward the bottom of the backbox.
2. Lay a clamp across each short end of the board, the long side of the clamp over the board, and drive two screws through it into the bosses. Before the last turn, slide the board until the lit picture is centred in the window (there is 2 mm of play each way). Snug is enough; do not bow the board.
3. Run the USB cable down through the cable slot with the speaker lead and plug it into the Pi.

The window is sized for the lit part of the screen (57.6 x 43.2 mm) and assumes it sits near the middle of the board. The bosses are 5 mm tall, a little less than the thickness of screen plus board, so the clamps press the board down. If your board is loose under the clamps, add a strip of foam tape.
