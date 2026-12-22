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
var lamp_shown: PackedFloat32Array = []
var lamp_mode := PackedByteArray()     # 0 off, 1 on, 2 blink, 3 fast blink
var lamp_flash := PackedFloat32Array()
var lamp_mm: MultiMesh
var clock := 0.0

var ball_nodes: Array[MeshInstance3D] = []
var shadow_nodes: Array[MeshInstance3D] = []
var flipper_nodes: Array[Node3D] = []
var bumper_caps: Array[Node3D] = []
var bumper_glows: Array[MeshInstance3D] = []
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
var theme: Dictionary = {}
var env: Environment
var pf_mat: StandardMaterial3D
var view_mode := 0
# Baked scenery. The parts of the table that never move (playfield, walls, rails, posts,
# cabinet, ramps) are drawn once, fully lit and smoothed, into a picture. From then on each of
# them just shows its own patch of that picture, which costs a fraction of lighting them every
# frame and looks smoother. Moving parts are still drawn live and are hidden correctly behind
# the scenery, because the scenery's shapes are still there.
var bake_on := true
var baking := false
var static_parts: Array = []      # [node, its own material]
var bake_mat: ShaderMaterial
var bake_vp: SubViewport
var bake_cam: Camera3D
var bake_serial := 0
var bake_ss := 2
var calm := true              # no ball is moving, so a short pause would not be noticed
var movers := {}
var unhidden: Array = []
var sparked: Array = []
var found: Array = []         # parts taken for scenery that turned out to move
var hold_bake := false        # the first picture is taken by get_ready() instead
const BAKE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D bake : source_color, filter_linear;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
void fragment() {
	vec3 c = texture(bake, SCREEN_UV).rgb;
	ALBEDO = c * tint + c * flash;
}
"""
var nomodels := false   # test switch: hide the imported 3D models to measure what they cost
var lite := false       # test switch: no sky reflections and plain texture filtering
var compact := false    # no score panel on screen: frame the table to use the full height
var toy_kind := "saucer"
var toy_sign: MeshInstance3D
var toy_sign_mat: StandardMaterial3D
var blackout := false
var dark := 0.0            # 0 = lights on, 1 = lights out
var flicker := 0.0
var flicker_wait := 4.0
var mover_node: Node3D
var mover_hit_t := 0.0
var ball_glows: Array[MeshInstance3D] = []
var glow_col := Color(1.0, 0.5, 0.1)
var ok_toys: OkToys           # the Oklahoma table's animated models
var lr_toys: LrToys           # The Last Resort's animated models
var da_toys: DaToys           # Dead Air's animated models
var bm_toys: BmToys           # Bad Medicine's animated models
var sl_toys: SlToys           # Slingshot's animated models
var ff_toys: FfToys           # Founding Fathers' animated models
var bc_toys: BcToys           # Between the Cushions' animated models
var ball_k := 1.0
var ball_mat: ShaderMaterial
# A polished steel ball. The lower half mirrors the artwork it is rolling over, the upper half
# mirrors the room. It is two texture reads, less work than the standard lit metal it replaces.
const BALL_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform sampler2D field : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D room : source_color, filter_linear, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float flash = 0.0;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 v = normalize(mat3(INV_VIEW_MATRIX) * -VIEW);
	vec3 d = reflect(v, n);
	// the room, wrapped round the ball, greyed towards steel
	vec2 ruv = vec2(atan(d.x, -d.z) * 0.15915494 + 0.5, acos(clamp(d.y, -1.0, 1.0)) * 0.31830989);
	vec3 c = textureLod(room, ruv, 0.0).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.5) * 0.9 + vec3(0.10, 0.11, 0.13);
	c *= 0.45 + 0.75 * smoothstep(0.0, 0.9, d.y);
	// the table under it: follow the reflection down to the playfield
	float down = smoothstep(0.05, -0.10, d.y);
	if (down > 0.0) {
		vec2 hit = wp.xz + d.xz * (max(wp.y, 0.0) / max(-d.y, 0.08));
		vec2 uv = vec2((hit.x + 10.0) / 20.0, hit.y / 40.0);
		vec3 art = textureLod(field, uv, 2.5).rgb;
		float near = smoothstep(0.05, 0.75, wp.y);         // darker where the ball meets the table
		c = mix(c, art * (0.18 + 0.42 * near) + vec3(0.02), down);
	}
	// a dark horizon line is what makes a small round thing read as polished steel
	c *= 1.0 - 0.6 * exp(-pow(d.y * 7.0, 2.0));
	// the lamp over the table
	float lamp = max(dot(d, normalize(vec3(-0.25, 0.9, 0.35))), 0.0);
	c += vec3(1.0, 0.98, 0.93) * (pow(lamp, 60.0) * 0.8 + pow(lamp, 7.0) * 0.16);
	ALBEDO = c * tint + c * flash;
}
"""
var flip_len: Array[float] = []
var weather_tint := Color(1, 1, 1)
var weather_lum := 1.0


func p3(x: float, y: float, h: float = 0.0) -> Vector3:
	return Vector3(x, h, y)


func build(t: Dictionary, fancy: bool) -> void:
	table = t
	theme = t.get("theme", {})
	toy_kind = theme.get("toy", "saucer")
	glow_col = _tc("bumper_glow", Color(1.0, 0.5, 0.1))
	_environment(fancy)
	var n0 := get_child_count()
	_playfield()
	_walls()
	_cabinet()
	var n1 := get_child_count()
	_bumpers()
	_targets()
	_slings()
	_flippers()
	var n2 := get_child_count()
	_ramps()
	var n3 := get_child_count()
	for i in range(n0, n3):
		if i < n1 or i >= n2:
			_collect_static(get_child(i))
	_saucer()
	_lamps()
	_balls()
	_misc()
	if lite:
		_cheapen(self)
	_slim(self)
	_watch_setup.call_deferred()
	if not hold_bake:
		bake.call_deferred()


