class_name FfRules
extends RefCounted
## Rules for FOUNDING FATHERS: STOP THE PRESSES! You are the apprentice on the night shift. A
## silver ball has jammed the press and scrambled the dates in tomorrow's paper.
##
## The First Edition: VOTE ramp (Jul 2), then PRINT (Jul 4), then SIGN ramp (Aug 2), in order.
##   100,000 for each right shot, 10,000 and a hint for a wrong one. Progress carries between balls.
## Extra! Extra! (3-ball multiball): a ramp inks the press, PRINT issues 50 copies for 250,000.
##   Four batches (200 copies) light the bell loop for 1,000,000.
## The Committee of Five: left bank, VOTE, PRINT, SIGN and right bank each seat one member. Then
##   PRINT for 500,000.
## The Baltimore Edition: clear both banks of type, PRINT the Goddard broadside, ring the bell
##   for 1,000,000.
## Stop the Presses! (after all three editions): the date sequence again in 30 seconds with no
##   shot hints. Each right shot turns a garbled headline into the real story. A miss costs time
##   only. 1,776,000 and the illustrated front page. Retry at the bell.
## Everything here follows Press-Rules.txt. Where that sheet gives no number (the time a miss
## costs, scores for bumpers and the like) the value is marked "not in the sheet".
## Copy Desk: before balls two and three, a two-choice question. Left or right flipper answers,
##   both skip. A right answer doubles the next made shot. The answer is always given.

const SHOTS := ["vote", "print", "sign"]
const DATE := ["JULY 2: CONGRESS VOTES FOR INDEPENDENCE", "JULY 4: DECLARATION ADOPTED  DUNLAP PRINTS ABOUT 200",
		"AUGUST 2: DELEGATES BEGIN SIGNING"]
const GARBLED := ["JXLY 4: KING VOTES FOR TEA?", "AUGXST 2: FRANKLIN PRINTS 2 COPIES?", "JULY 2: EVERYBODY SIGNED AT ONCE?"]
const MISS_SECS := 4.0          # not in the sheet: it says only "a miss costs time"
const SEATS := ["ADAMS", "FRANKLIN", "JEFFERSON", "SHERMAN", "LIVINGSTON"]
const SEAT_SHOT := ["LEFT BANK", "VOTE", "PRINT", "SIGN", "RIGHT BANK"]
const QUIZ := [
	["INDEPENDENCE VOTE?", "JULY 2", "JULY 4", 0, "JULY 2  JULY 4 WAS ADOPTION OF THE TEXT"],
	["FIRST PRINTING?", "FRANKLIN", "DUNLAP", 1, "DUNLAP  FRANKLIN WAS A PRINTER TOO"],
	["FIRST WITH MOST SIGNERS' NAMES?", "PHILADELPHIA", "BALTIMORE", 1, "BALTIMORE  BY MARY KATHARINE GODDARD"],
	["JEFFERSON DRAFTED IT...", "ALONE", "ONE OF FIVE", 1, "ONE OF FIVE ON THE COMMITTEE"],
]

var g: Game
var toys = null
var now_t := 0.0
var edition := 0                # 0 first edition, 1 committee, 2 Baltimore, 3 stop the presses
var names_on := false           # the signers' names are filling the backglass
var step := 0                   # how far through the date sequence
var seats := [false, false, false, false, false]
var bank := [[false, false, false, false], [false, false, false, false]]
var bank_done := [false, false]
var broadside := false
var bell_lit := false
var extra := false              # Extra! Extra! multiball
var inked := false
var batches := 0
var stop_t := 0.0
var stop_on := false
var stop_ready := false
var double_next := false
var quiz = null                 # {"q", "t"}
var quiz_i := 0
var lanes := [false, false, false]
var lane_at := [-9.0, -9.0, -9.0]
var skill_lane := 0
var captures: Array = []
var bell_at := -9.0
var stand_at := {}
var was_multiball := false
var front_pages := 0


func setup(game: Game) -> void:
	g = game
	toys = g.view.ff_toys
	new_game()


func new_game() -> void:
	edition = 0
	names_on = false
	step = 0
	seats = [false, false, false, false, false]
	bank = [[false, false, false, false], [false, false, false, false]]
	bank_done = [false, false]
	broadside = false
	bell_lit = false
	extra = false
	inked = false
	batches = 0
	stop_on = false
	stop_ready = false
	double_next = false
	quiz = null
	quiz_i = randi() % 4
	front_pages = 0
	was_multiball = false
	captures.clear()
	_music(false)


