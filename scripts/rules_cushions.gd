class_name BcRules
extends RefCounted
## Rules for BETWEEN THE CUSHIONS. You are Pip, a mouse explorer inside the family couch. King
## Fluffington III, a purple dust bunny, has stolen the television remote.
##
## From the brief:
##   King Fluffington III: every hit costs him stuffing; beat him and his crown falls off. He
##     throws lint balls onto the table now and then.
##   The Great Zipper: each centre shot opens it further. Fully open starts UNDER THE UPHOLSTERY
##     MULTIBALL.
##   The Sock Monster: swallows the ball, chews, spits it out somewhere. Feed it three.
##   The Measuring Tape Ramp: grows with consecutive ramp shots; twelve inches starts GOING THE
##     DISTANCE.
##   The Button Whirlpool: four holes (secret passage, mystery treasure, multiball lock, jackpot
##     accelerator).
##   The Loose Change Bank: coins buy upgrades at the general store. The player chooses.
##   SOMEBODY'S SITTING DOWN: at random; survive 15 seconds for a bonus.
##   Six missions, then THE VACUUM CLEANER: five balls, rescue everyone, secure the treasure,
##     shoot the remote's power button.
## The brief gives no scores, mission shots, prices or counts. Every number below marked "open"
## was filled in to match the other tables and is listed in the README for the designer to change.

const ZIP_FULL := 4                 # open: zipper shots to open it fully
const KING_HP := 8                  # open: hits to beat the King
const SOCK_FULL := 3
const TAPE_FULL := 12.0
const TAPE_STEP := 2.0              # open: inches for a ramp shot
const TAPE_COMBO := 4.0             # open: inches for a consecutive one
const TAPE_GAP := 10.0              # open: seconds that still count as consecutive
const DISTANCE_SECS := 30.0         # open: length of Going the Distance
const SIT_SECS := 15.0              # survive this long (the designer's answer)
const SIT_WARN := 3.5
const SIT_BONUS := 1000000          # open
const MISSION_SCORE := 1000000      # open
const WIZARD_SCORE := 50000000      # open
const JACKPOT := 500000             # open

# Missions, in the brief's order. Each is a list of [shot, how many]. The shots are this
# table's choice (the brief gives objectives only).
const MISSIONS := [
	["THE GREAT PRETZEL HEIST", [["pocket", 3]]],
	["OPERATION TEDDY BEAR", [["rramp", 2], ["zip", 1]]],
	["THE MISSING LEFT SOCK", [["lramp", 1], ["sock", 1]]],
	["JURASSIC POCKET", [["ramp", 3]]],
	["THE FORTUNE BENEATH", [["coin", 6], ["zip", 1]]],
	["BATTLE OF BUTTON HILL", [["bumper", 15], ["king", 1]]],
]
const SHOT_NAME := {"pocket": "THE POCKET LANE", "rramp": "THE BUTTON RAMP", "lramp": "THE TAPE RAMP", "ramp": "A RAMP",
		"zip": "THE ZIPPER", "sock": "THE SOCK MONSTER", "coin": "LOOSE CHANGE", "bumper": "BUTTON HITS", "king": "THE KING"}
# The general store, in the brief's order: [name, what it does, price in coins (open)]
const STORE := [
	["PAPER CLIP GRAPPLING HOOK", "OUTLANE RESCUE", 5],
	["RUBBER BAND", "JACKPOT MULTIPLIER UP", 6],
	["BOTTLE CAP SHIELD", "BALL SAVE 20 SECONDS", 3],
	["FLASHLIGHT", "SHOWS THE WHIRLPOOL HOLE", 3],
	["CHEWING GUM", "HOLDS A BALL FOR MULTIBALL", 5],
	["MATCHBOX CAR", "RAMPS SCORE DOUBLE", 4],
]
const HOLES := ["SECRET UNDERGROUND PASSAGE", "MYSTERY TREASURE", "MULTIBALL LOCK", "JACKPOT ACCELERATOR"]
const RESCUES := ["sock", "pocket", "lramp", "zip"]
const RESCUE_NAME := ["THE SOCK MONSTER", "TEDDY", "THE DINOSAUR", "THE TOWNSFOLK"]

var g: Game
var toys = null
var now_t := 0.0
var bc := {}

