class_name SlRules
extends RefCounted
## Rules for SLINGSHOT. The ball is your spacecraft and the solar system is one continuous trip.
##
## Orbital capture: a ball that enters the gravity well at speed is caught in orbit round the
## planet. It speeds up with every lap. LEFT flipper tightens the orbit, RIGHT widens it, BOTH
## fire the thrusters and let go. Orbits decay; fuel (from the ramps) keeps one alive longer.
## Each world has a mission. Finish it and the transfer window opens: get into orbit (the
## Hyperdrive ramp drops you straight in) and let go while the ball is inside the lit arc to
## slingshot to the next world. Let go outside it and the ball flies back into play.
## Twelve stops: Earth, Moon, Mercury, Venus, Mars, the Asteroid Belt, Jupiter, Saturn, Uranus,
## Neptune, Pluto, and interstellar space, where Beyond the Heliopause is the finale.

const BOOK_PATH := "user://slingshot.cfg"
const NAMES := ["EARTH", "THE MOON", "MERCURY", "VENUS", "MARS", "THE ASTEROID BELT", "JUPITER", "SATURN", "URANUS",
		"NEPTUNE", "PLUTO", "INTERSTELLAR SPACE"]
const NAMES2 := ["VESPER", "LITTLE VESPER", "CINDER", "HALCYON", "TALOS", "THE SHOALS", "GOLIATH", "CORONET", "SIDEWINDER",
		"MAELSTROM", "LANTERN", "THE VOID"]
const MISSION := ["DEPLOY 3 SATELLITES: TARGETS BY THE WELL", "LOW GRAVITY: 5 BUMPER HITS", "TOO HOT: 3 RAMPS OR LAPS IN THE PLANET'S SHADE",
		"THICK AIR: FIND 3 HIDDEN TARGETS", "DUST STORM: 2 RUINS  LEFT ORBIT OR DROP TARGETS", "SMASH ALL 5 ASTEROIDS",
		"FREE THE 4 MOONS: ORBIT LAPS OR DROP TARGETS", "LIGHT ALL 3 RINGS IN ORBIT", "SIDEWAYS GRAVITY: 2 RAMPS OR LEFT ORBITS",
		"DIVE INTO THE DARK SPOT TWICE", "LAST LIGHT: REPAIR THE PROBE  3 TARGETS", ""]
const NEED := [3, 5, 3, 3, 2, 5, 4, 3, 2, 2, 3, 0]
const GRAV := [1.0, 0.55, 1.0, 1.0, 0.8, 1.0, 1.05, 1.0, 1.0, 1.0, 0.85, 0.9]
const PULL := [26.0, 14.0, 30.0, 26.0, 22.0, 20.0, 62.0, 34.0, 26.0, 30.0, 16.0, 30.0]
const REACH := [6.5, 6.0, 6.5, 6.5, 6.5, 6.0, 10.0, 7.0, 6.5, 6.5, 6.0, 7.0]
const MOOD := [Color(1, 1, 1), Color(0.88, 0.92, 1.05), Color(1.12, 0.95, 0.8), Color(1.1, 1.0, 0.72), Color(1.12, 0.82, 0.7),
		Color(0.95, 0.92, 0.88), Color(1.1, 0.95, 0.82), Color(1.08, 1.02, 0.85), Color(0.82, 1.06, 1.06),
		Color(0.8, 0.9, 1.15), Color(0.85, 0.9, 1.05), Color(0.9, 0.8, 1.1)]
const RESUME := true            # a new game picks the trip up at the world the last game reached
const R_MIN := 1.7
const R_MAX := 3.0
const RING_R := [1.7, 2.35, 3.0]

