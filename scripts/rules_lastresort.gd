class_name LrRules
extends RefCounted
## Rules for THE LAST RESORT. You are the night manager of a haunted hotel; survive until sunrise.
##
## Six jobs, in any order. Each earns a golden room key and moves the hotel clock on one hour:
##   service - 5 left-ramp shots deliver room service
##   house   - 4 right-ramp shots finish housekeeping (starts Do Not Disturb, 2X scoring)
##   bag     - drop B-A-G, then feed the suitcase 3 balls (Excess Baggage multiball)
##   lab     - 30 hits on the specimen jars (IT'S ALIVE multiball)
##   lounge  - play 6 lit piano keys in a row (Piano Panic)
##   bell    - ring the reception bell 13 times, then beat The Owner
## The elevator is a mystery shot: it takes the ball to a floor and that floor helps a job along.
## 3:00 AM is the Witching Hour (3-ball multiball). With all six keys the elevator opens on 13.

const JOBS := ["service", "house", "bag", "lab", "lounge", "bell"]
const GUESTS := ["VAMPIRE: NO GARLIC", "WEREWOLF: TOWELS", "MUMMY: PAPER", "INVISIBLE MAN: MIRRORS", "GHOST: BIRTHDAY CAKE"]
const STAFF := {3: "BELLHOP", 5: "CONCIERGE", 7: "ASSISTANT MANAGER", 10: "HOTEL MANAGER"}
const FLOORS := ["BOILER ROOM", "THE LOBBY", "ROOM SERVICE", "THE LAUNDRY", "THE BALLROOM", "THE LABORATORY",
		"HONEYMOON SUITE", "THE CASINO", "SWIMMING POOL", "THE LIBRARY", "THE KITCHEN", "PRESIDENTIAL SUITE",
		"THE PENTHOUSE"]
const REVIEWS := [
	["ANONYMOUS GHOST, ROOM 713", "I ASKED FOR A NON-HAUNTED ROOM"],
	["COUNT VLAD, ROOM 204", "FOUND A SILVER BALL IN MY SOUP"],
	["THE WEREWOLF, ROOM 109", "TOWELS ARRIVED. EVENTUALLY."],
	["THE PIANIST, THE LOUNGE", "A MOST ATTENTIVE NIGHT MANAGER"],
	["THE MUMMY, ROOM 302", "EXCELLENT PAPER. WOULD STAY AGAIN"]]

var g: Game
var toys = null
var hour := 0
var keys := {}
var deliveries := 0
var rush := 0.0
var mess := 0
var bag_open := false
var bag_fed := 0
var charge := 0
var note := 0
var notes := 0
var panic := 0.0
var panic_n := 0
var dings := 0
var owner_hp := 0
var tub := 0
var bubbles := 0.0
var ballroom := 0.0
var clock_n := 0
var vend_n := 0
var lanes := [false, false]
var lane_at := [0, 0]
var skill_lane := 0
var captures: Array = []
var witched := false
var witching := false
var ready13 := false
var wizard := false
var portals := {}
var wiz_jar := 0
var gold_bell := 0
var final := false
var wiz_intro := 0.0
var sunrise := 0.0
var was_multiball := false
var wiz_started := false
var kick_lit := true        # the left outlane's kickback (the laundry chute)
var loop_at := -10000
var cap_at := 0


func setup(game: Game) -> void:
	g = game
	toys = g.view.lr_toys
	new_game()


func new_game() -> void:
	hour = 0
	keys = {}
	deliveries = 0
	mess = 0
	bag_fed = 0
	charge = 0
	notes = 0
	note = randi() % 3
	dings = 0
	owner_hp = 0
	tub = 0
	clock_n = 0
	vend_n = 0
	witched = false
	witching = false
	ready13 = false
	wizard = false
	wiz_started = false
	kick_lit = true
	wiz_intro = 0.0
	was_multiball = false
	final = false
	sunrise = 0.0
	captures.clear()
	_reset_drops()
	_music(false)
	_sync()


func new_ball() -> void:
	rush = 0.0
	panic = 0.0
	bubbles = 0.0
	ballroom = 0.0
	lanes = [false, false]
	skill_lane = randi() % 2
	captures.clear()