var coins := 0
var hook := false
var band := 0                  # extra jackpot multiplier steps
var light := false
var gum := 0                   # balls held for the next multiball
var car := false
var zip_n := 0
var sock_n := 0
var tape := 0.0
var tape_at := -99.0
var distance := 0.0
var distance_n := 0
var king_hp := KING_HP
var king_back := 0.0           # seconds until a beaten King is back on his throne
var mission := -1              # the one running, or -1
var m_step := 0
var m_count := 0
var done := [false, false, false, false, false, false]
var jackpot_add := 0
var upholstery := false
var coin_lit := [false, false, false]
var captures: Array = []       # balls held in the zipper or the sock
var whirls: Array = []         # balls going round the button: {"ball", "t", "hole"}
var store = null               # {"ball", "sel", "t"} while the shop is open
var sit := 0                   # 0 none, 1 footsteps, 2 squeezed
var sit_t := 0.0
var sit_next := 150.0
var sit_coin := 0.0
var lint_i := -1
var lint_t := 0.0
var lint_next := 40.0
var wizard := false
var wizard_ready := false
var rescued := [false, false, false, false]
var treasure := false
var won := false
var was_multiball := false
var hit_at := {}
var was := {}
var credits_t := 0.0


func setup(game: Game) -> void:
	g = game
	toys = g.view.bc_toys
	bc = g.table.get("bc", {})
	# one round obstacle is kept off the table until the King throws it
	g.phys.mov_p.append(Vector2(-60, -60))
	g.phys.mov_r.append(0.62)
	new_game()


func new_game() -> void:
	coins = 0
	hook = false
	band = 0
	light = false
	gum = 0
	car = false
	zip_n = 0
	sock_n = 0
	tape = 0.0
	tape_at = -99.0
	distance = 0.0
	king_hp = KING_HP
	king_back = 0.0
	mission = -1
	done = [false, false, false, false, false, false]
	jackpot_add = 0
	upholstery = false
	coin_lit = [false, false, false]
	captures.clear()
	whirls.clear()
	store = null
	wizard = false
	wizard_ready = false
	rescued = [false, false, false, false]
	treasure = false
	won = false
	was_multiball = false
	sit_next = randf_range(120.0, 210.0)
	lint_next = randf_range(30.0, 50.0)
	_sit_end(false)
	_lint_off()
	_music(false)
	if toys:
		toys.set_zip(0.0)
		toys.set_tape(0.0)
		toys.king_bald(false)
		toys.king_crown(true)
		toys.show_remote(true)
		toys.set_nozzle(false)
		toys.set_flat(false)
	g.phys.wells = []


func new_ball() -> void:
	captures.clear()
	whirls.clear()
	store = null
	car = false
	tape = 0.0
	tape_at = -99.0
	distance = 0.0
	if toys:
		toys.set_tape(0.0)
		toys.whirl(false)
	_sit_end(false)
	_lint_off()
	if wizard:
		_wizard_end()


func debug(what: String) -> void:
	## --ok=zip | sock | tape | rich | sit | king | m5 | wizard | final | lint
	if what == "zip":
		zip_n = ZIP_FULL - 1
	elif what == "sock":
		sock_n = SOCK_FULL - 1
	elif what == "tape":
		tape = 8.0
		tape_at = now_t
	elif what == "rich":
		coins = 30
	elif what == "sit":
		sit_next = 2.0
	elif what == "tape12":
		_tape_add(10.0)
	elif what == "king":
		king_hp = 1
	elif what == "m5":
		done = [true, true, true, true, true, false]
	elif what == "wizard":
		done = [true, true, true, true, true, true]
		wizard_ready = true
	elif what == "final":
		done = [true, true, true, true, true, true]
		_wizard_start()
		rescued = [true, true, true, true]
		treasure = true
	elif what == "lint":
		lint_next = 1.0
	if toys:
		toys.set_zip(float(zip_n) / ZIP_FULL)
		toys.set_tape(tape)


# ------------------------------------------------------------------ helpers
func _music(fast: bool) -> void:
	var th: Dictionary = g.table.get("theme", {})
	var path := String(th.get("audio_dir", "")) + ("frenzy.mp3" if fast else "music.mp3")
	if not ResourceLoader.exists(path):
		return
	if g.music.stream != null and g.music.stream.resource_path == path:
		return
	var st = load(path)
	if st is AudioStreamMP3:
		st.loop = true
	var playing := g.music.playing
	g.music.stream = st
	if playing:
		g.music.play()


func _hit(action: String) -> bool:
	var down := Input.is_action_pressed(action)
	var fresh: bool = down and not bool(was.get(action, true))
	was[action] = down
	return fresh


func _mult() -> int:
	return 1 + band


func _busy() -> bool:
	return g.multiball or wizard or sit > 0 or store != null


func _coin(n: int) -> void:
	coins += n
	g.play("coins")


