class_name PinPhysics
extends RefCounted
## Purpose-built pinball physics.
##
## The ball lives on the 2D plane of the playfield (x across, y down the table)
## and collides with line segments, circles and the two flippers. Running our
## own solver at 480 Hz keeps fast shots from tunnelling and costs far less on
## a Raspberry Pi than a general 3D engine. Ramps are guided 3D paths.

const SUBSTEPS := 8
const MAX_SPEED := 110.0
const FLIP_UP_SPEED := 19.0     # rad/s
const FLIP_DOWN_SPEED := 11.0
const CELL := 2.0
const COLS := 10
const ROWS := 20

const FREE := 0
const ON_RAMP := 1
const HELD := 2


class Ball:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var height := 0.0
	var state := 0
	var ramp := -1
	var ramp_s := 0.0
	var ramp_speed := 0.0
	var zones := {}
	var still := 0.0
	var age := 0.0
	var spin := Vector2.ZERO   # accumulated roll, for the visual only


class Flipper:
	var pivot := Vector2.ZERO
	var length := 3.0
	var rest := 0.0
	var up := 0.0
	var angle := 0.0
	var ang_vel := 0.0
	var sgn := 1.0
	var r0 := 0.4
	var r1 := 0.28
	var pressed := false

	func dir() -> Vector2:
		return Vector2(sgn * cos(angle), sin(angle))


var R := 0.53
var gravity := 44.0
var gx := 0.0               # sideways pull, for tables that tip the room (Bad Medicine)
var base_r := 0.53
var wells: Array = []        # gravity wells: [x, y, radius, pull]. The pull fades to nothing at the radius.
var drag := 0.0             # extra air resistance above drag_y (thick atmospheres)
var drag_y := 19.0
var bumpers_on := true      # false lets balls roll over the bumpers (they have sunk into the cushion)
var ball_time := 1.0        # below 1 slows the balls but not the flippers (time dilation)
var drain_y := 39.3
var lane_x := 8.6

var s_ax := PackedFloat32Array()
var s_ay := PackedFloat32Array()
var s_bx := PackedFloat32Array()
var s_by := PackedFloat32Array()
var s_nx := PackedFloat32Array()
var s_ny := PackedFloat32Array()
var s_e := PackedFloat32Array()
var s_one := PackedByteArray()
var s_on := PackedByteArray()
var s_type := PackedByteArray()   # 0 wall, 1 sling, 2 target (drop / standup)
var s_kind: Array[String] = []

var c_x := PackedFloat32Array()
var c_y := PackedFloat32Array()
var c_r := PackedFloat32Array()
var c_e := PackedFloat32Array()
var c_bump := PackedInt32Array()   # bumper index or -1

var grid_s: Array = []
var grid_c: Array = []

var sen_id: Array[String] = []
var sen_p: Array[Vector2] = []
var sen_r := PackedFloat32Array()

var ramp_zone: Array[Rect2] = []
var ramp_dir: Array[Vector2] = []
var ramp_pts: Array = []      # Array of PackedVector3Array (x, height, y)
var ramp_len: Array = []      # Array of PackedFloat32Array, cumulative length
var ramp_id: Array[String] = []

var flippers: Array[Flipper] = []
var balls: Array[Ball] = []
var events: Array = []        # [name, id, value, ball]
var flippers_enabled := true
var mov_p: Array[Vector2] = []       # moving round obstacles (position set by the game each frame)
var mov_r := PackedFloat32Array()


