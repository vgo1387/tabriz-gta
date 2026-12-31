extends Node3D

const DATA_PATH := "res://data/tabriz_center.json"
const LON0 := 46.2930
const LAT0 := 38.0730
const M_PER_DEG_LON := 87836.0
const M_PER_DEG_LAT := 110205.0

var road_width := {
	"motorway": 12.0, "motorway_link": 8.0,
	"trunk": 11.0, "trunk_link": 7.5,
	"primary": 9.5, "primary_link": 7.0,
	"secondary": 8.0, "secondary_link": 6.5,
	"tertiary": 7.0, "tertiary_link": 6.0,
	"residential": 6.0, "unclassified": 6.0,
	"living_street": 5.0, "service": 4.0,
	"pedestrian": 5.0, "footway": 2.0, "path": 2.0, "steps": 2.0,
}

var asphalt: StandardMaterial3D
var sidewalk_mat: StandardMaterial3D
var wall_mats: Array[StandardMaterial3D] = []
var roof_mats: Array[StandardMaterial3D] = []
var grass_mat: StandardMaterial3D

# Load a jpg/hdr/png straight from disk bytes. Works without Godot .import files.
func _tex(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if path.to_lower().ends_with(".hdr"):
		# Godot 4.3 cannot decode HDR without the import pipeline; use sky fallback.
		return null
	elif path.to_lower().ends_with(".jpg") or path.to_lower().ends_with(".jpeg"):
		err = img.load_jpg_from_buffer(bytes)
	else:
		err = img.load_png_from_buffer(bytes)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)

func _ready() -> void:
	_setup_lighting()
	_make_materials()
	_build_ground()
	var ok := _build_city()
	if not ok:
		push_warning("City data missing, only ground is shown")

func _setup_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-45, 45, 0)
	add_child(sun)

	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var hdr_tex := _tex("res://assets/hd/sky_4k.hdr")
	if hdr_tex != null:
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = hdr_tex
		sky.sky_material = sky_mat
	else:
		var proc := ProceduralSkyMaterial.new()
		proc.sky_top_color = Color(0.25, 0.47, 0.75)
		proc.sky_horizon_color = Color(0.67, 0.77, 0.87)
		proc.ground_bottom_color = Color(0.20, 0.19, 0.18)
		proc.ground_horizon_color = Color(0.55, 0.54, 0.52)
		proc.sun_angle_max = 8.0
		sky.sky_material = proc
	environment.sky = sky
	env.environment = environment
	add_child(env)

func _make_materials() -> void:
	asphalt = StandardMaterial3D.new()
	asphalt.albedo_texture = _tex("res://assets/hd/Asphalt026C_4K-JPG/Asphalt026C_4K-JPG_Color.jpg")
	asphalt.normal_enabled = true
	asphalt.normal_texture = _tex("res://assets/hd/Asphalt026C_4K-JPG/Asphalt026C_4K-JPG_NormalGL.jpg")
	asphalt.roughness_texture = _tex("res://assets/hd/Asphalt026C_4K-JPG/Asphalt026C_4K-JPG_Roughness.jpg")
	asphalt.uv1_triplanar = true
	asphalt.uv1_scale = Vector3(0.1, 0.1, 0.1)

	sidewalk_mat = StandardMaterial3D.new()
	sidewalk_mat.albedo_color = Color(0.62, 0.61, 0.58)
	sidewalk_mat.roughness = 0.9

	grass_mat = StandardMaterial3D.new()
	grass_mat.albedo_color = Color(0.33, 0.38, 0.28)
	grass_mat.roughness = 1.0

	var roof_tones := [
		Color(0.38, 0.36, 0.34), Color(0.48, 0.32, 0.28),
		Color(0.30, 0.30, 0.32), Color(0.55, 0.52, 0.48),
	]
	for c in roof_tones:
		var rm := StandardMaterial3D.new()
		rm.albedo_color = c
		rm.roughness = 0.95
		roof_mats.append(rm)

	var facade_paths := [
		"assets/hd/Concrete034_4K-JPG/Concrete034_4K-JPG_Color.jpg",
		"assets/hd/Bricks075A_4K-JPG/Bricks075A_4K-JPG_Color.jpg",
		"assets/hd/Plaster001_4K-JPG/Plaster001_4K-JPG_Color.jpg",
		"assets/hd/Tiles101_4K-JPG/Tiles101_4K-JPG_Color.jpg"
	]
	for f_path in facade_paths:
		var m := StandardMaterial3D.new()
		var tex := _tex("res://" + f_path)
		if tex:
			m.albedo_texture = tex
		m.uv1_scale = Vector3(0.2, 0.2, 0.2)
		m.uv1_triplanar = true
		m.roughness = 0.8
		wall_mats.append(m)

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14000.0, 14000.0)
	plane.material = grass_mat
	ground.mesh = plane
	ground.position = Vector3(0.0, -0.15, 0.0)
	add_child(ground)