func _held(ball: PinPhysics.Ball) -> bool:
	for c in captures:
		if c["ball"] == ball:
			return true
	for w in whirls:
		if w["ball"] == ball:
			return true
	return store != null and store["ball"] == ball


func _capture(ball: PinPhysics.Ball, secs: float, out: Vector2, vel: Vector2) -> void:
	g.phys.hold(ball, ball.pos)
	ball.height = -3.0
	captures.append({"ball": ball, "t": secs, "exit": out, "vel": vel})


func _zip_exit() -> Array:
	return [Vector2(-0.9, 17.4), Vector2(randf_range(-5.0, -2.5), 15.0)]


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	now_t += dt
	for i in range(captures.size() - 1, -1, -1):
		var c: Dictionary = captures[i]
		c["t"] -= dt
		if c["t"] <= 0.0:
			captures.remove_at(i)
			var b: PinPhysics.Ball = c["ball"]
			if g.phys.balls.has(b):
				g.phys.release(b, c["exit"], c["vel"])
	_whirl_tick(dt)
	_store_tick(dt)
	_sit_tick(dt)
	_lint_tick(dt)
	if distance > 0.0:
		distance -= dt
		if distance <= 0.0:
			tape = 0.0
			if toys:
				toys.set_tape(0.0)
			g.hud.message("GOING THE DISTANCE IS OVER", "THE TAPE WINDS BACK IN", 2.0)
			if not g.multiball:
				_music(false)
	if credits_t > 0.0:
		credits_t -= dt
		if credits_t <= 0.0:
			g.hud.message("A COMMERCIAL FOR A BRAND-NEW COUCH", "ROLL CREDITS", 5.0)
	if king_back > 0.0:
		king_back -= dt
		if king_back <= 0.0 and not won:
			king_hp = KING_HP
			if toys:
				toys.king_crown(true)
	if was_multiball and not g.multiball:
		if wizard:
			_wizard_end()
		elif upholstery:
			upholstery = false
			zip_n = 0
			if toys:
				toys.set_zip(0.0)
			g.play("zipper")
			g.hud.message("THE ZIPPER CLOSES", "", 1.8)
		if distance <= 0.0:
			_music(false)
	was_multiball = g.multiball


func blocks_start() -> bool:
	return store != null


# ------------------------------------------------------------------ the button whirlpool
func _whirl_hole() -> int:
	return int(now_t / 0.55) % 4


func _whirl_tick(dt: float) -> void:
	var wp: Array = bc.get("whirl", [6.3, 6.6])
	for i in range(whirls.size() - 1, -1, -1):
		var w: Dictionary = whirls[i]
		w["t"] += dt
		var b: PinPhysics.Ball = w["ball"]
		if not g.phys.balls.has(b):
			whirls.remove_at(i)
			continue
		var k := clampf(float(w["t"]) / 1.6, 0.0, 1.0)
		var a := float(w["t"]) * 11.0
		b.pos = Vector2(float(wp[0]) + cos(a) * 1.7 * (1.0 - 0.6 * k), float(wp[1]) + sin(a) * 1.7 * (1.0 - 0.6 * k))
		b.height = 3.5
		if float(w["t"]) >= 1.6:
			whirls.remove_at(i)
			_whirl_out(b, int(w["hole"]))
	if toys:
		toys.whirl(not whirls.is_empty())


func _whirl_out(ball: PinPhysics.Ball, hole: int) -> void:
	var pk: Array = bc.get("pocket", [7.8, 13.2])
	var out := Vector2(pk[0], pk[1])
	var vel := Vector2(0, 6.0)
	g._count("bc:hole%d" % hole)
	if hole == 0:
		var z := _zip_exit()
		out = z[0]
		vel = z[1]
		g.add(100000)
		g.hud.message(HOLES[0], "100,000  OUT THROUGH THE ZIPPER", 2.2)
		g.play("zipper")
	elif hole == 1:
		var pick := randi() % 4
		if pick == 0:
			_coin(5)
			g.hud.message(HOLES[1], "5 COINS", 2.2)
		elif pick == 1:
			g.add(250000)
			g.hud.message(HOLES[1], "250,000", 2.2)
		elif pick == 2:
			g.ball_save = maxf(g.ball_save, 15.0)
			g.hud.message(HOLES[1], "BALL SAVE 15 SECONDS", 2.2)
		else:
			_tape_add(4.0)
			g.hud.message(HOLES[1], "4 INCHES OF TAPE", 2.2)
		g.play("jackpot")
	elif hole == 2:
		if gum < 2 and not _busy():
			gum += 1
			g.add(150000)
			g.hud.message("BALL LOCKED", "%d HELD FOR MULTIBALL" % gum, 2.4)
			g.play("clunk")
			g.phys.remove_ball(ball)
			g._serve(true)
			return
		g.add(150000)
		g.hud.message(HOLES[2], "150,000", 1.8)
	else:
		jackpot_add += 250000
		g.add(50000)
		g.hud.message(HOLES[3], "JACKPOT NOW " + Hud.commas(JACKPOT + jackpot_add), 2.2)
		g.play("jackpot")
	g.phys.release(ball, out, vel)


