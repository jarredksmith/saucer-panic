class_name Game
extends Node
## Rules, scoring and game flow for Saucer Panic.

signal table_change(dirn: int)
signal view_change

enum { ATTRACT, PLAY, BONUS, OVER, SETUP, GUIDE, ENTRY }

const BALLS_PER_GAME := 3
const SAVE_PATH := "user://saucer_panic.cfg"
const SETUP_STEPS := [
	["flip_l", "LEFT FLIPPER"], ["flip_r", "RIGHT FLIPPER"], ["launch", "LAUNCH BALL"],
	["start", "START GAME"], ["nudge_l", "NUDGE LEFT"], ["nudge_r", "NUDGE RIGHT"],
]

var table: Dictionary
var phys: PinPhysics
var view: TableView
var hud: Hud
var sfx := {}
var sub := {}
var bass := 1.0
var music: AudioStreamPlayer
var bot := false
var stats := {}

var state := ATTRACT
var state_time := 0.0
var score := 0
var high_score := 0
var last_score := -1
var ball_num := 1
var bonus_x := 1
var bumper_hits := 0
var ramps_ball := 0
var hits_ball := 0
var lanes := [false, false, false]
var drops := [false, false, false]
var stands := {"l": false, "r": false}
var earth := 0
var saucer_hp := 3
var wave := 1
var multiball := false
var mb_quick := false   # 2-ball multiball earned from ramps; leaves the main target alone
var ramps_to_mb := 4
const RAMPS_FOR_MB := 4
var x2_time := 0.0
var ball_save := 0.0
var save_armed := false
var extra_balls := 0
var extra_awarded := false
var tilt_meter := 0.0
var tilted := false
var charge := 0.0
var pending := 0
var auto_queue := 0
var auto_timer := 0.0
var held: PinPhysics.Ball = null
var hold_time := 0.0
var quit_hold := 0.0       # how long Start and Launch have been held together
var start_tap := false
const QUIT_SECS := 2.0
const OFF_SECS := 3.0
var off_hold := 0.0
var both_flips := false
const TILT_ENABLED := false      # no tilt penalty: nudge as much as you like
var start_mb_on_release := false
var combo_side := ""
var players := 1            # tables with "players" in their features take up to four, one after another
var player := 0
var pstate: Array = []      # per player: {"score", "extra_balls", "rules"}
var tilt_warned := 0.0
var combo_time := 0.0
var combo_n := 0
var skill_time := 0.0
var skill_lane := 1
var spin_left := 0
var spin_timer := 0.0
var bonus_total := 0
var knock_cool := 0.0

var setup_step := 0
var setup_cool := 0.0
var setup_map := {}
var any_hold := 0.0
var joy_down := 0
var bot_press := [0.0, 0.0]

var table_id := "saucer"
var text: Dictionary = {}
var features: Dictionary = {}
var voice: AudioStreamPlayer
var voice_lines := {}
var voice_cool := {}
var tele_ball: PinPhysics.Ball = null
var tele_time := 0.0
var mover_path: Array[Vector2] = []
var mover_i := 0
var mover_speed := 0.0
var mover_cool := 0.0
var one_ramp := false
var rules = null          # a table's own rule set (OkRules), or null for the shared rules

# the rules guide (hold Start on the title screen), the top-five board and the per-table stats
const GUIDE_SECS := 3.0
const BOARD_SIZE := 5
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
var board: Array = []         # [[initials, score], ...] best first
var career := {}              # {"games", "longest_ball"} for this table
var start_hold := 0.0
var start_armed := false
var guide_idle := 0.0
var ball_clock := -1.0        # seconds since this ball was first launched; -1 until it is
var entry_queue: Array = []   # [{"player", "score"}] still to put their initials in
var entry_letters := [0, 0, 0]
var entry_pos := 0
var entry_idle := 0.0
var entry_repeat := 0.0
var was_down := {}             # buttons as they were last tick, for the guide and initials screens
var last_initials := "AAA"


func init(t: Dictionary, p: PinPhysics, v: TableView, h: Hud) -> void:
	table = t
	phys = p
	view = v
	hud = h
	table_id = t.get("id", "saucer")
	text = t.get("text", {})
	features = t.get("features", {})
	one_ramp = t["ramps"].size() == 1
	var th: Dictionary = t.get("theme", {})
	var adir: String = th.get("audio_dir", "")
	var swap: Dictionary = t.get("sfx", {})
	for n in ["flipper", "bumper", "sling", "target", "drop", "lane", "spinner", "launch", "ramp", "drain",
			"saucer_hit", "explode", "multiball", "extra", "jackpot", "start", "tilt", "bonus",
			"glitch", "growl", "powerdown", "moo", "thunder", "siren", "gusher", "gulp", "cheer", "whinny", "wind",
			"ding", "doors", "chomp", "bubbles", "piano", "zap", "organ", "rewind", "clunk", "static", "tvoff", "glug", "rattle", "fizz", "kaching", "cluck", "clink", "thrust", "warp", "beep", "hum", "worm", "bell", "press", "paper", "eagle", "quill", "fanfare",
			"zipper", "munch", "vacuum", "steps", "whoomp", "coins"]:
		var path := "res://assets/sfx/%s.wav" % n
		if adir != "" and ResourceLoader.exists(adir + String(swap.get(n, n)) + ".mp3"):
			path = adir + String(swap.get(n, n)) + ".mp3"
		if not ResourceLoader.exists(path):
			continue
		var pl := AudioStreamPlayer.new()
		pl.stream = load(path)
		pl.volume_db = -4.0
		pl.max_polyphony = 3 if n in ["bumper", "sling", "target", "flipper", "spinner", "drop", "lane"] else 1   # quick hits overlap instead of cutting each other off
		add_child(pl)
		sfx[n] = pl
	# sub-bass layer for a subwoofer: a low thump under the mechanical hits
	var scf := ConfigFile.new()
	scf.load("user://settings.cfg")
	bass = float(scf.get_value("audio", "bass", 1.0))
	for n in ["sub_flip", "sub_sling", "sub_bump", "sub_drop", "sub_knock"]:
		var sp := "res://assets/sfx/%s.wav" % n
		if not ResourceLoader.exists(sp) or bass <= 0.0:
			continue
		var spl := AudioStreamPlayer.new()
		spl.stream = load(sp)
		spl.volume_db = linear_to_db(bass)
		spl.max_polyphony = 3
		add_child(spl)
		sub[n] = spl
	voice = AudioStreamPlayer.new()
	voice.volume_db = 0.0
	add_child(voice)
	var vmap: Dictionary = t.get("voice", {})
	for k in vmap:
		var vp := adir + String(vmap[k]) + ".mp3"
		if ResourceLoader.exists(vp):
			voice_lines[k] = load(vp)
	music = AudioStreamPlayer.new()
	var ms = load(String(th.get("music", "res://assets/music/theme.mp3")))
	if ms is AudioStreamMP3:
		ms.loop = true
	music.stream = ms
	music.volume_db = -14.0
	add_child(music)
	if String(features.get("rules", "")) == "oklahoma":
		rules = OkRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "lastresort":
		rules = LrRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "deadair":
		rules = DaRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "badmedicine":
		rules = BmRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "slingshot":
		rules = SlRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "founding":
		rules = FfRules.new()
		rules.setup(self)
	elif String(features.get("rules", "")) == "cushions":
		rules = BcRules.new()
		rules.setup(self)
	var mv = features.get("mover", null)
	if mv is Dictionary:
		for q in mv["path"]:
			mover_path.append(Vector2(q[0], q[1]))
		mover_speed = float(mv["speed"])
		phys.mov_p.append(mover_path[0])
		phys.mov_r.append(float(mv["r"]))
	_load_save()
	_enter_attract()