func debug(what: String) -> void:
	## --ok=h2 | witching | wizard | final | sunrise | owner
	if what.begins_with("h"):
		hour = int(what.substr(1))
		for i in range(hour):
			keys[JOBS[i]] = true
	elif what == "witching":
		hour = 3
		_witching()
	elif what == "wizard" or what == "final":
		for m in JOBS:
			keys[m] = true
		hour = 6
		_start_wizard()
		wiz_intro = 0.05
		if what == "final":
			for m in JOBS:
				portals[m] = false
			gold_bell = 13
			final = true
			wiz_started = true
	elif what == "sunrise":
		sunrise = 18.0
	elif what == "owner":
		dings = 13
		owner_hp = 3
		bag_open = true
		charge = 20
	_sync()


# ------------------------------------------------------------------ helpers
func _award(n: int, top: String, secs := 1.5) -> void:
	g.add(n)
	g.hud.message(top, Hud.commas(n), secs)


func _time() -> String:
	return "%d:00 AM" % (12 if hour == 0 else hour)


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


func _multiball(balls: int, top: String, bottom: String) -> void:
	if g.multiball:
		g.add(50000)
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


func _jackpot(top: String) -> void:
	_award(75000 + 15000 * hour, top, 1.4)
	g.play("jackpot")


func _key(job: String, title: String) -> void:
	if keys.get(job, false):
		return
	keys[job] = true
	g._count("lr:key_" + job)
	hour = mini(hour + 1, 6)
	g.bonus_x = mini(g.bonus_x + 1, 5)
	g.add(100000)
	g.hud.message(title, "GOLDEN KEY %d OF 6   %s" % [keys.size(), _time()], 2.6)
	g.play("extra")
	g.view.flash()
	if hour == 3 and not witched:
		_witching()
	if keys.size() >= 6:
		ready13 = true
		g.hud.message("THE ELEVATOR STOPS AT 13", "ALL SIX KEYS", 3.0)
	_sync()


func _witching() -> void:
	witched = true
	witching = true
	g._count("lr:witching")
	_multiball(3, "THE WITCHING HOUR", "3:00 AM  EVERY SHOT IS A JACKPOT")
	g.play("organ")
	_sync()


func _sync() -> void:
	if toys == null:
		return
	toys.set_night(hour, witching, wizard, sunrise > 0.0)
	toys.set_bag(bag_open or wizard)
	toys.set_locked(bag_fed)
	toys.set_charge(float(charge) / 30.0)
	toys.set_tub(tub, bubbles > 0.0 or wizard)
	toys.set_boss(owner_hp > 0 or (wizard and gold_bell < 13 and _portals_left() == 0), dings)
	toys.set_ready13(ready13 or final)


func _reset_drops() -> void:
	bag_open = false
	for i in range(3):
		g.drops[i] = false
		g.phys.set_kind_active("drop%d" % i, true)
		g.view.set_drop(i, false)


func _portals_left() -> int:
	var n := 0
	for m in JOBS:
		if portals.get(m, false):
			n += 1
	return n