func _collect_static(node: Node) -> void:
	if node == plunger:
		return
	if node is GeometryInstance3D:
		static_parts.append([node, node.material_override])
	for c in node.get_children():
		_collect_static(c)


func _own_material(node: GeometryInstance3D, own: Material) -> Material:
	if own:
		return own
	if node is MeshInstance3D and node.mesh and node.mesh.get_surface_count() > 0:
		return node.mesh.surface_get_material(0)
	if node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
		return node.multimesh.mesh.surface_get_material(0)
	return null


func _see_through(node: GeometryInstance3D, own: Material) -> bool:
	var m := _own_material(node, own)
	return m is BaseMaterial3D and (m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX)


# ---- finding more scenery by watching
# Anything else that is solid and has not moved or changed colour since the table was built is
# treated as scenery too. If one of those ever does change, it goes back to being drawn live for
# good and the picture is retaken without it.
const WATCH_SECS := 2.5
const L_SCENERY := 2          # render layer the picture camera looks at
var watched: Array = []       # [node, own material, state, transform, visible, colour, glow]  state: 0 watching, 1 scenery, 2 live
var watch_t := 0.0
var watch_i := 0
var bake_due := -1.0


func _watch_setup() -> void:
	var known := {}
	for e in static_parts:
		known[e[0]] = true
	var moving := {}
	for group in [ball_nodes, shadow_nodes, flipper_nodes, stand_nodes.values(), sling_nodes.values(), bumper_caps, bumper_glows, drop_nodes, ball_glows,
			[spinner, plunger, saucer, beam, mover_node, toy_sign]]:
		for n in group:
			if n:
				moving[n] = true
	watched = []
	movers = _known_movers(String(table.get("id", "saucer")))
	_watch_collect(self, known, moving)
	watch_t = 0.0


func _watch_collect(node: Node, known: Dictionary, moving: Dictionary) -> void:
	if moving.has(node) or node == bake_vp:
		return
	if movers.has(_key(node)):
		for c in node.get_children():
			_watch_collect(c, known, moving)
		return
	if node is MeshInstance3D and not known.has(node) and node.skin == null and node.is_visible_in_tree():
		var m := _own_material(node, node.material_override)
		if m is BaseMaterial3D and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.blend_mode == BaseMaterial3D.BLEND_MODE_MIX:
			var all_plain := true
			for si in range(node.mesh.get_surface_count() if node.mesh else 0):
				var sm = node.get_active_material(si)
				if not (sm is BaseMaterial3D) or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					all_plain = false
			if all_plain:
				watched.append([node, node.material_override, 0, node.global_transform, true, m.albedo_color, m.emission * m.emission_energy_multiplier, m])
	for c in node.get_children():
		_watch_collect(c, known, moving)


func _key(node: Node) -> String:
	## A part's place in the table, which is the same every time the table is built.
	var out := ""
	while node != null and node != self:
		out = "%d/%s" % [node.get_index(), out]
		node = node.get_parent()
	return out


static func _known_movers(id: String) -> Dictionary:
	## Toy parts that stand still at first and move later. tools/find_movers.py finds them by
	## playing every table, so the game never has to find out in the middle of a ball.
	var out := {}
	var all = JSON.parse_string(FileAccess.get_file_as_string("res://assets/movers.json")) if FileAccess.file_exists("res://assets/movers.json") else null
	if all is Dictionary:
		for k in all.get(id, []):
			out[k] = true
	return out


func _changed(e: Array) -> bool:
	var node: MeshInstance3D = e[0]
	if node.global_transform != e[3] or not node.is_visible_in_tree():
		return true
	var m: BaseMaterial3D = e[7]
	return m.albedo_color != e[5] or m.emission * m.emission_energy_multiplier != e[6]


func _watch(delta: float) -> void:
	if not bake_on or watched.is_empty():
		return
	watch_t += delta
	var promote := watch_t >= WATCH_SECS and watch_t - delta < WATCH_SECS
	var n := watched.size()
	var count := n if promote else mini(16, n)
	for k in range(count):
		watch_i = (watch_i + 1) % n
		var e: Array = watched[watch_i]
		if e[2] == 2 or not is_instance_valid(e[0]):
			continue
		if _changed(e):
			if e[2] == 1:
				found.append(_key(e[0]))
				e[0].material_override = e[1]
				e[0].layers = 1
				bake_due = 0.25 if bake_due < 0.0 else bake_due
			e[2] = 2
	if promote:
		var any := false
		for e in watched:
			if e[2] == 0 and is_instance_valid(e[0]):
				e[2] = 1
				any = true
		if any:
			bake_due = 0.0
		var counts := [0, 0, 0]
		for e in watched:
			counts[e[2]] += 1
		print("scenery: %d fixed parts, %d more found by watching, %d left live" % [static_parts.size(), counts[1], counts[2]])
	if bake_due >= 0.0:
		bake_due -= delta
		# never retake the picture while the lights are out: it needs them at their normal level
		# nor while a ball is moving, because retaking it holds up the screen for a moment
		if bake_due < 0.0 and (not calm or dark > 0.05 or flicker > 0.05 or baking):
			bake_due = 0.1
		elif bake_due < 0.0:
			bake()


func get_ready(phys: PinPhysics) -> void:
	## Behind the title: lets a few seconds pass for the toys, to see which parts never move, so
	## the one picture of the scenery has everything in it and none is taken once play begins.
	hold_bake = false
	for i in range(32):
		update(phys, 0.1, 0.0)
	if not baking and bake_serial == 0:
		bake()


func show_hidden(on: bool) -> void:
	## Draws, once, every part that starts out hidden (glows, sparks, props). The first time a
	## material is drawn the graphics chip has to prepare for it, and that is a pause; done here,
	## behind the title, it does not happen when the part first appears in play.
	if on:
		unhidden.clear()
		_unhide(self)
	else:
		for n in unhidden:
			if is_instance_valid(n):
				n.visible = false
		for p in sparked:
			if is_instance_valid(p):
				p.restart()               # clears what it threw out
				p.emitting = false
		unhidden.clear()
		sparked.clear()


