class_name DaRules
extends RefCounted
## Rules for DEAD AIR. You are the overnight operator of a haunted 1957 broadcast station.
##
## Ghost Recording: the red REC ramp (left) records six seconds of the ball. The green PLAY ramp
##   (upper flipper) replays the newest tape as a ghost ball that scores on everything it touches.
##   Make the same kind of shot as the ghost within two seconds for a Synchronized Shot.
## Rewind: you start with one. Knock down the three Ghost Callers, or call in on the microphone five
##   times, to earn another (two at most). When the ball drains, the last three seconds run
##   backwards and you get another go.
## Programs: the television starts the next channel's program. A program stays on until you finish
##   it, even across balls. Finish all six for channel 13.
## Multiballs: Broadcast Interruption (lock three balls in the tape vault), Ghost Orchestra (three
##   stored tapes, then the television), Signal Overload (charge the tower with bumpers and orbits).

const CH := ["02", "03", "05", "07", "09", "11"]
const PROGRAMS := ["MIDNIGHT MATINEE", "GRAVEYARD SHIFT", "ATTACK FROM MARSDEN", "THE WEATHER REPORT",
		"DIAL M FOR MIDNIGHT", "CARTOON CATASTROPHE"]
const GOALS := ["HIT THE LIT BEACON", "ANY TARGETS  GHOST HITS COUNT TRIPLE", "SHOOT THE RAMPS", "SHOOT THE ORBITS",
		"CALL IN  THEN A RAMP  THEN THE TV", "BOUNCE OFF THE SLINGSHOTS"]
const NEED := [5, 24, 3, 3, 3, 12]
const REC_TICKS := 360          # six seconds
const CHARGE_FULL := 120
const JACKPOT := 10000000
const SHOTS := ["ramp_l", "ramp_r", "orbit_l", "orbit_r", "mic"]

var g: Game
var toys = null
var mult := 1
var tapes: Array = []           # each {"pts": PackedVector3Array, "evs": Array}
var rec = null                  # the recording in progress: {"ball", "pts", "evs"}
var ghosts: Array = []          # tapes being replayed: {"tape", "i", "loop"}
var ghosting := false           # true while a ghost ball's recorded hit is being scored
var plays := 0
var last_live := {}
var last_ghost := {}
var rewinds := 0
var history: Array = []         # the last six seconds of the single ball in play
var rw = null                   # a rewind in progress: {"ball", "i", "to"}
var done := [false, false, false, false, false, false]
var prog := -1
var prog_t := 0.0
var prog_n := 0
var weak := 0
var vault_open := false
var locked := 0
var charge := 0
var mb := ""                    # which multiball is running
var hot := ""                   # the lit jackpot shot in Broadcast Interruption
var lines := [false, false, false]
var mic_n := 0
var lanes := [false, false]
var lane_at := [0, 0]
var skill_lane := 0
var captures: Array = []
var kick_lit := true
var cap_at := 0
var loop_at := -10000
var wiz := false
var wiz_ready := false
var wiz_step := 0
var wiz_n := 0
var wiz_t := 0.0
var wiz_intro := 0.0
var was_multiball := false
var technicolor := 0.0


func setup(game: Game) -> void:
	g = game
	toys = g.view.da_toys
	new_game()


func new_game() -> void:
	mult = 1
	tapes.clear()
	rec = null
	ghosts.clear()
	plays = 0
	rewinds = 1
	history.clear()
	rw = null
	done = [false, false, false, false, false, false]
	prog = -1
	locked = 0
	charge = 0
	mb = ""
	hot = ""
	lines = [false, false, false]
	mic_n = 0
	kick_lit = true
	wiz = false
	wiz_ready = false
	wiz_step = 0
	wiz_intro = 0.0
	was_multiball = false
	technicolor = 0.0
	captures.clear()
	_reset_drops()
	_music(false)
	_sync()


func new_ball() -> void:
	lanes = [false, false]
	skill_lane = randi() % 2
	captures.clear()
	history.clear()
	rec = null
	rw = null
	ghosts.clear()
	mult = 1
	_sync()