# ------------------------------------------------------------------ per frame
func tick(dt: float) -> void:
	rush = maxf(0.0, rush - dt)
	panic = maxf(0.0, panic - dt)
	ballroom = maxf(0.0, ballroom - dt)
	if bubbles > 0.0:
		bubbles -= dt
		if bubbles <= 0.0:
			_sync()
	if sunrise > 0.0:
		sunrise -= dt
		if sunrise <= 0.0:
			_sync()
	for i in range(captures.size() - 1, -1, -1):
		var c: Dictionary = captures[i]
		c["t"] -= dt
		if c["t"] <= 0.0:
			captures.remove_at(i)
			var b: PinPhysics.Ball = c["ball"]
			if g.phys.balls.has(b):
				g.phys.release(b, c["exit"], c["vel"])
			if c["kind"] == "elevator" and toys:
				toys.elevator_open()
	if wiz_intro > 0.0:
		wiz_intro -= dt
		if wiz_intro <= 0.0:
			g.view.set_blackout(false)
			g.multiball = true
			g.mb_quick = true
			g.ball_save = 20.0
			for i in range(3):
				g._serve(true)
			g.hud.message("THE 13TH FLOOR", "CLOSE THE SIX PORTALS", 3.0)
			g.play("organ")
			_music(true)
	if was_multiball and not g.multiball:
		if witching:
			witching = false
			_sync()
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
	for i in range(5):
		v.set_lamp("door%d" % i, 1 if (i < deliveries or keys.get("service", false)) else 0)
	for i in range(4):
		v.set_lamp("mess%d" % i, 1 if (i < mess or keys.get("house", false)) else 0)
	for i in range(3):
		v.set_lamp("tub%d" % i, 2 if bubbles > 0.0 else (1 if i < tub else 0))
		v.set_lamp("note%d" % i, 3 if (i == note or panic > 0.0) else 0)
	for i in range(6):
		v.set_lamp("key%d" % i, 1 if keys.get(JOBS[i], false) else 0)
	v.set_lamp("bag", 3 if bag_open else 1)
	v.set_lamp("elevator", 3 if (ready13 or final) else 2)
	v.set_lamp("bell", 3 if owner_hp > 0 else 1)
	v.set_lamp("ramp_l", 3 if rush > 0.0 else 1)
	v.set_lamp("ramp_r", 1)
	v.set_lamp("orbit_l", 2 if bubbles > 0.0 else 1)
	v.set_lamp("orbit_r", 1)
	v.set_lamp("outlane_l", 1 if kick_lit else 0)
	v.set_lamp("cap", 0 if kick_lit else 3)
	v.set_lamp("alley", 2)
	for i in range(2):
		v.set_lamp("lock%d" % i, 1 if i < bag_fed else (3 if bag_open and i == bag_fed else 0))
	if wizard:
		var where := {"service": "ramp_l", "house": "ramp_r", "bag": "bag", "bell": "bell"}
		for k in where:
			v.set_lamp(where[k], 3 if portals.get(k, false) else 0)
		if _portals_left() == 0:
			v.set_lamp("bell", 3 if gold_bell < 13 else 0)
		v.set_lamp("elevator", 3 if final else 0)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"bumper":
			_jar(int(id))
			return true
		"sling":
			_sling(id.substr(6))
			return true
		"target":
			if id.begins_with("drop"):
				_drop(int(id.substr(4)))
			elif id == "stand_bell":
				_bell()
			elif id == "stand_cap":
				_captive()
			else:
				_piano("abc".find(id.substr(6)))
			return true
		"ramp_exit":
			_ramp(id)
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _jar(i: int) -> void:
	g.bumper_hits += 1
	g.add(1000 + 200 * hour)
	g.view.bumper_hit(i)
	g.play("bumper")
	if wizard:
		if portals.get("lab", false):
			wiz_jar += 1
			if wiz_jar >= 8:
				_portal("lab", "LABORATORY SEALED")
		return
	if keys.get("lab", false):
		return
	charge += 1
	if toys:
		toys.set_charge(float(charge) / 30.0)
	if charge >= 30:
		charge = 0
		if toys:
			toys.alive()
		g.play("zap")
		g.say("breakfast", 8.0)
		_key("lab", "IT'S ALIVE")
		_multiball(2, "IT'S ALIVE MULTIBALL", "ALL SHOTS SCORE JACKPOTS")
		_sync()


func _sling(side: String) -> void:
	g.add(500)
	g.view.sling_hit(side)
	g.play("sling")
	if side == "l":
		clock_n += 1
		if clock_n >= 12:
			clock_n = 0
			_award(15000 + 5000 * hour, "CUCKOO", 1.2)
	else:
		vend_n += 1
		if vend_n >= 12:
			vend_n = 0
			g.ball_save = maxf(g.ball_save, 8.0)
			g.hud.message("VENDING MACHINE", "LIFE INSURANCE 8 SEC", 1.6)
			g.say("saved", 15.0)


func _drop(i: int) -> void:
	if g.drops[i]:
		return
	g.drops[i] = true
	g.phys.set_kind_active("drop%d" % i, false)
	g.view.set_drop(i, true)
	g.add(5000)
	g.play("drop")
	if g.drops[0] and g.drops[1] and g.drops[2]:
		bag_open = true
		g.add(25000)
		g.hud.message("THE LUGGAGE IS HUNGRY", "FEED IT 3 BALLS", 1.8)
		g.say("luggage", 10.0)
		g.play("chomp")
		g.view.flash()
		_sync()


