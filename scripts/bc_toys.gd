class_name BcToys
extends Node3D
## The living parts of BETWEEN THE CUSHIONS: King Fluffington III (his eyes follow the ball, he
## twitches, sheds stuffing, loses his crown and ends up bald), the working zipper over the hidden
## town, the sock monster, the button whirlpool, the measuring tape that grows along its ramp,
## Pip, the lint balls, the vacuum nozzle, and the whole couch being sat on.

const DIR := "res://assets/tables/cushions/sprites/"
# eye centres and radius on each King picture, in pixels: [x, y, r]
const EYES := {"king": [[295, 343, 46], [442, 343, 42]], "king_bald": [[309, 172, 48], [459, 172, 48]]}
const KING_H := 5.0
const ZIP_TOP := 6.6
const ZIP_L := Vector2(-4.4, 6.6)
const ZIP_R := Vector2(3.0, 6.6)

var view: TableView
var bc: Dictionary
var clock := 0.0
var tex := {}

var king: Sprite3D
var king_at := Vector3.ZERO
var bald := false
var pupils: Array[Sprite3D] = []
var twitch := 0.0
var hurt := 0.0
var flat := 0.0               # 0 standing, 1 squashed flat
var flat_want := 0.0
var crown: Sprite3D
var crown_fall := -1.0        # seconds since it came off, or -1 while he wears it
var remote: Sprite3D
var puff: CPUParticles3D
var dust: Array[CPUParticles3D] = []

var flaps: MeshInstance3D
var flap_mat: StandardMaterial3D
var zip := 0.0                # how far open the zipper is drawn, 0 to 1
var zip_want := 0.0
var pull: Sprite3D
var town: Array[MeshInstance3D] = []

var sock: Sprite3D
var chew := 0.0
var baby: Sprite3D
var baby_t := 0.0

var disc: Node3D
var spin := 0.0
var spin_want := 0.6

var tape: MeshInstance3D
var tape_pts: Array[Vector3] = []
var tape_in := 0.0
var tape_want := 0.0

var pip: Sprite3D
var pip_at := Vector3.ZERO
var hop := 0.0

var lint: MeshInstance3D
var lint_from := Vector3.ZERO
var lint_to := Vector3.ZERO
var lint_t := -1.0            # flight time, -1 when there is none
var lint_on := false

var nozzle: Sprite3D
var nozzle_k := 0.0
var nozzle_want := 0.0

