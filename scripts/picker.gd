class_name Picker
extends Node
## Changing tables on the title screen. The next table's title card goes up at once, and while it
## is showing, that table's pictures, models and sounds are read in on background threads. Only
## the last step, putting the pieces together, is done on the main thread. Flipping on past a
## table before it is ready drops it and moves to the next one.

signal settled(index: int, start: bool)      # this table's files are in: build it (or, if it is the one still built, show it)

const SETTLE := 0.3           # seconds without a flip before a table starts loading
const AT_ONCE := 3            # files being read at the same time: leaves the Pi a core for the screen

var tables: Array = []
var vp: SubViewport
var active := false
var index := 0
var built := -1               # the table that is still built underneath, or -1
var card: Hud
var start := false            # Start was pressed while loading: begin as soon as the table is ready
var high := 0                 # best score on the table whose card is up
var info := {}                # index -> table.json contents
var covers := {}              # index -> title picture, all kept so any card can go up at once
var cover_queue: Array = []
var queue: Array = []
var flying := {}              # path -> index of the table that wanted it
var kept := {}                # files for the coming table, held until it is built
var total := 0
var quiet := 0.0
var listed := false
var down := {}
var both := false
var card_ms := 0.0            # how long the last card took to put up


func setup(list: Array, view: SubViewport) -> void:
	tables = list
	vp = view


func table(i: int) -> Dictionary:
	if not info.has(i):
		info[i] = JSON.parse_string(FileAccess.get_file_as_string(tables[i]))
	return info[i]


func cover_path(i: int) -> String:
	return String(table(i).get("theme", {}).get("backglass", "res://assets/art/backglass.jpg"))


func read_covers() -> void:
	## Reads every table's title picture in the background, once the first table is up.
	for i in range(tables.size()):
		cover_queue.append(i)


func go(to: int) -> void:
	var t0 := Time.get_ticks_usec()
	index = posmod(to, tables.size())
	if not active:
		active = true
		both = false
		for a in ["flip_l", "flip_r", "start"]:
			down[a] = Input.is_action_pressed(a)
	quiet = 0.0
	start = false
	listed = false
	queue.clear()
	kept.clear()
	total = 0
	var old := card
	card = Hud.new()
	card.layer = 10
	vp.add_child(card)
	card.build(table(index), true)
	card.set_picker(index, tables.size())
	var board := saved_board(index)
	high = int(board[0][1]) if not board.is_empty() else 0
	card.show_attract(true, board, -1)
	_label()
	if old:
		old.queue_free()
	card_ms = (Time.get_ticks_usec() - t0) / 1000.0


func saved_board(i: int) -> Array:
	var id := String(table(i).get("id", "saucer"))
	var cf := ConfigFile.new()
	if cf.load(Game.SAVE_PATH) != OK:
		return []
	var b = cf.get_value("board", id, [])
	if b is Array and not b.is_empty():
		return b
	var hi := int(cf.get_value("scores", "high_" + id, cf.get_value("scores", "high", 0) if id == "saucer" else 0))
	return [["---", hi]] if hi > 0 else []


func done() -> void:
	## The table is up. Take the card away and let go of the files; the table holds them now.
	active = false
	built = index
	kept.clear()
	if card:
		card.queue_free()
		card = null


func tick(delta: float) -> void:
	_collect()
	if not active:
		while flying.size() < 1 and not cover_queue.is_empty():
			var i: int = cover_queue.pop_front()
			_request(cover_path(i), -1)
		return
	_buttons()
	card.clock += delta
	card.press_lbl.visible = fmod(card.clock, 0.8) < 0.6 or start
	quiet += delta
	if quiet < SETTLE:
		return
	if index == built:
		settled.emit(index, start)
		return
	if not listed:
		listed = true
		queue = files_for(index)
		total = queue.size()
	while flying.size() < AT_ONCE and not queue.is_empty():
		_request(queue.pop_front(), index)
	_label()
	if queue.is_empty() and not flying.values().has(index):
		settled.emit(index, start)


func _buttons() -> void:
	## Flippers act on release, as they do on a table that has loaded.
	var l := Input.is_action_pressed("flip_l")
	var r := Input.is_action_pressed("flip_r")
	var s := Input.is_action_pressed("start")
	var was_l: bool = down["flip_l"]
	var was_r: bool = down["flip_r"]
	var was_s: bool = down["start"]
	down = {"flip_l": l, "flip_r": r, "start": s}
	if l and r:
		both = true
	var step := 0
	if not both:
		if was_l and not l:
			step = -1
		elif was_r and not r:
			step = 1
	if not l and not r:
		both = false
	if step != 0:
		go(index + step)
	elif s and not was_s:
		start = true
		_label()


func _label() -> void:
	var pct := 0
	if total > 0:
		pct = int(100.0 * kept.size() / total)
	card.press_lbl.text = ("STARTING %d%%" if start else "LOADING %d%%") % pct


func _request(path: String, who: int) -> void:
	if flying.has(path):
		flying[path] = who          # asked for by a table we flipped past; this one wants it too
	elif ResourceLoader.load_threaded_request(path) == OK:
		flying[path] = who
	elif who >= 0:
		total -= 1


func _collect() -> void:
	for path in flying.keys():
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var who: int = flying[path]
		flying.erase(path)
		var res: Resource = null
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			res = ResourceLoader.load_threaded_get(path)
		if who == -1:
			covers[path] = res
		elif active and who == index:
			kept[path] = res


func files_for(i: int) -> Array:
	## Everything a table uses: the files its table.json names, and what is in its own folder.
	var out := {}
	_named(table(i), out)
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