const SUB_FOR := {"flipper": "sub_flip", "sling": "sub_sling", "bumper": "sub_bump", "drop": "sub_drop",
		"target": "sub_drop", "launch": "sub_knock", "explode": "sub_knock", "saucer_hit": "sub_knock",
		"jackpot": "sub_knock", "chomp": "sub_bump", "thunder": "sub_knock"}


func play(n: String) -> void:
	if sfx.has(n):
		sfx[n].play()
	var low: String = SUB_FOR.get(n, "")
	if low != "" and sub.has(low):
		sub[low].play()


func _ball_waiting() -> bool:
	## Nothing is moving: the only ball, if there is one, is sitting on the plunger.
	if phys.balls.size() > 1 or multiball:
		return false
	for b in phys.balls:
		if b.vel.length() > 0.5 or b != phys.lane_ball():
			return false
	return true


func hush() -> void:
	## Stops anything that started playing while the table was being put together.
	for c in get_children():
		if c is AudioStreamPlayer:
			c.stop()
	voice_cool.clear()


func say(key: String, cooldown := 0.0) -> void:
	## Plays a voice line if the table has one for this moment.
	if bot or not voice_lines.has(key):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < float(voice_cool.get(key, 0.0)):
		return
	voice_cool[key] = now + cooldown
	voice.stream = voice_lines[key]
	voice.play()


func tx(key: String, fallback: String) -> String:
	return String(text.get(key, fallback))


func tx2(key: String, top: String, bottom: String) -> Array:
	var v = text.get(key, null)
	if v is Array and v.size() >= 2:
		return [String(v[0]), String(v[1])]
	return [top, bottom]


# ------------------------------------------------------------------ save data
func _load_save() -> void:
	Disk.wait()
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	high_score = int(cf.get_value("scores", "high_" + table_id, cf.get_value("scores", "high", 0) if table_id == "saucer" else 0))
	var b = cf.get_value("board", table_id, [])
	board = b if b is Array else []
	if board.is_empty() and high_score > 0:
		board = [["---", high_score]]          # the best score from before there was a board
	if not board.is_empty():
		high_score = int(board[0][1])
	var c = cf.get_value("career", table_id, {})
	career = c if c is Dictionary else {}
	last_initials = String(cf.get_value("board", "last_initials", "AAA"))
	var m = cf.get_value("input", "map", {})
	if m is Dictionary and not m.is_empty():
		setup_map = m
		_apply_map()


func _save() -> void:
	Disk.wait()
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	cf.set_value("scores", "high_" + table_id, high_score)
	cf.set_value("board", table_id, board)
	cf.set_value("board", "last_initials", last_initials)
	cf.set_value("career", table_id, career)
	cf.set_value("input", "map", setup_map)
	Disk.save(cf, SAVE_PATH)


func _apply_map() -> void:
	for action in setup_map:
		if not InputMap.has_action(action):
			continue
		for ev in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				InputMap.action_erase_event(action, ev)
		var d: Dictionary = setup_map[action]
		if d.get("type", "") == "btn":
			var e := InputEventJoypadButton.new()
			e.device = -1
			e.button_index = int(d["index"])
			InputMap.action_add_event(action, e)
		elif d.get("type", "") == "axis":
			var e := InputEventJoypadMotion.new()
			e.device = -1
			e.axis = int(d["index"])
			e.axis_value = float(d["sign"])
			InputMap.action_add_event(action, e)
		elif d.get("type", "") == "key":
			var e := InputEventKey.new()
			e.physical_keycode = int(d["index"])
			InputMap.action_add_event(action, e)
	_fix_nudge()


## A cabinet with four buttons has no nudge buttons. Drop any joypad nudge binding that was
## skipped in setup (leaving the default) or that shares a button with a flipper, launch or start,
## so pressing those never shoves the table.
func _fix_nudge() -> void:
	var used := {}
	for action in ["flip_l", "flip_r", "launch", "start"]:
		if InputMap.has_action(action):
			for ev in InputMap.action_get_events(action):
				if ev is InputEventJoypadButton:
					used[ev.button_index] = true
	for action in ["nudge_l", "nudge_r"]:
		for ev in InputMap.action_get_events(action):
			var joy: bool = ev is InputEventJoypadButton or ev is InputEventJoypadMotion
			if joy and (not setup_map.has(action) or (ev is InputEventJoypadButton and used.has(ev.button_index))):
				InputMap.action_erase_event(action, ev)