var shade: MeshInstance3D
var shade_mat: StandardMaterial3D
var squash := 0.0
var squash_want := 0.0
var cap_y: Array[float] = []
var coins: Array = []         # falling coins: {"n": node, "t": seconds}
var coin_mat: StandardMaterial3D


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	bc = table["bc"]
	for n in ["king", "king_bald", "crown", "remote", "sock", "sock_baby", "pip", "nozzle", "pupil", "pull", "tape"]:
		tex[n] = load(DIR + n + ".png")
	tex["cloth"] = load(DIR + "cloth.jpg")

	# the zipper: two flaps of cushion that part as the pull comes down, over the town painted beneath
	flap_mat = StandardMaterial3D.new()
	flap_mat.albedo_texture = tex["cloth"]
	flap_mat.uv1_scale = Vector3(1, 1, 1)
	flap_mat.roughness = 0.95
	flap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flaps = MeshInstance3D.new()
	flaps.material_override = flap_mat
	add_child(flaps)
	pull = _sprite("pull", 1.5, Vector3.ZERO, false)
	pull.axis = Vector3.AXIS_Y
	for p in [Vector2(-1.6, 8.4), Vector2(-0.4, 9.6), Vector2(0.8, 8.2)]:
		var lamp := _ball(0.16, view.p3(p.x, p.y, 0.25), _mat(Color(1.0, 0.8, 0.4), 2.5))
		town.append(lamp)
	_draw_flaps()

	# King Fluffington III, his crown, and the remote he is sitting on
	var kp: Array = bc["king"]
	king_at = view.p3(kp[0], kp[1], 0.0)
	king = _sprite("king", KING_H, king_at + Vector3(0, KING_H * 0.5, 0))
	for i in range(2):
		var pu := _sprite("pupil", 0.34, king_at)
		pu.no_depth_test = true
		pu.render_priority = 3
		pupils.append(pu)
	crown = _sprite("crown", 1.5, king_at)
	crown.no_depth_test = true
	crown.render_priority = 2
	var rp: Array = bc["remote"]
	remote = _sprite("remote", 1.1, view.p3(rp[0], rp[1], 0.9))
	remote.rotation.z = -0.19                       # along its target: the power button is the low right end
	puff = _burst(Color(0.78, 0.66, 0.92), 26, 0.22)
	puff.position = king_at + Vector3(0, 2.2, 0.6)

	# the sock monster, and what lives inside it
	var sp: Array = bc["sock"]
	sock = _sprite("sock", 3.3, view.p3(sp[0], sp[1], 1.65))
	baby = _sprite("sock_baby", 1.5, view.p3(sp[0] + 1.3, sp[1] + 0.6, 0.9))
	baby.visible = false

	# the button whirlpool: a clear orange button on top of the right ramp
	var wp: Array = bc["whirl"]
	disc = Node3D.new()
	disc.position = view.p3(wp[0], wp[1], 3.0)
	add_child(disc)
	var orange := _mat(Color(1.0, 0.5, 0.08, 0.62), 0.5, 0.0, 0.15)
	orange.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cyl(2.3, 0.22, Vector3.ZERO, orange, disc)
	var rim := _mat(Color(1.0, 0.62, 0.18, 0.8), 0.7, 0.0, 0.12)
	rim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var tor := TorusMesh.new()
	tor.inner_radius = 2.05
	tor.outer_radius = 2.4
	tor.rings = 28
	tor.ring_segments = 8
	var tm := MeshInstance3D.new()
	tm.mesh = tor
	tm.material_override = rim
	tm.position = Vector3(0, 0.12, 0)
	disc.add_child(tm)
	for i in range(4):
		var a := i * PI * 0.5 + PI * 0.25
		_cyl(0.42, 0.26, Vector3(cos(a) * 0.72, 0.0, sin(a) * 0.72), _mat(Color(0.12, 0.05, 0.0), 0.0, 0.0, 0.6), disc)

	# the measuring tape, laid along the left ramp one inch at a time
	var raw: Array = bc["tape"]
	var path: Array[Vector3] = []
	for q in raw:
		path.append(view.p3(q[0], q[1], float(q[2]) + 0.22))
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	for k in range(49):                         # 48 short steps, four to the inch
		var want := total * k / 48.0
		var run := 0.0
		var at := path[path.size() - 1]
		for i in range(1, path.size()):
			var seg := path[i].distance_to(path[i - 1])
			if run + seg >= want:
				at = path[i - 1].lerp(path[i], (want - run) / maxf(seg, 0.001))
				break
			run += seg
		tape_pts.append(at)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_texture = tex["tape"]
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tmat.roughness = 0.5
	tmat.emission_enabled = true
	tmat.emission_texture = tex["tape"]
	tmat.emission_energy_multiplier = 0.35
	tape = MeshInstance3D.new()
	tape.material_override = tmat
	add_child(tape)

	# Pip
	var pp: Array = bc["pip"]
	pip_at = view.p3(pp[0], pp[1], 0.0)
	pip = _sprite("pip", 2.4, pip_at + Vector3(0, 1.2, 0))

	# a lint ball, thrown by the King
	lint = _ball(0.62, Vector3(0, -5, 0), _mat(Color(0.62, 0.6, 0.66), 0.12, 0.0, 1.0))
	lint.visible = false

	# the vacuum nozzle, which comes down over the top of the table for the finale
	var np: Array = bc["nozzle"]
	nozzle = _sprite("nozzle", 7.5, view.p3(np[0], np[1], 16.0))
	nozzle.visible = false

	# being sat on: a shadow over everything, dust from the corners, loose change from above
	shade_mat = StandardMaterial3D.new()
	shade_mat.albedo_color = Color(0.02, 0.02, 0.05, 0.0)
	shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade_mat.no_depth_test = true
	shade_mat.render_priority = 4
	var pm := PlaneMesh.new()
	pm.size = Vector2(22, 42)
	shade = MeshInstance3D.new()
	shade.mesh = pm
	shade.material_override = shade_mat
	shade.position = view.p3(-0.7, 20.0, 5.5)
	shade.visible = false
	add_child(shade)
	for c in [Vector2(-9.0, 2.5), Vector2(7.6, 2.5), Vector2(-9.0, 36.0), Vector2(7.6, 36.0)]:
		var d := _burst(Color(0.8, 0.78, 0.7), 34, 0.3)
		d.position = view.p3(c.x, c.y, 0.6)
		dust.append(d)
	coin_mat = _mat(Color(1.0, 0.8, 0.25), 0.5, 0.9, 0.25)
	for cap in view.bumper_caps:
		cap_y.append(cap.position.y)


