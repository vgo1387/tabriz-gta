extends Node3D

# Builds the real streets, sidewalks and buildings of central Tabriz from OpenStreetMap data.
# Textures and the HDRI sky are decoded at runtime from res://assets/hd, so the project
# does not need the Godot import step (no .import files, no .godot cache).

const DATA_PATH := "res://data/tabriz_center.json"
const HD_1K := "res://assets/hd/1k/"
const SKY_PATH := "res://assets/hd/sky_2k.hdr"

const LON0 := 46.2930
const LAT0 := 38.0730
const M_PER_DEG_LON := 87836.0
const M_PER_DEG_LAT := 110205.0

const MAJOR_KINDS := ["motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link"]

const SHOP_H := 3.4
const FLOOR_H := 3.1
const WINDOW_W := 1.35
const WINDOW_H := 1.6
const WINDOW_SPACING := 2.8
const ROAD_TILE := 4.0
const WALK_TILE := 2.0
const SIGN_BAND_H := 0.85

# OSM name fragment -> landmark key. First match wins.
const LANDMARK_KEYS := {
	"ارگ": "arg",
	"کبود": "blue_mosque",
	"جامع تبریز": "jameh_mosque",
	"موزه آذربایجان": "museum",
	"مشروطه": "constitution",
}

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

# Materials
var asphalt: StandardMaterial3D
var paint_white: StandardMaterial3D
var paint_yellow: StandardMaterial3D
var sidewalk_mat: StandardMaterial3D
var grass_mat: StandardMaterial3D
var glass_mat: StandardMaterial3D
var shop_mat: StandardMaterial3D
var wall_mats: Array[StandardMaterial3D] = []
var wall_tiles: Array[float] = []
var sign_mats: Array[StandardMaterial3D] = []
var roof_mats: Array[StandardMaterial3D] = []

# Shared data for the other builders (props, traffic, landmarks).
var major_routes: Array = []      # [{pts: PackedVector2Array, hw: float, kind: String}]
var all_routes: Array = []        # same, all drivable highways
var landmark_anchors: Dictionary = {}

var _tex_cache := {}
var _env: Environment
var _sun: DirectionalLight3D

# Per build session mesh builders.
var _road_st: SurfaceTool
var _paint_w: SurfaceTool
var _paint_y: SurfaceTool
var _walk_st: SurfaceTool
var _win_st: SurfaceTool
var _shop_st: SurfaceTool
var _walls_by_tone: Array[SurfaceTool] = []
var _signs_by_tone: Array[SurfaceTool] = []
var _roofs_by_tone: Array[SurfaceTool] = []
var _col_faces := PackedVector3Array()
var _window_count := 0

func _ready() -> void:
	_load_assets()
	_setup_lighting()
	_build_ground()
	var ok := _build_city()
	if not ok:
		push_warning("City data missing, only ground is shown")

# ---------------------------------------------------------------- assets

func _decode(path: String, max_size: int = 1024) -> Image:
	var img := Image.new()
	var lower := path.to_lower()
	if lower.ends_with(".hdr"):
		var err := img.load(ProjectSettings.globalize_path(path))
		if err != OK:
			# Exported build: the raw file lives inside the pack, so spill it to user:// once.
			var bytes := FileAccess.get_file_as_bytes(path)
			if bytes.is_empty():
				return null
			var cache_path := "user://tabriz_sky_cache.hdr"
			var f := FileAccess.open(cache_path, FileAccess.WRITE)
			if f == null:
				return null
			f.store_buffer(bytes)
			f.close()
			if img.load(ProjectSettings.globalize_path(cache_path)) != OK:
				return null
	else:
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():
			return null
		var err2: int = ERR_UNAVAILABLE
		if lower.ends_with(".jpg") or lower.ends_with(".jpeg"):
			err2 = img.load_jpg_from_buffer(bytes)
		elif lower.ends_with(".png"):
			err2 = img.load_png_from_buffer(bytes)
		if err2 != OK:
			return null
	if max_size > 0 and (img.get_width() > max_size or img.get_height() > max_size):
		var s := float(max_size) / float(max(img.get_width(), img.get_height()))
		img.resize(maxi(1, int(round(img.get_width() * s))), maxi(1, int(round(img.get_height() * s))), Image.INTERPOLATE_LANCZOS)
	return img

