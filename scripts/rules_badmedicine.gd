class_name BmRules
extends RefCounted
## Rules for BAD MEDICINE. You are Dr. Viper's apprentice in Rattlesnake, Arizona, 1974.
##
## Four ingredient shots: Snake Venom (the left orbit, or the side ramp off the upper flipper for a
## double dose), Cactus Juice (the right orbit), Moonshine (the right ramp) and Miracle Dust (the wagon). Every three make a prescription.
## There are 20 recipes; what each does is built from what went into it, plus one random side
## effect. Recipes you have found stay in the prescription book between games.
## Hit one of the six townsfolk to put them in the waiting room. The next prescription treats
## whoever has waited longest. Treat all six and the FDA arrives.

const ING := ["SNAKE VENOM", "CACTUS JUICE", "MOONSHINE", "MIRACLE DUST"]
const BOOK_PATH := "user://bad_medicine.cfg"
## key: how many of venom, cactus, moonshine, dust. Each recipe: name, then what it does.
## ramp = seconds of ramp jackpots, giant = seconds of giant ball, sway = seconds of tipsy gravity,
## res = resurrections, balls = extra balls, x = scoring multiplier for 25 seconds.
const RECIPES := {
	"3000": ["RATTLESNAKE RAMPAGE", {"ramp": 35}],
	"0300": ["GIANT BALL", {"giant": 22}],
	"0030": ["DRUNKEN MULTIBALL", {"balls": 2, "sway": 999}],
	"0003": ["RESURRECTION", {"res": 1}],
	"1110": ["THE INCREDIBLE EXPANDING SHERIFF", {"giant": 18, "x": 2}],
	"1002": ["UNDEAD OUTBREAK", {"balls": 2, "res": 1}],
	"0210": ["UNCONTROLLED REPRODUCTION", {"balls": 3}],
	"2100": ["SNAKEBITE GROWTH SERUM", {"ramp": 25, "giant": 12}],
	"2010": ["RATTLER'S ROTGUT", {"ramp": 25, "sway": 20}],
	"2001": ["THE GHOST SNAKE", {"ramp": 30, "x": 2}],
	"1200": ["PRICKLY PEAR PUNCH", {"balls": 1, "ramp": 20}],
	"0201": ["MIRACLE GROW", {"giant": 25}],
	"1020": ["FIREWATER", {"x": 3}],
	"0120": ["CACTUS SHINE", {"balls": 1, "sway": 20}],
	"0021": ["HOLY SPIRITS", {"sway": 20, "x": 3}],
	"0102": ["LOAVES AND CACTUS", {"balls": 2}],
	"0012": ["MOONLIT SEANCE", {"x": 3, "res": 1}],
	"1101": ["THE CURE-ALL", {"x": 2, "giant": 15, "ramp": 20}],
	"1011": ["JAKE LEG JOLT", {"ramp": 25, "x": 2}],
	"0111": ["TUMBLEWEED TONIC", {"balls": 1, "x": 2}],
}
const PATIENTS := ["SHERIFF BUCK", "REVEREND EZEKIEL", "BIG LOU", "MISS DAISY", "DOC HOLLER", "UNDERTAKER EARL"]
const CURES := ["HIS HAIR TAKES OVER THE TOWN", "PERMANENT LEVITATION", "NOW A 40-FOOT GIANT",
		"SIX IDENTICAL MISS DAISYS", "DESTRUCTIVE LASER VISION", "THE CEMETERY IS UP AND ABOUT"]
const SIDE := ["LONG FLIPPERS", "REVERSED GRAVITY", "JUMPY BUMPERS", "BALL SPLITS ON IMPACT", "NONE WHATSOEVER"]
const FDA_STEPS := ["DESTROY THE RECORDS: A DROP TARGET", "EMPTY THE BOTTLES: BUMPERS", "RELEASE THE SNAKES: A RAMP",
		"HIDE THE MONEY: CASH BOX", "PACK THE WAGON: AN ORBIT", "ESCAPE: SHOOT THE WAGON"]