var g: Game
var toys = null
var well := Vector2.ZERO
var now_t := 0.0
var system := 1                 # the second solar system unlocks for good after the finale
var world := 0
var obj_n := 0
var ready := false              # the mission is done and the transfer window is open
var orbit = null                # {"ball", "r", "a", "w", "dir", "t", "laps", "life"}
var cool_t := 0.0
var warp = null                 # a transfer in progress: {"ball", "t"}
var fuel := 2
var vel := 1
var vel_t := 0.0
var parts := 0
var sats := 0
var win_a := 0.0                # where the transfer window is, in radians
var win_w := 1.7                # and how wide
var lanes := [false, false, false]
var lane_at := [-9.0, -9.0, -9.0]
var skill_lane := 0
var flare_in := 55.0
var dilate_t := 0.0
var worm_at := -9.0
var heat := 0.0
var rocks := [false, false, false, false, false]
var rings := [false, false, false]
var uranus_t := 0.0
var vortex_a := 0.0
var vortex_at := -9.0
var probe := 0
var mb := ""
var was_multiball := false
var wiz := false
var wiz_n := 0
var wiz_t := 0.0
var hues: Array = []
var grav2: Array = []
var both_was := false
var orbit_at := -9.0
var stand_at := {}
var saved_world := 0


func setup(game: Game) -> void:
	g = game
	toys = g.view.sl_toys
	well = Vector2(g.table["sl"]["well"][0], g.table["sl"]["well"][1])
	while g.drops.size() < 4:
		g.drops.append(false)
	Disk.wait()
	var cf := ConfigFile.new()
	if cf.load(BOOK_PATH) == OK:
		if bool(cf.get_value("run", "second_system", false)):
			system = 2
		saved_world = clampi(int(cf.get_value("run", "world", 0)), 0, 10)
	new_game()


func new_game() -> void:
	world = 0
	fuel = 2
	vel = 1
	parts = 0
	sats = 0
	mb = ""
	wiz = false
	orbit = null
	warp = null
	was_multiball = false
	flare_in = 55.0
	dilate_t = 0.0
	hues.clear()
	grav2.clear()
	for i in range(12):
		hues.append(Color(1, 1, 1) if system == 1 else Color.from_hsv(randf(), 0.45, 1.0))
		grav2.append(1.0 if system == 1 else randf_range(0.8, 1.2))
	_music("music")
	var start := saved_world if (RESUME and not g.bot) else 0
	_enter(start, false)
	if start > 0:
		g.hud.message("FLIGHT LOG RESTORED", "NOW ORBITING " + _name(start) + "  " + MISSION[start], 5.0)
		g.say("resume", 1.0)


func new_ball() -> void:
	lanes = [false, false, false]
	skill_lane = randi() % 3
	orbit = null
	warp = null
	cool_t = 0.0
	dilate_t = 0.0
	g.phys.ball_time = 1.0
	fuel = maxi(fuel, 1 + sats)
	_apply_world()
	_sync()


func debug(what: String) -> void:
	## --ok=w6 (start at world 6) | ready | wizard | final | flare | dilate | sys2
	if what.begins_with("w") and what.substr(1).is_valid_int():
		_enter(clampi(int(what.substr(1)), 0, 10), false)
	elif what == "ready":
		ready = true
	elif what == "wizard" or what == "final":
		_enter(11, false)
		if what == "final":
			wiz_n = 5
	elif what == "flare":
		flare_in = 1.0
	elif what == "dilate":
		dilate_t = 10.0
	elif what == "sys2":
		system = 2
		new_game()
	_sync()


# ------------------------------------------------------------------ helpers
func _name(i: int) -> String:
	return String(NAMES[i] if system == 1 else NAMES2[i])


func _add(n: int) -> void:
	g.add(n)


func _award(n: int, top: String, secs := 1.5) -> void:
	g.add(n)
	g.hud.message(top, Hud.commas(n), secs)


func _music(which: String) -> void:
	var th: Dictionary = g.table.get("theme", {})
	var path := String(th.get("audio_dir", "")) + which + ".mp3"
	if not ResourceLoader.exists(path):
		return
	if g.music.stream != null and g.music.stream.resource_path == path:
		return
	var st = load(path)
	if st is AudioStreamMP3:
		st.loop = which != "finale"
	var was := g.music.playing
	g.music.stream = st
	if was:
		g.music.play()