# ------------------------------------------------------------------ the general store
func _store_can() -> bool:
	for it in STORE:
		if coins >= int(it[2]):
			return true
	return false


func _store_open(ball: PinPhysics.Ball) -> void:
	g.phys.hold(ball, ball.pos)
	ball.height = -3.0
	store = {"ball": ball, "sel": 0, "t": 14.0}
	was.clear()
	for i in range(STORE.size()):                  # start on the first thing they can afford
		if coins >= int(STORE[i][2]):
			store["sel"] = i
			break
	g.say("store", 20.0)
	g.play("fanfare")
	_store_show()


func _store_show() -> void:
	var it: Array = STORE[int(store["sel"])]
	var afford := coins >= int(it[2])
	g.hud.message("STORE  %d COINS  FLIPPERS CHOOSE" % coins,
			"%s (%d): %s   %s" % [it[0], it[2], it[1], "START BUYS" if afford else "NOT ENOUGH"], 2.0)


func _store_tick(dt: float) -> void:
	if store == null:
		return
	store["t"] -= dt
	var l := _hit("flip_l")
	var r := _hit("flip_r")
	var buy := _hit("start")
	var buy2 := _hit("launch")
	var leave := Input.is_action_pressed("flip_l") and Input.is_action_pressed("flip_r")
	if g.bot:                                      # the test player buys what it can and leaves
		if float(store["t"]) < 13.0:
			for i in range(STORE.size()):
				if coins >= int(STORE[i][2]):
					store["sel"] = i
					_buy()
					break
			leave = true
	elif l != r:
		store["sel"] = posmod(int(store["sel"]) + (-1 if l else 1), STORE.size())
		store["t"] = 14.0
		g.play("lane")
	elif buy or buy2:
		store["t"] = 14.0
		_buy()
	if store == null:
		return
	if leave or float(store["t"]) <= 0.0 or not g.phys.balls.has(store["ball"]):
		var b: PinPhysics.Ball = store["ball"]
		store = null
		g.hud.message("COME AGAIN", "", 1.2)
		if g.phys.balls.has(b):
			var z := _zip_exit()
			g.phys.release(b, z[0], z[1])
		return
	if g.hud.msg_time < 0.4:
		_store_show()


func _buy() -> void:
	var i := int(store["sel"])
	var it: Array = STORE[i]
	if coins < int(it[2]):
		g.play("tilt")
		_store_show()
		return
	if (i == 0 and hook) or (i == 1 and band >= 3) or (i == 3 and light) or (i == 4 and gum >= 2) or (i == 5 and car):
		g.hud.message("YOU ALREADY HAVE THAT", String(it[0]), 1.4)
		return
	coins -= int(it[2])
	g._count("bc:buy%d" % i)
	g.play("kaching" if g.sfx.has("kaching") else "coins")
	if i == 0:
		hook = true
	elif i == 1:
		band += 1
	elif i == 2:
		g.ball_save = maxf(g.ball_save, 20.0)
	elif i == 3:
		light = true
	elif i == 4:
		gum += 1
	else:
		car = true
	g.hud.message("BOUGHT: " + String(it[0]), String(it[1]), 1.6)
	if toys:
		toys.pip_cheer()