func setup(t: Dictionary) -> void:
	R = t["ball_r"]
	base_r = R
	gravity = t["gravity"]
	drain_y = t["drain_y"]
	lane_x = t["walls"][1]
	for s in t["segs"]:
		var a := Vector2(s["a"][0], s["a"][1])
		var b := Vector2(s["b"][0], s["b"][1])
		var d := b - a
		var n := Vector2(-d.y, d.x).normalized()
		s_ax.append(a.x)
		s_ay.append(a.y)
		s_bx.append(b.x)
		s_by.append(b.y)
		s_nx.append(n.x)
		s_ny.append(n.y)
		s_e.append(s["e"])
		s_one.append(int(s["one"]))
		s_on.append(1)
		var k: String = s["k"]
		s_kind.append(k)
		var ty := 0
		if k.begins_with("sling"):
			ty = 1
		elif k.begins_with("drop") or k.begins_with("stand") or k.begins_with("rock"):
			ty = 2
		s_type.append(ty)
	for c in t["circles"]:
		c_x.append(c["c"][0])
		c_y.append(c["c"][1])
		c_r.append(c["r"])
		c_e.append(c["e"])
		var k: String = c["k"]
		c_bump.append(int(k.substr(6)) if k.begins_with("bumper") else -1)
	_build_grid()
	for s in t["sensors"]:
		sen_id.append(s["id"])
		sen_p.append(Vector2(s["p"][0], s["p"][1]))
		sen_r.append(s["r"])
	for r in t["ramps"]:
		var z: Array = r["zone"]
		ramp_zone.append(Rect2(z[0], z[1], z[2] - z[0], z[3] - z[1]))
		var rd: Array = r.get("dir", [0.0, -1.0])
		ramp_dir.append(Vector2(rd[0], rd[1]).normalized())
		ramp_id.append(r["id"])
		var raw: Array[Vector3] = []
		for p in r["path"]:
			raw.append(Vector3(p[0], p[2], p[1]))
		var pts := _smooth(raw)
		var cum := PackedFloat32Array()
		var total := 0.0
		cum.append(0.0)
		for i in range(1, pts.size()):
			total += pts[i].distance_to(pts[i - 1])
			cum.append(total)
		ramp_pts.append(pts)
		ramp_len.append(cum)
	for f in t["flippers"]:
		var fl := Flipper.new()
		fl.pivot = Vector2(f["pivot"][0], f["pivot"][1])
		fl.length = f["len"]
		fl.rest = deg_to_rad(f["rest"])
		fl.up = deg_to_rad(f["up"])
		fl.angle = fl.rest
		fl.sgn = 1.0 if f["side"] == "l" else -1.0
		fl.r0 = f["r0"]
		fl.r1 = f["r1"]
		flippers.append(fl)


func _smooth(raw: Array[Vector3]) -> PackedVector3Array:
	# Catmull-Rom through the control points.
	var out := PackedVector3Array()
	var n := raw.size()
	for i in range(n - 1):
		var p0: Vector3 = raw[max(i - 1, 0)]
		var p1: Vector3 = raw[i]
		var p2: Vector3 = raw[i + 1]
		var p3: Vector3 = raw[min(i + 2, n - 1)]
		for j in range(8):
			var u := j / 8.0
			var u2 := u * u
			var u3 := u2 * u
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * u + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * u2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * u3))
	out.append(raw[n - 1])
	return out


func _build_grid() -> void:
	grid_s.clear()
	grid_c.clear()
	var m := maxf(R, base_r * 1.7) + 0.3      # room for the ball at its largest
	for row in range(ROWS):
		for col in range(COLS):
			var x0 := -10.0 + col * CELL - m
			var y0 := row * CELL - m
			var x1 := x0 + CELL + 2.0 * m
			var y1 := y0 + CELL + 2.0 * m
			var ls := PackedInt32Array()
			for i in range(s_ax.size()):
				if maxf(s_ax[i], s_bx[i]) < x0 or minf(s_ax[i], s_bx[i]) > x1:
					continue
				if maxf(s_ay[i], s_by[i]) < y0 or minf(s_ay[i], s_by[i]) > y1:
					continue
				ls.append(i)
			var lc := PackedInt32Array()
			for i in range(c_x.size()):
				if c_x[i] + c_r[i] < x0 or c_x[i] - c_r[i] > x1:
					continue
				if c_y[i] + c_r[i] < y0 or c_y[i] - c_r[i] > y1:
					continue
				lc.append(i)
			grid_s.append(ls)
			grid_c.append(lc)


func set_kind_active(kind: String, on: bool) -> void:
	for i in range(s_kind.size()):
		if s_kind[i] == kind:
			s_on[i] = 1 if on else 0