func _reset_drops() -> void:
	for i in range(4):
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _progress(n := 1) -> void:
	if ready or wiz or warp != null:
		return
	obj_n += n
	if obj_n >= NEED[world]:
		ready = true
		g._count("sl:mission_%02d" % world)
		win_a = randf() * TAU
		_add(250000)
		g.hud.message("TRANSFER WINDOW OPEN", "SHOOT THE HYPERDRIVE OR THE GRAVITY WELL", 3.0)
		g.play("beep")
		g.say("window", 4.0)
		g.view.flash()
		_sync()
	else:
		g.hud.message(_name(world), "%d TO GO" % (NEED[world] - obj_n), 1.2)


func _save() -> void:
	saved_world = mini(world, 10)
	if g.bot:
		return
	var cf := ConfigFile.new()
	cf.set_value("run", "second_system", system == 2)
	cf.set_value("run", "world", saved_world)
	Disk.save(cf, BOOK_PATH)


func _enter(i: int, announce := true) -> void:
	world = i
	obj_n = 0
	ready = false
	heat = 0.0
	probe = randi() % 6
	rings = [false, false, false]
	uranus_t = 0.0
	win_w = lerpf(1.9, 1.15, float(i) / 10.0)
	_reset_drops()
	for k in range(5):
		rocks[k] = i == 5
		g.phys.set_kind_active("rock%d" % k, rocks[k])
		if toys:
			toys.set_rock(k, rocks[k])
	_apply_world()
	if i == 11:
		_start_wizard()
	elif announce:
		g._count("sl:reached_%02d" % i)
		_save()
		g.hud.message("NOW ORBITING " + _name(i), MISSION[i], 4.0)
		g.say("p%d" % i, 1.0)
	_sync()


func _apply_world() -> void:
	var ph := g.phys
	ph.gravity = float(g.table["gravity"]) * GRAV[world] * float(grav2[world] if grav2.size() > world else 1.0)
	ph.wells = [[well.x, well.y, REACH[world], PULL[world]]]
	ph.drag = 1.1 if world == 3 else 0.0
	ph.gx = 0.0
	if toys:
		toys.set_world(world, hues[world] if hues.size() > world else Color(1, 1, 1))
		toys.set_wormholes(_worms())
		toys.set_mood(MOOD[world], 0.72 if world == 4 else 1.0, 0.9 if world == 6 else 0.4)
		toys.set_dark(world == 10)
		toys.set_vortex(world == 9)
		toys.set_rings(rings, world == 7)
		toys.set_moons(4)


func _worms() -> bool:
	return world == 4 or world == 9 or world == 11 or system == 2


func _sync() -> void:
	if toys == null:
		return
	toys.set_orbit(orbit != null, orbit["r"] if orbit != null else 2.4, ready)
	toys.set_rings(rings, world == 7)
	toys.set_moons((4 - obj_n if not ready else 0) if world == 6 else 0)


func _in_window(a: float) -> bool:
	return absf(wrapf(a - win_a, -PI, PI)) < win_w * 0.5


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	now_t += dt
	cool_t = maxf(0.0, cool_t - dt)
	if vel_t > 0.0:
		vel_t -= dt
		if vel_t <= 0.0:
			vel = 1
	win_a = wrapf(win_a + dt * 0.5, 0.0, TAU)
	_orbit_tick(dt)
	_warp_tick(dt)
	_world_tick(dt)
	# solar flares: a wave of light that throws every ball up the table
	flare_in -= dt
	if flare_in <= 0.0 and warp == null:
		flare_in = randf_range(55.0, 85.0) if world != 2 else randf_range(22.0, 32.0)
		_flare()
	# time dilation: the balls slow down, the flippers do not
	if dilate_t > 0.0:
		dilate_t -= dt
		g.phys.ball_time = 0.45 if dilate_t > 0.0 else 1.0
	if wiz:
		wiz_t -= dt
		g.ball_save = maxf(g.ball_save, 2.0)
		if wiz_t <= 0.0:
			_end_wizard(false)
	if was_multiball and not g.multiball:
		mb = ""
		if wiz:
			_end_wizard(false)
		else:
			_music("music")
	was_multiball = g.multiball