func debug(what: String) -> void:
	## --ok=c3 | tapes | orchestra | overload | interrupt | wizard | final | rewind
	if what.begins_with("c"):
		for i in range(mini(int(what.substr(1)), 6)):
			done[i] = true
	elif what == "tapes" or what == "orchestra" or what == "ghost":
		for k in range(3):
			var pts := PackedVector3Array()
			for i in range(REC_TICKS):
				var a := i / 57.0 + k * 2.1
				pts.append(Vector3(-0.7 + cos(a) * (3.0 + k), 24.0 + sin(a * 1.3) * (4.0 + k), 0.0))
			tapes.append({"pts": pts, "evs": [[40, "bumper", "0", 0.0], [200, "ramp_exit", "l", 0.0]]})
		if what == "orchestra":
			_orchestra()
		if what == "ghost":
			for t in tapes:
				_play_tape(t, true)
	elif what == "overload":
		charge = CHARGE_FULL
		_overload()
	elif what == "interrupt":
		_interrupt(Vector2(g.table["da"]["vault"][0], 17.9))
	elif what == "wizard" or what == "final":
		done = [true, true, true, true, true, true]
		_start_wizard()
		wiz_intro = 0.05
		if what == "final":
			wiz_step = 5
	elif what == "rewind":
		rewinds = 2
	elif what == "lock2":
		locked = 2
		for i in range(3):
			_drop(i)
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


func _channels() -> int:
	return done.count(true)


func _next_channel() -> int:
	for i in range(6):
		if not done[i]:
			return i
	return -1


func _multiball(kind: String, balls: int, top: String, bottom: String, voice: String) -> void:
	mb = kind
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 12.0
	for i in range(balls - 1):
		g._serve(true)
	g.hud.message(top, bottom, 2.8)
	g.play("multiball")
	_say(voice, 5.0)
	g.view.flash()
	_music(true)
	_sync()


func _reset_drops() -> void:
	vault_open = false
	for i in range(3):
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _sync() -> void:
	if toys == null:
		return
	toys.set_tape(rec != null, not ghosts.is_empty())
	toys.set_locked(locked)
	toys.set_charge(float(charge) / CHARGE_FULL)
	toys.set_mood(wiz, wiz and wiz_step <= 1)
	var label := "--"
	if wiz or wiz_ready:
		label = "13"
	elif prog >= 0:
		label = CH[prog]
	elif _next_channel() >= 0:
		label = CH[_next_channel()]
	toys.set_channel(label)


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	_record()
	_replay()
	_remember()
	_rewinding()
	technicolor = maxf(0.0, technicolor - dt)
	if prog >= 0:
		prog_t += dt
		if prog == 0 and int(prog_t * 0.25) != int((prog_t - dt) * 0.25):
			weak = (weak + 1 + randi() % 2) % 3            # the monster's weak point moves
	for i in range(captures.size() - 1, -1, -1):
		var c: Dictionary = captures[i]
		c["t"] -= dt
		if c["t"] <= 0.0:
			captures.remove_at(i)
			var b: PinPhysics.Ball = c["ball"]
			if g.phys.balls.has(b):
				g.phys.release(b, c["exit"], c["vel"])
	if wiz_intro > 0.0:
		wiz_intro -= dt
		if wiz_intro <= 0.0:
			mb = "wizard"
			g.multiball = true
			g.mb_quick = true
			wiz_t = 90.0
			g._serve(true)
			g.hud.message("CHANNEL 13  DEAD AIR", "90 SECONDS  RESTORE POWER: BUMPERS", 3.2)
			g.play("organ")
			_music(true)
			if not g.music.playing:
				g.music.play()
	if wiz and wiz_intro <= 0.0:
		wiz_t -= dt
		g.ball_save = maxf(g.ball_save, 2.0)               # nobody is lost during the final broadcast
		if wiz_t <= 0.0:
			_end_wizard(false)
	if was_multiball and not g.multiball:
		_multiball_over()
	was_multiball = g.multiball
	if charge >= CHARGE_FULL and not g.multiball and not wiz and wiz_intro <= 0.0 and rw == null:
		_overload()