func add_ball(p: Vector2, v: Vector2 = Vector2.ZERO) -> Ball:
	var b := Ball.new()
	b.pos = p
	b.vel = v
	balls.append(b)
	return b


func remove_ball(b: Ball) -> void:
	balls.erase(b)


func lane_ball() -> Ball:
	## A ball sitting in the plunger lane, if any.
	for b in balls:
		if b.state == FREE and b.pos.x > lane_x and b.pos.y > 30.0:
			return b
	return null


func launch(strength: float) -> bool:
	var fired := false
	for b in balls:
		if b.state == FREE and b.pos.x > lane_x and b.pos.y > 36.3 and absf(b.vel.y) < 6.0:
			b.vel = Vector2(0.0, -(61.0 + 19.0 * clampf(strength, 0.0, 1.0)))
			fired = true
	return fired


func nudge(impulse: Vector2) -> void:
	for b in balls:
		if b.state == FREE and b.pos.x < lane_x:
			b.vel += impulse


func hold(b: Ball, at: Vector2) -> void:
	b.state = HELD
	b.pos = at
	b.vel = Vector2.ZERO
	b.height = -0.35


func release(b: Ball, at: Vector2, v: Vector2) -> void:
	b.state = FREE
	b.pos = at
	b.vel = v
	b.height = 0.0
	b.still = 0.0


func step(dt: float) -> void:
	var n := maxi(1, roundi(dt * 60.0 * SUBSTEPS))      # always 480 a second, however long the frame
	var h := dt / n
	for _i in range(n):
		_step_flippers(h)
		for b in balls:
			if b.state == FREE:
				_step_ball(b, h * ball_time)
			elif b.state == ON_RAMP:
				_step_ramp(b, h * ball_time)
		if balls.size() > 1:
			_ball_vs_ball()
		_sensors()
	# housekeeping once per frame
	for b in balls:
		b.age += dt
		if b.state != FREE:
			continue
		if b.pos.y > drain_y and b.pos.x < lane_x:
			events.append(["drain", "", 0.0, b])
			continue
		if b.vel.length_squared() < 1.0 and b.pos.x < lane_x:
			var cradled := false
			for f in flippers:
				if b.pos.distance_squared_to(f.pivot) < 20.0:
					cradled = true
			b.still = 0.0 if cradled else b.still + dt
			if b.still > 2.5:
				b.still = 0.0
				b.vel = Vector2(randf_range(-9.0, 9.0), randf_range(-16.0, -8.0))
				events.append(["stuck", "", 0.0, b])
				if OS.has_environment("PIN_DEBUG"):
					print("STUCK ", b.pos.snapped(Vector2(0.1, 0.1)))
		else:
			b.still = 0.0


func _step_flippers(h: float) -> void:
	for f in flippers:
		var want := f.pressed and flippers_enabled
		if want:
			if f.angle > f.up:
				f.ang_vel = -FLIP_UP_SPEED
				f.angle += f.ang_vel * h
				if f.angle <= f.up:
					f.angle = f.up
			else:
				f.ang_vel = 0.0
		else:
			if f.angle < f.rest:
				f.ang_vel = FLIP_DOWN_SPEED
				f.angle += f.ang_vel * h
				if f.angle >= f.rest:
					f.angle = f.rest
			else:
				f.ang_vel = 0.0


