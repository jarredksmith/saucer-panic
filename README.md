# Saucer Panic and The Backrooms

Two original 3D digital pinball tables built for a tabletop cabinet: Raspberry Pi 4 Model B,
a 7" display mounted in portrait, arcade buttons and a zero-delay USB encoder.

| Saucer Panic | The Backrooms | Lights out |
|---|---|---|
| ![Saucer Panic](docs/screenshot.png) | ![The Backrooms](docs/backrooms.png) | ![Lights out](docs/backrooms_lights_out.png) |

Made with Godot 4 (Compatibility renderer; tested on 4.4.1 and 4.8). The art, the 3D saucer and
bumper models, the reflection maps the chrome parts mirror, the music, and the Backrooms sound
effects and voice lines were generated with Higgsfield and ElevenLabs. Everything else is code.

**Choosing a table.** On the title screen the flippers flip through the tables and Start begins.

**Camera views.** During a game, press Start (or V) to cycle three views: classic tilt, straight
top-down with the whole table in view, and a low player's-eye view. The choice is saved.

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
| Rules, high scores, stats | Hold Start for 3 seconds on the title screen (or G) |
| Change table  | Flippers on the title screen (or T) |
| Change view   | Start during a game (or V) |
| Quit to title | Hold Start and Launch together for 2 seconds |
| Shut the machine down | On the title screen, hold both flipper buttons for 3 seconds |
| Rotate screen | R                        |
| Fullscreen    | F11                      |
| Quit          | Esc                      |

### Subwoofer thumps

Flippers, slingshots, bumpers, drop targets, the plunger and jackpots each fire a short
sub-bass thump (mostly below 120 Hz) under their normal sound. Set the strength with
`pi/run.sh --bass=1.5` (0 to 2, remembered; 0 turns them off).

### Picture quality

The 3D picture is smoothed with 4x MSAA. On a desktop it is also rendered at the size it is
shown; a Raspberry Pi keeps the native 600x1024 render size. The game watches
its own frame rate: if the machine cannot keep up it steps the quality down by itself and
remembers the step that worked. To choose by hand instead (also remembered):

```
pi/run.sh --aa=2 --scale=1     # lighter
pi/run.sh --aa=0 --scale=1     # fastest
pi/run.sh --auto               # let the game choose again, starting from the best
```

Add `--fps` to show the frame rate in the corner of the screen and in the terminal.

The parts of a table that never move (playfield, walls, rails, posts, cabinet, ramps, and
anything else the game sees standing still) are drawn once into a picture, fully lit and
smoothed, and reused every frame. That is what lets a Raspberry Pi 4 keep up. `--nobake` turns
it off. `--bench` and `--parts` time the drawing and print a table.

## Put it on the Raspberry Pi

Use the 64-bit Raspberry Pi OS with desktop.

```
git clone <this repo> ~/saucer-panic
cd ~/saucer-panic
bash pi/install.sh
```

The script downloads Godot for ARM, creates `pi/run.sh` and makes the
game start when the Pi boots to the desktop.

**Screen.** Leave the desktop in its normal landscape mode. On the Pi the game turns itself
90 degrees to fill a sideways panel. If the picture is upside down for the way you mounted
the display, plug in a keyboard and press R until it is right. The choice is saved.

**Buttons.** The encoder shows up as a USB gamepad, and which input is which depends on how
you wired it. On the title screen, hold any button except Start for 3 seconds (Launch is the easy one). The game then asks you
to press each button in turn: left flipper, right flipper, launch, start, nudge left,
nudge right. Wait 10 seconds to skip one you did not wire.

**Speed.** On the Pi the game turns off bloom and anti-aliasing by default. Settings live in
`~/.local/share/godot/app_userdata/Saucer Panic/settings.cfg` (`rotate`, `fullscreen`, `glow`, `fill`).

**Screen shape.** Some 7" 1024x600 panels only accept a 1024x768 signal and squeeze it to fit.
On the Pi the game stretches itself to cover the whole signal (`fill=true`), which comes out
the right shape on such a panel. Set `fill=false` if your picture looks stretched instead.