func _unhide(node: Node) -> void:
	if node == bake_vp:
		return
	if node is Node3D and not node.visible:
		node.visible = true
		unhidden.append(node)
	if node is CPUParticles3D and not node.emitting:
		node.emitting = true
		sparked.append(node)
	for c in node.get_children():
		_unhide(c)


func settled() -> bool:
	## The scenery has been found and its picture taken, and the table has been on screen a moment.
	return watch_t > WATCH_SECS + 1.0 and not baking and bake_due < 0.0


func small_picture(msaa: Viewport.MSAA) -> SubViewport:
	## A tiny second view of the table, for getting the graphics chip ready cheaply.
	var v := SubViewport.new()
	v.size = Vector2i(64, 110)
	v.msaa_3d = msaa
	v.world_3d = get_viewport().find_world_3d()
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Camera3D.new()
	v.add_child(c)
	add_child(v)
	c.global_transform = cam.global_transform
	c.projection = cam.projection
	c.fov = cam.fov
	c.size = cam.size
	c.near = cam.near
	c.far = cam.far
	c.keep_aspect = cam.keep_aspect
	c.current = true
	return v


func bake() -> void:
	## Takes the picture of the scenery. Called after building, and again whenever the camera,
	## the picture size or the list of scenery changes. Nothing is hidden while it happens: the
	## picture camera only looks at the scenery layer.
	if not bake_on or hold_bake or not is_inside_tree():
		return
	bake_serial += 1
	var mine := bake_serial
	baking = true
	var scenery: Array = []
	for e in static_parts:
		scenery.append(e)
	for e in watched:
		if e[2] == 1 and is_instance_valid(e[0]):
			scenery.append(e)
	for e in scenery:
		e[0].material_override = e[1]
		e[0].visible = true
		e[0].layers = 1 | L_SCENERY
	var live := get_viewport()
	if bake_vp == null:
		bake_vp = SubViewport.new()
		bake_vp.world_3d = live.find_world_3d()
		bake_cam = Camera3D.new()
		bake_cam.cull_mask = L_SCENERY
		bake_vp.add_child(bake_cam)
		add_child(bake_vp)
	# Where there is memory for it (not on a Pi, see main.gd) it is drawn at twice the size: each screen pixel then reads the middle of a block of four, which
	# smooths the artwork, the lettering and the chrome highlights as well as the edges.
	bake_vp.size = live.size * bake_ss
	bake_vp.msaa_3d = Viewport.MSAA_2X if bake_ss > 1 else Viewport.MSAA_4X
	bake_cam.global_transform = cam.global_transform
	bake_cam.projection = cam.projection
	bake_cam.fov = cam.fov
	bake_cam.size = cam.size
	bake_cam.near = cam.near
	bake_cam.far = cam.far
	bake_cam.keep_aspect = cam.keep_aspect
	bake_cam.current = true
	bake_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or mine != bake_serial:
		return
	# The picture stays where it was drawn. Copying it to main memory and back made the game
	# hitch whenever it was retaken. The smoothing buffers are not needed again, so they go.
	bake_vp.msaa_3d = Viewport.MSAA_DISABLED
	if bake_mat == null:
		bake_mat = ShaderMaterial.new()
		var sh := Shaders.from(BAKE_SHADER)
		bake_mat.shader = sh
	bake_mat.set_shader_parameter("bake", bake_vp.get_texture())
	for e in scenery:
		if not is_instance_valid(e[0]) or (e.size() > 2 and e[2] != 1):
			continue
		if _see_through(e[0], e[1]):
			e[0].visible = false          # its colour is already in the picture behind it
		else:
			e[0].material_override = bake_mat
	baking = false


func _slim(node: Node) -> void:
	## Keeps the triangle count down, which is what a Raspberry Pi 4 runs out of first. Any ball
	## or cylinder left at Godot's default detail (4,000 triangles for one sphere) is brought
	## down to what its size on screen can show.
	if nomodels and node is Node3D and node.scene_file_path != "":
		node.visible = false
		return
	var meshes: Array = []
	if node is MeshInstance3D and node.mesh:
		meshes.append(node.mesh)
	elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
		meshes.append(node.multimesh.mesh)
	for m in meshes:
		if m is SphereMesh and m.radial_segments > 32:
			m.radial_segments = 20
			m.rings = 10
		elif m is CylinderMesh and m.radial_segments > 24:
			m.radial_segments = 16
			m.rings = 1
		elif m is CapsuleMesh and m.radial_segments > 24:
			m.radial_segments = 16
			m.rings = 4
	for c in node.get_children():
		_slim(c)


func _cheapen(node: Node) -> void:
	## Test switch: light every material once per corner instead of once per pixel.
	if node is MeshInstance3D and node.mesh:
		for si in range(node.mesh.get_surface_count()):
			var m = node.get_active_material(si)
			if m is BaseMaterial3D and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	for c in node.get_children():
		_cheapen(c)


# ------------------------------------------------------------------ helpers
func _tc(key: String, fallback: Color) -> Color:
	var v = theme.get(key, null)
	if v is Array and v.size() >= 3:
		return Color(v[0], v[1], v[2])
	return fallback


func _tex(key: String, fallback: String) -> Texture2D:
	return load(String(theme.get(key, fallback)))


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