func _tex(file_name: String) -> Texture2D:
	if _tex_cache.has(file_name):
		return _tex_cache[file_name]
	var t: Texture2D = null
	var img := _decode(HD_1K + file_name, 1024)
	if img != null:
		t = ImageTexture.create_from_image(img)
	else:
		push_warning("Texture missing: " + HD_1K + file_name)
	_tex_cache[file_name] = t
	return t

func _pbr(set_name: String, tile: float, tint: Color, rough_scale: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var c := _tex(set_name + "_Color.jpg")
	if c != null:
		m.albedo_texture = c
	m.albedo_color = tint
	var n := _tex(set_name + "_NormalGL.jpg")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
	var r := _tex(set_name + "_Roughness.jpg")
	if r != null:
		m.roughness_texture = r
		m.roughness_texture_channel = 0
		m.roughness = rough_scale
	else:
		m.roughness = 0.85 * rough_scale
	# UVs are written in tiles (meters / tile), so no extra scale here.
	m.uv1_scale = Vector3.ONE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _plain(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _load_assets() -> void:
	grass_mat = _plain(Color(0.22, 0.29, 0.17), 1.0)

	# Wet looking asphalt that reflects the sky (SSR + sky reflections).
	asphalt = _pbr("Asphalt026C_4K-JPG", ROAD_TILE, Color(0.62, 0.62, 0.66), 0.62)
	asphalt.cull_mode = BaseMaterial3D.CULL_BACK
	sidewalk_mat = _pbr("Concrete034_4K-JPG", WALK_TILE, Color(0.86, 0.84, 0.8), 1.0)
	sidewalk_mat.cull_mode = BaseMaterial3D.CULL_BACK

	paint_white = _plain(Color(0.9, 0.9, 0.88), 0.55)
	paint_yellow = _plain(Color(0.9, 0.72, 0.1), 0.55)
	paint_white.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint_yellow.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Wall variants: brick, plaster, concrete, glazed tile, darker tones.
	var wall_defs := [
		["Bricks075A_4K-JPG", 2.6, Color(1.0, 0.93, 0.86)],
		["Plaster001_4K-JPG", 3.2, Color(0.97, 0.91, 0.79)],
		["Concrete034_4K-JPG", 3.2, Color(0.86, 0.86, 0.84)],
		["Tiles101_4K-JPG", 2.4, Color(0.95, 0.93, 0.88)],
		["Bricks075A_4K-JPG", 2.6, Color(0.72, 0.64, 0.58)],
		["Plaster001_4K-JPG", 3.2, Color(0.82, 0.74, 0.62)],
		["Concrete034_4K-JPG", 3.2, Color(0.6, 0.58, 0.56)],
	]
	for d in wall_defs:
		wall_mats.append(_pbr(d[0], d[1], d[2], 1.0))
		wall_tiles.append(float(d[1]))

	shop_mat = _plain(Color(0.11, 0.12, 0.14), 0.3, 0.35)
	glass_mat = _plain(Color(0.05, 0.08, 0.12), 0.06, 0.9)

	# Glowing shop sign strips.
	var sign_colors := [Color(0.85, 0.12, 0.10), Color(0.1, 0.35, 0.8), Color(0.1, 0.6, 0.3), Color(0.95, 0.55, 0.1), Color(0.95, 0.95, 0.9)]
	for c in sign_colors:
		var sm := _plain(c, 0.4)
		sm.emission_enabled = true
		sm.emission = c
		sm.emission_energy_multiplier = 0.7
		sign_mats.append(sm)

	var roof_tones := [Color(0.42, 0.4, 0.37), Color(0.5, 0.36, 0.3), Color(0.33, 0.33, 0.35), Color(0.58, 0.55, 0.5)]
	for c in roof_tones:
		roof_mats.append(_plain(c, 0.9))

func _setup_lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.light_energy = 1.25
	_sun.light_color = Color(1.0, 0.96, 0.9)
	_sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 180.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(_sun)

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_img := _decode(SKY_PATH, 0)
	if sky_img != null:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = ImageTexture.create_from_image(sky_img)
		sky.sky_material = pano
	else:
		push_warning("HDRI sky missing, using procedural sky")
		var proc := ProceduralSkyMaterial.new()
		proc.sky_top_color = Color(0.1, 0.4, 0.8)
		proc.sky_horizon_color = Color(0.6, 0.7, 0.8)
		proc.ground_bottom_color = Color(0.1, 0.1, 0.1)
		proc.ground_horizon_color = Color(0.3, 0.3, 0.3)
		sky.sky_material = proc
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_sky_contribution = 0.8
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 1.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.5
	_env.glow_bloom = 0.08
	_env.glow_hdr_threshold = 1.1
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.72, 0.78, 0.86)
	_env.fog_density = 0.0012
	_env.fog_sky_affect = 0.3
	_env.fog_aerial_perspective = 0.35
	# Screen space effects available in Godot 4.3 Forward+ (no hardware ray tracing).
	_env.ssr_enabled = true
	_env.ssr_max_steps = 32
	_env.ssao_enabled = true
	_env.ssao_radius = 1.5
	_env.ssao_intensity = 1.5
	_env.sdfgi_enabled = true
	_env.sdfgi_cascades = 3
	_env.sdfgi_use_occlusion = false
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.008
	_env.volumetric_fog_albedo = Color(0.85, 0.9, 1.0)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)

