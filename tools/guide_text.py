#!/usr/bin/env python3
"""The rules guide shown in the game (hold Start on the title screen). Edit the text here, then run
this to write assets/guide.json. Each page is a title and a list of [term, explanation]."""
import json, os

G = {}

G["saucer"] = {"about": "A B-movie alien invasion. Shoot down the saucer and defend the Earth.", "pages": [
    {"title": "THE SAUCER", "items": [
        ["SHIELD TARGETS", "Knock down the three green targets, then shoot the scoop under the saucer for a Direct Hit. Clearing all three first doubles the hit."],
        ["MULTIBALL", "Three hits destroy the saucer and start a 3-ball multiball. Ramps score Jackpots and the scoop scores a Super Jackpot. A tougher wave arrives when it ends."],
        ["QUICK MULTIBALL", "Every 4th ramp shot adds a second ball. Ramps score Jackpots until you are back to one."],
    ]},
    {"title": "MORE WAYS TO SCORE", "items": [
        ["ROCKET RAMPS", "Alternate left and right ramps within 6 seconds to build combos."],
        ["E-A-R-T-H", "Every ramp or orbit lights a letter. Spell it for an Extra Ball (once a game), then 100,000 each time after."],
        ["R-A-Y LANES", "Light all three to raise the bonus multiplier, up to 5X. The flippers move the lit lanes. The flashing lane after a launch is the Skill Shot."],
        ["2X TARGETS", "Hit both yellow targets for 25 seconds of double scoring."],
        ["SPINNER", "The left orbit runs through the spinner."],
    ]},
]}

G["backrooms"] = {"about": "You have slipped out of reality into endless yellow rooms. Find the exit before It finds you.", "pages": [
    {"title": "GETTING OUT", "items": [
        ["THE EXIT", "Three doors guard the exit on the right. Knock doors down and shoot the exit to escape a level. The third escape starts Multiball, and you come back a level deeper."],
        ["NOCLIP", "The hole in the middle drops the ball out of reality and back in through the top lanes. Each noclip lights a letter, and every 4th ramp or noclip adds a second ball."],
        ["IT", "A shadow wanders the middle of the table. Hitting it scores 15,000 and throws the ball. It moves faster in the dark and during multiball."],
    ]},
    {"title": "MORE WAYS TO SCORE", "items": [
        ["LIGHTS OUT", "Hit both light switches (the OFF targets) and the table goes dark for 25 seconds. Scoring is doubled and the shadow is worth triple."],
        ["VENT", "The left ramp crawls back to the left flipper. Repeat it within 6 seconds for combos."],
        ["A-L-O-N-E", "Ramps, orbits and noclips light letters. Spell it for an Extra Ball."],
        ["R-U-N LANES", "Light all three to raise the bonus multiplier. The flashing lane after a launch is the Skill Shot."],
    ]},
]}

G["oklahoma"] = {"about": "A road trip across a miniature Oklahoma with a twister growing in the middle of it.", "pages": [
    {"title": "THE TWISTER", "items": [
        ["CENTRE BAY", "Any progress elsewhere lights the twister. Each lit shot raises it one EF level, and every level adds 20% to all scores and darkens the sky."],
        ["SIX MISSIONS", "Play them in any order. Each one lights a city on the state map and adds a bonus multiplier."],
        ["EF5: THE BIG ONE", "With all six missions done, a lit twister shot at EF4 starts the finale. Four balls, six rescues (one at each mission), then the twister for the Eye of the Storm."],
    ]},
    {"title": "THE SIX MISSIONS", "items": [
        ["ROUTE 66", "Side ramp, from the upper flipper. Each shot covers 2 of the 6 stops. The sixth starts 30 seconds of highway jackpots."],
        ["BLACK GOLD", "Left bay. Drop O-I-L to start the pumpjack, then shoot the bay. The third shot is a gusher and a 2-ball multiball."],
        ["BLUE WHALE", "Right bay. It swallows two balls and keeps them. The third makes it spit all three back for Whale Multiball."],
        ["LAND RUN", "Right ramp. 5 shots stake a claim and start 30 seconds of Land Rush."],
        ["BISON", "Bumpers. 30 hits start a 25-second stampede at 5X."],
        ["BEDLAM", "Targets, upper left, from the upper flipper. 10 yards a hit, 100 yards is a touchdown, then the right orbit kicks the extra point. Two touchdowns win it."],
    ]},
    {"title": "AROUND THE TABLE", "items": [
        ["UPPER FLIPPER", "Left side, on the left button. Balls leaving the upper playfield roll down onto it."],
        ["ORBITS", "The left orbit collects whatever flavour the soda bottle is showing. Either orbit moves the storm chaser; three moves intercept the storm."],
        ["TOP LANES", "The flashing one after a launch is the Panhandle skill shot. Both lanes light 2X scoring."],
        ["STORM CELLAR", "Knock the captive ball, far right, to light the Lucky Horseshoe kickback on the right outlane."],
        ["THE FAIR", "The left slingshot hands out prizes."],
    ]},
]}

