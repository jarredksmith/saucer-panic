extends Node2D
## Entry point: window and screen rotation, input bindings, table loading and the game loop.
##
## The whole game renders into a 600x1024 portrait SubViewport. On the cabinet
## the 7" panel is a landscape display mounted sideways, so the viewport is
## drawn rotated instead of rotating the OS desktop.
##
## Optional arguments (after `--`):
##   --rotate=0|90|270   force a rotation        --windowed   don't go fullscreen
##   --fill=0|1          stretch the picture to cover the whole screen
##   --table=N           start on table N        --view=N     camera view 0, 1 or 2
##   --sim=SECONDS       headless self-play test --shots      list what each flipper can reach
##   --shot=FILE         save a screenshot and quit (add --play for a game in progress)
##   --loading           with --shot: capture the loading picture instead

const VW := 600
const VH := 1024
const SETTINGS := "user://settings.cfg"
const TABLES := ["res://assets/table.json", "res://assets/tables/backrooms/table.json",
		"res://assets/tables/oklahoma/table.json", "res://assets/tables/lastresort/table.json",
		"res://assets/tables/deadair/table.json", "res://assets/tables/badmedicine/table.json",
		"res://assets/tables/slingshot/table.json", "res://assets/tables/founding/table.json",
		"res://assets/tables/cushions/table.json"]

var vp: SubViewport
var screen: Sprite2D
var game: Game
var phys: PinPhysics
var view: TableView
var hud: Hud
var rotate_deg := -1      # -1 = automatic
var args := {}
var frames := 0
var fill := false     # stretch to cover the screen, for panels fed a signal of another shape
var fancy := true
var table_index := 0
var view_mode := 0
var switching := false
var picker: Picker
var seen := {}
var prep_note := ""
var bake_ss := 2
var opening := false          # a table is being built behind the menu
var backbox: Backbox
var aa := 4             # MSAA samples for the 3D picture: 0, 2 or 4
var sharp := 0.0        # render scale; 0 picks it from the screen so the picture is never enlarged
var fps_label: Label
var lod := 6.0
# Picture quality steps, best first. Unless a setting was chosen by hand, the game starts at the
# best one and steps down by itself whenever the machine cannot keep up.
const QUALITY := [[4, 0.0], [4, 1.0], [2, 1.0], [0, 1.0]]
var q_auto := true
var q_level := 0
var q_first := 0
var q_id := "saucer"
var q_t := 0.0
var q_n := 0
var q_slow := 0
var q_settle := 6.0
var compact := false   # score lives on the backbox display, so the main screen shows only the table