func _multiball_over() -> void:
	if wiz:
		_end_wizard(false)
	if mb == "orchestra":
		tapes.clear()
	mb = ""
	hot = ""
	mult = 1
	for gh in ghosts:
		gh["loop"] = false
	_music(false)
	_sync()


# ------------------------------------------------------------------ ghost recording
func _start_rec(ball: PinPhysics.Ball) -> void:
	rec = {"ball": ball, "pts": PackedVector3Array(), "evs": []}
	g.play("clunk")
	_say("rolling", 6.0)
	g.hud.message("RECORDING", "SIX SECONDS OF TAPE", 1.6)
	_sync()


func _record() -> void:
	if rec == null:
		return
	var b: PinPhysics.Ball = rec["ball"]
	var pts: PackedVector3Array = rec["pts"]
	var gone := not g.phys.balls.has(b) or b.state == PinPhysics.HELD
	if not gone:
		pts.append(Vector3(b.pos.x, b.pos.y, b.height))
		rec["pts"] = pts
	if gone or pts.size() >= REC_TICKS:
		var tape = {"pts": pts, "evs": rec["evs"]}
		rec = null
		if pts.size() < 90:
			g.hud.message("TAPE RUINED", "SHOOT REC AGAIN", 1.4)
		else:
			if tapes.size() >= 3:
				tapes.pop_front()
			tapes.append(tape)
			g.play("clunk")
			_award(250000, "RECORDING COMPLETE", 1.6)
			g.hud.message("TAPE %d STORED" % tapes.size(),
					"THE TV STARTS GHOST ORCHESTRA" if tapes.size() >= 3 else "SHOOT THE GREEN PLAY RAMP", 2.0)
		_sync()


func _play_tape(tape: Dictionary, loop: bool) -> void:
	if ghosts.size() >= 3:
		return
	ghosts.append({"tape": tape, "i": 0, "loop": loop})


func _replay() -> void:
	for k in range(ghosts.size() - 1, -1, -1):
		var gh: Dictionary = ghosts[k]
		var tape: Dictionary = gh["tape"]
		var pts: PackedVector3Array = tape["pts"]
		var i: int = gh["i"]
		for e in tape["evs"]:
			if int(e[0]) == i:
				ghosting = true
				_dispatch(String(e[1]), String(e[2]), float(e[3]), null)
				ghosting = false
		i += 1
		if i >= pts.size():
			if gh["loop"]:
				i = 0
			else:
				ghosts.remove_at(k)
				if ghosts.is_empty():
					g.hud.message("END OF TAPE", "", 1.0)
					_sync()
				continue
		gh["i"] = i
	if toys:
		for k in range(3):
			if k < ghosts.size():
				var p: Vector3 = ghosts[k]["tape"]["pts"][ghosts[k]["i"]]
				toys.set_ghost(k, true, p.x, p.y, p.z)
			else:
				toys.set_ghost(k, false)


func _shot(family: String) -> void:
	## A Synchronized Shot is the live ball and a ghost making the same kind of shot within two seconds.
	if ghosts.is_empty() and not ghosting:
		return
	var now := Time.get_ticks_msec()
	var mine := last_ghost if ghosting else last_live
	var other := last_live if ghosting else last_ghost
	if now - int(other.get(family, -99999)) < 2000:
		other.erase(family)
		_add(1000000)
		g.hud.message("SYNCHRONIZED SHOT", Hud.commas(1000000 * mult), 1.8)
		g.play("jackpot")
		g._count("da:sync")
		g.view.flash()
		return
	mine[family] = now


# ------------------------------------------------------------------ rewind
func _remember() -> void:
	if rw != null:
		return
	if g.phys.balls.size() != 1 or g.pending > 0:
		history.clear()
		return
	var b: PinPhysics.Ball = g.phys.balls[0]
	if b.state == PinPhysics.HELD or b.pos.x > g.phys.lane_x:
		history.clear()
		return
	history.append([b.pos, b.vel, b.height, b.state == PinPhysics.FREE])
	if history.size() > 400:
		history.pop_front()