func set_quality(level: String) -> void:
	if _env == null:
		return
	var high := level != "low"
	_env.sdfgi_enabled = high
	_env.ssr_enabled = high
	_env.ssao_enabled = high
	_env.volumetric_fog_enabled = high
	_env.glow_enabled = true
	if _sun != null:
		_sun.directional_shadow_max_distance = 180.0 if high else 90.0

# ---------------------------------------------------------------- ground

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(16000.0, 16000.0)
	plane.material = grass_mat
	ground.mesh = plane
	ground.position = Vector3(0.0, -0.15, 0.0)
	add_child(ground)

	# Invisible drivable floor at y = 0 so the car never falls through gaps.
	var floor_body := StaticBody3D.new()
	floor_body.name = "GroundCollider"
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	add_child(floor_body)

func latlon_to_xz(lat: float, lon: float) -> Vector2:
	return Vector2((lon - LON0) * M_PER_DEG_LON, (LAT0 - lat) * M_PER_DEG_LAT)

# ---------------------------------------------------------------- city

func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

func _build_city() -> bool:
	if not FileAccess.file_exists(DATA_PATH):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed == null or not parsed.has("elements"):
		return false
	var elements: Array = parsed["elements"]

	_road_st = _new_st()
	_paint_w = _new_st()
	_paint_y = _new_st()
	_walk_st = _new_st()
	_win_st = _new_st()
	_shop_st = _new_st()
	_walls_by_tone.clear()
	for i in wall_mats.size():
		_walls_by_tone.append(_new_st())
	_signs_by_tone.clear()
	for i in sign_mats.size():
		_signs_by_tone.append(_new_st())
	_roofs_by_tone.clear()
	for i in roof_mats.size():
		_roofs_by_tone.append(_new_st())
	_col_faces = PackedVector3Array()
	_window_count = 0
	major_routes.clear()
	all_routes.clear()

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
		var ring := PackedVector2Array()
		for p in pts:
			if p.has("lat") and p.has("lon"):
				var plat := float(p["lat"])
				var plon := float(p["lon"])
				# Drop stray outlier points so no giant geometry is generated.
				if plat < 38.0 or plat > 38.15 or plon < 46.20 or plon > 46.40:
					continue
				ring.append(latlon_to_xz(plat, plon))
		if ring.size() < 2:
			continue

		if tags.has("building") and ring.size() >= 3:
			var levels := 2.0
			if tags.has("building:levels"):
				levels = clampf(str(tags["building:levels"]).to_float(), 1.0, 30.0)
			var h := levels * FLOOR_H + 0.8
			var el_id := int(abs(float(el.get("id", 0))))
			var tone: int = el_id % wall_mats.size()
			var roof_tone: int = (el_id / 7) % roof_mats.size()
			var sign_tone: int = (el_id / 3) % sign_mats.size()
			_push_building(ring, h, tone, roof_tone, sign_tone)
			buildings += 1
		elif tags.has("highway"):
			var hw := str(tags["highway"])
			if not road_width.has(hw):
				continue
			var w := float(road_width[hw])
			_push_ribbon(_road_st, ring, w * 0.5, 0.02)
			if w >= 4.0:
				_push_sidewalks(_walk_st, ring, w * 0.5, 1.6, 0.16)
			if MAJOR_KINDS.has(hw) and w >= 6.0:
				_push_markings(ring, w, hw)
			roads += 1
			var route := {"pts": ring, "hw": w * 0.5, "kind": hw}
			all_routes.append(route)
			if MAJOR_KINDS.has(hw):
				major_routes.append(route)

		var nm := str(tags.get("name", ""))
		if nm != "":
			for key in LANDMARK_KEYS:
				var lk: String = LANDMARK_KEYS[key]
				if not landmark_anchors.has(lk) and nm.find(key) != -1:
					landmark_anchors[lk] = _centroid(ring)

	_add_mesh(_road_st, asphalt, "Roads")
	_add_mesh(_walk_st, sidewalk_mat, "Sidewalks")
	_add_mesh(_paint_w, paint_white, "RoadLinesWhite")
	_add_mesh(_paint_y, paint_yellow, "RoadLinesYellow")
	_add_mesh(_shop_st, shop_mat, "ShopFronts")
	_add_mesh(_win_st, glass_mat, "Windows")
	for i in wall_mats.size():
		_add_mesh(_walls_by_tone[i], wall_mats[i], "Walls%d" % i)
	for i in sign_mats.size():
		_add_mesh(_signs_by_tone[i], sign_mats[i], "ShopSigns%d" % i)
	for i in roof_mats.size():
		_add_mesh(_roofs_by_tone[i], roof_mats[i], "Roofs%d" % i)

	if _col_faces.size() > 0:
		var body := StaticBody3D.new()
		body.name = "BuildingColliders"
		var shape := CollisionShape3D.new()
		var concave := ConcavePolygonShape3D.new()
		concave.backface_collision = true
		concave.set_faces(_col_faces)
		shape.shape = concave
		body.add_child(shape)
		add_child(body)

	print("City built: %d roads, %d buildings, %d windows, %d colliders" % [roads, buildings, _window_count, _col_faces.size() / 3])
	return true