func latlon_to_xz(lat: float, lon: float) -> Vector2:
	return Vector2((lon - LON0) * M_PER_DEG_LON, (LAT0 - lat) * M_PER_DEG_LAT)

func _build_city() -> bool:
	if not FileAccess.file_exists(DATA_PATH):
		return false
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed == null or not parsed.has("elements"):
		return false
	var elements: Array = parsed["elements"]

	var road_st := SurfaceTool.new()
	road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walk_st := SurfaceTool.new()
	walk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls_by_tone: Array[SurfaceTool] = []
	var shops_by_tone: Array[SurfaceTool] = []
	for i in wall_mats.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		walls_by_tone.append(st)
		var sst := SurfaceTool.new()
		sst.begin(Mesh.PRIMITIVE_TRIANGLES)
		shops_by_tone.append(sst)
	var roofs_by_tone: Array[SurfaceTool] = []
	for i in roof_mats.size():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		roofs_by_tone.append(st)

	var roads := 0
	var buildings := 0
	for el in elements:
		if not (el is Dictionary) or el.get("type", "") != "way":
			continue
		if not el.has("geometry"):
			continue
		var tags: Dictionary = el.get("tags", {})
		var pts: Array = el["geometry"]
		if pts.size() < 2:
			continue
		var ring: PackedVector2Array = PackedVector2Array()
		for p in pts:
			if p.has("lat") and p.has("lon"):
				ring.append(latlon_to_xz(float(p["lat"]), float(p["lon"])))
		if ring.size() < 2:
			continue

		if tags.has("building") and ring.size() >= 3:
			var levels := 2.0
			if tags.has("building:levels"):
				levels = clampf(float(str(tags["building:levels"]).to_float()), 1.0, 30.0)
			var h := levels * 3.1 + 0.6
			var el_id := int(abs(float(el.get("id", 0))))
			var tone: int = el_id % wall_mats.size()
			var roof_tone: int = (el_id / 7) % roof_mats.size()
			_push_building(walls_by_tone[tone], shops_by_tone[tone], roofs_by_tone[roof_tone], ring, h)
			buildings += 1
		elif tags.has("highway"):
			var hw := str(tags["highway"])
			if not road_width.has(hw):
				continue
			var w := float(road_width[hw])
			_push_ribbon(road_st, ring, w * 0.5, 0.02)
			if w >= 4.0:
				_push_sidewalks(walk_st, ring, w * 0.5, 1.4, 0.16)
			roads += 1

	_add_mesh(road_st.commit(), asphalt)
	_add_mesh(walk_st.commit(), sidewalk_mat)
	for i in wall_mats.size():
		_add_mesh(walls_by_tone[i].commit(), wall_mats[i])
		var shop_mat := wall_mats[i].duplicate()
		shop_mat.albedo_color = Color(0.3, 0.3, 0.3)
		_add_mesh(shops_by_tone[i].commit(), shop_mat)
	for i in roof_mats.size():
		_add_mesh(roofs_by_tone[i].commit(), roof_mats[i])

	print("City built: %d roads, %d buildings" % [roads, buildings])
	return true

