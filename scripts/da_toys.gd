class_name DaToys
extends Node3D
## The animated parts of DEAD AIR: the haunted television over the scoop, the tape deck and its
## turning reels, the REC and PLAY lamps, the radio tower and its beacon, Eddie Static, the
## glowing ghost balls that replay a recording, and the colour of the room.

const DIR := "res://assets/tables/deadair/"

var view: TableView
var da: Dictionary
var clock := 0.0
var tint := Color(1, 1, 1)
var lum := 1.0
var recording := false
var playing := false
var wizard := false
var mono := false
var rewind_t := 0.0
var reels: Array[Node3D] = []
var reel_mat: StandardMaterial3D
var rec_lamp: MeshInstance3D
var rec_mat: StandardMaterial3D
var play_lamp: MeshInstance3D
var play_mat: StandardMaterial3D
var screen_mat: StandardMaterial3D
var chan: Label3D
var chan_text := "--"
var tv_flash := 0.0
var eddie: Sprite3D
var eddie_home := Vector3.ZERO
var talk_t := 0.0
var tower: Sprite3D
var beacon: MeshInstance3D
var beacon_mat: StandardMaterial3D
var charge := 0.0
var bolt_t := 0.0
var ghosts: Array[MeshInstance3D] = []
var ghost_glows: Array[MeshInstance3D] = []
var cap_ball: MeshInstance3D
var cap_home := Vector3.ZERO
var cap_t := 0.0
var lock_balls: Array[MeshInstance3D] = []


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	da = table["da"]
	_tv()
	_deck()
	_lamps()
	_people()
	_balls()


