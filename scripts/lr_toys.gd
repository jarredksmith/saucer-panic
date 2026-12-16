class_name LrToys
extends Node3D
## The animated models of THE LAST RESORT: the elevator with its accordion doors, bellhop and
## floor dial, the possessed suitcase, the reception bell and whoever it summons, the bathtub,
## the pianist, the hotel clock's hands, the guests, and the mood of the night.
## Everything keeps moving on its own, so the hotel looks alive with the ball at rest.

const DIR := "res://assets/tables/lastresort/"
const GUEST := ["vampire", "werewolf", "mummy", "invisible", "birthday"]

var view: TableView
var lr: Dictionary
var clock := 0.0
var hour := 0
var witching := false
var wizard := false
var sunrise := false
var tint := Color(1, 1, 1)
var lum := 1.0
var doors: Array[MeshInstance3D] = []
var door_open := 1.0
var door_want := 1.0
var door_hold := 0.0
var bellhop: Sprite3D
var car_light: OmniLight3D
var eye: MeshInstance3D
var needle: Node3D
var needle_a := PI
var needle_want := PI
var needle_spin := 0.0
var ready13 := false
var bag: Node3D
var bag_open := false
var bag_k := 0.0
var chomp_t := 0.0
var socks: Array[Sprite3D] = []
var bell: MeshInstance3D
var bell_t := 0.0
var bell_mat: StandardMaterial3D
var staff: Sprite3D
var boss: Sprite3D
var boss_on := false
var boss_up := 0.0
var staff_up := 0.0
var dings := 0
var tub: Node3D
var tub_level := 0
var tub_over := false
var foam: CPUParticles3D
var pianist: Sprite3D
var piano_t := 0.0
var witch: Sprite3D
var witch_t := -1.0
var guest: Sprite3D
var guest_t := 0.0
var hand_hour: Node3D
var hand_min: Node3D
var hand_a := 0.0
var ghosts: Array[Sprite3D] = []
var charge := 0.0
var alive_t := 0.0
var jar_light: OmniLight3D
var tub_h := 1.75
var cap_ball: MeshInstance3D
var cap_home := Vector3.ZERO
var cap_t := 0.0
var lock_balls: Array[MeshInstance3D] = []


func setup(v: TableView, table: Dictionary) -> void:
	view = v
	lr = table["lr"]
	_elevator()
	_bag()
	_bell()
	_tub()
	_people()
	_clock()
	_balls()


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


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	(parent if parent else self).add_child(mi)
	return mi


func _brass(emit := 0.12) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.72, 0.28)
	m.metallic = 0.85
	m.roughness = 0.28
	m.emission_enabled = true
	m.emission = Color(0.5, 0.33, 0.05) * emit * 4.0
	return m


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


# ------------------------------------------------------------------ elevator
func _elevator() -> void:
	var c: Array = lr["elevator"]
	var base := view.p3(c[0], c[1] - 0.95, 0.0)       # the car sits at the back of the bay
	var brass := _brass()
	for sx in [-1, 1]:
		_box(Vector3(0.34, 5.8, 0.34), base + Vector3(sx * 1.23, 2.9, 0), brass)
	_box(Vector3(2.9, 0.4, 0.4), base + Vector3(0, 5.9, 0), brass)
	var inside := StandardMaterial3D.new()
	inside.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inside.albedo_color = Color(0.13, 0.04, 0.22)
	_box(Vector3(2.2, 5.6, 0.05), base + Vector3(0, 2.9, -0.35), inside)
	bellhop = _sprite("bellhop", 3.3, base + Vector3(0, 2.6, -0.15))
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.1, 0.05)
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 0.8
	eye = MeshInstance3D.new()
	eye.mesh = sm
	eye.material_override = red
	eye.position = base + Vector3(0, 3.0, -0.2)
	eye.visible = false
	add_child(eye)
	car_light = OmniLight3D.new()
	car_light.light_color = Color(0.75, 0.5, 1.0)
	car_light.omni_range = 7.0
	car_light.position = base + Vector3(0, 2.2, 0.8)
	add_child(car_light)
	# accordion doors: each one hinges at its outer post and folds toward it
	var lattice := _brass(0.2)
	lattice.albedo_texture = load(DIR + "gate.png")
	lattice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	lattice.cull_mode = BaseMaterial3D.CULL_DISABLED
	for sx in [-1, 1]:
		var hinge := Node3D.new()
		hinge.position = base + Vector3(sx * 1.06, 2.85, 0.05)
		add_child(hinge)
		var q := QuadMesh.new()
		q.size = Vector2(1.06, 5.5)
		var d := MeshInstance3D.new()
		d.mesh = q
		d.material_override = lattice
		d.position = Vector3(-sx * 0.53, 0, 0)
		hinge.add_child(d)
		doors.append(d)
		d.set_meta("sx", sx)
		d.set_meta("hinge", hinge)
	# the floor dial above
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_texture = load(DIR + "dial.png")
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dq := QuadMesh.new()
	dq.size = Vector2(4.6, 2.3)
	var dial := MeshInstance3D.new()
	dial.mesh = dq
	dial.material_override = dm
	dial.position = base + Vector3(0, 7.2, -0.2)
	dial.rotation.x = -0.5                         # tipped back toward the player's eye
	add_child(dial)
	needle = Node3D.new()
	needle.position = Vector3(0, -1.06, 0.03)
	dial.add_child(needle)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.5, 0.03, 0.03)
	_box(Vector3(1.8, 0.1, 0.02), Vector3(0.85, 0, 0), black, needle)