func new_ball() -> void:
	lanes = [false, false, false]
	skill_lane = randi() % 3
	captures.clear()
	if stop_on:                       # the ball was lost mid-run: retry via the bell
		stop_on = false
		stop_ready = true
		_music(false)
	if g.ball_num > 1:
		quiz = {"q": quiz_i % 4, "t": 6.0, "asked": false}
		quiz_i += 1


func debug(what: String) -> void:
	## --ok=e1 | e2 | e2p | seated | stop | page | extra | quiz | p3 | names
	if what == "e1":
		edition = 1
	elif what == "e2":
		edition = 2
	elif what == "stop":
		edition = 3
		stop_ready = true
	elif what == "p3":
		g.players = 3
		g.pstate = [{}, {}, {}]
	elif what == "names":
		edition = 2
		bank_done = [true, true]
		broadside = true
		bell_lit = true
		names_on = true
	elif what == "e2p":
		edition = 2
		bank_done = [true, true]
	elif what == "seated":
		edition = 1
		seats = [true, true, false, true, true]
	elif what == "extra":
		step = 2
	elif what == "page":
		edition = 3
		stop_on = true
		stop_t = 900.0
		step = 2
	elif what == "quiz":
		quiz = {"q": 0, "t": 6.0, "asked": false}


# ------------------------------------------------------------------ helpers
func _score(n: int) -> int:
	## A right answer at the Copy Desk doubles the next made shot.
	var v := n
	if double_next:
		double_next = false
		v *= 2
	g.add(v)
	return v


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


func _capture(ball: PinPhysics.Ball, secs: float) -> void:
	var out := Vector2(g.table["scoop_eject"][0], g.table["scoop_eject"][1])
	g.phys.hold(ball, ball.pos)
	ball.height = -3.0
	# the press ejects toward the left flipper
	captures.append({"ball": ball, "t": secs, "exit": out, "vel": Vector2(randf_range(-6.0, -3.0), 15.0)})


func _held(ball: PinPhysics.Ball) -> bool:
	for c in captures:
		if c["ball"] == ball:
			return true
	return false


func _next_edition() -> void:
	edition += 1
	if edition == 1:
		seats = [false, false, false, false, false]
		g.hud.message("THE COMMITTEE OF FIVE", "BANKS  VOTE  PRINT  SIGN: SEAT ALL FIVE", 3.4)
	elif edition == 2:
		bank = [[false, false, false, false], [false, false, false, false]]
		bank_done = [false, false]
		broadside = false
		bell_lit = false
		g.hud.message("THE BALTIMORE EDITION", "CLEAR BOTH BANKS TO SET THE TYPE", 3.4)
	elif edition == 3:
		_start_stop()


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
	_quiz_tick(dt)
	if stop_on:
		stop_t -= dt
		if stop_t > 0.0 and g.hud.msg_time <= 0.0:
			# the headline still waiting to be put right, and the clock
			g.hud.message(GARBLED[step], "%d SECONDS" % int(ceil(stop_t)), 1.0)
		if stop_t <= 0.0:
			stop_on = false
			stop_ready = true
			g.hud.message("THE EDITION WENT OUT WRONG", "RING THE BELL TO TRY AGAIN", 3.0)
			g.play("press")
			_music(false)
	if was_multiball and not g.multiball:
		if extra:
			extra = false
			inked = false
			bell_lit = false
			_music(false)
			_next_edition()
	was_multiball = g.multiball


# ------------------------------------------------------------------ copy desk
func _quiz_tick(dt: float) -> void:
	if quiz == null:
		return
	var q: Array = QUIZ[int(quiz["q"])]
	if not quiz["asked"]:
		quiz["asked"] = true
		g.hud.message("COPY DESK: " + String(q[0]), "LEFT: %s    RIGHT: %s    BOTH: SKIP" % [q[1], q[2]], 6.0)
		g.play("quill")
	quiz["t"] -= dt
	var left := Input.is_action_pressed("flip_l") and not g.bot
	var right := Input.is_action_pressed("flip_r") and not g.bot
	var pick := -1
	if float(quiz["t"]) < 5.6:                       # a moment to read it, and to press both
		if left and right:
			pick = 2
		elif (left or right) and float(quiz.get("hold", 0.0)) > 0.18:
			pick = 0 if left else 1
		elif left or right:
			quiz["hold"] = float(quiz.get("hold", 0.0)) + dt
	if g.bot and float(quiz["t"]) < 4.0:
		pick = randi() % 3
	if float(quiz["t"]) <= 0.0:
		pick = 2
	if pick < 0:
		return
	var n: int = quiz["q"]
	quiz = null
	g._count("ff:quiz")
	g.say("q%d" % n)
	if pick == int(q[3]):
		double_next = true
		g._count("ff:quiz_right")
		g.hud.message("CORRECT: " + String(q[4]), "YOUR NEXT MADE SHOT SCORES DOUBLE", 5.0)
		g.play("fanfare")
	elif pick == 2:
		g.hud.message("THE ANSWER: " + String(q[4]), "", 5.0)
	else:
		g.hud.message("NOT QUITE: " + String(q[4]), "NO PENALTY", 5.0)


