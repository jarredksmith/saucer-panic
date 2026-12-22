class_name Hud
extends CanvasLayer
## Dot-matrix style score display, the attract screen and the button setup screen.

const W := 600
const H := 1024
const DMD_H := 96
const BUILD := "DEC 22 D"      # shown small on the title screen, to tell which version is running
const AMBER := Color(1.0, 0.58, 0.08)

var dmd_font: Font
var title_font: Font
var score_lbl: Label
var ver: Label
var info_lbl: Label
var msg_lbl: Label
var msg_sub: Label
var msg_time := 0.0
var attract: Control
var press_lbl: Label
var hi_lbl: Label
var last_lbl: Label
var setup: Control
var setup_lbl: Label
var clock := 0.0
var pick_lbl: Label
var panel: ColorRect
var edge: ColorRect
var compact := false    # the backbox display is showing the score: keep the top of the screen clear
var guide: Guide
var entry: Control
var entry_who: Label
var entry_place: Label
var entry_score: Label
var entry_chars: Array[Label] = []
var entry_mark: ColorRect
var board_lbls: Array[Label] = []


func _label(parent: Node, font: Font, size: int, col: Color, rect: Rect2, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	parent.add_child(l)
	return l


func build(table: Dictionary = {}, card := false) -> void:
	## With card on, only the title screen is made, for flipping through the tables.
	var th: Dictionary = table.get("theme", {})
	var title: Array = table.get("title", ["SAUCER", "PANIC!"])
	var tcol := Color(1.0, 0.88, 0.2)
	var tout := Color(0.75, 0.08, 0.05)
	if th.has("title_color"):
		tcol = Color(th["title_color"][0], th["title_color"][1], th["title_color"][2])
	if th.has("title_outline"):
		tout = Color(th["title_outline"][0], th["title_outline"][1], th["title_outline"][2])
	dmd_font = load("res://assets/fonts/PressStart2P.ttf")
	title_font = load("res://assets/fonts/Bungee.ttf")

	panel = ColorRect.new()
	panel.color = Color(0.03, 0.015, 0.0)
	panel.position = Vector2.ZERO
	panel.size = Vector2(W, DMD_H)
	add_child(panel)
	score_lbl = _label(panel, dmd_font, 30, AMBER, Rect2(8, 8, W - 16, 44))
	info_lbl = _label(panel, dmd_font, 12, AMBER * Color(1, 1, 1, 0.85), Rect2(8, 60, W - 16, 24))
	msg_lbl = _label(panel, dmd_font, 20, AMBER, Rect2(8, 10, W - 16, 40))
	msg_sub = _label(panel, dmd_font, 14, AMBER, Rect2(8, 54, W - 16, 30))
	msg_lbl.visible = false
	msg_sub.visible = false
	var dots := TextureRect.new()
	dots.texture = load("res://assets/art/dots.png")
	dots.stretch_mode = TextureRect.STRETCH_TILE
	dots.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dots.position = Vector2.ZERO
	dots.size = Vector2(W, DMD_H)
	dots.modulate = Color(0, 0, 0, 0.55)
	panel.add_child(dots)
	edge = ColorRect.new()
	edge.color = Color(0.9, 0.7, 0.2)
	edge.position = Vector2(0, DMD_H)
	edge.size = Vector2(W, 3)
	add_child(edge)

	# attract screen
	attract = Control.new()
	attract.size = Vector2(W, H)
	add_child(attract)
	var bg := TextureRect.new()
	bg.texture = load(String(th.get("backglass", "res://assets/art/backglass.jpg")))
	bg.size = Vector2(W, H)
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	attract.add_child(bg)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.25)
	shade.size = Vector2(W, H)
	attract.add_child(shade)
	var ty := 110
	for word in title:
		var size := mini(96, int(540.0 / (maxi(String(word).length(), 1) * 0.74)))
		var t := _label(attract, title_font, size, tcol, Rect2(0, ty, W, 110))
		t.text = String(word)
		t.add_theme_color_override("font_outline_color", tout)
		t.add_theme_constant_override("outline_size", 22)
		t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		t.add_theme_constant_override("shadow_offset_x", 6)
		t.add_theme_constant_override("shadow_offset_y", 8)
		t.clip_text = false
		ty += 92
	var plate := ColorRect.new()
	plate.color = Color(0, 0, 0, 0.8)
	plate.position = Vector2(40, 640)
	plate.size = Vector2(W - 80, 356)
	attract.add_child(plate)
	press_lbl = _label(attract, dmd_font, 22, AMBER, Rect2(40, 678, W - 80, 44))
	press_lbl.text = "PRESS START"
	# the table's top five, right on the title screen
	hi_lbl = _label(attract, dmd_font, 12, Color(0.5, 1.0, 0.4), Rect2(40, 734, W - 80, 24))
	for i in range(5):
		var row := _label(attract, dmd_font, 14, AMBER if i == 0 else Color(0.92, 0.92, 0.92), Rect2(40, 762 + i * 27, W - 80, 26))
		board_lbls.append(row)
	last_lbl = _label(attract, dmd_font, 12, Color(0.9, 0.9, 0.9), Rect2(40, 904, W - 80, 26))
	var hint := _label(attract, dmd_font, 9, Color(0.75, 0.75, 0.75), Rect2(40, 940, W - 80, 40))
	hint.text = "HOLD START 3 SEC: RULES AND SCORES\nHOLD LAUNCH 3 SEC (OR M): BUTTON SETUP"
	ver = _label(attract, dmd_font, 7, Color(0.5, 0.5, 0.5), Rect2(40, 980, W - 80, 12))
	ver.text = "BUILD " + BUILD
	pick_lbl = _label(attract, dmd_font, 11, Color(1.0, 0.9, 0.5), Rect2(40, 648, W - 80, 28))

	if card:
		return

	# button setup screen
	setup = Control.new()
	setup.size = Vector2(W, H)
	setup.visible = false
	add_child(setup)
	var sb := ColorRect.new()
	sb.color = Color(0.02, 0.02, 0.08, 0.96)
	sb.size = Vector2(W, H)
	setup.add_child(sb)
	var st := _label(setup, title_font, 40, Color(1.0, 0.88, 0.2), Rect2(0, 220, W, 60))
	st.text = "BUTTON SETUP"
	setup_lbl = _label(setup, dmd_font, 16, Color.WHITE, Rect2(30, 330, W - 60, 360))
	setup_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	setup_lbl.clip_text = false


	# initials for the high score board
	entry = Control.new()
	entry.size = Vector2(W, H)
	entry.visible = false
	add_child(entry)
	var eb := ColorRect.new()
	eb.color = Color(0.02, 0.02, 0.08, 0.96)
	eb.size = Vector2(W, H)
	entry.add_child(eb)
	entry_who = _label(entry, title_font, 40, Color(1.0, 0.88, 0.2), Rect2(0, 200, W, 60))
	entry_place = _label(entry, dmd_font, 14, Color.WHITE, Rect2(20, 280, W - 40, 30))
	entry_score = _label(entry, dmd_font, 26, AMBER, Rect2(20, 330, W - 40, 44))
	for i in range(3):
		var l := _label(entry, dmd_font, 84, Color.WHITE, Rect2(105 + i * 130, 450, 130, 130))
		l.clip_text = false
		entry_chars.append(l)
	entry_mark = ColorRect.new()
	entry_mark.color = AMBER
	entry_mark.size = Vector2(96, 8)
	entry.add_child(entry_mark)
	var eh := _label(entry, dmd_font, 12, Color(0.8, 0.8, 0.8), Rect2(20, 680, W - 40, 60))
	eh.text = "FLIPPERS: CHANGE LETTER\n\nSTART: NEXT"

	guide = Guide.new()
	add_child(guide)
	guide.build(table)