func _bell() -> void:
	g.play("ding")
	g.view.stand_hit("bell")
	if toys:
		toys.ding()
	if wizard:
		if portals.get("bell", false):
			_portal("bell", "FRONT DESK PORTAL CLOSED")
		elif _portals_left() == 0 and gold_bell < 13:
			gold_bell += 1
			g.add(500000)
			g.hud.message("THE OWNER", "%d MORE" % (13 - gold_bell) if gold_bell < 13 else "TAKE THE ELEVATOR", 1.2)
			if gold_bell >= 13:
				final = true
				g.play("jackpot")
			_sync()
		else:
			g.add(10000)
		return
	if owner_hp > 0:
		owner_hp -= 1
		if owner_hp <= 0:
			dings = 0
			_award(250000, "EMPLOYEE OF THE MONTH", 2.4)
			g.play("jackpot")
			_key("bell", "THE OWNER DEFEATED")
		else:
			_award(40000, "THE OWNER IS FURIOUS", 1.3)
		_sync()
		return
	if keys.get("bell", false):
		_award(15000, "DING", 0.9)
		return
	dings += 1
	g.add(7500)
	if STAFF.has(dings):
		_award(20000 + 2000 * dings, String(STAFF[dings]) + " SUMMONED", 1.6)
		g.say("complaint", 12.0)
	elif dings >= 13:
		owner_hp = 3
		g.hud.message("THE OWNER", "RING 3 MORE TIMES TO BEAT HIM", 2.2)
		g.play("organ")
		g.view.flash()
	else:
		g.hud.message("DING  %d" % dings, "13 SUMMONS THE OWNER", 0.9)
	_sync()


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
		_award(10000 + 2500 * hour, "MINI BAR", 1.0)
	else:
		kick_lit = true
		g.add(15000)
		g.hud.message("MINI BAR", "LAUNDRY CHUTE KICKBACK LIT", 1.6)


func _piano(i: int) -> void:
	g.play("piano")
	g.view.stand_hit("abc"[i])
	if toys:
		toys.piano()
	if wizard:
		if portals.get("lounge", false):
			_portal("lounge", "LOUNGE PORTAL CLOSED")
		return
	if panic > 0.0:
		panic_n += 1
		_award(20000 * panic_n, "PIANO PANIC", 1.0)
		return
	if i != note:
		g.add(2000)
		return
	notes += 1
	note = (note + 1 + randi() % 2) % 3
	g.add(8000)
	if notes >= 6 and not keys.get("lounge", false):
		notes = 0
		panic = 25.0
		panic_n = 0
		_key("lounge", "SONG COMPLETE")
		g.hud.message("PIANO PANIC", "EVERY KEY IS A JACKPOT", 2.0)
	else:
		g.hud.message("NOTE %d OF 6" % (notes % 6 if not keys.get("lounge", false) else notes), "", 0.9)


func _ramp(side: String) -> void:
	g.ramps_ball += 1
	g.view.flash_lamp("ramp_" + side, 0.8)
	g.play("target")
	g._earth()
	if wizard:
		var key := "service" if side == "l" else "house"
		if portals.get(key, false):
			_portal(key, "CORRIDOR PORTAL CLOSED" if side == "l" else "LAUNDRY PORTAL CLOSED")
		else:
			g.add(25000)
		return
	if g.multiball or ballroom > 0.0:
		_jackpot("JACKPOT" if g.multiball else "BALLROOM WALTZ")
		return
	if side == "l":
		if rush > 0.0:
			_jackpot("ROOM SERVICE RUSH")
		elif keys.get("service", false):
			_award(15000, "ROOM SERVICE", 1.2)
		else:
			g.add(12000)
			g.hud.message(GUESTS[deliveries], "DELIVERY %d OF 5" % (deliveries + 1), 1.7)
			if toys:
				toys.show_guest(deliveries)
			deliveries += 1
			if deliveries >= 5:
				rush = 30.0
				_key("service", "ROOM SERVICE COMPLETE")
	else:
		if toys:
			toys.witch_fly()
		if keys.get("house", false):
			_award(15000, "HOUSEKEEPING", 1.2)
		else:
			mess += 1
			g.add(12000)
			g.hud.message("MESS %d OF 4 CLEANED" % mess, "", 1.4)
			g.say("housekeeping", 20.0)
			if mess >= 4:
				g.x2_time = 30.0
				_key("house", "DO NOT DISTURB")
				g.hud.message("DO NOT DISTURB", "2X SCORING 30 SEC", 2.2)