## Rules: Saucer Panic

- **Saucer.** Knock down the green shield targets, then shoot the scoop under the saucer for
  a Direct Hit. Clearing all three targets first doubles the hit. Three hits destroy the
  saucer and start 3-ball **Multiball**, where ramps score Jackpots and the scoop scores a
  Super Jackpot. A tougher wave arrives when multiball ends.
- **Quick Multiball**: every 4th ramp shot adds a second ball (on The Backrooms the noclip
  hole counts too). Ramps score Jackpots until you are back to one ball.
- **Rocket ramps.** Alternate left and right ramps within 6 seconds to build combos.
- **E-A-R-T-H.** Every ramp or orbit lights a letter. Spell it for an Extra Ball (once per
  game), then 100,000 each time after.
- **R-A-Y lanes.** Light all three to raise the bonus multiplier, up to 5X. The flippers
  rotate the lit lanes. The flashing lane after a plunge is the Skill Shot.
- **2X targets.** Hit both yellow targets for 25 seconds of double scoring.
- **Orbits and spinner.** The left orbit runs through the spinner.
- Ball save runs for 12 seconds after each launch. There is no tilt penalty.

## Rules: The Backrooms

- **Exit.** Three doors guard the exit on the right. Knock doors down and shoot the exit to
  escape a level. The third escape starts **Multiball**, and you come back a level deeper.
- **Noclip.** The hole in the middle drops the ball out of reality and back in through the
  top lanes. Each noclip lights a letter.
- **It.** A shadow wanders the middle of the table. Hitting it scores 15,000 and throws the
  ball. It moves faster in the dark and during multiball.
- **Lights out.** Hit both light switches (the OFF targets) and the table goes dark for 25
  seconds: only the lamps and a glow around the ball remain, scoring is doubled, and the
  shadow is worth triple.
- **Vent.** The left ramp crawls back to the left flipper. Repeat it within 6 seconds for combos.
- **A-L-O-N-E.** Ramps, orbits and noclips light letters. Spell it for an Extra Ball.
- **R-U-N lanes**, and ball save work as on Saucer Panic.

## Rules: OKLAHOMA! Tornado Alley

A road trip across a miniature Oklahoma with a twister growing in the middle of it.

- **The twister** (centre bay): any progress elsewhere lights it. Each lit shot raises it one
  EF level, and every level adds 20% to all scores and darkens the sky.
- **Six missions**, in any order. Each one lights a city on the state map and adds a bonus multiplier.
  - **Route 66** (side ramp, shot from the upper flipper): each shot covers 2 of the 6 stops.
    The sixth starts 30 seconds of highway jackpots.
  - **Black Gold** (left bay): drop O-I-L to start the pumpjack, then shoot the bay. The third
    shot is a gusher and a 2-ball multiball.
  - **Blue Whale** (right bay): a ball lock. It swallows two balls and keeps them; the third
    makes it spit all three back for Whale Multiball.
  - **Land Run** (right ramp): 5 shots stake a claim and start 30 seconds of Land Rush.
  - **Bison** (bumpers): 30 hits start a 25-second stampede at 5X.
  - **Bedlam** (targets, upper left, shot from the upper flipper): 10 yards a hit, 100 yards is a touchdown. Then the right
    orbit kicks the extra point. Two touchdowns win it.
- **Left orbit** collects whatever flavour the soda bottle is showing. Either orbit moves the
  storm chaser; three moves intercept the storm.
- **Top lanes**: the flashing one after a launch is the Panhandle skill shot. Both lanes light 2X scoring.
- **Upper flipper** (left side, on the left button): everything that drops out of the upper
  playfield rolls down the roof, through the left alley and onto it.
- **Storm cellar** (captive ball, far right): knock the captive ball to light the Lucky
  Horseshoe kickback. A lit right outlane fires the ball back into play. The saloon slingshot
  can also earn it.