func _step_ball(b: Ball, h: float) -> void:
	var vx := b.vel.x + gx * h
	var vy := b.vel.y + gravity * h
	for w in wells:
		var wx: float = w[0] - b.pos.x
		var wy: float = w[1] - b.pos.y
		var wd := sqrt(wx * wx + wy * wy)
		if wd < w[2] and wd > 0.05:
			var pull: float = w[3] * (1.0 - wd / w[2]) * h / wd
			vx += wx * pull
			vy += wy * pull
	var damp := 1.0 - (0.05 + (drag if b.pos.y < drag_y else 0.0)) * h
	vx *= damp
	vy *= damp
	var sp2 := vx * vx + vy * vy
	if sp2 > MAX_SPEED * MAX_SPEED:
		var k := MAX_SPEED / sqrt(sp2)
		vx *= k
		vy *= k
	var px := b.pos.x + vx * h
	var py := b.pos.y + vy * h
	b.spin += Vector2(vx, vy) * h

	var col := clampi(int((px + 10.0) / CELL), 0, COLS - 1)
	var row := clampi(int(py / CELL), 0, ROWS - 1)
	var cell := row * COLS + col
	var R2 := R * R

	for i in grid_s[cell]:
		if s_on[i] == 0:
			continue
		var ax := s_ax[i]
		var ay := s_ay[i]
		var abx := s_bx[i] - ax
		var aby := s_by[i] - ay
		var t := ((px - ax) * abx + (py - ay) * aby) / (abx * abx + aby * aby)
		t = clampf(t, 0.0, 1.0)
		var dx := px - (ax + abx * t)
		var dy := py - (ay + aby * t)
		var d2 := dx * dx + dy * dy
		if d2 >= R2 or d2 < 1e-10:
			continue
		if s_one[i] == 1 and dx * s_nx[i] + dy * s_ny[i] <= 0.0:
			continue
		var d := sqrt(d2)
		var nx := dx / d
		var ny := dy / d
		px += nx * (R - d)
		py += ny * (R - d)
		var vn := vx * nx + vy * ny
		if vn < 0.0:
			var e := s_e[i] if vn < -2.5 else 0.0
			vx -= (1.0 + e) * vn * nx
			vy -= (1.0 + e) * vn * ny
			var ty := s_type[i]
			if ty == 1:
				if vn < -5.0:
					vx += nx * 30.0
					vy += ny * 30.0 - 4.0
					events.append(["sling", s_kind[i], -vn, b])
			elif ty == 2:
				if vn < -4.0:
					events.append(["target", s_kind[i], -vn, b])
			elif vn < -12.0:
				events.append(["knock", "", -vn, b])

	for i in grid_c[cell]:
		if c_bump[i] >= 0 and not bumpers_on:
			continue
		var dx := px - c_x[i]
		var dy := py - c_y[i]
		var rr := R + c_r[i]
		var d2 := dx * dx + dy * dy
		if d2 >= rr * rr or d2 < 1e-10:
			continue
		var d := sqrt(d2)
		var nx := dx / d
		var ny := dy / d
		px += nx * (rr - d)
		py += ny * (rr - d)
		var vn := vx * nx + vy * ny
		if vn < 0.0:
			if c_bump[i] >= 0 and vn < -1.5:
				var tx := vx - vn * nx
				var ty := vy - vn * ny
				vx = nx * 40.0 + tx * 0.3
				vy = ny * 40.0 + ty * 0.3
				events.append(["bumper", str(c_bump[i]), -vn, b])
			else:
				var e := c_e[i] if vn < -2.5 else 0.0
				vx -= (1.0 + e) * vn * nx
				vy -= (1.0 + e) * vn * ny

	for i in range(mov_p.size()):
		var dx := px - mov_p[i].x
		var dy := py - mov_p[i].y
		var rr := R + mov_r[i]
		var d2 := dx * dx + dy * dy
		if d2 >= rr * rr or d2 < 1e-10:
			continue
		var d := sqrt(d2)
		var nx := dx / d
		var ny := dy / d
		px += nx * (rr - d)
		py += ny * (rr - d)
		var vn := vx * nx + vy * ny
		if vn < 0.0:
			var tx := vx - vn * nx
			var ty := vy - vn * ny
			vx = nx * 26.0 + tx * 0.5
			vy = ny * 26.0 + ty * 0.5
			events.append(["mover", str(i), -vn, b])

	# flippers
	if px < lane_x:
		for f in flippers:
			var qx := px - f.pivot.x
			var qy := py - f.pivot.y
			if qx * qx + qy * qy > 20.0:
				continue
			var dvec := f.dir()
			var t := clampf((qx * dvec.x + qy * dvec.y) / f.length, 0.0, 1.0)
			var cx := dvec.x * f.length * t
			var cy := dvec.y * f.length * t
			var dx := qx - cx
			var dy := qy - cy
			var rr := R + f.r0 + (f.r1 - f.r0) * t
			var d2 := dx * dx + dy * dy
			if d2 >= rr * rr or d2 < 1e-10:
				continue
			var d := sqrt(d2)
			var nx := dx / d
			var ny := dy / d
			px += nx * (rr - d)
			py += ny * (rr - d)
			# velocity of the flipper surface at the contact point
			var svx := -cy * f.ang_vel * f.sgn
			var svy := cx * f.ang_vel * f.sgn
			var rvx := vx - svx
			var rvy := vy - svy
			var vn := rvx * nx + rvy * ny
			if vn < 0.0:
				var e := 0.32 if vn < -3.0 else 0.0
				vx -= (1.0 + e) * vn * nx
				vy -= (1.0 + e) * vn * ny

	# ramp entrances
	if vy < -8.0:
		for i in range(ramp_zone.size()):
			# a ramp catches a ball that is moving the way its entrance faces (straight up the table by default)
			if vx * ramp_dir[i].x + vy * ramp_dir[i].y > 15.0 and ramp_zone[i].has_point(Vector2(px, py)):
				b.state = ON_RAMP
				b.ramp = i
				b.ramp_s = 0.0
				b.ramp_speed = clampf(-vy * 0.75, 16.0, 40.0)
				events.append(["ramp_enter", ramp_id[i], -vy, b])
				break

	b.pos.x = px
	b.pos.y = py
	b.vel.x = vx
	b.vel.y = vy