var g: Game
var toys = null
var mult := 1
var x_t := 0.0
var mix: Array = []            # ingredients in the bottles
var book := {}                 # recipes found, kept between games
var sold := 0
var waiting: Array = []        # patients in the waiting room, oldest first
var cured := [false, false, false, false, false, false]
var ramp_t := 0.0
var giant_t := 0.0
var sway_t := 0.0
var flip_t := 0.0
var grav_t := 0.0
var jumpy_t := 0.0
var split_n := 0
var res := 0
var cash := 0
var potency := 0
var visits := 0
var deal = null                # a deal on the table: {"ball", "t"}
var lanes := [false, false]
var lane_at := [0, 0]
var skill_lane := 0
var captures: Array = []
var kick_lit := true
var cap_at := 0
var loop_at := -10000
var ing_at := [-9.0, -9.0, -9.0, -9.0]
var now_t := 0.0             # game time, so the bot's fast-forward test sees the same timing
var fda := false
var fda_ready := false
var fda_step := 0
var fda_n := 0
var fda_t := 0.0
var fda_intro := 0.0
var was_multiball := false
var base_len: Array = []


func setup(game: Game) -> void:
	g = game
	toys = g.view.bm_toys
	for f in g.phys.flippers:
		base_len.append(f.length)
	Disk.wait()
	var cf := ConfigFile.new()
	if cf.load(BOOK_PATH) == OK:
		for k in cf.get_value("book", "found", []):
			book[String(k)] = true
	new_game()


func new_game() -> void:
	mix.clear()
	sold = 0
	waiting.clear()
	cured = [false, false, false, false, false, false]
	res = 0
	cash = 0
	potency = 0
	visits = 0
	kick_lit = true
	fda = false
	fda_ready = false
	fda_step = 0
	fda_intro = 0.0
	was_multiball = false
	captures.clear()
	_clear_effects()
	_reset_drops()
	_music(false)
	_sync()


func new_ball() -> void:
	lanes = [false, false]
	skill_lane = randi() % 2
	captures.clear()
	deal = null
	_clear_effects()
	_sync()


func _clear_effects() -> void:
	mult = 1
	x_t = 0.0
	ramp_t = 0.0
	giant_t = 0.0
	sway_t = 0.0
	flip_t = 0.0
	grav_t = 0.0
	jumpy_t = 0.0
	split_n = 0
	g.phys.R = g.phys.base_r
	g.phys.gx = 0.0
	g.phys.gravity = float(g.table["gravity"])
	for i in range(mini(base_len.size(), g.phys.flippers.size())):
		g.phys.flippers[i].length = base_len[i]


func debug(what: String) -> void:
	## --ok=p5 | giant | drunk | split | flip | grav | deal | fda | final | r<key> (e.g. r1110)
	if what.begins_with("p"):
		for i in range(mini(int(what.substr(1)), 6)):
			cured[i] = true
	elif what == "giant":
		_apply({"giant": 30})
	elif what == "drunk":
		_apply({"balls": 2, "sway": 999})
	elif what == "split":
		split_n = 3
	elif what == "flip":
		flip_t = 60.0
	elif what == "grav":
		grav_t = 3.0
	elif what == "deal":
		visits = 2
	elif what == "fda" or what == "final":
		cured = [true, true, true, true, true, true]
		_start_fda()
		fda_intro = 0.05
		if what == "final":
			fda_step = 5
	elif what.begins_with("r") and RECIPES.has(what.substr(1)):
		_apply(RECIPES[what.substr(1)][1])
	_sync()


# ------------------------------------------------------------------ helpers
func _add(n: int) -> void:
	g.add(n * mult)


func _award(n: int, top: String, secs := 1.5) -> void:
	_add(n)
	g.hud.message(top, Hud.commas(n * mult), secs)


func _say(key: String, cooldown := 0.0) -> void:
	g.say(key, cooldown)
	if toys:
		toys.talk()


func _music(storm: bool) -> void:
	var th: Dictionary = g.table.get("theme", {})
	var path := String(th.get("audio_dir", "")) + ("frenzy.mp3" if storm else "music.mp3")
	if not ResourceLoader.exists(path):
		return
	if g.music.stream != null and g.music.stream.resource_path == path:
		return
	var st = load(path)
	if st is AudioStreamMP3:
		st.loop = true
	var was := g.music.playing
	g.music.stream = st
	if was:
		g.music.play()


func _capture(ball: PinPhysics.Ball, secs: float, exit: Vector2, vel: Vector2, kind: String) -> void:
	g.phys.hold(ball, ball.pos)
	ball.height = -3.0
	captures.append({"ball": ball, "t": secs, "exit": exit, "vel": vel, "kind": kind})