func _world_tick(dt: float) -> void:
	match world:
		2:
			heat = minf(1.0, heat + dt / 30.0)
		8:
			uranus_t += dt
			g.phys.gx = 15.0 * (1.0 if fmod(uranus_t, 24.0) < 12.0 else -1.0)
		9:
			vortex_a += dt * 0.55
			var vp := Vector2(-0.7 + cos(vortex_a) * 5.6, 23.0 + sin(vortex_a * 2.0) * 2.6)
			g.phys.wells = [[well.x, well.y, REACH[9], PULL[9]], [vp.x, vp.y, 4.2, 46.0]]
			if toys:
				toys.set_vortex(true, vp.x, vp.y)
			if now_t - vortex_at > 2.0:
				for b in g.phys.balls:
					if b.state == PinPhysics.FREE and b.pos.distance_to(vp) < 0.95:
						vortex_at = now_t
						b.vel = Vector2(randf_range(-14.0, 14.0), -34.0)
						_award(1000000, "DARK SPOT JACKPOT", 1.6)
						g.play("jackpot")
						g.play("warp")
						g._count("sl:vortex")
						_progress()
						break
		10:
			if toys and not g.phys.balls.is_empty():
				var lead: PinPhysics.Ball = g.phys.balls[0]
				toys.set_dark(true, lead.pos.x, lead.pos.y)


func _flare() -> void:
	g._count("sl:flare")
	g.hud.message("SOLAR FLARE", "RIDE THE WAVE  2X SCORING", 2.2)
	g.say("flare", 8.0)
	g.play("thrust")
	g.x2_time = maxf(g.x2_time, 15.0)
	heat = 0.0
	if toys:
		toys.solar_flare()
	for b in g.phys.balls:
		if b.state == PinPhysics.FREE and b.pos.x < g.phys.lane_x:
			b.vel.y = minf(b.vel.y, 0.0) - 20.0
			_add(100000)


# ------------------------------------------------------------------ orbital capture
func _capture(ball: PinPhysics.Ball, r: float, a: float, dir: float, speed: float) -> void:
	g.phys.hold(ball, ball.pos)
	ball.height = 0.2
	var life := 6.5 + 2.0 * fuel
	fuel = 0
	orbit = {"ball": ball, "r": clampf(r, R_MIN, R_MAX), "a": a, "dir": dir, "w": clampf(speed / maxf(r, 1.0), 3.2, 6.0),
			"t": 0.0, "laps": 0, "life": life, "swept": 0.0}
	both_was = true
	g._count("sl:capture")
	g.play("hum")
	if ready:
		g.hud.message("LET GO IN THE LIT ARC", "BOTH FLIPPERS FIRE THE THRUSTERS", 2.4)
	else:
		g.hud.message("ORBIT ESTABLISHED", "LEFT IN  RIGHT OUT  BOTH TO LET GO", 2.2)
		g.say("orbit", 12.0)
	_sync()


func _orbit_tick(dt: float) -> void:
	if orbit == null:
		return
	var ball: PinPhysics.Ball = orbit["ball"]
	if not g.phys.balls.has(ball):
		orbit = null
		_sync()
		return
	var left := Input.is_action_pressed("flip_l") and not g.bot
	var right := Input.is_action_pressed("flip_r") and not g.bot
	orbit["t"] += dt
	orbit["w"] = minf(float(orbit["w"]) + dt * 0.55, 9.5)
	var step: float = float(orbit["w"]) * dt
	orbit["a"] = wrapf(float(orbit["a"]) + step * float(orbit["dir"]), 0.0, TAU)
	orbit["swept"] += step
	if g.bot:
		left = fmod(now_t, 5.0) < 1.4
		right = fmod(now_t, 5.0) > 3.4
	if left and not right:
		orbit["r"] = maxf(R_MIN, float(orbit["r"]) - dt * 1.5)
	elif right and not left:
		orbit["r"] = minf(R_MAX, float(orbit["r"]) + dt * 1.5)
	# running out of time, the orbit spirals inward
	var over: float = float(orbit["t"]) - float(orbit["life"])
	if over > 0.0:
		orbit["r"] = float(orbit["r"]) - dt * 0.9
	var r: float = orbit["r"]
	var a: float = orbit["a"]
	ball.pos = well + Vector2(cos(a), -sin(a)) * r
	ball.height = 0.25 + 0.2 * sin(a)
	if toys:
		toys.set_orbit(true, r, ready)
	if float(orbit["swept"]) >= TAU:
		orbit["swept"] -= TAU
		orbit["laps"] += 1
		_lap(r)
	# letting go
	var both := left and right
	var fire := both and not both_was
	both_was = both
	if g.bot:
		fire = _bot_fire(a)
	if g.multiball and int(orbit["laps"]) >= 1:
		fire = true
	if over > 0.0 and int(over * 2.0) != int((over - dt) * 2.0) and over < 0.6:
		g.hud.message("ORBIT DECAYING", "FIRE YOUR THRUSTERS", 1.4)
		g.say("decay", 10.0)
	if fire:
		_let_go(false)
	elif r < 1.25:
		_let_go(true)