- **Tornado Alley Loop**: up the left orbit, round the top and down the right side.
- **Slingshots**: the fair on the left hands out prizes.
- **EF5: THE BIG ONE**: with all six missions done, a lit shot at EF4 starts the wizard mode.
  Four balls, six rescues (one at each mission), then the twister for the Eye of the Storm.

Left out of the brief for now: the gas-pump plunger gauge, and some of the
hidden jokes. The launch skill shot has two tiers, not three.

## Rules: The Last Resort

You are the night manager of a haunted Art Deco hotel. Survive until sunrise.

- **Six jobs**, in any order. Each earns a golden room key and moves the hotel clock on an hour.
  The later it gets, the stranger the hotel: flickering lights, drifting ghosts, a changing mood.
  - **Room Service** (left ramp): 5 deliveries, then 30 seconds of Room Service Rush.
  - **Housekeeping** (side ramp, shot from the upper flipper): 4 messes, then Do Not Disturb (2X scoring, 30 seconds).
  - **Possessed Luggage** (left bay): drop B-A-G to open it. It is a ball lock: it keeps two
    balls, and the third releases all three for Excess Baggage multiball.
  - **Laboratory** (jar bumpers): 30 hits for IT'S ALIVE multiball.
  - **Phantom Lounge** (piano keys, upper right): hit the lit key 6 times, then Piano Panic.
  - **Reception Bell** (target on the front desk, centre right): 13 rings summon The Owner; 3 more beat him.
- **The elevator** (centre bay) rides to a random floor, B to 12. Most floors help a job along;
  now and then it gets stuck.
- **Upper flipper** (right side, on the right button): the upper playfield drains down the
  roof, through the right alley and onto it. It shoots the piano keys and the Housekeeping ramp.
- **Laundry chute** (captive ball, far left): knock the captive ball to light the kickback.
  A lit left outlane fires the ball back into play. It starts every game lit.
- **Grand Tour Loop**: up the left orbit, round the top and down the right side.
- **The bath** (left orbit): 3 loops overflow it for Bubble Trouble jackpots.
- **3:00 AM, The Witching Hour**: the third key starts a 3-ball multiball.
- **Floor 13**: with all six keys the elevator opens on 13. Four balls, six portals to close
  (one at each job), then 13 rings of the golden bell, then the elevator for Late Checkout.
  Progress is kept if you have to come back for a second try.
- **Reviews**: the guests rate your shift at the end of the game, and the stars are worth a bonus.

Left out of the brief for now: separate missions for each of the 13 floors, the swinging
chandelier, moving portraits and opening corridor doors.

## Rules: Dead Air

It is 1957 and you are the overnight operator of a haunted broadcast station. Your host is
Eddie Static, the ghost in the television.

Dead Air has a layout of its own. A horseshoe loop fills the centre: up one leg, round the top
and back down the other leg to the opposite flipper. The television sits inside it. One long
ramp on the right crosses the whole table and comes back to the left flipper. There is no
upper flipper, so every main shot is made from the bottom two.

- **Ghost Recording.** The red **REC** loop (the horseshoe, from either side) records the next
  six seconds of that ball. The green **PLAY** ramp (right) replays the newest tape as a
  glowing ghost ball. The ghost scores on everything it touches while your real ball stays
  under your control. Up to three tapes are kept (lamps T1 to T3).
- **Synchronized Shot**: make the same kind of shot as a ghost (loop or ramp, an orbit, a
  target) within two seconds of it for 1,000,000.
- **Rewind.** You start with one. Knock down the three Ghost Callers (the angled drop targets
  on the left), or call in on the microphone five times, to earn another (two at most, lamps
  RW). When the ball drains, the last three seconds run backwards and you get another go.
