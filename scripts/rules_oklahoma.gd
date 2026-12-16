class_name OkRules
extends RefCounted
## Rules for OKLAHOMA! Tornado Alley. The shared Game script still runs the ball, the flippers,
## ball save, tilt and bonus; this script owns everything the table's own shots do.
##
## Six missions (any order), each lights a city on the state map:
##   road    - 6 left-ramp shots finish the Route 66 road trip
##   oil     - drop O-I-L, then shoot the open bay 3 times for a GUSHER
##   whale   - feed the Blue Whale 3 times
##   land    - 5 right-ramp shots stake a Land Run claim
##   bison   - 30 bumper hits start a STAMPEDE
##   bedlam  - drive 100 yards with the stadium targets, twice
## The twister in the middle is lit by progress anywhere else; each lit shot raises it one
## EF level. EF5 needs all six missions and starts the wizard mode, THE BIG ONE.

const MISSIONS := ["road", "oil", "whale", "land", "bison", "bedlam"]
const CITY := {"road": "arcadia", "oil": "tulsa", "whale": "catoosa", "land": "okc", "bison": "wichita",
		"bedlam": "stillwater"}
const ROAD_STOPS := ["ROUND BARN", "SODA STOP", "NEON MOTEL", "ROADSIDE DINER", "RED CONVERTIBLE", "STATE LINE SIGN"]
const SODA := [["RED POP", Color(1.0, 0.2, 0.15)], ["LIME POP", Color(0.3, 1.0, 0.3)], ["GRAPE POP", Color(0.7, 0.3, 1.0)],
		["ORANGE POP", Color(1.0, 0.6, 0.1)], ["BLUE POP", Color(0.3, 0.6, 1.0)]]

var g: Game
var toys = null            # OkToys, the animated models
var ef := 0
var twister_lit := false
var done := {}
var road_n := 0
var road_combo := 0
var road_combo_t := 0.0
var road_mode := 0.0
var oil_open := false
var oil_pressure := 0
var whale_n := 0
var claim_n := 0
var land_mode := 0.0
var land_mult := 1
var land_last := ""
var herd := 0
var stampede := 0.0
var yards := 0
var touchdowns := 0
var kick_lit := 0.0
var frenzy := 0.0
var chaser := 0
var soda_i := 0
var soda_t := 0.0
var fair_n := 0
var saloon_n := 0
var horseshoe := false
var lanes := [false, false]
var lane_at := [0, 0]
var skill_lane := 0
var captures: Array = []      # balls sitting in a bay: {ball, t, exit, vel, kind}
var wizard := false
var wiz_left := {}
var wiz_herd := 0
var wiz_final := false
var wiz_intro := 0.0
var after_storm := 0.0
var was_multiball := false
var panhandle := false
var lightning_t := 3.0
var loop_at := -10000
var cap_at := 0


func setup(game: Game) -> void:
	g = game
	toys = g.view.ok_toys
	new_game()


func new_game() -> void:
	ef = 0
	twister_lit = false
	done = {}
	road_n = 0
	oil_open = false
	oil_pressure = 0
	whale_n = 0
	claim_n = 0
	herd = 0
	yards = 0
	touchdowns = 0
	chaser = 0
	fair_n = 0
	saloon_n = 0
	horseshoe = false
	panhandle = false
	wizard = false
	wiz_intro = 0.0
	was_multiball = false
	wiz_final = false
	after_storm = 0.0
	captures.clear()
	_reset_drops()
	_music(false)
	_sync_toys()


func new_ball() -> void:
	road_mode = 0.0
	land_mode = 0.0
	stampede = 0.0
	frenzy = 0.0
	kick_lit = 0.0
	road_combo = 0
	lanes = [false, false]
	skill_lane = randi() % 2
	captures.clear()
	if toys:
		toys.set_stampede(false)