func _mat(col: Color, emit := 0.0, metal := 0.0, rough := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _ball(r: float, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _sprite(name: String, height: float, pos: Vector3) -> Sprite3D:
	var s := Sprite3D.new()
	var tex: Texture2D = load(DIR + "sprites/" + name + ".png")
	s.texture = tex
	s.pixel_size = height / float(tex.get_height())
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.position = pos
	add_child(s)
	return s


func _model(path: String, width: float, at: Vector3, turn := 0.0) -> Node3D:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var ps: PackedScene = load(path)
	if ps == null:
		return root
	var inst: Node3D = ps.instantiate()
	root.add_child(inst)
	var box := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var bb: AABB = mi.transform * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		for si in range(mi.mesh.get_surface_count()):
			var m = mi.mesh.surface_get_material(si)
			if m is StandardMaterial3D:
				m.roughness = 0.3
				m.emission_enabled = true
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = 0.35
	var k := width / maxf(box.size.x, 0.001)
	inst.scale = Vector3.ONE * k
	inst.rotation.y = turn
	inst.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
	return root


# ------------------------------------------------------------------ the haunted television
func _tv() -> void:
	var c: Array = da["tv"]
	var base := view.p3(c[0], c[1] - 1.0, 0.0)
	var shell := _mat(Color(0.86, 0.8, 0.66), 0.0, 0.1, 0.45)
	var dark := _mat(Color(0.2, 0.1, 0.26), 0.0, 0.2, 0.5)
	_box(Vector3(2.1, 1.75, 0.9), base + Vector3(0, 1.3, 0), shell)
	_box(Vector3(2.25, 0.18, 1.0), base + Vector3(0, 0.36, 0), dark)
	for sx in [-0.8, 0.8]:
		_box(Vector3(0.14, 0.36, 0.14), base + Vector3(sx, 0.18, 0.3), dark)
	# rabbit ears
	for sx in [-1.0, 1.0]:
		var ear := _box(Vector3(0.05, 1.3, 0.05), base + Vector3(0.32 * sx, 2.7, 0), _mat(Color(0.85, 0.85, 0.9), 0.0, 0.9, 0.25))
		ear.rotation.z = -0.5 * sx
	screen_mat = _mat(Color(0.45, 0.9, 1.0), 1.2)
	_box(Vector3(1.5, 1.2, 0.06), base + Vector3(-0.18, 1.34, 0.46), screen_mat)
	for i in range(2):
		_ball(0.1, base + Vector3(0.8, 1.6 - 0.42 * i, 0.47), dark)
	chan = Label3D.new()
	chan.text = chan_text
	chan.font = load("res://assets/fonts/Bungee.ttf")
	chan.font_size = 96
	chan.pixel_size = 0.0085
	chan.modulate = Color(0.06, 0.1, 0.16)
	chan.outline_size = 0
	chan.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	chan.no_depth_test = false
	chan.position = base + Vector3(-0.18, 1.34, 0.5)
	add_child(chan)


func set_channel(text: String) -> void:
	if text != chan_text:
		chan_text = text
		chan.text = text
		tv_flash = 0.5


# ------------------------------------------------------------------ tape deck and reels
func _deck() -> void:
	var c: Array = da["vault"]
	var base := view.p3(c[0], c[1] - 0.95, 0.0)
	_model(DIR + "deck.glb", 2.1, base)
	reel_mat = _mat(Color(0.8, 0.8, 0.86), 0.25, 0.9, 0.25)
	var hub := _mat(Color(0.75, 0.1, 0.15), 0.6)
	for i in range(2):
		var r := Node3D.new()
		r.position = base + Vector3(-0.58 + 1.16 * i, 2.15, 0.1)
		add_child(r)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.5
		cm.height = 0.1
		cm.radial_segments = 16
		cm.rings = 1
		var disc := MeshInstance3D.new()
		disc.mesh = cm
		disc.material_override = reel_mat
		disc.rotation.x = PI / 2.0
		r.add_child(disc)
		for k in range(3):
			var spoke := _box(Vector3(0.86, 0.13, 0.04), Vector3(0, 0, 0.07), hub, r)
			spoke.rotation.z = k * PI / 3.0
		reels.append(r)
	_box(Vector3(0.08, 1.25, 0.08), base + Vector3(0, 1.5, -0.05), _mat(Color(0.2, 0.1, 0.26)))


func _lamps() -> void:
	var r: Array = da["rec"]
	var p: Array = da["play"]
	rec_mat = _mat(Color(1.0, 0.12, 0.1), 0.3)
	play_mat = _mat(Color(0.15, 1.0, 0.3), 0.3)
	var post := _mat(Color(0.2, 0.1, 0.26))
	var rp := view.p3(r[0] + 1.35, r[1] - 1.6, 0.0)
	_box(Vector3(0.1, 2.0, 0.1), rp + Vector3(0, 1.0, 0), post)
	rec_lamp = _ball(0.3, rp + Vector3(0, 2.15, 0), rec_mat)
	var pp := view.p3(p[0] - 0.75, p[1] + 1.0, 0.0)
	_box(Vector3(0.1, 2.0, 0.1), pp + Vector3(0, 1.0, 0), post)
	play_lamp = _ball(0.3, pp + Vector3(0, 2.15, 0), play_mat)


func set_tape(rec: bool, play: bool) -> void:
	recording = rec
	playing = play


# ------------------------------------------------------------------ Eddie and the tower
func _people() -> void:
	var e: Array = da["eddie"]
	eddie_home = view.p3(e[0], e[1], 1.9)
	eddie = _sprite("eddie", 3.1, eddie_home)
	var t: Array = da["tower"]
	var tp := view.p3(t[0], t[1], 0.0)
	tower = _sprite("tower", 5.2, tp + Vector3(0, 2.6, 0))
	beacon_mat = _mat(Color(1.0, 0.15, 0.1), 0.4)
	beacon = _ball(0.2, tp + Vector3(0, 5.25, 0.05), beacon_mat)


func talk(secs := 2.5) -> void:
	talk_t = secs


func set_charge(f: float) -> void:
	charge = clampf(f, 0.0, 1.0)


func lightning() -> void:
	bolt_t = 0.45
	view.flash()


# ------------------------------------------------------------------ balls
func _balls() -> void:
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.6, 1.0, 1.0, 0.88)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 0.95, 1.0, 0.95)
	glow.albedo_texture = load("res://assets/art/glow.png")
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var pm := PlaneMesh.new()
	pm.size = Vector2(3.2, 3.2)
	for i in range(3):
		var g := _ball(0.53, Vector3.ZERO, gm)
		g.visible = false
		ghosts.append(g)
		var q := MeshInstance3D.new()
		q.mesh = pm
		q.material_override = glow
		q.visible = false
		add_child(q)
		ghost_glows.append(q)
	var steel := _mat(Color(0.92, 0.93, 0.96), 0.0, 1.0, 0.12)
	var c: Array = da["captive"]
	cap_home = view.p3(c[0], c[1], 0.53)
	cap_ball = _ball(0.53, cap_home, steel)
	var vt: Array = da["vault"]
	for i in range(2):
		var mi := _ball(0.53, view.p3(vt[0] - 0.56 + 1.12 * i, vt[1] + 0.75, 0.53), steel)
		mi.visible = false
		lock_balls.append(mi)