func _held(ball: PinPhysics.Ball) -> bool:
	for c in captures:
		if c["ball"] == ball:
			return true
	return false


func _cured() -> int:
	return cured.count(true)


func _reset_drops() -> void:
	for i in range(3):
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _more_balls(n: int) -> void:
	var room := 5 - (g.phys.balls.size() + g.pending)
	n = mini(n, room)
	if n <= 0:
		return
	g.multiball = true
	g.mb_quick = true
	g.ball_save = maxf(g.ball_save, 6.0)
	for i in range(n):
		g._serve(true)
	g.play("multiball")
	_music(true)


func _sync() -> void:
	if toys == null:
		return
	toys.set_bottles(mix)
	for i in range(6):
		toys.set_patient(i, 2 if cured[i] else (1 if waiting.has(i) else 0))
	var col := Color(1.0, 0.98, 0.94)
	if fda:
		col = Color(1.1, 0.82, 0.78)
	elif giant_t > 0.0 or sway_t > 0.0 or grav_t > 0.0:
		col = Color(0.93, 1.06, 0.88)
	elif ramp_t > 0.0 or mult > 1:
		col = Color(1.08, 1.02, 0.82)
	toys.set_mood(col, 0.0)


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	now_t += dt
	var before := [ramp_t > 0.0, giant_t > 0.0, sway_t > 0.0, flip_t > 0.0, grav_t > 0.0, x_t > 0.0]
	ramp_t = maxf(0.0, ramp_t - dt)
	giant_t = maxf(0.0, giant_t - dt)
	sway_t = maxf(0.0, sway_t - dt)
	flip_t = maxf(0.0, flip_t - dt)
	grav_t = maxf(0.0, grav_t - dt)
	jumpy_t = maxf(0.0, jumpy_t - dt)
	if x_t > 0.0:
		x_t -= dt
		if x_t <= 0.0:
			mult = 1
	# the giant ball swells up, and shrinks back when it wears off
	var want_r: float = g.phys.base_r * (1.6 if giant_t > 0.0 else 1.0)
	if absf(g.phys.R - want_r) > 0.001:
		g.phys.R = move_toward(g.phys.R, want_r, dt * (0.12 if want_r > g.phys.R else 0.5))
	# tipsy gravity: the whole room leans one way, then the other
	var lean := 0.0
	if sway_t > 0.0:
		lean = sin(now_t * 1.4)
	g.phys.gx = lean * 15.0
	if toys:
		toys.sway = lean
	g.phys.gravity = float(g.table["gravity"]) * (-0.55 if grav_t > 0.0 else 1.0)
	var k := 1.38 if flip_t > 0.0 else 1.0
	for i in range(mini(2, g.phys.flippers.size())):
		g.phys.flippers[i].length = move_toward(g.phys.flippers[i].length, base_len[i] * k, dt * 2.0)
	# a swollen ball can wedge where a normal one rolls through: shake it loose quickly
	if g.phys.R > g.phys.base_r * 1.05:
		for b in g.phys.balls:
			if b.state == PinPhysics.FREE and b.still > 0.7:
				b.still = 0.0
				b.vel = Vector2(randf_range(-10.0, 10.0), randf_range(-22.0, -12.0))
	var after := [ramp_t > 0.0, giant_t > 0.0, sway_t > 0.0, flip_t > 0.0, grav_t > 0.0, x_t > 0.0]
	if before != after:
		_sync()
	for i in range(captures.size() - 1, -1, -1):
		var c: Dictionary = captures[i]
		c["t"] -= dt
		if c["t"] <= 0.0:
			captures.remove_at(i)
			var b: PinPhysics.Ball = c["ball"]
			if g.phys.balls.has(b):
				g.phys.release(b, c["exit"], c["vel"])
	_deal_tick(dt)
	if fda_intro > 0.0:
		fda_intro -= dt
		if fda_intro <= 0.0:
			g.view.set_blackout(false)
			g.multiball = true
			g.mb_quick = true
			fda_t = 90.0
			for i in range(3):
				g._serve(true)
			_reset_drops()
			g.hud.message("THE FDA IS HERE", "90 SECONDS  " + FDA_STEPS[fda_step], 3.4)
			g.play("siren")
			_music(true)
			if not g.music.playing:
				g.music.play()
	if fda and fda_intro <= 0.0:
		fda_t -= dt
		g.ball_save = maxf(g.ball_save, 2.0)
		if fda_t <= 0.0:
			_end_fda(false)
	if was_multiball and not g.multiball:
		if fda:
			_end_fda(false)
		if sway_t > 100.0:
			sway_t = 0.0
		_music(false)
		_sync()
	was_multiball = g.multiball