func show_entry(on: bool, who := "", place := "", score := "", letters := "AAA", pos := 0) -> void:
	entry.visible = on
	if not on:
		return
	entry_who.text = who
	entry_place.text = place
	entry_score.text = score
	for i in range(3):
		entry_chars[i].text = letters.substr(i, 1)
		entry_chars[i].add_theme_color_override("font_color", AMBER if i == pos else Color.WHITE)
	entry_mark.position = Vector2(122 + pos * 130, 590)


static func commas(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


func set_score(score: int, info: String) -> void:
	score_lbl.text = commas(score)
	info_lbl.text = info


var msg_serial := 0     # counts messages, so the backbox display can tell when a new one arrives
var msg_last := ""


func message(top: String, bottom := "", secs := 2.0) -> void:
	msg_serial += 1
	msg_last = top
	msg_lbl.text = top
	msg_sub.text = bottom
	_fit(msg_lbl, 20)
	_fit(msg_sub, 14)
	msg_time = secs


func _fit(l: Label, size: int) -> void:
	## Long lines shrink to fit the panel instead of being cut off.
	var f: Font = l.get_theme_font("font")
	var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var room := l.size.x - 6.0
	var want := size if w <= room else maxi(9, int(floor(size * room / w)))
	if l.get_theme_font_size("font_size") != want:
		l.add_theme_font_size_override("font_size", want)


func set_picker(index: int, count: int) -> void:
	pick_lbl.text = "< FLIPPERS CHANGE TABLE  %d/%d >" % [index + 1, count] if count > 1 else ""


func show_attract(on: bool, board: Array = [], last: int = -1) -> void:
	attract.visible = on
	if on:
		hi_lbl.text = "HIGH SCORES" if not board.is_empty() else "NO SCORES YET"
		for i in range(board_lbls.size()):
			board_lbls[i].text = ("%d  %s  %s" % [i + 1, String(board[i][0]), commas(int(board[i][1])).lpad(13)]) if i < board.size() else ""
		last_lbl.text = ("LAST GAME " + commas(last)) if last >= 0 else ""


func show_setup(on: bool, text := "") -> void:
	setup.visible = on
	setup_lbl.text = text


func tick(delta: float) -> void:
	clock += delta
	if msg_time > 0.0:
		msg_time -= delta
	var showing := msg_time > 0.0
	msg_lbl.visible = showing
	msg_sub.visible = showing
	score_lbl.visible = not showing
	info_lbl.visible = not showing
	# with a backbox display the panel only drops in for messages
	panel.visible = showing or not compact
	edge.visible = panel.visible
	panel.modulate.a = 0.88 if compact else 1.0
	press_lbl.visible = fmod(clock, 1.0) < 0.62 or press_lbl.text != "PRESS START"
