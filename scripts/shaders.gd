class_name Shaders
extends Node
## Getting the graphics chip ready. It has to build a small program for each kind of material
## before it can draw it, and on a Pi that takes most of a second each. The tables share about
## two dozen kinds between them (assets/shaders.json, made by tools/find_shaders.py). They are
## all built once, behind the loading picture, and kept, so no table has to wait for them.

const LIST := "res://assets/shaders.json"

static var by_code := {}      # shader text -> Shader, so each is only ever built once
static var keep: Array = []   # one material of every kind; while it exists, so does its program


static func from(code: String) -> Shader:
	if not by_code.has(code):
		var s := Shader.new()
		s.code = code
		by_code[code] = s
	return by_code[code]


static func props(m: Object) -> Dictionary:
	## The settings that decide which program an object needs: its switches and choices. Colours,
	## amounts and pictures do not matter.
	var out := {}
	for p in m.get_property_list():
		if (p["type"] == TYPE_BOOL or p["type"] == TYPE_INT) and int(p["usage"]) & PROPERTY_USAGE_STORAGE:
			if p["name"] not in ["render_priority", "outline_render_priority", "layers", "cast_shadow", "visible", "amount", "emitting",
					"font_size", "outline_size", "pixel_size", "hframes", "vframes", "frame", "seed", "process_mode", "process_priority",
					"physics_interpolation_mode", "gi_mode", "visibility_parent", "resource_local_to_scene", "top_level", "auto_translate_mode",
					"process_thread_group", "process_thread_group_order", "process_thread_messages", "process_physics_priority", "rotation_order",
					"rotation_edit_mode", "horizontal_alignment", "vertical_alignment", "autowrap_mode", "autowrap_trim_flags", "justification_flags",
					"text_direction", "structured_text_bidi_override", "uppercase", "centered", "flip_h", "flip_v", "region_enabled", "axis",
					"lightmap_texel_scale", "gi_lightmap_texel_scale", "ignore_occlusion_culling", "metadata/_gltf_primary_texture_coord", "visibility_range_fade_mode"]:
				var v = m.get(p["name"])
				if v != null and v != ClassDB.class_get_property_default_value(m.get_class(), p["name"]):
					out[p["name"]] = v
	return out


static func list(node: Node, out: Dictionary, own: Dictionary, lamps: Array) -> void:
	## Every kind of thing drawn under a node. Used by --shaderlist. own: scenery parts and the
	## material each has when its picture is taken. lamps: the table's extra lamps, because a part
	## within reach of one needs a different program.
	if node is SubViewport:
		return
	var lit := false
	if node is GeometryInstance3D:
		var box: AABB = node.global_transform * node.get_aabb()
		for l in lamps:
			if box.grow(l.omni_range + 3.0).has_point(l.global_position):
				lit = true
	if node is Sprite3D or node is Label3D:
		var e := {"kind": node.get_class(), "props": props(node)}
		if lit:
			e["lamp"] = true
		out[JSON.stringify(e)] = e
	elif node is GeometryInstance3D:
		var kind := "mesh"
		var mats: Array = []
		var mesh: Mesh = null
		if node is MultiMeshInstance3D:
			kind = "multi"
			mesh = node.multimesh.mesh if node.multimesh else null
		elif node is CPUParticles3D:
			kind = "particles"
			mesh = node.mesh
		elif node is MeshInstance3D:
			mesh = node.mesh
		if node.material_override is ShaderMaterial and kind == "multi":
			var cm := {"kind": "custom multi", "props": {}}
			if lit:
				cm["lamp"] = true
			out[JSON.stringify(cm)] = cm
		elif node.material_override is ShaderMaterial and lit:
			out["custom lit"] = {"kind": "custom", "props": {}, "lamp": true}
			out["ball lit"] = {"kind": "ball", "props": {}, "lamp": true}
		if own.get(node) is Material:
			mats.append(own[node])
		elif node.material_override and not own.has(node):
			mats.append(node.material_override)
		elif mesh:
			for i in range(mesh.get_surface_count()):
				var m: Material = node.get_active_material(i) if node is MeshInstance3D else mesh.surface_get_material(i)
				if m:
					mats.append(m)
		for m in mats:
			if m is StandardMaterial3D:
				var e := {"kind": kind, "props": props(m)}
				if lit:
					e["lamp"] = true
				out[JSON.stringify(e)] = e
	for c in node.get_children():
		list(c, out, own, lamps)


func build_all(vp: SubViewport, fancy: bool, codes: Array, progress: Callable) -> void:
	## Draws one small thing of every kind, a frame each, in the same picture the table will use.
	if not FileAccess.file_exists(LIST):
		return
	var all = JSON.parse_string(FileAccess.get_file_as_string(LIST))
	if not all is Array:
		return
	var was_off := vp.disable_3d
	vp.disable_3d = false
	var stage := TableView.new()          # only its light, sky and camera
	vp.add_child(stage)
	stage._environment(fancy)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var at := stage.cam.global_transform * Vector3(0, 0, -20.0)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 12.0
	stage.add_child(lamp)
	lamp.global_position = at + Vector3(0, 1, 1)
	var total: int = all.size() + codes.size()
	for i in range(total):
		var node: GeometryInstance3D
		if i < codes.size():
			var sm := ShaderMaterial.new()
			sm.shader = from(codes[i])
			keep.append(sm)
			node = MeshInstance3D.new()
			node.mesh = quad
			node.material_override = sm
		else:
			node = _make(all[i - codes.size()], quad)
		lamp.visible = i >= codes.size() and all[i - codes.size()].has("lamp")
		stage.add_child(node)
		node.global_position = at
		progress.call(float(i) / total)
		await get_tree().process_frame
		await get_tree().process_frame
		node.queue_free()
	progress.call(1.0)
	stage.queue_free()
	vp.disable_3d = was_off
	await get_tree().process_frame


func _make(e: Dictionary, quad: Mesh) -> GeometryInstance3D:
	var kind := String(e["kind"])
	if kind == "Sprite3D" or kind == "Label3D":
		var s: GeometryInstance3D = Sprite3D.new() if kind == "Sprite3D" else Label3D.new()
		for k in e["props"]:
			s.set(k, e["props"][k])
		if s is Sprite3D:
			s.texture = load("res://assets/art/glow.png")
		else:
			s.text = "A"
		return s
	if kind == "custom multi":
		return _multi(quad, keep[1])          # the scenery picture, on parts drawn many at once
	if kind == "custom" or kind == "ball":
		var c := MeshInstance3D.new()
		c.mesh = quad
		c.material_override = keep[0 if kind == "ball" else 1]
		return c
	var m := StandardMaterial3D.new()
	for k in e["props"]:
		m.set(k, e["props"][k])
	keep.append(m)
	if kind == "multi" or (kind == "particles" and e.has("lamp")):
		return _multi(quad, m)
	if kind == "particles":
		var p := CPUParticles3D.new()
		p.mesh = quad
		p.material_override = m
		p.amount = 2
		p.explosiveness = 1.0
		p.preprocess = 0.2
		p.gravity = Vector3.ZERO
		p.emitting = true
		return p
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.material_override = m
	return n


func _multi(mesh: Mesh, m: Material) -> GeometryInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	return mi