func debug(what: String) -> void:
	## Jumps to a state, for screenshots and testing:  --ok=ef3 | wizard | final | after | modes
	if what.begins_with("ef"):
		ef = int(what.substr(2))
		twister_lit = true
	elif what == "wizard" or what == "final":
		for m in MISSIONS:
			done[m] = true
		_start_wizard()
		wiz_intro = 0.05
		if what == "final":
			for m in MISSIONS:
				wiz_left[m] = false
			wiz_final = true
	elif what == "after":
		after_storm = 18.0
		toys.set_after_storm(true)
	elif what == "modes":
		for m in ["road", "land", "bison"]:
			done[m] = true
		road_n = 6
		claim_n = 5
		oil_open = true
		oil_pressure = 2
		stampede = 20.0
		toys.set_stampede(true)
		touchdowns = 1
		yards = 60
		ef = 2
	_sync_toys()


# ------------------------------------------------------------------ helpers
func _v(n: int) -> int:
	## Storm strength raises every award: +20% per EF level.
	return int(n * (1.0 + 0.2 * ef) / 10.0) * 10


func _award(n: int, top: String, secs := 1.5) -> int:
	var v := _v(n)
	g.add(v)
	g.hud.message(top, Hud.commas(v), secs)
	return v


func _light_twister() -> void:
	if not twister_lit and not wizard:
		twister_lit = true
		g.view.flash_lamp("tornado", 1.0)


func _all_done() -> bool:
	for m in MISSIONS:
		if not done.get(m, false):
			return false
	return true


func _mission(m: String, title: String) -> void:
	if done.get(m, false):
		return
	done[m] = true
	g._count("ok:mission_" + m)
	g.bonus_x = mini(g.bonus_x + 1, 5)
	g.view.flash_lamp("map_" + String(CITY[m]), 2.5)
	var n := 0
	for k in MISSIONS:
		if done.get(k, false):
			n += 1
	g.add(_v(100000))
	g.hud.message(title, "MISSION %d OF 6" % n, 2.4)
	g.play("extra")
	g.view.flash()
	_light_twister()


func _multiball(balls: int, top: String, bottom: String) -> void:
	if g.multiball:
		g.add(_v(50000))
		return
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 12.0
	for i in range(balls - 1):
		g._serve(true)
	g.hud.message(top, bottom, 2.4)
	g.play("multiball")
	g.say("multiball", 5.0)
	g.view.flash()


func _music(storm: bool) -> void:
	var th: Dictionary = g.table.get("theme", {})
	var path := String(th.get("audio_dir", "")) + ("storm.mp3" if storm else "music.mp3")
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


func _sync_toys() -> void:
	if toys == null:
		return
	toys.set_ef(ef, wizard)
	toys.set_pump(oil_open, oil_pressure)
	toys.set_wagon(claim_n)
	toys.set_chaser(chaser)
	toys.set_bottle(SODA[soda_i][1])
	toys.set_score("OK %d  YDS %d" % [touchdowns * 7, yards])


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	road_mode = maxf(0.0, road_mode - dt)
	land_mode = maxf(0.0, land_mode - dt)
	frenzy = maxf(0.0, frenzy - dt)
	kick_lit = maxf(0.0, kick_lit - dt)
	road_combo_t = maxf(0.0, road_combo_t - dt)
	if road_combo_t <= 0.0:
		road_combo = 0
	if stampede > 0.0:
		stampede -= dt
		if stampede <= 0.0 and toys:
			toys.set_stampede(false)
	if after_storm > 0.0:
		after_storm -= dt
		if after_storm <= 0.0 and toys:
			toys.set_after_storm(false)
	# the soda bottle cycles through its flavours
	soda_t -= dt
	if soda_t <= 0.0:
		soda_t = 2.5
		soda_i = (soda_i + 1) % SODA.size()
		if toys:
			toys.set_bottle(SODA[soda_i][1])
	# lightning once the storm is up
	if ef >= 2 or wizard:
		lightning_t -= dt
		if lightning_t <= 0.0:
			lightning_t = randf_range(1.2, 3.0) if wizard else randf_range(3.0, 9.0) / float(ef)
			if toys:
				toys.lightning()
			if g.state == Game.PLAY and randf() < 0.3:
				g.play("thunder")
	# balls sitting in a bay
	for i in range(captures.size() - 1, -1, -1):
		var c: Dictionary = captures[i]
		c["t"] -= dt
		if c["t"] <= 0.0:
			captures.remove_at(i)
			var b: PinPhysics.Ball = c["ball"]
			if g.phys.balls.has(b):
				g.phys.release(b, c["exit"], c["vel"])
				if c["kind"] == "whale" and toys:
					toys.whale_spit()
	# the wizard mode's opening: the table goes dark, then the balls come
	if wiz_intro > 0.0:
		wiz_intro -= dt
		if wiz_intro <= 0.0:
			g.view.set_blackout(false)
			g.multiball = true
			g.mb_quick = true
			g.ball_save = 20.0
			for i in range(3):
				g._serve(true)
			g.hud.message("EF5: THE BIG ONE", "SAVE OKLAHOMA", 3.0)
			g.play("siren")
			_music(true)
	# a multiball that has drained down to one ball
	if was_multiball and not g.multiball:
		if wizard:
			_end_wizard(false)
	was_multiball = g.multiball