# ------------------------------------------------------------------ lamps
func lamps() -> void:
	var v := g.view
	for i in range(2):
		var m := 1 if lanes[i] else 0
		if g.skill_time > 0.0 and i == skill_lane:
			m = 3
		v.set_lamp("lane%d" % i, m)
		v.set_lamp("res%d" % i, 1 if i < res else 0)
	for i in range(3):
		v.set_lamp("bot%d" % i, 1 if i < mix.size() else (2 if i == mix.size() else 0))
		v.set_lamp("cash%d" % i, 1 if cash >= (i + 1) * 3 else (2 if cash > i * 3 else 0))
	for i in range(6):
		v.set_lamp("pat%d" % i, 1 if cured[i] else (3 if waiting.has(i) else 0))
	var rj := 3 if ramp_t > 0.0 else 2
	v.set_lamp("ramp_l", rj)
	v.set_lamp("ramp_r", rj)
	v.set_lamp("orbit_l", 2)
	v.set_lamp("orbit_r", 2)
	v.set_lamp("wagon", 3 if fda_ready else 2)
	v.set_lamp("antidote", 3 if (giant_t > 0.0 or sway_t > 0.0 or grav_t > 0.0) else 1)
	v.set_lamp("cash", 3 if cash >= 9 else 1)
	v.set_lamp("outlane_r", 1 if kick_lit else 0)
	v.set_lamp("cap", 0 if kick_lit else 3)
	v.set_lamp("alley", 2)
	if fda:
		var on := [[], [], ["ramp_l", "ramp_r"], ["cash"], ["orbit_l", "orbit_r"], ["wagon"]]
		for id in ["ramp_l", "ramp_r", "cash", "orbit_l", "orbit_r", "wagon", "antidote"]:
			v.set_lamp(id, 3 if on[fda_step].has(id) else 0)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"drain":
			return _drain(ball)
		"bumper":
			_bumper(int(id), ball)
			return true
		"sling":
			_add(1000)
			g.view.sling_hit(id.substr(6))
			g.play("sling")
			return true
		"target":
			if id.begins_with("drop"):
				_drop(int(id.substr(4)))
			elif id == "stand_cap":
				_captive()
			else:
				_patient(3 + "abc".find(id.substr(6)))
				g.view.stand_hit(id.substr(6))
			return true
		"ramp_exit":
			_ramp(id)
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _drain(ball: PinPhysics.Ball) -> bool:
	## A resurrection brings a lost ball back from the dead.
	if res <= 0 or g.multiball or g.ball_save > 0.0 or g.tilted or g.phys.balls.size() != 1:
		return false
	res -= 1
	g._count("bm:resurrection")
	g.phys.remove_ball(ball)
	g._serve(true)
	g.ball_save = maxf(g.ball_save, 4.0)
	g.hud.message("RESURRECTION", "BACK FROM THE DEAD", 2.0)
	g.play("organ" if g.sfx.has("organ") else "extra")
	_say("changed", 4.0)
	g.view.flash()
	return true


func _ingredient(k: int) -> void:
	if now_t - float(ing_at[k]) < 0.7 or fda:
		return
	ing_at[k] = now_t
	mix.append(k)
	_add(50000)
	g.play("glug")
	g._count("bm:ingredient")
	if mix.size() >= 3:
		_mix()
	else:
		g.hud.message(ING[k], "%d MORE TO MIX A PRESCRIPTION" % (3 - mix.size()), 1.4)
	_sync()


func _mix() -> void:
	var n := [0, 0, 0, 0]
	for k in mix:
		n[k] += 1
	var key := "%d%d%d%d" % n
	mix.clear()
	var r: Array = RECIPES[key]
	sold += 1
	cash = mini(cash + 1, 9)
	g._count("bm:prescription")
	_add(1000000 + 50000 * potency)
	potency = 0
	var fresh := not book.has(key)
	if fresh:
		book[key] = true
		_add(500000)
		var cf := ConfigFile.new()
		cf.set_value("book", "found", book.keys())
		if not g.bot:
			Disk.save(cf, BOOK_PATH)
		g._count("bm:new_recipe")
	var side := randi() % SIDE.size()
	g.hud.message(String(r[0]), ("NEW RECIPE  %d OF 20 FOUND" % book.size()) if fresh else ("SIDE EFFECT: " + SIDE[side]), 3.2)
	g.play("fizz")
	g.view.flash()
	if toys:
		toys.pop()
	_say(["tested", "bonus", "doctors", "changed"].pick_random(), 5.0)
	_apply(r[1])
	_side(side)
	_treat()
	_sync()