# ------------------------------------------------------------------ lamps
func lamps() -> void:
	var v := g.view
	for i in range(3):
		var m := 1 if lanes[i] else 0
		if g.skill_time > 0.0 and i == skill_lane:
			m = 3
		v.set_lamp("lane%d" % i, m)
	var want := -1                       # which date shot is next, if the sequence is running
	if (edition == 0 and not extra) or stop_on:
		want = step
	for i in range(3):
		v.set_lamp("date%d" % i, 1 if (want >= 0 and i < step) else (3 if (i == want and not stop_on) else 0))
	var vote := 2
	var prnt := 2
	var sign := 2
	if want >= 0 and not stop_on:        # Stop the Presses gives no hints
		vote = 3 if want == 0 else 1
		prnt = 3 if want == 1 else 1
		sign = 3 if want == 2 else 1
	if extra:
		vote = 3 if not inked else 1
		sign = 3 if not inked else 1
		prnt = 3 if inked else 1
	if edition == 1:
		vote = 0 if seats[1] else 3
		prnt = 3
		sign = 0 if seats[3] else 3
	if edition == 2:
		prnt = 3 if (bank_done[0] and bank_done[1] and not broadside) else 1
	v.set_lamp("ramp_l", vote)
	v.set_lamp("print", prnt)
	v.set_lamp("ramp_r", sign)
	v.set_lamp("bell", 3 if (bell_lit or stop_ready) else 1)
	for i in range(5):
		v.set_lamp("seat%d" % i, (1 if seats[i] else 2) if edition == 1 else (1 if edition > 1 else 0))
	for s in range(2):
		for i in range(4):
			var lit := 1
			if edition == 2:
				lit = 1 if bank[s][i] else 3
			elif edition == 1:
				lit = 1 if seats[0 if s == 0 else 4] else 3
			v.set_lamp("bank_%s%d" % ["l" if s == 0 else "r", i], lit)
	for i in range(4):
		v.set_lamp("batch%d" % i, 1 if i < batches else 0)
	v.set_lamp("orbit_l", 1)
	v.set_lamp("orbit_r", 1)


# ------------------------------------------------------------------ events
func handle(kind: String, id: String, val: float, ball: PinPhysics.Ball) -> bool:
	match kind:
		"bumper":
			g.bumper_hits += 1
			g.add(5000)
			g.view.bumper_hit(int(id))
			g.play("bumper")
			return true
		"sling":
			g.add(1000)
			g.view.sling_hit(id.substr(6))
			g.play("sling")
			return true
		"target":
			var key := id.substr(6)
			if now_t - float(stand_at.get(key, -9.0)) > 0.3:
				stand_at[key] = now_t
				_bank(0 if key.begins_with("l") else 1, int(key.substr(1)), key)
			return true
		"ramp_exit":
			g.ramps_ball += 1
			g.view.flash_lamp("ramp_" + id, 0.8)
			g.play("target")
			g._earth()
			_shot("vote" if id == "l" else "sign")
			return true
		"sensor":
			return _sensor(id, val, ball)
	return false


