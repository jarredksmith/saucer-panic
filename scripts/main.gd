extends Node2D
## Entry point: window and screen rotation, input bindings, and the game loop.
##
## The whole game renders into a 600x1024 portrait SubViewport. On the cabinet
## the 7" panel is a landscape 1024x600 display mounted sideways, so the
## viewport is drawn rotated instead of rotating the OS desktop.
##
## Optional arguments (after `--`):
##   --rotate=0|90|270   force a rotation        --windowed   don't go fullscreen
##   --fill=0|1          stretch the picture to cover the whole screen
##   --sim=SECONDS       headless self-play test --shot=FILE  save a screenshot and quit
##   --play              with --shot, capture a game in progress instead of the title screen

const VW := 600
const VH := 1024
const SETTINGS := "user://settings.cfg"

var vp: SubViewport
var screen: Sprite2D
var game: Game
var phys: PinPhysics
var rotate_deg := -1      # -1 = automatic
var args := {}
var frames := 0
var fill := false     # stretch to cover the screen, for panels fed a signal of another shape


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var on_pi := OS.has_feature("arm64") or OS.has_feature("arm32")
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	rotate_deg = int(cf.get_value("display", "rotate", -1))
	var fullscreen: bool = cf.get_value("display", "fullscreen", on_pi)
	var fancy: bool = cf.get_value("display", "glow", not on_pi)
	fill = cf.get_value("display", "fill", on_pi)
	if args.has("fill"):
		fill = args["fill"] != "0"
	if not cf.has_section_key("display", "fill"):
		cf.set_value("display", "fill", fill)
		cf.save(SETTINGS)
	if not FileAccess.file_exists(SETTINGS):
		cf.set_value("display", "rotate", rotate_deg)
		cf.set_value("display", "fullscreen", fullscreen)
		cf.set_value("display", "glow", fancy)
		cf.save(SETTINGS)
	if args.has("rotate"):
		rotate_deg = int(args["rotate"])
	if args.has("windowed") or args.has("shot") or args.has("sim"):
		fullscreen = false
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

	_bind_inputs()

	var f := FileAccess.open("res://assets/table.json", FileAccess.READ)
	var table: Dictionary = JSON.parse_string(f.get_as_text())

	vp = SubViewport.new()
	vp.size = Vector2i(VW, VH)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_DISABLED if on_pi else Viewport.MSAA_2X
	add_child(vp)
	screen = Sprite2D.new()
	screen.texture = vp.get_texture()
	add_child(screen)
	get_viewport().size_changed.connect(_layout)
	_layout()

	phys = PinPhysics.new()
	phys.setup(table)
	var view := TableView.new()
	vp.add_child(view)
	view.build(table, fancy)
	var hud := Hud.new()
	vp.add_child(hud)
	hud.build()
	game = Game.new()
	add_child(game)
	game.init(table, phys, view, hud)

	if args.has("shots"):
		_shot_map()
	elif args.has("sim"):
		_simulate(float(args["sim"]))


func _bind_inputs() -> void:
	var keys := {
		"flip_l": [KEY_SHIFT, KEY_Z, KEY_LEFT],
		"flip_r": [KEY_SLASH, KEY_RIGHT, KEY_CTRL],
		"launch": [KEY_ENTER, KEY_SPACE, KEY_DOWN],
		"start": [KEY_1, KEY_S],
		"nudge_l": [KEY_X],
		"nudge_r": [KEY_PERIOD],
	}
	var pads := {
		"flip_l": JOY_BUTTON_LEFT_SHOULDER, "flip_r": JOY_BUTTON_RIGHT_SHOULDER, "launch": JOY_BUTTON_A,
		"start": JOY_BUTTON_START, "nudge_l": JOY_BUTTON_X, "nudge_r": JOY_BUTTON_B,
	}
	for action in keys:
		InputMap.add_action(action, 0.5)
		for k in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
		var j := InputEventJoypadButton.new()
		j.device = -1
		j.button_index = pads[action]
		InputMap.action_add_event(action, j)


func _layout() -> void:
	var win := get_viewport_rect().size
	var rot := rotate_deg
	if rot < 0:
		var on_pi := OS.has_feature("arm64") or OS.has_feature("arm32")
		rot = 90 if (on_pi and win.x > win.y) else 0
	var w := float(VW)
	var h := float(VH)
	if rot == 90 or rot == 270:
		w = VH
		h = VW
	var k := minf(win.x / w, win.y / h)
	screen.position = win * 0.5
	screen.rotation_degrees = rot
	screen.scale = Vector2(k, k)
	if fill:
		# Cover the whole screen even if that means uneven scaling. A 1024x600
		# panel that only accepts a 1024x768 signal squeezes it back to the right
		# shape, so filling the signal is what makes the picture correct on the glass.
		if rot == 90 or rot == 270:
			screen.scale = Vector2(win.y / VW, win.x / VH)
		else:
			screen.scale = Vector2(win.x / VW, win.y / VH)
	print("display: screen=%s window=%s rotate=%d fill=%s scale=%s" % [
		DisplayServer.screen_get_size(), win, rot, fill, screen.scale])