func _step_ramp(b: Ball, h: float) -> void:
	var pts: PackedVector3Array = ramp_pts[b.ramp]
	var cum: PackedFloat32Array = ramp_len[b.ramp]
	var total := cum[cum.size() - 1]
	b.ramp_speed = move_toward(b.ramp_speed, 21.0, 30.0 * h)
	b.ramp_s += b.ramp_speed * h
	b.spin += Vector2(0.0, -b.ramp_speed * h)
	if b.ramp_s >= total:
		var endp := pts[pts.size() - 1]
		events.append(["ramp_exit", ramp_id[b.ramp], 0.0, b])
		b.state = FREE
		b.ramp = -1
		b.height = 0.0
		b.pos = Vector2(endp.x, endp.z)
		b.vel = Vector2(0.0, 13.0)
		return
	# binary search for the segment containing ramp_s
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= b.ramp_s:
			lo = mid
		else:
			hi = mid
	var u := (b.ramp_s - cum[lo]) / maxf(cum[hi] - cum[lo], 0.0001)
	var p := pts[lo].lerp(pts[hi], u)
	b.pos = Vector2(p.x, p.z)
	b.height = p.y


func _ball_vs_ball() -> void:
	var n := balls.size()
	for i in range(n):
		var a: Ball = balls[i]
		if a.state != FREE:
			continue
		for j in range(i + 1, n):
			var c: Ball = balls[j]
			if c.state != FREE:
				continue
			var d := c.pos - a.pos
			var d2 := d.length_squared()
			if d2 >= 4.0 * R * R or d2 < 1e-10:
				continue
			var dist := sqrt(d2)
			var nrm := d / dist
			var push := (2.0 * R - dist) * 0.5
			a.pos -= nrm * push
			c.pos += nrm * push
			var rel := (c.vel - a.vel).dot(nrm)
			if rel < 0.0:
				a.vel += nrm * rel * 0.95
				c.vel -= nrm * rel * 0.95


func _sensors() -> void:
	for b in balls:
		if b.state != FREE:
			continue
		for i in range(sen_id.size()):
			var inside := b.pos.distance_squared_to(sen_p[i]) < sen_r[i] * sen_r[i]
			var was: bool = b.zones.get(i, false)
			if inside and not was:
				b.zones[i] = true
				events.append(["sensor", sen_id[i], b.vel.length(), b])
			elif was and not inside:
				b.zones[i] = false