func _apply(e: Dictionary) -> void:
	if e.has("ramp"):
		ramp_t = maxf(ramp_t, float(e["ramp"]))
	if e.has("giant"):
		giant_t = maxf(giant_t, float(e["giant"]))
	if e.has("sway"):
		sway_t = maxf(sway_t, float(e["sway"]))
	if e.has("res"):
		res = mini(res + int(e["res"]), 2)
	if e.has("x"):
		mult = maxi(mult, int(e["x"]))
		x_t = 25.0
	if e.has("balls"):
		_more_balls(int(e["balls"]))
	if sway_t > 100.0 and not g.multiball:
		sway_t = 20.0


func _side(i: int) -> void:
	match i:
		0:
			flip_t = 25.0
		1:
			grav_t = 2.5
		2:
			jumpy_t = 25.0
		3:
			split_n = 1


func _treat() -> void:
	if waiting.is_empty():
		_add(250000)
		return
	var p: int = waiting.pop_front()
	cured[p] = true
	g._count("bm:cured")
	g.bonus_x = mini(g.bonus_x + 1, 5)
	_add(2500000)
	g.hud.message(PATIENTS[p] + " TREATED", CURES[p], 3.4)
	if p == 2:
		g.play("cluck")
	if p < 3:
		g.drops[p] = false                  # the patient goes home, so the target comes back up
		g.phys.set_kind_active("drop%d" % p, true)
		g.view.set_drop(p, false)
	if _cured() >= 6:
		fda_ready = true
		g.hud.message("ALL SIX TREATED", "SHOOT THE WAGON BEFORE THE FDA GETS HERE", 3.4)


func _patient(i: int) -> void:
	g.play("target")
	_add(25000)
	if fda:
		return
	if cured[i]:
		_add(25000)
		return
	if not waiting.has(i):
		waiting.append(i)
		g.hud.message(PATIENTS[i], "IN THE WAITING ROOM  MIX A PRESCRIPTION", 1.8)
		_sync()


func _bumper(i: int, ball: PinPhysics.Ball) -> void:
	g.bumper_hits += 1
	_add(5000 * (3 if jumpy_t > 0.0 else 1))
	g.view.bumper_hit(i)
	g.play("bumper")
	potency = mini(potency + 1, 40)
	if jumpy_t > 0.0 and ball != null:
		ball.vel *= 1.25
	if split_n > 0 and ball != null and g.phys.balls.size() + g.pending < 5 and not fda:
		split_n -= 1
		var b2 := g.phys.add_ball(ball.pos + Vector2(0.0, 1.3), Vector2(-ball.vel.x, absf(ball.vel.y) + 6.0))
		b2.age = 3.0
		g.multiball = true
		g.mb_quick = true
		g.ball_save = maxf(g.ball_save, 8.0)
		g.hud.message("THE BALL SPLITS", "", 1.2)
		g.play("fizz")
		g._count("bm:split")
	if fda and fda_step == 1:
		fda_n += 1
		if fda_n >= 5:
			_fda_next()


func _drop(i: int) -> void:
	if g.drops[i]:
		return
	g.drops[i] = true
	g.phys.set_kind_active("drop%d" % i, false)
	g.view.set_drop(i, true)
	g.play("drop")
	if fda:
		_add(250000)
		if fda_step == 0:
			_fda_next()
		return
	_patient(i)
	if cured[i]:
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _captive() -> void:
	var now := Time.get_ticks_msec()
	if now - cap_at < 400:
		return
	cap_at = now
	g.play("target")
	g.view.stand_hit("cap")
	if toys:
		toys.captive_hit()
	if kick_lit:
		_award(25000, "SMELLING SALTS", 1.0)
	else:
		kick_lit = true
		_add(50000)
		g.hud.message("SMELLING SALTS", "KICKBACK LIT", 1.6)