# ------------------------------------------------------------------ states
func _enter_attract() -> void:
	state = ATTRACT
	state_time = 0.0
	hud.show_attract(true, board, last_score)
	view.set_blackout(false)
	hud.show_setup(false)
	hud.guide.visible = false
	hud.show_entry(false)
	hud.press_lbl.text = "PRESS START"
	was_down["start"] = true          # a Start still held from the last screen has to be let go first
	start_armed = false
	start_hold = 0.0
	for b in phys.balls.duplicate():
		phys.remove_ball(b)
	phys.flippers_enabled = true
	view.set_beam(false)
	view.saucer_reset()
	music.volume_db = -22.0
	if not music.playing and music.stream:
		music.play()


func start_game() -> void:
	state = PLAY
	score = 0
	ball_num = 1
	players = 1
	player = 0
	pstate = [{}]
	wave = 1
	saucer_hp = 3
	ramps_to_mb = RAMPS_FOR_MB
	mb_quick = false
	earth = 0
	extra_balls = 0
	extra_awarded = false
	multiball = false
	x2_time = 0.0
	stands = {"l": false, "r": false}
	held = null
	pending = 0
	auto_queue = 0
	for b in phys.balls.duplicate():
		phys.remove_ball(b)
	_reset_drops()
	view.saucer_reset()
	hud.show_attract(false)
	var intro := tx2("intro", "SAUCER PANIC", "DEFEND THE EARTH")
	hud.message(intro[0], intro[1], 2.0)
	say("start")
	tele_ball = null
	view.set_blackout(false)
	music.volume_db = -14.0
	if not music.playing and music.stream:
		music.play()
	play("start")
	if rules:
		rules.new_game()
	_start_ball()


func _start_ball() -> void:
	state = PLAY
	bonus_x = 1
	bumper_hits = 0
	ramps_ball = 0
	hits_ball = 0
	lanes = [false, false, false]
	tilted = false
	tilt_meter = 0.0
	phys.flippers_enabled = true
	ball_save = 0.0
	save_armed = true
	combo_n = 0
	combo_time = 0.0
	skill_lane = randi() % 3
	skill_time = 0.0
	spin_left = 0
	ball_clock = -1.0
	if rules:
		rules.new_ball()
	_serve(false)


func _serve(auto: bool) -> void:
	pending += 1
	if auto:
		auto_queue += 1


func _end_ball() -> void:
	view.set_blackout(false)
	if not bot and ball_clock > float(career.get("longest_ball", 0.0)):
		career["longest_ball"] = snappedf(ball_clock, 0.1)
	ball_clock = -1.0
	state = BONUS
	state_time = 0.0
	x2_time = 0.0
	bonus_total = 0 if tilted else (bumper_hits * 100 + ramps_ball * 2500 + hits_ball * 10000 + 1000) * bonus_x
	hud.message("BONUS %dX" % bonus_x, Hud.commas(bonus_total), 2.6)
	play("bonus")


func _after_bonus() -> void:
	score += bonus_total
	if extra_balls > 0:
		extra_balls -= 1
		hud.message("SHOOT AGAIN", "", 1.6)
		_start_ball()
		return
	if players > 1:
		# hand the table to the next player; the ball number goes up when everyone has had a turn
		pstate[player] = {"score": score, "extra_balls": extra_balls, "extra_awarded": extra_awarded,
				"rules": rules.save_state() if rules and rules.has_method("save_state") else {}}
		player = (player + 1) % players
		_count("players:turn")
		if player == 0:
			ball_num += 1
		if ball_num <= BALLS_PER_GAME:
			var ps: Dictionary = pstate[player]
			score = int(ps.get("score", 0))
			extra_balls = int(ps.get("extra_balls", 0))
			extra_awarded = bool(ps.get("extra_awarded", false))
			if rules and rules.has_method("load_state"):
				rules.load_state(ps.get("rules", {}))
			_start_ball()
			hud.message("PLAYER %d" % (player + 1), "BALL %d   %s" % [ball_num, Hud.commas(score)], 2.4)
			return
	else:
		ball_num += 1
	if ball_num > BALLS_PER_GAME:
		if rules and rules.has_method("final_bonus"):
			score += rules.final_bonus()      # the guests' reviews are worth points
		state = OVER
		state_time = 0.0
		var winner := ""
		if players > 1:
			var best := 0
			for i in range(players):
				if int(pstate[i]["score"]) > int(pstate[best]["score"]):
					best = i
			score = int(pstate[best]["score"])
			winner = "PLAYER %d WINS" % (best + 1)
		last_score = score
		entry_queue.clear()
		if not bot:
			career["games"] = int(career.get("games", 0)) + 1
			if players > 1:
				for i in range(players):
					entry_queue.append({"player": i + 1, "score": int(pstate[i]["score"])})
				entry_queue.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
			else:
				entry_queue.append({"player": 0, "score": score})
		if score > high_score:
			high_score = score
			hud.message("NEW HIGH SCORE" if winner == "" else winner + "  NEW HIGH SCORE", Hud.commas(score), 4.5)
			play("extra")
		elif winner != "":
			hud.message(winner, Hud.commas(score), 4.5)
		else:
			hud.message("GAME OVER", Hud.commas(score), 4.5)
		if rules and rules.has_method("game_over"):
			rules.game_over()
		say("gameover")
		view.set_blackout(false)
		_save()
	else:
		_start_ball()


func add(n: int) -> void:
	if tilted or state != PLAY:
		return
	score += n * (2 if x2_time > 0.0 else 1)


func _count(key: String) -> void:
	stats[key] = int(stats.get(key, 0)) + 1