- **The television** (inside the horseshoe, straight up the middle) starts the next channel's
  program. A program stays on until you finish it, even across balls. Each is worth 5,000,000.
  - 02 Midnight Matinee: hit the lit bumper (the monster's weak point moves) 4 times.
  - 03 Graveyard Shift: 15 target hits; a ghost ball's hits count triple.
  - 05 Attack from Marsden: 2 loops or ramps.
  - 07 The Weather Report: 2 orbits. Every orbit calls lightning onto the tower.
  - 09 Dial M for Midnight: the microphone, then a loop or ramp, then the television.
  - 11 Cartoon Catastrophe: 8 slingshot bounces.
- **Broadcast Interruption** (3 balls): knocking down the Ghost Callers opens the tape vault in
  the television. It keeps two balls and the third lets all three out. One flashing shot is a
  10,000,000 jackpot.
- **Ghost Orchestra**: with three tapes stored, the television plays all three at once on a
  loop beside two live balls.
- **Signal Overload** (6 balls): bumpers and orbits charge the radio tower. When it is full,
  six balls come out and every loop or ramp raises the playfield multiplier, up to 6X.
- **The transmitter gap** beside the Ghost Callers is the way up to the bumpers.
  **ON and AIR** top lanes together give 2X scoring. **Kickback** on the left outlane starts
  lit and is relit by the Ghost Callers.
- **Channel 13, Dead Air**: with all six programs done the television goes dark. You have 90
  seconds and cannot lose a ball: restore power (8 bumper hits), charge the tower (an orbit),
  release the tapes (PLAY ramp), knock down the three Ghost Callers, then shoot the
  television for the 100,000,000 Final Broadcast. Progress is kept for a second try.

Left out of the brief for now: channel surfing (programs that reshape the playfield), tape
splicing, possession events, and sound playing backwards during a rewind.

## Rules: Bad Medicine

Rattlesnake, Arizona, 1974. You are the apprentice of Dr. Vincent V. Viper, whose miracle
tonic cures everything, just never how you expect.

- **Mix your own medicine.** Four shots each add an ingredient to the bottles on the wagon:
  **Snake Venom** (left orbit, or the Venom ramp off the upper flipper for a double dose),
  **Cactus Juice** (right orbit), **Moonshine** (right ramp) and **Miracle Dust** (the wagon,
  centre bay). Every three make a prescription worth 1,000,000 plus a bonus for bumper hits.
- **20 recipes.** What a prescription does comes from what went into it: venom brings ramp
  jackpots, cactus juice makes the ball grow or adds balls, moonshine tips the room from side
  to side, miracle dust brings resurrections and multipliers. Three of a kind are the big ones:
  Rattlesnake Rampage, Giant Ball, Drunken Multiball and Resurrection.
- **The prescription book.** Each recipe you find for the first time pays 500,000 and stays
  found between games and after power-off. The end of the game shows how many of 20 you have.
- **Giant Ball.** The ball swells to 1.6 times its size. It is too big to drain or to fit the
  outlanes. Shoot the antidote (left bay) to end any effect early for 500,000.
- **Side effects.** Every prescription also rolls one: long flippers, a moment of reversed
  gravity, jumpy bumpers that score triple, a ball that splits on the next bumper, or none.
- **Six townsfolk.** Hit a resident's target (three drop targets, three standups for the upper
  flipper) to put them in the waiting room. The next prescription treats whoever has waited
  longest, with an unfortunate cure and 2,500,000.
- **Dr. Viper's deal.** Every third visit to the wagon he holds the ball and offers a deal:
  left flipper for a safe 500,000, right flipper for the mystery tonic (an extra ball, 5X
  scoring, a resurrection, utter chaos, or tap water).
- **Resurrection.** With one in hand (lamps RIP, two at most) a drained ball comes back.
- **Cash box** (right bay): every prescription sold adds to it; shoot it to collect.
  **Kickback** on the right outlane, lit by the captive ball.
- **THE FDA IS HERE!** With all six treated, shoot the wagon. Four balls, 90 seconds, nobody
  lost: a drop target, five bumper hits, a ramp, the cash box, an orbit, then the wagon to
  escape for 50,000,000. Progress is kept for a second try.

Left out of the brief for now: the X-ray layer under the playfield, wandering bumpers, the
giant hand, magnetic balls, a second pair of flippers, and a playfield change for each patient.