G["lastresort"] = {"about": "You are the night manager of a haunted Art Deco hotel. Survive until sunrise.", "pages": [
    {"title": "THE NIGHT SHIFT", "items": [
        ["SIX JOBS", "Play them in any order. Each earns a golden room key and moves the hotel clock on an hour. The later it gets, the stranger the hotel."],
        ["THE ELEVATOR", "Centre bay. It rides to a random floor, B to 12. Most floors help a job along; now and then it gets stuck."],
        ["3:00 AM", "The third key starts The Witching Hour, a 3-ball multiball."],
        ["FLOOR 13", "With all six keys the elevator opens on 13. Four balls, six portals to close (one at each job), then 13 rings of the golden bell, then the elevator for Late Checkout. Progress is kept for a second try."],
        ["REVIEWS", "The guests rate your shift at the end of the game, and the stars are worth a bonus."],
    ]},
    {"title": "THE SIX JOBS", "items": [
        ["ROOM SERVICE", "Left ramp. 5 deliveries, then 30 seconds of Room Service Rush."],
        ["HOUSEKEEPING", "Side ramp, from the upper flipper. 4 messes, then Do Not Disturb: 2X scoring for 30 seconds."],
        ["POSSESSED LUGGAGE", "Left bay. Drop B-A-G to open it. It keeps two balls and the third releases all three for Excess Baggage multiball."],
        ["LABORATORY", "Jar bumpers. 30 hits for IT'S ALIVE multiball."],
        ["PHANTOM LOUNGE", "Piano keys, upper right. Hit the lit key 6 times, then Piano Panic."],
        ["RECEPTION BELL", "Target on the front desk. 13 rings summon The Owner; 3 more beat him."],
    ]},
    {"title": "AROUND THE HOTEL", "items": [
        ["UPPER FLIPPER", "Right side, on the right button. It shoots the piano keys and the Housekeeping ramp."],
        ["LAUNDRY CHUTE", "Knock the captive ball, far left, to light the kickback on the left outlane. It starts every game lit."],
        ["THE BATH", "Left orbit. 3 loops overflow it for Bubble Trouble jackpots."],
        ["GRAND TOUR LOOP", "Up the left orbit, round the top and down the right side."],
    ]},
]}

G["deadair"] = {"about": "It is 1957 and you are the overnight operator of a haunted broadcast station. Your host is Eddie Static, the ghost in the television.", "pages": [
    {"title": "GHOST TAPES", "items": [
        ["REC", "The red loop in the centre (from either side) records the next six seconds of that ball."],
        ["PLAY", "The green ramp on the right replays the newest tape as a glowing ghost ball. The ghost scores on everything it touches while you keep playing. Up to three tapes are kept."],
        ["SYNCHRONIZED SHOT", "Make the same kind of shot as a ghost within two seconds of it for 1,000,000."],
        ["REWIND", "You start with one. Knock down the three Ghost Callers on the left, or hit the microphone five times, to earn another (two at most). When the ball drains, the last three seconds run backwards and you get another go."],
    ]},
    {"title": "THE PROGRAMS", "items": [
        ["THE TELEVISION", "Straight up the middle. It starts the next channel's program, which stays on until you finish it. Each is worth 5,000,000."],
        ["02 MIDNIGHT MATINEE", "Hit the lit bumper 4 times. The weak point moves."],
        ["03 GRAVEYARD SHIFT", "15 target hits. A ghost ball's hits count triple."],
        ["05 ATTACK FROM MARSDEN", "2 loops or ramps."],
        ["07 THE WEATHER REPORT", "2 orbits."],
        ["09 DIAL M FOR MIDNIGHT", "The microphone, then a loop or ramp, then the television."],
        ["11 CARTOON CATASTROPHE", "8 slingshot bounces."],
    ]},
    {"title": "MULTIBALLS AND THE FINALE", "items": [
        ["BROADCAST INTERRUPTION", "Knocking down the Ghost Callers opens the tape vault in the television. It keeps two balls and the third lets all three out. One flashing shot is a 10,000,000 jackpot."],
        ["GHOST ORCHESTRA", "With three tapes stored, the television plays all three at once beside two live balls."],
        ["SIGNAL OVERLOAD", "Bumpers and orbits charge the radio tower. When it is full, six balls come out and every loop or ramp raises the multiplier, up to 6X."],
        ["CHANNEL 13", "With all six programs done you have 90 seconds and cannot lose a ball: 8 bumper hits, an orbit, the PLAY ramp, the three Ghost Callers, then the television for the 100,000,000 Final Broadcast."],
        ["ALSO", "ON and AIR top lanes together give 2X scoring. The kickback on the left outlane is relit by the Ghost Callers."],
    ]},
]}