# ------------------------------------------------------------------ somebody's sitting down
func _sit_tick(dt: float) -> void:
	if sit == 0:
		if g.multiball or wizard or store != null or g.phys.balls.is_empty() or g.skill_time > 0.0:
			return
		sit_next -= dt
		if sit_next <= 0.0:
			sit = 1
			sit_t = SIT_WARN
			g.music.stream_paused = true
			g.play("steps")
			g.hud.message("SOMEBODY'S SITTING DOWN!", "", SIT_WARN)
			if toys:
				toys.pip_cheer()
		return
	sit_t -= dt
	if sit == 1:
		if sit_t <= 0.0:
			sit = 2
			sit_t = SIT_SECS
			sit_coin = 2.0
			g._count("bc:sit")
			g.say("butt")
			g.play("whoomp")
			g.view.flash()
			g.hud.message("INCOMING BUTT!", "SURVIVE %d SECONDS" % int(SIT_SECS), 2.4)
			g.phys.bumpers_on = false                         # the buttons sink into the upholstery
			g.phys.set_kind_active("press_zip", true)         # the seam closes
			g.phys.set_kind_active("press_tape", true)        # and so does the tape ramp
			g.view.weather_lum = 0.62
			if toys:
				toys.set_squash(true)
				toys.set_flat(true)                           # King Fluffington gets flattened
		return
	# squeezed: loose change falls from above
	sit_coin -= dt
	if sit_coin <= 0.0:
		sit_coin = 3.0
		_coin(1)
		if toys:
			toys.coin_drop()
	if g.hud.msg_time <= 0.0:
		g.hud.message("SQUEEZED!", "%d SECONDS" % int(ceil(sit_t)), 1.0)
	if sit_t <= 0.0:
		_sit_end(true)


func _sit_end(survived: bool) -> void:
	var was_on := sit
	sit = 0
	sit_next = randf_range(120.0, 210.0)
	if g.music:
		g.music.stream_paused = false
	g.phys.bumpers_on = true
	g.phys.set_kind_active("press_zip", false)
	g.phys.set_kind_active("press_tape", false)
	g.view.weather_lum = 1.0
	if toys:
		toys.set_squash(false)
		toys.set_flat(false)
	if was_on == 2 and survived:
		g.add(SIT_BONUS)
		g._count("bc:survived")
		g.hud.message("YOU SURVIVED", Hud.commas(SIT_BONUS), 3.0)
		g.play("fanfare")


# ------------------------------------------------------------------ lint balls
func _lint_tick(dt: float) -> void:
	if lint_i >= 0:
		lint_t -= dt
		if lint_t <= 0.0:
			_lint_off()
		return
	if sit > 0 or wizard or king_hp <= 0 or g.phys.balls.is_empty():
		return
	lint_next -= dt
	if lint_next <= 0.0:
		var spots: Array = bc.get("lint", [])
		if spots.is_empty():
			return
		lint_i = randi() % spots.size()
		lint_t = 25.0
		var p := Vector2(spots[lint_i][0], spots[lint_i][1])
		g.phys.mov_p[g.phys.mov_p.size() - 1] = p
		g._count("bc:lint")
		if toys:
			toys.throw_lint(p)
		g.hud.message("LINT BALL!", "KNOCK IT AWAY", 1.6)


func _lint_off() -> void:
	lint_i = -1
	lint_next = randf_range(35.0, 60.0)
	if g.phys.mov_p.size() > 0:
		g.phys.mov_p[g.phys.mov_p.size() - 1] = Vector2(-60, -60)
	if toys:
		toys.clear_lint()


# ------------------------------------------------------------------ lamps
func lamps() -> void:
	var v := g.view
	var need := {}                         # shots the running mission or the finale wants
	if wizard:
		for i in range(4):
			if not rescued[i]:
				need[RESCUES[i]] = true
		if not treasure:
			need["coin"] = true
		if rescued.count(false) == 0 and treasure:
			need = {"remote": true}
	elif mission >= 0:
		var st: Array = MISSIONS[mission][1][m_step]
		need[String(st[0])] = true
		if String(st[0]) == "ramp":
			need["lramp"] = true
			need["rramp"] = true
	var zl := 2
	if upholstery or need.has("zip"):
		zl = 3
	v.set_lamp("zip", 0 if sit == 2 else zl)
	v.set_lamp("sock", 3 if need.has("sock") else 2)
	v.set_lamp("orbit_l", 0 if sit == 2 else (3 if (need.has("lramp") or distance > 0.0) else 2))
	v.set_lamp("ramp_r", 3 if (need.has("rramp") or distance > 0.0) else 2)
	v.set_lamp("orbit_r", 3 if (need.has("pocket") or (mission < 0 and not wizard and done.has(false))) else 1)
	v.set_lamp("king", 3 if need.has("king") else (2 if king_hp > 0 else 0))
	v.set_lamp("remote", 3 if (need.has("remote") or wizard_ready) else 1)
	for i in range(ZIP_FULL):
		v.set_lamp("z%d" % i, 1 if i < zip_n else 0)
	for i in range(3):
		v.set_lamp("s%d" % i, 1 if i < sock_n else 0)
		v.set_lamp("coin%d" % i, (3 if need.has("coin") else 2) if not coin_lit[i] else 1)
	var hole := _whirl_hole()
	for i in range(4):
		v.set_lamp("wp%d" % i, (1 if i == hole else 0) if light else 2)
	for i in range(6):
		v.set_lamp("m%d" % i, 1 if done[i] else (3 if i == mission else 0))
	v.set_lamp("outlane_l", 2 if hook else 0)
	v.set_lamp("outlane_r", 2 if hook else 0)
	v.set_lamp("inlane_l", 1)
	v.set_lamp("inlane_r", 1)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"bumper":
			g.bumper_hits += 1
			g.add(5000)
			g.view.bumper_hit(int(id))
			g.play("bumper")
			_mission_shot("bumper")
			return true
		"sling":
			g.add(1000)
			g.view.sling_hit(id.substr(6))
			g.play("sling")
			return true
		"mover":
			if lint_i >= 0:
				g.add(25000)
				g.play("target")
				g.hud.message("LINT CLEARED", "25,000", 1.2)
				_lint_off()
			return true
		"target":
			var key := id.substr(6)
			if now_t - float(hit_at.get(key, -9.0)) < 0.3:
				return true
			hit_at[key] = now_t
			_target(key)
			return true
		"ramp_exit":
			g.ramps_ball += 1
			g.play("target")
			g._earth()
			if id == "l":
				g.view.flash_lamp("orbit_l", 0.8)
				_tape_ramp()
			else:
				g.view.flash_lamp("ramp_r", 0.8)
				_button_ramp(ball)
			return true
		"sensor":
			return _sensor(id, ball)
	return false


