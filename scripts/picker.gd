class_name Picker
extends Node
## The main menu. It runs without any table: every title screen is made once at power-on, and
## flipping through them only shows a different one. A table's files are read, on background
## threads, after Start is pressed. The rules guide, button setup and shutting down all work here.

signal picked(index: int)     # Start was pressed: this table is about to be loaded
signal ready_to_play(index: int)

enum { IDLE, LOADING, GUIDE, SETUP, ARRIVING }

const AT_ONCE := 3            # files being read at the same time: leaves the Pi a core for the screen
const MUSIC_WAIT := 0.6       # seconds on one title before its music comes in

var tables: Array = []
var vp: SubViewport
var active := false
var state := IDLE
var index := 0
var high := 0                 # best score on the table that is showing
var built := -1               # the table still in memory from the last game, or -1
var info: Array = []          # each table.json
var cards: Array = []         # each title screen
var extra: Hud                # the guide, button setup and messages, shared by all of them
var save: Game                # never put in the scene: used only for its saved scores and buttons
var snd := {}
var music: AudioStreamPlayer
var music_path := ""          # being read in the background
var quiet := 0.0

var queue: Array = []
var flying := {}              # path -> true while it is being read
var kept := {}                # the coming table's files, held until it is built
var table_files := {}         # every file of the table that is built
var total := 0

var down := {}
var both := false
var armed := false
var hold := 0.0
var any_down := 0
var any_hold := 0.0
var off_hold := 0.0
var idle := 0.0
var step := 0
var asked := 0                # when Start was pressed
var timing := ""
var cool := 0.0
var clock := 0.0


func setup(list: Array, view: SubViewport) -> void:
	tables = list
	vp = view
	for path in tables:
		info.append(JSON.parse_string(FileAccess.get_file_as_string(path)))
	music = AudioStreamPlayer.new()
	music.volume_db = -22.0
	add_child(music)
	for n in ["flipper", "lane", "target"]:
		snd[n] = AudioStreamPlayer.new()
		snd[n].stream = load("res://assets/sfx/%s.wav" % n)
		snd[n].volume_db = -4.0
		add_child(snd[n])
	save = Game.new()


func _exit_tree() -> void:
	if save:
		save.free()


func prepare() -> void:
	## Makes every title screen and draws each one once, behind the loading picture, so that its
	## picture and lettering are already on the graphics chip the first time it is flipped to.
	for i in range(tables.size()):
		var c := Hud.new()
		c.layer = 10
		vp.add_child(c)
		c.build(info[i], true)
		c.set_picker(i, tables.size())
		c.show_attract(true, _load(i), -1)
		cards.append(c)
		await get_tree().process_frame
		await get_tree().process_frame
		c.visible = false
	# messages shrink to fit, so they use many sizes of the same letters: make them all now
	var f: FontFile = load("res://assets/fonts/PressStart2P.ttf")
	for size in range(9, 21):
		f.render_range(0, Vector2i(size, 0), 32, 90)
	extra = Hud.new()
	extra.layer = 11
	vp.add_child(extra)
	extra.build(info[0])
	extra.show_attract(false)
	extra.compact = true          # its score panel only shows when there is a message


func _load(i: int) -> Array:
	## Reads one table's scores and stats, and the button map, from the save file.
	save.table_id = String(info[i].get("id", "saucer"))
	save.high_score = 0
	save.board = []
	save.career = {}
	save._load_save()
	return save.board


func enter(i: int) -> void:
	active = true
	state = IDLE
	both = false
	armed = false
	any_down = 0
	any_hold = 0.0
	for a in ["flip_l", "flip_r", "start", "launch"]:
		down[a] = Input.is_action_pressed(a)
	extra.visible = true
	extra.msg_time = 0.0
	go(i)


func leave() -> void:
	## A table takes over the screen. Its files stay in memory for as long as it does, because
	## some of them (other planets, other music) are only wanted later, in the middle of play.
	active = false
	state = IDLE
	if not kept.is_empty():
		table_files = kept
		kept = {}
	queue.clear()
	extra.visible = false
	cards[index].visible = false
	music.stop()
	music.stream = null


func go(to: int) -> void:
	cards[index].visible = false
	index = posmod(to, tables.size())
	var c: Hud = cards[index]
	c.show_attract(true, _load(index), -1)
	c.press_lbl.text = "PRESS START"
	c.visible = true
	high = save.high_score
	state = IDLE
	quiet = 0.0
	queue.clear()
	kept.clear()
	music.stop()