func _tube(st: SurfaceTool, pts: PackedVector3Array, radius: float, sides := 6) -> void:
	## A round rail along a polyline, with smooth normals so it catches highlights.
	var n := pts.size()
	if n < 2:
		return
	var rings: Array = []
	for i in range(n):
		var t := (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
		var ref := Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
		var n1 := t.cross(ref).normalized()
		var n2 := t.cross(n1).normalized()
		var ring: Array = []
		for j in range(sides):
			var a := TAU * j / sides
			ring.append(n1 * cos(a) + n2 * sin(a))
		rings.append(ring)
	for i in range(n - 1):
		for j in range(sides):
			var k := (j + 1) % sides
			var q := [[i, j], [i + 1, j], [i + 1, k], [i, j], [i + 1, k], [i, k]]
			for e in q:
				var nrm: Vector3 = rings[e[0]][e[1]]
				st.set_normal(nrm)
				st.add_vertex(pts[e[0]] + nrm * radius)


func _chrome() -> StandardMaterial3D:
	return _two_sided(_mat(Color(1.0, 1.0, 1.0), 1.0, 0.1))


func _two_sided(m: StandardMaterial3D) -> StandardMaterial3D:
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ------------------------------------------------------------------ scene
func _environment(fancy: bool) -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.03)
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = _tex("env", "res://assets/art/env.jpg")
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.95)
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if lite:
		env.sky = null
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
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
	gi_light.layers = 1 | L_SCENERY       # so it also lights the picture taken of the scenery
	add_child(gi_light)

	cam = Camera3D.new()
	cam.near = 1.0
	cam.far = 250.0
	add_child(cam)
	cam.current = true
	set_view(view_mode)


const VIEW_NAMES := ["CLASSIC VIEW", "TOP-DOWN VIEW", "PLAYER VIEW"]


func set_view(mode: int) -> void:
	## 0 classic tilt, 1 straight down with the whole table edge to edge, 2 low player's-eye view
	view_mode = posmod(mode, 3)
	match view_mode:
		0:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 31.8 if compact else 33.0
			cam.position = Vector3(0.0, 58.0, 57.0)
			cam.look_at(Vector3(0.0, 0.0, 20.4 if compact else 21.3), Vector3.UP)
		1:
			cam.projection = Camera3D.PROJECTION_ORTHOGONAL
			cam.size = 42.0 if compact else 43.6
			cam.position = Vector3(0.0, 90.0, 20.5 if compact else 18.3)
			cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		2:
			cam.projection = Camera3D.PROJECTION_PERSPECTIVE
			cam.fov = 43.0 if compact else 44.0
			cam.position = Vector3(0.0, 30.0, 61.0)
			cam.look_at(Vector3(0.0, 0.0, 17.6 if compact else 15.0), Vector3.UP)
	bake.call_deferred()


func _playfield() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 40)
	pf_mat = _unshaded(Color(1, 1, 1), _tex("playfield", "res://assets/art/playfield.jpg"))
	# seen at a slant, so it needs mipmaps and anisotropic filtering to stay sharp without shimmering
	pf_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if lite else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_add(pm, pf_mat, Vector3(0, 0, 20))


func _walls() -> void:
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rubber := SurfaceTool.new()
	rubber.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in table["segs"]:
		if int(s["vis"]) == 0:
			continue
		var k: String = s["k"]
		if k.begins_with("drop") or k.begins_with("stand"):
			continue
		var a := Vector2(s["a"][0], s["a"][1])
		var b := Vector2(s["b"][0], s["b"][1])
		var d := (b - a).normalized()
		var h := float(s["h"])
		if k == "gate":
			_tube(rails, PackedVector3Array([p3(a.x, a.y, 0.8), p3(b.x, b.y, 0.8)]), 0.045, 5)
		elif k == "rubber" or k.begins_with("sling"):
			_tube(rubber, PackedVector3Array([p3(a.x, a.y, 0.42), p3(b.x, b.y, 0.42)]), 0.16, 8)
		else:
			# a steel blade with a polished rail along its top edge
			_wall_box(blades, a, b, h - 0.1, 0.14)
			var a2 := a - d * 0.08
			var b2 := b + d * 0.08
			_tube(rails, PackedVector3Array([p3(a2.x, a2.y, h - 0.05), p3(b2.x, b2.y, h - 0.05)]), 0.17, 6)
	_add(blades.commit(), _two_sided(_mat(Color(0.8, 0.82, 0.88), 0.9, 0.3)))
	_add(rails.commit(), _chrome())
	var rub := _tc("rubber", Color(0.9, 0.08, 0.07))
	_add(rubber.commit(), _two_sided(_mat(rub, 0.0, 0.55, rub * 0.22)))

	# posts: a chrome pin wearing a rubber ring, two MultiMeshes in total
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
	var cap := SphereMesh.new()
	cap.radius = 1.0
	cap.height = 2.0
	cap.radial_segments = 10
	cap.rings = 4
	var parts := [
		[cm, _mat(rub, 0.0, 0.5, rub * 0.25), 1.0, 0.42, 0.4],
		[cm, _chrome(), 0.6, 1.0, 0.5],
		[cap, _chrome(), 0.62, 0.3, 1.0],
	]
	for part in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = posts.size()
		for i in range(posts.size()):
			var c = posts[i]
			var r: float = float(c["r"]) * float(part[2])
			var bs := Basis.IDENTITY.scaled(Vector3(r, part[3], r))
			mm.set_instance_transform(i, Transform3D(bs, p3(c["c"][0], c["c"][1], part[4])))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = part[1]
		add_child(mmi)