func lamps() -> void:
	var v := g.view
	for i in range(2):
		var m := 1 if lanes[i] else 0
		if g.skill_time > 0.0 and i == skill_lane:
			m = 3
		v.set_lamp("lane%d" % i, m)
	for i in range(6):
		v.set_lamp("ef%d" % i, 1 if i < ef else (2 if i == ef and twister_lit else 0))
		v.set_lamp("road%d" % i, 1 if (i < road_n or done.get("road", false)) else 0)
	for i in range(5):
		v.set_lamp("claim%d" % i, 1 if (i < claim_n or done.get("land", false)) else 0)
	for i in range(3):
		v.set_lamp("yard%d" % i, 1 if yards >= 30 * (i + 1) else 0)
	v.set_lamp("td", 3 if kick_lit > 0.0 else (1 if touchdowns > 0 else 0))
	for m in MISSIONS:
		v.set_lamp("map_" + String(CITY[m]), 1 if done.get(m, false) else 0)
	v.set_lamp("map_norman", 1 if touchdowns > 0 else 0)
	v.set_lamp("map_panhandle", 1 if panhandle else 0)
	v.set_lamp("oil", 3 if (oil_open and not wizard) else 1)
	v.set_lamp("tornado", 3 if (twister_lit or wiz_final) else 0)
	v.set_lamp("whale", 2 if whale_n > 0 else 1)
	v.set_lamp("ramp_l", 3 if road_mode > 0.0 else 1)
	v.set_lamp("ramp_r", 3 if land_mode > 0.0 else 1)
	v.set_lamp("orbit_r", 3 if kick_lit > 0.0 else 1)
	v.set_lamp("orbit_l", 2)
	v.set_lamp("outlane_r", 1 if horseshoe else 0)
	v.set_lamp("cap", 0 if horseshoe else 3)
	v.set_lamp("alley", 2)
	for i in range(2):
		v.set_lamp("lock%d" % i, 1 if i < whale_n else 0)
	if wizard:
		var where := {"whale": "whale", "oil": "oil", "road": "ramp_l", "land": "ramp_r", "bedlam": "orbit_r"}
		for k in where:
			v.set_lamp(where[k], 3 if wiz_left.get(k, false) else 0)
		v.set_lamp("tornado", 3 if wiz_final else 0)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"bumper":
			_bumper(int(id))
			return true
		"sling":
			_sling(id.substr(6))
			return true
		"target":
			if id.begins_with("drop"):
				_drop(int(id.substr(4)))
			elif id == "stand_cap":
				_captive()
			else:
				_stadium(id.substr(6))
			return true
		"ramp_exit":
			_ramp(id)
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _bumper(i: int) -> void:
	g.bumper_hits += 1
	g.add(_v(1000) * (5 if stampede > 0.0 else 1))
	g.view.bumper_hit(i)
	g.play("bumper")
	if wizard and wiz_left.get("bison", false):
		wiz_herd += 1
		if wiz_herd >= 8:
			_wizard_shot("bison", "BISON ROUNDED UP")
		return
	if stampede > 0.0 or wizard:
		return
	herd += 1
	if toys:
		toys.set_herd(float(herd) / 30.0)
	if herd >= 30:
		herd = 0
		stampede = 25.0
		if toys:
			toys.set_stampede(true)
		g.hud.message("STAMPEDE", "BUMPERS SCORE 5X", 2.2)
		g.say("stampede", 6.0)
		g.play("jackpot")
		_mission("bison", "BISON STAMPEDE")