## Rules: Slingshot

Nine worlds. One ball. No brakes. The ball is your spacecraft and the solar system is one
continuous trip, from Earth orbit out past Pluto.

Slingshot has a layout of its own: the middle of the table is an open **gravity well** with a
planet floating over it, and there are no inner orbit walls, so a ball sent up the left side
rides the outer arch right round the top. The planet's gravity really does bend the ball.

- **Orbital capture.** A ball that enters the well at speed is caught in orbit round the
  planet and speeds up with every lap. **Left flipper** tightens the orbit, **right flipper**
  widens it, **both together** fire the thrusters and let go. Every lap scores, more each time.
  Let go and the ball is flung along its path: a gravitational slingshot.
- **Orbital decay.** An orbit only lasts so long, then spirals in to an emergency landing.
  **Fuel** from the ramps keeps the next orbit alive longer.
- **Missions and transfers.** Every world has a short mission. Finish it and the transfer
  window opens: a lit arc turning round the well. Get into orbit (the orange **Hyperdrive**
  ramp on the left drops the ball straight in) and let go while the ball is inside the arc to
  slingshot to the next world. Let go outside it and the ball just flies back into play.
- **The trip is saved.** A new game picks up at the world the last game reached, after power-off
  too. (Set `RESUME` to false at the top of `scripts/rules_slingshot.gd` to always start at Earth.)
- **Gravity Assist** (right ramp, it wraps the planet): back-to-back shots build orbital
  velocity up to 5X, which multiplies laps and transfers.
- **The twelve stops**
  - Earth: deploy 3 satellites (the targets beside the well).
  - The Moon: low gravity. 5 bumper hits.
  - Mercury: 3 ramps or orbit laps. Solar flares come more often here.
  - Venus: thick air slows the ball in the upper half and the target lamps are dark. 3 targets.
  - Mars: a dust storm dims the table. 2 ruins (left orbit or the corner drop targets).
  - The Asteroid Belt: five asteroids block the middle of the table. Smash them all.
  - Jupiter: a huge gravity field bends every shot. Free the four moons with orbit laps or
    drop targets for 5-ball **Galilean Multiball**.
  - Saturn: three ring tracks in the well. Do a lap in each (steer with the flippers) for
    3-ball **Ringworld Multiball**.
  - Uranus: gravity pulls sideways, and swaps sides every 12 seconds. 2 ramps or left orbits.
  - Neptune: the Great Dark Spot roams the lower table and pulls the ball in. Dive in twice.
  - Pluto: the lights go out, with a pool of light round the ball. 3 targets.
  - Interstellar space: the finale.
- **Solar flares**: every minute or so (or by completing the S-U-N lanes) a wave of light
  sweeps up the table, throws every ball upward and gives 2X scoring.
- **Wormholes** (Mars, Neptune, the finale and the whole second system): a ball sent up either
  side channel comes out high on the other side at the same speed.
- **Time dilation**: knock down all four corner drop targets and the balls move at half speed
  for ten seconds while the flippers stay at full speed.
- **Satellites**: every three hits on the right-hand target bank builds one (three at most).
  Each multiplies orbit laps and adds fuel at the start of every ball.
- **Upper flipper** on the right fires across the top of the well at the corner drop targets.
- **Beyond the Heliopause**: 120 seconds, two balls, nobody lost. Make five gravity assists
  (orbit, and let go inside the arc), then one more to leave the solar system for 100,000,000.
  That unlocks the **second solar system** for good: new names, new colours, different
  gravity on every world, and wormholes everywhere.

Changed from the brief because the engine has one flat playfield: Mars has no second table
underneath, Uranus turns gravity sideways without rotating the playfield, and Saturn's rings
are orbit tracks inside the well. The cabinet nudge is not used (the kid-friendly no-tilt
setting stays), and the backglass visor does not change with the destination.

## Rules: Founding Fathers

**Stop the Presses!** Built to the rule sheet as written. Three balls, one to four players.
You are an apprentice on the night shift; a silver ball has jammed the press and scrambled the
dates in tomorrow's paper. Franklin hosts.