func tick(delta: float) -> void:
	_collect()
	if not active:
		return
	clock += delta
	extra.tick(delta)
	extra.score_lbl.visible = false
	extra.info_lbl.visible = false
	var hit := {}
	var up := {}
	for a in down.keys():
		var now := Input.is_action_pressed(a)
		hit[a] = now and not down[a]
		up[a] = down[a] and not now
		down[a] = now
	match state:
		IDLE:
			_idle(delta, hit, up)
		LOADING:
			_loading()
			_flip(up)             # changed your mind: flipping stops the load
		GUIDE:
			_guide(delta, hit)
		SETUP:
			cool = maxf(0.0, cool - delta)
			idle += delta
			if idle > 10.0:
				take({})


func _flip(up: Dictionary) -> bool:
	## Flippers act on release, and not at all if both were down together (that shuts down).
	if down["flip_l"] and down["flip_r"]:
		both = true
	var way := 0
	if not both and up["flip_l"]:
		way = -1
	elif not both and up["flip_r"]:
		way = 1
	if not down["flip_l"] and not down["flip_r"]:
		both = false
	if way != 0:
		go(index + way)
	return way != 0


func _idle(delta: float, hit: Dictionary, up: Dictionary) -> void:
	var c: Hud = cards[index]
	if hit["flip_l"] or hit["flip_r"]:
		snd["flipper"].play()
	if _flip(up):
		return
	c.press_lbl.visible = fmod(clock, 1.0) < 0.62 or armed
	quiet += delta
	if quiet > MUSIC_WAIT and not music.playing and music_path == "":
		music_path = String(info[index].get("theme", {}).get("music", "res://assets/music/theme.mp3"))
		if ResourceLoader.load_threaded_request(music_path) != OK:
			music_path = ""
			quiet = -1.0e9
	# both flippers for three seconds: shut the machine down
	if down["flip_l"] and down["flip_r"]:
		off_hold += delta
		if off_hold >= Game.OFF_SECS:
			off_hold = -1000.0
			if Game.system_off(get_tree()):
				extra.message("SHUTTING DOWN", "WAIT FOR THE SCREEN TO GO DARK", 30.0)
			else:
				extra.message("SHUT DOWN", "ONLY WORKS ON THE CABINET", 2.0)
		elif off_hold > 0.5:
			extra.message("HOLD TO SHUT DOWN", "%d" % int(ceil(Game.OFF_SECS - off_hold)), 0.3)
		return
	off_hold = 0.0
	# any button but Start for three seconds: button setup
	if any_down > 0 and not down["start"]:
		any_hold += delta
		if any_hold > 3.0:
			begin_setup()
			return
	else:
		any_hold = 0.0
	# Start: tap to play (on release), hold by itself for three seconds for the rules
	var others: bool = down["flip_l"] or down["flip_r"] or down["launch"]
	if hit["start"]:
		armed = not others
		hold = 0.0
	if not armed:
		return
	if others:
		armed = false
		c.press_lbl.text = "PRESS START"
	elif down["start"]:
		hold += delta
		if hold >= Game.GUIDE_SECS:
			open_guide()
		elif hold > 0.6:
			c.press_lbl.text = "RULES IN %d" % int(ceil(Game.GUIDE_SECS - hold))
	else:
		play()


# ---- loading the chosen table
func note(text: String) -> void:
	## Small print at the foot of every title screen: how long things took, in seconds.
	timing = text
	for c in cards:
		c.ver.text = "BUILD %s   %s" % [Hud.BUILD, text]


func play() -> void:
	asked = Time.get_ticks_msec()
	armed = false
	state = LOADING
	snd["target"].play()
	picked.emit(index)
	queue = [] if index == built else files_for(index)
	total = maxi(1, queue.size())
	_loading()


func _loading() -> void:
	while flying.size() < AT_ONCE and not queue.is_empty():
		var path: String = queue.pop_front()
		if flying.has(path) or ResourceLoader.load_threaded_request(path) == OK:
			flying[path] = true
	var c: Hud = cards[index]
	c.press_lbl.visible = true
	c.press_lbl.text = "LOADING %d%%" % mini(99, int(100.0 * kept.size() / total))
	if queue.is_empty() and flying.is_empty():
		state = ARRIVING          # the table is being put together; nothing to press until it is up
		c.press_lbl.text = "GET READY"
		ready_to_play.emit(index)