func _ready() -> void:
	backbox = Backbox.new()
	add_child(backbox)
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var on_pi := OS.has_feature("arm64") or OS.has_feature("arm32")
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	rotate_deg = int(cf.get_value("display", "rotate", -1))
	var fullscreen: bool = cf.get_value("display", "fullscreen", on_pi)
	fancy = cf.get_value("display", "glow", not on_pi)
	fill = cf.get_value("display", "fill", on_pi)
	# --aa=0|2|4 and --scale=1.0..2.0 (0 = fit the screen) fix the quality by hand and are
	# remembered; --auto goes back to letting the game choose.
	if args.has("auto"):
		for key in ["aa", "scale", "level"]:
			if cf.has_section_key("display", key):
				cf.erase_section_key("display", key)
		if cf.has_section("quality"):
			cf.erase_section("quality")
		cf.save(SETTINGS)
	q_auto = not cf.has_section_key("display", "aa")
	# A Pi starts one step down (smoothing on, native render size); the larger render size is
	# a 64% bigger job and is only used there when asked for with --scale=0.
	q_first = 1 if on_pi else 0
	# The scenery picture at twice the size needs about 94 MB of graphics memory for a moment,
	# against 24 MB at normal size. A 1 GB Pi took nine seconds over it. --ss=2 forces it.
	bake_ss = int(args.get("ss", "1" if on_pi else "2"))
	q_level = q_first
	aa = int(cf.get_value("display", "aa", QUALITY[q_level][0]))
	sharp = float(cf.get_value("display", "scale", QUALITY[q_level][1]))
	# --bass=0..2 sets the strength of the subwoofer thumps (0 turns them off); remembered
	if args.has("bass"):
		cf.set_value("audio", "bass", clampf(float(args["bass"]), 0.0, 2.0))
		cf.save(SETTINGS)
	if args.has("aa") or args.has("scale"):
		q_auto = false
		aa = int(args.get("aa", str(aa)))
		sharp = float(args.get("scale", str(sharp)))
		cf.set_value("display", "aa", aa)
		cf.set_value("display", "scale", sharp)
		cf.save(SETTINGS)
	table_index = clampi(int(cf.get_value("game", "table", 0)), 0, TABLES.size() - 1)
	view_mode = int(cf.get_value("game", "view", 0))
	if not cf.has_section_key("display", "fill") or not FileAccess.file_exists(SETTINGS):
		cf.set_value("display", "rotate", rotate_deg)
		cf.set_value("display", "fullscreen", fullscreen)
		cf.set_value("display", "glow", fancy)
		cf.set_value("display", "fill", fill)
		cf.save(SETTINGS)
	if args.has("fill"):
		fill = args["fill"] != "0"
	if args.has("rotate"):
		rotate_deg = int(args["rotate"])
	if args.has("table"):
		table_index = clampi(int(args["table"]), 0, TABLES.size() - 1)
	if args.has("view"):
		view_mode = int(args["view"])
	if args.has("windowed") or args.has("shot") or args.has("sim") or args.has("shots"):
		fullscreen = false
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

	_bind_inputs()

	vp = SubViewport.new()
	vp.size = Vector2i(VW, VH)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_set_aa()
	# Imported models carry simpler versions of themselves; this picks them sooner. At this
	# screen size the difference is not visible, and triangles are what a Pi 4 runs short of.
	vp.mesh_lod_threshold = float(args.get("lod", str(lod)))
	vp.size_2d_override = Vector2i(VW, VH)      # the score display and menus keep their 600x1024 layout
	vp.size_2d_override_stretch = true
	add_child(vp)
	screen = Sprite2D.new()
	screen.texture = vp.get_texture()
	add_child(screen)
	get_viewport().size_changed.connect(_layout)
	_layout()

	picker = Picker.new()
	picker.setup(TABLES, vp)
	picker.picked.connect(_on_picked)
	picker.ready_to_play.connect(_on_ready_to_play)
	add_child(picker)
	# A loading picture goes up first, so the screen is never blank while the table is built.
	var quiet := args.has("shot") or args.has("sim") or args.has("shots") or args.has("bench") or args.has("parts")
	if not quiet or args.has("loading"):
		var card := Sprite2D.new()
		card.texture = load("res://assets/art/loading.png")
		screen.add_child(card)
		for i in range(3):
			await get_tree().process_frame
		if args.has("loading") and args.has("shot"):
			get_viewport().get_texture().get_image().save_png(args["shot"])
			get_tree().quit()
			return
		await picker.prepare()
		if not args.has("noprep") and not args.has("inputtest") or args.has("prep"):
			var t_prep := Time.get_ticks_msec()
			var sh := Shaders.new()
			add_child(sh)
			var bar := ColorRect.new()
			bar.color = Color(1.0, 0.58, 0.08)
			card.add_child(bar)
			await sh.build_all(vp, fancy, [TableView.BALL_SHADER, TableView.BAKE_SHADER, SlToys.DARK_SHADER], func(k: float):
				bar.position = Vector2(-200, 440)
				bar.size = Vector2(400.0 * k, 8))
			t_prep = Time.get_ticks_msec() - t_prep
			print("PREP %d ms, shader files %d" % [t_prep, _count_files("user://shader_cache")])
			prep_note = "PREP %.1f" % (t_prep / 1000.0)
			picker.note(prep_note)
		if quiet or args.has("direct") or (args.has("inputtest") and args["inputtest"] not in ["menu", "worlds"]):
			load_table(table_index)         # --direct: straight to one table, for testing
		else:
			switching = true
			vp.disable_3d = true
			picker.enter(table_index)
			if args.has("loadtest"):
				picker.play.call_deferred()
		await get_tree().process_frame
		await get_tree().process_frame
		card.queue_free()
	else:
		load_table(table_index)

	if args.has("shots"):
		_shot_map()
	elif args.has("sim"):
		_simulate(float(args["sim"]))


func _drop_table() -> void:
	for old in [game, view, hud]:
		if is_instance_valid(old):
			old.queue_free()
	game = null
	view = null
	hud = null
	picker.built = -1
	picker.table_files = {}


func load_table(index: int) -> void:
	## Tears down the current table, if any, and builds another one.
	var t_load := Time.get_ticks_msec()
	table_index = posmod(index, TABLES.size())
	_drop_table()
	var f := FileAccess.open(TABLES[table_index], FileAccess.READ)
	var table: Dictionary = JSON.parse_string(f.get_as_text())
	phys = PinPhysics.new()
	phys.setup(table)
	_table_quality(String(table.get("id", "saucer")))
	view = TableView.new()
	view.view_mode = view_mode
	vp.add_child(view)
	view.lite = args.has("lite")
	view.nomodels = args.has("nomodels")
	view.bake_on = not args.has("nobake")
	view.hold_bake = opening
	view.bake_ss = bake_ss
	view.build(table, fancy)
	if args.has("tris"):
		_tally.call_deferred()
	hud = Hud.new()
	vp.add_child(hud)
	hud.build(table)
	hud.set_picker(table_index, TABLES.size())
	game = Game.new()
	add_child(game)
	game.init(table, phys, view, hud)
	game.table_change.connect(_on_table_change, CONNECT_DEFERRED)
	game.view_change.connect(_on_view_change)
	switching = false
	picker.built = table_index
	_apply_compact()
	if args.has("fps") or args.has("stats"):
		print("table %d built in %d ms" % [table_index, Time.get_ticks_msec() - t_load])


func _apply_compact() -> void:
	hud.compact = compact
	view.compact = compact
	view.set_view(view_mode)


func _save_choice() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("game", "table", table_index)
	cf.set_value("game", "view", view_mode)
	cf.save(SETTINGS)


