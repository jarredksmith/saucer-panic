class_name FfToys
extends Node3D
## The animated parts of FOUNDING FATHERS: the printing press (it stamps down on PRINT),
## the bell that swings when the loop is made, the eagle that crosses the table on a big award,
## and the newspaper pages that come up when an edition is printed.

const DIR := "res://assets/tables/founding/"

var view: TableView
var ff: Dictionary
var clock := 0.0
var platen: Node3D                # the whole press: it stamps down on PRINT
var press_t := 0.0
var bell: Node3D
var ring_t := 0.0
var eagle: Sprite3D
var eagle_t := 0.0
var page: Sprite3D
var page_t := 0.0
var page_len := 1.0
var pages := {}


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	ff = table["ff"]
	var p: Array = ff["press"]
	var base := view.p3(p[0], p[1], 0.0)
	platen = _model(DIR + "press.glb", 3.6, base + Vector3(0, 0.9, -0.6), 0.35, 0.34)
	platen.rotation.x = -0.75                     # leaned back so the player sees its face, not just its top beam
	var b: Array = ff["bell"]
	bell = Node3D.new()
	bell.position = view.p3(b[0], b[1], 3.4)
	add_child(bell)
	var m := _model(DIR + "bell.glb", 2.3, Vector3.ZERO, 0.0)
	remove_child(m)
	bell.add_child(m)
	m.position = Vector3(0, -2.4, 0)
	eagle = _sprite("eagle", 2.6, Vector3.ZERO)
	eagle.visible = false
	for n in ["frontpage", "broadside"]:
		pages[n] = load(DIR + "sprites/" + n + ".png")
	page = Sprite3D.new()
	page.texture = pages["frontpage"]
	page.pixel_size = 9.0 / 960.0
	page.shaded = false
	page.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	page.no_depth_test = true
	page.render_priority = 5
	page.visible = false
	add_child(page)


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


func _model(path: String, width: float, at: Vector3, turn := 0.0, glow := 0.25) -> Node3D:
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
				m.roughness = 0.45
				m.emission_enabled = true
				m.emission_texture = m.albedo_texture
				m.emission_energy_multiplier = glow
				m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var k := width / maxf(box.size.x, 0.001)
	inst.scale = Vector3.ONE * k
	inst.rotation.y = turn
	inst.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
	return root


func press_down() -> void:
	press_t = 0.9


func ring() -> void:
	ring_t = 2.2


func fly_eagle() -> void:
	eagle_t = 2.4


func show_page(which: String, secs: float) -> void:
	page.texture = pages[which]
	page_t = secs
	page_len = secs


func update(delta: float) -> void:
	clock += delta
	press_t = maxf(0.0, press_t - delta)
	platen.scale.y = 1.0 - 0.16 * sin(press_t / 0.9 * PI)
	ring_t = maxf(0.0, ring_t - delta)
	bell.rotation.z = sin(clock * 9.0) * 0.45 * (ring_t / 2.2)
	if eagle_t > 0.0:
		eagle_t -= delta
		eagle.visible = eagle_t > 0.0
		var f := 1.0 - eagle_t / 2.4
		eagle.position = view.p3(-13.0 + 26.0 * f, 14.0 + 6.0 * sin(f * PI), 4.6 + 1.2 * sin(f * TAU))
	if page_t > 0.0:
		page_t -= delta
		page.visible = page_t > 0.0
		# the page swings up from the press, holds, then drops away
		var t_in := clampf((page_len - page_t) / 0.35, 0.0, 1.0)
		var t_out := clampf(page_t / 0.3, 0.0, 1.0)
		var k := minf(t_in, t_out)
		page.scale = Vector3.ONE * (0.2 + 0.8 * k)
		page.position = view.p3(-0.7, 21.0 - 3.0 * k, 3.0 + 3.0 * k)