func _sling(side: String) -> void:
	g.add(500)
	g.view.sling_hit(side)
	g.play("sling")
	if side == "l":
		fair_n += 1
		if fair_n >= 12:
			fair_n = 0
			var prize: Array = [["BLUE RIBBON", 25000], ["CORN DOG", 10000], ["ONION BURGER", 40000],
					["FERRIS WHEEL", 15000]].pick_random()
			_award(prize[1], "STATE FAIR: " + String(prize[0]), 1.6)
			g.play("target")
	else:
		saloon_n += 1
		if saloon_n >= 12 and not horseshoe:
			saloon_n = 0
			horseshoe = true
			g.hud.message("LUCKY HORSESHOE", "RIGHT OUTLANE KICKBACK", 1.8)
			g.play("target")


func _captive() -> void:
	var now := Time.get_ticks_msec()
	if now - cap_at < 400:
		return
	cap_at = now
	g.play("target")
	g.view.stand_hit("cap")
	if toys:
		toys.captive_hit()
	if horseshoe:
		_award(10000, "STORM CELLAR", 1.0)
	else:
		horseshoe = true
		g._count("ok:captive")
		g.add(15000)
		g.hud.message("STORM CELLAR", "LUCKY HORSESHOE KICKBACK LIT", 1.6)


func _reset_drops() -> void:
	oil_open = false
	for i in range(3):
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _drop(i: int) -> void:
	if g.drops[i]:
		return
	g.drops[i] = true
	g.phys.set_kind_active("drop%d" % i, false)
	g.view.set_drop(i, true)
	g.add(_v(5000))
	g.play("drop")
	if g.drops[0] and g.drops[1] and g.drops[2]:
		oil_open = true
		g.add(_v(25000))
		g.hud.message("PUMPJACK RUNNING", "SHOOT FOR BLACK GOLD", 1.8)
		g.view.flash()
		_light_twister()
		_sync_toys()


func _stadium(_key: String) -> void:
	g.play("target")
	g.view.stand_hit(_key)
	if wizard:
		if wiz_left.get("bedlam", false):
			_wizard_shot("bedlam", "STADIUM CLEARED")
		return
	_yards(10 if frenzy <= 0.0 else 30)


func _yards(n: int) -> void:
	yards += n
	g.add(_v(4000))
	if yards >= 100:
		yards = 0
		touchdowns += 1
		kick_lit = 20.0
		_award(75000, "TOUCHDOWN", 2.0)
		g.say("touchdown", 6.0)
		g.play("cheer")
		g.view.flash()
		_light_twister()
		if touchdowns >= 2 and not done.get("bedlam", false):
			frenzy = 30.0
			_mission("bedlam", "BEDLAM FRENZY")
	else:
		g.hud.message("FIRST DOWN" if yards % 30 == 0 else "%d YARD LINE" % yards, "", 1.0)
	_sync_toys()