# ------------------------------------------------------------------ building blocks
func _mat(col: Color, emit := 0.0, metal := 0.0, rough := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = Color(col.r, col.g, col.b)
		m.emission_energy_multiplier = emit
	return m


func _ball(r: float, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 14
	sm.rings = 7
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _cyl(r: float, h: float, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 28
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _sprite(name: String, height: float, pos: Vector3, billboard := true) -> Sprite3D:
	var s := Sprite3D.new()
	var t: Texture2D = tex[name]
	s.texture = t
	s.pixel_size = height / float(t.get_height())
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if billboard:
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.position = pos
	add_child(s)
	return s


func _burst(col: Color, amount: int, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = 1.3
	p.direction = Vector3(0, 1, 0)
	p.spread = 70.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0, -5.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = m
	p.mesh = sm
	add_child(p)
	return p


func _draw_flaps() -> void:
	## Two triangles of cloth from the top corners of the opening down to its foot. The gap
	## between them runs from the top to wherever the pull has reached.
	var end: Array = bc["zip_end"]
	var foot := Vector2(end[0], float(end[1]) + 0.2)
	var at := Vector2(foot.x, lerpf(ZIP_TOP, foot.y, zip))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in [[ZIP_L, at, foot], [at, ZIP_R, foot], [ZIP_L, Vector2(foot.x, ZIP_TOP), at], [Vector2(foot.x, ZIP_TOP), ZIP_R, at]]:
		# the last two are the part still zipped shut above the pull; they vanish as it opens
		if tri[0].distance_to(tri[2]) < 0.05 or tri[1].distance_to(tri[2]) < 0.05:
			continue
		for q in tri:
			st.set_uv(Vector2(q.x, q.y) * 0.16)
			st.set_normal(Vector3.UP)
			st.add_vertex(view.p3(q.x, q.y, 0.07))
	var live := zip < 0.999
	flaps.mesh = st.commit() if live else null
	if zip >= 0.999:
		flaps.mesh = null
	pull.position = view.p3(at.x, at.y + 0.5, 0.16)
	pull.rotation = Vector3(-PI * 0.5, 0, 0)
	for i in range(town.size()):
		town[i].visible = zip > 0.25 + 0.2 * i


func _draw_tape() -> void:
	var n := int(round(tape_in * 4.0))
	if n < 1:
		tape.mesh = null
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(n):
		var a := tape_pts[k]
		var b := tape_pts[k + 1]
		var along := (b - a)
		along.y = 0.0
		var side := Vector3(-along.z, 0, along.x).normalized() * 0.42
		var u0 := k / 48.0
		var u1 := (k + 1) / 48.0
		var quad := [[a - side, Vector2(u0, 1)], [a + side, Vector2(u0, 0)], [b + side, Vector2(u1, 0)], [b - side, Vector2(u1, 1)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(quad[i][1])
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[i][0])
	tape.mesh = st.commit()


# ------------------------------------------------------------------ what the rules ask for
func set_zip(k: float) -> void:
	zip_want = clampf(k, 0.0, 1.0)


func king_hit() -> void:
	hurt = 0.5
	twitch = 0.6
	puff.restart()
	puff.emitting = true


func king_twitch() -> void:
	twitch = maxf(twitch, 0.5)


func king_crown(on: bool) -> void:
	if on:
		crown_fall = -1.0
		crown.visible = not bald
	elif crown_fall < 0.0:
		crown_fall = 0.0


func king_bald(on: bool) -> void:
	bald = on
	king.texture = tex["king_bald" if on else "king"]
	king.pixel_size = KING_H / float(king.texture.get_height())
	if on:
		crown.visible = false


func show_remote(on: bool) -> void:
	remote.visible = on


func set_flat(on: bool) -> void:
	flat_want = 1.0 if on else 0.0


func throw_lint(to: Vector2) -> void:
	lint_from = king_at + Vector3(0.8, 2.4, 0.4)
	lint_to = view.p3(to.x, to.y, 0.6)
	lint_t = 0.0
	lint_on = true
	lint.visible = true
	twitch = 0.5


func clear_lint() -> void:
	lint_on = false
	lint.visible = false
	lint_t = -1.0


func sock_chew() -> void:
	chew = 2.2


func sock_baby() -> void:
	baby_t = 4.0


func whirl(on: bool) -> void:
	spin_want = 9.0 if on else 0.6


func set_tape(inches: float) -> void:
	tape_want = clampf(inches, 0.0, 12.0)


func pip_cheer() -> void:
	hop = 1.0


func set_nozzle(on: bool) -> void:
	nozzle_want = 1.0 if on else 0.0


func set_squash(on: bool) -> void:
	squash_want = 1.0 if on else 0.0
	if on:
		for d in dust:
			d.restart()
			d.emitting = true


func coin_drop() -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.45
	cm.bottom_radius = 0.45
	cm.height = 0.1
	cm.radial_segments = 14
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = coin_mat
	mi.position = view.p3(randf_range(-7.0, 6.5), randf_range(12.0, 30.0), 9.0)
	add_child(mi)
	coins.append({"n": mi, "t": 0.0})


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	var cam := get_viewport().get_camera_3d()
	var right := Vector3.RIGHT
	var up := Vector3.UP
	var toward := Vector3.BACK
	if cam:
		right = cam.global_transform.basis.x
		up = cam.global_transform.basis.y
		toward = cam.global_transform.basis.z

	# the zipper
	if absf(zip - zip_want) > 0.001:
		zip = move_toward(zip, zip_want, delta * 0.9)
		_draw_flaps()
	for i in range(town.size()):
		town[i].scale = Vector3.ONE * (1.0 + 0.25 * sin(clock * (3.0 + i) + i))

	# the King: squashed flat when sat on, twitching when a ball comes near, eyes on the ball
	flat = move_toward(flat, flat_want, delta * 5.0)
	twitch = maxf(0.0, twitch - delta)
	hurt = maxf(0.0, hurt - delta)
	var near := 99.0
	var look := Vector3.ZERO
	for bn in view.ball_nodes:
		if not bn.visible:
			continue
		var bp: Vector3 = bn.position
		var d := bp.distance_to(king_at)
		if d < near:
			near = d
			look = bp
	if near < 5.5 and twitch <= 0.0 and fmod(clock, 0.7) < delta:
		twitch = 0.35
	var tall := (1.0 - 0.72 * flat) * (1.0 - 0.07 * sin(hurt * 30.0) * hurt * 2.0)
	var wide := 1.0 + 0.45 * flat
	king.scale = Vector3(wide, tall, 1.0)
	king.position = king_at + Vector3(0, KING_H * 0.5 * tall, 0)
	king.rotation.z = sin(clock * 34.0) * 0.05 * (twitch / 0.5)
	var name := "king_bald" if bald else "king"
	var tw := float(king.texture.get_width())
	var th := float(king.texture.get_height())
	var px := KING_H / th
	for i in range(2):
		var e: Array = EYES[name][i]
		var ex := (float(e[0]) - tw * 0.5) * px * wide
		var ey := (th * 0.5 - float(e[1])) * px * tall
		var centre := king.position + right * ex + up * ey
		var off := Vector2.ZERO
		if near < 90.0:
			var to := look - centre
			off = Vector2(to.dot(right), to.dot(up) - to.dot(toward) * 0.6)
			off = off.normalized() * float(e[2]) * px * 0.42
		pupils[i].position = centre + right * off.x + up * off.y * tall + toward * 0.15
		pupils[i].visible = flat < 0.6
		pupils[i].pixel_size = float(e[2]) * px * 1.15 / 64.0
	# the crown sits on his head until he is beaten, then tumbles off
	if crown.visible:
		var top := king.position + up * (KING_H * 0.5 * tall - (1.35 if not bald else 0.6))
		if crown_fall < 0.0:
			crown.position = top + toward * 0.2
			crown.rotation.z = king.rotation.z
		else:
			crown_fall += delta
			crown.position = top + right * (2.2 * crown_fall) + up * (2.5 * crown_fall - 7.0 * crown_fall * crown_fall) + toward * 0.2
			crown.rotation.z = -crown_fall * 6.0
			if crown_fall > 1.6:
				crown.visible = false

	# lint in flight
	if lint_on:
		if lint_t >= 0.0 and lint_t < 1.0:
			lint_t = minf(1.0, lint_t + delta * 1.4)
			lint.position = lint_from.lerp(lint_to, lint_t) + Vector3(0, 5.0 * sin(lint_t * PI), 0)
		lint.rotation.y += delta * 3.0

	# the sock monster
	chew = maxf(0.0, chew - delta)
	var bite := sin(clock * 16.0) * 0.5 + 0.5 if chew > 0.0 else 0.0
	sock.scale = Vector3(1.0 + 0.1 * bite, 1.0 - 0.16 * bite, 1.0)
	if baby_t > 0.0:
		baby_t -= delta
		baby.visible = baby_t > 0.0
		baby.position.y = 0.9 + 0.25 * absf(sin(clock * 9.0))

	# the button whirlpool
	spin = move_toward(spin, spin_want, delta * 8.0)
	disc.rotation.y += spin * delta

	# the tape
	if absf(tape_in - tape_want) > 0.01:
		tape_in = move_toward(tape_in, tape_want, delta * (3.0 if tape_want > tape_in else 14.0))
		_draw_tape()

	# Pip
	hop = maxf(0.0, hop - delta * 1.6)
	pip.position = pip_at + Vector3(0, 1.2 + absf(sin(hop * PI * 3.0)) * 0.9 * hop, 0)

	# the vacuum
	nozzle_k = move_toward(nozzle_k, nozzle_want, delta * 0.7)
	nozzle.visible = nozzle_k > 0.01
	if nozzle.visible:
		var np: Array = bc["nozzle"]
		nozzle.position = view.p3(float(np[0]) + sin(clock * 1.3) * 1.2, float(np[1]), 16.0 - 10.0 * nozzle_k + sin(clock * 7.0) * 0.15)

	# somebody sitting down
	squash = move_toward(squash, squash_want, delta * 4.0)
	shade.visible = squash > 0.01
	shade_mat.albedo_color.a = 0.42 * squash
	for i in range(mini(cap_y.size(), view.bumper_caps.size())):
		view.bumper_caps[i].position.y = cap_y[i] - 0.95 * squash
	for i in range(coins.size() - 1, -1, -1):
		var c: Dictionary = coins[i]
		c["t"] += delta
		var n: MeshInstance3D = c["n"]
		n.position.y = maxf(0.15, 9.0 - 14.0 * float(c["t"]) * float(c["t"]))
		n.rotation.x += delta * 9.0
		if float(c["t"]) > 2.2:
			n.queue_free()
			coins.remove_at(i)