- **Players.** During the first player's first ball, each tap of **Start** adds a player (up
  to four). Players take turns ball by ball and each keeps their own progress.
- **The First Edition.** The amber **VOTE** ramp lights JUL 2 and feeds the right flipper.
  **PRINT** lights JUL 4, holds the ball two seconds for the front page, and ejects toward the
  left flipper. The blue **SIGN** ramp lights AUG 2, rings the bell and launches two more
  balls. 100,000 for each correct shot; an out-of-order shot earns 10,000 and flashes the next
  shot. Progress carries between balls.
- **Extra! Extra!** Three-ball multiball. Either ramp inks the press, PRINT issues a batch of
  50 copies for 250,000, and four batches light the bell loop for a million. It ends when one
  ball remains.
- **The Committee of Five.** Five seats: left bank (Adams), VOTE (Franklin), PRINT
  (Jefferson, with the callout that he wrote the draft for the committee), SIGN (Sherman),
  right bank (Livingston). With all five seated, PRINT again for 500,000.
- **The Baltimore Edition.** Clear both banks, every target. The first reveals Mary Katharine
  Goddard, the second Baltimore. PRINT reveals her January 1777 broadside and the signers'
  names fill the backglass (the backbox display) until you ring the bell for 1,000,000.
- **Stop the Presses!** Follows straight on. The date sequence again in 30 seconds with no
  shot hints. A garbled headline shows until the right shot turns it into the real story. A
  miss costs time only. Win 1,776,000 and the illustrated front page. Retry via the bell.
- **Copy Desk.** Between balls: two choices for six seconds. Left or right flipper chooses,
  both skip. A correct answer doubles the next made shot. The answer is always shown and
  spoken. No penalty for skipping.
- **Tilt warning.** "Easy! That's movable type!" plays on hard nudging. Nudging needs nudge
  buttons or keys; the four-button cabinet has none.

Not in the rule sheet, so chosen here: a miss in Stop the Presses! costs 4 seconds
(`MISS_SECS` in `scripts/rules_founding.gd`); after a win the paper starts again from the
First Edition at the same scores; and the bumpers, slingshots, INK lanes, orbits, PRESS lanes
and end-of-ball bonus score as they do on the other tables.

## Rules: Between the Cushions

Table nine. You are Pip, a mouse explorer inside the family couch. King Fluffington III, a purple
dust bunny, has stolen the television remote. Built from the designer's brief; the brief gives the
toys, missions, store items and finale but no numbers, so every figure below is this build's
choice and is a constant at the top of `scripts/rules_cushions.gd`.

- **King Fluffington III** (top left, two targets): each hit costs him stuffing. Eight hits knock
  his crown off for 2,000,000; he is back after 45 seconds. He throws a lint ball onto the table
  now and then (25,000 to clear it). His eyes follow the ball.
- **The Great Zipper** (centre hole): four shots open it over the town underneath and start
  **Under the Upholstery Multiball**: three balls plus any held by chewing gum or the lock; the
  zipper is the jackpot (500,000, more with the rubber band and the jackpot accelerator).
- **The Sock Monster** (hole beside the zipper): chews the ball and spits it out of one of three
  places. Feed it three for 750,000 and a smaller sock monster.
- **The Measuring Tape Ramp** (left): any ramp adds 2 inches; a second ramp within 10 seconds adds
  4. Twelve inches starts **Going the Distance**, 30 seconds of ramps from 250,000 rising by 50,000.
- **The Button Whirlpool** (right ramp): the ball drops into one of four holes: secret underground
  passage (100,000 and out through the zipper), mystery treasure (5 coins, 250,000, a ball save or
  4 inches of tape), multiball lock (holds the ball, up to two) or jackpot accelerator (+250,000 to
  the jackpot). The hole is chosen by a cycle you cannot see unless you own the flashlight.