func _ramp(side: String) -> void:
	g.ramps_ball += 1
	g.view.flash_lamp("ramp_" + side, 0.8)
	g.play("target")
	g._earth()
	if wizard:
		var key := "road" if side == "l" else "land"
		if wiz_left.get(key, false):
			_wizard_shot(key, "ROUTE 66 EVACUATED" if side == "l" else "WAGON RESCUED")
		else:
			g.add(_v(25000))
		return
	_light_twister()
	if g.multiball:
		_award(75000, "JACKPOT", 1.4)
		g.play("jackpot")
		if toys:
			toys.cow_fly()
		g.say("cow", 12.0)
		return
	if side == "l":
		road_combo = road_combo + 1 if road_combo_t > 0.0 else 1
		road_combo_t = 7.0
		if road_combo == 6:
			g.add(6666666)
			g.hud.message("RED DIRT ROYALTY", "6,666,666", 3.0)
			g.play("jackpot")
		if road_mode > 0.0:
			_award(40000 * road_combo, "HIGHWAY JACKPOT", 1.4)
			g.play("jackpot")
		elif done.get("road", false):
			_award(10000 * road_combo, "ROAD TRIP COMBO %dX" % road_combo, 1.3)
		else:
			g.add(_v(10000 * road_combo))
			# the side ramp is a hard shot from the upper flipper, so each one covers two stops
			road_n = mini(road_n + 2, 6)
			g.hud.message(ROAD_STOPS[road_n - 1], "STOP %d OF 6" % road_n, 1.6)
			g.say("route", 25.0)
			if road_n >= 6:
				road_mode = 30.0
				_mission("road", "ROAD TRIP COMPLETE")
	else:
		if land_mode > 0.0:
			land_mult = mini(land_mult + 1, 6)
			_award(20000 * land_mult, "LAND RUSH %dX" % land_mult, 1.4)
			g.play("jackpot")
		elif done.get("land", false):
			_award(15000, "LAND RUN", 1.2)
		else:
			claim_n += 1
			g.add(_v(12000))
			g.hud.message("TERRITORY %d OF 5" % claim_n, "", 1.4)
			g.play("whinny")
			g.say("dirt", 25.0)
			if claim_n >= 5:
				land_mode = 30.0
				land_mult = 1
				_mission("land", "CLAIM STAKED")
		_sync_toys()
	# in the timed modes the other ramp keeps the multiplier alive
	if land_mode > 0.0 and side == "l":
		land_mult = mini(land_mult + 1, 6)


func _sensor(id: String, speed: float, ball: PinPhysics.Ball) -> bool:
	if id.begins_with("lane"):
		var i := int(id.substr(4))
		var now := Time.get_ticks_msec()
		if now - int(lane_at[i]) < 1500:
			return true
		lane_at[i] = now
		g.play("lane")
		g.add(3000)
		if g.skill_time > 0.0:
			g.skill_time = 0.0
			if i == skill_lane:
				panhandle = true
				_award(50000, "THREAD THE PANHANDLE", 1.8)
				g.play("jackpot")
				_light_twister()
			else:
				_award(10000, "SUNDAY DRIVE", 1.4)
		lanes[i] = true
		if lanes[0] and lanes[1]:
			lanes = [false, false]
			g.x2_time = 15.0
			g.hud.message("SCISSORTAIL", "2X SCORING 15 SEC", 1.8)
			g.play("jackpot")
		return true
	if id == "oilhole":
		if _held(ball):
			return true
		_oil(ball)
		return true
	if id == "tornado":
		if _held(ball):
			return true
		_twister(ball)
		return true
	if id == "whale":
		if _held(ball):
			return true
		_whale(ball)
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			if id == "orbit_l":
				loop_at = Time.get_ticks_msec()
			_orbit(id.substr(6))
		elif id == "orbit_r" and ball.vel.y > 4.0 and Time.get_ticks_msec() - loop_at < 3500 and not wizard:
			loop_at = -10000                     # up the left side, round the top and down the right
			_award(40000, "TORNADO ALLEY LOOP", 1.5)
			g._count("ok:loop")
			g.play("jackpot")
			_light_twister()
		return true
	if id == "outlane_r" and horseshoe and ball.vel.y > 0.0:
		horseshoe = false
		ball.vel = Vector2(-1.4, -46.0)           # the horseshoe kicks the ball back up the table
		g._count("ok:kickback")
		g.add(5000)
		g.hud.message("LUCKY HORSESHOE", "KICKBACK", 1.3)
		g.play("launch")
		return true
	return false     # inlanes, outlanes and the spinner behave as on every table


