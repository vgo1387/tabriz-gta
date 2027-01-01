extends Node3D

const CarModel := preload("res://scripts/car_model.gd")

# Street furniture placed along the real OSM roads: street lamps, trees, parked cars
# and roadside billboards. Everything uses MultiMesh so the draw call count stays low.

var rng := RandomNumberGenerator.new()
var lamp_count := 0
var tree_count := 0
var bush_count := 0
var parked_count := 0
var billboard_count := 0
var bench_count := 0
var bin_count := 0
var hydrant_count := 0
var bus_stop_count := 0
var signal_count := 0
var pole_count := 0
var sign_count := 0
var use_glb := CarModel.USE_GLB
var _parked_box_nodes: Array = []
var _parked_glb_nodes: Array = []

const MAX_TREES := 3000
const MAX_BUSHES := 4000
const MAX_PARKED := 1600
const MAX_BILLBOARDS := 320
const MAP_X := 3200.0
const MAP_Z := 2450.0
const PARK_KINDS := ["residential", "unclassified", "living_street", "primary", "secondary", "tertiary"]
const RES_KINDS := ["residential", "unclassified", "living_street", "service"]
const FURN_KINDS := ["primary", "secondary", "tertiary", "primary_link", "secondary_link", "tertiary_link"]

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

func build(major_routes: Array, all_routes: Array, city = null) -> void:
	rng.seed = 20260101
	_build_lamps(major_routes)
	_build_trees(all_routes)
	_build_bushes(all_routes)
	_build_parked_cars(all_routes)
	_build_billboards(major_routes, city)
	_build_traffic_lights(major_routes)
	_build_benches(major_routes, city)
	_build_bins_and_hydrants(major_routes)
	_build_bus_stops(major_routes, city)
	_build_utility_poles(all_routes)
	_build_road_signs(major_routes, city)
	print("Props: %d lamps, %d trees, %d bushes, %d parked cars, %d billboards" % [lamp_count, tree_count, bush_count, parked_count, billboard_count])
	print("Street detail: %d signals, %d benches, %d bins, %d hydrants, %d bus stops, %d utility poles, %d road signs" % [signal_count, bench_count, bin_count, hydrant_count, bus_stop_count, pole_count, sign_count])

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

# ---------------------------------------------------------------- bushes

func _build_bushes(routes: Array) -> void:
	# Low green bushes scattered on both sides of the roads and next to buildings.
	var bush_mesh := SphereMesh.new()
	bush_mesh.radius = 0.75
	bush_mesh.height = 0.95
	bush_mesh.radial_segments = 7
	bush_mesh.rings = 4
	var xs: Array = []
	var colors: Array = []
	var greens := [Color(0.16, 0.30, 0.11), Color(0.21, 0.36, 0.14), Color(0.26, 0.34, 0.12), Color(0.13, 0.26, 0.12), Color(0.30, 0.38, 0.16)]
	var step := 9.0
	for r in routes:
		if bush_count >= MAX_BUSHES:
			break
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 2.5:
			continue
		var carry := rng.randf() * step
		for i in range(pts.size() - 1):
			if bush_count >= MAX_BUSHES:
				break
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
				# a small clump of 1-3 bushes
				if rng.randf() < 0.55:
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					var off := hw + 2.0 + rng.randf() * 4.5
					var clump := 1 + int(rng.randf() * 3.0)
					for k in clump:
						var p := a + d * t + n * side * off + Vector2(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.6))
						if absf(p.x) < MAP_X and absf(p.y) < MAP_Z:
							var sx := 0.55 + rng.randf() * 0.9
							var sy := 0.55 + rng.randf() * 0.7
							var yaw := rng.randf() * TAU
							xs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sx, sy, sx)), Vector3(p.x, 0.30 * sy, p.y)))
							colors.append(greens[rng.randi() % greens.size()])
							bush_count += 1
							if bush_count >= MAX_BUSHES:
								break
				t += step
				if bush_count >= MAX_BUSHES:
					break
			carry = seg - (t - step)
		if bush_count >= MAX_BUSHES:
			break
	if xs.is_empty():
		return
	var leaf := _metal(Color(1, 1, 1), 1.0, 0.0)
	leaf.vertex_color_use_as_albedo = true
	var mmi := _make_mm(bush_mesh, leaf, xs, colors, "Bushes")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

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
	var glb_bases: Array = []
	var glb_paints: Array = []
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
						glb_bases.append(base)
						glb_paints.append(col)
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
	_parked_box_nodes.append(_make_mm(body_mesh, body_mat, bodies, colors, "ParkedCarBodies"))
	_parked_box_nodes.append(_make_mm(cabin_mesh, cabin_mat, cabins, [], "ParkedCarCabins"))
	_parked_box_nodes.append(_make_mm(wheel_mesh, wheel_mat, wheels, wheel_colors, "ParkedCarWheels"))
	# GLB car look (default). F2 in game switches back to the box cars above.
	_parked_glb_nodes = CarModel.make_multimeshes(self, glb_bases, glb_paints, "ParkedGLB")
	if _parked_glb_nodes.is_empty():
		use_glb = false
	_apply_parked_mode()