func _sensor(id: String, _speed: float, ball: PinPhysics.Ball) -> bool:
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
				_award(30000, "MAIL TUBE SKILL SHOT", 1.6)
				g.play("jackpot")
		lanes[i] = true
		if lanes[0] and lanes[1]:
			lanes = [false, false]
			g.bonus_x = mini(g.bonus_x + 1, 5)
			g.hud.message("NO VACANCY", "BONUS %dX" % g.bonus_x, 1.5)
		return true
	if id == "bag":
		if not _held(ball):
			_bag(ball)
		return true
	if id == "elevator":
		if not _held(ball):
			_elevator(ball)
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			_orbit(id.substr(6))
		elif id == "orbit_r" and ball.vel.y > 4.0 and Time.get_ticks_msec() - loop_at < 3500 and not wizard:
			loop_at = -10000                     # up the left side, round the top and down the right: a full loop
			_award(40000 + 10000 * hour, "GRAND TOUR LOOP", 1.5)
			g._count("lr:loop")
			g.play("jackpot")
		return true
	if id == "outlane_l" and kick_lit and ball.vel.y > 0.0:
		kick_lit = false
		g._count("lr:kickback")
		ball.vel = Vector2(1.4, -46.0)            # the laundry chute fires the ball back up the table
		g.add(5000)
		g.hud.message("LAUNDRY CHUTE", "KICKBACK", 1.3)
		g.play("launch")
		return true
	if id.begins_with("outlane"):
		g.say("charged", 20.0)
		return false
	return false


func _orbit(side: String) -> void:
	g.add(7500)
	g.view.flash_lamp("orbit_" + side, 0.8)
	g.play("target")
	g._earth()
	if side == "l":
		loop_at = Time.get_ticks_msec()
	if wizard or side == "r":
		return
	if g.multiball or bubbles > 0.0:
		_jackpot("BUBBLE JACKPOT" if bubbles > 0.0 else "JACKPOT")
		return
	tub += 1
	g.play("bubbles")
	if tub >= 3:
		tub = 0
		bubbles = 25.0
		g.hud.message("BUBBLE TROUBLE", "THE BATH SCORES JACKPOTS", 2.0)
		g.say("pool", 10.0)
	else:
		_award(15000 * tub, "THE BATH IS FILLING", 1.3)
	_sync()


func _bag(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["lr"]["bag"][0], 17.9)
	_capture(ball, 1.3, out, Vector2(randf_range(-3.0, 3.0), 14.0), "bag")
	g.play("chomp")
	if toys:
		toys.chomp()
	if wizard:
		if portals.get("bag", false):
			_portal("bag", "LUGGAGE PORTAL CLOSED")
		return
	if g.multiball:
		_jackpot("LUGGAGE JACKPOT")
		return
	g.say("furniture", 14.0)
	if bag_fed < 2:
		# Luggage Storage: the suitcase keeps this ball and a fresh one comes up the mail tube.
		bag_fed += 1
		_award(40000 * bag_fed, "BALL %d STORED" % bag_fed, 1.6)
		captures.pop_back()
		g.phys.remove_ball(ball)
		g._serve(true)
	else:
		# The third ball bursts it open: all three come back out.
		bag_fed = 0
		_reset_drops()
		_key("bag", "LUGGAGE STORAGE FULL")
		g.multiball = true
		g.mb_quick = true
		g.ball_save = 12.0
		for i in range(2):
			var b2 := g.phys.add_ball(out + Vector2(-0.6 + 1.2 * i, 0.3), Vector2(-4.0 + 8.0 * i, 13.0))
			b2.age = 3.0
		g.hud.message("EXCESS BAGGAGE", "3-BALL MULTIBALL", 2.4)
		g._count("lr:lock_multiball")
		g.play("multiball")
		g.say("multiball", 5.0)
		g.view.flash()
	_sync()


