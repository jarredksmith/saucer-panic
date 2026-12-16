class_name OkToys
extends Node3D
## The animated models of OKLAHOMA! Tornado Alley: the twister and its debris, the oil derrick
## and pumpjack, the Blue Whale, the Land Run wagon, the storm chaser, the stadium and the sky.
## Anything that stands over a ball path is mounted above ball height, as on a real machine.

const SPRITES := "res://assets/tables/oklahoma/sprites/"
const DEBRIS := ["chicken", "mailbox", "chair", "tractor", "barn", "cow"]

var view: TableView
var ok: Dictionary
var clock := 0.0
var ef := 0
var wizard := false
var spin := 1.0             # how fast the twister turns right now
var spin_kick := 0.0
var funnel: MeshInstance3D
var funnel_mat: StandardMaterial3D
var lean: Node3D
var cap_parts: Array[MeshInstance3D] = []
var cap_mat: StandardMaterial3D
var glow: MeshInstance3D
var glow_mat: StandardMaterial3D
var storm_light: OmniLight3D
var bolt := 0.0
var debris: Array[Sprite3D] = []
var cow_t := -1.0
var cow_from := Vector3.ZERO
var cow_to := Vector3.ZERO
var ufo: Sprite3D
var ufo_t := 0.0
var ufo_wait := 20.0
var beam_node: Node3D        # pumpjack walking beam
var pump_on := false
var pump_speed := 0.0
var gush: CPUParticles3D
var whale: Node3D
var whale_k := 1.0
var whale_puff := 0.0
var splash: CPUParticles3D
var wagon: Sprite3D
var wagon_step := 0
var wagon_pos := 0.0
var truck: Sprite3D
var truck_step := 0
var truck_pos := 0.0
var bottle: Sprite3D
var board: Label3D
var ball_sprite: Sprite3D
var kick_t := -1.0
var herd := 0.0
var stampede_on := false
var rainbow: MeshInstance3D
var rainbow_mat: StandardMaterial3D
var rainbow_a := 0.0
var after := false
var tint := Color(1, 1, 1)
var lum := 1.0
var tornado_base := Vector3.ZERO
var cap_ball: MeshInstance3D
var cap_home := Vector3.ZERO
var cap_t := 0.0
var fade := 1.0


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	ok = table["ok"]
	_twister()
	_oil()
	_whale()
	_roadside()
	_stadium()
	_rainbow()
	if ok.has("captive"):
		var cp: Array = ok["captive"]
		var sm := SphereMesh.new()
		sm.radius = 0.53
		sm.height = 1.06
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.92, 0.93, 0.96)
		steel.metallic = 1.0
		steel.roughness = 0.12
		cap_home = view.p3(cp[0], cp[1], 0.53)
		cap_ball = MeshInstance3D.new()
		cap_ball.mesh = sm
		cap_ball.material_override = steel
		cap_ball.position = cap_home
		add_child(cap_ball)


func _sprite(name: String, height: float, pos: Vector3, billboard := true) -> Sprite3D:
	var s := Sprite3D.new()
	var tex: Texture2D = load(SPRITES + name + ".png")
	s.texture = tex
	s.pixel_size = height / float(tex.get_height())
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if billboard:
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.position = pos
	add_child(s)
	return s


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