func set_glb_mode(on: bool) -> void:
	if on and _parked_glb_nodes.is_empty():
		return
	use_glb = on
	_apply_parked_mode()

func _apply_parked_mode() -> void:
	for n in _parked_box_nodes:
		(n as Node3D).visible = not use_glb
	for n in _parked_glb_nodes:
		(n as Node3D).visible = use_glb

# ---------------------------------------------------------------- billboards

func _build_billboards(routes: Array, city = null) -> void:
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
	if city != null:
		var sign_tex: Texture2D = city.get_hd_texture("Sign027A", "Color")
		if sign_tex != null:
			panel_mat.albedo_texture = sign_tex
			panel_mat.vertex_color_use_as_albedo = false
	_make_mm(pole_mesh, pole_mat, poles, [], "BillboardPoles")
	if city != null and panel_mat.albedo_texture != null:
		_make_mm(panel_mesh, panel_mat, panels, [], "BillboardPanels")
	else:
		_make_mm(panel_mesh, panel_mat, panels, colors, "BillboardPanels")

	# Second billboard design (different sign texture) on a separate mesh group.
	if city != null:
		var tex2: Texture2D = city.get_hd_texture("Sign028A", "Color")
		if tex2 != null and panels.size() > 1:
			var mat2 := _metal(Color(1, 1, 1), 0.45, 0.0)
			mat2.albedo_texture = tex2
			var half: Array = panels.slice(0, panels.size() / 2)
			_make_mm(panel_mesh, mat2, half, [], "BillboardPanels2")

# ---------------------------------------------------------------- traffic lights

func _build_traffic_lights(routes: Array) -> void:
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.1
	pole_mesh.height = 4.4
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.34, 1.05, 0.26)
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.095
	lamp_mesh.height = 0.19
	lamp_mesh.radial_segments = 8
	lamp_mesh.rings = 4

	var poles: Array = []
	var heads: Array = []
	var reds: Array = []
	var greens: Array = []
	var darks: Array = []
	var seen := {}
	for r in routes:
		if signal_count >= 700:
			break
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < 3.0 or pts.size() < 2:
			continue
		var ends := [0, pts.size() - 1]
		for ei in ends:
			var p: Vector2 = pts[ei]
			var nb: Vector2 = pts[1] if ei == 0 else pts[pts.size() - 2]
			var d := nb - p
			if d.length() < 0.5:
				continue
			d = d.normalized()
			var n := Vector2(-d.y, d.x)
			var sign_side := 1.0 if (ei == 0) else -1.0
			var q := p + n * sign_side * (hw + 1.0)
			if absf(q.x) >= MAP_X or absf(q.y) >= MAP_Z:
				continue
			var key := Vector2i(int(round(q.x / 9.0)), int(round(q.y / 9.0)))
			if seen.has(key):
				continue
			seen[key] = true
			var base := Transform3D(Basis.IDENTITY, Vector3(q.x, 0.0, q.y))
			poles.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.2, 0.0)))
			var toward := -n * sign_side
			var head_xf := base * Transform3D(Basis.IDENTITY, Vector3(toward.x * 0.05, 4.0, toward.y * 0.05))
			heads.append(head_xf)
			var green := rng.randf() < 0.62
			var ys := [4.36, 4.0, 3.64]
			for li in 3:
				var lp := Vector3(toward.x * 0.2, ys[li], toward.y * 0.2)
				var lx := base * Transform3D(Basis.IDENTITY, lp)
				if li == 0 and not green:
					reds.append(lx)
				elif li == 2 and green:
					greens.append(lx)
				else:
					darks.append(lx)
			signal_count += 1
	if poles.is_empty():
		return
	var pole_mat := _metal(Color(0.16, 0.17, 0.18), 0.45, 0.75)
	var head_mat := _metal(Color(0.05, 0.05, 0.06), 0.5, 0.3)
	var dark_mat := _metal(Color(0.12, 0.1, 0.08), 0.4, 0.0)
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.9, 0.1, 0.08)
	red_mat.emission_enabled = true
	red_mat.emission = Color(1.0, 0.12, 0.08)
	red_mat.emission_energy_multiplier = 2.2
	var green_mat := StandardMaterial3D.new()
	green_mat.albedo_color = Color(0.1, 0.85, 0.3)
	green_mat.emission_enabled = true
	green_mat.emission = Color(0.1, 1.0, 0.3)
	green_mat.emission_energy_multiplier = 2.2
	_make_mm(pole_mesh, pole_mat, poles, [], "TrafficLightPoles")
	_make_mm(head_mesh, head_mat, heads, [], "TrafficLightHeads")
	_make_mm(lamp_mesh, red_mat, reds, [], "TrafficLightRed")
	_make_mm(lamp_mesh, green_mat, greens, [], "TrafficLightGreen")
	_make_mm(lamp_mesh, dark_mat, darks, [], "TrafficLightDark")

