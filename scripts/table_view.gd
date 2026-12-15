class_name TableView
extends Node3D
## Builds the 3D table from table.json and animates it.
## Static geometry is merged into a handful of meshes so a Raspberry Pi 4
## only has a few dozen draw calls per frame.

const WALL_THICK := 0.18

var table: Dictionary
var cam: Camera3D
var lamp_ids: Array[String] = []
var lamp_idx := {}
var lamp_col: Array[Color] = []
var lamp_mode := PackedByteArray()     # 0 off, 1 on, 2 blink, 3 fast blink
var lamp_flash := PackedFloat32Array()
var lamp_mm: MultiMesh
var clock := 0.0

var ball_nodes: Array[MeshInstance3D] = []
var shadow_nodes: Array[MeshInstance3D] = []
var flipper_nodes: Array[Node3D] = []
var bumper_caps: Array[MeshInstance3D] = []
var bumper_mats: Array[StandardMaterial3D] = []
var bumper_t := PackedFloat32Array([0.0, 0.0, 0.0])
var drop_nodes: Array[MeshInstance3D] = []
var drop_down := [false, false, false]
var stand_nodes := {}
var stand_t := {"l": 0.0, "r": 0.0}
var sling_nodes := {}
var sling_t := {"l": 0.0, "r": 0.0}
var sling_mats := {}
var spinner: MeshInstance3D
var spin_vel := 0.0
var plunger: MeshInstance3D
var saucer: Node3D
var saucer_home := Vector3.ZERO
var saucer_shake := 0.0
var saucer_dead := false
var saucer_sink := 0.0
var beam: MeshInstance3D
var beam_on := false
var gi_light: DirectionalLight3D
var gi_flash := 0.0


func p3(x: float, y: float, h: float = 0.0) -> Vector3:
	return Vector3(x, h, y)


func build(t: Dictionary, fancy: bool) -> void:
	table = t
	_environment(fancy)
	_playfield()
	_walls()
	_cabinet()
	_bumpers()
	_targets()
	_slings()
	_flippers()
	_ramps()
	_saucer()
	_lamps()
	_balls()
	_misc()


# ------------------------------------------------------------------ helpers
func _mat(col: Color, metallic := 0.0, rough := 0.6, emission := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission
	return m


func _unshaded(col: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if tex:
		m.albedo_texture = tex
	return m


func _add(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if mat:
		mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.length() < 0.5:
		n = Vector3.UP
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(v)


func _wall_box(st: SurfaceTool, a: Vector2, b: Vector2, h: float, thick: float, base := 0.0) -> void:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * thick * 0.5
	var a0 := a - d * thick * 0.5
	var b0 := b + d * thick * 0.5
	var p := [a0 + n, b0 + n, b0 - n, a0 - n]
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for q in p:
		lo.append(p3(q.x, q.y, base))
		hi.append(p3(q.x, q.y, base + h))
	_quad(st, hi[3], hi[2], hi[1], hi[0])
	for i in range(4):
		var j := (i + 1) % 4
		_quad(st, lo[i], lo[j], hi[j], hi[i])


func _two_sided(m: StandardMaterial3D) -> StandardMaterial3D:
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ------------------------------------------------------------------ scene
func _environment(fancy: bool) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.03)
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load("res://assets/art/backwall.jpg")
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.95)
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if fancy:
		env.glow_enabled = true
		env.glow_intensity = 0.55
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 0.95
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	gi_light = DirectionalLight3D.new()
	gi_light.rotation_degrees = Vector3(-58, 22, 0)
	gi_light.light_energy = 1.15
	gi_light.light_color = Color(1.0, 0.96, 0.9)
	gi_light.shadow_enabled = false
	add_child(gi_light)

	cam = Camera3D.new()
	cam.fov = 33.0
	cam.near = 1.0
	cam.far = 200.0
	add_child(cam)
	cam.position = Vector3(0.0, 58.0, 57.0)
	cam.look_at(Vector3(0.0, 0.0, 21.3), Vector3.UP)
	cam.current = true


func _playfield() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 40)
	_add(pm, _unshaded(Color(1, 1, 1), load("res://assets/art/playfield.jpg")), Vector3(0, 0, 20))