func _ramp_score(n: int) -> void:
	var v := n * (2 if car else 1)
	if distance > 0.0:
		distance_n += 1
		v = (250000 + 50000 * (distance_n - 1)) * (2 if car else 1)
		g.hud.message("GOING THE DISTANCE", Hud.commas(v), 1.4)
		g.play("jackpot")
	g.add(v)


func _tape_add(inches: float) -> void:
	if distance > 0.0:
		return
	tape = minf(TAPE_FULL, tape + inches)
	if toys:
		toys.set_tape(tape)
	if tape >= TAPE_FULL:
		distance = DISTANCE_SECS
		distance_n = 0
		g._count("bc:distance")
		g.hud.message("TWELVE INCHES!", "GOING THE DISTANCE  EVERY RAMP SCORES MORE", 3.0)
		g.play("fanfare")
		_music(true)
		if toys:
			toys.pip_cheer()


func _tape_ramp() -> void:
	var combo := now_t - tape_at < TAPE_GAP
	tape_at = now_t
	_ramp_score(50000)
	if distance <= 0.0:
		_tape_add(TAPE_COMBO if combo else TAPE_STEP)
		if distance <= 0.0:
			g.hud.message("THE TAPE: %d INCHES" % int(tape), "ANOTHER STRAIGHT AWAY ADDS %d" % int(TAPE_COMBO), 1.6)
	_mission_shot("lramp")
	_rescue("lramp")


func _button_ramp(ball: PinPhysics.Ball) -> void:
	_ramp_score(75000)
	_mission_shot("rramp")
	var wp: Array = bc.get("whirl", [6.3, 6.6])
	g.phys.hold(ball, Vector2(wp[0], wp[1]))
	whirls.append({"ball": ball, "t": 0.0, "hole": _whirl_hole()})
	g.play("spinner")


func _target(key: String) -> void:
	if key.begins_with("king"):
		_king_hit()
	elif key == "remote":
		_remote()
	elif key == "pocket":
		g.add(25000)
		g.play("target")
		g.view.flash_lamp("orbit_r", 0.6)
		if mission < 0 and not wizard and not g.multiball and done.has(false):
			_mission_start()
		else:
			_mission_shot("pocket")
		_rescue("pocket")
	elif key.begins_with("c"):
		var i := int(key.substr(1))
		g.add(10000)
		_coin(1)
		coin_lit[i] = true
		_mission_shot("coin")
		if not coin_lit.has(false):
			coin_lit = [false, false, false]
			g.add(100000)
			_coin(2)
			g.hud.message("LOOSE CHANGE", "100,000 AND 2 MORE COINS  YOU HAVE %d" % coins, 1.8)
			if wizard and not treasure:
				treasure = true
				g.add(1000000)
				g.hud.message("THE TREASURE IS SECURE", "1,000,000", 2.0)
				g.play("jackpot")
				_wizard_check()
		else:
			g.hud.message("%d COINS" % coins, "", 0.9)