func _add_mesh(mesh: Mesh, mat: StandardMaterial3D) -> void:
	if mesh == null:
		return
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		add_child(mi)

func _push_ribbon(st: SurfaceTool, line: PackedVector2Array, half_w: float, y: float) -> void:
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var dir := (b - a)
		if dir.length() < 0.01:
			continue
		dir = dir.normalized()
		var n := Vector2(-dir.y, dir.x) * half_w
		var p0 := Vector3(a.x + n.x, y, a.y + n.y)
		var p1 := Vector3(a.x - n.x, y, a.y - n.y)
		var p2 := Vector3(b.x - n.x, y, b.y - n.y)
		var p3 := Vector3(b.x + n.x, y, b.y + n.y)
		_add_quad(st, p0, p1, p2, p3)

func _push_sidewalks(st: SurfaceTool, line: PackedVector2Array, half_w: float, walk_w: float, y: float) -> void:
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var dir := (b - a)
		if dir.length() < 0.01:
			continue
		dir = dir.normalized()
		var n := Vector2(-dir.y, dir.x)
		var o0 := n * half_w
		var o1 := n * (half_w + walk_w)
		_add_quad(st,
			Vector3(a.x + o0.x, y, a.y + o0.y), Vector3(a.x + o1.x, y, a.y + o1.y),
			Vector3(b.x + o1.x, y, b.y + o1.y), Vector3(b.x + o0.x, y, b.y + o0.y))
		_add_quad(st,
			Vector3(a.x - o1.x, y, a.y - o1.y), Vector3(a.x - o0.x, y, a.y - o0.y),
			Vector3(b.x - o0.x, y, b.y - o0.y), Vector3(b.x - o1.x, y, b.y - o1.y))

func _push_building(walls: SurfaceTool, shops: SurfaceTool, roof: SurfaceTool, ring: PackedVector2Array, h: float) -> void:
	var closed := PackedVector2Array(ring)
	if closed[0] != closed[closed.size() - 1]:
		closed.append(closed[0])
	for i in range(closed.size() - 1):
		var a := closed[i]
		var b := closed[i + 1]
		var va := Vector3(a.x, 0.0, a.y)
		var vb := Vector3(b.x, 0.0, b.y)
		var vat := Vector3(a.x, h, a.y)
		var vbt := Vector3(b.x, h, b.y)
		
		var shop_h := 3.0
		if h > shop_h:
			_add_textured_quad(shops, va, vb, Vector3(b.x, shop_h, b.y), Vector3(a.x, shop_h, a.y), (vb - va).length(), shop_h)
			_add_textured_quad(walls, Vector3(a.x, shop_h, a.y), Vector3(b.x, shop_h, b.y), vbt, vat, (vb - va).length(), h - shop_h)
		else:
			_add_textured_quad(shops, va, vb, vbt, vat, (vb - va).length(), h)

	var c := Vector2.ZERO
	for p in ring:
		c += p
	c /= float(ring.size())
	var vc := Vector3(c.x, h, c.y)
	for i in range(ring.size()):
		var a2 := ring[i]
		var b2 := ring[(i + 1) % ring.size()]
		_add_tri(roof, vc, Vector3(a2.x, h, a2.y), Vector3(b2.x, h, b2.y))

func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)

func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_normal(n)
	st.add_vertex(d)

func _add_textured_quad(st: SurfaceTool, a: Vector3, b: Vector3, c_vert: Vector3, d_vert: Vector3, u_max: float, v_max: float) -> void:
	var n := (b - a).cross(c_vert - a).normalized()
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, 0.0))
	st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, v_max))
	st.add_vertex(c_vert)

	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, v_max))
	st.add_vertex(c_vert)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, v_max))
	st.add_vertex(d_vert)