func _cabinet() -> void:
	var wood := _mat(Color(0.05, 0.05, 0.09), 0.2, 0.5)
	var rail := BoxMesh.new()
	rail.size = Vector3(0.9, 2.0, 42.0)
	_add(rail, wood, Vector3(-10.45, 1.0, 20.0))
	_add(rail, wood, Vector3(10.45, 1.0, 20.0))
	var trims := SurfaceTool.new()
	trims.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [-10.05, 10.05]:
		_tube(trims, PackedVector3Array([Vector3(x, 2.05, -1.0), Vector3(x, 2.05, 41.0)]), 0.16, 8)
	_add(trims.commit(), _two_sided(_mat(_tc("trim", Color(1.0, 0.82, 0.35)), 1.0, 0.12)))

	# printed plastics over the corners outside the top arch
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hgt := 1.06
	for side in [-1.0, 1.0]:
		var corner := Vector2(10.0 * side, 0.0)
		var prev := Vector2(10.0 * side, 10.0)
		for i in range(1, 13):
			var ang := deg_to_rad(90.0 * i / 12.0)
			var cur := Vector2(10.0 * cos(ang) * side, 10.0 - 10.0 * sin(ang))
			for v in [corner, prev, cur]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(absf(v.x) / 10.0 * 0.9 + 0.05, v.y / 10.0 * 0.9 + 0.05))
				st.add_vertex(p3(v.x, v.y, hgt))
			prev = cur
	var cmat := _two_sided(_mat(Color(1, 1, 1), 0.0, 0.25))
	var ctex: Texture2D = _tex("corner", "res://assets/art/corner.jpg")
	cmat.albedo_texture = ctex
	cmat.emission_enabled = true
	cmat.emission_texture = ctex
	cmat.emission_energy_multiplier = 0.55
	_add(st.commit(), cmat)

	# back wall art
	var q := QuadMesh.new()
	q.size = Vector2(21.8, 9.2)
	_add(q, _unshaded(Color(0.95, 0.95, 0.95), _tex("backwall", "res://assets/art/backwall.jpg")), Vector3(0, 4.6, -0.12))

	# enamelled apron with its printed card
	var ap := BoxMesh.new()
	ap.size = Vector3(18.6, 1.25, 2.3)
	var apc := _tc("apron_color", Color(0.5, 0.03, 0.05))
	_add(ap, _mat(apc, 0.75, 0.22, apc * 0.16), Vector3(-0.7, 0.625, 38.95))
	var card := PlaneMesh.new()
	card.size = Vector2(3.85, 2.15)
	_add(card, _unshaded(Color(1, 1, 1), _tex("apron", "res://assets/art/apron.jpg")), Vector3(-0.7, 1.262, 38.93))
	var edge := SurfaceTool.new()
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(edge, PackedVector3Array([Vector3(-10.0, 1.25, 37.8), Vector3(8.6, 1.25, 37.8)]), 0.1, 8)
	_add(edge.commit(), _chrome())

	# plunger
	var pc := CylinderMesh.new()
	pc.top_radius = 0.3
	pc.bottom_radius = 0.3
	pc.height = 1.8
	pc.radial_segments = 12
	plunger = _add(pc, _chrome(), Vector3(9.3, 0.5, 39.1))
	plunger.rotation_degrees = Vector3(90, 0, 0)


func _bumpers() -> void:
	var ps: PackedScene = load(String(theme.get("bumper_model", "res://assets/models/bumper.glb")))
	var gm := _unshaded(glow_col, load("res://assets/art/glow.png"))
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var gp := PlaneMesh.new()
	gp.size = Vector2(4.6, 4.6)
	for i in range(3):
		var b: Array = table["bumpers"][i]
		var root := Node3D.new()
		root.position = p3(b[0], b[1])
		add_child(root)
		var body := Node3D.new()
		root.add_child(body)
		var inst: Node3D = ps.instantiate() if ps else null
		if inst:
			body.add_child(inst)
			# size the generated model to the bumper's real footprint and stand it on the playfield
			var box := AABB()
			var first := true
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				var bb: AABB = mi.transform * mi.get_aabb()
				box = bb if first else box.merge(bb)
				first = false
				for si in range(mi.mesh.get_surface_count()):
					var sm = mi.mesh.surface_get_material(si)
					if sm is StandardMaterial3D:
						sm.roughness = 0.22
						sm.metallic = 0.1
						sm.emission_enabled = true
						sm.emission_texture = sm.albedo_texture
						sm.emission_energy_multiplier = 0.25
						if i == 0:
							bumper_mats.append(sm)
			var k := 2.5 / maxf(maxf(box.size.x, box.size.z), 0.001)
			inst.scale = Vector3(k, k, k)
			inst.position = Vector3(-box.get_center().x * k, -box.position.y * k, -box.get_center().z * k)
		bumper_caps.append(body)
		var glow := MeshInstance3D.new()
		glow.mesh = gp
		glow.material_override = gm.duplicate()
		glow.position = Vector3(0, 0.04, 0)
		root.add_child(glow)
		bumper_glows.append(glow)


func _targets() -> void:
	for s in table["segs"]:
		var k: String = s["k"]
		var a := Vector2(s["a"][0], s["a"][1])
		var b := Vector2(s["b"][0], s["b"][1])
		var mid := (a + b) * 0.5
		var bm := BoxMesh.new()
		if k.begins_with("drop"):
			bm.size = Vector3(a.distance_to(b) - 0.1, 1.05, 0.24)
			var dc := _tc("beam", Color(0.2, 0.95, 0.3))
			var mi := _add(bm, _mat(dc, 0.1, 0.35, dc * 0.3), p3(mid.x, mid.y, 0.53))
			var dd := b - a
			mi.rotation.y = -atan2(dd.y, dd.x)
			drop_nodes.append(mi)
		elif k.begins_with("stand"):
			bm.size = Vector3(a.distance_to(b) - 0.1, 0.9, 0.22)
			var mi := _add(bm, _mat(Color(1.0, 0.85, 0.1), 0.1, 0.35, Color(0.35, 0.25, 0.0)), p3(mid.x, mid.y, 0.45))
			var d := b - a
			mi.rotation.y = -atan2(d.y, d.x)
			stand_nodes[k.substr(6)] = mi


