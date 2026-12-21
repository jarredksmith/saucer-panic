class_name SlToys
extends Node3D
## The animated parts of SLINGSHOT: the planet floating over the gravity well (a different one for
## every world), Saturn's rings and Jupiter's moons, the orrery at the top of the table, the orbit
## track, asteroids, the wormholes, Neptune's vortex, the solar flare, the ship that flies past on
## a transfer, and the pool of light that follows the ball at Pluto.

const DIR := "res://assets/tables/slingshot/"
const KEYS := ["earth", "moon", "mercury", "venus", "mars", "belt", "jupiter", "saturn", "uranus", "neptune", "pluto", "deep"]
const SIZE := [1.3, 1.0, 0.95, 1.25, 1.15, 1.05, 1.75, 1.4, 1.35, 1.35, 0.9, 1.2]
const ORB := [Color(0.3, 0.6, 1.0), Color(0.85, 0.85, 0.85), Color(0.8, 0.6, 0.45), Color(1.0, 0.8, 0.3), Color(1.0, 0.4, 0.2),
		Color(0.6, 0.5, 0.4), Color(1.0, 0.6, 0.3), Color(1.0, 0.85, 0.5), Color(0.5, 0.95, 0.95), Color(0.3, 0.5, 1.0),
		Color(0.9, 0.85, 0.8)]

var view: TableView
var sl: Dictionary
var well := Vector3.ZERO
var clock := 0.0
var tint := Color(1, 1, 1)
var want_tint := Color(1, 1, 1)
var lum := 1.0
var want_lum := 1.0
var planet: MeshInstance3D
var globe: MeshInstance3D
var planet_mat: StandardMaterial3D
var planet_key := ""
var next_key := ""
var next_size := 1.3
var next_hue := Color(1, 1, 1)
var size := 1.3
var swap_t := 0.0
var rings: MeshInstance3D
var moons: Array[MeshInstance3D] = []
var moons_left := 0
var track: MeshInstance3D
var track_mat: StandardMaterial3D
var saturn_tracks: Array[MeshInstance3D] = []
var saturn_mats: Array[StandardMaterial3D] = []
var orrery: Node3D
var arms: Array[Node3D] = []
var orbs: Array[MeshInstance3D] = []
var world := 0
var rocks: Array[MeshInstance3D] = []
var worm: Array[MeshInstance3D] = []
var worm_on := false
var vortex: MeshInstance3D
var flare: MeshInstance3D
var flare_t := 0.0
var ship: Sprite3D
var ship_t := 0.0
var dark: MeshInstance3D
var dark_mat: ShaderMaterial
var dark_on := false
var dark_a := 0.0
var spin := 0.4