func _walls() -> void:
	var groups := {}
	for s in table["segs"]:
		if int(s["vis"]) == 0:
			continue
		var k: String = s["k"]
		if k.begins_with("drop") or k.begins_with("stand"):
			continue
		var g := "wall"
		if k == "rubber" or k.begins_with("sling"):
			g = "rubber"
		elif k == "gate":
			g = "gate"
		if not groups.has(g):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[g] = st
		var a := Vector2(s["a"][0], s["a"][1])
		var b := Vector2(s["b"][0], s["b"][1])
		if g == "gate":
			_wall_box(groups[g], a, b, 0.08, 0.06, 0.75)
		elif g == "rubber":
			_wall_box(groups[g], a, b, 0.28, 0.2, 0.3)
		else:
			_wall_box(groups[g], a, b, float(s["h"]), WALL_THICK)
	var mats := {
		"wall": _mat(Color(0.82, 0.84, 0.9), 0.85, 0.28),
		"rubber": _mat(Color(0.95, 0.12, 0.1), 0.0, 0.5, Color(0.3, 0.02, 0.02)),
		"gate": _mat(Color(0.9, 0.9, 0.95), 1.0, 0.2),
	}
	for g in groups:
		_add(groups[g].commit(), _two_sided(mats[g]))

	# posts, drawn with one MultiMesh
	var posts: Array = []
	for c in table["circles"]:
		if not String(c["k"]).begins_with("bumper"):
			posts.append(c)
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 1.0
	cm.radial_segments = 10
	cm.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cm
	mm.instance_count = posts.size()
	for i in range(posts.size()):
		var c = posts[i]
		var r: float = c["r"]
		var bs := Basis.IDENTITY.scaled(Vector3(r, 0.85, r))
		mm.set_instance_transform(i, Transform3D(bs, p3(c["c"][0], c["c"][1], 0.425)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat(Color(0.95, 0.2, 0.15), 0.1, 0.45, Color(0.25, 0.02, 0.02))
	add_child(mmi)


func _cabinet() -> void:
	var wood := _mat(Color(0.05, 0.05, 0.09), 0.2, 0.5)
	var rail := BoxMesh.new()
	rail.size = Vector3(0.9, 2.0, 42.0)
	_add(rail, wood, Vector3(-10.45, 1.0, 20.0))
	_add(rail, wood, Vector3(10.45, 1.0, 20.0))
	var trim := BoxMesh.new()
	trim.size = Vector3(0.9, 0.12, 42.0)
	var chrome := _mat(Color(0.9, 0.75, 0.25), 1.0, 0.25)
	_add(trim, chrome, Vector3(-10.45, 2.06, 20.0))
	_add(trim, chrome, Vector3(10.45, 2.06, 20.0))

	# plastics over the corners outside the top arch
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hgt := 1.02
	for side in [-1.0, 1.0]:
		var corner := p3(10.0 * side, 0.0, hgt)
		var prev := p3(10.0 * side, 10.0, hgt)
		for i in range(1, 13):
			var ang := deg_to_rad(90.0 * i / 12.0)
			var cur := p3(10.0 * cos(ang) * side, 10.0 - 10.0 * sin(ang), hgt)
			st.set_normal(Vector3.UP)
			st.add_vertex(corner)
			st.set_normal(Vector3.UP)
			st.add_vertex(prev)
			st.set_normal(Vector3.UP)
			st.add_vertex(cur)
			prev = cur
	_add(st.commit(), _two_sided(_mat(Color(0.08, 0.1, 0.3), 0.1, 0.4, Color(0.02, 0.04, 0.12))))

	# back wall art
	var q := QuadMesh.new()
	q.size = Vector2(21.8, 9.2)
	_add(q, _unshaded(Color(0.95, 0.95, 0.95), load("res://assets/art/backwall.jpg")), Vector3(0, 4.6, -0.12))

	# apron in front of the flippers
	var ap := BoxMesh.new()
	ap.size = Vector3(18.6, 1.25, 2.3)
	_add(ap, _mat(Color(0.55, 0.05, 0.08), 0.3, 0.4, Color(0.1, 0.0, 0.0)), Vector3(-0.7, 0.625, 38.95))
	var lb := Label3D.new()
	lb.text = "SAUCER PANIC"
	lb.font = load("res://assets/fonts/Bungee.ttf")
	lb.font_size = 96
	lb.pixel_size = 0.0125
	lb.modulate = Color(1.0, 0.9, 0.3)
	lb.outline_size = 18
	lb.outline_modulate = Color(0.05, 0.05, 0.2)
	lb.rotation_degrees = Vector3(-90, 0, 0)
	lb.position = Vector3(-0.7, 1.27, 38.95)
	add_child(lb)

	# plunger
	var pc := CylinderMesh.new()
	pc.top_radius = 0.3
	pc.bottom_radius = 0.3
	pc.height = 1.8
	pc.radial_segments = 10
	plunger = _add(pc, _mat(Color(0.85, 0.85, 0.9), 1.0, 0.25), Vector3(9.3, 0.5, 39.1))
	plunger.rotation_degrees = Vector3(90, 0, 0)


func _bumpers() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.8
	body.bottom_radius = 0.95
	body.height = 1.05
	body.radial_segments = 16
	var cap := CylinderMesh.new()
	cap.top_radius = 0.95
	cap.bottom_radius = 1.2
	cap.height = 0.4
	cap.radial_segments = 20
	var top := CylinderMesh.new()
	top.top_radius = 0.25
	top.bottom_radius = 0.95
	top.height = 0.18
	top.radial_segments = 20
	var white := _mat(Color(0.95, 0.95, 0.92), 0.0, 0.35)
	for i in range(3):
		var b: Array = table["bumpers"][i]
		var root := Node3D.new()
		root.position = p3(b[0], b[1])
		add_child(root)
		_add(body, white, Vector3(0, 0.52, 0), root)
		var m := _mat(Color(1.0, 0.45, 0.05), 0.2, 0.3, Color(0.5, 0.15, 0.0))
		m.emission_energy_multiplier = 1.0
		var c := _add(cap, m, Vector3(0, 1.25, 0), root)
		_add(top, m, Vector3(0, 0.29, 0), c)
		bumper_caps.append(c)
		bumper_mats.append(m)


func _targets() -> void:
	for s in table["segs"]:
		var k: String = s["k"]
		var a := Vector2(s["a"][0], s["a"][1])
		var b := Vector2(s["b"][0], s["b"][1])
		var mid := (a + b) * 0.5
		var bm := BoxMesh.new()
		if k.begins_with("drop"):
			bm.size = Vector3(a.distance_to(b) - 0.1, 1.05, 0.24)
			var mi := _add(bm, _mat(Color(0.2, 0.95, 0.3), 0.1, 0.35, Color(0.03, 0.3, 0.05)), p3(mid.x, mid.y, 0.53))
			drop_nodes.append(mi)
		elif k.begins_with("stand"):
			bm.size = Vector3(a.distance_to(b) - 0.1, 0.9, 0.22)
			var mi := _add(bm, _mat(Color(1.0, 0.85, 0.1), 0.1, 0.35, Color(0.35, 0.25, 0.0)), p3(mid.x, mid.y, 0.45))
			var d := b - a
			mi.rotation.y = -atan2(d.y, d.x)
			stand_nodes[k.substr(6)] = mi


func _slings() -> void:
	# coloured plastics over each slingshot, flashing when they fire
	for side in ["l", "r"]:
		var pts: Array[Vector2] = []
		for s in table["segs"]:
			if s["k"] == "sling_" + side:
				pts.append(Vector2(s["a"][0], s["a"][1]))
				pts.append(Vector2(s["b"][0], s["b"][1]))
		if pts.is_empty():
			continue
		var top := pts[1]
		var inner := pts[0]
		var outer := Vector2(top.x, inner.y - 1.25)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [top, inner, outer]:
			st.set_normal(Vector3.UP)
			st.add_vertex(p3(v.x, v.y, 0.82))
		var m := _two_sided(_mat(Color(1.0, 0.85, 0.15), 0.0, 0.3, Color(0.25, 0.18, 0.0)))
		sling_nodes[side] = _add(st.commit(), m)
		sling_mats[side] = m


func _flipper_mesh(length: float, r0: float, r1: float) -> ArrayMesh:
	var outline: Array[Vector2] = []
	for i in range(9):
		var a := deg_to_rad(90.0 + 180.0 * i / 8.0)
		outline.append(Vector2(cos(a) * r0, sin(a) * r0))
	for i in range(9):
		var a := deg_to_rad(-90.0 + 180.0 * i / 8.0)
		outline.append(Vector2(length + cos(a) * r1, sin(a) * r1))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.75
	var n := outline.size()
	for i in range(n):
		var p := outline[i]
		var q := outline[(i + 1) % n]
		_quad(st, Vector3(p.x, 0.1, p.y), Vector3(q.x, 0.1, q.y), Vector3(q.x, h, q.y), Vector3(p.x, h, p.y))
		for v in [Vector3(length * 0.5, h, 0), Vector3(p.x, h, p.y), Vector3(q.x, h, q.y)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


func _flippers() -> void:
	for f in table["flippers"]:
		var root := Node3D.new()
		root.position = p3(f["pivot"][0], f["pivot"][1])
		add_child(root)
		var body := _flipper_mesh(f["len"], f["r0"], f["r1"])
		_add(body, _two_sided(_mat(Color(0.97, 0.97, 0.94), 0.0, 0.3)), Vector3.ZERO, root)
		var band := _flipper_mesh(f["len"], float(f["r0"]) + 0.06, float(f["r1"]) + 0.06)
		var bi := _add(band, _two_sided(_mat(Color(0.95, 0.1, 0.1), 0.0, 0.5, Color(0.3, 0.0, 0.0))), Vector3(0, 0.0, 0), root)
		bi.scale = Vector3(1, 0.45, 1)
		bi.position.y = 0.18
		flipper_nodes.append(root)


func _ribbon(st: SurfaceTool, pts: PackedVector3Array, off: float, y0: float, y1: float, flat: bool, width := 0.0) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var d := (b - a)
		d.y = 0.0
		if d.length() < 0.001:
			continue
		d = d.normalized()
		var side := Vector3(-d.z, 0, d.x)
		if flat:
			_quad(st, a + side * width + Vector3(0, y0, 0), b + side * width + Vector3(0, y0, 0),
				b - side * width + Vector3(0, y0, 0), a - side * width + Vector3(0, y0, 0))
		else:
			_quad(st, a + side * off + Vector3(0, y0, 0), b + side * off + Vector3(0, y0, 0),
				b + side * off + Vector3(0, y1, 0), a + side * off + Vector3(0, y1, 0))


func _ramps() -> void:
	var phys := PinPhysics.new()
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var floors := SurfaceTool.new()
	floors.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in table["ramps"]:
		var raw: Array[Vector3] = []
		for p in r["path"]:
			raw.append(Vector3(p[0], p[2], p[1]))
		var pts := phys._smooth(raw)
		_ribbon(rails, pts, 0.68, -0.1, 0.55, false)
		_ribbon(rails, pts, -0.68, -0.1, 0.55, false)
		_ribbon(floors, pts, 0.0, -0.12, 0.0, true, 0.68)
	var rm := _two_sided(_mat(Color(0.45, 1.0, 0.55, 0.7), 0.2, 0.2, Color(0.1, 0.6, 0.2)))
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add(rails.commit(), rm)
	var fm := _two_sided(_mat(Color(0.7, 1.0, 0.8, 0.28), 0.3, 0.2, Color(0.02, 0.15, 0.05)))
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add(floors.commit(), fm)


func _saucer() -> void:
	var sc: Array = table["scoop"]
	saucer_home = p3(sc[0], sc[1] + 0.5, 2.9)
	saucer = Node3D.new()
	saucer.position = saucer_home
	add_child(saucer)
	var ps: PackedScene = load("res://assets/models/saucer.glb")
	if ps:
		var inst := ps.instantiate()
		inst.scale = Vector3(2.1, 2.1, 2.1)
		saucer.add_child(inst)
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			for si in range(mi.mesh.get_surface_count()):
				var sm = mi.mesh.surface_get_material(si)
				if sm is StandardMaterial3D:
					sm.metallic = 0.75
					sm.roughness = 0.3
					sm.albedo_color = Color(0.8, 0.8, 0.85)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.5
	cm.height = 3.0
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	var bm := _unshaded(Color(0.25, 1.0, 0.2, 0.3))
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.no_depth_test = false
	cm.height = 2.4
	beam = _add(cm, bm, p3(sc[0], sc[1] + 0.3, 1.2))
	beam.visible = false


func _lamps() -> void:
	var ins: Array = table["inserts"]
	var pm := PlaneMesh.new()
	pm.size = Vector2(1, 1)
	lamp_mm = MultiMesh.new()
	lamp_mm.transform_format = MultiMesh.TRANSFORM_3D
	lamp_mm.use_colors = true
	lamp_mm.mesh = pm
	lamp_mm.instance_count = ins.size()
	for i in range(ins.size()):
		var it = ins[i]
		lamp_ids.append(it["id"])
		lamp_idx[it["id"]] = i
		lamp_col.append(Color(it["col"][0], it["col"][1], it["col"][2]))
		lamp_mode.append(0)
		lamp_flash.append(0.0)
		var s: float = float(it["r"]) * 3.1
		lamp_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(s, 1, s)), p3(it["p"][0], it["p"][1], 0.03)))
		lamp_mm.set_instance_color(i, Color.BLACK)
	var m := _unshaded(Color(1, 1, 1), load("res://assets/art/glow.png"))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = lamp_mm
	mmi.material_override = m
	add_child(mmi)