# ---------------------------------------------------------------- benches / bins / hydrants

func _sample_route(routes: Array, kinds: Array, step: float, offset: float, min_hw: float) -> Array:
	# Returns [{pos: Vector2, dir: Vector2, n: Vector2, base: Transform3D}]
	var out: Array = []
	for r in routes:
		var kind: String = r["kind"]
		if kinds.size() > 0 and not kinds.has(kind):
			continue
		var pts: PackedVector2Array = r["pts"]
		var hw: float = r["hw"]
		if hw < min_hw:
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
				var p := a + d * t + n * side * (hw + offset)
				if absf(p.x) < MAP_X and absf(p.y) < MAP_Z and p.length() > 18.0:
					var toward := -n * side
					var ang := atan2(-toward.y, toward.x)
					var base := Transform3D(Basis(Vector3.UP, ang), Vector3(p.x, 0.0, p.y))
					out.append({"p": p, "d": d, "n": n, "base": base})
				side = -side
				t += step
			carry = seg - (t - step)
	return out

func _build_benches(routes: Array, city = null) -> void:
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(1.8, 0.1, 0.5)
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(1.8, 0.5, 0.09)
	var leg_mesh := BoxMesh.new()
	leg_mesh.size = Vector3(0.1, 0.45, 0.46)
	var samples := _sample_route(routes, FURN_KINDS, 150.0, 2.4, 3.0)
	var seats: Array = []
	var backs: Array = []
	var legs: Array = []
	for s in samples:
		if bench_count >= 900:
			break
		var base: Transform3D = s["base"]
		seats.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.46, 0.0)))
		backs.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.74, -0.22)))
		legs.append(base * Transform3D(Basis.IDENTITY, Vector3(-0.75, 0.22, 0.0)))
		legs.append(base * Transform3D(Basis.IDENTITY, Vector3(0.75, 0.22, 0.0)))
		bench_count += 1
	if seats.is_empty():
		return
	var wood := _metal(Color(1, 1, 1), 0.8, 0.0)
	if city != null:
		var wtex: Texture2D = city.get_hd_texture("Wood092", "Color")
		if wtex != null:
			wood.albedo_texture = wtex
		else:
			wood.albedo_color = Color(0.42, 0.28, 0.16)
	else:
		wood.albedo_color = Color(0.42, 0.28, 0.16)
	var iron := _metal(Color(0.14, 0.15, 0.16), 0.5, 0.7)
	_make_mm(seat_mesh, wood, seats, [], "BenchSeats")
	_make_mm(back_mesh, wood, backs, [], "BenchBacks")
	_make_mm(leg_mesh, iron, legs, [], "BenchLegs")

func _build_bins_and_hydrants(routes: Array) -> void:
	var bin_mesh := CylinderMesh.new()
	bin_mesh.top_radius = 0.26
	bin_mesh.bottom_radius = 0.23
	bin_mesh.height = 0.85
	bin_mesh.radial_segments = 10
	bin_mesh.rings = 1
	var hyd_mesh := CylinderMesh.new()
	hyd_mesh.top_radius = 0.11
	hyd_mesh.bottom_radius = 0.14
	hyd_mesh.height = 0.7
	hyd_mesh.radial_segments = 8
	hyd_mesh.rings = 1
	var cap_mesh := SphereMesh.new()
	cap_mesh.radius = 0.14
	cap_mesh.height = 0.24
	cap_mesh.radial_segments = 8
	cap_mesh.rings = 4
	var bins: Array = []
	var hyds: Array = []
	var caps: Array = []
	for s in _sample_route(routes, FURN_KINDS, 175.0, 1.3, 3.0):
		if bin_count < 1000:
			bins.append(s["base"] * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.43, 0.0)))
			bin_count += 1
	for s in _sample_route(routes, FURN_KINDS, 260.0, 1.1, 3.0):
		if hydrant_count < 600:
			var base: Transform3D = s["base"]
			hyds.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0)))
			caps.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)))
			hydrant_count += 1
	if not bins.is_empty():
		var bin_mat := _metal(Color(0.1, 0.3, 0.16), 0.7, 0.3)
		_make_mm(bin_mesh, bin_mat, bins, [], "TrashBins")
	if not hyds.is_empty():
		var hyd_mat := _metal(Color(0.7, 0.1, 0.08), 0.5, 0.4)
		_make_mm(hyd_mesh, hyd_mat, hyds, [], "Hydrants")
		_make_mm(cap_mesh, hyd_mat, caps, [], "HydrantCaps")

