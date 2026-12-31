extends Node3D

# Street furniture placed along the real OSM roads: street lamps, trees, parked cars
# and roadside billboards. Everything uses MultiMesh so the draw call count stays low.

var rng := RandomNumberGenerator.new()
var lamp_count := 0
var tree_count := 0
var parked_count := 0
var billboard_count := 0

const MAX_TREES := 7000
const MAX_PARKED := 1600
const MAX_BILLBOARDS := 320
const MAP_X := 3200.0
const MAP_Z := 2450.0
const PARK_KINDS := ["residential", "unclassified", "living_street", "primary", "secondary", "tertiary"]

func _make_mm(mesh: Mesh, mat: Material, xforms: Array, colors: Array = [], node_name: String = "MultiMesh") -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors.size() > 0
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if colors.size() > 0:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	return mmi

func _metal(color: Color, roughness: float, metallic: float = 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func build(major_routes: Array, all_routes: Array) -> void:
	rng.seed = 20260101
	_build_lamps(major_routes)
	_build_trees(all_routes)
	_build_parked_cars(all_routes)
	_build_billboards(major_routes)
	print("Props: %d lamps, %d trees, %d parked cars, %d billboards" % [lamp_count, tree_count, parked_count, billboard_count])

# ---------------------------------------------------------------- lamps

func _build_lamps(routes: Array) -> void:
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.12
	pole_mesh.height = 7.6
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(2.2, 0.09, 0.09)
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.75, 0.14, 0.32)

	var poles: Array = []
	var arms: Array = []
	var heads: Array = []
	var step := 34.0
	for r in routes:
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 3.2:
			continue
		var side := 1.0
		var carry := 0.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var seg := d.length()
			if seg < 1.0:
				continue
			d /= seg
			var n := Vector2(-d.y, d.x)
			var t := step - carry
			while t < seg:
				var p := a + d * t + n * side * (hw + 1.9)
				if absf(p.x) < MAP_X and absf(p.y) < MAP_Z:
					# Local +X of the lamp points toward the road center.
					var toward := -n * side
					var ang := atan2(-toward.y, toward.x)
					var base := Transform3D(Basis(Vector3.UP, ang), Vector3(p.x, 0.0, p.y))
					poles.append(base)
					arms.append(base * Transform3D(Basis.IDENTITY, Vector3(1.0, 7.5, 0.0)))
					heads.append(base * Transform3D(Basis.IDENTITY, Vector3(1.92, 7.4, 0.0)))
					lamp_count += 1
				side = -side
				t += step
			carry = seg - (t - step)
	if poles.is_empty():
		return
	var pole_mat := _metal(Color(0.16, 0.17, 0.18), 0.45, 0.75)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1.0, 0.93, 0.75)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.86, 0.6)
	head_mat.emission_energy_multiplier = 2.5
	_make_mm(pole_mesh, pole_mat, poles, [], "LampPoles")
	_make_mm(arm_mesh, pole_mat, arms, [], "LampArms")
	_make_mm(head_mesh, head_mat, heads, [], "LampHeads")

# ---------------------------------------------------------------- trees

func _build_trees(routes: Array) -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 3.0
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 2.0
	crown_mesh.height = 3.6
	crown_mesh.radial_segments = 8
	crown_mesh.rings = 5

	var trunks: Array = []
	var crowns: Array = []
	var step := 28.0
	for r in routes:
		if tree_count >= MAX_TREES:
			break
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 2.5:
			continue
		var carry := rng.randf() * step
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var seg := d.length()
			if seg < 1.0:
				continue
			d /= seg
			var n := Vector2(-d.y, d.x)
			var t := step - carry
			while t < seg:
				if rng.randf() < 0.5:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var p := a + d * t + n * side * (hw + 2.8 + rng.randf() * 1.6)
					if absf(p.x) < MAP_X and absf(p.y) < MAP_Z:
						var s := 0.8 + rng.randf() * 0.75
						var yaw := rng.randf() * TAU
						crowns.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 4.3 * s, p.y)))
						trunks.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, 1.5 * s, p.y)))
						tree_count += 1
				t += step
			carry = seg - (t - step)
		if tree_count >= MAX_TREES:
			break
	if trunks.is_empty():
		return
	var bark := _metal(Color(0.3, 0.22, 0.15), 1.0, 0.0)
	var leaf := _metal(Color(0.17, 0.32, 0.12), 1.0, 0.0)
	_make_mm(trunk_mesh, bark, trunks, [], "TreeTrunks")
	_make_mm(crown_mesh, leaf, crowns, [], "TreeCrowns")

# ---------------------------------------------------------------- parked cars

func _car_paints() -> Array:
	return [
		Color(0.92, 0.92, 0.92), Color(0.75, 0.77, 0.8), Color(0.12, 0.12, 0.13),
		Color(0.62, 0.1, 0.08), Color(0.08, 0.2, 0.48), Color(0.3, 0.31, 0.33),
		Color(0.78, 0.68, 0.2), Color(0.95, 0.95, 0.92), Color(0.5, 0.5, 0.52),
	]