G["badmedicine"] = {"about": "Rattlesnake, Arizona, 1974. You are the apprentice of Dr. Vincent V. Viper, whose miracle tonic cures everything, just never how you expect.", "pages": [
    {"title": "MIX YOUR OWN MEDICINE", "items": [
        ["FOUR INGREDIENTS", "Snake Venom: left orbit, or the Venom ramp off the upper flipper for a double dose. Cactus Juice: right orbit. Moonshine: right ramp. Miracle Dust: the wagon in the centre."],
        ["PRESCRIPTIONS", "Every three ingredients make one, worth 1,000,000 plus a bonus for bumper hits. What it does depends on what went in."],
        ["20 RECIPES", "Venom brings ramp jackpots, cactus juice grows the ball or adds balls, moonshine tips the room, miracle dust brings resurrections and multipliers. Three of a kind are the big ones."],
        ["THE BOOK", "Each recipe found for the first time pays 500,000 and stays found between games."],
        ["SIDE EFFECTS", "Every prescription also rolls one: long flippers, reversed gravity, jumpy bumpers that score triple, a ball that splits, or none."],
    ]},
    {"title": "THE TOWN", "items": [
        ["SIX TOWNSFOLK", "Hit a resident's target to put them in the waiting room. The next prescription treats whoever has waited longest, for 2,500,000."],
        ["DR. VIPER'S DEAL", "Every third visit to the wagon he holds the ball. Left flipper takes a safe 500,000. Right flipper takes the mystery tonic."],
        ["GIANT BALL", "Too big to drain. Shoot the antidote in the left bay to end any effect early for 500,000."],
        ["RESURRECTION", "With one in hand (two at most) a drained ball comes back."],
        ["CASH BOX", "Right bay. Every prescription sold adds to it; shoot it to collect. The captive ball lights the kickback on the right outlane."],
    ]},
    {"title": "THE FINALE", "items": [
        ["THE FDA IS HERE!", "With all six treated, shoot the wagon. Four balls, 90 seconds: a drop target, five bumper hits, a ramp, the cash box, an orbit, then the wagon to escape for 50,000,000."],
    ]},
]}

G["slingshot"] = {"about": "Nine worlds. One ball. No brakes. The ball is your spacecraft, from Earth orbit out past Pluto.", "pages": [
    {"title": "ORBITS", "items": [
        ["ORBITAL CAPTURE", "A ball that enters the gravity well at speed is caught in orbit round the planet and speeds up with every lap. Every lap scores more."],
        ["STEERING", "Left flipper tightens the orbit. Right flipper widens it. Both together fire the thrusters and let go."],
        ["DECAY", "An orbit only lasts so long, then spirals in. Fuel from the ramps keeps the next one alive longer."],
        ["TRANSFERS", "Finish a world's mission and a lit arc turns round the well. Get into orbit (the orange Hyperdrive ramp drops the ball straight in) and let go inside the arc to slingshot to the next world."],
        ["GRAVITY ASSIST", "Right ramp. Back-to-back shots build orbital velocity up to 5X, which multiplies laps and transfers."],
    ]},
    {"title": "THE INNER WORLDS", "items": [
        ["EARTH", "Deploy 3 satellites: the targets beside the well."],
        ["THE MOON", "Low gravity. 5 bumper hits."],
        ["MERCURY", "3 ramps or orbit laps."],
        ["VENUS", "Thick air and dark target lamps. 3 targets."],
        ["MARS", "A dust storm. 2 ruins: left orbit or the corner drop targets."],
        ["ASTEROID BELT", "Smash all five asteroids."],
    ]},
    {"title": "THE OUTER WORLDS", "items": [
        ["JUPITER", "Free the four moons with orbit laps or drop targets for 5-ball Galilean Multiball."],
        ["SATURN", "Do a lap in each of the three ring tracks for 3-ball Ringworld Multiball."],
        ["URANUS", "Gravity pulls sideways and swaps every 12 seconds. 2 ramps or left orbits."],
        ["NEPTUNE", "Dive into the Great Dark Spot twice."],
        ["PLUTO", "Lights out. 3 targets."],
        ["SAVED TRIP", "A new game picks up at the world the last game reached."],
    ]},
    {"title": "DEEP SPACE", "items": [
        ["SOLAR FLARES", "Every minute or so, or by completing the S-U-N lanes, a wave of light throws every ball upward and gives 2X scoring."],
        ["WORMHOLES", "On some worlds a ball sent up either side channel comes out high on the other side."],
        ["TIME DILATION", "Knock down all four corner drop targets and the balls move at half speed for ten seconds."],
        ["SATELLITES", "Every three hits on the right-hand targets builds one (three at most). Each multiplies orbit laps and adds fuel."],
        ["BEYOND THE HELIOPAUSE", "The finale: 120 seconds, two balls. Make five gravity assists, then one more to leave the solar system for 100,000,000. That unlocks the second solar system."],
    ]},
]}