# ------------------------------------------------------------------ main tick
func tick(dt: float) -> void:
	state_time += dt
	hud.tick(dt)
	view.calm = state != PLAY or _ball_waiting()
	if state == SETUP:
		setup_cool = maxf(0.0, setup_cool - dt)
		view.update(phys, dt, 0.0)
		return
	if state == GUIDE:
		_guide_tick(dt)
		view.update(phys, dt, 0.0)
		return
	if state == ENTRY:
		_entry_tick(dt)
		view.update(phys, dt, 0.0)
		return

	_read_input(dt)
	phys.step(dt)
	for ev in phys.events:
		_handle(ev)
	phys.events.clear()

	match state:
		ATTRACT:
			if _off_check(dt):
				pass
			elif any_hold > 3.0:
				_begin_setup()
			elif bot:
				start_game()
			else:
				_start_check(dt)
		PLAY:
			_play_tick(dt)
			# A tap of Start changes the camera view. It acts on release, so that holding
			# Start (with Launch, to quit) does not also flip the view.
			if not bot:
				if Input.is_action_just_pressed("start"):
					start_tap = true
				if Input.is_action_pressed("launch") or quit_hold > 0.5:
					start_tap = false
				if rules and rules.has_method("blocks_start") and rules.blocks_start():
					start_tap = false          # Start is being used for something else (a shop, say)
				if Input.is_action_just_released("start") and start_tap:
					start_tap = false
					if _can_join():
						_join()
					else:
						view_change.emit()
			_quit_check(dt)
		BONUS:
			_quit_check(dt)
			if state == BONUS and state_time > 2.7:
				_after_bonus()
		OVER:
			if state_time > 4.6:
				_next_entry()

	_update_lamps()
	view.update(phys, dt, charge)
	var info := "BALL %d/%d  BONUS %dX" % [mini(ball_num, BALLS_PER_GAME), BALLS_PER_GAME, bonus_x]
	if players > 1:
		info = "PLAYER %d OF %d  " % [player + 1, players] + info
	if x2_time > 0.0:
		info += "  2X SCORE"
	if state == ATTRACT:
		info = "HIGH " + Hud.commas(high_score)
	hud.set_score(score, info)


# ------------------------------------------------------------------ rules guide, board, stats
func _start_check(dt: float) -> void:
	## On the title screen a tap of Start begins a game (on release) and holding it by itself
	## for three seconds opens the rules guide.
	var others := Input.is_action_pressed("flip_l") or Input.is_action_pressed("flip_r") or Input.is_action_pressed("launch")
	if _hit("start"):
		start_armed = not others
		start_hold = 0.0
	if not start_armed:
		return
	if others:
		start_armed = false
		hud.press_lbl.text = "PRESS START"
	elif Input.is_action_pressed("start"):
		start_hold += dt
		if start_hold >= GUIDE_SECS:
			start_armed = false
			open_guide()
		elif start_hold > 0.6:
			hud.press_lbl.text = "RULES IN %d" % int(ceil(GUIDE_SECS - start_hold))
	else:
		start_armed = false
		hud.press_lbl.text = "PRESS START"
		start_game()


func open_guide() -> void:
	state = GUIDE
	guide_idle = 0.0
	was_down.clear()
	hud.msg_time = 0.0
	hud.show_attract(false)
	hud.guide.open(table_id, int(features.get("players", 1)), board, career)
	play("target")


func _hit(action: String) -> bool:
	## True on the tick a button goes down. Call it once a tick for each button being watched.
	var down := Input.is_action_pressed(action)
	var fresh: bool = down and not bool(was_down.get(action, true))
	was_down[action] = down
	return fresh


func _guide_tick(dt: float) -> void:
	guide_idle += dt
	var l := _hit("flip_l")
	var r := _hit("flip_r")
	var s := _hit("start")
	if l or r:
		hud.guide.turn(-1 if l else 1)
		guide_idle = 0.0
		play("lane")
	elif s or guide_idle > 120.0:
		_enter_attract()


func board_place(n: int) -> int:
	## Where a score would land on the board (0 is first), or -1 if it does not make it.
	if n <= 0:
		return -1
	for i in range(board.size()):
		if n > int(board[i][1]):
			return i
	return board.size() if board.size() < BOARD_SIZE else -1


func board_add(initials: String, n: int) -> int:
	var at := board_place(n)
	if at < 0:
		return -1
	board.insert(at, [initials, n])
	while board.size() > BOARD_SIZE:
		board.pop_back()
	high_score = int(board[0][1])
	return at


func _next_entry() -> void:
	## After the game-over message: each player whose score makes the top five puts in initials.
	while not entry_queue.is_empty() and board_place(int(entry_queue[0]["score"])) < 0:
		entry_queue.pop_front()
	if entry_queue.is_empty():
		_save()
		_enter_attract()
		return
	state = ENTRY
	was_down.clear()
	entry_pos = 0
	entry_idle = 0.0
	entry_letters = [0, 0, 0]
	for i in range(3):
		entry_letters[i] = maxi(0, LETTERS.find(last_initials.substr(i, 1)))
	play("extra")
	_entry_show()


func _entry_show() -> void:
	var e: Dictionary = entry_queue[0]
	var who := ("PLAYER %d" % int(e["player"])) if int(e["player"]) > 0 else "GREAT SCORE"
	var txt := ""
	for i in range(3):
		txt += LETTERS[entry_letters[i]]
	hud.show_entry(true, who, "NUMBER %d ON THE BOARD" % (board_place(int(e["score"])) + 1), Hud.commas(int(e["score"])), txt, entry_pos)


