class_name BmToys
extends Node3D
## The animated parts of BAD MEDICINE: the medicine wagon with its three filling bottles,
## Dr. Viper behind it, the rattlesnake at the Venom ramp, the six townsfolk, the captive ball,
## and the colour of the room when a prescription takes hold.

const DIR := "res://assets/tables/badmedicine/"
const INK := [Color(0.55, 1.0, 0.25), Color(0.25, 0.95, 0.8), Color(1.0, 0.7, 0.2), Color(0.85, 0.5, 1.0)]

var view: TableView
var bm: Dictionary
var clock := 0.0
var tint := Color(1, 1, 1)
var want_tint := Color(1, 1, 1)
var liquid: Array[MeshInstance3D] = []
var liquid_mat: Array[StandardMaterial3D] = []
var level := [0.0, 0.0, 0.0]
var level_want := [0.0, 0.0, 0.0]
var viper: Sprite3D
var viper_home := Vector3.ZERO
var talk_t := 0.0
var pop_t := 0.0
var snake: Sprite3D
var snake_home := Vector3.ZERO
var strike_t := 0.0
var heads: Array[Sprite3D] = []
var head_home: Array[Vector3] = []
var head_state := [0, 0, 0, 0, 0, 0]      # 0 well, 1 waiting, 2 cured
var head_t := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var cap_ball: MeshInstance3D
var cap_home := Vector3.ZERO
var cap_t := 0.0
var sway := 0.0
var roof_y := 3.05


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	bm = table["bm"]
	_wagon()
	_people()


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


# ------------------------------------------------------------------ the wagon
func _wagon() -> void:
	var c: Array = bm["wagon"]
	var base := view.p3(c[0], c[1] - 1.0, 0.0)
	_model(DIR + "wagon.glb", 3.5, base + Vector3(-0.25, 1.0, 0.2), 0.0)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.95, 1.0, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	var cork := _mat(Color(0.6, 0.42, 0.22))
	for i in range(3):
		var at := base + Vector3(-0.3 + 0.62 * i, roof_y, 0.2)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2
		cm.bottom_radius = 0.26
		cm.height = 0.8
		cm.radial_segments = 12
		cm.rings = 1
		var b := MeshInstance3D.new()
		b.mesh = cm
		b.material_override = glass
		b.position = at + Vector3(0, 0.4, 0)
		add_child(b)
		_box(Vector3(0.14, 0.16, 0.14), at + Vector3(0, 0.88, 0), cork)
		var lm := CylinderMesh.new()
		lm.top_radius = 0.17
		lm.bottom_radius = 0.22
		lm.height = 0.72
		lm.radial_segments = 12
		lm.rings = 1
		var m := _mat(INK[0], 1.6)
		var l := MeshInstance3D.new()
		l.mesh = lm
		l.material_override = m
		l.position = at + Vector3(0, 0.04, 0)
		l.scale = Vector3(1, 0.01, 1)
		l.visible = false
		add_child(l)
		liquid.append(l)
		liquid_mat.append(m)


func set_bottles(kinds: Array) -> void:
	## kinds: the ingredients collected so far (0 venom, 1 cactus, 2 moonshine, 3 dust)
	for i in range(3):
		if i < kinds.size():
			var col: Color = INK[int(kinds[i])]
			if liquid_mat[i].albedo_color != col:
				liquid_mat[i].albedo_color = col
				liquid_mat[i].emission = col
			level_want[i] = 1.0
		else:
			level_want[i] = 0.0


func pop() -> void:
	pop_t = 1.0
	view.flash()


# ------------------------------------------------------------------ people and the snake
func _people() -> void:
	var w: Array = bm["viper"]
	viper_home = view.p3(w[0] + 2.3, w[1] + 0.9, 2.5)
	viper = _sprite("viper", 2.6, viper_home)
	var s: Array = bm["snake"]
	snake_home = view.p3(s[0], s[1], 1.9)
	snake = _sprite("snake", 3.4, snake_home)
	var names: Array = bm["names"]
	for i in range(6):
		var at: Vector3
		if i < 3:
			at = view.p3(-4.3 + 0.8 * i + 0.4, 16.9, 1.75)
		else:
			var st: Array = bm["stands"][i - 3]
			at = view.p3(float(st[0]) + 0.25, float(st[1]) - 0.35, 1.7)
		var h := _sprite(String(names[i]).to_lower(), 1.15, at)
		heads.append(h)
		head_home.append(at)
	var steel := _mat(Color(0.92, 0.93, 0.96), 0.0, 1.0, 0.12)
	var c: Array = bm["captive"]
	cap_home = view.p3(c[0], c[1], 0.53)
	cap_ball = _ball(0.53, cap_home, steel)


func talk(secs := 2.5) -> void:
	talk_t = secs


func strike() -> void:
	strike_t = 0.5


func captive_hit() -> void:
	cap_t = 0.35


func set_patient(i: int, state: int) -> void:
	if head_state[i] != state:
		head_state[i] = state
		head_t[i] = 0.8


func set_mood(col: Color, lean: float) -> void:
	want_tint = col
	sway = lean


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	tint = tint.lerp(want_tint, minf(1.0, delta * 3.0))
	view.weather_tint = tint
	view.gi_light.light_color = Color(1.0, 0.95, 0.86) * tint
	view.env.ambient_light_color = Color(0.9, 0.84, 0.74) * tint
	for i in range(3):
		if absf(level[i] - level_want[i]) > 0.005:
			level[i] = move_toward(level[i], level_want[i], delta * (1.2 if level_want[i] > level[i] else 3.0))
			liquid[i].visible = level[i] > 0.02
			liquid[i].scale = Vector3(1, maxf(level[i], 0.02), 1)
			liquid[i].position.y = roof_y + 0.04 + 0.36 * level[i]
	# Dr. Viper bobs behind his wagon, bounces when he talks and jumps when a mixture goes off
	talk_t = maxf(0.0, talk_t - delta)
	pop_t = maxf(0.0, pop_t - delta)
	var jig := absf(sin(clock * 16.0)) * 0.14 if talk_t > 0.0 else 0.0
	viper.position = viper_home + Vector3(sin(clock * 1.1) * 0.12 + sway * 0.4, sin(clock * 2.0) * 0.06 + jig + sin(pop_t * PI) * 0.9, 0)
	viper.rotation.z = sway * 0.25
	# the rattlesnake sways, and lunges when the Venom ramp is made
	strike_t = maxf(0.0, strike_t - delta)
	var lunge := sin(strike_t / 0.5 * PI)
	snake.position = snake_home + Vector3(sin(clock * 1.6) * 0.15 + lunge * 1.2, lunge * -0.3, lunge * 1.0)
	for i in range(6):
		head_t[i] = maxf(0.0, head_t[i] - delta)
		var hop := sin(head_t[i] / 0.8 * PI) * 0.7
		var wob := sin(clock * 9.0 + i) * 0.06 if head_state[i] == 1 else 0.0
		heads[i].position = head_home[i] + Vector3(wob + sway * 0.2, hop, 0)
		var col := Color(1, 1, 1)
		if head_state[i] == 1:
			col = Color(0.75, 1.0, 0.6)
		elif head_state[i] == 2:
			col = Color(0.85, 0.7, 1.0)
		if heads[i].modulate != col:
			heads[i].modulate = col
	cap_t = maxf(0.0, cap_t - delta)
	cap_ball.position = cap_home + Vector3(0, 0, -0.6 * sin(cap_t / 0.35 * PI))
