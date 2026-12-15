# Saucer Panic

An original 3D digital pinball table built for a tabletop cabinet: Raspberry Pi 4 Model B,
a 7" 1024x600 display mounted in portrait, arcade buttons and a zero-delay USB encoder.
The theme is a 1950s B-movie alien invasion in the style of 1990s pinball machines.

![Gameplay](docs/screenshot.png)

Made with Godot 4 (Compatibility renderer; tested on 4.4.1 and 4.8). The playfield and backglass art, the 3D saucer
and pop bumper models, the slingshot, corner and apron art, the reflection map that the chrome
parts mirror, and the music were generated with Higgsfield. Everything else is code.

## Play it on a desktop

1. Install [Godot 4.4 or newer](https://godotengine.org/download) and open this folder as a project.
2. Press F5.

| Action        | Keyboard                 |
|---------------|--------------------------|
| Left flipper  | Left Shift, Z, Left      |
| Right flipper | /, Right, Ctrl           |
| Launch ball   | Enter, Space, Down (hold for power) |
| Start         | 1, S                     |
| Nudge         | X (left), . (right)      |
| Button setup  | M on the title screen    |
| Rotate screen | R                        |
| Fullscreen    | F11                      |
| Quit          | Esc                      |

## Put it on the Raspberry Pi

Use the 64-bit Raspberry Pi OS with desktop.

```
git clone <this repo> ~/saucer-panic
cd ~/saucer-panic
bash pi/install.sh
```

The script downloads Godot for ARM, imports the assets, creates `pi/run.sh` and makes the
game start when the Pi boots to the desktop.

**Screen.** Leave the desktop in its normal landscape mode. On the Pi the game turns itself
90 degrees to fill a sideways panel. If the picture is upside down for the way you mounted
the display, plug in a keyboard and press R until it is right. The choice is saved.

**Buttons.** The encoder shows up as a USB gamepad, and which input is which depends on how
you wired it. On the title screen, hold any button for 3 seconds. The game then asks you
to press each button in turn: left flipper, right flipper, launch, start, nudge left,
nudge right. Wait 10 seconds to skip one you did not wire.

**Speed.** On the Pi the game turns off bloom and anti-aliasing by default. Settings live in
`~/.local/share/godot/app_userdata/Saucer Panic/settings.cfg` (`rotate`, `fullscreen`, `glow`, `fill`).

**Screen shape.** Some 7" 1024x600 panels only accept a 1024x768 signal and squeeze it to fit.
On the Pi the game stretches itself to cover the whole signal (`fill=true`), which comes out
the right shape on such a panel. Set `fill=false` if your picture looks stretched instead.

## Rules

- **Saucer.** Knock down the green shield targets, then shoot the scoop under the saucer for
  a Direct Hit. Clearing all three targets first doubles the hit. Three hits destroy the
  saucer and start 3-ball **Multiball**, where ramps score Jackpots and the scoop scores a
  Super Jackpot. A tougher wave arrives when multiball ends.
- **Rocket ramps.** Alternate left and right ramps within 6 seconds to build combos.
- **E-A-R-T-H.** Every ramp or orbit lights a letter. Spell it for an Extra Ball (once per
  game), then 100,000 each time after.
- **R-A-Y lanes.** Light all three to raise the bonus multiplier, up to 5X. The flippers
  rotate the lit lanes. The flashing lane after a plunge is the Skill Shot.
- **2X targets.** Hit both yellow targets for 25 seconds of double scoring.
- **Orbits and spinner.** The left orbit runs through the spinner.
- Ball save runs for 12 seconds after each launch. Three nudges in a row will tilt.

## How it is built

- `tools/build_table.py` defines the table layout and writes `assets/table.json`, the
  playfield texture with its printed inserts, and the sound effects. Physics, 3D geometry
  and artwork all come from that one layout, so they always line up. Run it again after
  changing the layout or swapping the art.
- `scripts/physics.gd` is a purpose-built pinball solver that runs at 480 steps a second.
- `scripts/table_view.gd` builds the 3D table. `scripts/game.gd` holds the rules.
- Developer checks: `godot --headless --path . -- --sim=600` plays ten minutes with a bot
  and prints a report, and `-- --shots` lists what each flipper can reach.

## Credits

Fonts: Bungee, Oswald and Press Start 2P, under the SIL Open Font License (see `assets/fonts`).