func _try_rewind(ball: PinPhysics.Ball) -> bool:
	if rewinds <= 0 or rw != null or g.multiball or g.ball_save > 0.0 or g.tilted or g.phys.balls.size() != 1:
		return false
	var to := history.size() - 180
	while to >= 0:
		var h: Array = history[to]
		if h[3] and float(h[2]) < 0.05 and (h[0] as Vector2).y < 31.0:
			break
		to -= 1
	if to < 0:
		return false
	rewinds -= 1
	g._count("da:rewind")
	g.phys.hold(ball, ball.pos)
	ball.height = 0.0
	rw = {"ball": ball, "i": history.size() - 1, "to": to}
	g.hud.message("REWIND", "TAKE TWO", 1.8)
	g.play("rewind")
	_say("rewind", 3.0)
	if toys:
		toys.rewind_fx()
	return true


func _rewinding() -> void:
	if rw == null:
		return
	var ball: PinPhysics.Ball = rw["ball"]
	if not g.phys.balls.has(ball):
		rw = null
		return
	var i: int = maxi(int(rw["i"]) - 4, int(rw["to"]))
	rw["i"] = i
	var h: Array = history[i]
	ball.pos = h[0]
	ball.height = float(h[2])
	if i <= int(rw["to"]):
		var v: Vector2 = h[1]
		g.phys.release(ball, h[0], v + Vector2(randf_range(-1.5, 1.5), 0.0))
		history.resize(i)
		rw = null
		g.ball_save = maxf(g.ball_save, 3.0)


# ------------------------------------------------------------------ lamps
func lamps() -> void:
	var v := g.view
	for i in range(2):
		var m := 1 if lanes[i] else 0
		if g.skill_time > 0.0 and i == skill_lane:
			m = 3
		v.set_lamp("lane%d" % i, m)
	for i in range(3):
		var lm := 1 if lines[i] else 0
		if wiz and wiz_step == 4:
			lm = 0 if lines[i] else 3
		v.set_lamp("line%d" % i, lm)
		v.set_lamp("tape%d" % i, 1 if i < tapes.size() else (3 if rec != null and i == tapes.size() else 0))
		v.set_lamp("tower%d" % i, 1 if charge >= (i + 1) * CHARGE_FULL / 3 else (2 if charge > i * CHARGE_FULL / 3 else 0))
	for i in range(2):
		v.set_lamp("rw%d" % i, 1 if i < rewinds else 0)
		v.set_lamp("lock%d" % i, 1 if i < locked else (3 if vault_open and i == locked else 0))
	var nxt := _next_channel()
	for i in range(6):
		v.set_lamp("ch%d" % i, 1 if done[i] else (3 if i == prog else (2 if i == nxt and prog < 0 else 0)))
	v.set_lamp("ch6", 3 if (wiz or wiz_ready) else 0)
	v.set_lamp("vault", 3 if vault_open else 1)
	var tv := 2
	if wiz:
		tv = 3 if wiz_step == 5 else 0
	elif wiz_ready or (tapes.size() >= 3 and not g.multiball) or (prog == 4 and prog_n == 2):
		tv = 3
	elif prog >= 0:
		tv = 1
	v.set_lamp("tv", tv)
	v.set_lamp("mic", 3 if (prog == 4 and prog_n == 0) else 1)
	v.set_lamp("ramp_l", 3 if rec == null else 1)
	v.set_lamp("ramp_r", 3 if (not tapes.is_empty() and ghosts.is_empty()) else (1 if not ghosts.is_empty() else 0))
	v.set_lamp("orbit_l", 1)
	v.set_lamp("orbit_r", 1)
	v.set_lamp("outlane_l", 1 if kick_lit else 0)
	v.set_lamp("cap", 0 if kick_lit else 3)
	v.set_lamp("alley", 2)
	if mb == "interrupt" and hot != "":
		for s in SHOTS:
			v.set_lamp(s, 3 if s == hot else 0)
	if wiz:
		v.set_lamp("orbit_l", 3 if wiz_step == 2 else 0)
		v.set_lamp("orbit_r", 3 if wiz_step == 2 else 0)
		v.set_lamp("ramp_r", 3 if wiz_step == 3 else 0)
		v.set_lamp("ramp_l", 1)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	if kind == "drain":
		return _try_rewind(ball)
	if rec != null and ball == rec["ball"] and kind in ["bumper", "sling", "target", "ramp_exit", "sensor"]:
		rec["evs"].append([(rec["pts"] as PackedVector3Array).size(), kind, id, ball.vel.y])
	return _dispatch(kind, id, val, ball)


