extends Node3D

# Moving city traffic. Cars follow real OSM road polylines and drive on the right side.
# Two looks: the GLB car (default) and the old box cars (F2 in game). Both are MultiMesh.

const CarModel := preload("res://scripts/car_model.gd")
const MAX_CARS := 90
const CAR_KINDS := ["primary", "secondary", "tertiary", "trunk", "primary_link", "secondary_link"]

var rng := RandomNumberGenerator.new()
var cars: Array = []          # [{route: int, s: float, speed: float, lateral: float}]
var routes: Array = []        # [{pts, cum: PackedFloat32Array, len: float}]
var body_mm: MultiMesh
var cabin_mm: MultiMesh
var wheel_mm: MultiMesh
var wheel_offsets := [Vector3(0.82, 0.32, 1.32), Vector3(-0.82, 0.32, 1.32), Vector3(0.82, 0.32, -1.3), Vector3(-0.82, 0.32, -1.3)]
var glb_wheel_local: Array = []
var _box_nodes: Array = []
var _glb_nodes: Array = []
var _glb_body: Array = []     # [{mm, offset}]
var _glb_wheels: Array = []   # [mm]
var use_glb := CarModel.USE_GLB
var paints: Array = []

func build(source_routes: Array, max_cars: int = MAX_CARS) -> void:
	rng.seed = 424242
	var candidates: Array = []
	for r in source_routes:
		if not CAR_KINDS.has(r["kind"]):
			continue
		var pts: PackedVector2Array = r["pts"]
		if pts.size() < 2:
			continue
		var cum := PackedFloat32Array()
		cum.append(0.0)
		var total := 0.0
		for i in range(pts.size() - 1):
			total += pts[i].distance_to(pts[i + 1])
			cum.append(total)
		if total < 70.0 or total > 1200.0:
			continue
		candidates.append({"pts": pts, "cum": cum, "len": total})
	if candidates.is_empty():
		return

	paints = _paints()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.72, 0.62, 4.05)
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.58, 0.52, 1.95)
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.32
	wheel_mesh.bottom_radius = 0.32
	wheel_mesh.height = 0.22
	wheel_mesh.radial_segments = 10
	wheel_mesh.rings = 1

	# Old box look.
	body_mm = _new_mm(body_mesh, _car_mat(Color(1, 1, 1), 0.25, 0.55, true), max_cars, "TrafficBodies")
	cabin_mm = _new_mm(cabin_mesh, _car_mat(Color(0.06, 0.08, 0.11), 0.08, 0.85, false), max_cars, "TrafficCabins")
	wheel_mm = _new_mm(wheel_mesh, _car_mat(Color(0.06, 0.06, 0.07), 0.9, 0.0, false), max_cars * 4, "TrafficWheels")
	_box_nodes = [get_node("TrafficBodies"), get_node("TrafficCabins"), get_node("TrafficWheels")]

	for i in max_cars:
		var ri := rng.randi() % candidates.size()
		var route: Dictionary = candidates[ri]
		var hw := _route_half_width(source_routes, route)
		cars.append({
			"pts": route["pts"],
			"cum": route["cum"],
			"len": route["len"],
			"s": rng.randf() * route["len"],
			"speed": 8.5 + rng.randf() * 6.0,
			"lateral": clampf(hw * 0.45, 1.5, 2.3),
		})
		body_mm.set_instance_color(i, paints[i % paints.size()])

	# GLB car look: one MultiMesh per part.
	glb_wheel_local = [
		Transform3D(Basis(Vector3.UP, PI), Vector3(-CarModel.WHEEL_X, CarModel.WHEEL_RADIUS + CarModel.VISUAL_Y, CarModel.AXLE_FRONT_Z)),
		Transform3D(Basis.IDENTITY, Vector3(CarModel.WHEEL_X, CarModel.WHEEL_RADIUS + CarModel.VISUAL_Y, CarModel.AXLE_FRONT_Z)),
		Transform3D(Basis(Vector3.UP, PI), Vector3(-CarModel.WHEEL_X, CarModel.WHEEL_RADIUS + CarModel.VISUAL_Y, CarModel.AXLE_REAR_Z)),
		Transform3D(Basis.IDENTITY, Vector3(CarModel.WHEEL_X, CarModel.WHEEL_RADIUS + CarModel.VISUAL_Y, CarModel.AXLE_REAR_Z)),
	]
	if CarModel._ensure_loaded():
		var offset := Transform3D(Basis.IDENTITY, Vector3(0.0, CarModel.VISUAL_Y, 0.0))
		for part in CarModel._parts(CarModel._body_mesh, true):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = (part["key"] as String).begins_with("Paint")
			mm.mesh = part["mesh"]
			mm.instance_count = max_cars
			for i in max_cars:
				if mm.use_colors:
					mm.set_instance_color(i, paints[i % paints.size()])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "TrafficGLB_" + str(part.get("name", part["key"]))
			mmi.multimesh = mm
			mmi.material_override = part["mat"]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
			_glb_body.append({"mm": mm, "offset": offset})
			_glb_nodes.append(mmi)
		for part in CarModel._parts(CarModel._wheel_mesh, false):
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part["mesh"]
			mm.instance_count = max_cars * 4
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "TrafficGLBWheel_" + str(part.get("name", part["key"]))
			mmi.multimesh = mm
			mmi.material_override = part["mat"]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
			_glb_wheels.append(mm)
			_glb_nodes.append(mmi)
	else:
		use_glb = false

	_apply_mode()
	_update_transforms()

