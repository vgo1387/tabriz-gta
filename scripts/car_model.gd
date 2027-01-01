extends RefCounted

# Shared car model helper. The GLB car (car_model/rs6/rs6_real.glb) is loaded at runtime
# with GLTFDocument, so the project needs no Godot import step for it.
# Switch: press F2 in game to swap between the box cars and the GLB cars.

const GLB_PATH := "res://assets/vehicles/real/vinish/realistic-cars/executive-sedan.glb"
const USE_GLB := true
const WHEEL_RADIUS := 0.345
const WHEEL_X := 0.80
const AXLE_FRONT_Z := 1.49
const AXLE_REAR_Z := -1.49
# Vinish car: wheels at y=0.345, body origin on the ground plane.
const VISUAL_Y := 0.0

static var _model: Node3D = null
static var _body_mesh: Mesh = null
static var _wheel_mesh: Mesh = null
static var _body_part_nodes: Array = []
static var _parts_cache: Dictionary = {}

static func cleanup() -> void:
	if _model != null and is_instance_valid(_model):
		_model.free()
	_model = null
	_body_mesh = null
	_wheel_mesh = null
	_body_part_nodes.clear()
	_parts_cache.clear()

static func _ensure_loaded() -> bool:
	if _model != null:
		return true
	if not FileAccess.file_exists(GLB_PATH):
		push_warning("Car GLB not found: " + GLB_PATH)
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(GLB_PATH, state) != OK:
		push_warning("Car GLB failed to load")
		return false
	_model = doc.generate_scene(state)
	if _model == null:
		return false
	var body := _model.find_child("Body", true, false)
	var wheel := _model.find_child("Wheel_FL", true, false)
	if body is MeshInstance3D:
		_body_mesh = (body as MeshInstance3D).mesh
	if wheel is MeshInstance3D:
		_wheel_mesh = (wheel as MeshInstance3D).mesh
	for c in _model.get_children():
		if c is MeshInstance3D:
			var nm := (c as Node3D).name
			if nm in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
				continue
			_body_part_nodes.append(c)
	return _body_mesh != null and _wheel_mesh != null

static func _parts(mesh: Mesh, tint_paint: bool) -> Array:
	var is_body := (mesh == _body_mesh)
	var is_wheel := (mesh == _wheel_mesh)
	var cache_key := ("b" if is_body else ("w" if is_wheel else "o")) + ("_t" if tint_paint else "")
	if _parts_cache.has(cache_key):
		return _parts_cache[cache_key]
	var out: Array = []
	if is_body:
		for n in _body_part_nodes:
			var mi := n as MeshInstance3D
			var m := mi.mesh
			var mat := mi.mesh.surface_get_material(0)
			var key := "Other"
			var sm: Material = null
			if mat is StandardMaterial3D:
				key = (mat as StandardMaterial3D).resource_name
				if key == "":
					key = "Other"
				sm = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				if tint_paint and key.begins_with("Paint"):
					(sm as StandardMaterial3D).albedo_color = Color(1.0, 1.0, 1.0)
					(sm as StandardMaterial3D).vertex_color_use_as_albedo = true
			else:
				sm = mat
			out.append({"key": key, "name": (n as Node3D).name, "mesh": m, "mat": (sm if sm != null else mat), "paint": key.begins_with("Paint")})
	elif is_wheel:
		var wn := _model.find_child("Wheel_FL", true, false) as MeshInstance3D
		var m := wn.mesh
		var mat := wn.mesh.surface_get_material(0)
		var key := "Other"
		var sm: Material = null
		if mat is StandardMaterial3D:
			key = (mat as StandardMaterial3D).resource_name
			if key == "":
				key = "Other"
			sm = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		else:
			sm = mat
		out.append({"key": key, "name": "Wheel", "mesh": m, "mat": (sm if sm != null else mat), "paint": false})
	else:
		for i in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(i)
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mat := mesh.surface_get_material(i)
			var key := "Other"
			if mat is StandardMaterial3D:
				var smm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				key = smm.resource_name if smm.resource_name != "" else "Other"
				if tint_paint and key.begins_with("Paint"):
					smm.albedo_color = Color(1.0, 1.0, 1.0)
					smm.vertex_color_use_as_albedo = true
				mat = smm
			out.append({"key": key, "name": key, "mesh": m, "mat": mat, "paint": key.begins_with("Paint")})
	_parts_cache[cache_key] = out
	return out

static func make_multimeshes(parent: Node3D, bases: Array, paints: Array, prefix: String) -> Array:
	var out: Array = []
	if not _ensure_loaded():
		return out
	var offset := Transform3D(Basis.IDENTITY, Vector3(0.0, VISUAL_Y, 0.0))
	for part in _parts(_body_mesh, true):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = part["paint"]
		mm.mesh = part["mesh"]
		mm.instance_count = bases.size()
		for i in bases.size():
			mm.set_instance_transform(i, (bases[i] as Transform3D) * offset)
			if mm.use_colors:
				mm.set_instance_color(i, paints[i] if i < paints.size() else Color(0.7, 0.7, 0.7))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + "_" + str(part["name"])
		mmi.multimesh = mm
		mmi.material_override = part["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mmi)
		out.append(mmi)
	var wheel_local: Array = [
		Transform3D(Basis(Vector3.UP, PI), Vector3(-WHEEL_X, WHEEL_RADIUS + VISUAL_Y, AXLE_FRONT_Z)),
		Transform3D(Basis.IDENTITY, Vector3(WHEEL_X, WHEEL_RADIUS + VISUAL_Y, AXLE_FRONT_Z)),
		Transform3D(Basis(Vector3.UP, PI), Vector3(-WHEEL_X, WHEEL_RADIUS + VISUAL_Y, AXLE_REAR_Z)),
		Transform3D(Basis.IDENTITY, Vector3(WHEEL_X, WHEEL_RADIUS + VISUAL_Y, AXLE_REAR_Z)),
	]
	for part in _parts(_wheel_mesh, false):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = false
		mm.mesh = part["mesh"]
		mm.instance_count = bases.size() * 4
		for i in bases.size():
			var b: Transform3D = bases[i]
			for k in 4:
				mm.set_instance_transform(i * 4 + k, b * (wheel_local[k] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = prefix + "_" + str(part["name"])
		mmi.multimesh = mm
		mmi.material_override = part["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(mmi)
		out.append(mmi)
	return out

static func build_player_visual(visual: Node3D) -> Dictionary:
	if not _ensure_loaded():
		return {}
	var inst := _model.duplicate() as Node3D
	if inst == null:
		return {}
	inst.position = Vector3(0.0, VISUAL_Y, 0.0)
	visual.add_child(inst)
	var wheels: Array = []
	var bases: Array = []
	var positions: Array = []
	for nm in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var n := inst.find_child(nm, true, false) as Node3D
		wheels.append(n)
		if n != null:
			bases.append(n.transform.basis)
			positions.append(n.transform.origin)
		else:
			bases.append(Basis.IDENTITY)
			positions.append(Vector3.ZERO)
	return {"root": inst, "wheels": wheels, "bases": bases, "positions": positions}