func _elevator(ball: PinPhysics.Ball) -> void:
	var out := Vector2(g.table["scoop_eject"][0], g.table["scoop_eject"][1])
	var vel := Vector2(randf_range(-5.0, 5.0), 15.0)
	if wizard:
		_capture(ball, 1.2, out, vel, "elevator")
		if toys:
			toys.elevator(13)
		if final:
			_late_checkout()
		else:
			g.add(20000)
		return
	if ready13:
		ready13 = false
		_capture(ball, 4.2, out, vel, "elevator")
		if toys:
			toys.elevator(13)
		_start_wizard()
		return
	g.play("doors")
	var stuck := randf() < 0.12
	var f := randi() % 13
	_capture(ball, 3.4 if stuck else 2.0, out, vel, "elevator")
	if toys:
		toys.elevator(f)
	if stuck:
		g.say("elevator", 10.0)
	var name: String = FLOORS[f]
	var label := ("FLOOR %d" % f) if f > 0 else "BASEMENT"
	match f:
		0:
			g.ball_save = maxf(g.ball_save, 10.0)
			g.hud.message(label + ": " + name, "LIFE INSURANCE 10 SEC", 2.0)
		2:
			g.hud.message(label + ": " + name, "A DELIVERY ON THE HOUSE", 2.0)
			if not keys.get("service", false):
				deliveries = mini(deliveries + 1, 4)
		3:
			g.hud.message(label + ": " + name, "ONE MESS CLEANED", 2.0)
			if not keys.get("house", false):
				mess = mini(mess + 1, 3)
		4:
			ballroom = 20.0
			g.hud.message(label + ": " + name, "RAMPS SCORE JACKPOTS 20 SEC", 2.0)
		5:
			charge = mini(charge + 10, 29)
			g.hud.message(label + ": " + name, "THE JARS ARE CHARGING", 2.0)
		7:
			_award([10000, 25000, 50000, 100000].pick_random(), label + ": " + name, 2.0)
		8:
			g.hud.message(label + ": " + name, "THE BATH FILLS", 2.0)
			tub = mini(tub + 1, 2)
		9:
			g.hud.message(label + ": " + name, "A LETTER FOR YOUR STAY", 2.0)
			g._earth()
		11:
			g.hud.message(label + ": " + name, "THREE COMPLAINTS FILED", 2.0)
			if owner_hp <= 0 and not keys.get("bell", false):
				dings = mini(dings + 3, 12)
		_:
			_award(20000 + 5000 * f, label + ": " + name, 2.0)
	g.add(10000)
	_sync()


# ------------------------------------------------------------------ the 13th floor
func _start_wizard() -> void:
	wizard = true
	g._count("lr:wizard")
	if not wiz_started:           # a second visit to floor 13 picks up where the last one ended
		wiz_started = true
		gold_bell = 0
		wiz_jar = 0
		portals = {}
		for m in JOBS:
			portals[m] = true
	final = _portals_left() == 0 and gold_bell >= 13
	wiz_intro = 3.6
	g.view.set_blackout(true)
	g.hud.message("FLOOR 13", "A PROBLEM WITH YOUR RESERVATION", 3.4)
	g.say("reservation")
	for i in range(3):
		g.drops[i] = true
		g.phys.set_kind_active("drop%d" % i, false)
		g.view.set_drop(i, true)
	_sync()


func _portal(key: String, title: String) -> void:
	portals[key] = false
	g._count("lr:portal_" + key)
	_award(2000000, title, 1.8)
	g.play("jackpot")
	g.view.flash()
	if _portals_left() == 0:
		g.hud.message("THE BELL GLOWS GOLD", "RING IT 13 TIMES", 2.6)
		g.play("organ")
	_sync()


func _late_checkout() -> void:
	g._count("lr:late_checkout")
	g.add(100000000)
	g.hud.message("LATE CHECKOUT", "100,000,000", 5.0)
	g.play("jackpot")
	g.say("shift")
	g.view.flash()
	_end_wizard(true)


func _end_wizard(won: bool) -> void:
	wizard = false
	final = false
	wiz_intro = 0.0
	g.view.set_blackout(false)
	_music(false)
	_reset_drops()
	if won:
		hour = 0
		keys = {}
		deliveries = 0
		mess = 0
		bag_fed = 0
		charge = 0
		notes = 0
		dings = 0
		tub = 0
		witched = false
		wiz_started = false
		sunrise = 18.0
	else:
		ready13 = true
		g.hud.message("THE DOORS CLOSE", "THE ELEVATOR STILL STOPS AT 13", 2.4)
	_sync()


# ------------------------------------------------------------------ guest reviews
func stars() -> int:
	return clampi(1 + keys.size() - (1 if keys.size() >= 5 else 0) + (1 if g.score > 5000000 else 0), 1, 5)


func final_bonus() -> int:
	return stars() * 100000


func game_over() -> void:
	var s := stars()
	var r: Array = REVIEWS[s - 1]
	g.hud.message("%d STAR REVIEW  +%s" % [s, Hud.commas(final_bonus())], String(r[1]), 6.0)