G["founding"] = {"about": "You are an apprentice on the night shift. A silver ball has jammed the press and scrambled the dates in tomorrow's paper. Franklin hosts.", "pages": [
    {"title": "THE EDITIONS", "items": [
        ["THE FIRST EDITION", "The amber VOTE ramp lights JUL 2. PRINT lights JUL 4. The blue SIGN ramp lights AUG 2 and launches two more balls. 100,000 for each correct shot; out of order earns 10,000."],
        ["EXTRA! EXTRA!", "Three-ball multiball. Either ramp inks the press, PRINT issues 50 copies for 250,000, and four batches light the bell loop for a million."],
        ["THE COMMITTEE OF FIVE", "Five seats: left bank, VOTE, PRINT, SIGN and right bank. With all five seated, PRINT again for 500,000."],
        ["THE BALTIMORE EDITION", "Clear both banks, every target. PRINT reveals Goddard's broadside, then ring the bell for 1,000,000."],
        ["STOP THE PRESSES!", "The date sequence again in 30 seconds with no shot hints. A miss costs time only. Win 1,776,000 and the front page. Retry via the bell."],
    ]},
    {"title": "ALSO", "items": [
        ["PLAYERS", "During the first player's first ball, each tap of Start adds a player, up to four."],
        ["COPY DESK", "Between balls: two choices for six seconds. Left or right flipper chooses, both skip. A correct answer doubles the next made shot."],
    ]},
]}

G["cushions"] = {"about": "You are Pip, a mouse explorer deep inside the family couch. King Fluffington III, a purple dust bunny, has stolen the television remote.", "pages": [
    {"title": "THE COUCH", "items": [
        ["THE KING", "Top left. Eight hits knock his crown off for 2,000,000. He comes back after 45 seconds and throws lint balls onto the table."],
        ["THE GREAT ZIPPER", "Centre hole. Four shots open it and start UNDER THE UPHOLSTERY, a three-ball multiball where the zipper is the jackpot."],
        ["SOCK MONSTER", "Beside the zipper. It chews the ball and spits it out somewhere. Feed it three for 750,000."],
        ["MEASURING TAPE", "Left ramp. Any ramp adds 2 inches, a second ramp within 10 seconds adds 4. Twelve inches starts GOING THE DISTANCE: 30 seconds of big ramps."],
    ]},
    {"title": "MISSIONS", "items": [
        ["STARTING ONE", "Hit the pocket lane target on the right. Each mission pays 1,000,000."],
        ["PRETZEL HEIST", "Pocket lane three times."],
        ["TEDDY BEAR", "Button ramp twice, then the zipper."],
        ["LEFT SOCK", "Tape ramp, then the Sock Monster."],
        ["JURASSIC POCKET", "Any three ramps."],
        ["THE FORTUNE", "Six loose change targets, then the zipper."],
        ["BUTTON HILL", "Fifteen button bumper hits, then the King."],
    ]},
    {"title": "MORE COUCH", "items": [
        ["BUTTON WHIRLPOOL", "Right ramp. The ball drops into one of four holes: secret passage, mystery treasure, multiball lock or jackpot accelerator."],
        ["SITTING DOWN", "Now and then somebody sits. For 15 seconds the buttons sink and the zipper and tape ramp close. Keep a ball alive for 1,000,000."],
        ["LOOSE CHANGE", "Three targets on the right. Each hit is a coin for the general store."],
    ]},
    {"title": "STORE AND FINALE", "items": [
        ["GENERAL STORE", "Loose change targets on the right pay coins. With enough coins the zipper opens the store: flippers choose, Start or Launch buys, both flippers leaves."],
        ["THE SHELF", "Grappling hook 5: one outlane rescue. Rubber band 6: bigger jackpots. Bottle cap 3: ball save. Flashlight 3: shows the whirlpool hole. Gum 5: holds a ball. Matchbox car 4: double ramps."],
        ["THE VACUUM", "After six missions, hit the remote. Five balls. Rescue all four: Sock Monster, pocket lane, tape ramp, zipper. Finish the coin targets, then hit the remote's power button for 50,000,000."],
    ]},
]}

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "guide.json")
json.dump(G, open(out, "w"), indent=1)
print("guide written:", ", ".join("%s %d pages" % (k, len(v["pages"])) for k, v in G.items()))