func _ramp(side: String) -> void:
	g.ramps_ball += 1
	g.view.flash_lamp("ramp_" + side, 0.8)
	g.play("target")
	g._earth()
	if side == "l":
		g.play("rattle")
		if toys:
			toys.strike()
	if fda:
		_add(250000)
		if fda_step == 2:
			_fda_next()
		return
	if ramp_t > 0.0 or g.multiball:
		_award(500000, "RAMPAGE JACKPOT" if ramp_t > 0.0 else "JACKPOT", 1.3)
		g.play("jackpot")
	else:
		_add(100000)
	_ingredient(0 if side == "l" else 2)
	if side == "l" and mix.size() > 0 and mix.size() < 3:
		ing_at[0] = -9.0
		_ingredient(0)                        # the Venom ramp is a double dose


func _sensor(id: String, _speed: float, ball: PinPhysics.Ball) -> bool:
	if id.begins_with("lane"):
		var i := int(id.substr(4))
		var now := Time.get_ticks_msec()
		if now - int(lane_at[i]) < 1500:
			return true
		lane_at[i] = now
		g.play("lane")
		_add(3000)
		if g.skill_time > 0.0:
			g.skill_time = 0.0
			if i == skill_lane:
				_award(250000, "FREE SAMPLE SKILL SHOT", 1.6)
				g.play("jackpot")
		lanes[i] = true
		if lanes[0] and lanes[1]:
			lanes = [false, false]
			g.bonus_x = mini(g.bonus_x + 1, 5)
			g.hud.message("REFILL", "BONUS %dX" % g.bonus_x, 1.5)
		return true
	if id == "antidote":
		if not _held(ball):
			_antidote(ball)
		return true
	if id == "wagon":
		if not _held(ball):
			_wagon(ball)
		return true
	if id == "cash":
		if not _held(ball):
			_cash(ball)
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			_orbit(id.substr(6))
		elif id == "orbit_l" and ball.vel.y > 4.0 and Time.get_ticks_msec() - loop_at < 3500 and not fda:
			loop_at = -10000
			_award(500000, "ROUND THE WAGON LOOP", 1.5)
			g._count("bm:loop")
			g.play("jackpot")
		return true
	if id == "outlane_r" and kick_lit and ball.vel.y > 0.0:
		kick_lit = false
		g._count("bm:kickback")
		ball.vel = Vector2(-1.4, -46.0)
		_add(5000)
		g.hud.message("SMELLING SALTS", "KICKBACK", 1.3)
		g.play("launch")
		return true
	return false


func _orbit(side: String) -> void:
	_add(50000)
	g.view.flash_lamp("orbit_" + side, 0.8)
	g.play("target")
	g._earth()
	if side == "r":
		loop_at = Time.get_ticks_msec()
	if fda:
		if fda_step == 4:
			_fda_next()
		return
	if g.multiball:
		_award(500000, "JACKPOT", 1.2)
	_ingredient(0 if side == "l" else 1)      # the left orbit runs under the rattlesnake


func _antidote(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["bm"]["antidote"][0], 17.9)
	_capture(ball, 1.2, out, Vector2(randf_range(-3.0, 3.0), 14.0), "antidote")
	g.play("clink")
	_reset_drops()
	if fda:
		_add(100000)
		return
	if giant_t > 0.0 or sway_t > 0.0 or grav_t > 0.0 or flip_t > 0.0:
		giant_t = 0.0
		grav_t = 0.0
		flip_t = 0.0
		if not g.multiball:
			sway_t = 0.0
		_award(500000, "ANTIDOTE", 1.6)
		_sync()
	else:
		_award(100000, "ANTIDOTE", 1.2)


func _cash(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["bm"]["cash"][0], 17.9)
	_capture(ball, 1.2, out, Vector2(randf_range(-3.0, 3.0), 14.0), "cash")
	g.play("kaching")
	if fda:
		_add(250000)
		if fda_step == 3:
			_fda_next()
		return
	if cash > 0:
		_award(300000 * cash, "CASH BOX  %d SALES" % cash, 1.8)
		cash = 0
	else:
		_award(50000, "CASH BOX EMPTY", 1.2)