func _on_table_change(dirn: int) -> void:
	## A flipper on the title screen after a game: the main menu takes over from the table.
	if switching or TABLES.size() < 2 or picker.cards.is_empty():
		return
	switching = true
	vp.disable_3d = true
	game.music.stop()
	hud.visible = false
	picker.enter(table_index + dirn)


func _on_picked(index: int) -> void:
	## Start was pressed in the menu. The last table goes first, to make room for this one.
	if index != picker.built:
		_drop_table()


func _on_ready_to_play(index: int) -> void:
	var T0 := Time.get_ticks_msec()
	compact = backbox.linked      # known before the table goes up, so nothing is re-arranged after
	if args.has("compact"):
		compact = int(args["compact"]) != 0
	if index == picker.built and game != null:       # played last, and still here
		if hud.compact != compact:
			_apply_compact()
		hud.visible = true
	else:
		await get_tree().process_frame               # let "GET READY" be seen first
		opening = true
		load_table(index)
		var t_built := Time.get_ticks_msec()
		opening = false
		switching = true
		_save_choice()
		game.hush()
		# Drawing a table for the first time is slow, so it is done behind the title. Everything
		# is first drawn into a picture the size of a stamp, which gets the graphics chip ready
		# without filling a screen nobody sees. Then the one full picture of the scenery is taken.
		vp.disable_3d = true
		var stamp := view.small_picture(vp.msaa_3d)
		await get_tree().process_frame
		view.show_hidden(true)
		await get_tree().process_frame
		await get_tree().process_frame
		if args.has("shaderlist"):
			var own := {}
			for e in view.static_parts + view.watched:
				own[e[0]] = view._own_material(e[0], e[1])
			Shaders.list(view, seen, own, view.find_children("*", "OmniLight3D", true, false))
		view.show_hidden(false)
		stamp.get_texture().get_image()          # waits for the graphics chip, so the times below are honest
		stamp.queue_free()
		var t_warm := Time.get_ticks_msec()
		view.get_ready(phys)
		var t_toys := Time.get_ticks_msec()
		for i in range(60):
			await get_tree().process_frame
			if not view.baking:
				break
		var t_pic := Time.get_ticks_msec()
		vp.disable_3d = false
		await get_tree().process_frame
		await get_tree().process_frame
		picker.note("%s   LOAD %.1f + %.1f + %.1f\nTOYS %.1f   PICTURE %.1f   SHOW %.1f   %s" % [prep_note, (T0 - picker.asked) / 1000.0,
				(t_built - T0) / 1000.0, (t_warm - t_built) / 1000.0, (t_toys - t_warm) / 1000.0, (t_pic - t_toys) / 1000.0,
				(Time.get_ticks_msec() - t_pic) / 1000.0, _memory()])
		if args.has("loadtest"):
			print("LOAD    %s pictures %d" % [picker.timing, view.bake_serial])
	hud.show_attract(false)
	vp.disable_3d = false
	print("LOAD %s total %d ms, shader files %d" % [table_id_of(index), Time.get_ticks_msec() - T0, _count_files("user://shader_cache")])
	if args.has("loadtest"):
		if index + 1 < TABLES.size():
			hud.visible = false
			switching = true
			picker.leave()
			picker.enter(index + 1)
			picker.play.call_deferred()
		else:
			if args.has("shaderlist"):
				var fo := FileAccess.open(args["shaderlist"], FileAccess.WRITE)
				fo.store_string(JSON.stringify(seen.values(), " "))
				fo.close()
				print("shader kinds: %d" % seen.size())
			get_tree().quit()
		return
	picker.leave()
	await get_tree().process_frame    # the table is on screen; now the voice, music and ball
	switching = false
	game._load_save()             # the buttons may have been set up again in the menu
	game.start_game()


func _on_view_change() -> void:
	if switching:
		return
	view_mode = (view_mode + 1) % 3
	view.set_view(view_mode)
	hud.message(TableView.VIEW_NAMES[view_mode], "", 1.2)
	_save_choice()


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


func _set_aa() -> void:
	vp.msaa_3d = Viewport.MSAA_4X if aa >= 4 else (Viewport.MSAA_2X if aa >= 2 else Viewport.MSAA_DISABLED)


func _table_quality(id: String) -> void:
	## Each table remembers its own picture quality, so one heavy table does not lower the rest.
	q_id = id
	if not q_auto:
		return
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	q_level = clampi(int(cf.get_value("quality", id, q_first)), 0, QUALITY.size() - 1)
	aa = QUALITY[q_level][0]
	sharp = QUALITY[q_level][1]
	q_slow = 0
	q_settle = 6.0
	_set_aa()
	_layout()