func set_ghost(i: int, on: bool, x := 0.0, y := 0.0, h := 0.0) -> void:
	ghosts[i].visible = on
	ghost_glows[i].visible = on and h < 0.4
	if on:
		ghosts[i].position = view.p3(x, y, h + 0.53)
		ghost_glows[i].position = view.p3(x, y, 0.04)


func captive_hit() -> void:
	cap_t = 0.35


func set_locked(n: int) -> void:
	for i in range(lock_balls.size()):
		lock_balls[i].visible = i < n


func set_mood(wiz: bool, monochrome: bool) -> void:
	wizard = wiz
	mono = monochrome


func rewind_fx() -> void:
	rewind_t = 1.0


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	var want_tint := Color(1.0, 0.96, 1.0)
	var want_lum := 1.0
	if recording:
		want_tint = Color(1.08, 0.92, 0.92)
	elif playing:
		want_tint = Color(0.93, 1.07, 0.96)
	if wizard:
		want_tint = Color(1.0, 0.7, 0.95)
		want_lum = 0.85
	if mono:
		want_tint = Color(0.62, 0.62, 0.66)
		want_lum = 0.6
	if rewind_t > 0.0:
		rewind_t -= delta
		want_tint = Color(0.7, 0.95, 1.2)
	tint = tint.lerp(want_tint, minf(1.0, delta * 3.0))
	lum = lerpf(lum, want_lum, minf(1.0, delta * 2.0))
	view.weather_tint = tint
	view.weather_lum = lum
	view.gi_light.light_color = Color(1.0, 0.96, 0.98) * tint
	view.env.ambient_light_color = Color(0.82, 0.76, 0.95) * tint
	# reels turn while the tape is moving
	var spin := 0.0
	if recording:
		spin = 5.0
	elif playing:
		spin = -7.0
	if rewind_t > 0.0:
		spin = 26.0
	if spin != 0.0:
		for r in reels:
			r.rotation.z += spin * delta
	var blink := 0.5 + 0.5 * sin(clock * 11.0)
	var rec_e := (1.0 + 2.6 * blink) if recording else 0.3
	var play_e := (1.0 + 2.6 * blink) if playing else 0.3
	if absf(rec_mat.emission_energy_multiplier - rec_e) > 0.2:
		rec_mat.emission_energy_multiplier = rec_e
	if absf(play_mat.emission_energy_multiplier - play_e) > 0.2:
		play_mat.emission_energy_multiplier = play_e
	# television: a steady glow that crackles when the channel changes
	tv_flash = maxf(0.0, tv_flash - delta)
	var se := 1.2
	if tv_flash > 0.0:
		se = 0.4 + 2.4 * randf()
	elif mono:
		se = 0.15
	if absf(screen_mat.emission_energy_multiplier - se) > 0.1:
		screen_mat.emission_energy_multiplier = se
	# tower beacon: blinks faster as the tower charges, and strobes when lightning strikes
	bolt_t = maxf(0.0, bolt_t - delta)
	var rate := 1.2 + 7.0 * charge
	var on := fmod(clock * rate, 1.0) < 0.5 or bolt_t > 0.0
	var be := (3.2 if on else 0.2) + (4.0 if bolt_t > 0.0 else 0.0)
	if absf(beacon_mat.emission_energy_multiplier - be) > 0.2:
		beacon_mat.emission_energy_multiplier = be
	# Eddie floats, and bounces about while he is talking
	talk_t = maxf(0.0, talk_t - delta)
	var bob := sin(clock * 1.7) * 0.16
	var jig := sin(clock * 17.0) * 0.12 if talk_t > 0.0 else 0.0
	eddie.position = eddie_home + Vector3(sin(clock * 0.9) * 0.18, bob + absf(jig), 0)
	eddie.modulate = Color(1, 1, 1) if not mono else Color(0.8, 0.8, 0.85)
	# captive ball
	cap_t = maxf(0.0, cap_t - delta)
	cap_ball.position = cap_home + Vector3(0, 0, -1.0 * sin(cap_t / 0.35 * PI) * 0.6)