func _dispatch(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	## Live balls and ghost balls both come through here. For a ghost, ball is null and val is the
	## recorded ball's speed down the table at that moment.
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
			elif id == "stand_mic":
				_mic()
			elif id == "stand_cap":
				_captive()
			else:
				_line("abc".find(id.substr(6)))
			return true
		"ramp_exit":
			_ramp(id, ball)
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _progress(p: int, n := 1) -> void:
	if prog != p:
		return
	prog_n += n
	if prog_n >= NEED[p]:
		done[p] = true
		prog = -1
		g._count("da:channel_%s" % CH[p])
		g.bonus_x = mini(g.bonus_x + 1, 5)
		_add(5000000)
		g.hud.message(PROGRAMS[p] + " COMPLETE", "CHANNEL %s  5,000,000" % CH[p], 2.8)
		g.play("jackpot")
		_say("ratings", 4.0)
		g.view.flash()
		if _channels() >= 6:
			wiz_ready = true
			g.hud.message("CHANNEL 13 IS OPEN", "SHOOT THE TELEVISION", 3.0)
		_sync()
	else:
		g.hud.message(PROGRAMS[p], "%d TO GO" % (NEED[p] - prog_n), 1.2)


func _jackpot_shot(shot: String) -> bool:
	## Multiball scoring for the main shots. Returns true when it has dealt with the shot.
	if mb == "interrupt":
		if shot == hot:
			_award(JACKPOT, "JACKPOT", 1.6)
			g.play("jackpot")
			g.play("static")
			g._count("da:jackpot")
			g.view.flash()
			var left := SHOTS.duplicate()
			left.erase(hot)
			hot = left.pick_random()
		else:
			_add(250000)
		return true
	if mb == "orchestra":
		_award(1000000, "GHOST ORCHESTRA", 1.0)
		g.play("organ")
		return true
	if mb == "overload" and shot.begins_with("ramp") and not ghosting:
		mult = mini(mult + 1, 6)
		g.hud.message("SIGNAL OVERLOAD", "PLAYFIELD %dX" % mult, 1.4)
		g.play("zap")
		_add(100000)
		return true
	return false


func _bumper(i: int) -> void:
	g.bumper_hits += 1
	_add(5000)
	g.view.bumper_hit(i)
	g.play("bumper")
	if wiz:
		if wiz_step == 1:
			_wiz_hit(8, "POWER RESTORED", "CHARGE THE TOWER: SHOOT AN ORBIT")
		return
	if prog == 0 and i == weak:
		weak = (weak + 1 + randi() % 2) % 3
		_add(250000)
		_progress(0)
	_progress(1, 3 if ghosting else 1)
	if mb == "orchestra":
		_add(100000)
	if not g.multiball:
		charge = mini(charge + 1, CHARGE_FULL)
		if toys:
			toys.set_charge(float(charge) / CHARGE_FULL)


func _sling(side: String) -> void:
	_add(1000)
	g.view.sling_hit(side)
	g.play("sling")
	_progress(1, 3 if ghosting else 1)
	_progress(5)


func _drop(i: int) -> void:
	if ghosting:
		_add(5000)
		return
	if g.drops[i]:
		return
	g.drops[i] = true
	g.phys.set_kind_active("drop%d" % i, false)
	g.view.set_drop(i, true)
	_add(25000)
	g.play("drop")
	_progress(1)
	if g.drops[0] and g.drops[1] and g.drops[2]:
		vault_open = true
		rewinds = mini(rewinds + 1, 2)
		_add(100000)
		g.hud.message("GHOST CALLERS RELEASED", "REWIND EARNED  THE TAPE VAULT IS OPEN", 2.2)
		_say("caller", 10.0)
		g.view.flash()
		_sync()


func _mic() -> void:
	g.play("ding" if g.sfx.has("ding") else "target")
	g.view.stand_hit("mic")
	_shot("target")
	if wiz:
		_add(50000)
		return
	if _jackpot_shot("mic"):
		return
	mic_n += 1
	_progress(1, 3 if ghosting else 1)
	if prog == 4 and prog_n == 0:
		_add(250000)
		_progress(4)
		return
	if mic_n % 5 == 0:
		rewinds = mini(rewinds + 1, 2)
		_add(500000)
		g.hud.message("LONG TIME LISTENER", "REWIND EARNED", 1.8)
		_say("caller", 10.0)
	else:
		_award(25000, "YOU'RE ON THE AIR", 0.9)


func _captive() -> void:
	var now := Time.get_ticks_msec()
	if not ghosting:
		if now - cap_at < 400:
			return
		cap_at = now
	g.play("target")
	g.view.stand_hit("cap")
	if toys:
		toys.captive_hit()
	_progress(1, 3 if ghosting else 1)
	if kick_lit:
		_award(25000, "STATIC SHOCK", 1.0)
	else:
		kick_lit = true
		_add(50000)
		g.hud.message("STATIC SHOCK", "KICKBACK LIT", 1.6)


func _line(i: int) -> void:
	g.play("target")
	g.view.stand_hit("abc"[i])
	_shot("target")
	_progress(1, 3 if ghosting else 1)
	if wiz:
		if wiz_step == 4 and not lines[i]:
			lines[i] = true
			_add(2000000)
			if lines[0] and lines[1] and lines[2]:
				wiz_step = 5
				g.hud.message("THE ENTITY IS BEATEN", "SHOOT THE TELEVISION", 3.0)
				g.play("organ")
				g.view.flash()
			else:
				g.hud.message("WEAK POINT DESTROYED", "%d TO GO" % lines.count(false), 1.6)
		return
	_add(25000)
	lines[i] = true
	if lines[0] and lines[1] and lines[2]:
		lines = [false, false, false]
		g.x2_time = 25.0
		_award(250000, "ALL LINES ARE BUSY", 1.4)
		g.hud.message("ALL LINES ARE BUSY", "2X SCORING 25 SEC", 2.0)
		_say("ratings", 10.0)


func _ramp(side: String, ball: PinPhysics.Ball) -> void:
	g.view.flash_lamp("ramp_" + side, 0.8)
	g.play("target")
	_shot("ramp")
	if not ghosting:
		g.ramps_ball += 1
		g._earth()
	if wiz:
		_add(250000)
		if wiz_step == 3 and side == "r" and not ghosting:
			for t in tapes:
				_play_tape(t, false)
			wiz_step = 4
			lines = [false, false, false]
			_add(5000000)
			g.hud.message("THE GHOSTS ARE LOOSE", "HIT ALL THREE PHONE LINES", 3.0)
			g.play("static")
			_sync()
		return
	_add(100000)
	_progress(2)
	if prog == 4 and prog_n == 1:
		_progress(4)
	if ghosting:
		_jackpot_shot("ramp_" + side)
		return
	var taken := _jackpot_shot("ramp_" + side)
	if side == "l":
		if rec == null and ball != null:
			_start_rec(ball)
		elif not taken:
			g.hud.message("RAMP", Hud.commas(100000 * mult), 0.9)
	else:
		if not tapes.is_empty() and ghosts.is_empty():
			plays += 1
			_play_tape(tapes[tapes.size() - 1], false)
			g.play("clunk")
			g.hud.message("DOUBLE EXPOSURE", "MATCH THE GHOST FOR 1,000,000", 2.0)
			_say("double" if plays % 2 == 0 else "play", 4.0)
			g._count("da:playback")
			_sync()
		elif not taken:
			g.hud.message("NO TAPE LOADED" if tapes.is_empty() else "RAMP",
					"SHOOT THE RED REC RAMP" if tapes.is_empty() else Hud.commas(100000 * mult), 1.2)


func _sensor(id: String, vy: float, ball: PinPhysics.Ball) -> bool:
	if ghosting:
		# val carries the recorded ball's speed down the table
		if id.begins_with("orbit") and vy < -4.0:
			_orbit(id.substr(6))
		elif id.begins_with("lane"):
			_add(3000)
		return true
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
				_award(250000, "STATION ID SKILL SHOT", 1.6)
				g.play("jackpot")
		lanes[i] = true
		if lanes[0] and lanes[1]:
			lanes = [false, false]
			g.bonus_x = mini(g.bonus_x + 1, 5)
			g.hud.message("ON THE AIR", "BONUS %dX" % g.bonus_x, 1.5)
		return true
	if id == "vault":
		if not _held(ball):
			_vault(ball)
		return true
	if id == "tv":
		if not _held(ball):
			_tv(ball)
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			_orbit(id.substr(6))
		elif id == "orbit_r" and ball.vel.y > 4.0 and Time.get_ticks_msec() - loop_at < 3500 and not wiz:
			loop_at = -10000
			_award(500000, "AROUND THE DIAL LOOP", 1.5)
			g._count("da:loop")
			g.play("jackpot")
		return true
	if id == "outlane_l" and kick_lit and ball.vel.y > 0.0:
		kick_lit = false
		g._count("da:kickback")
		ball.vel = Vector2(1.4, -46.0)
		_add(5000)
		g.hud.message("STATIC SHOCK", "KICKBACK", 1.3)
		g.play("launch")
		g.play("zap")
		return true
	if id.begins_with("outlane"):
		if rewinds <= 0:
			_say("lost", 20.0)
		return false
	return false


func _orbit(side: String) -> void:
	_add(50000)
	g.view.flash_lamp("orbit_" + side, 0.8)
	g.play("target")
	_shot("orbit")
	if not ghosting:
		g._earth()
		if side == "l":
			loop_at = Time.get_ticks_msec()
	if toys:
		toys.lightning()
	g.play("zap")
	if wiz:
		if wiz_step == 2:
			wiz_step = 3
			_add(5000000)
			g.hud.message("THE TOWER IS LIVE", "RELEASE THE TAPES: GREEN PLAY RAMP", 3.0)
			g.play("thunder")
		return
	_progress(3)
	if _jackpot_shot("orbit_" + side):
		return
	if not g.multiball:
		charge = mini(charge + 12, CHARGE_FULL)
		g.hud.message("LIGHTNING STRIKES THE TOWER", "SIGNAL %d PERCENT" % int(100.0 * charge / CHARGE_FULL), 1.4)
		_sync()


func _vault(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["da"]["vault"][0], 17.9)
	_capture(ball, 1.3, out, Vector2(randf_range(-3.0, 3.0), 14.0), "vault")
	g.play("clunk")
	if wiz or g.multiball:
		_add(250000)
		return
	if locked < 2:
		locked += 1
		_award(250000 * locked, "BALL %d LOCKED IN THE VAULT" % locked, 1.8)
		captures.pop_back()
		g.phys.remove_ball(ball)
		g._serve(true)
	else:
		captures.pop_back()
		g.phys.remove_ball(ball)
		_interrupt(out)
	_sync()


func _interrupt(out: Vector2) -> void:
	locked = 0
	_reset_drops()
	for i in range(3):
		var b2 := g.phys.add_ball(out + Vector2(-1.1 + 1.1 * i, 0.3), Vector2(-5.0 + 5.0 * i, 13.0))
		b2.age = 3.0
	hot = SHOTS.pick_random()
	g._count("da:interrupt")
	_multiball("interrupt", 1, "BROADCAST INTERRUPTION", "THE FLASHING SHOT IS A 10,000,000 JACKPOT", "multiball")
	g.play("static")


func _orchestra() -> void:
	g._count("da:orchestra")
	for t in tapes:
		_play_tape(t, true)
	_multiball("orchestra", 2, "GHOST ORCHESTRA", "THREE GHOSTS AND TWO LIVE BALLS", "orchestra")


func _overload() -> void:
	charge = 0
	mult = 1
	g._count("da:overload")
	if toys:
		toys.lightning()
	_multiball("overload", 6, "SIGNAL OVERLOAD", "SIX BALLS  EACH RAMP RAISES THE MULTIPLIER", "overload")
	g.play("thunder")


func _tv(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["scoop_eject"][0], g.table["scoop_eject"][1])
	var vel := Vector2(randf_range(-5.0, 5.0), 15.0)
	g.play("static")
	if wiz:
		_capture(ball, 1.2, out, vel, "tv")
		if wiz_step == 5:
			_final_broadcast()
		else:
			_add(100000)
		return
	if wiz_ready and not g.multiball:
		wiz_ready = false
		_capture(ball, 4.4, out, vel, "tv")
		_start_wizard()
		return
	_capture(ball, 1.8, out, vel, "tv")
	if prog == 4 and prog_n == 2:
		_add(1000000)
		_progress(4)
		return
	if g.multiball:
		_jackpot_shot("tv")
		return
	if tapes.size() >= 3:
		_orchestra()
		return
	if prog >= 0:
		_award(50000, "STAY TUNED", 1.0)
		return
	var nxt := _next_channel()
	if nxt < 0:
		_award(250000, "TEST PATTERN", 1.2)
		return
	prog = nxt
	prog_n = 0
	prog_t = 0.0
	weak = randi() % 3
	g._count("da:program")
	_add(100000)
	g.hud.message("CHANNEL %s  %s" % [CH[nxt], PROGRAMS[nxt]], GOALS[nxt], 3.4)
	_say("beyond", 6.0)
	_sync()


# ------------------------------------------------------------------ channel 13
func _start_wizard() -> void:
	wiz = true
	prog = -1
	g._count("da:wizard")
	if wiz_step == 0:
		wiz_step = 1
		wiz_n = 0
	lines = [false, false, false]
	wiz_intro = 4.2
	g.view.set_blackout(true)
	g.music.stop()
	g.play("tvoff")
	g.hud.message("...", "WE'VE BEEN WAITING FOR YOU", 4.0)
	_say("waiting")
	_sync()


func _wiz_hit(need: int, title: String, nxt: String) -> void:
	wiz_n += 1
	if wiz_n >= need:
		wiz_n = 0
		wiz_step = 2
		g.view.set_blackout(false)
		_add(5000000)
		g.hud.message(title, nxt, 3.0)
		g.play("jackpot")
		g.view.flash()
		_sync()


func _final_broadcast() -> void:
	g._count("da:final_broadcast")
	_add(100000000)
	g.hud.message("THE FINAL BROADCAST", "100,000,000", 5.0)
	g.play("jackpot")
	g.play("organ")
	_say("thirteen")
	g.view.flash()
	_end_wizard(true)


func _end_wizard(won: bool) -> void:
	if not wiz:
		return
	wiz = false
	wiz_intro = 0.0
	g.view.set_blackout(false)
	if not g.music.playing:
		g.music.play()
	lines = [false, false, false]
	if won:
		done = [false, false, false, false, false, false]
		wiz_step = 0
		technicolor = 18.0
	else:
		wiz_ready = true
		g.hud.message("SIGNAL LOST", "CHANNEL 13 IS STILL OPEN", 2.6)
		_say("lost", 3.0)
	_sync()


# ------------------------------------------------------------------ ratings
func final_bonus() -> int:
	return _channels() * 1000000


func game_over() -> void:
	var n := _channels()
	g.hud.message("%d OF 6 CHANNELS ON THE AIR  +%s" % [n, Hud.commas(final_bonus())],
			"STAY TUNED" if n < 6 else "A PERFECT BROADCAST", 6.0)