func _entry_tick(dt: float) -> void:
	entry_idle += dt
	var dirn := 0
	var l := Input.is_action_pressed("flip_l")
	var r := Input.is_action_pressed("flip_r")
	var hl := _hit("flip_l")
	var hr := _hit("flip_r")
	if hl or hr:
		dirn = -1 if hl else 1
		entry_repeat = 0.45
	elif l != r:                       # held: the letters run
		entry_repeat -= dt
		if entry_repeat <= 0.0:
			entry_repeat = 0.11
			dirn = -1 if l else 1
	if dirn != 0:
		entry_idle = 0.0
		entry_letters[entry_pos] = posmod(entry_letters[entry_pos] + dirn, LETTERS.length())
		play("lane")
		_entry_show()
	var ok_s := _hit("start")
	var ok_l := _hit("launch")
	if ok_s or ok_l:
		entry_idle = 0.0
		entry_pos += 1
		play("target")
		if entry_pos < 3:
			_entry_show()
	if entry_pos >= 3 or entry_idle > 30.0:
		var txt := ""
		for i in range(3):
			txt += LETTERS[entry_letters[i]]
		last_initials = txt
		var e: Dictionary = entry_queue.pop_front()
		board_add(txt, int(e["score"]))
		hud.show_entry(false)
		_next_entry()


func _can_join() -> bool:
	## More players join with Start during the first player's first ball, as on a real machine.
	var most := int((table.get("features", {}) as Dictionary).get("players", 1))
	return players < most and player == 0 and ball_num == 1 and extra_balls == 0


func _join() -> void:
	players += 1
	pstate.append({})
	hud.message("PLAYER %d JOINS" % players, "%d PLAYERS" % players, 2.0)
	play("start")


func _off_check(dt: float) -> bool:
	## On the title screen, holding both flipper buttons for three seconds shuts the machine down
	## cleanly, so the power can be pulled without harming the memory card.
	if bot or not (Input.is_action_pressed("flip_l") and Input.is_action_pressed("flip_r")):
		off_hold = 0.0
		return false
	off_hold += dt
	any_hold = 0.0
	if off_hold >= OFF_SECS:
		off_hold = -1000.0
		hud.message("SHUTTING DOWN", "WAIT FOR THE SCREEN TO GO DARK", 30.0)
		power_off()
	elif off_hold > 0.5:
		hud.message("HOLD TO SHUT DOWN", "%d" % int(ceil(OFF_SECS - off_hold)), 0.3)
	return true


func power_off() -> void:
	if not system_off(get_tree()):
		off_hold = 0.0
		hud.message("SHUT DOWN", "ONLY WORKS ON THE CABINET", 2.0)


static func system_off(tree: SceneTree) -> bool:
	# only ever powers off a Raspberry Pi, never a desktop the game is being tried on
	var model := FileAccess.open("/proc/device-tree/model", FileAccess.READ)
	if model == null or not model.get_as_text().contains("Raspberry Pi"):
		print("power off requested (ignored: not a Raspberry Pi)")
		return false
	OS.create_process("sh", ["-c", "sleep 1; systemctl poweroff || sudo -n poweroff"])
	tree.create_timer(0.6).timeout.connect(tree.quit)
	return true


func _quit_check(dt: float) -> void:
	## Holding the two front buttons, Start and Launch, for two seconds ends the game.
	if bot or not (Input.is_action_pressed("start") and Input.is_action_pressed("launch")):
		quit_hold = 0.0
		return
	quit_hold += dt
	if quit_hold >= QUIT_SECS:
		quit_hold = 0.0
		quit_game()
	elif quit_hold > 0.4:
		hud.message("HOLD TO QUIT", "%d" % int(ceil(QUIT_SECS - quit_hold)), 0.3)


func quit_game() -> void:
	## Abandons the game in progress and returns to the title screen. No high score is recorded.
	multiball = false
	mb_quick = false
	held = null
	start_mb_on_release = false
	ball_save = 0.0
	x2_time = 0.0
	if rules:
		rules.new_game()
		voice.stop()                  # some tables greet you when they are reset; not on the way out
	last_score = score
	play("drain")
	_enter_attract()


func _read_input(dt: float) -> void:
	var fl := Input.is_action_pressed("flip_l")
	var fr := Input.is_action_pressed("flip_r")
	if bot:
		fl = bot_press[0] > 0.0
		fr = bot_press[1] > 0.0
		_bot(dt)
	if fl and not phys.flippers[0].pressed and phys.flippers_enabled:
		play("flipper")
		_rotate_lanes(-1)
	if fr and not phys.flippers[1].pressed and phys.flippers_enabled:
		play("flipper")
		_rotate_lanes(1)
	# On the title screen a tap of one flipper changes the table. It acts on release, and not
	# at all if both were down together, so holding both (to shut down) never changes the table.
	if state == ATTRACT and not bot:
		if fl and fr:
			both_flips = true
		if phys.flippers[0].pressed and not fl and not both_flips:
			table_change.emit(-1)
		if phys.flippers[1].pressed and not fr and not both_flips:
			table_change.emit(1)
		if not fl and not fr:
			both_flips = false
	phys.flippers[0].pressed = fl
	phys.flippers[1].pressed = fr
	for i in range(2, phys.flippers.size()):          # upper flippers share their side's button
		phys.flippers[i].pressed = fl if phys.flippers[i].sgn > 0.0 else fr
	if joy_down > 0 and state == ATTRACT and not Input.is_action_pressed("start"):
		any_hold += dt
	else:
		any_hold = 0.0

	if state != PLAY:
		charge = 0.0
		return
	# plunger
	if Input.is_action_pressed("launch") and phys.lane_ball() != null:
		charge = minf(1.0, charge + dt / 0.9)
	elif charge > 0.0:
		if phys.launch(charge):
			play("launch")
			_launched()
		charge = 0.0
	# nudging
	if not tilted:
		var nd := Vector2.ZERO
		if Input.is_action_just_pressed("nudge_l"):
			nd = Vector2(5.5, -2.5)
		elif Input.is_action_just_pressed("nudge_r"):
			nd = Vector2(-5.5, -2.5)
		if nd != Vector2.ZERO:
			phys.nudge(nd)
			tilt_meter += 1.0
			if tilt_meter > 1.6 and tilt_warned <= 0.0 and voice_lines.has("tilt"):
				tilt_warned = 6.0                      # a warning only: this cabinet has no tilt penalty
				hud.message(tx("tilt_warn", "TILT WARNING"), "", 1.6)
				say("tilt")
			if TILT_ENABLED and tilt_meter > 2.6:
				tilted = true
				phys.flippers_enabled = false
				ball_save = 0.0
				hud.message("TILT", "", 3.0)
				play("tilt")
				say("tilt")
	tilt_meter = maxf(0.0, tilt_meter - dt * 0.7)
	tilt_warned = maxf(0.0, tilt_warned - dt)