func _bot_fire(a: float) -> bool:
	## The test bot lets go in the window most of the time once it has done a lap.
	if float(orbit["t"]) < 1.4:
		return false
	if ready or wiz:
		return _in_window(a) and randf() < 0.25 or float(orbit["t"]) > float(orbit["life"]) + 1.0
	return randf() < 0.01 or float(orbit["t"]) > 5.0


func _lap(r: float) -> void:
	var n := 50000 * vel * (1 + sats) * int(orbit["laps"])
	_add(n)
	g.play("lane")
	if world == 6 and not wiz and not ready:
		_moon()
		return
	if world == 2 and not wiz and not ready:
		heat = 0.0
		_progress()
	if world == 7 and not wiz:
		var ring := 0 if r < 2.0 else (1 if r < 2.7 else 2)
		if not rings[ring]:
			rings[ring] = true
			g.hud.message(["INNER RING: JACKPOT CHARGED", "MIDDLE RING: MULTIPLIER UP", "OUTER RING: FUEL COLLECTED"][ring],
					"%d OF 3 RINGS" % rings.count(true), 1.6)
			if ring == 0:
				_add(500000)
			elif ring == 1:
				g.bonus_x = mini(g.bonus_x + 1, 5)
			else:
				fuel = mini(fuel + 2, 5)
			_progress()
			if rings[0] and rings[1] and rings[2]:
				_start_mb("ring", 3, "RINGWORLD MULTIBALL")
			_sync()
			return
	g.hud.message("LAP %d" % int(orbit["laps"]), Hud.commas(n), 0.8)


func _let_go(crashed: bool) -> void:
	var ball: PinPhysics.Ball = orbit["ball"]
	var a: float = orbit["a"]
	var r: float = orbit["r"]
	var dir: float = orbit["dir"]
	var laps: int = orbit["laps"]
	var speed: float = clampf(float(orbit["w"]) * r, 16.0, 36.0)
	orbit = null
	cool_t = 1.3
	g.play("thrust")
	if crashed:
		g._count("sl:crash")
		g.phys.release(ball, well + Vector2(0.0, 1.6), Vector2(randf_range(-5.0, 5.0), 14.0))
		_award(100000, "EMERGENCY LANDING", 1.6)
		g.ball_save = maxf(g.ball_save, 3.0)
		_sync()
		return
	if (ready or wiz) and _in_window(a):
		warp = {"ball": ball, "t": 2.3}
		ball.height = -3.0
		g._count("sl:transfer")
		g.play("warp")
		if toys:
			toys.fly_ship()
		g.view.flash()
		if wiz:
			_assist()
		else:
			var n := 1000000 * (world + 1) * vel
			_add(n)
			g.hud.message("SLINGSHOT TO " + _name(world + 1), Hud.commas(n), 2.6)
			g.say("transfer", 3.0)
		_sync()
		return
	# out of the window, or no window: the ball is flung along its path, faster for every lap
	var tangent := Vector2(-sin(a), -cos(a)) * dir
	g.phys.release(ball, well + Vector2(cos(a), -sin(a)) * r, tangent * speed)
	if ready or wiz:
		g.hud.message("MISSED THE WINDOW", "GET BACK INTO ORBIT", 1.6)
	elif laps > 0:
		_award(100000 * laps * vel, "GRAVITATIONAL SLINGSHOT", 1.4)
	_sync()