# ------------------------------------------------------------------ the twister
func _twister() -> void:
	var c: Array = ok["tornado"]
	tornado_base = view.p3(c[0], c[1], 0.0)
	# The funnel leans away from the player, so its wide top sits over the closed roof
	# behind the bays and never hides a shot.
	lean = Node3D.new()
	lean.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 1, -0.38), Vector3(0, 0, 1)), tornado_base)
	add_child(lean)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 16
	var segs := 20
	var pts := []
	for i in range(rings + 1):
		var f := float(i) / rings
		var h := 0.9 + 8.6 * f
		var r := 0.42 + 2.9 * pow(f, 1.9) + 0.12 * sin(f * 11.0)
		var row := []
		for j in range(segs + 1):
			var a := TAU * j / segs + f * 2.6          # each ring twisted a little further round
			row.append([Vector3(cos(a) * r, h, sin(a) * r), Vector2(float(j) / segs * 3.0, f * 2.0), f])
		pts.append(row)
	for i in range(rings):
		for j in range(segs):
			for q in [pts[i][j], pts[i + 1][j], pts[i + 1][j + 1], pts[i][j], pts[i + 1][j + 1], pts[i][j + 1]]:
				var f2: float = q[2]
				st.set_color(Color(1.0 - 0.3 * f2, 1.0 - 0.34 * f2, 1.0 - 0.2 * f2, 1.0))
				st.set_uv(q[1])
				st.add_vertex(q[0])
	st.generate_normals()
	funnel_mat = StandardMaterial3D.new()
	funnel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	funnel_mat.vertex_color_use_as_albedo = true
	funnel_mat.albedo_texture = load("res://assets/tables/oklahoma/twister.png")
	funnel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	funnel_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	funnel_mat.uv1_scale = Vector3(1, 1, 1)
	funnel = MeshInstance3D.new()
	funnel.mesh = st.commit()
	funnel.material_override = funnel_mat
	lean.add_child(funnel)
	# cloud cap: a ring of dark puffs that turns with the storm
	cap_mat = StandardMaterial3D.new()
	cap_mat.roughness = 1.0
	cap_mat.emission_enabled = true
	cap_mat.emission = Color(0.12, 0.07, 0.2)
	cap_mat.albedo_color = Color(0.5, 0.38, 0.68, 0.92)
	cap_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var puff := SphereMesh.new()
	puff.radius = 1.5
	puff.height = 2.0
	puff.radial_segments = 10
	puff.rings = 5
	for i in range(9):
		var mi := MeshInstance3D.new()
		mi.mesh = puff
		mi.material_override = cap_mat
		var a := TAU * i / 9.0
		var rr := 2.7 if i < 7 else 0.6
		mi.position = Vector3(cos(a) * rr, 9.7 + 0.35 * sin(i * 2.1), sin(a) * rr)
		mi.scale = Vector3.ONE * (1.0 + 0.25 * sin(i * 1.7))
		funnel.add_child(mi)
		cap_parts.append(mi)
	# the vortex on the floor of the bay and the light inside the funnel
	glow_mat = StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_texture = load("res://assets/art/glow.png")
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_color = Color(0.3, 1.0, 0.25)
	var pm := PlaneMesh.new()
	pm.size = Vector2(4.4, 4.4)
	glow = MeshInstance3D.new()
	glow.mesh = pm
	glow.material_override = glow_mat
	glow.position = tornado_base + Vector3(0, 0.05, 0.6)
	add_child(glow)
	storm_light = OmniLight3D.new()
	storm_light.light_color = Color(0.5, 1.0, 0.4)
	storm_light.omni_range = 9.0
	storm_light.light_energy = 0.6
	storm_light.position = tornado_base + Vector3(0, 2.2, 0.5)
	add_child(storm_light)
	for i in range(DEBRIS.size()):
		var s := _sprite(DEBRIS[i], 1.25 if DEBRIS[i] != "barn" else 1.5, Vector3.ZERO)
		s.visible = false
		debris.append(s)
	ufo = _sprite("ufo", 1.6, Vector3.ZERO)
	ufo.visible = false


func _axis(h: float) -> Vector3:
	## A point on the funnel's leaning centre line, h above the playfield.
	return tornado_base + Vector3(0, h, -0.38 * h)