func _launched() -> void:
	if ball_clock < 0.0:
		ball_clock = 0.0
	if save_armed:
		save_armed = false
		ball_save = 12.0
		skill_time = 5.0


func _play_tick(dt: float) -> void:
	x2_time = maxf(0.0, x2_time - dt)
	ball_save = maxf(0.0, ball_save - dt)
	combo_time = maxf(0.0, combo_time - dt)
	skill_time = maxf(0.0, skill_time - dt)
	knock_cool = maxf(0.0, knock_cool - dt)
	# serve queued balls when the plunger lane is clear
	if pending > 0 and phys.lane_ball() == null:
		pending -= 1
		var pp: Array = table["plunger"]
		phys.add_ball(Vector2(pp[0], pp[1]))
		auto_timer = 0.7
	if auto_queue > 0 and phys.lane_ball() != null:
		auto_timer -= dt
		if auto_timer <= 0.0:
			auto_timer = 0.5
			if phys.launch(0.85):
				auto_queue -= 1
				play("launch")
				_launched()
	# spinner scoring
	if spin_left > 0:
		spin_timer -= dt
		if spin_timer <= 0.0:
			spin_timer = 0.06
			spin_left -= 1
			add(500)
			play("spinner")
	# lights-out ends with the 2X timer
	if x2_time <= 0.0 and view.blackout:
		view.set_blackout(false)
	# a ball in transit through a noclip hole
	if tele_ball != null:
		tele_time -= dt
		if tele_time <= 0.0:
			var nc: Dictionary = features["noclip"]
			if phys.balls.has(tele_ball):
				phys.release(tele_ball, Vector2(nc["exit"][0], nc["exit"][1]),
					Vector2(randf_range(-1.0, 1.0) * float(nc["vel"][0]), float(nc["vel"][1])))
			tele_ball = null
	# the wandering figure
	if mover_path.size() > 1:
		mover_cool = maxf(0.0, mover_cool - dt)
		var target: Vector2 = mover_path[mover_i]
		var sp := mover_speed * (2.2 if x2_time > 0.0 else 1.0) * (1.6 if multiball else 1.0)
		phys.mov_p[0] = phys.mov_p[0].move_toward(target, sp * dt)
		if phys.mov_p[0].distance_to(target) < 0.05:
			mover_i = (mover_i + 1) % mover_path.size()
	if rules:
		rules.tick(dt)
	# ball held in the saucer scoop
	if held != null:
		hold_time -= dt
		if hold_time <= 0.0:
			_release_held()


# ------------------------------------------------------------------ events
func _handle(ev: Array) -> void:
	var kind: String = ev[0]
	var id: String = ev[1]
	var val: float = ev[2]
	var ball: PinPhysics.Ball = ev[3]
	_count(kind + (":" + id if id != "" else ""))
	if state == ATTRACT:
		return
	if rules and rules.handle(kind, id, val, ball):
		return
	match kind:
		"bumper":
			bumper_hits += 1
			add(1000 + 250 * (wave - 1))
			view.bumper_hit(int(id))
			play("bumper")
		"sling":
			add(500)
			view.sling_hit(id.substr(6))
			play("sling")
		"target":
			if id.begins_with("drop"):
				_drop_hit(int(id.substr(4)))
			else:
				_stand_hit(id.substr(6))
		"sensor":
			_sensor(id, val, ball)
		"ramp_enter":
			play("ramp")
		"ramp_exit":
			_ramp_made(id)
		"drain":
			_drain(ball)
		"mover":
			if mover_cool <= 0.0:
				mover_cool = 0.6
				var mvv := 15000 * (3 if x2_time > 0.0 else 1)
				add(mvv)
				hud.message(tx("mover", "TARGET HIT"), Hud.commas(mvv), 1.2)
				play("growl")
				say("mover", 14.0)
				view.mover_hit()
		"knock":
			pass


func _drop_hit(i: int) -> void:
	if drops[i]:
		return
	drops[i] = true
	phys.set_kind_active("drop%d" % i, false)
	view.set_drop(i, true)
	view.set_beam(true)
	add(5000)
	play("drop")
	if drops[0] and drops[1] and drops[2]:
		add(25000)
		var sd := tx2("shield_down", "SHIELD DOWN", "HIT THE SAUCER")
		hud.message(sd[0], sd[1], 1.8)
		view.flash()


func _reset_drops() -> void:
	for i in range(3):
		drops[i] = false
		phys.set_kind_active("drop%d" % i, true)
		view.set_drop(i, false)
	view.set_beam(false)
	# never leave a ball sealed inside the pocket
	var ej: Array = table["scoop_eject"]
	var n := 0
	for b in phys.balls:
		if b.state == PinPhysics.FREE and b.pos.x > -2.9 and b.pos.x < 1.5 and b.pos.y > 13.4 and b.pos.y < 17.6:
			phys.release(b, Vector2(ej[0] + n * 1.2 - 0.6, ej[1] + 0.2), Vector2(randf_range(-4, 4), 14.0))
			n += 1


func _stand_hit(side: String) -> void:
	add(5000)
	play("target")
	view.stand_hit(side)
	if x2_time > 0.0:
		return
	stands[side] = true
	if stands["l"] and stands["r"]:
		stands = {"l": false, "r": false}
		x2_time = 25.0
		var xm := tx2("x2", "2X SCORING", "25 SECONDS")
		hud.message(xm[0], xm[1], 1.8)
		if features.get("lights_out", false):
			view.set_blackout(true)
			play("powerdown")
		else:
			play("jackpot")
			view.flash()
		say("x2")


