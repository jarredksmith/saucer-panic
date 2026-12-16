# Backbox score display

A 2.8" ESP32 "cheap yellow display" (ESP32-2432S028) in the backbox shows the current table's
artwork with a lamp-board score panel underneath. It follows the game: table changes, score,
ball number, bonus multiplier, messages such as JACKPOT, high score and PRESS START in attract mode.

## How it connects

One USB cable from the display to any USB port on the Pi. The cable powers the display and
carries the scores, so there is no Wi-Fi to set up. `pi/play.sh` starts a small helper
(`pi/backbox_bridge.py`) that passes the game's score lines to the display. The game runs
the same with no display plugged in.

While a display is plugged in, the game drops the score panel from the top of the main screen and
frames the table to use the full height. Messages still drop in at the top for a couple of seconds.
Unplug the display and the score panel comes back. To force it either way, start the game with
`--compact=1` or `--compact=0`.

## Flashing

Flash `saucer-panic-backbox.bin` at address **0x0** (chip: ESP32). This replaces whatever is on
the board now.

## If the picture looks wrong

Press the BOOT button on the back of the board:

- short press: next colour setting (four in all; stop when red, green and blue look right)
- hold for a second: turn the picture upside down

The same from the Pi, with the game closed: `python3 pi/backbox_bridge.py colour` or `... flip`.
The choice is remembered.

## Changing it

- `firmware/` is a PlatformIO project. `src/render.h` holds the screen layout.
- `python3 tools/build_backbox_art.py` rebuilds the pictures (`src/art.h`) from each table's backglass.
  Add new tables to the list at the top of that script, then rebuild and reflash.
- `sim/sim.cpp` runs the same drawing code on a desktop and writes a picture of the screen:
  `g++ -O2 -o sim sim/sim.cpp && printf 'S,0,1,276300,2,3,2360200\n' | ./sim screen.ppm`

## Mounting

Print `cabinet/stl/backbox_display.stl` in place of `backbox.stl`, plus two of `display_clamp.stl`.
See `cabinet/README.md`.