func _watch_speed(delta: float) -> void:
	## Counts frames; if two four-second stretches in a row run well under the screen's rate,
	## drops to the next quality step and remembers it.
	if args.has("shot") or args.has("sim") or args.has("shots"):
		return
	if switching or vp.disable_3d or (game.state != Game.PLAY and not args.has("fps")):
		q_settle = 3.0            # only a table being played says how fast it draws
		return
	if q_settle > 0.0:
		q_settle -= delta
		q_t = 0.0
		q_n = 0
		return
	q_t += delta
	q_n += 1
	if q_t < 4.0:
		return
	var fps := q_n / q_t
	q_t = 0.0
	q_n = 0
	if args.has("fps"):
		print("fps: %.0f  (aa=%d render=%s%s)  game logic %.1f ms/tick, frame script %.1f ms, draw calls %d, triangles %d, objects %d" % [
			fps, aa, vp.size, " auto" if q_auto else "",
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
		if fps_label == null:
			fps_label = Label.new()
			fps_label.add_theme_font_size_override("font_size", 22)
			fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
			fps_label.add_theme_constant_override("outline_size", 6)
			fps_label.position = Vector2(8, 4)
			var layer := CanvasLayer.new()
			layer.layer = 50
			vp.add_child(layer)
			layer.add_child(fps_label)
		fps_label.text = "%.0f FPS  AA %d  %dx%d" % [fps, aa, vp.size.x, vp.size.y]
	if not q_auto or q_level >= QUALITY.size() - 1:
		return
	var rate := DisplayServer.screen_get_refresh_rate()
	if not (rate >= 30.0 and rate <= 60.0):      # unknown (it can come back as NaN) or faster than the game needs
		rate = 60.0
	q_slow = q_slow + 1 if fps < rate * 0.85 else 0
	if q_slow >= 2:
		q_slow = 0
		q_level += 1
		aa = QUALITY[q_level][0]
		sharp = QUALITY[q_level][1]
		_set_aa()
		_layout()
		q_settle = 3.0
		var cf := ConfigFile.new()
		cf.load(SETTINGS)
		cf.set_value("quality", q_id, q_level)
		cf.save(SETTINGS)
		print("picture quality lowered to step %d (aa=%d render=%s): %.0f fps was too slow" % [q_level, aa, vp.size, fps])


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
	# Render at the size the picture is shown, so the 3D scene is never enlarged afterwards.
	var s := sharp
	if s <= 0.0:
		s = clampf(maxf(screen.scale.x, screen.scale.y), 1.0, 1.6)
	if sharp <= 0.0 and (args.has("shot") or args.has("sim") or args.has("shots")):
		s = 1.0
	var want := Vector2i(roundi(VW * s), roundi(VH * s))
	if vp.size != want:
		vp.size = want
		if is_instance_valid(view):
			view.bake.call_deferred()
	screen.scale /= s
	print("display: screen=%s window=%s rotate=%d fill=%s render=%s aa=%d" % [
		DisplayServer.screen_get_size(), win, rot, fill, vp.size, aa])


const STEP_HZ := 480.0      # ball physics steps a second, whatever the frame rate
var step_left := 0.0


func _advance(delta: float) -> void:
	## Moves the game on by exactly the time this frame covers, in one go. On a fixed 60-a-second
	## clock, a machine drawing 45 frames a second showed some positions twice and skipped others,
	## which looked like stutter, and the 3D parts were updated for frames nobody saw.
	if args.has("sim") or args.has("shots") or switching or game == null:
		return
	if args.has("inputtest") or args.has("shot"):
		delta = 1.0 / 60.0                    # tests and pictures always run at the same pace
	if args.has("inputtest"):
		_input_test()
	step_left += minf(delta, 0.1) * STEP_HZ   # after a long hitch, carry on rather than leap ahead
	# round to the nearest whole step (not down), so a steady 60 is always 8 steps and never 7 then 9
	var steps := roundi(step_left)
	if steps < 1:
		return
	step_left -= steps
	game.tick(steps / STEP_HZ)


func _rest_3d() -> void:
	## The title picture and the menu pages cover the whole table, so the table is not drawn
	## behind them. It is given a few seconds first, to take its picture of the scenery.
	var covered: bool = hud.attract.visible or hud.guide.visible or hud.setup.visible or hud.entry.visible
	vp.disable_3d = covered and view.settled() and not args.has("bench") and not args.has("parts")


func _process(_delta: float) -> void:
	if picker == null:        # still setting up
		return
	if not (args.has("sim") or args.has("shots")):
		picker.tick(_delta)
	if switching:             # in the main menu: no table is running
		if args.has("inputtest"):
			_input_test()
		backbox.show_table(_delta, picker.index, picker.high)
		return
	if game == null:          # still on the loading picture
		return
	_advance(_delta)
	if not switching and is_instance_valid(view) and is_instance_valid(hud):
		_rest_3d()
	frames += 1
	if args.has("bench"):
		_bench(_delta)
		return
	if args.has("parts"):
		_parts(_delta)
		return
	_watch_speed(_delta)
	if not switching and is_instance_valid(game) and is_instance_valid(hud):
		backbox.update(_delta, table_index, game, hud)
		var want := backbox.linked
		if args.has("compact"):
			want = int(args["compact"]) != 0
		if want != compact:
			compact = want
			_apply_compact()
	if args.has("shot"):
		if args.has("play") and frames == maxi(5, int(args["play"])):      # --play=FRAME starts later
			game.bot = true
		if args.has("ok") and frames == 8 and game.rules:
			game.rules.debug(String(args["ok"]))
		if args.has("guide") and frames == 8:           # --guide=PAGE: the rules guide, for a picture of it
			game.open_guide()
			for i in range(int(args["guide"])):
				hud.guide.turn(1)
		if args.has("guidecheck") and frames >= 8:      # --guidecheck: does every page fit?
			if frames == 8:
				game.open_guide()
			elif frames % 3 == 0:
				print("guide %s page %d/%d '%s' over by %d" % [game.table_id, hud.guide.page + 1, hud.guide.pages.size(),
						hud.guide.head.text, int(hud.guide.overflow())])
				if hud.guide.page == hud.guide.pages.size() - 1:
					get_tree().quit()
					return
				hud.guide.turn(1)
			return
		if args.has("entry") and frames == 8:           # --entry: the initials screen
			game.entry_queue = [{"player": 0, "score": 12345600}]
			game._next_entry()
		var wait := 520 if args.has("play") else 20
		if args.has("wait"):                            # --wait=FRAMES: take the picture later (or sooner)
			wait = int(args["wait"])
		if args.has("frames"):
			wait = int(args["frames"])
		if args.has("dark") and frames == wait - 40:
			game.x2_time = 20.0
			view.set_blackout(true)
		if frames == wait:
			if args.has("stats"):       # --stats: what this frame cost to draw
				print("stats: table %d  draw calls %d, triangles %d, objects %d, video memory %.0f MB" % [table_index,
					int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
					int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
					int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
			var img := get_viewport().get_texture().get_image()
			img.save_png(args["shot"])
			get_tree().quit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or game == null or switching:
		if switching and event.pressed and not event.echo:
			if event.physical_keycode == KEY_T and picker.state == Picker.IDLE:
				picker.go(picker.index + 1)
			elif event.physical_keycode == KEY_ESCAPE and picker.state == Picker.IDLE:
				get_tree().quit()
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
	elif event.physical_keycode == KEY_V and game.state != Game.SETUP:
		_on_view_change()
	elif event.physical_keycode == KEY_T and game.state == Game.ATTRACT:
		_on_table_change(1)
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
	if args.has("movers"):            # --movers: also find which parts move (tools/find_movers.py)
		view._watch_setup()
	var forced := false
	var quits := 0
	for i in range(steps):
		game.tick(1.0 / 60.0)
		if args.has("quit_every") and i > 0 and i % int(args["quit_every"]) == 0 and game.state == Game.PLAY:
			game.quit_game()          # test: abandon the game mid-play
			quits += 1
			forced = false
		if args.has("ok") and game.rules:      # jump every game into a given state, to test it
			if game.state == Game.PLAY and not forced and phys.balls.size() > 0 and game.state_time > 3.0:
				forced = true
				game.rules.debug(String(args["ok"]))
			elif game.state == Game.OVER:
				forced = false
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
	print("SIM table %d, %ds in %dms (%.1fx realtime)" % [table_index, int(seconds), ms, seconds * 1000.0 / maxf(ms, 1)])
	print("games=%d best=%d avg=%d max_balls=%d" % [games, best, total / maxi(games, 1), max_balls])
	if args.has("movers"):
		print("MOVERS %s %s" % [table_id_of(table_index), ",".join(PackedStringArray(view.found))])
	var keys := game.stats.keys()
	keys.sort()
	for k in keys:
		print("  %-22s %d" % [k, game.stats[k]])
	get_tree().quit()


func _shot_map() -> void:
	## Developer check: feed balls to each flipper, flip at different moments
	## and count what the shots reach.
	phys.mov_p.clear()
	phys.mov_r.clear()
	for side in range(phys.flippers.size()):
		var f: PinPhysics.Flipper = phys.flippers[side]
		var off := 3.5 if side < 2 else -0.4          # upper flippers are fed from just inside their guide
		var hist := {}
		for variant in range(24):
			for step in range(3, 30):
				var trigger := step * 0.1
				for b in phys.balls.duplicate():
					phys.remove_ball(b)
				phys.events.clear()
				f.pressed = false
				f.angle = f.rest
				var ball := phys.add_ball(Vector2(f.pivot.x - f.sgn * off, f.pivot.y - 6.2 + variant * 0.07))
				var fired := false
				var first := ""
				for i in range(60 * 4):
					var along := (ball.pos.x - f.pivot.x) * f.sgn
					if not fired and along >= trigger and ball.pos.y > f.pivot.y - 2.2:
						fired = true
						f.pressed = true
					phys.step(1.0 / 60.0)
					for ev in phys.events:
						if not fired or first != "":
							continue
						var id := String(ev[1])
						if ev[0] in ["ramp_enter", "target", "bumper", "drain", "mover"]:
							first = "%s %s" % [ev[0], id]
						elif ev[0] == "sensor" and (id.begins_with("orbit") or id == "scoop" or id.begins_with("lane")
								or id == "spinner" or id == "noclip" or id in ["oilhole", "tornado", "whale", "bag", "elevator"]):
							first = "sensor " + id
					phys.events.clear()
					if first != "" or not phys.balls.has(ball):
						break
				if first == "":
					first = "(nothing)"
				hist[first] = int(hist.get(first, 0)) + 1
		print("--- %s flipper" % (["left", "right"][side] if side < 2 else "upper"))
		var keys := hist.keys()
		keys.sort()
		for k in keys:
			print("  %-24s %d" % [k, hist[k]])
	get_tree().quit()


func _tris(node: Node) -> int:
	var n := 0
	if node is MeshInstance3D and node.mesh and node.visible:
		for si in range(node.mesh.get_surface_count()):
			var arr: Array = node.mesh.surface_get_arrays(si)
			if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_INDEX].size() > 0:
				n += arr[Mesh.ARRAY_INDEX].size() / 3
			elif arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
				n += arr[Mesh.ARRAY_VERTEX].size() / 3
	elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
		var one := 0
		for si in range(node.multimesh.mesh.get_surface_count()):
			var arr: Array = node.multimesh.mesh.surface_get_arrays(si)
			if arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_INDEX].size() > 0:
				one += arr[Mesh.ARRAY_INDEX].size() / 3
			else:
				one += arr[Mesh.ARRAY_VERTEX].size() / 3
		n += one * node.multimesh.instance_count
	for c in node.get_children():
		n += _tris(c)
	return n


func _tally() -> void:
	## --tris: where the scene's triangles are (full detail, before any automatic simplification)
	var rows := []
	for c in view.get_children():
		var n := _tris(c)
		if n > 0:
			rows.append([n, "%s (%s)" % [c.name, c.get_class()]])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var total := 0
	for r in rows:
		total += r[0]
	print("triangles: total ", total)
	_big(view)
	for r in rows.slice(0, 25):
		print("  %6d  %s" % r)


func _big(node: Node) -> void:
	var n := 0
	var kind := ""
	if node is MeshInstance3D and node.mesh:
		kind = node.mesh.get_class()
		n = _tris(node) - _kids(node)
	elif node is MultiMeshInstance3D and node.multimesh:
		kind = "%s x%d" % [node.multimesh.mesh.get_class(), node.multimesh.instance_count]
		n = _tris(node) - _kids(node)
	if n >= 300:
		print("  big %6d  %s  under %s" % [n, kind, node.get_parent().name])
	for c in node.get_children():
		_big(c)


func _kids(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		n += _tris(c)
	return n


# ------------------------------------------------------------------ --bench
## Runs the same scene several ways for a few seconds each and prints one table, to show
## which part of drawing a frame the time goes to. Quits when done.
const BENCH := [
	["as normal", {}],
	["frame sync off", {"vsync": false}],
	["half-size 3D picture", {"vsync": false, "scale": 0.5}],
	["score display hidden", {"vsync": false, "hud": false}],
	["see-through 3D parts hidden", {"vsync": false, "alpha": false}],
	["playfield only", {"vsync": false, "only_pf": true}],
	["all 3D hidden", {"vsync": false, "view": false}],
	["everything hidden", {"vsync": false, "view": false, "hud": false}],
]
var bench_i := -1
var bench_t := 0.0
var bench_n := 0
var bench_worst := 0.0
var bench_rows: Array = []
var bench_hidden: Array = []


func _bench_alpha(node: Node, out: Array) -> void:
	if node is GeometryInstance3D and node.visible:
		var m: Material = null
		if node is MeshInstance3D and node.mesh and node.mesh.get_surface_count() > 0:
			m = node.get_active_material(0)
		elif node is MultiMeshInstance3D:
			m = node.material_override
		if m is BaseMaterial3D and (m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX):
			out.append(node)
	for c in node.get_children():
		_bench_alpha(c, out)


func _bench_apply(opt: Dictionary) -> void:
	for n in bench_hidden:
		if is_instance_valid(n):
			n.visible = true
	bench_hidden = []
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if opt.get("vsync", true) else DisplayServer.VSYNC_DISABLED)
	sharp = float(opt.get("scale", 1.0))
	_layout()
	hud.visible = opt.get("hud", true)
	view.visible = opt.get("view", true)
	if not opt.get("alpha", true):
		_bench_alpha(view, bench_hidden)
	if opt.get("only_pf", false):
		for c in view.get_children():
			if c is Node3D and c.visible and not (c is Camera3D or c is Light3D) and not (c is MeshInstance3D and c.get_active_material(0) == view.pf_mat):
				bench_hidden.append(c)
	for n in bench_hidden:
		n.visible = false


func _bench(delta: float) -> void:
	if switching or not is_instance_valid(view):
		return
	bench_t += delta
	if bench_i < 0:
		if bench_t < 6.0:
			return
		aa = 0
		_set_aa()
		print("bench: screen %s, refresh rate reported %s Hz, window %s" % [
			DisplayServer.screen_get_size(), DisplayServer.screen_get_refresh_rate(), get_viewport_rect().size])
		bench_i = 0
		bench_t = 0.0
		_bench_apply(BENCH[0][1])
		return
	if bench_t < 1.5:          # let the change settle
		bench_n = 0
		bench_worst = 0.0
		return
	bench_n += 1
	bench_worst = maxf(bench_worst, delta)
	if bench_t < 6.5:
		return
	var fps := bench_n / (bench_t - 1.5)
	bench_rows.append("  %-30s %5.1f fps   %5.1f ms a frame   (worst %5.1f ms, %d triangles, %d draw calls)" % [
		BENCH[bench_i][0], fps, 1000.0 / fps, bench_worst * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	print(bench_rows[-1])
	bench_i += 1
	bench_t = 0.0
	if bench_i >= BENCH.size():
		print("bench: done")
		get_tree().quit()
		return
	_bench_apply(BENCH[bench_i][1])


# ------------------------------------------------------------------ --parts
## Hides each part of the 3D scene in turn for two seconds and reports how much faster a frame
## gets without it, most expensive first. Quits when done.
var parts_list: Array = []
var parts_i := -2
var parts_t := 0.0
var parts_n := 0
var parts_base := 0.0
var parts_rows: Array = []


func _describe(node: Node) -> String:
	var bits: Array = [node.get_class()]
	var gi: Node = node
	if not (node is GeometryInstance3D):
		var found := node.find_children("*", "GeometryInstance3D", true, false)
		bits.append("%d parts inside" % found.size())
		if node.scene_file_path != "":
			bits.append(node.scene_file_path.get_file())
		gi = found[0] if found.size() > 0 else null
	bits.append("%d tris" % _tris(node))
	if gi is MeshInstance3D and gi.mesh and gi.mesh.get_surface_count() > 0:
		bits.append(gi.mesh.get_class())
		var m = gi.get_active_material(0)
		if m is BaseMaterial3D:
			bits.append("%s%s%s metal %.1f rough %.1f%s" % [
				"unshaded" if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else "lit",
				" see-through" if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else "",
				" additive" if m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD else "",
				m.metallic, m.roughness,
				" tex " + m.albedo_texture.resource_path.get_file() if m.albedo_texture else ""])
		var bb: AABB = gi.global_transform * gi.get_aabb()
		bits.append("size %.0fx%.0fx%.0f at %.0f,%.0f,%.0f" % [bb.size.x, bb.size.y, bb.size.z, bb.get_center().x, bb.get_center().y, bb.get_center().z])
	elif gi is MultiMeshInstance3D and gi.multimesh:
		bits.append("%s x%d" % [gi.multimesh.mesh.get_class(), gi.multimesh.instance_count])
	return ", ".join(bits)


func _parts(delta: float) -> void:
	if switching or not is_instance_valid(view):
		return
	parts_t += delta
	if parts_i == -2:
		if parts_t < 6.0:
			return
		aa = 0
		_set_aa()
		sharp = 1.0
		_layout()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		for c in view.get_children():
			if c is Node3D and c.visible and not (c is Camera3D or c is Light3D or c is WorldEnvironment):
				if c is GeometryInstance3D or c.find_children("*", "GeometryInstance3D", true, false).size() > 0:
					parts_list.append(c)
		print("parts: timing %d parts, about %d seconds" % [parts_list.size(), parts_list.size() * 2 + 5])
		parts_i = -1
		parts_t = 0.0
		parts_n = 0
		return
	if parts_t < 0.4:
		parts_n = 0
		return
	parts_n += 1
	var span := 4.0 if parts_i == -1 else 2.0
	if parts_t < span:
		return
	var ms := 1000.0 * (parts_t - 0.4) / parts_n
	if parts_i == -1:
		parts_base = ms
		print("parts: everything shown: %.1f ms a frame" % ms)
	else:
		var node: Node3D = parts_list[parts_i]
		parts_rows.append([parts_base - ms, _describe(node)])
		node.visible = true
	parts_i += 1
	parts_t = 0.0
	if parts_i >= parts_list.size():
		parts_rows.sort_custom(func(a, b): return a[0] > b[0])
		for r in parts_rows.slice(0, 14):
			print("  saves %5.1f ms  %s" % r)
		var rest := 0.0
		for r in parts_rows.slice(14):
			rest += r[0]
		print("  the other %d parts together: %.1f ms" % [maxi(0, parts_rows.size() - 14), rest])
		print("parts: done")
		get_tree().quit()
		return
	parts_list[parts_i].visible = false


# ------------------------------------------------------------------ --inputtest=tap|guide|entry
var it_f := 0


var worst := 0.0
var worst_at := 0
var picker_map := {}


func _input_test() -> void:
	## Presses the buttons on a script and prints what the game did, to check the title-screen
	## controls, the guide and the initials screen without a cabinet.
	it_f += 1
	worst = maxf(worst, (Time.get_ticks_usec() - worst_at) / 1000.0)       # longest frame since the last line
	worst_at = Time.get_ticks_usec()
	var mode := String(args["inputtest"])
	var plan := {}
	if mode == "tap":
		plan = {10: ["+start"], 20: ["-start"], 40: ["?"]}
	elif mode == "guide":
		plan = {10: ["+start"], 150: ["?"], 200: ["?"], 220: ["-start"], 230: ["+flip_r"], 235: ["-flip_r", "?"],
				250: ["+start"], 252: ["?"], 260: ["-start"], 280: ["?"]}
	elif mode == "entry":
		plan = {10: ["entry"], 15: ["?"], 20: ["+flip_r"], 22: ["-flip_r"], 25: ["?"], 30: ["+flip_r"], 32: ["-flip_r"], 35: ["?"], 40: ["+start"], 42: ["-start"],
				50: ["+flip_l"], 52: ["-flip_l"], 60: ["+start"], 62: ["-start"], 70: ["+launch"], 72: ["-launch"], 90: ["?"]}
	elif mode == "over":
		plan = {10: ["+start"], 14: ["-start"], 40: ["over"], 215: ["?"], 500: ["?", "+start"], 504: ["-start"], 510: ["+start"],
				514: ["-start"], 520: ["+start"], 524: ["-start"], 560: ["?"]}
	elif mode == "menu":
		# flips; the guide; button setup and out again; start; quit; flip away; start another
		plan = {20: ["p", "+flip_r"], 23: ["-flip_r", "p"], 26: ["+flip_r"], 29: ["-flip_r", "p"], 32: ["+flip_l"], 35: ["-flip_l", "p"],
				60: ["+start"], 260: ["p"], 262: ["-start"], 270: ["+flip_r"], 272: ["-flip_r", "p"], 280: ["+start"], 282: ["-start", "p"],
				290: ["setup"], 295: ["p"], 296: ["skip"], 300: ["p"],
				310: ["+start"], 313: ["-start"], 316: ["p"], 700: ["p", "quit"], 720: ["+flip_r"], 723: ["-flip_r"], 726: ["p"],
				730: ["+flip_l"], 733: ["-flip_l"], 736: ["p", "+start"], 739: ["-start"], 745: ["p", "quit"],
				760: ["+flip_r"], 763: ["-flip_r"], 770: ["+start"], 773: ["-start"], 776: ["p", "+flip_r"], 779: ["-flip_r"], 790: ["p"],
				800: ["+start"], 803: ["-start"], 1200: ["p"]}
	elif mode == "worlds":
		# from the menu into a table, then through its special modes: nothing should be read from
		# the card, and no shader built, once the ball is in play
		plan = {10: ["+start"], 13: ["-start"], 460: ["cost", "ok w1"], 580: ["cost", "ok w5"], 700: ["cost", "ok w8"], 820: ["cost", "ok flare"], 940: ["cost", "ok wizard"], 1100: ["cost"]}
	for step in plan.get(it_f, []):
		var a := String(step)
		if a == "?":
			print("inputtest f=%d state=%d guide=%s page=%d board=%s games=%s letters=%s" % [it_f, game.state, hud.guide.visible,
					hud.guide.page, str(game.board), str(game.career), str(game.entry_letters)])
		elif a == "p":
			print("menu f=%d showing=%s table=%d menu=%d built=%d game=%s frame=%.0f ms" % [it_f, picker.active, picker.index, picker.state, picker.built,
					str(game.state) if game else "none", worst])
			worst = 0.0
			if game and game.voice.stream:
				print("  voice: %s playing=%s" % [game.voice.stream.resource_path.get_file(), game.voice.playing])
		elif a.begins_with("ok "):
			game.bot = true
			game.rules.debug(a.substr(3))
		elif a == "cost":
			var missing := []
			for path in picker.files_for(picker.index):
				if not ResourceLoader.has_cached(path):
					missing.append(path)
			print("worlds table=%d/%d kept=%d f=%d game=%s redraws=%d not in memory=%s shaders=%d" % [table_index, picker.index, picker.table_files.size(), it_f, str(game.state) if game else "none", view.bake_serial if view else 0, str(missing), _count_files("user://shader_cache")])
		elif a == "setup":
			picker.begin_setup()
		elif a == "skip":
			picker.save.setup_map = picker_map.duplicate()
			picker.step = 99
			picker._prompt()
		elif a == "quit":
			game.quit_game()
		elif a == "over":
			game.score = 777000
			game.ball_num = 3
			game.ball_clock = 75.0
			game._end_ball()
		elif a == "entry":
			game.board = [["OLD", 500]]
			game.entry_queue = [{"player": 0, "score": 900}, {"player": 0, "score": 100}]
			game._next_entry()
		elif a.begins_with("+"):
			Input.action_press(a.substr(1))
		else:
			Input.action_release(a.substr(1))
	if it_f > (1200 if mode == "menu" or mode == "worlds" else 600):
		get_tree().quit()


func table_id_of(i: int) -> String:
	return String(picker.info[i].get("id", "saucer"))


func _count_files(dir: String) -> int:
	var n := DirAccess.get_files_at(dir).size()
	for d in DirAccess.get_directories_at(dir):
		n += _count_files(dir + "/" + d)
	return n


func _memory() -> String:
	## Megabytes of memory still free, and how much has spilled onto the memory card.
	var kb := {}
	var f := FileAccess.open("/proc/meminfo", FileAccess.READ)
	if f == null:
		return ""
	while true:
		var line := f.get_line()
		if line == "":
			break
		var parts := line.split(":")
		kb[parts[0]] = int(parts[1].replace("kB", "").strip_edges())
	return "FREE %d   SWAP %d" % [int(kb.get("MemAvailable", 0)) / 1024, (int(kb.get("SwapTotal", 0)) - int(kb.get("SwapFree", 0))) / 1024]