func _rotate_lanes(dirn: int) -> void:
	if state != PLAY:
		return
	if dirn > 0:
		lanes = [lanes[2], lanes[0], lanes[1]]
	else:
		lanes = [lanes[1], lanes[2], lanes[0]]


func _sensor(id: String, speed: float, ball: PinPhysics.Ball) -> void:
	if id.begins_with("lane"):
		var i := int(id.substr(4))
		play("lane")
		add(3000)
		if skill_time > 0.0:
			if i == skill_lane:
				add(25000)
				hud.message("SKILL SHOT", "25,000", 1.6)
				play("jackpot")
			skill_time = 0.0
		lanes[i] = true
		if lanes[0] and lanes[1] and lanes[2]:
			lanes = [false, false, false]
			if bonus_x < 5:
				bonus_x += 1
			add(10000)
			hud.message("BONUS %dX" % bonus_x, "", 1.4)
			for j in range(3):
				view.flash_lamp("lane%d" % j, 1.0)
	elif id.begins_with("inlane"):
		add(2000)
		view.flash_lamp(id, 0.5)
		play("lane")
	elif id.begins_with("outlane"):
		add(5000)
		view.flash_lamp(id, 1.0)
	elif id.begins_with("orbit"):
		if ball.vel.y < -4.0 and ball.age > 2.0:
			add(7500)
			view.flash_lamp(id, 0.8)
			play("target")
			_earth()
	elif id == "spinner":
		spin_left = mini(spin_left + clampi(int(speed / 7.0), 1, 12), 30)
		view.spin(speed * 0.7 * (-1.0 if ball.vel.y < 0.0 else 1.0))
	elif id == "scoop":
		_scoop(ball)
	elif id == "noclip" and features.has("noclip") and tele_ball == null and state == PLAY:
		phys.hold(ball, ball.pos)
		ball.height = -3.0
		tele_ball = ball
		tele_time = 0.9
		add(10000)
		var nm := tx2("noclip", "TELEPORT", "10,000")
		hud.message(nm[0], nm[1], 1.4)
		play("glitch")
		say("noclip", 20.0)
		view.flash_lamp("noclip", 1.0)
		if not multiball and not _mb_progress() and ramps_to_mb <= 2:
			hud.message(nm[0], "%d MORE FOR MULTIBALL" % ramps_to_mb, 1.5)
		_earth()


func _earth() -> void:
	earth += 1
	if earth >= 5:
		earth = 0
		for j in range(5):
			view.flash_lamp("earth%d" % j, 1.5)
		if not extra_awarded:
			extra_awarded = true
			extra_balls += 1
			var lm := tx2("letters_done", "EXTRA BALL", "EARTH DEFENDED")
			hud.message(lm[0], lm[1], 2.2)
			play("extra")
			say("extra")
		else:
			add(100000)
			hud.message(tx("letters_again", "EARTH DEFENDED"), "100,000", 2.0)
			play("jackpot")


func _mb_progress() -> bool:
	## Ramps (and noclip holes) count down to a quick 2-ball multiball.
	if multiball:
		return false
	ramps_to_mb -= 1
	if ramps_to_mb > 0 or held != null:
		return false
	ramps_to_mb = RAMPS_FOR_MB
	multiball = true
	mb_quick = true
	ball_save = 10.0
	_serve(true)
	var mm := tx2("multiball", "MULTIBALL", "RAMPS SCORE JACKPOTS")
	hud.message(mm[0], mm[1], 2.4)
	play("multiball")
	say("multiball")
	view.flash()
	return true


func _ramp_made(side: String) -> void:
	ramps_ball += 1
	if combo_time > 0.0 and (combo_side != side or one_ramp):
		combo_n += 1
	else:
		combo_n = 1
	combo_side = side
	combo_time = 6.0
	view.flash_lamp("ramp_" + side, 0.8)
	if multiball:
		var jp := 75000 * wave
		add(jp)
		hud.message("JACKPOT", Hud.commas(jp), 1.6)
		play("jackpot")
		say("jackpot", 4.0)
		view.flash()
	else:
		var v := 10000 * combo_n
		add(v)
		if _mb_progress():
			pass
		else:
			var title: String = tx("ramp", "ROCKET RAMP") if combo_n == 1 else "%dX COMBO" % combo_n
			var sub := Hud.commas(v)
			if ramps_to_mb <= 2:
				sub = "%d MORE FOR MULTIBALL" % maxi(ramps_to_mb, 1)
			hud.message(title, sub, 1.5)
			play("target")
	_earth()


func _scoop(ball: PinPhysics.Ball) -> void:
	var sc: Array = table["scoop"]
	if held != null or state != PLAY:
		var ej: Array = table["scoop_eject"]
		if drops[0] or drops[1] or drops[2]:
			return
		phys.release(ball, Vector2(ej[0], ej[1]), Vector2(randf_range(-4, 4), 14.0))
		return
	phys.hold(ball, Vector2(sc[0], sc[1]))
	held = ball
	start_mb_on_release = false
	var all_down: bool = drops[0] and drops[1] and drops[2]
	hits_ball += 1
	if multiball:
		var sj := 150000 * wave
		add(sj)
		hold_time = 1.3
		hud.message("SUPER JACKPOT", Hud.commas(sj), 1.8)
		play("jackpot")
		view.saucer_hit()
		return
	var v := 50000 * wave * (2 if all_down else 1)
	add(v)
	saucer_hp -= 1
	if saucer_hp <= 0:
		hold_time = 2.6
		start_mb_on_release = true
		view.saucer_destroy()
		play("explode")
		hud.message(tx("destroyed", "SAUCER DESTROYED"), Hud.commas(v), 2.4)
	else:
		hold_time = 1.5
		view.saucer_hit()
		play("saucer_hit")
		hud.message(tx("hit", "DIRECT HIT"), Hud.commas(v), 1.5)
		say("hit", 3.0)