func _orbit(side: String) -> void:
	g.add(_v(7500))
	g.view.flash_lamp("orbit_" + side, 0.8)
	g.play("target")
	g._earth()
	if wizard:
		if side == "r" and wiz_left.get("bedlam", false):
			_wizard_shot("bedlam", "STADIUM CLEARED")
		return
	if side == "l":
		# the soda bottle: collect whatever flavour is showing
		var pop: Array = SODA[soda_i]
		match soda_i:
			0: _award(30000, String(pop[0]))
			1:
				_light_twister()
				g.hud.message(String(pop[0]), "TWISTER LIT", 1.4)
			2:
				g.ball_save = maxf(g.ball_save, 10.0)
				g.hud.message(String(pop[0]), "BALL SAVE", 1.4)
			3: _yards(30)
			_:
				g.x2_time = maxf(g.x2_time, 12.0)
				g.hud.message(String(pop[0]), "2X SCORING", 1.4)
	else:
		if kick_lit > 0.0:
			kick_lit = 0.0
			_award(50000, "EXTRA POINT IS GOOD", 1.8)
			g.play("cheer")
			if toys:
				toys.kick()
		else:
			_yards(10)
	# either orbit moves the storm chaser closer
	chaser += 1
	if chaser >= 3:
		chaser = 0
		_award(60000, "STORM INTERCEPTED", 1.8)
		g.say("chasers", 8.0)
		_light_twister()
	_sync_toys()


func _oil(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["ok"]["oil"][0], 17.9)
	_capture(ball, 1.3, out, Vector2(randf_range(-3.0, 3.0), 14.0), "oil")
	if wizard:
		if wiz_left.get("oil", false):
			_wizard_shot("oil", "DERRICK SHUT DOWN")
		return
	oil_pressure += 1
	_award(60000 * oil_pressure, "BLACK GOLD", 1.8)
	g.play("gusher")
	g.say("oil", 10.0)
	_light_twister()
	if toys:
		toys.gusher()
	if oil_pressure >= 3:
		oil_pressure = 0
		_reset_drops()
		_mission("oil", "GUSHER")
		_multiball(2, "GUSHER MULTIBALL", "ALL SHOTS SCORE JACKPOTS")
	_sync_toys()


func _whale(ball: PinPhysics.Ball) -> void:
	var bh: Array = g.table["ok"]["blowhole"]
	_capture(ball, 1.5, Vector2(bh[0], bh[1]), Vector2(randf_range(-2.0, 1.0), 3.0), "whale")
	g.play("gulp")
	if toys:
		toys.whale_gulp()
	if wizard:
		if wiz_left.get("whale", false):
			_wizard_shot("whale", "BLUE WHALE SAVED")
		return
	g.say("whale", 10.0)
	_light_twister()
	if g.multiball:
		_award(75000, "WHALE JACKPOT", 1.4)
		return
	if whale_n < 2:
		# the whale keeps this ball; a fresh one is served
		whale_n += 1
		_award(30000 * whale_n, "BALL %d SWALLOWED" % whale_n, 1.6)
		captures.pop_back()
		g.phys.remove_ball(ball)
		g._serve(true)
	else:
		# the third ball is too much: it spits all three back
		whale_n = 0
		_mission("whale", "WHALE OF A TIME")
		g.multiball = true
		g.mb_quick = true
		g.ball_save = 12.0
		var front := Vector2(g.table["ok"]["whale"][0], 17.9)
		for i in range(2):
			var b2 := g.phys.add_ball(front + Vector2(-0.6 + 1.2 * i, 0.3), Vector2(-4.0 + 8.0 * i, 13.0))
			b2.age = 3.0
		g.hud.message("WHALE MULTIBALL", "3 BALLS", 2.4)
		g._count("ok:whale_multiball")
		g.play("multiball")
		g.say("multiball", 5.0)
		g.view.flash()