func _warp_tick(dt: float) -> void:
	if warp == null:
		return
	warp["t"] -= dt
	if float(warp["t"]) > 0.0:
		return
	var ball: PinPhysics.Ball = warp["ball"]
	warp = null
	if not wiz:
		g.bonus_x = mini(g.bonus_x + 1, 5)
		_enter(world + 1)
	if g.phys.balls.has(ball):
		g.phys.release(ball, well + Vector2(0.0, 3.6), Vector2(randf_range(-4.0, 4.0), 16.0))
	g.ball_save = maxf(g.ball_save, 6.0)
	cool_t = 1.5


# ------------------------------------------------------------------ lamps
func lamps() -> void:
	var v := g.view
	for i in range(3):
		var m := 1 if lanes[i] else 0
		if g.skill_time > 0.0 and i == skill_lane:
			m = 3
		v.set_lamp("lane%d" % i, m)
	# the ring round the well: the transfer window when it is open, otherwise a slow chase
	for i in range(16):
		var a := i * TAU / 16.0
		var m := 0
		if ready or wiz:
			m = 1 if _in_window(a) else 0
		elif orbit != null:
			m = 1 if absf(wrapf(a - float(orbit["a"]), -PI, PI)) < 0.5 else 0
		else:
			m = 1 if (i + int(now_t * 6.0)) % 8 == 0 else 0
		v.set_lamp("w%d" % i, m)
	for i in range(12):
		v.set_lamp("pl%d" % i, 1 if i < world else (3 if i == world else 0))
	for i in range(5):
		v.set_lamp("fuel%d" % i, 1 if i < fuel else 0)
	for i in range(4):
		v.set_lamp("vel%d" % i, 1 if i < vel - 1 else 0)
	v.set_lamp("sat", 1 if sats > 0 else (2 if parts > 0 else 0))
	v.set_lamp("ramp_l", 3 if (ready or wiz) else 2)
	v.set_lamp("ramp_r", 2)
	v.set_lamp("well", 3 if (ready or wiz) else 1)
	var worm := 3 if _worms() else 0
	v.set_lamp("orbit_l", worm if worm > 0 else 1)
	v.set_lamp("orbit_r", worm)
	var keys := "abcdef"
	for i in range(6):
		var lit := 1
		if world == 10 and not ready:
			lit = 3 if i == probe else 0
		elif world == 3:
			lit = 0
		elif world == 10:
			lit = 2
		v.set_lamp("st_" + keys[i], lit)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"bumper":
			g.bumper_hits += 1
			_add(5000)
			g.view.bumper_hit(int(id))
			g.play("bumper")
			if world == 1:
				_progress()
			return true
		"sling":
			_add(1000)
			g.view.sling_hit(id.substr(6))
			g.play("sling")
			return true
		"target":
			if id.begins_with("drop"):
				_drop(int(id.substr(4)))
			elif id.begins_with("rock"):
				_rock(int(id.substr(4)))
			else:
				_stand(id.substr(6))
			return true
		"ramp_exit":
			_ramp(id, ball)
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _stand(key: String) -> void:
	if now_t - float(stand_at.get(key, -9.0)) < 0.35:
		return
	stand_at[key] = now_t
	g.play("target")
	g.view.stand_hit(key)
	_add(25000)
	var i := "abcdef".find(key)
	if world == 0:
		_progress()
	if i >= 3:
		parts += 1
		if parts >= 3 and sats < 3:
			parts = 0
			sats += 1
			g._count("sl:satellite")
			g.bonus_x = mini(g.bonus_x + 1, 5)
			_add(500000)
			g.hud.message("SATELLITE %d BUILT" % sats, "ORBIT LAPS SCORE %dX  MORE FUEL EVERY BALL" % (1 + sats), 2.6)
			g.play("jackpot")
	if world == 3:
		_progress()
	elif world == 10:
		_add(250000 if i == probe else 50000)
		probe = (probe + 1 + randi() % 5) % 6
		g.play("beep")
		_progress()