func _build_parked_cars(routes: Array) -> void:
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

	var bodies: Array = []
	var cabins: Array = []
	var wheels: Array = []
	var colors: Array = []
	var wheel_colors: Array = []
	var palette := _car_paints()
	var wheel_rot := Basis(Vector3(0, 0, 1), PI * 0.5)
	var wheel_offsets := [Vector3(0.82, 0.32, 1.32), Vector3(-0.82, 0.32, 1.32), Vector3(0.82, 0.32, -1.3), Vector3(-0.82, 0.32, -1.3)]
	var step := 22.0

	for r in routes:
		if parked_count >= MAX_PARKED:
			break
		var kind: String = r["kind"]
		if not PARK_KINDS.has(kind):
			continue
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 3.0:
			continue
		var carry := rng.randf() * step
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var seg := d.length()
			if seg < 1.0:
				continue
			d /= seg
			var n := Vector2(-d.y, d.x)
			var t := step - carry
			while t < seg:
				if rng.randf() < 0.42:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var p := a + d * t + n * side * (hw - 1.0)
					if absf(p.x) < MAP_X and absf(p.y) < MAP_Z and p.length() > 14.0:
						var fwd := d if rng.randf() < 0.5 else -d
						var yaw := atan2(-fwd.x, -fwd.y)
						var base := Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, 0.02, p.y))
						var col: Color = palette[rng.randi() % palette.size()]
						bodies.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, 0.0)))
						colors.append(col)
						cabins.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.14, -0.15)))
						for wo in wheel_offsets:
							wheels.append(base * Transform3D(wheel_rot, wo))
							wheel_colors.append(Color(0.06, 0.06, 0.07))
						parked_count += 1
						if parked_count >= MAX_PARKED:
							break
				t += step
			carry = seg - (t - step)
			if parked_count >= MAX_PARKED:
				break
		if parked_count >= MAX_PARKED:
			break
	if bodies.is_empty():
		return
	# Painted body: instance color multiplies the white albedo.
	var body_mat := _metal(Color(1, 1, 1), 0.25, 0.55)
	body_mat.vertex_color_use_as_albedo = true
	var cabin_mat := _metal(Color(0.06, 0.08, 0.11), 0.08, 0.85)
	var wheel_mat := _metal(Color(1, 1, 1), 0.9, 0.0)
	wheel_mat.vertex_color_use_as_albedo = true
	_make_mm(body_mesh, body_mat, bodies, colors, "ParkedCarBodies")
	_make_mm(cabin_mesh, cabin_mat, cabins, [], "ParkedCarCabins")
	_make_mm(wheel_mesh, wheel_mat, wheels, wheel_colors, "ParkedCarWheels")

# ---------------------------------------------------------------- billboards

func _build_billboards(routes: Array) -> void:
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(3.0, 1.5, 0.14)
	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.18, 4.4, 0.18)
	var panels: Array = []
	var poles: Array = []
	var colors: Array = []
	var panel_palette := [Color(0.9, 0.25, 0.15), Color(0.15, 0.45, 0.85), Color(0.95, 0.75, 0.15), Color(0.2, 0.65, 0.35), Color(0.92, 0.92, 0.9)]
	var step := 165.0
	for r in routes:
		if billboard_count >= MAX_BILLBOARDS:
			break
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 3.5:
			continue
		var carry := rng.randf() * step
		var side := 1.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var d := b - a
			var seg := d.length()
			if seg < 1.0:
				continue
			d /= seg
			var n := Vector2(-d.y, d.x)
			var t := step - carry
			while t < seg:
				var p := a + d * t + n * side * (hw + 3.6)
				if absf(p.x) < MAP_X and absf(p.y) < MAP_Z and p.length() > 30.0:
					var toward := -n * side
					var ang := atan2(-toward.y, toward.x)
					var base := Transform3D(Basis(Vector3.UP, ang), Vector3(p.x, 0.0, p.y))
					poles.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.2, 0.0)))
					panels.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.9, 0.0)))
					colors.append(panel_palette[billboard_count % panel_palette.size()])
					billboard_count += 1
					if billboard_count >= MAX_BILLBOARDS:
						break
				side = -side
				t += step
			carry = seg - (t - step)
			if billboard_count >= MAX_BILLBOARDS:
				break
		if billboard_count >= MAX_BILLBOARDS:
			break
	if panels.is_empty():
		return
	var pole_mat := _metal(Color(0.22, 0.22, 0.24), 0.5, 0.7)
	var panel_mat := _metal(Color(1, 1, 1), 0.45, 0.0)
	panel_mat.vertex_color_use_as_albedo = true
	panel_mat.emission_enabled = false
	_make_mm(pole_mesh, pole_mat, poles, [], "BillboardPoles")
	_make_mm(panel_mesh, panel_mat, panels, colors, "BillboardPanels")