func _physics_process(delta: float) -> void:
	if args.has("sim") or args.has("shots"):
		return
	game.tick(delta)


func _process(_delta: float) -> void:
	frames += 1
	if args.has("shot"):
		if args.has("play") and frames == 5:
			game.bot = true
		var wait := 520 if args.has("play") else 20
		if args.has("frames"):
			wait = int(args["frames"])
		if frames == wait:
			var img := get_viewport().get_texture().get_image()
			img.save_png(args["shot"])
			get_tree().quit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_R and game.state != Game.SETUP:
		var order := [0, 90, 270]
		var cur := order.find(maxi(rotate_deg, 0))
		rotate_deg = order[(cur + 1) % 3]
		var cf := ConfigFile.new()
		cf.load(SETTINGS)
		cf.set_value("display", "rotate", rotate_deg)
		cf.save(SETTINGS)
		_layout()
	elif event.physical_keycode == KEY_ESCAPE and game.state != Game.SETUP:
		get_tree().quit()
	elif event.physical_keycode == KEY_F11:
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _simulate(seconds: float) -> void:
	## Plays the table with a simple bot as fast as possible and prints a report.
	seed(12345)
	game.bot = true
	var steps := int(seconds * 60.0)
	var games := 0
	var best := 0
	var total := 0
	var max_balls := 0
	var t0 := Time.get_ticks_msec()
	var prev_state := game.state
	for i in range(steps):
		game.tick(1.0 / 60.0)
		max_balls = maxi(max_balls, phys.balls.size())
		if game.state == Game.OVER and prev_state != Game.OVER:
			games += 1
			best = maxi(best, game.score)
			total += game.score
		prev_state = game.state
		for b in phys.balls:
			if is_nan(b.pos.x) or absf(b.pos.x) > 10.6 or b.pos.y < -0.6 or b.pos.y > 41.0:
				print("BALL OUT OF BOUNDS at ", b.pos, " step ", i)
				phys.remove_ball(b)
				break
	var ms := Time.get_ticks_msec() - t0
	print("SIM %ds in %dms (%.1fx realtime)" % [int(seconds), ms, seconds * 1000.0 / maxf(ms, 1)])
	print("games=%d best=%d avg=%d max_balls=%d" % [games, best, total / maxi(games, 1), max_balls])
	var keys := game.stats.keys()
	keys.sort()
	for k in keys:
		print("  %-22s %d" % [k, game.stats[k]])
	get_tree().quit()


func _shot_map() -> void:
	## Developer check: feed balls to each flipper, flip at different moments
	## and count what the shots reach.
	for side in range(2):
		var f: PinPhysics.Flipper = phys.flippers[side]
		var hist := {}
		for variant in range(24):
			for step in range(3, 30):
				var trigger := step * 0.1
				for b in phys.balls.duplicate():
					phys.remove_ball(b)
				phys.events.clear()
				f.pressed = false
				f.angle = f.rest
				var ball := phys.add_ball(Vector2(f.pivot.x - f.sgn * 3.5, 29.0 + variant * 0.07))
				var fired := false
				var first := ""
				for i in range(60 * 4):
					var along := (ball.pos.x - f.pivot.x) * f.sgn
					if not fired and along >= trigger and ball.pos.y > 33.0:
						fired = true
						f.pressed = true
					phys.step(1.0 / 60.0)
					for ev in phys.events:
						if not fired or first != "":
							continue
						var id := String(ev[1])
						if ev[0] in ["ramp_enter", "target", "bumper", "drain"]:
							first = "%s %s" % [ev[0], id]
						elif ev[0] == "sensor" and (id.begins_with("orbit") or id == "scoop" or id.begins_with("lane") or id == "spinner"):
							first = "sensor " + id
					phys.events.clear()
					if first != "" or not phys.balls.has(ball):
						break
				if first == "":
					first = "(nothing)"
				hist[first] = int(hist.get(first, 0)) + 1
		print("--- %s flipper" % ("left" if side == 0 else "right"))
		var keys := hist.keys()
		keys.sort()
		for k in keys:
			print("  %-24s %d" % [k, hist[k]])
	get_tree().quit()