func _drop(i: int) -> void:
	if g.drops[i]:
		return
	g.drops[i] = true
	g.phys.set_kind_active("drop%d" % i, false)
	g.view.set_drop(i, true)
	_add(25000)
	g.play("drop")
	var all_down: bool = g.drops[0] and g.drops[1] and g.drops[2] and g.drops[3]
	if world == 6 and not wiz and not ready:
		_moon()
		return
	if world == 4:
		g.hud.message("ARTIFACT RECOVERED", "", 1.2)
		_progress()
	elif world == 3 or world == 10:
		_progress()
	if all_down:
		_reset_drops()
		if not wiz:
			dilate_t = 10.0
			g._count("sl:dilation")
			_award(500000, "TIME DILATION", 2.0)
			g.play("warp")


func _moon() -> void:
	## A lap round Jupiter or a drop target frees one of the four big moons.
	var n := mini(obj_n, 3)
	g.hud.message(["IO", "EUROPA", "GANYMEDE", "CALLISTO"][n] + " RELEASED", "%d MOONS TO GO" % (3 - n), 1.5)
	_add(250000)
	_progress()
	_sync()
	if ready:
		_start_mb("galilean", 5, "GALILEAN MULTIBALL")


func _rock(i: int) -> void:
	if not rocks[i]:
		return
	rocks[i] = false
	g.phys.set_kind_active("rock%d" % i, false)
	if toys:
		toys.set_rock(i, false)
	g.play("explode")
	g.view.flash()
	_add(100000)
	if i == 2:
		fuel = mini(fuel + 2, 5)
		g.hud.message("ASTEROID SMASHED", "FUEL RESERVE FOUND", 1.4)
	_progress()


func _start_mb(kind: String, balls: int, title: String) -> void:
	if g.multiball:
		return
	mb = kind
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 12.0
	g._count("sl:" + kind)
	for i in range(balls - 1 - (g.phys.balls.size() - 1)):
		g._serve(true)
	g.hud.message(title, "LAPS AND RAMPS ARE JACKPOTS", 3.0)
	g.play("multiball")
	g.say("multiball", 5.0)
	g.view.flash()
	_music("frenzy")


func _ramp(id: String, ball: PinPhysics.Ball) -> void:
	g.ramps_ball += 1
	g.view.flash_lamp("ramp_" + id, 0.8)
	g.play("target")
	g._earth()
	_add(100000)
	if g.multiball and not wiz:
		_award(1000000, "JACKPOT", 1.2)
		g.play("jackpot")
	if world == 2:
		heat = 0.0
		_progress()
	if not (ready or wiz):
		fuel = mini(fuel + 1, 5)
	if id == "r":
		# Gravity Assist: back-to-back shots build orbital velocity
		vel = mini(vel + 1, 5) if vel_t > 0.0 else 2
		vel_t = 14.0
		g.hud.message("GRAVITY ASSIST", "ORBITAL VELOCITY %dX" % vel, 1.4)
		if world == 8:
			_progress()
		return
	if world == 8:
		_progress()
	# Hyperdrive: the ramp drops the ball straight into orbit
	if orbit == null and warp == null and ball != null and g.phys.balls.has(ball):
		var d := ball.pos - well
		_capture(ball, d.length(), atan2(-d.y, d.x), 1.0, 14.0)


