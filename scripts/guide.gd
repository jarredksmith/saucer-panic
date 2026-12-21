class_name Guide
extends Control
## The rules guide, high scores and stats for one table. It opens when Start is held for three
## seconds on the title screen. Flippers turn the pages, Start closes it.
## The words come from assets/guide.json (written by tools/guide_text.py).

const W := 600
const H := 1024
const AMBER := Color(1.0, 0.75, 0.28)
const BODY_TOP := 196
const BODY_H := 748

var title_font: Font
var body_font: Font
var dmd_font: Font
var pages: Array = []            # each: {"title", "bbcode"}
var page := 0
var head: Label
var sub: Label
var body: RichTextLabel
var foot: Label
var table_name := ""


func build(table: Dictionary) -> void:
	size = Vector2(W, H)
	visible = false
	title_font = load("res://assets/fonts/Bungee.ttf")
	body_font = load("res://assets/fonts/Oswald-Bold.ttf")
	dmd_font = load("res://assets/fonts/PressStart2P.ttf")
	table_name = " ".join(PackedStringArray(table.get("title", ["SAUCER", "PANIC!"])))
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.06, 0.97)
	bg.size = Vector2(W, H)
	add_child(bg)
	sub = _label(dmd_font, 12, Color(0.8, 0.8, 0.8), Rect2(20, 44, W - 40, 24))
	head = _label(title_font, 34, AMBER, Rect2(20, 78, W - 40, 60))
	var rule := ColorRect.new()
	rule.color = AMBER * Color(1, 1, 1, 0.6)
	rule.position = Vector2(40, 156)
	rule.size = Vector2(W - 80, 3)
	add_child(rule)
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.scroll_active = false
	body.position = Vector2(40, BODY_TOP)
	body.size = Vector2(W - 80, BODY_H)
	body.add_theme_font_override("normal_font", body_font)
	body.add_theme_font_override("mono_font", dmd_font)
	body.add_theme_font_size_override("normal_font_size", 21)
	body.add_theme_font_size_override("mono_font_size", 17)
	body.add_theme_color_override("default_color", Color(0.93, 0.93, 0.93))
	body.add_theme_constant_override("line_separation", 2)
	add_child(body)
	foot = _label(dmd_font, 11, Color(0.8, 0.8, 0.8), Rect2(20, 968, W - 40, 30))


func _label(font: Font, fsize: int, col: Color, rect: Rect2) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fsize)
	l.add_theme_color_override("font_color", col)
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(l)
	return l


static func rules_for(table_id: String) -> Dictionary:
	var f := FileAccess.open("res://assets/guide.json", FileAccess.READ)
	if f == null:
		return {}
	var all = JSON.parse_string(f.get_as_text())
	if all is Dictionary and all.has(table_id):
		return all[table_id]
	return {}


func open(table_id: String, players_max: int, board: Array, career: Dictionary) -> void:
	## Builds the pages afresh each time, so the scores and stats are current.
	pages.clear()
	var amber := AMBER.to_html(false)
	var g := rules_for(table_id)
	var first := ""
	if g.has("about"):
		first += String(g["about"]) + "\n\n"
	var ctl := [
		["FLIPPERS", "The two side buttons."],
		["LAUNCH", "Hold to pull the plunger back, let go to fire. The ball is saved for 12 seconds after each launch."],
		["START", "Tap it during a game to change the camera view."],
		["QUIT A GAME", "Hold Start and Launch together for 2 seconds."],
		["ON THE TITLE SCREEN", "Flippers change the table. Tap Start to play. Hold both flippers for 3 seconds to shut down."],
	]
	if players_max > 1:
		ctl[2] = ["START", "Tap it during the first ball to add a player (up to %d). After that it changes the camera view." % players_max]
	first += _items(ctl, amber)
	pages.append({"title": "HOW TO PLAY", "bbcode": first})
	for p in g.get("pages", []):
		pages.append({"title": String(p["title"]), "bbcode": _items(p["items"], amber)})

	var b := "[center]"
	if board.is_empty():
		b += "\nNo scores yet. Finish a game to get on the board."
	for i in range(board.size()):
		var e: Array = board[i]
		b += "\n[code][color=#%s]%d  %s[/color]  %s[/code]\n" % [amber, i + 1, String(e[0]), Hud.commas(int(e[1])).lpad(13)]
	b += "[/center]"
	pages.append({"title": "HIGH SCORES", "bbcode": b})

	var best := int(board[0][1]) if not board.is_empty() else 0
	var longest := float(career.get("longest_ball", 0.0))
	var s := _items([
		["GAMES PLAYED", str(int(career.get("games", 0)))],
		["BEST SCORE", Hud.commas(best)],
		["LONGEST BALL", "%d min %02d sec" % [int(longest) / 60, int(longest) % 60]],
	], amber)
	pages.append({"title": "STATS", "bbcode": s})
	page = 0
	visible = true
	_show()


func _items(items: Array, amber: String) -> String:
	var out := ""
	for it in items:
		out += "[color=#%s]%s[/color]   %s\n\n" % [amber, String(it[0]), String(it[1])]
	return out


func turn(dirn: int) -> void:
	page = posmod(page + dirn, pages.size())
	_show()


func _show() -> void:
	var p: Dictionary = pages[page]
	sub.text = table_name
	head.text = String(p["title"])
	body.text = String(p["bbcode"])
	foot.text = "< FLIPPERS TURN PAGE  %d/%d >   START: CLOSE" % [page + 1, pages.size()]


func overflow() -> float:
	## How far the current page runs past the space for it, in pixels (0 or less means it fits).
	return float(body.get_content_height()) - BODY_H