func _release_held() -> void:
	var ej: Array = table["scoop_eject"]
	var b := held
	held = null
	_reset_drops()
	if phys.balls.has(b):
		phys.release(b, Vector2(ej[0], ej[1]), Vector2(randf_range(-5, 5), 16.0))
	if start_mb_on_release:
		start_mb_on_release = false
		multiball = true
		mb_quick = false
		ball_save = 14.0
		_serve(true)
		_serve(true)
		var mm := tx2("multiball", "MULTIBALL", "RAMPS SCORE JACKPOTS")
		hud.message(mm[0], mm[1], 2.4)
		play("multiball")
		say("multiball")
		view.flash()


func _drain(ball: PinPhysics.Ball) -> void:
	phys.remove_ball(ball)
	if state != PLAY:
		return
	play("drain")
	if ball_save > 0.0 and not tilted:
		_serve(true)
		hud.message("BALL SAVED", "", 1.3)
		say("saved", 2.0)
		return
	var left := phys.balls.size() + pending
	if multiball and left <= 1:
		multiball = false
		if mb_quick:
			mb_quick = false
		else:
			wave += 1
			saucer_hp = 3
			view.saucer_reset()
			hud.message(tx("wave", "WAVE %d INCOMING") % wave, "", 2.0)
	if left == 0:
		_end_ball()


# ------------------------------------------------------------------ lamps
func _update_lamps() -> void:
	if state == ATTRACT:
		var n := view.lamp_mode.size()
		var k := int(state_time * 9.0)
		for i in range(n):
			view.lamp_mode[i] = 1 if (i + k) % 4 == 0 else 0
		return
	for i in range(3):
		var m := 1 if lanes[i] else 0
		if skill_time > 0.0 and i == skill_lane:
			m = 3
		view.set_lamp("lane%d" % i, m)
		view.set_lamp("hit%d" % i, 1 if (3 - saucer_hp) > i else 0)
	for i in range(5):
		view.set_lamp("earth%d" % i, 1 if i < earth else (2 if i == earth else 0))
	for n in range(2, 6):
		view.set_lamp("bx%d" % n, 1 if bonus_x >= n else 0)
	var open: bool = drops[0] or drops[1] or drops[2]
	view.set_lamp("saucer", 3 if multiball else (2 if open else 1))
	for s in ["l", "r"]:
		view.set_lamp("stand_" + s, 3 if x2_time > 0.0 else (1 if stands[s] else 2))
		var rm := 1
		if multiball:
			rm = 3
		elif combo_time > 0.0 and combo_side != s:
			rm = 2
		view.set_lamp("ramp_" + s, rm)
		view.set_lamp("orbit_" + s, 1)
		view.set_lamp("noclip", 2)
		view.set_lamp("inlane_" + s, 0)
		view.set_lamp("outlane_" + s, 0)
	view.set_lamp("extra", 1 if extra_balls > 0 else 0)
	view.set_lamp("again", 2 if ball_save > 0.0 else (1 if extra_balls > 0 else 0))
	if rules:
		rules.lamps()


# ------------------------------------------------------------------ button setup
func _begin_setup() -> void:
	state = SETUP
	setup_step = 0
	setup_cool = 0.8
	any_hold = 0.0
	setup_map = {}
	hud.show_attract(false)
	_setup_prompt()


func _setup_prompt() -> void:
	if setup_step >= SETUP_STEPS.size():
		_apply_map()
		_save()
		_enter_attract()
		return
	hud.show_setup(true, setup_text(setup_step))
	state_time = 0.0


static func setup_text(at: int) -> String:
	return "PRESS THE BUTTON FOR\n\n%s\n\n\n(%d OF %d)\n\nESC OR WAIT 10 SEC\nTO SKIP THIS ONE" % [
		SETUP_STEPS[at][1], at + 1, SETUP_STEPS.size()]


func _setup_take(d: Dictionary) -> void:
	if not d.is_empty():
		for k in setup_map:
			if setup_map[k] == d:
				return   # already used for another action
		setup_map[SETUP_STEPS[setup_step][0]] = d
		play("target")
	setup_step += 1
	setup_cool = 0.45
	_setup_prompt()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		joy_down = maxi(0, joy_down + (1 if event.pressed else -1))
	if state == ATTRACT and event is InputEventKey and event.pressed and event.physical_keycode == KEY_M:
		_begin_setup()
		return
	if state == ATTRACT and event is InputEventKey and event.pressed and event.physical_keycode == KEY_G:
		open_guide()
		return
	if state != SETUP or setup_cool > 0.0:
		return
	if event is InputEventJoypadButton and event.pressed:
		_setup_take({"type": "btn", "index": event.button_index})
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.7:
		_setup_take({"type": "axis", "index": event.axis, "sign": signf(event.axis_value)})
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			_setup_take({})
		else:
			_setup_take({"type": "key", "index": event.physical_keycode})


func _process(_dt: float) -> void:
	if state == SETUP and state_time > 10.0:
		_setup_take({})


# ------------------------------------------------------------------ test bot
func _bot(dt: float) -> void:
	bot_press[0] = maxf(0.0, bot_press[0] - dt)
	bot_press[1] = maxf(0.0, bot_press[1] - dt)
	for b in phys.balls:
		if b.state != PinPhysics.FREE:
			continue
		for i in range(2):
			var f: PinPhysics.Flipper = phys.flippers[i]
			var dx := (b.pos.x - f.pivot.x) * f.sgn
			if dx > 0.4 and dx < 3.1 and b.pos.y > 33.6 and b.pos.y < 36.6 and b.vel.y > -4.0 and bot_press[i] <= 0.0:
				if randf() < 0.5:
					bot_press[i] = 0.16
	if state == PLAY and phys.lane_ball() != null and auto_queue == 0:
		var lb := phys.lane_ball()
		if lb.pos.y > 36.3 and absf(lb.vel.y) < 1.0:
			if phys.launch(randf_range(0.3, 1.0)):
				_launched()
				_count("launch")