func _centroid(ring: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	return c / float(ring.size())

func _add_mesh(st: SurfaceTool, mat: Material, node_name: String) -> void:
	st.set_material(mat)
	var mesh: ArrayMesh = st.commit()
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	add_child(mi)

# ---------------------------------------------------------------- roads

func _push_ribbon(st: SurfaceTool, line: PackedVector2Array, half_w: float, y: float) -> void:
	var along := 0.0
	var v_across := (half_w * 2.0) / ROAD_TILE
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var dir := b - a
		var seg := dir.length()
		if seg < 0.01:
			continue
		dir /= seg
		var n := Vector2(-dir.y, dir.x) * half_w
		var v0 := along / ROAD_TILE
		var v1 := (along + seg) / ROAD_TILE
		_add_quad_uv(st, Vector3(a.x + n.x, y, a.y + n.y), Vector3(a.x - n.x, y, a.y - n.y),
			Vector3(b.x - n.x, y, b.y - n.y), Vector3(b.x + n.x, y, b.y + n.y),
			Vector2(0.0, v0), Vector2(v_across, v0), Vector2(v_across, v1), Vector2(0.0, v1), Vector3.UP)
		along += seg

func _push_sidewalks(st: SurfaceTool, line: PackedVector2Array, half_w: float, walk_w: float, y: float) -> void:
	var along := 0.0
	var wuv := walk_w / WALK_TILE
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var dir := b - a
		var seg := dir.length()
		if seg < 0.01:
			continue
		dir /= seg
		var n := Vector2(-dir.y, dir.x)
		var o0 := n * half_w
		var o1 := n * (half_w + walk_w)
		var u0 := along / WALK_TILE
		var u1 := (along + seg) / WALK_TILE
		_add_quad_uv(st,
			Vector3(a.x + o0.x, y, a.y + o0.y), Vector3(a.x + o1.x, y, a.y + o1.y),
			Vector3(b.x + o1.x, y, b.y + o1.y), Vector3(b.x + o0.x, y, b.y + o0.y),
			Vector2(u0, 0.0), Vector2(u0, wuv), Vector2(u1, wuv), Vector2(u1, 0.0), Vector3.UP)
		_add_quad_uv(st,
			Vector3(a.x - o1.x, y, a.y - o1.y), Vector3(a.x - o0.x, y, a.y - o0.y),
			Vector3(b.x - o0.x, y, b.y - o0.y), Vector3(b.x - o1.x, y, b.y - o1.y),
			Vector2(u0, 0.0), Vector2(u0, wuv), Vector2(u1, wuv), Vector2(u1, 0.0), Vector3.UP)
		along += seg

func _push_markings(line: PackedVector2Array, w: float, kind: String) -> void:
	var half_w := w * 0.5
	var y := 0.035
	var phase := 0.0
	var edges := w >= 7.0 and kind != "motorway_link" and kind != "trunk_link" and kind != "primary_link" and kind != "secondary_link" and kind != "tertiary_link"
	for i in range(line.size() - 1):
		var a := line[i]
		var b := line[i + 1]
		var dir := b - a
		var seg := dir.length()
		if seg < 0.05:
			continue
		dir /= seg
		var n := Vector2(-dir.y, dir.x)
		# Dashed yellow center line: 2.6 m line, 3.4 m gap.
		# Dash positions use an integer index so float rounding can never stall the loop.
		var k := 0
		while true:
			var start := k * 6.0
			if start >= seg:
				break
			var dash_end := minf(start + 2.6, seg)
			if dash_end - start > 0.1:
				_paint_quad(_paint_y, a + dir * start, a + dir * dash_end, n, 0.08, y)
			k += 1
		# White edge lines.
		if edges:
			var off := half_w - 0.4
			_paint_quad(_paint_w, a + n * off, b + n * off, n, 0.07, y)
			_paint_quad(_paint_w, a - n * off, b - n * off, n, 0.07, y)

func _paint_quad(st: SurfaceTool, p0: Vector2, p1: Vector2, n: Vector2, half_w: float, y: float) -> void:
	var off := Vector3(n.x * half_w, 0.0, n.y * half_w)
	var a := Vector3(p0.x, y, p0.y)
	var b := Vector3(p1.x, y, p1.y)
	_add_quad_uv(st, a + off, a - off, b - off, b + off,
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3.UP)

# ---------------------------------------------------------------- buildings

func _push_building(ring: PackedVector2Array, h: float, tone: int, roof_tone: int, sign_tone: int) -> void:
	var closed := PackedVector2Array(ring)
	if closed[0] != closed[closed.size() - 1]:
		closed.append(closed[0])
	var center := _centroid(ring)
	var tile := wall_tiles[tone]
	var wall := _walls_by_tone[tone]
	var shop_h := minf(SHOP_H, h)
	for i in range(closed.size() - 1):
		var a := closed[i]
		var b := closed[i + 1]
		var seg := a.distance_to(b)
		if seg < 0.05:
			continue
		var dir := (b - a) / seg
		# Outward normal in the XZ plane.
		var nrm := Vector2(dir.y, -dir.x)
		var mid := (a + b) * 0.5
		if nrm.dot(mid - center) < 0.0:
			nrm = -nrm
		var out3 := Vector3(nrm.x, 0.0, nrm.y)

		# Shop band (ground floor).
		if h > shop_h:
			_add_wall_quad(_shop_st, a, b, 0.0, shop_h, seg / 2.0, shop_h / 2.5)
		# Upper floors with brick / plaster / tile PBR textures.
		if h > shop_h:
			_add_wall_quad(wall, a, b, shop_h, h, seg / tile, (h - shop_h) / tile)
		else:
			_add_wall_quad(wall, a, b, 0.0, h, seg / tile, h / tile)

		# Glowing sign strip at the top of the shop band.
		if h > shop_h + 0.3 and seg > 2.4:
			var s0 := a + dir * 0.4 + nrm * 0.08
			var s1 := b - dir * 0.4 + nrm * 0.08
			var sy0 := shop_h - SIGN_BAND_H - 0.1
			var sy1 := shop_h - 0.15
			_add_quad_strip(_signs_by_tone[sign_tone], s0, s1, sy0, sy1, out3)

		# Windows on the upper floors (real geometry, slightly proud of the wall).
		if h > shop_h + 0.6 and seg > 2.2:
			var floors := clampi(int((h - shop_h) / FLOOR_H), 0, 24)
			var count := clampi(int(seg / WINDOW_SPACING), 1, 80)
			var spacing := seg / float(count)
			for fl in range(floors):
				var wy0 := shop_h + fl * FLOOR_H + 0.8
				if wy0 + WINDOW_H > h - 0.25:
					continue
				for k in range(count):
					var c := a + dir * ((k + 0.5) * spacing)
					var hw := minf(WINDOW_W, spacing * 0.55) * 0.5
					var w0 := c - dir * hw + nrm * 0.06
					var w1 := c + dir * hw + nrm * 0.06
					_add_quad_strip(_win_st, w0, w1, wy0, wy0 + WINDOW_H, out3)
					_window_count += 1

	# Roof fan.
	var c2 := Vector3(center.x, h, center.y)
	var rc := _roofs_by_tone[roof_tone]
	for i in range(ring.size()):
		var a2 := ring[i]
		var b2 := ring[(i + 1) % ring.size()]
		_add_tri(rc, c2, Vector3(a2.x, h, a2.y), Vector3(b2.x, h, b2.y), Vector3.UP)

func _add_wall_quad(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, u_max: float, v_max: float) -> void:
	var va := Vector3(a.x, y0, a.y)
	var vb := Vector3(b.x, y0, b.y)
	var vc := Vector3(b.x, y1, b.y)
	var vd := Vector3(a.x, y1, a.y)
	var n := (vb - va).cross(vc - va).normalized()
	if absf(n.y) > 0.9:
		n = Vector3(n.x, 0.0, n.z)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(vb)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(n)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(n)
	st.set_uv(Vector2(0.0, v_max)); st.add_vertex(vd)
	# Collision faces (both windings are safe because backface_collision is on).
	_col_faces.append(va); _col_faces.append(vb); _col_faces.append(vc)
	_col_faces.append(va); _col_faces.append(vc); _col_faces.append(vd)

func _add_quad_strip(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3) -> void:
	var va := Vector3(a.x, y0, a.y)
	var vb := Vector3(b.x, y0, b.y)
	var vc := Vector3(b.x, y1, b.y)
	var vd := Vector3(a.x, y1, a.y)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(vb)
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(vd)

func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3 = Vector3.ZERO) -> void:
	var n := normal
	if n == Vector3.ZERO:
		n = (b - a).cross(c - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)

func _add_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2, normal: Vector3) -> void:
	st.set_normal(normal)
	st.set_uv(uv0); st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uv1); st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(uv2); st.add_vertex(c)
	st.set_normal(normal)
	st.set_uv(uv0); st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uv2); st.add_vertex(c)
	st.set_normal(normal)
	st.set_uv(uv3); st.add_vertex(d)