const DARK_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled;
uniform vec2 spot = vec2(0.0, 20.0);
uniform float radius = 7.0;
uniform float strength = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = distance(wp.xz, spot);
	ALBEDO = vec3(0.0, 0.0, 0.02);
	ALPHA = strength * smoothstep(radius * 0.45, radius, d);
}"""


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	sl = table["sl"]
	well = view.p3(sl["well"][0], sl["well"][1], 0.0)
	while view.drop_down.size() < view.drop_nodes.size():
		view.drop_down.append(false)
	_planet()
	_orrery()
	_extras()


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


func _tex_mat(path: String, emit := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var t: Texture2D = load(path)
	m.albedo_texture = t
	m.roughness = 0.7
	m.emission_enabled = true
	m.emission_texture = t
	m.emission_energy_multiplier = emit
	return m


func _glow(col: Color, size_: float) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = load("res://assets/art/glow.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var pm := PlaneMesh.new()
	pm.size = Vector2(size_, size_)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = m
	mi.visible = false
	add_child(mi)
	return mi


func _torus(r: float, thick: float, col: Color) -> Array:
	var tm := TorusMesh.new()
	tm.inner_radius = r - thick
	tm.outer_radius = r + thick
	tm.rings = 40
	tm.ring_segments = 6
	var m := _mat(col, 1.6)
	var mi := MeshInstance3D.new()
	mi.mesh = tm
	mi.material_override = m
	mi.position = well + Vector3(0, 0.12, 0)
	mi.visible = false
	add_child(mi)
	return [mi, m]


# ------------------------------------------------------------------ the planet over the well
func _planet() -> void:
	planet_mat = _tex_mat(DIR + "planets/earth.jpg")
	planet_key = "earth"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 32
	sm.rings = 16
	# the axis leans away from the player so the bands and continents face the camera
	planet = MeshInstance3D.new()
	planet.position = well + Vector3(0, 2.3, 0)
	planet.scale = Vector3.ONE * size
	planet.rotation = Vector3(-0.85, 0, 0.2)
	add_child(planet)
	globe = MeshInstance3D.new()
	globe.mesh = sm
	globe.material_override = planet_mat
	planet.add_child(globe)
	var rm := StandardMaterial3D.new()
	rm.albedo_texture = load(DIR + "planets/rings.png")
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.4, 6.4)
	rings = MeshInstance3D.new()
	rings.mesh = pm
	rings.material_override = rm
	rings.position = well + Vector3(0, 2.3, 0)
	rings.rotation = Vector3(0.5, 0, 0.25)
	rings.visible = false
	add_child(rings)
	var moon_cols := [Color(1.0, 0.85, 0.3), Color(0.9, 0.9, 0.95), Color(0.75, 0.65, 0.55), Color(0.55, 0.5, 0.5)]
	for i in range(4):
		var m := _ball(0.26, well, _mat(moon_cols[i], 0.7))
		m.visible = false
		moons.append(m)
	var tr := _torus(2.4, 0.045, Color(0.6, 0.9, 1.0))
	track = tr[0]
	track_mat = tr[1]
	for i in range(3):
		var st := _torus(1.7 + 0.65 * i, 0.05, Color(1.0, 0.85, 0.4))
		saturn_tracks.append(st[0])
		saturn_mats.append(st[1])


func set_world(i: int, hue := Color(1, 1, 1)) -> void:
	## Swap the planet: the old one sinks into the well and the new one rises out of it.
	world = i
	next_key = KEYS[i]
	next_size = SIZE[i]
	next_hue = hue
	if next_key != planet_key or hue != planet_mat.albedo_color:
		swap_t = 1.6


func set_moons(n: int) -> void:
	moons_left = n


func set_orbit(on: bool, r := 2.4, hot := false) -> void:
	track.visible = on
	if on:
		var k := r / 2.4
		track.scale = Vector3(k, 1, k)
		var col := Color(1.0, 0.5, 0.15) if hot else Color(0.6, 0.9, 1.0)
		if track_mat.albedo_color != col:
			track_mat.albedo_color = col
			track_mat.emission = col


func set_rings(lit: Array, show: bool) -> void:
	for i in range(3):
		saturn_tracks[i].visible = show
		var e := 2.4 if lit[i] else 0.35
		if saturn_mats[i].emission_energy_multiplier != e:
			saturn_mats[i].emission_energy_multiplier = e


# ------------------------------------------------------------------ the orrery
func _orrery() -> void:
	var o: Array = sl["orrery"]
	orrery = Node3D.new()
	orrery.position = view.p3(o[0], o[1], 4.3)
	orrery.scale = Vector3.ONE * 0.8
	orrery.rotation.x = 0.75
	add_child(orrery)
	var sun := _ball(0.5, Vector3.ZERO, _tex_mat(DIR + "planets/sun.jpg", 1.8), orrery)
	sun.name = "sun"
	var brass := _mat(Color(0.85, 0.65, 0.25), 0.15, 0.9, 0.3)
	for i in range(11):
		var arm := Node3D.new()
		arm.rotation.y = i * 1.9
		orrery.add_child(arm)
		var r := 0.85 + 0.27 * i
		_box(Vector3(r, 0.03, 0.03), Vector3(r * 0.5, 0, 0), brass, arm)
		var orb := _ball(0.1 + 0.035 * [3, 1, 1, 3, 2, 1, 6, 5, 4, 4, 1][i], Vector3(r, 0, 0), _mat(ORB[i], 0.9), arm)
		arms.append(arm)
		orbs.append(orb)


# ------------------------------------------------------------------ everything else
func _extras() -> void:
	var rock_mat := _mat(Color(0.55, 0.42, 0.32), 0.12, 0.0, 0.9)
	for r in sl["rocks"]:
		var sm := SphereMesh.new()
		sm.radius = 0.62
		sm.height = 1.0
		sm.radial_segments = 7
		sm.rings = 4
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = rock_mat
		mi.position = view.p3(r[0], r[1], 0.45)
		mi.rotation = Vector3(randf() * 3.0, randf() * 3.0, 0)
		mi.visible = false
		add_child(mi)
		rocks.append(mi)
	for p in [[-9.3, 17.8], [7.65, 17.8], sl["worm_out_l"], sl["worm_out_r"]]:
		var w := _glow(Color(0.75, 0.35, 1.0, 0.95), 2.2)
		w.position = view.p3(p[0], p[1], 0.08)
		worm.append(w)
	vortex = _glow(Color(0.25, 0.45, 1.0, 1.0), 5.0)
	flare = _glow(Color(1.0, 0.55, 0.1, 0.9), 30.0)
	flare.scale = Vector3(1.0, 1.0, 0.16)
	ship = Sprite3D.new()
	var tex: Texture2D = load(DIR + "sprites/ship.png")
	ship.texture = tex
	ship.pixel_size = 5.5 / float(tex.get_width())
	ship.shaded = false
	ship.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	ship.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ship.visible = false
	add_child(ship)
	dark_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DARK_SHADER
	dark_mat.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 60)
	dark = MeshInstance3D.new()
	dark.mesh = pm
	dark.material_override = dark_mat
	dark.position = view.p3(-0.7, 20.0, 4.4)
	dark.visible = false
	add_child(dark)


func set_rock(i: int, on: bool) -> void:
	rocks[i].visible = on


func set_wormholes(on: bool) -> void:
	worm_on = on
	for w in worm:
		w.visible = on


func set_vortex(on: bool, x := 0.0, y := 0.0) -> void:
	vortex.visible = on
	if on:
		vortex.position = view.p3(x, y, 0.1)


func solar_flare() -> void:
	flare_t = 1.3
	view.flash()


func fly_ship() -> void:
	ship_t = 2.0


func set_dark(on: bool, x := 0.0, y := 20.0) -> void:
	dark_on = on
	if on:
		var p := view.p3(x, y, 0.0)
		dark_mat.set_shader_parameter("spot", Vector2(p.x, p.z))


func set_mood(col: Color, brightness := 1.0, speed := 0.4) -> void:
	want_tint = col
	want_lum = brightness
	spin = speed


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	tint = tint.lerp(want_tint, minf(1.0, delta * 2.5))
	lum = lerpf(lum, want_lum, minf(1.0, delta * 2.0))
	view.weather_tint = tint
	view.weather_lum = lum
	view.gi_light.light_color = Color(1.0, 0.97, 0.94) * tint
	view.env.ambient_light_color = Color(0.78, 0.8, 0.95) * tint
	# the planet turns, and swaps by sinking into the well and rising again
	globe.rotation.y += delta * spin
	var k := 1.0
	if swap_t > 0.0:
		swap_t -= delta
		if swap_t < 0.8 and planet_key != next_key or (swap_t < 0.8 and planet_mat.albedo_color != next_hue):
			planet_key = next_key
			var t: Texture2D = load(DIR + "planets/" + planet_key + ".jpg")
			planet_mat.albedo_texture = t
			planet_mat.emission_texture = t
			planet_mat.albedo_color = next_hue
			size = next_size
		k = absf(swap_t - 0.8) / 0.8
	planet.scale = Vector3.ONE * size * maxf(k, 0.02)
	planet.position = well + Vector3(0, 2.3 - (1.0 - k) * 2.6 + sin(clock * 1.3) * 0.08, 0)
	rings.visible = planet_key == "saturn" and k > 0.3
	rings.scale = Vector3.ONE * k
	rings.position = planet.position
	for i in range(4):
		moons[i].visible = planet_key == "jupiter" and i < moons_left and k > 0.5
		if moons[i].visible:
			var a := clock * (1.6 - 0.3 * i) + i * 1.7
			var r := 2.3 + 0.4 * i
			moons[i].position = planet.position + Vector3(cos(a) * r, sin(a) * 0.35, sin(a) * r * 0.55)
	# orrery: every arm at its own speed; the world you are at pulses
	for i in range(arms.size()):
		arms[i].rotation.y += delta * (1.5 / (1.0 + 0.45 * i)) * (1.0 + spin)
		var s := 1.0 + (0.45 + 0.45 * sin(clock * 6.0) if i == world else 0.0)
		orbs[i].scale = Vector3.ONE * s
	if worm_on:
		for i in range(worm.size()):
			worm[i].rotation.y += delta * (3.0 if i % 2 == 0 else -3.0)
			var s2 := 1.0 + 0.15 * sin(clock * 5.0 + i)
			worm[i].scale = Vector3(s2, 1, s2)
	if vortex.visible:
		vortex.rotation.y -= delta * 4.0
	# solar flare: a band of light that sweeps up the table
	if flare_t > 0.0:
		flare_t -= delta
		flare.visible = flare_t > 0.0
		flare.position = view.p3(-0.7, 36.0 - (1.3 - flare_t) / 1.3 * 38.0, 0.3)
	# the ship crosses the table on a transfer
	if ship_t > 0.0:
		ship_t -= delta
		ship.visible = ship_t > 0.0
		var f := 1.0 - ship_t / 2.0
		ship.position = view.p3(-13.0 + 27.0 * f, 24.0 - 14.0 * f, 4.5 + 2.0 * sin(f * PI))
	dark_a = move_toward(dark_a, 0.82 if dark_on else 0.0, delta * 1.5)
	dark.visible = dark_a > 0.01
	if dark.visible:
		dark_mat.set_shader_parameter("strength", dark_a)