func elevator(floor_no: int) -> void:
	## Doors shut, the needle whirls, then settles on the floor.
	door_want = 0.0
	door_hold = 10.0
	needle_spin = 1.4
	needle_want = PI - PI * float(floor_no) / 13.0


func elevator_open() -> void:
	door_want = 1.0
	door_hold = 0.0


func set_ready13(on: bool) -> void:
	ready13 = on


# ------------------------------------------------------------------ luggage
func _bag() -> void:
	var c: Array = lr["bag"]
	bag = _model(DIR + "suitcase.glb", 2.9, view.p3(c[0], c[1] - 0.95, 0.0))
	for i in range(3):
		var s := _sprite("sock", 1.1, Vector3.ZERO)
		s.visible = false
		socks.append(s)


func set_bag(open: bool) -> void:
	bag_open = open


func chomp() -> void:
	chomp_t = 0.7


# ------------------------------------------------------------------ reception bell
func _bell() -> void:
	var c: Array = lr["bell"]
	var at := view.p3(c[0], c[1] - 0.75, 0.0)
	var marble := StandardMaterial3D.new()
	marble.albedo_color = Color(0.9, 0.86, 0.76)
	marble.roughness = 0.2
	_box(Vector3(2.3, 1.0, 1.3), at + Vector3(0, 0.5, 0), marble)
	_box(Vector3(2.4, 0.1, 1.4), at + Vector3(0, 1.02, 0), _brass())
	bell_mat = _brass(0.3)
	var dome := SphereMesh.new()
	dome.radius = 0.8
	dome.height = 0.95
	dome.is_hemisphere = true
	bell = MeshInstance3D.new()
	bell.mesh = dome
	bell.material_override = bell_mat
	bell.position = at + Vector3(0, 1.08, 0.05)
	add_child(bell)
	var knob := SphereMesh.new()
	knob.radius = 0.13
	knob.height = 0.26
	var kn := MeshInstance3D.new()
	kn.mesh = knob
	kn.material_override = bell_mat
	kn.position = Vector3(0, 0.98, 0)
	bell.add_child(kn)
	staff = _sprite("manager", 2.3, at + Vector3(0.1, 0.0, -0.9))
	boss = _sprite("owner", 4.6, at + Vector3(0.2, 0.0, -1.2))
	staff.visible = false
	boss.visible = false


func ding() -> void:
	bell_t = 0.35
	staff_up = maxf(staff_up, 1.6)


func set_boss(on: bool, n: int) -> void:
	boss_on = on
	dings = n


# ------------------------------------------------------------------ bathtub
func _tub() -> void:
	var tp: Array = lr.get("tub", [7.55, 12.6])
	tub_h = 1.35
	tub = _model(DIR + "bathtub.glb", 2.5, view.p3(tp[0], tp[1], tub_h))
	foam = CPUParticles3D.new()
	foam.amount = 26
	foam.lifetime = 2.2
	foam.direction = Vector3(0, 1, 0)
	foam.spread = 28.0
	foam.initial_velocity_min = 0.7
	foam.initial_velocity_max = 1.6
	foam.gravity = Vector3(0, 0.35, 0)
	foam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	foam.emission_box_extents = Vector3(1.0, 0.1, 0.5)
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	sm.radial_segments = 6
	sm.rings = 3
	foam.mesh = sm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.45, 1.0, 0.5, 0.8)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.material_override = gm
	foam.position = Vector3(0, 1.3, 0)
	tub.add_child(foam)