# ------------------------------------------------------------------ oil
func _oil() -> void:
	var d: Array = ok["derrick"]
	var base := view.p3(d[0] - 0.45, d[1] + 0.55, 0.0)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.07, 0.07, 0.08)
	iron.metallic = 0.6
	iron.roughness = 0.45
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.72, 0.12)
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(0.35, 0.22, 0.0)
	# derrick: four legs leaning in, tied by girts, on a plate held above ball height
	var deck_h := 1.35
	_box(Vector3(1.5, 0.08, 1.5), base + Vector3(0, deck_h, 0), iron)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box(Vector3(0.07, deck_h, 0.07), base + Vector3(sx * 0.68, deck_h * 0.5, sz * 0.68), iron)
			var leg := _box(Vector3(0.09, 4.9, 0.09), base + Vector3(sx * 0.4, deck_h + 2.4, sz * 0.4), iron)
			leg.rotation = Vector3(-sz * 0.105, 0, sx * 0.105)
	for k in range(5):
		var w := 1.22 - 0.24 * k
		var y := deck_h + 0.5 + 0.95 * k
		for sz in [-1, 1]:
			_box(Vector3(w, 0.06, 0.06), base + Vector3(0, y, sz * w * 0.5), gold if k % 2 == 0 else iron)
			_box(Vector3(0.06, 0.06, w), base + Vector3(sz * w * 0.5, y, 0), gold if k % 2 == 0 else iron)
	_box(Vector3(0.34, 0.3, 0.34), base + Vector3(0, deck_h + 4.95, 0), gold)
	# pumpjack, on the same deck level, beside the derrick
	var pj := base + Vector3(1.35, deck_h, 0.25)
	_box(Vector3(1.5, 0.08, 0.6), pj, iron)
	_box(Vector3(0.07, deck_h, 0.07), pj + Vector3(0.6, -deck_h * 0.5, 0), iron)
	for sx in [-1, 1]:
		var a := _box(Vector3(0.09, 1.25, 0.09), pj + Vector3(0.05 + sx * 0.2, 0.6, 0), iron)
		a.rotation.z = sx * 0.3
	beam_node = Node3D.new()
	beam_node.position = pj + Vector3(0.05, 1.2, 0)
	add_child(beam_node)
	_box(Vector3(1.7, 0.13, 0.13), Vector3.ZERO, gold, beam_node)
	_box(Vector3(0.24, 0.5, 0.2), Vector3(-0.85, -0.12, 0), gold, beam_node)      # horse head
	_box(Vector3(0.3, 0.34, 0.24), Vector3(0.78, -0.1, 0), iron, beam_node)       # counterweight
	# the gusher
	gush = CPUParticles3D.new()
	gush.emitting = false
	gush.one_shot = true
	gush.amount = 70
	gush.lifetime = 1.5
	gush.explosiveness = 0.25
	gush.direction = Vector3(0, 1, 0)
	gush.spread = 14.0
	gush.initial_velocity_min = 7.0
	gush.initial_velocity_max = 10.5
	gush.gravity = Vector3(0, -13, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	sm.radial_segments = 6
	sm.rings = 3
	gush.mesh = sm
	var oilm := StandardMaterial3D.new()
	oilm.albedo_color = Color(0.02, 0.02, 0.02)
	oilm.metallic = 0.3
	oilm.roughness = 0.15
	gush.material_override = oilm
	gush.position = base + Vector3(0, deck_h + 4.9, 0)
	add_child(gush)
	# the golden driller, standing guard to the left
	_sprite("driller", 3.0, base + Vector3(-1.75, deck_h + 1.3, 0.3))


func captive_hit() -> void:
	cap_t = 0.35


func set_pump(on: bool, pressure: int) -> void:
	pump_on = on
	pump_speed = (1.6 + 1.3 * pressure) if on else 0.0


func gusher() -> void:
	gush.restart()
	gush.emitting = true


# ------------------------------------------------------------------ whale
func _whale() -> void:
	var c: Array = ok["whale"]
	var ps: PackedScene = load("res://assets/tables/oklahoma/whale.glb")
	whale = Node3D.new()
	whale.position = view.p3(c[0], c[1] - 0.4, 0.0)
	add_child(whale)
	if ps:
		var inst: Node3D = ps.instantiate()
		whale.add_child(inst)
		var box := AABB()
		var first := true
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var bb: AABB = mi.transform * mi.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
			for si in range(mi.mesh.get_surface_count()):
				var m = mi.mesh.surface_get_material(si)
				if m is StandardMaterial3D:
					m.roughness = 0.25
					m.emission_enabled = true
					m.emission_texture = m.albedo_texture
					m.emission_energy_multiplier = 0.35
		whale_k = 3.9 / maxf(box.size.x, 0.001)
		inst.scale = Vector3.ONE * whale_k
		inst.rotation.y = float(ok.get("whale_turn", 0.0))
		inst.position = Vector3(-box.get_center().x * whale_k, -box.position.y * whale_k, -box.get_center().z * whale_k)
	splash = CPUParticles3D.new()
	splash.emitting = false
	splash.one_shot = true
	splash.amount = 36
	splash.lifetime = 0.9
	splash.explosiveness = 0.6
	splash.direction = Vector3(0, 1, 0)
	splash.spread = 30.0
	splash.initial_velocity_min = 4.0
	splash.initial_velocity_max = 7.0
	splash.gravity = Vector3(0, -14, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 6
	sm.rings = 3
	splash.mesh = sm
	var wm := StandardMaterial3D.new()
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.albedo_color = Color(0.6, 0.9, 1.0)
	splash.material_override = wm
	var bh: Array = ok["blowhole"]
	splash.position = view.p3(bh[0], bh[1], 0.3)
	add_child(splash)


func whale_gulp() -> void:
	whale_puff = 1.0


func whale_spit() -> void:
	whale_puff = 0.5
	splash.restart()
	splash.emitting = true


# ------------------------------------------------------------------ roadside and Land Run
func _roadside() -> void:
	# along the left rail: the Route 66 stops. Along the right rail: the wagon's trail.
	bottle = _sprite("bottle", 2.6, view.p3(-8.35, 13.2, 2.5))
	wagon = _sprite("wagon", 1.5, view.p3(7.05, 17.0, 1.9))
	truck = _sprite("truck", 1.25, Vector3.ZERO)


func set_bottle(col: Color) -> void:
	if bottle:
		bottle.modulate = Color(0.55, 0.55, 0.55).lerp(col, 0.75) * 1.5


func set_wagon(step: int) -> void:
	wagon_step = step


func set_chaser(step: int) -> void:
	truck_step = step


# ------------------------------------------------------------------ stadium
func _stadium() -> void:
	var s: Array = ok["stadium"]
	board = Label3D.new()
	board.font = load("res://assets/fonts/PressStart2P.ttf")
	board.font_size = 40
	board.pixel_size = 0.011
	board.modulate = Color(1.0, 0.85, 0.2)
	board.outline_size = 12
	board.outline_modulate = Color(0.05, 0.02, 0.0)
	board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	board.position = view.p3(s[0] + 0.6, s[1] - 1.6, 2.9)
	board.text = "OK 0  YDS 0"
	board.no_depth_test = true
	add_child(board)
	# goalposts over the right orbit, where the extra point is kicked
	var yel := StandardMaterial3D.new()
	yel.albedo_color = Color(1.0, 0.85, 0.1)
	yel.emission_enabled = true
	yel.emission = Color(0.4, 0.3, 0.0)
	var gp := view.p3(7.8, 17.6, 0.0)
	_box(Vector3(0.09, 1.5, 0.09), gp + Vector3(-0.75, 0.75, 0), yel)
	_box(Vector3(1.6, 0.09, 0.09), gp + Vector3(0, 1.5, 0), yel)
	for sx in [-1, 1]:
		_box(Vector3(0.08, 1.9, 0.08), gp + Vector3(sx * 0.75, 2.45, 0), yel)
	ball_sprite = _sprite("football", 0.6, Vector3.ZERO)
	ball_sprite.visible = false


func set_score(t: String) -> void:
	if board:
		board.text = t


func kick() -> void:
	kick_t = 0.0


func set_herd(f: float) -> void:
	herd = clampf(f, 0.0, 1.0)


func set_stampede(on: bool) -> void:
	stampede_on = on
	if not on:
		herd = 0.0


# ------------------------------------------------------------------ sky
func _rainbow() -> void:
	rainbow_mat = StandardMaterial3D.new()
	rainbow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rainbow_mat.albedo_texture = load("res://assets/tables/oklahoma/rainbow.png")
	rainbow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rainbow_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rainbow_mat.albedo_color = Color(1, 1, 1, 0)
	var q := QuadMesh.new()
	q.size = Vector2(15.0, 7.5)
	rainbow = MeshInstance3D.new()
	rainbow.mesh = q
	rainbow.material_override = rainbow_mat
	rainbow.position = view.p3(-0.7, 9.5, 3.9)
	rainbow.visible = false
	add_child(rainbow)


func set_ef(level: int, wiz: bool) -> void:
	ef = level
	wizard = wiz


func set_after_storm(on: bool) -> void:
	after = on


func vortex() -> void:
	spin_kick = 1.0


func lightning() -> void:
	bolt = 0.28
	view.gi_flash = maxf(view.gi_flash, 0.22)


func cow_fly() -> void:
	if cow_t >= 0.0:
		return
	cow_t = 0.0
	cow_from = debris[5].position
	cow_to = view.p3(randf_range(-6.0, 5.0), randf_range(20.0, 27.0), 3.2)


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	var level := 5 if wizard else ef
	# weather: blue morning, storm watch, green warning, purple emergency, and the clearing after
	var want_tint := Color(1, 1, 1)
	var want_lum := 1.0
	match level:
		2:
			want_tint = Color(0.9, 0.94, 1.0)
			want_lum = 0.9
		3:
			want_tint = Color(0.68, 1.0, 0.7)
			want_lum = 0.84
		4:
			want_tint = Color(0.78, 0.62, 1.0)
			want_lum = 0.74
		5:
			want_tint = Color(0.7, 0.55, 1.0)
			want_lum = 0.68
	if after:
		want_tint = Color(1.0, 0.98, 0.9)
		want_lum = 1.08
	tint = tint.lerp(want_tint, minf(1.0, delta * 1.2))
	lum = lerpf(lum, want_lum, minf(1.0, delta * 1.2))
	view.weather_tint = tint
	view.weather_lum = lum
	view.gi_light.light_color = Color(1.0, 0.96, 0.9) * tint
	view.env.ambient_light_color = Color(0.75, 0.78, 0.95) * tint
	# twister
	spin_kick = maxf(0.0, spin_kick - delta * 0.7)
	var want_spin := 0.9 + 0.75 * level + 5.0 * spin_kick
	spin = lerpf(spin, want_spin, minf(1.0, delta * 3.0))
	funnel.rotation.y -= delta * spin * 1.6
	funnel_mat.uv1_offset.y -= delta * (0.25 + 0.12 * level)
	var girth := 0.72 + 0.075 * level + 0.06 * sin(clock * 2.3)
	funnel.scale = Vector3(girth, 1.0, girth)
	lean.transform.basis.y = Vector3(0.1 * sin(clock * 1.3), 1.0, -0.38 + 0.05 * cos(clock * 0.9))
	var top_down := view.view_mode == 1
	fade = move_toward(fade, 0.12 if after else 1.0, delta * 0.6)
	var a := (0.34 if top_down else 0.9) * fade
	funnel_mat.albedo_color = Color(1, 1, 1, a)
	cap_mat.albedo_color = Color(0.6 - 0.085 * level, 0.48 - 0.075 * level, 0.76 - 0.07 * level, a)
	cap_mat.emission = Color(0.12, 0.07, 0.2) * (1.0 - 0.14 * level)
	bolt = maxf(0.0, bolt - delta)
	var flash := 1.0 if (bolt > 0.0 and fmod(bolt * 30.0, 2.0) > 0.8) else 0.0
	var purple := level >= 4
	storm_light.light_color = Color(0.75, 0.5, 1.0) if purple else Color(0.5, 1.0, 0.4)
	storm_light.light_energy = 0.5 + 0.25 * level + 3.0 * flash
	var pulse := 0.55 + 0.25 * sin(clock * (3.0 + level)) + 0.08 * level + flash
	glow_mat.albedo_color = (Color(0.7, 0.4, 1.0) if purple else Color(0.3, 1.0, 0.25)) * pulse
	glow.rotation.y -= delta * spin
	# debris: more of it, faster, as the storm grows. The cow joins at EF2.
	for i in range(debris.size()):
		var s := debris[i]
		var need: int = [0, 1, 1, 2, 3, 2][i]
		s.visible = level >= need
		if not s.visible or (i == 5 and cow_t >= 0.0):
			continue
		var h := 2.6 + 1.05 * i + 0.4 * sin(clock * 1.1 + i)
		var rr := 1.2 + 0.36 * h * girth
		var ang := clock * (0.5 + 0.32 * level) * (1.0 + 0.13 * i) + i * 1.9
		s.position = _axis(h) + Vector3(cos(ang) * rr, 0, sin(ang) * rr * 0.75)
		s.rotation.z = clock * (1.5 + 0.4 * i) if level >= 2 else 0.25 * sin(clock * 2.0 + i)
	if cow_t >= 0.0:
		cow_t += delta
		var cow := debris[5]
		cow.visible = true
		var f := cow_t / 3.2
		if f < 0.5:
			var u := f / 0.5
			cow.position = cow_from.lerp(cow_to, u) + Vector3(0, 3.0 * sin(u * PI), 0)
		else:
			var u2 := (f - 0.5) / 0.5
			cow.position = cow_to.lerp(_axis(7.0), u2) + Vector3(0, 2.0 * sin(u2 * PI), 0)
		cow.rotation.z = cow_t * 5.0
		if f >= 1.0:
			cow_t = -1.0
	# a flying saucer takes an interest in the cow now and then
	if ufo_t > 0.0:
		ufo_t -= delta
		ufo.visible = true
		ufo.position = debris[5].position + Vector3(0.4 * sin(clock * 3.0), 1.7 + 0.2 * sin(clock * 5.0), 0)
		if ufo_t <= 0.0:
			ufo.visible = false
	elif level >= 2:
		ufo_wait -= delta
		if ufo_wait <= 0.0:
			ufo_wait = randf_range(35.0, 70.0)
			ufo_t = 4.5
	# pumpjack
	beam_node.rotation.z = 0.32 * sin(clock * pump_speed) if pump_on else lerpf(beam_node.rotation.z, 0.2, delta * 2.0)
	# whale: puffs up when fed, bobs otherwise
	whale_puff = maxf(0.0, whale_puff - delta * 0.9)
	var p := whale_puff
	var scare := 0.05 * sin(clock * 30.0) if wizard else 0.0
	whale.scale = Vector3(1.0 + 0.22 * p, 1.0 + 0.12 * p + 0.02 * sin(clock * 2.0), 1.0 + 0.1 * p)
	whale.rotation.z = 0.03 * sin(clock * 1.4) + scare
	# wagon along the right rail, truck up the roof toward the storm
	wagon_pos = lerpf(wagon_pos, float(wagon_step) / 5.0, minf(1.0, delta * 2.0))
	var back := -0.25 * (0.5 + 0.5 * sin(clock * 6.0)) if wizard else 0.0
	wagon.position = view.p3(7.05, 17.0 - 6.6 * (wagon_pos + back), 1.9 + 0.06 * sin(clock * 14.0) * (1.0 if absf(wagon_pos - float(wagon_step) / 5.0) > 0.02 else 0.0))
	truck_pos = lerpf(truck_pos, float(truck_step) / 3.0, minf(1.0, delta * 2.0))
	var tk: Array = ok.get("truck", [5.0, 15.5, 1.6, 14.2])
	truck.position = view.p3(lerpf(tk[0], tk[2], truck_pos), lerpf(tk[1], tk[3], truck_pos), 1.85)
	if cap_ball:
		cap_t = maxf(0.0, cap_t - delta)
		cap_ball.position = cap_home + Vector3(0, 0, -0.55 * sin(cap_t / 0.35 * PI))
	# the extra point
	if kick_t >= 0.0:
		kick_t += delta
		ball_sprite.visible = true
		var u3 := kick_t / 1.1
		ball_sprite.position = view.p3(7.8, 24.0 - 9.0 * u3, 1.0 + 5.0 * sin(u3 * PI * 0.8))
		ball_sprite.rotation.z = kick_t * 9.0
		if u3 >= 1.0:
			kick_t = -1.0
			ball_sprite.visible = false
	# bison: the caps shake harder as the herd gets worked up
	var shake := (0.22 if stampede_on else 0.1 * herd)
	for i in range(view.bumper_caps.size()):
		view.bumper_caps[i].rotation.z = shake * sin(clock * (17.0 + 3.0 * i))
		view.bumper_caps[i].rotation.x = shake * 0.6 * cos(clock * (13.0 + 2.0 * i))
	# rainbow after the storm
	rainbow_a = move_toward(rainbow_a, 0.85 if after else 0.0, delta * 0.5)
	rainbow.visible = rainbow_a > 0.01
	rainbow_mat.albedo_color = Color(1, 1, 1, rainbow_a)