func _twister(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["scoop_eject"][0], g.table["scoop_eject"][1])
	if toys:
		toys.vortex()
	if wizard:
		_capture(ball, 1.2, out, Vector2(randf_range(-5.0, 5.0), 16.0), "tornado")
		if wiz_final:
			_eye_of_the_storm()
		else:
			g.add(_v(20000))
		return
	if not twister_lit:
		_capture(ball, 1.0, out, Vector2(randf_range(-5.0, 5.0), 15.0), "tornado")
		g.add(_v(5000))
		g.hud.message("TWISTER", "HIT ANOTHER SHOT TO LIGHT IT", 1.4)
		g.play("wind")
		return
	twister_lit = false
	if ef >= 4:
		if _all_done():
			_capture(ball, 4.2, out, Vector2(randf_range(-4.0, 4.0), 15.0), "tornado")
			_start_wizard()
		else:
			_capture(ball, 1.4, out, Vector2(randf_range(-5.0, 5.0), 15.0), "tornado")
			var left := 0
			for m in MISSIONS:
				if not done.get(m, false):
					left += 1
			_award(100000, "EF4 TWISTER", 1.6)
			g.hud.message("EF4 TWISTER", "%d MISSIONS TO THE BIG ONE" % left, 2.0)
			g.play("siren")
		return
	ef += 1
	g._count("ok:ef%d" % ef)
	_capture(ball, 1.6, out, Vector2(randf_range(-5.0, 5.0), 15.0 + ef), "tornado")
	_award(25000 * ef, "TWISTER NOW EF%d" % ef, 2.0)
	g.play("wind" if ef < 3 else "siren")
	g.say(["breezy", "breezy", "cloud", "barn", "chasers"][ef], 6.0)
	g.view.flash()
	if toys and ef >= 2:
		toys.cow_fly()
	_sync_toys()


# ------------------------------------------------------------------ wizard mode
func _start_wizard() -> void:
	wizard = true
	g._count("ok:wizard")
	wiz_final = false
	wiz_herd = 0
	wiz_left = {}
	for m in MISSIONS:
		wiz_left[m] = true
	ef = 5
	wiz_intro = 3.6
	g.view.set_blackout(true)
	g.hud.message("WEATHER RADIO", "GET UNDERGROUND", 3.4)
	g.say("underground")
	g.music.stop()
	g.music.play()
	for i in range(3):
		g.drops[i] = true
		g.phys.set_kind_active("drop%d" % i, false)
		g.view.set_drop(i, true)
	_sync_toys()
	if toys:
		toys.cow_fly()


func _wizard_shot(key: String, title: String) -> void:
	g._count("ok:wizard_shot_" + key)
	wiz_left[key] = false
	_award(2000000, title, 1.8)
	g.play("jackpot")
	g.view.flash()
	if toys:
		toys.lightning()
	var left := 0
	for m in MISSIONS:
		if wiz_left.get(m, false):
			left += 1
	if left == 0:
		wiz_final = true
		g.hud.message("SHOOT THE TWISTER", "EYE OF THE STORM", 2.6)
		g.play("siren")


func _eye_of_the_storm() -> void:
	g._count("ok:eye_of_the_storm")
	g.add(100000000)
	g.hud.message("THE EYE OF THE STORM", "100,000,000", 5.0)
	g.play("jackpot")
	g.play("moo")
	g.say("cowfine")
	g.view.flash()
	_end_wizard(true)


func _end_wizard(won: bool) -> void:
	wizard = false
	wiz_final = false
	wiz_intro = 0.0
	g.view.set_blackout(false)
	_music(false)
	_reset_drops()
	if won:
		ef = 0
		done = {}
		road_n = 0
		claim_n = 0
		whale_n = 0
		oil_pressure = 0
		touchdowns = 0
		yards = 0
		after_storm = 18.0
		if toys:
			toys.set_after_storm(true)
	else:
		ef = 3
		g.hud.message("THE STORM PASSES", "REBUILD IT TO EF5", 2.4)
		g.say("blowover")
	_sync_toys()