- **Loose Change and the General Store**: three targets on the right pay a coin each. With enough
  coins for something, the zipper opens the store. Flippers choose, Start or Launch buys, both
  flippers (or 14 seconds) leaves. Paper clip grappling hook 5 (one outlane rescue), rubber band 6
  (jackpot multiplier up), bottle cap shield 3 (ball save 20 seconds), flashlight 3 (shows the
  whirlpool hole), chewing gum 5 (holds a ball for multiball), matchbox car 4 (ramps score double).
- **Somebody's Sitting Down**: at random, every two to three and a half minutes. After a warning
  the couch squeezes for 15 seconds: the button bumpers sink, the zipper and tape ramp close and
  coins fall out of pockets. Keep a ball alive to the end for 1,000,000.
- **Missions** (start one at the pocket lane target, 1,000,000 each): The Great Pretzel Heist
  (pocket lane three times), Operation Teddy Bear (button ramp twice, then the zipper), The
  Missing Left Sock (tape ramp, then the Sock Monster), Jurassic Pocket (three ramps), The Fortune
  Beneath (six loose change hits, then the zipper), Battle of Button Hill (fifteen button hits,
  then the King).
- **The Vacuum Cleaner**: after six missions, hit the remote. Five balls and the vacuum pulls at
  them. Rescue everyone (Sock Monster, pocket lane, tape ramp, zipper), secure the treasure
  (finish the loose change targets), then hit the remote's power button for 50,000,000. The King
  goes bald. Drain down to one ball first and the remote lights again for another try.

## Rules guide, high scores and stats

On the title screen a tap of **Start** begins a game, and holding Start by itself for 3 seconds
opens the guide for the table that is showing. The flippers turn the pages and Start closes it.

- **Rules.** How to play, then that table's rules. The words live in `tools/guide_text.py`;
  run it after editing to rewrite `assets/guide.json`.
- **High scores.** The top five for each table, with initials. After a game, anyone who made
  the board picks three letters with the flippers and confirms each with Start (or Launch).
  A best score from before the board existed is kept and shown as `---`.
- **Stats.** Games played, best score and longest ball for that table. A game abandoned with
  Start and Launch does not count.

## Boot straight into the game

By default the Pi shows its own start-up screens and the desktop before the game appears. To
replace all of that with a loading picture and bar, run once on the Pi:

```
bash ~/saucer-panic/pi/bootscreen.sh
```

then `sudo reboot`. It hides the rainbow square and boot text, shows `pi/boot/splash_90.png`
with a bar that fills as the Pi starts, and runs the game on its own (inside `cage`) instead of
on the desktop. The game then shows the same picture while it builds the table.

- If the picture is upside down, run it again with `270` on the end (or `0` for a screen that
  is not turned).
- Add `--hide-bootloader` after the rotation to also hide the Pi's first diagnostics screen.
  This changes a bootloader setting, and it also hides the on-screen error if the SD card
  ever fails to boot.
- Undo everything with `bash ~/saucer-panic/pi/bootscreen_undo.sh`.
- Your own art: save a 600x1024 portrait image as `pi/boot/custom.png`, run
  `python3 tools/build_boot_art.py` and `tools/build_pack.sh` on a desktop, then run
  `pi/bootscreen.sh` again on the Pi.

## How it is built

- `tools/build_table.py` defines each table's layout and writes its `table.json`, the
  playfield texture with its printed inserts, and the shared sound effects. A new table is a
  new function there plus a folder of art under `assets/tables/`. Physics, 3D geometry
  and artwork all come from that one layout, so they always line up. Run it again after
  changing the layout or swapping the art.
- `scripts/physics.gd` is a purpose-built pinball solver that runs at 480 steps a second.
- `scripts/table_view.gd` builds the 3D table. `scripts/game.gd` holds the rules.
- Developer checks: `godot --headless --path . -- --table=1 --sim=600` plays ten minutes
  with a bot and prints a report, and `-- --shots` lists what each flipper can reach.

## Credits

Fonts: Bungee, Oswald and Press Start 2P, under the SIL Open Font License (see `assets/fonts`).