func _sensor(id: String, ball: PinPhysics.Ball) -> bool:
	if id == "zip":
		if sit == 2 or _held(ball):
			return true
		_zip(ball)
		return true
	if id == "sock":
		if _held(ball):
			return true
		_sock(ball)
		return true
	if id.begins_with("outlane"):
		if hook and ball.vel.y > 0.0:
			hook = false
			ball.vel = Vector2(0.0, -48.0)
			g._count("bc:hook")
			g.hud.message("GRAPPLING HOOK!", "PULLED BACK FROM THE EDGE", 1.8)
			g.play("zipper")
			return true
		return false
	if id.begins_with("orbit") or id == "spinner" or id.begins_with("lane"):
		return true
	return false


# ------------------------------------------------------------------ the shots
func _zip(ball: PinPhysics.Ball) -> void:
	g.play("zipper")
	var z := _zip_exit()
	_mission_shot("zip")
	_rescue("zip")
	if upholstery:
		var v := (JACKPOT + jackpot_add) * _mult()
		g.add(v)
		g._count("bc:jackpot")
		g.hud.message("JACKPOT", Hud.commas(v), 1.8)
		g.play("jackpot")
		_capture(ball, 0.8, z[0], z[1])
		return
	if wizard:
		g.add(75000)
		_capture(ball, 0.6, z[0], z[1])
		return
	g.add(75000)
	if not g.multiball:
		zip_n += 1
		if toys:
			toys.set_zip(float(zip_n) / ZIP_FULL)
		if zip_n >= ZIP_FULL:
			_capture(ball, 2.4, z[0], z[1])
			_upholstery()
			return
		g.hud.message("THE GREAT ZIPPER", "%d MORE TO OPEN IT" % (ZIP_FULL - zip_n), 1.8)
	if not _busy() and _store_can():
		_store_open(ball)
		return
	_capture(ball, 1.4, z[0], z[1])


func _upholstery() -> void:
	upholstery = true
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 12.0
	g._count("bc:upholstery")
	for i in range(2 + gum):
		g._serve(true)
	g.hud.message("UNDER THE UPHOLSTERY", "MULTIBALL  %d BALLS  THE ZIPPER IS THE JACKPOT" % (3 + gum), 3.4)
	gum = 0
	g.play("multiball")
	g.say("multiball", 3.0)
	g.view.flash()
	_music(true)
	if toys:
		toys.pip_cheer()


func _sock(ball: PinPhysics.Ball) -> void:
	g.play("munch")
	if toys:
		toys.sock_chew()
	g.add(100000)
	_mission_shot("sock")
	_rescue("sock")
	# it spits the ball out of one of three places
	var exits := [[Vector2(1.8, 17.4), Vector2(randf_range(-6.0, 6.0), 14.0)], _zip_exit(),
			[Vector2(bc.get("pocket", [7.8, 13.2])[0], bc.get("pocket", [7.8, 13.2])[1]), Vector2(0, 6.0)]]
	var e: Array = exits[randi() % exits.size()]
	_capture(ball, 0.7 if (wizard or g.multiball) else 2.2, e[0], e[1])
	if wizard:
		return
	sock_n += 1
	if sock_n >= SOCK_FULL:
		sock_n = 0
		g.add(750000)
		g._count("bc:baby")
		g.hud.message("SOMETHING LIVES IN THE SOCK", "A SMALLER SOCK MONSTER  750,000", 3.2)
		g.play("fanfare")
		if toys:
			toys.sock_baby()
	else:
		g.hud.message("THE SOCK MONSTER", "FEED IT %d MORE" % (SOCK_FULL - sock_n), 1.8)


func _king_hit() -> void:
	g.play("target")
	_mission_shot("king")
	if king_hp <= 0:
		g.add(10000)
		return
	king_hp -= 1
	g.add(50000)
	g.say("ouch", 6.0)
	if toys:
		toys.king_hit()
	if king_hp <= 0:
		g.add(2000000)
		g._count("bc:king")
		g.hud.message("KING FLUFFINGTON IS BEATEN", "HIS CROWN FALLS OFF  2,000,000", 3.2)
		g.say("crown")
		g.play("fanfare")
		king_back = 45.0
		if toys:
			toys.king_crown(false)
			toys.pip_cheer()
	else:
		g.hud.message("STUFFING FLIES", "%d MORE HITS" % king_hp, 1.2)


func _remote() -> void:
	g.play("target")
	if wizard:
		if rescued.count(false) == 0 and treasure:
			_wizard_win()
		else:
			g.add(25000)
			g.hud.message("NOT YET", "RESCUE EVERYONE AND SECURE THE TREASURE FIRST", 1.6)
		return
	if wizard_ready:
		_wizard_start()
		return
	g.add(25000)
	if toys:
		toys.king_twitch()