func set_glb_mode(on: bool) -> void:
	if on and _glb_nodes.is_empty():
		return
	use_glb = on
	_apply_mode()

func _apply_mode() -> void:
	for n in _box_nodes:
		(n as Node3D).visible = not use_glb
	for n in _glb_nodes:
		(n as Node3D).visible = use_glb

func _paints() -> Array:
	return [
		Color(0.93, 0.93, 0.93), Color(0.78, 0.8, 0.83), Color(0.14, 0.14, 0.15),
		Color(0.6, 0.1, 0.08), Color(0.08, 0.2, 0.5), Color(0.32, 0.33, 0.35),
		Color(0.95, 0.8, 0.1), Color(0.95, 0.95, 0.93),
		Color(0.95, 0.8, 0.1), Color(0.85, 0.86, 0.88),   # taxis
	]

func _car_mat(color: Color, roughness: float, metallic: float, tint_by_instance: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.vertex_color_use_as_albedo = tint_by_instance
	return m

func _new_mm(mesh: Mesh, mat: Material, count: int, node_name: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mm

func _route_half_width(source_routes: Array, route: Dictionary) -> float:
	for r in source_routes:
		if r["pts"] == route["pts"]:
			return r["hw"]
	return 3.0

func _process(delta: float) -> void:
	if cars.is_empty():
		return
	for c in cars:
		c["s"] = fmod(float(c["s"]) + float(c["speed"]) * delta, float(c["len"]))
	_update_transforms()

func _update_transforms() -> void:
	var wheel_rot := Basis(Vector3(0, 0, 1), PI * 0.5)
	for i in cars.size():
		var c: Dictionary = cars[i]
		var pts: PackedVector2Array = c["pts"]
		var cum: PackedFloat32Array = c["cum"]
		var s: float = c["s"]
		var seg := 0
		while seg < cum.size() - 2 and cum[seg + 1] < s:
			seg += 1
		var a := pts[seg]
		var b := pts[seg + 1]
		var sl: float = cum[seg + 1] - cum[seg]
		var f := 0.0 if sl < 0.001 else clampf((s - cum[seg]) / sl, 0.0, 1.0)
		var p := a.lerp(b, f)
		var d := b - a
		if d.length() < 0.001:
			continue
		d = d.normalized()
		# Right side of travel direction: (-dz, dx).
		var lat: float = c["lateral"]
		var px := p.x - d.y * lat
		var pz := p.y + d.x * lat
		var yaw := atan2(-d.x, -d.y)
		var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(px, 0.02, pz))
		if not use_glb:
			body_mm.set_instance_transform(i, base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 0.0)))
			cabin_mm.set_instance_transform(i, base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.14, -0.15)))
			for k in wheel_offsets.size():
				wheel_mm.set_instance_transform(i * 4 + k, base * Transform3D(wheel_rot, wheel_offsets[k]))
		else:
			for entry in _glb_body:
				var mm: MultiMesh = entry["mm"]
				mm.set_instance_transform(i, base * (entry["offset"] as Transform3D))
			for mm in _glb_wheels:
				for k in 4:
					(mm as MultiMesh).set_instance_transform(i * 4 + k, base * (glb_wheel_local[k] as Transform3D))