func _sensor(id: String, _speed: float, ball: PinPhysics.Ball) -> bool:
	if id.begins_with("lane"):
		var i := int(id.substr(4))
		if now_t - float(lane_at[i]) < 1.0:
			return true
		lane_at[i] = now_t
		g.play("lane")
		g.add(3000)
		if g.skill_time > 0.0:
			g.skill_time = 0.0
			if i == skill_lane:
				g.add(100000)
				g.hud.message("HOT OFF THE PRESS SKILL SHOT", "100,000", 1.6)
				g.play("jackpot")
		lanes[i] = true
		if lanes[0] and lanes[1] and lanes[2]:
			lanes = [false, false, false]
			g.bonus_x = mini(g.bonus_x + 1, 5)
			g.hud.message("FRESH INK", "BONUS %dX" % g.bonus_x, 1.5)
		return true
	if id == "print":
		if not _held(ball):
			_capture(ball, 2.0)
			g.play("press")
			if toys:
				toys.press_down()
			_shot("print")
		return true
	if id == "bell" or id == "bell_in":
		# round the loop, or far enough up its entrance to reach the clapper
		var ok: bool = absf(ball.vel.x) > 3.0 if id == "bell" else ball.vel.y < -9.0
		if ok and now_t - bell_at > 1.5:
			bell_at = now_t
			_bell()
		return true
	if id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			g.add(25000)
			g.view.flash_lamp(id, 0.8)
			g.play("target")
			g._earth()
		return true
	return false


func _shot(s: String) -> void:
	var i := SHOTS.find(s)
	# Stop the Presses: the dates again, against the clock
	if stop_on:
		if i == step:
			g.hud.message(DATE[i], "THE REAL STORY", 2.6)
			g.play("paper")
			step += 1
			if step >= 3:
				_front_page()
		else:
			stop_t = maxf(0.5, stop_t - MISS_SECS)      # a miss costs time only
			g.hud.message("MISSED", "%d SECONDS LOST" % int(MISS_SECS), 1.4)
			g.play("quill")
		return
	if extra:
		_extra_shot(s)
		return
	if edition == 0:
		if i == step:
			var n := _score(100000)
			g.hud.message(DATE[i], Hud.commas(n), 3.2)
			g.say(["jul2", "jul4", "aug2"][i], 2.0)
			g.play("paper")
			g._count("ff:date")
			step += 1
			if toys and i == 1:
				toys.show_page("frontpage", 2.0)
			if step >= 3:
				_start_extra()
		else:
			g.add(10000)
			g.view.flash_lamp(["ramp_l", "print", "ramp_r"][step], 2.0)
			g.hud.message("OUT OF ORDER  10,000", "NEXT: " + ["THE AMBER VOTE RAMP", "PRINT", "THE BLUE SIGN RAMP"][step], 2.0)
		return
	if edition == 1:
		if s == "print" and not seats.has(false):
			var n := _score(500000)
			g.hud.message("THE COMMITTEE OF FIVE", "THE DRAFT GOES TO PRESS  " + Hud.commas(n), 4.0)
			g.play("fanfare")
			g._count("ff:committee")
			_next_edition()
			return
		_seat(i + 1)
		return
	if edition == 2:
		if s == "print" and bank_done[0] and bank_done[1] and not broadside:
			broadside = true
			bell_lit = true
			names_on = true
			_score(250000)
			g.hud.message("GODDARD'S BROADSIDE  JANUARY 1777", "THE FIRST WITH MOST SIGNERS' NAMES  RING THE BELL", 4.0)
			g.say("goddard", 2.0)
			g._count("ff:broadside")
			if toys:
				toys.show_page("broadside", 3.5)
			return
	_score(25000 if s == "print" else 50000)


func _seat(i: int) -> void:
	if seats[i]:
		g.add(10000)
		return
	seats[i] = true
	var n := _score(100000)
	g._count("ff:seat")
	g.play("quill")
	var left := seats.count(false)
	g.hud.message(SEATS[i] + " TAKES A SEAT", ("%d SEATS TO FILL" % left) if left > 0 else "ALL FIVE SEATED  FINISH WITH PRINT", 2.4)
	if i == 2:
		# the callout explains that Jefferson wrote the draft for the committee
		g.hud.message("JEFFERSON TAKES A SEAT", "HE WROTE THE DRAFT FOR THE COMMITTEE OF FIVE", 3.4)
		g.say("five", 2.0)


func _bank(side: int, i: int, key: String) -> void:
	g.play("target")
	g.view.stand_hit(key)
	g.add(10000)
	if edition == 1 and not stop_on and not extra:
		_seat(0 if side == 0 else 4)
	elif edition == 2 and not stop_on and not extra and not bank_done[side]:
		if bank[side][i]:
			return
		bank[side][i] = true
		g.add(25000)
		if bank[side][0] and bank[side][1] and bank[side][2] and bank[side][3] and not bank_done[side]:
			bank_done[side] = true
			var first: bool = not bank_done[1 - side]
			_score(250000)
			g._count("ff:bank")
			g.play("paper")
			g.hud.message("MARY KATHARINE GODDARD" if first else "BALTIMORE", "ONE MORE BANK" if first else "TYPE SET  NOW PRINT", 3.0)