func set_tub(level: int, over: bool) -> void:
	tub_level = level
	tub_over = over


# ------------------------------------------------------------------ staff and guests
func _people() -> void:
	pianist = _sprite("pianist", 2.9, view.p3(3.9, 9.3, 2.5))
	witch = _sprite("witch", 2.2, Vector3.ZERO)
	witch.visible = false
	guest = _sprite("vampire", 2.6, view.p3(-8.35, 14.0, 2.7))
	guest.visible = false
	for n in ["birthday", "manager", "mummy"]:
		var s := _sprite(n, 2.0, Vector3.ZERO)
		s.modulate = Color(0.7, 1.0, 0.8, 0.0)
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		s.visible = false
		ghosts.append(s)
	jar_light = OmniLight3D.new()
	jar_light.light_color = Color(0.7, 0.4, 1.0)
	jar_light.omni_range = 6.0
	jar_light.light_energy = 0.0
	jar_light.position = view.p3(-3.9, 9.6, 2.2)
	add_child(jar_light)


func piano() -> void:
	piano_t = 0.5


func witch_fly() -> void:
	witch_t = 0.0


func show_guest(i: int) -> void:
	guest.texture = load(DIR + "sprites/" + GUEST[clampi(i, 0, 4)] + ".png")
	guest_t = 2.6


func set_charge(f: float) -> void:
	charge = clampf(f, 0.0, 1.0)


func alive() -> void:
	alive_t = 2.5


func _balls() -> void:
	## The captive ball in its lane, and the balls the suitcase is holding.
	var sm := SphereMesh.new()
	sm.radius = 0.53
	sm.height = 1.06
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.92, 0.93, 0.96)
	steel.metallic = 1.0
	steel.roughness = 0.12
	if lr.has("captive"):
		var c: Array = lr["captive"]
		cap_home = view.p3(c[0], c[1], 0.53)
		cap_ball = MeshInstance3D.new()
		cap_ball.mesh = sm
		cap_ball.material_override = steel
		cap_ball.position = cap_home
		add_child(cap_ball)
	var bg: Array = lr["bag"]
	for i in range(2):
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = steel
		mi.position = view.p3(bg[0] - 0.56 + 1.12 * i, bg[1] + 0.75, 0.53)
		mi.visible = false
		add_child(mi)
		lock_balls.append(mi)


func captive_hit() -> void:
	cap_t = 0.35


func set_locked(n: int) -> void:
	for i in range(lock_balls.size()):
		lock_balls[i].visible = i < n


# ------------------------------------------------------------------ the hotel clock
func _clock() -> void:
	var c: Array = lr["clock"]
	var r := float(c[2])
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.12, 0.07, 0.03)
	hand_hour = Node3D.new()
	hand_hour.position = view.p3(c[0], c[1], 0.05)
	add_child(hand_hour)
	_box(Vector3(0.2, 0.02, r * 0.52), Vector3(0, 0, -r * 0.2), dark, hand_hour)
	hand_min = Node3D.new()
	hand_min.position = view.p3(c[0], c[1], 0.06)
	add_child(hand_min)
	_box(Vector3(0.11, 0.02, r * 0.8), Vector3(0, 0, -r * 0.33), dark, hand_min)
	var cap := CylinderMesh.new()
	cap.top_radius = 0.2
	cap.bottom_radius = 0.2
	cap.height = 0.06
	var cm := MeshInstance3D.new()
	cm.mesh = cap
	cm.material_override = _brass(0.3)
	cm.position = view.p3(c[0], c[1], 0.08)
	add_child(cm)


func set_night(h: int, witch_hour: bool, wiz: bool, sun: bool) -> void:
	hour = h
	witching = witch_hour
	wizard = wiz
	sunrise = sun