func _slings() -> void:
	# printed plastics over each slingshot, flashing when they fire
	var tex_l: Texture2D = _tex("sling", "res://assets/art/sling.jpg")
	for side in ["l", "r"]:
		var tex: Texture2D = tex_l
		if side == "r" and theme.has("sling_r"):
			tex = load(String(theme["sling_r"]))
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
		var flip := 1.0 if side == "l" else -1.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for v in [top, inner, outer]:
			st.set_normal(Vector3.UP)
			var u: float = (v.x - top.x) * flip / 2.3
			st.set_uv(Vector2(0.2 + u * 0.6, (v.y - top.y) / 5.45 * 0.9 + 0.05))
			st.add_vertex(p3(v.x, v.y, 0.86))
		var m := _two_sided(_mat(Color(1, 1, 1), 0.0, 0.2))
		m.albedo_texture = tex
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = 0.5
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
	var cap := CylinderMesh.new()
	cap.top_radius = 0.2
	cap.bottom_radius = 0.24
	cap.height = 0.14
	cap.radial_segments = 12
	for f in table["flippers"]:
		var root := Node3D.new()
		root.position = p3(f["pivot"][0], f["pivot"][1])
		flip_len.append(float(f["len"]))
		add_child(root)
		var body := _flipper_mesh(f["len"], float(f["r0"]) - 0.05, float(f["r1"]) - 0.05)
		_add(body, _two_sided(_mat(Color(0.98, 0.98, 0.95), 0.0, 0.12)), Vector3.ZERO, root)
		var band := _flipper_mesh(f["len"], float(f["r0"]) + 0.04, float(f["r1"]) + 0.04)
		var bi := _add(band, _two_sided(_mat(Color(0.93, 0.08, 0.08), 0.0, 0.5, Color(0.28, 0.0, 0.0))), Vector3.ZERO, root)
		bi.scale = Vector3(1, 0.5, 1)
		bi.position.y = 0.16
		_add(cap, _chrome(), Vector3(0, 0.82, 0), root)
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
	## Each ramp is a clear plastic entry lane that hands off to a chrome wireform.
	var phys := PinPhysics.new()
	var wire := SurfaceTool.new()
	wire.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plastic := SurfaceTool.new()
	plastic.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in table["ramps"]:
		var raw: Array[Vector3] = []
		for p in r["path"]:
			raw.append(Vector3(p[0], p[2], p[1]))
		var pts := phys._smooth(raw)
		var split := 17
		var entry := pts.slice(0, split + 1)
		_ribbon(plastic, entry, 0.72, -0.1, 0.6, false)
		_ribbon(plastic, entry, -0.72, -0.1, 0.6, false)
		_ribbon(plastic, entry, 0.0, -0.12, 0.0, true, 0.72)
		var rest := pts.slice(split)
		var lanes := [[0.62, 0.42], [-0.62, 0.42], [0.3, -0.12], [-0.3, -0.12]]
		for lane in lanes:
			var line := PackedVector3Array()
			for i in range(rest.size()):
				var d: Vector3 = rest[min(i + 1, rest.size() - 1)] - rest[max(i - 1, 0)]
				d.y = 0.0
				d = d.normalized()
				var side := Vector3(-d.z, 0, d.x)
				line.append(rest[i] + side * lane[0] + Vector3(0, lane[1], 0))
			_tube(wire, line, 0.095, 4)      # a wire is two pixels wide on screen; four sides read as round
		# hoops tying the four rails together
		for i in range(3, rest.size() - 1, 9):
			var d: Vector3 = rest[i + 1] - rest[i - 1]
			d.y = 0.0
			d = d.normalized()
			var side := Vector3(-d.z, 0, d.x)
			var c := rest[i]
			_tube(wire, PackedVector3Array([c + side * 0.62 + Vector3(0, 0.42, 0), c + side * 0.5 + Vector3(0, -0.02, 0),
				c + side * 0.3 + Vector3(0, -0.15, 0), c - side * 0.3 + Vector3(0, -0.15, 0),
				c - side * 0.5 + Vector3(0, -0.02, 0), c - side * 0.62 + Vector3(0, 0.42, 0)]), 0.06, 5)
		# legs holding the wireform up
		for i in range(8, rest.size() - 6, 14):
			var c := rest[i]
			if c.y > 0.8:
				_tube(wire, PackedVector3Array([c + Vector3(0, -0.15, 0), Vector3(c.x, 0.0, c.z)]), 0.06, 5)
	_add(wire.commit(), _chrome())
	var pm := _two_sided(_mat(Color(0.5, 1.0, 0.6, 0.34), 0.1, 0.08, Color(0.03, 0.3, 0.08)))
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add(plastic.commit(), pm)