func _collect() -> void:
	if music_path != "":
		var ms := ResourceLoader.load_threaded_get_status(music_path)
		if ms != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var got = ResourceLoader.load_threaded_get(music_path) if ms == ResourceLoader.THREAD_LOAD_LOADED else null
			var wanted := String(info[index].get("theme", {}).get("music", "res://assets/music/theme.mp3"))
			if got is AudioStreamMP3 and active and state != LOADING and music_path == wanted:
				got.loop = true
				music.stream = got
				music.play()
			elif got == null:
				quiet = -1.0e9        # no music for this one; do not keep asking
			music_path = ""
	for path in flying.keys():
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		flying.erase(path)
		var res: Resource = null
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			res = ResourceLoader.load_threaded_get(path)
		if active and state == LOADING:
			kept[path] = res


func files_for(i: int) -> Array:
	## Everything a table uses: the files its table.json names, and what is in its own folder.
	var out := {}
	_named(info[i], out)
	var dir := String(tables[i]).get_base_dir() + "/"
	if dir.begins_with("res://assets/tables/"):
		_folder(dir, out)
	else:
		_folder("res://assets/art/", out)
		_folder("res://assets/models/", out)
	return out.keys()


func _named(v, out: Dictionary) -> void:
	if v is String:
		if v.begins_with("res://") and v.get_extension() != "" and ResourceLoader.exists(v):
			out[v] = true
	elif v is Array:
		for x in v:
			_named(x, out)
	elif v is Dictionary:
		for k in v:
			_named(v[k], out)


func _folder(dir: String, out: Dictionary) -> void:
	for n in ResourceLoader.list_directory(dir):
		if n.ends_with("/"):
			if n != "raw/":
				_folder(dir + n, out)
		elif n.get_extension() != "json":
			out[dir + n] = true


# ---- rules guide
func open_guide() -> void:
	armed = false
	state = GUIDE
	idle = 0.0
	snd["target"].play()
	extra.guide.table_name = " ".join(PackedStringArray(info[index].get("title", ["SAUCER", "PANIC!"])))
	extra.guide.open(save.table_id, int(info[index].get("features", {}).get("players", 1)), save.board, save.career)


func _guide(delta: float, hit: Dictionary) -> void:
	idle += delta
	if hit["flip_l"] or hit["flip_r"]:
		extra.guide.turn(-1 if hit["flip_l"] else 1)
		snd["lane"].play()
		idle = 0.0
	elif hit["start"] or idle > 120.0:
		_back()


func _back() -> void:
	extra.guide.visible = false
	extra.show_setup(false)
	state = IDLE
	armed = false
	any_hold = 0.0
	both = true                   # a flipper still held from the last screen does not change the table
	cards[index].press_lbl.text = "PRESS START"


# ---- button setup
func begin_setup() -> void:
	state = SETUP
	step = 0
	cool = 0.8
	any_hold = 0.0
	save.setup_map = {}
	_prompt()


func _prompt() -> void:
	idle = 0.0
	if step >= Game.SETUP_STEPS.size():
		save._apply_map()
		save._save()
		any_down = 0
		_back()
		return
	extra.show_setup(true, Game.setup_text(step))


func take(d: Dictionary) -> void:
	if not d.is_empty():
		for k in save.setup_map:
			if save.setup_map[k] == d:
				return            # already used for another action
		save.setup_map[Game.SETUP_STEPS[step][0]] = d
		snd["target"].play()
	step += 1
	cool = 0.45
	_prompt()


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventJoypadButton:
		any_down = maxi(0, any_down + (1 if event.pressed else -1))
	if state == IDLE and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M:
			begin_setup()
		elif event.physical_keycode == KEY_G:
			open_guide()
		return
	if state != SETUP or cool > 0.0:
		return
	if event is InputEventJoypadButton and event.pressed:
		take({"type": "btn", "index": event.button_index})
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.7:
		take({"type": "axis", "index": event.axis, "sign": signf(event.axis_value)})
	elif event is InputEventKey and event.pressed and not event.echo:
		take({} if event.physical_keycode == KEY_ESCAPE else {"type": "key", "index": event.physical_keycode})