func _sensor(id: String, _speed: float, ball: PinPhysics.Ball) -> bool:
	if id == "well":
		if orbit == null and warp == null and cool_t <= 0.0 and ball.state == PinPhysics.FREE and ball.vel.length() > 11.0:
			var d := ball.pos - well
			var cross := d.x * ball.vel.y - d.y * ball.vel.x
			_capture(ball, d.length(), atan2(-d.y, d.x), -1.0 if cross > 0.0 else 1.0, ball.vel.length())
		return true
	if id.begins_with("lane"):
		var i := int(id.substr(4))
		if now_t - float(lane_at[i]) < 1.0:
			return true
		lane_at[i] = now_t
		g.play("lane")
		_add(3000)
		if g.skill_time > 0.0:
			g.skill_time = 0.0
			if i == skill_lane:
				_award(250000, "LAUNCH WINDOW SKILL SHOT", 1.6)
				g.play("jackpot")
		lanes[i] = true
		if lanes[0] and lanes[1] and lanes[2]:
			lanes = [false, false, false]
			g.bonus_x = mini(g.bonus_x + 1, 5)
			flare_in = 0.5
		return true
	if id.begins_with("worm"):
		if _worms() and ball.vel.y < -6.0 and now_t - worm_at > 1.0 and ball.state == PinPhysics.FREE:
			worm_at = now_t
			var out: Array = g.table["sl"]["worm_out_r" if id == "worm_l" else "worm_out_l"]
			ball.pos = Vector2(out[0], out[1])
			_add(100000)
			g._count("sl:wormhole")
			g.hud.message("WORMHOLE", "100,000", 1.0)
			g.play("worm")
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0 and now_t - orbit_at > 1.5:
			orbit_at = now_t
			_add(50000)
			g.view.flash_lamp(id, 0.8)
			g.play("target")
			g._earth()
			if world == 8:
				_progress()
			elif world == 4:
				g.hud.message("RUINS SIGHTED", "", 1.0)
				_progress()
		return true
	return false


# ------------------------------------------------------------------ beyond the heliopause
func _start_wizard() -> void:
	wiz = true
	wiz_n = 0
	wiz_t = 120.0
	g._count("sl:wizard")
	g.multiball = true
	g.mb_quick = true
	g._serve(true)
	g.hud.message("BEYOND THE HELIOPAUSE", "120 SECONDS  5 GRAVITY ASSISTS: ORBIT AND LET GO IN THE ARC", 5.0)
	g.say("alone")
	_music("finale")
	if not g.music.playing:
		g.music.play()
	if toys:
		toys.set_mood(MOOD[11], 0.9, 2.0)


func _assist() -> void:
	if wiz_n < 5:
		wiz_n += 1
		_add(5000000)
		var past: int = [6, 7, 8, 9, 10][wiz_n - 1]
		if toys:
			toys.set_world(past, hues[past])
		if wiz_n >= 5:
			g.hud.message("ESCAPE VELOCITY", "ONE MORE: LET GO IN THE ARC TO LEAVE THE SOLAR SYSTEM", 4.0)
		else:
			g.hud.message("ASSIST %d OF 5  %s" % [wiz_n, _name(past)], "%d SEC LEFT" % int(wiz_t), 2.4)
		g.play("jackpot")
		return
	# the last one carries the ball out of the solar system
	g._count("sl:escaped")
	_add(100000000)
	g.hud.message("SECOND SOLAR SYSTEM UNLOCKED", "100,000,000", 6.0)
	g.play("jackpot")
	g.view.flash()
	system = 2
	_end_wizard(true)
	world = 0
	_save()


func _end_wizard(won: bool) -> void:
	if not wiz:
		return
	wiz = false
	if won:
		hues.clear()
		grav2.clear()
		for i in range(12):
			hues.append(Color.from_hsv(randf(), 0.45, 1.0))
			grav2.append(randf_range(0.8, 1.2))
		_enter(0, false)
		g.hud.message("AN UNFAMILIAR SYSTEM", "NOW ORBITING " + _name(0), 5.0)
	else:
		# the trip continues: back to Pluto with the window open for another try
		_enter(10, false)
		ready = true
		g.hud.message("FALLING BACK TO " + _name(10), "THE WINDOW IS STILL OPEN", 3.0)
	if not g.multiball:
		_music("music")
	_sync()


# ------------------------------------------------------------------ end of game
func final_bonus() -> int:
	return world * 500000 + sats * 250000


func game_over() -> void:
	g.phys.ball_time = 1.0
	g.hud.message("YOU REACHED " + _name(world) + "  +" + Hud.commas(final_bonus()),
			"%d OF 12 STOPS" % (world + 1), 6.0)