func _saucer() -> void:
	var sc: Array = table["scoop"]
	var beam_col := _tc("beam", Color(0.25, 1.0, 0.2))
	saucer = Node3D.new()
	add_child(saucer)
	if toy_kind == "oklahoma":
		saucer_home = p3(sc[0], sc[1], 0.0)
		ok_toys = OkToys.new()
		add_child(ok_toys)
		ok_toys.setup(self, table)
	elif toy_kind == "lastresort":
		saucer_home = p3(sc[0], sc[1], 0.0)
		lr_toys = LrToys.new()
		add_child(lr_toys)
		lr_toys.setup(self, table)
	elif toy_kind == "deadair":
		saucer_home = p3(sc[0], sc[1], 0.0)
		da_toys = DaToys.new()
		add_child(da_toys)
		da_toys.setup(self, table)
	elif toy_kind == "badmedicine":
		saucer_home = p3(sc[0], sc[1], 0.0)
		bm_toys = BmToys.new()
		add_child(bm_toys)
		bm_toys.setup(self, table)
	elif toy_kind == "slingshot":
		saucer_home = p3(sc[0], sc[1], 0.0)
		sl_toys = SlToys.new()
		add_child(sl_toys)
		sl_toys.setup(self, table)
	elif toy_kind == "founding":
		saucer_home = p3(sc[0], sc[1], 0.0)
		ff_toys = FfToys.new()
		add_child(ff_toys)
		ff_toys.setup(self, table)
	elif toy_kind == "cushions":
		saucer_home = p3(sc[0], sc[1], 0.0)
		bc_toys = BcToys.new()
		add_child(bc_toys)
		bc_toys.setup(self, table)
	elif toy_kind == "exit":
		# a doorway standing over the scoop, with a lit sign that fails when things go wrong
		saucer_home = p3(sc[0], sc[1] - 1.4, 0.0)
		var frame := _mat(Color(0.35, 0.25, 0.12), 0.1, 0.6)
		var post := BoxMesh.new()
		post.size = Vector3(0.3, 3.4, 0.3)
		_add(post, frame, Vector3(-1.5, 1.7, 0), saucer)
		_add(post, frame, Vector3(1.5, 1.7, 0), saucer)
		var lintel := BoxMesh.new()
		lintel.size = Vector3(3.3, 0.3, 0.3)
		_add(lintel, frame, Vector3(0, 3.4, 0), saucer)
		var dq := QuadMesh.new()
		dq.size = Vector2(2.7, 3.2)
		_add(dq, _two_sided(_unshaded(Color(0.01, 0.01, 0.01))), Vector3(0, 1.65, -0.05), saucer)
		var sb := BoxMesh.new()
		sb.size = Vector3(2.4, 0.85, 0.25)
		toy_sign_mat = _mat(Color(0.9, 0.08, 0.05), 0.0, 0.4, Color(1.0, 0.1, 0.05))
		toy_sign_mat.emission_energy_multiplier = 2.0
		toy_sign = _add(sb, toy_sign_mat, Vector3(0, 4.15, 0), saucer)
		var lb := Label3D.new()
		lb.text = "EXIT"
		lb.font = load("res://assets/fonts/Bungee.ttf")
		lb.font_size = 96
		lb.pixel_size = 0.0075
		lb.modulate = Color(1, 1, 1)
		lb.outline_size = 10
		lb.outline_modulate = Color(0.3, 0.0, 0.0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.no_depth_test = true
		lb.position = Vector3(0, 0, 0.2)
		toy_sign.add_child(lb)
	else:
		saucer_home = p3(sc[0], sc[1] + 0.5, 2.9)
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
	saucer.position = saucer_home
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.5
	cm.height = 2.4
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	var bm := _unshaded(Color(beam_col.r, beam_col.g, beam_col.b, 0.3))
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam = _add(cm, bm, p3(sc[0], sc[1] + 0.3, 1.2))
	beam.visible = false

	# the thing that wanders the playfield, on tables that have one
	var mv = table.get("features", {}).get("mover", null)
	if mv is Dictionary:
		mover_node = Node3D.new()
		add_child(mover_node)
		var body := CylinderMesh.new()
		body.top_radius = 0.22
		body.bottom_radius = float(mv["r"])
		body.height = 3.6
		body.radial_segments = 12
		var black := _unshaded(Color(0.01, 0.01, 0.012))
		_add(body, black, Vector3(0, 1.8, 0), mover_node)
		var head := SphereMesh.new()
		head.radius = 0.42
		head.height = 0.95
		head.radial_segments = 12
		head.rings = 6
		_add(head, black, Vector3(0, 3.75, 0), mover_node)
		var eye := SphereMesh.new()
		eye.radius = 0.07
		eye.height = 0.14
		eye.radial_segments = 6
		eye.rings = 3
		var white := _unshaded(Color(1, 1, 0.9))
		_add(eye, white, Vector3(-0.15, 3.8, 0.38), mover_node)
		_add(eye, white, Vector3(0.15, 3.8, 0.38), mover_node)
		var pool := PlaneMesh.new()
		pool.size = Vector2(3.2, 3.2)
		var pm := _unshaded(Color(0, 0, 0), load("res://assets/art/shadow.png"))
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_add(pool, pm, Vector3(0, 0.025, 0), mover_node)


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
		lamp_shown.append(0.0)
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
	sm.radial_segments = 32      # the ball is the thing the eye follows, so it gets a round outline
	sm.rings = 16
	var bm := ShaderMaterial.new()
	var bsh := Shaders.from(BALL_SHADER)
	bm.shader = bsh
	bm.set_shader_parameter("field", _tex("playfield", "res://assets/art/playfield.jpg"))
	# a small soft copy of the room: at the ball's size on screen the full picture is just speckle
	var room := _tex("env", "res://assets/art/env.jpg").get_image()
	if room.is_compressed():
		room.decompress()
	room.clear_mipmaps()
	room.resize(32, 16, Image.INTERPOLATE_LANCZOS)
	bm.set_shader_parameter("room", ImageTexture.create_from_image(room))
	ball_mat = bm
	for toys in [ok_toys, lr_toys, bm_toys]:          # captive balls are the same steel
		if toys and toys.cap_ball:
			toys.cap_ball.material_override = bm
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.7, 1.7)
	var shm := _unshaded(Color(0, 0, 0), load("res://assets/art/shadow.png"))
	shm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(8):
		var b := _add(sm, bm)
		b.visible = false
		ball_nodes.append(b)
		var s := _add(pm, shm)
		s.visible = false
		shadow_nodes.append(s)
		var gq := PlaneMesh.new()
		gq.size = Vector2(9.0, 9.0)
		var gmat := _unshaded(Color(1.0, 0.95, 0.7), load("res://assets/art/glow.png"))
		gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var g := _add(gq, gmat)
		g.visible = false
		ball_glows.append(g)


func _misc() -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(1.35, 0.8, 0.06)
	spinner = _add(bm, _two_sided(_mat(Color(1.0, 0.3, 0.1), 0.4, 0.3, Color(0.3, 0.05, 0.0))), p3(-9.15, 14.6, 0.75))
	for sn in table["sensors"]:
		if sn["id"] == "spinner":
			spinner.position = p3(sn["p"][0], sn["p"][1], 0.75)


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


func set_blackout(on: bool) -> void:
	blackout = on