func _balls() -> void:
	var sm := SphereMesh.new()
	sm.radius = float(table["ball_r"])
	sm.height = sm.radius * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var bm := _mat(Color(0.93, 0.94, 0.97), 1.0, 0.14)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.7, 1.7)
	var shm := _unshaded(Color(0, 0, 0), load("res://assets/art/shadow.png"))
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(5):
		var b := _add(sm, bm)
		b.visible = false
		ball_nodes.append(b)
		var s := _add(pm, shm)
		s.visible = false
		shadow_nodes.append(s)


func _misc() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(1.35, 0.8, 0.06)
	spinner = _add(bm, _two_sided(_mat(Color(1.0, 0.3, 0.1), 0.4, 0.3, Color(0.3, 0.05, 0.0))), p3(-9.15, 14.6, 0.75))


# ------------------------------------------------------------------ control
func set_lamp(id: String, mode: int) -> void:
	if lamp_idx.has(id):
		lamp_mode[lamp_idx[id]] = mode


func flash_lamp(id: String, secs := 0.6) -> void:
	if lamp_idx.has(id):
		lamp_flash[lamp_idx[id]] = secs


func all_lamps(mode: int) -> void:
	for i in range(lamp_mode.size()):
		lamp_mode[i] = mode


func bumper_hit(i: int) -> void:
	bumper_t[i] = 0.18