# ------------------------------------------------------------------ per frame
func update(delta: float) -> void:
	clock += delta
	var chaos := float(hour) / 6.0
	if witching or wizard:
		chaos = 1.0
	# the mood of the night: warm and elegant at midnight, stranger every hour, gold at sunrise
	var want_tint := Color(1.0, 0.97, 0.9).lerp(Color(0.84, 0.92, 0.95), chaos)
	var want_lum := 1.0 - 0.16 * chaos
	if witching:
		want_tint = Color(0.82, 0.62, 1.0)
		want_lum = 0.8
	if wizard:
		want_tint = Color(0.9, 0.5, 0.75)
		want_lum = 0.7
	if sunrise:
		want_tint = Color(1.12, 1.02, 0.8)
		want_lum = 1.1
	tint = tint.lerp(want_tint, minf(1.0, delta * 1.2))
	lum = lerpf(lum, want_lum, minf(1.0, delta * 1.2))
	view.weather_tint = tint
	view.weather_lum = lum
	view.gi_light.light_color = Color(1.0, 0.96, 0.9) * tint
	view.env.ambient_light_color = Color(0.75, 0.78, 0.95) * tint
	if hour >= 1 and not sunrise and randf() < delta * (0.05 + 0.12 * chaos):
		view.flicker = 1.0                         # the lights get less reliable as the night goes on
	# elevator: between rides the doors open now and then and the bellhop looks out
	if door_hold > 0.0:
		door_hold -= delta
		if door_hold <= 0.0:
			door_want = 1.0
	elif fmod(clock, 9.0) < delta and door_want > 0.5 and not wizard:
		door_want = 0.0
		door_hold = 1.3
	if wizard and door_hold <= 0.0:
		door_want = 0.5 + 0.5 * sin(clock * 6.0)       # out of control
	door_open = move_toward(door_open, door_want, delta * 2.6)
	for d in doors:
		var w := lerpf(1.0, 0.16, door_open)
		d.scale.x = w
		d.position.x = -float(d.get_meta("sx")) * 0.53 * w
	bellhop.visible = not (wizard or ready13)
	bellhop.position.y = 2.6 + 0.08 * sin(clock * 2.2)
	bellhop.rotation.z = 0.08 * sin(clock * 1.6)
	eye.visible = wizard or ready13
	eye.scale = Vector3.ONE * (1.0 + 0.15 * sin(clock * 5.0))
	car_light.light_color = Color(1.0, 0.15, 0.1) if eye.visible else Color(0.75, 0.5, 1.0)
	car_light.light_energy = (0.5 + 0.4 * door_open) * (0.6 + 0.4 * sin(clock * 11.0) if chaos > 0.4 else 1.0)
	needle_spin = maxf(0.0, needle_spin - delta)
	if needle_spin > 0.0:
		needle_a += delta * 14.0
	elif wizard:
		needle_a += delta * 9.0
	else:
		needle_a = lerp_angle(needle_a, needle_want + 0.05 * sin(clock * 7.0) * chaos, minf(1.0, delta * 6.0))
	needle.rotation.z = needle_a
	# suitcase: breathes when shut, gapes and snaps when open
	chomp_t = maxf(0.0, chomp_t - delta)
	bag_k = move_toward(bag_k, 1.0 if bag_open else 0.0, delta * 3.0)
	var snap := sin(clock * 30.0) * chomp_t + (0.25 * sin(clock * 9.0) if wizard else 0.0)
	bag.scale = Vector3(1.0 + 0.03 * sin(clock * 1.9), 0.82 + 0.2 * bag_k + 0.03 * sin(clock * 1.9) + 0.18 * snap, 1.0)
	bag.rotation.x = -0.12 * bag_k + 0.1 * snap
	bag.rotation.z = 0.04 * sin(clock * 1.3)
	var party := chomp_t > 0.0 or wizard
	for i in range(socks.size()):
		socks[i].visible = party
		if party:
			var a := clock * (2.2 + 0.4 * i) + i * 2.1
			socks[i].position = bag.position + Vector3(cos(a) * 1.5, 3.2 + 0.7 * sin(a * 1.7), sin(a) * 0.9)
			socks[i].rotation.z = a
	# bell: rings, and summons bigger and angrier staff
	bell_t = maxf(0.0, bell_t - delta)
	var ring := bell_t / 0.35
	bell.scale = Vector3(1.0 + 0.16 * ring, 1.0 - 0.22 * ring, 1.0 + 0.16 * ring)
	bell.rotation.z = 0.12 * sin(clock * 50.0) * ring
	var gold := wizard and boss_on
	bell_mat.emission = Color(0.5, 0.33, 0.05) * (1.2 + 5.0 * ring + (2.5 + 1.5 * sin(clock * 6.0) if gold else 0.0))
	staff_up = maxf(0.0, staff_up - delta)
	staff.visible = staff_up > 0.0 and not boss_on
	staff.position.y = 1.0 + 1.5 * minf(1.0, staff_up * 2.0) + 0.05 * sin(clock * 8.0)
	staff.scale = Vector3.ONE * (0.8 + 0.035 * dings)
	boss_up = move_toward(boss_up, 1.0 if boss_on else 0.0, delta * 1.4)
	boss.visible = boss_up > 0.02
	boss.position.y = -1.5 + 4.6 * boss_up + 0.15 * sin(clock * 3.0)
	boss.rotation.z = 0.07 * sin(clock * 4.0)
	# bathtub: bubbles all night, a flood when it overflows
	foam.amount = 26
	foam.speed_scale = 1.0 + 0.6 * tub_level + (2.2 if tub_over else 0.0)
	foam.initial_velocity_max = 1.6 + (3.0 if tub_over else 0.6 * tub_level)
	tub.rotation.z = 0.03 * sin(clock * 1.1) + (0.08 * sin(clock * 13.0) if tub_over else 0.0)
	tub.position.y = tub_h + 0.06 * sin(clock * 1.7)
	# pianist
	piano_t = maxf(0.0, piano_t - delta)
	pianist.position.y = 2.5 + 0.07 * sin(clock * (4.0 + 6.0 * chaos)) + 0.5 * piano_t
	pianist.rotation.z = 0.06 * sin(clock * 3.1) + 0.3 * piano_t * sin(clock * 30.0)
	# the housekeeping witch crosses the table on her broom
	if witch_t >= 0.0:
		witch_t += delta
		var u := witch_t / 2.4
		witch.visible = true
		witch.position = view.p3(8.0 - 15.0 * u, 12.0 + 6.0 * sin(u * PI), 4.2 + 0.5 * sin(u * 9.0))
		if u >= 1.0:
			witch_t = -1.0
			witch.visible = false
	# a guest opens a door on the corridor
	guest_t = maxf(0.0, guest_t - delta)
	guest.visible = guest_t > 0.0
	guest.position.y = 1.4 + 1.3 * minf(1.0, (2.6 - guest_t) * 3.0) * minf(1.0, guest_t * 3.0)
	# drifting ghosts: none at midnight, more of them every hour
	var n := 0 if sunrise else clampi(hour - 1 + (2 if witching or wizard else 0), 0, ghosts.size())
	for i in range(ghosts.size()):
		var s := ghosts[i]
		var want := 0.55 if i < n else 0.0
		s.modulate.a = move_toward(s.modulate.a, want, delta * 0.5)
		s.visible = s.modulate.a > 0.01
		var a := clock * (0.21 + 0.07 * i) + i * 2.3
		s.position = view.p3(-0.7 + 6.5 * sin(a), 22.0 + 7.0 * sin(a * 0.63 + i), 3.4 + 0.5 * sin(a * 2.0))
	# the jars glow brighter as they charge, and flash when the monster wakes
	alive_t = maxf(0.0, alive_t - delta)
	var zap := 1.0 if (alive_t > 0.0 and fmod(clock * 16.0, 2.0) > 1.0) else 0.0
	jar_light.light_energy = 0.3 + 1.6 * charge + 4.0 * zap
	var shake := 0.05 * charge + 0.25 * minf(alive_t, 1.0)
	for i in range(view.bumper_caps.size()):
		view.bumper_caps[i].rotation.z = shake * sin(clock * (19.0 + 3.0 * i))
	if cap_ball:
		cap_t = maxf(0.0, cap_t - delta)
		cap_ball.position = cap_home + Vector3(0, 0, -0.55 * sin(cap_t / 0.35 * PI))
	# the clock: the hour hand creeps toward six, the minute hand never stops
	hand_a = lerp_angle(hand_a, float(hour) * TAU / 12.0, minf(1.0, delta * 1.5))
	hand_hour.rotation.y = -hand_a
	hand_min.rotation.y = -clock * (0.5 + 2.5 * chaos)