# ---------------------------------------------------------------- bus stops

func _build_bus_stops(routes: Array, city = null) -> void:
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(3.8, 0.14, 1.7)
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(3.6, 2.1, 0.08)
	var bench_mesh := BoxMesh.new()
	bench_mesh.size = Vector3(2.8, 0.08, 0.42)
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.1, 2.5, 0.1)
	var roofs: Array = []
	var backs: Array = []
	var benches: Array = []
	var posts: Array = []
	for s in _sample_route(routes, ["primary", "secondary", "primary_link", "secondary_link"], 850.0, 2.3, 3.5):
		if bus_stop_count >= 120:
			break
		var base: Transform3D = s["base"]
		roofs.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.55, 0.0)))
		backs.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.3, 0.8)))
		benches.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.48, 0.55)))
		posts.append(base * Transform3D(Basis.IDENTITY, Vector3(-1.8, 1.25, 0.8)))
		posts.append(base * Transform3D(Basis.IDENTITY, Vector3(1.8, 1.25, 0.8)))
		bus_stop_count += 1
	if roofs.is_empty():
		return
	var roof_mat := _metal(Color(0.2, 0.3, 0.38), 0.5, 0.5)
	var glass := _metal(Color(0.1, 0.16, 0.2), 0.1, 0.6)
	var wood := _metal(Color(1, 1, 1), 0.8, 0.0)
	if city != null:
		var wtex: Texture2D = city.get_hd_texture("Wood092", "Color")
		if wtex != null:
			wood.albedo_texture = wtex
		else:
			wood.albedo_color = Color(0.42, 0.28, 0.16)
	else:
		wood.albedo_color = Color(0.42, 0.28, 0.16)
	_make_mm(roof_mesh, roof_mat, roofs, [], "BusStopRoofs")
	_make_mm(back_mesh, glass, backs, [], "BusStopBacks")
	_make_mm(bench_mesh, wood, benches, [], "BusStopBenches")
	_make_mm(post_mesh, roof_mat, posts, [], "BusStopPosts")

# ---------------------------------------------------------------- utility poles

func _build_utility_poles(routes: Array) -> void:
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.09
	pole_mesh.bottom_radius = 0.13
	pole_mesh.height = 8.5
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(2.0, 0.09, 0.09)
	var poles: Array = []
	var arms: Array = []
	for s in _sample_route(routes, RES_KINDS, 55.0, 1.8, 2.0):
		if pole_count >= 1600:
			break
		var base: Transform3D = s["base"]
		poles.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.25, 0.0)))
		arms.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 7.7, 0.0)))
		pole_count += 1
	if poles.is_empty():
		return
	var wood := _metal(Color(0.24, 0.18, 0.13), 0.9, 0.0)
	_make_mm(pole_mesh, wood, poles, [], "UtilityPoles")
	_make_mm(arm_mesh, wood, arms, [], "UtilityPoleArms")

# ---------------------------------------------------------------- road signs

func _build_road_signs(routes: Array, city) -> void:
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.04
	pole_mesh.bottom_radius = 0.055
	pole_mesh.height = 2.8
	pole_mesh.radial_segments = 6
	pole_mesh.rings = 1
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = Vector3(0.72, 0.72, 0.05)
	var poles: Array = []
	var panels: Array = []
	for s in _sample_route(routes, FURN_KINDS, 330.0, 1.5, 3.0):
		if sign_count >= 500:
			break
		var base: Transform3D = s["base"]
		poles.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.4, 0.0)))
		panels.append(base * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.55, 0.0)))
		sign_count += 1
	if panels.is_empty():
		return
	var pole_mat := _metal(Color(0.5, 0.52, 0.54), 0.4, 0.8)
	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_color = Color(0.95, 0.95, 0.95)
	panel_mat.roughness = 0.4
	if city != null:
		var tex: Texture2D = city.get_hd_texture("Sign032A", "Color")
		if tex != null:
			panel_mat.albedo_texture = tex
	_make_mm(pole_mesh, pole_mat, poles, [], "RoadSignPoles")
	_make_mm(panel_mesh, panel_mat, panels, [], "RoadSignPanels")