func sling_hit(side: String) -> void:
	sling_t[side] = 0.15


func stand_hit(side: String) -> void:
	stand_t[side] = 0.2


func set_drop(i: int, down: bool) -> void:
	drop_down[i] = down


func spin(amount: float) -> void:
	spin_vel = amount


func saucer_hit() -> void:
	saucer_shake = 0.9
	gi_flash = 0.35


func saucer_destroy() -> void:
	saucer_dead = true
	saucer_shake = 1.6
	gi_flash = 0.8


func saucer_reset() -> void:
	saucer_dead = false


func flash() -> void:
	gi_flash = 0.3


func set_beam(on: bool) -> void:
	beam_on = on


func update(phys: PinPhysics, delta: float, charge: float) -> void:
	clock += delta
	# balls
	var n := phys.balls.size()
	for i in range(ball_nodes.size()):
		var vis := i < n
		ball_nodes[i].visible = vis
		shadow_nodes[i].visible = vis
		if vis:
			var b: PinPhysics.Ball = phys.balls[i]
			ball_nodes[i].position = p3(b.pos.x, b.pos.y, b.height + phys.R)
			var under := maxf(b.height, 0.0)
			shadow_nodes[i].position = p3(b.pos.x + 0.12 + under * 0.1, b.pos.y + 0.15 + under * 0.12, 0.02)
			shadow_nodes[i].visible = b.height > -0.1
	# flippers
	for i in range(flipper_nodes.size()):
		var f: PinPhysics.Flipper = phys.flippers[i]
		flipper_nodes[i].rotation.y = -f.angle if f.sgn > 0.0 else PI + f.angle
	# plunger
	plunger.position.z = 39.1 + charge * 0.9
	# bumpers
	for i in range(3):
		bumper_t[i] = maxf(0.0, bumper_t[i] - delta)
		var k := bumper_t[i] / 0.18
		bumper_caps[i].position.y = 1.25 - 0.3 * k
		bumper_mats[i].emission_energy_multiplier = 1.0 + 5.0 * k
	# drop targets
	for i in range(drop_nodes.size()):
		var ty := -0.56 if drop_down[i] else 0.53
		drop_nodes[i].position.y = move_toward(drop_nodes[i].position.y, ty, delta * 9.0)
	for side in stand_t:
		stand_t[side] = maxf(0.0, stand_t[side] - delta)
		if stand_nodes.has(side):
			stand_nodes[side].position.y = 0.45 - 0.5 * stand_t[side]
	for side in sling_t:
		sling_t[side] = maxf(0.0, sling_t[side] - delta)
		if sling_mats.has(side):
			sling_mats[side].emission_energy_multiplier = 1.0 + 12.0 * sling_t[side] / 0.15
	# spinner
	spin_vel = move_toward(spin_vel, 0.0, delta * 14.0)
	spinner.rotation.x += spin_vel * delta
	if absf(spin_vel) < 0.05:
		spinner.rotation.x = lerp_angle(spinner.rotation.x, 0.0, delta * 6.0)
	# saucer
	saucer_shake = maxf(0.0, saucer_shake - delta)
	saucer_sink = move_toward(saucer_sink, 1.0 if saucer_dead else 0.0, delta * 0.9)
	var bob := sin(clock * 1.7) * 0.22 * (1.0 - saucer_sink)
	var shake := Vector3(sin(clock * 61.0), 0.0, cos(clock * 47.0)) * 0.22 * saucer_shake
	saucer.position = saucer_home + Vector3(0, bob - 1.7 * saucer_sink, 0) + shake
	saucer.rotation.y += delta * (0.9 * (1.0 - saucer_sink) + 6.0 * saucer_shake)
	saucer.rotation.z = 0.12 * sin(clock * 0.9) * (1.0 - saucer_sink) + 0.45 * saucer_sink
	saucer.rotation.x = 0.1 * sin(clock * 37.0) * saucer_shake
	beam.visible = beam_on and not saucer_dead
	if beam.visible:
		beam.scale = Vector3(1.0 + 0.08 * sin(clock * 9.0), 1.0, 1.0 + 0.08 * sin(clock * 9.0))
	# general illumination flash
	gi_flash = maxf(0.0, gi_flash - delta)
	gi_light.light_energy = 1.15 + 2.2 * gi_flash
	# lamps
	var blink := 1.0 if fmod(clock, 0.5) < 0.25 else 0.0
	var fast := 1.0 if fmod(clock, 0.16) < 0.08 else 0.0
	for i in range(lamp_mode.size()):
		var v := 0.0
		match lamp_mode[i]:
			1: v = 1.0
			2: v = blink
			3: v = fast
		if lamp_flash[i] > 0.0:
			lamp_flash[i] -= delta
			v = fast
		lamp_mm.set_instance_color(i, lamp_col[i] * v)