# ------------------------------------------------------------------ missions
func _mission_start() -> void:
	mission = done.find(false)
	m_step = 0
	m_count = 0
	g._count("bc:mission_start")
	g.play("start")
	_mission_say()
	if toys:
		toys.pip_cheer()
	_mission_shot("pocket")            # the shot that starts a mission counts toward it


func _mission_say() -> void:
	var st: Array = MISSIONS[mission][1][m_step]
	var left := int(st[1]) - m_count
	g.hud.message(String(MISSIONS[mission][0]), "%s  %d TO GO" % [SHOT_NAME[String(st[0])], left], 2.6)


func _mission_shot(shot: String) -> void:
	if mission < 0 or wizard:
		return
	var st: Array = MISSIONS[mission][1][m_step]
	var want := String(st[0])
	if not (shot == want or (want == "ramp" and (shot == "lramp" or shot == "rramp"))):
		return
	m_count += 1
	if m_count < int(st[1]):
		if want != "bumper" or m_count % 5 == 0:
			_mission_say()
		return
	m_step += 1
	m_count = 0
	if m_step < MISSIONS[mission][1].size():
		_mission_say()
		return
	done[mission] = true
	g.add(MISSION_SCORE)
	g._count("bc:mission")
	g.hud.message(String(MISSIONS[mission][0]), "MISSION COMPLETE  " + Hud.commas(MISSION_SCORE), 3.0)
	g.play("fanfare")
	mission = -1
	if toys:
		toys.pip_cheer()
	if not done.has(false):
		wizard_ready = true
		g.add(3000000)
		g.hud.message("ALL SIX MISSIONS DONE", "3,000,000  NOW TAKE BACK THE REMOTE", 3.6)


# ------------------------------------------------------------------ the vacuum cleaner
func _wizard_start() -> void:
	wizard = true
	wizard_ready = false
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 20.0
	g._count("bc:wizard")
	for i in range(4):
		g._serve(true)
	# controlled suction: a steady tug up the middle of the table, never strong enough to hold a ball
	var np: Array = bc.get("suction", [-0.7, 20.5])
	g.phys.wells = [[float(np[0]), float(np[1]), 14.0, 24.0]]
	g.hud.message("THE VACUUM CLEANER", "RESCUE EVERYONE  SECURE THE TREASURE  THEN THE POWER BUTTON", 4.2)
	g.say("vacuum")
	g.play("vacuum")
	g.view.flash()
	_music(true)
	if toys:
		toys.set_nozzle(true)
		toys.show_remote(true)


func _rescue(shot: String) -> void:
	if not wizard:
		return
	var i := RESCUES.find(shot)
	if i < 0 or rescued[i]:
		return
	rescued[i] = true
	g.add(1000000)
	g._count("bc:rescue")
	g.hud.message(RESCUE_NAME[i] + " RESCUED", "1,000,000", 2.0)
	g.play("jackpot")
	_wizard_check()


func _wizard_check() -> void:
	if rescued.count(false) == 0 and treasure:
		g.hud.message("EVERYONE IS SAFE", "SHOOT THE REMOTE'S POWER BUTTON", 3.0)
		g.view.flash_lamp("remote", 3.0)


func _wizard_end() -> void:
	## The balls ran out before the television came on. What was done stays done; the remote
	## starts it again.
	wizard = false
	g.phys.wells = []
	if not won:
		wizard_ready = true
		g.hud.message("THE VACUUM WINS THIS ROUND", "SHOOT THE REMOTE TO TRY AGAIN", 3.0)
	if toys:
		toys.set_nozzle(false)
	if not g.multiball:
		_music(false)


func _wizard_win() -> void:
	won = true
	g.add(WIZARD_SCORE)
	g._count("bc:won")
	g.phys.wells = []
	g.hud.message("THE TELEVISION COMES ON", "THE VACUUM STOPS  " + Hud.commas(WIZARD_SCORE), 5.0)
	g.say("bald")
	g.play("fanfare")
	g.play("tvoff" if g.sfx.has("tvoff") else "extra")
	g.view.flash()
	if toys:
		toys.set_nozzle(false)
		toys.king_bald(true)                  # King Fluffington emerges completely bald
		toys.pip_cheer()
	# roll credits: the adventure starts over, with the King beaten for good
	credits_t = 5.0
	wizard = false
	king_hp = 0
	done = [false, false, false, false, false, false]
	rescued = [false, false, false, false]
	treasure = false
	wizard_ready = false


func game_over() -> void:
	_sit_end(false)
	_lint_off()
	g.phys.wells = []
	if toys:
		toys.set_nozzle(false)