func _bell() -> void:
	g.play("bell")
	if toys:
		toys.ring()
	if stop_ready and not g.multiball:
		_start_stop()
		return
	if bell_lit and extra:
		bell_lit = false
		batches = 0
		var n := _score(1000000)
		g.hud.message("200 COPIES ON THE STREET", Hud.commas(n), 2.6)
		g.play("jackpot")
		g._count("ff:bell_million")
		_eagle()
		return
	if bell_lit and edition == 2 and broadside:
		bell_lit = false
		names_on = false
		var n2 := _score(1000000)
		g.hud.message("THE BALTIMORE EDITION IS OUT", Hud.commas(n2), 3.0)
		g.play("jackpot")
		g._count("ff:baltimore")
		_eagle()
		_next_edition()
		return
	g.add(25000)
	g.hud.message("BELL LOOP", "25,000", 0.9)


func _start_stop() -> void:
	stop_ready = false
	stop_on = true
	stop_t = 30.0
	step = 0
	g._count("ff:stop")
	g.hud.message("STOP THE PRESSES!", "30 SECONDS  THE DATES IN ORDER  NO HINTS", 3.4)
	g.say("stop")
	_music(true)


func _eagle() -> void:
	if toys:
		toys.fly_eagle()
	g.play("eagle")
	g.say("eagle", 12.0)


# ------------------------------------------------------------------ extra! extra!
func _start_extra() -> void:
	extra = true
	inked = false
	batches = 0
	bell_lit = false
	g.multiball = true
	g.mb_quick = true
	g.ball_save = 12.0
	g._count("ff:extra")
	g._serve(true)
	g._serve(true)
	g.hud.message("EXTRA! EXTRA!", "A RAMP INKS THE PRESS  THEN PRINT 50 COPIES", 3.4)
	g.play("bell")
	g.play("multiball")
	g.say("multiball", 3.0)
	if toys:
		toys.ring()
	g.view.flash()
	_music(true)


func _extra_shot(s: String) -> void:
	if s != "print":
		if not inked:
			inked = true
			g.add(50000)
			g.hud.message("PRESS INKED", "NOW PRINT", 1.4)
			g.play("quill")
		else:
			g.add(25000)
		return
	if not inked:
		g.add(10000)
		g.hud.message("NO INK", "SHOOT A RAMP FIRST", 1.4)
		return
	inked = false
	batches = mini(batches + 1, 4)
	var n := _score(250000)
	g._count("ff:batch")
	g.play("paper")
	g.hud.message("%d COPIES PRINTED" % (batches * 50), Hud.commas(n), 1.8)
	if batches >= 4 and not bell_lit:
		bell_lit = true
		g.hud.message("200 COPIES  ABOUT WHAT DUNLAP PRINTED", "RING THE BELL FOR 1,000,000", 3.0)


# ------------------------------------------------------------------ the front page
func _front_page() -> void:
	stop_on = false
	front_pages += 1
	g._count("ff:front_page")
	g.add(1776000)
	g.hud.message("THAT'S THE REAL STORY", Hud.commas(1776000), 6.0)
	g.say("story")
	g.play("fanfare")
	g.view.flash()
	if toys:
		toys.show_page("frontpage", 6.0)
	_music(false)
	# the sheet stops here; the paper starts again from the First Edition at the same scores
	edition = 0
	step = 0
	seats = [false, false, false, false, false]
	bank = [[false, false, false, false], [false, false, false, false]]
	bank_done = [false, false]
	broadside = false
	g.say("shift", 30.0)


func game_over() -> void:
	names_on = false


# ------------------------------------------------------------------ 1 to 4 players
const KEEP := ["edition", "step", "seats", "bank", "bank_done", "broadside", "bell_lit", "names_on",
		"stop_ready", "double_next", "quiz_i", "front_pages"]


func save_state() -> Dictionary:
	## What one player carries from ball to ball. A Stop the Presses run cut short can be retried at the bell.
	var d := {}
	for k in KEEP:
		var v = get(k)
		d[k] = v.duplicate(true) if v is Array else v
	if stop_on:
		d["stop_ready"] = true
	return d


func load_state(d: Dictionary) -> void:
	new_game()
	for k in d:
		var v = d[k]
		set(k, v.duplicate(true) if v is Array else v)