func _wagon(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["scoop_eject"][0], g.table["scoop_eject"][1])
	var vel := Vector2(randf_range(-5.0, 5.0), 15.0)
	g.play("clink")
	if fda:
		_capture(ball, 1.2, out, vel, "wagon")
		if fda_step == 5:
			_escape()
		else:
			_add(100000)
		return
	if fda_ready and not g.multiball:
		fda_ready = false
		_capture(ball, 4.4, out, vel, "wagon")
		_start_fda()
		return
	visits += 1
	if visits % 3 == 0 and not g.multiball and deal == null:
		_capture(ball, 6.0, out, vel, "wagon")
		deal = {"ball": ball, "t": 5.0}
		g.hud.message("LEFT FLIPPER: 500,000", "RIGHT FLIPPER: MYSTERY TONIC", 5.0)
		_say("deal", 2.0)
	else:
		_capture(ball, 1.5, out, vel, "wagon")
	_ingredient(3)


# ------------------------------------------------------------------ the snake-oil salesman's deal
func _deal_tick(dt: float) -> void:
	if deal == null:
		return
	deal["t"] -= dt
	var pick := 0
	if not g.bot and Input.is_action_just_pressed("flip_l"):
		pick = 1
	elif not g.bot and Input.is_action_just_pressed("flip_r"):
		pick = 2
	elif deal["t"] <= 0.0 or (g.bot and deal["t"] < 4.0):
		pick = 1 if (not g.bot or randf() < 0.5) else 2
	if pick == 0:
		return
	var ball: PinPhysics.Ball = deal["ball"]
	deal = null
	for c in captures:
		if c["ball"] == ball:
			c["t"] = 0.6
	g._count("bm:deal_%s" % ("cash" if pick == 1 else "tonic"))
	if pick == 1:
		_award(500000, "A SAFE BET", 1.6)
		g.play("kaching")
		return
	g.play("fizz")
	if toys:
		toys.pop()
	var roll := randf()
	if roll < 0.15:
		g.extra_balls += 1
		g.hud.message("MYSTERY TONIC", "EXTRA BALL", 2.4)
		g.play("extra")
	elif roll < 0.4:
		mult = maxi(mult, 5)
		x_t = 20.0
		g.hud.message("MYSTERY TONIC", "5X SCORING 20 SEC", 2.4)
	elif roll < 0.6:
		res = mini(res + 1, 2)
		g.hud.message("MYSTERY TONIC", "A RESURRECTION", 2.4)
	elif roll < 0.8:
		g.hud.message("MYSTERY TONIC", "UTTER CHAOS", 2.4)
		_apply({"balls": 2, "sway": 999, "giant": 15})
	else:
		_award(5000, "MYSTERY TONIC: TAP WATER", 2.0)
	_sync()


# ------------------------------------------------------------------ the FDA is here
func _start_fda() -> void:
	fda = true
	g._count("bm:fda")
	mix.clear()
	_clear_effects()
	fda_n = 0
	fda_intro = 4.2
	g.view.set_blackout(true)
	g.hud.message("A BLACK SEDAN PULLS IN", "HIDE THE EVIDENCE", 4.0)
	_say("fda")
	g.play("siren")
	_sync()


func _fda_next() -> void:
	fda_step += 1
	fda_n = 0
	g._count("bm:fda_step")
	_add(2500000)
	g.hud.message(FDA_STEPS[fda_step], "%d SEC LEFT" % int(fda_t), 2.6)
	g.play("jackpot")
	g.view.flash()


func _escape() -> void:
	g._count("bm:escape")
	_add(50000000)
	g.hud.message("THE WAGON RIDES INTO THE SUNSET", "50,000,000", 5.0)
	g.play("jackpot")
	_say("soon")
	g.view.flash()
	_end_fda(true)


func _end_fda(won: bool) -> void:
	if not fda:
		return
	fda = false
	fda_intro = 0.0
	g.view.set_blackout(false)
	_reset_drops()
	if won:
		cured = [false, false, false, false, false, false]
		waiting.clear()
		fda_step = 0
	else:
		fda_ready = true
		g.hud.message("THE COAST IS CLEAR FOR NOW", "THE WAGON STARTS THE FDA AGAIN", 2.8)
	_sync()


# ------------------------------------------------------------------ the prescription book
func final_bonus() -> int:
	return sold * 250000


func game_over() -> void:
	g.hud.message("%d PRESCRIPTIONS SOLD  +%s" % [sold, Hud.commas(final_bonus())],
			"RECIPE BOOK: %d OF 20 FOUND" % book.size(), 6.0)