func mover_hit() -> void:
	mover_hit_t = 0.5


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
			if ball_k != phys.R / phys.base_r:
				ball_nodes[i].scale = Vector3.ONE * (phys.R / phys.base_r)
			var under := maxf(b.height, 0.0)
			shadow_nodes[i].position = p3(b.pos.x + 0.12 + under * 0.1, b.pos.y + 0.15 + under * 0.12, 0.02)
			shadow_nodes[i].visible = b.height > -0.1
		ball_glows[i].visible = vis and dark > 0.02
		if ball_glows[i].visible:
			ball_glows[i].position = ball_nodes[i].position * Vector3(1, 0, 1) + Vector3(0, 0.035, 0)
			ball_glows[i].material_override.albedo_color = Color(1.0, 0.95, 0.7) * (0.55 * dark)
	ball_k = phys.R / phys.base_r
	# flippers
	for i in range(flipper_nodes.size()):
		var f: PinPhysics.Flipper = phys.flippers[i]
		flipper_nodes[i].rotation.y = -f.angle if f.sgn > 0.0 else PI + f.angle
		if flip_len.size() > i and flip_len[i] > 0.0 and absf(flipper_nodes[i].scale.x - f.length / flip_len[i]) > 0.001:
			flipper_nodes[i].scale = Vector3(f.length / flip_len[i], 1, 1)
	# plunger
	plunger.position.z = 39.1 + charge * 0.9
	# bumpers
	for i in range(3):
		bumper_t[i] = maxf(0.0, bumper_t[i] - delta)
		var k := bumper_t[i] / 0.18
		bumper_caps[i].scale = Vector3(1.0 + 0.1 * k, 1.0 - 0.2 * k, 1.0 + 0.1 * k)
		bumper_glows[i].material_override.albedo_color = glow_col * ((0.22 + 1.6 * k) * (1.0 - 0.75 * flicker))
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
			sling_mats[side].emission_energy_multiplier = 0.5 + 4.0 * sling_t[side] / 0.15
	# spinner
	spin_vel = move_toward(spin_vel, 0.0, delta * 14.0)
	spinner.rotation.x += spin_vel * delta
	if absf(spin_vel) < 0.05:
		spinner.rotation.x = lerp_angle(spinner.rotation.x, 0.0, delta * 6.0)
	# centre toy
	saucer_shake = maxf(0.0, saucer_shake - delta)
	saucer_sink = move_toward(saucer_sink, 1.0 if saucer_dead else 0.0, delta * 0.9)
	if toy_kind == "oklahoma":
		ok_toys.update(delta)
	elif toy_kind == "lastresort":
		lr_toys.update(delta)
	elif toy_kind == "deadair":
		da_toys.update(delta)
	elif toy_kind == "badmedicine":
		bm_toys.update(delta)
	elif toy_kind == "slingshot":
		sl_toys.update(delta)
	elif toy_kind == "founding":
		ff_toys.update(delta)
	elif toy_kind == "cushions":
		bc_toys.update(delta)
	elif toy_kind == "exit":
		var lit := 1.0 if fmod(clock * 13.0, 1.0) > 0.5 * saucer_shake else 0.0
		toy_sign_mat.emission_energy_multiplier = (2.2 * lit) * (1.0 - saucer_sink) + 0.05
		saucer.position = saucer_home + Vector3(sin(clock * 55.0) * 0.08 * saucer_shake, 0, 0)
		toy_sign.rotation.z = 0.5 * saucer_sink
		toy_sign.position.y = 4.15 - 0.5 * saucer_sink
	else:
		var bob := sin(clock * 1.7) * 0.22 * (1.0 - saucer_sink)
		var shake := Vector3(sin(clock * 61.0), 0.0, cos(clock * 47.0)) * 0.22 * saucer_shake
		saucer.position = saucer_home + Vector3(0, bob - 1.7 * saucer_sink, 0) + shake
		saucer.rotation.y += delta * (0.9 * (1.0 - saucer_sink) + 6.0 * saucer_shake)
		saucer.rotation.z = 0.12 * sin(clock * 0.9) * (1.0 - saucer_sink) + 0.45 * saucer_sink
		saucer.rotation.x = 0.1 * sin(clock * 37.0) * saucer_shake
	beam.visible = beam_on and not saucer_dead
	if beam.visible:
		beam.scale = Vector3(1.0 + 0.08 * sin(clock * 9.0), 1.0, 1.0 + 0.08 * sin(clock * 9.0))
	# wandering figure
	if mover_node and phys.mov_p.size() > 0:
		mover_hit_t = maxf(0.0, mover_hit_t - delta)
		var mp: Vector2 = phys.mov_p[0]
		mover_node.position = p3(mp.x, mp.y)
		mover_node.rotation.z = 0.06 * sin(clock * 2.3) + 0.5 * mover_hit_t * sin(clock * 40.0)
		mover_node.scale = Vector3(1, 1.0 + 0.04 * sin(clock * 3.1) - 0.5 * mover_hit_t, 1)
	# failing lights: an occasional flicker on tables that ask for it, and full darkness in lights-out
	if theme.get("flicker", false):
		flicker_wait -= delta
		if flicker_wait <= 0.0:
			flicker_wait = randf_range(2.5, 9.0)
			flicker = 1.0
		flicker = maxf(0.0, flicker - delta * 3.5)
	dark = move_toward(dark, 1.0 if blackout else 0.0, delta * 2.5)
	var fl := (0.35 * flicker * (1.0 if fmod(clock * 23.0, 1.0) > 0.5 else 0.3))
	var lum := clampf(1.0 - 0.86 * dark - fl, 0.08, 1.0) * weather_lum
	gi_flash = maxf(0.0, gi_flash - delta)
	_watch(delta)
	var pf_col := Color(lum, lum, lum * (1.0 - 0.1 * dark)) * weather_tint
	if baking:
		# the picture of the scenery is taken with the lights at their normal level
		pf_mat.albedo_color = Color.WHITE
		env.ambient_light_energy = 0.75
		gi_light.light_energy = 1.15
	else:
		pf_mat.albedo_color = pf_col
		env.ambient_light_energy = 0.75 * lum
		# general illumination flash
		gi_light.light_energy = 1.15 * lum + 2.2 * gi_flash
		ball_mat.set_shader_parameter("tint", Vector3(pf_col.r, pf_col.g, pf_col.b).lerp(Vector3(0.5, 0.48, 0.4), 0.6 * dark))
		ball_mat.set_shader_parameter("flash", 0.5 * gi_flash)
		if bake_mat:
			bake_mat.set_shader_parameter("tint", Vector3(pf_col.r, pf_col.g, pf_col.b))
			bake_mat.set_shader_parameter("flash", 0.5 * gi_flash)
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
		if lamp_shown[i] != v:                    # only touch the lamp buffer when a lamp really changes
			lamp_shown[i] = v
			lamp_mm.set_instance_color(i, lamp_col[i] * v)
