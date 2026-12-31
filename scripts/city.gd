extends Node3D

# Builds the real streets, sidewalks and buildings of central Tabriz from OpenStreetMap data.
# Textures and the HDRI sky are decoded at runtime from res://assets/hd, so the project
# does not need the Godot import step (no .import files, no .godot cache).
# Resolution tiers: low = 512 px, high = 1024 px (from the 1K copies), ultra = 2048 px
# (from the 4K masters). Low/high keep the Intel HD 620 fast.

const DATA_PATH := "res://data/tabriz_center.json"
const HD_4K := "res://assets/hd/4k/"
const HD_1K := "res://assets/hd/1k/"
const SKY_2K := "res://assets/hd/sky/sky_2k.hdr"
const SKY_8K := "res://assets/hd/sky/sky_8k.hdr"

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
const ZEBRA_SPACING := 240.0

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
var asphalt2: StandardMaterial3D
var asphalt3: StandardMaterial3D
var sidewalk_mat2: StandardMaterial3D
var paint_white: StandardMaterial3D
var paint_yellow: StandardMaterial3D
var sidewalk_mat: StandardMaterial3D
var grass_mat: StandardMaterial3D
var ground_mat: StandardMaterial3D
var glass_mat: StandardMaterial3D
var shop_mat: StandardMaterial3D
var wood_mat: StandardMaterial3D
var trim_mat: StandardMaterial3D
var marble_mat: StandardMaterial3D
var metal_mat: StandardMaterial3D
var metal_rail_mat: StandardMaterial3D
var wall_mats: Array[StandardMaterial3D] = []
var wall_tiles_u: Array[float] = []
var wall_tiles_v: Array[float] = []
var wall_geo_windows: Array[bool] = []
var sign_mats: Array[StandardMaterial3D] = []
var roof_mats: Array[StandardMaterial3D] = []
var roof_tiles: Array[float] = []

# Shared data for the other builders (props, traffic, landmarks).
var major_routes: Array = []      # [{pts: PackedVector2Array, hw: float, kind: String}]
var all_routes: Array = []        # same, all drivable highways
var landmark_anchors: Dictionary = {}

var _tex_cache := {}
var _tier := "high"
var _missing_tex := 0
var _mat_registry: Array = []
var _env: Environment
var _sun: DirectionalLight3D
var _sky_pano: PanoramaSkyMaterial
var _rng := RandomNumberGenerator.new()

# Per build session mesh builders.
var _road_sts: Array[SurfaceTool] = []
var _walk_sts: Array[SurfaceTool] = []
var _paint_w: SurfaceTool
var _paint_y: SurfaceTool
var _walk_st: SurfaceTool
var _win_st: SurfaceTool
var _shop_st: SurfaceTool
var _door_st: SurfaceTool
var _trim_st: SurfaceTool
var _marble_st: SurfaceTool
var _walls_by_tone: Array[SurfaceTool] = []
var _signs_by_tone: Array[SurfaceTool] = []
var _roofs_by_tone: Array[SurfaceTool] = []
var _col_faces := PackedVector3Array()
var _window_count := 0

# Detail instances collected while buildings are generated.
var _balcony_slabs: Array = []
var _balcony_rails: Array = []
var _ac_units: Array = []
var _awnings: Array = []
var _awning_colors: Array = []
var _tanks: Array = []
var _roof_units: Array = []
var _antennas: Array = []
var _dishes: Array = []
var _detail_count := 0

func _ready() -> void:
	_rng.seed = 20260101
	_load_assets()
	_setup_lighting()
	_build_ground()
	var ok := _build_city()
	if not ok:
		push_warning("City data missing, only ground is shown")

# ---------------------------------------------------------------- assets

func _max_tex_size() -> int:
	match _tier:
		"low":
			return 512
		"ultra":
			return 2048
	return 1024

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
			var cache_path := "user://tabriz_" + path.get_file().get_basename() + ".hdr"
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
		img.resize(maxi(1, int(round(img.get_width() * s))), maxi(1, int(round(img.get_height() * s))), Image.INTERPOLATE_BILINEAR)
	return img

func get_hd_texture(set_name: String, map_name: String) -> Texture2D:
	return _tex(set_name, map_name)

func _tex(set_name: String, map_name: String) -> Texture2D:
	var key := _tier + "|" + set_name + "|" + map_name
	if _tex_cache.has(key):
		return _tex_cache[key]
	var base := HD_4K if _tier == "ultra" else HD_1K
	var path := base + set_name + "/" + set_name + "_" + map_name + ".jpg"
	var img := _decode(path, _max_tex_size())
	var t: Texture2D = null
	if img != null:
		t = ImageTexture.create_from_image(img)
	elif map_name == "Color" or map_name == "NormalGL" or map_name == "Roughness":
		_missing_tex += 1
	_tex_cache[key] = t
	return t

func _apply_pbr(m: StandardMaterial3D, set_name: String, tint: Color, rough_scale: float, uv_scale: Vector3) -> void:
	m.albedo_texture = _tex(set_name, "Color")
	m.albedo_color = tint
	var n := _tex(set_name, "NormalGL")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
	else:
		m.normal_enabled = false
	var r := _tex(set_name, "Roughness")
	if r != null:
		m.roughness_texture = r
		m.roughness_texture_channel = 0
		m.roughness = rough_scale
	else:
		m.roughness_texture = null
		m.roughness = 0.85 * rough_scale
	var ao := _tex(set_name, "AmbientOcclusion")
	if ao != null:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_texture_channel = 0
	else:
		m.ao_enabled = false
	m.uv1_scale = uv_scale

func _pbr(set_name: String, tile: float, tint: Color, rough_scale: float = 1.0, register_tile: bool = true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var uv_scale := Vector3.ONE
	if register_tile and tile > 0.0:
		# UVs are written in tiles (meters / tile), so no extra scale here.
		uv_scale = Vector3.ONE
	else:
		uv_scale = Vector3(tile, tile, 1.0) if tile > 0.0 else Vector3.ONE
	_apply_pbr(m, set_name, tint, rough_scale, uv_scale)
	_mat_registry.append({"mat": m, "set": set_name, "tint": tint, "rough": rough_scale, "uv": uv_scale})
	return m

func _plain(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _load_assets() -> void:
	_missing_tex = 0
	_mat_registry.clear()

	# Ground outside roads: grass field and packed earth ring (textures tiled by uv1_scale).
	grass_mat = _pbr("Grass004", 0.0, Color(0.78, 0.82, 0.74), 1.0, true)
	grass_mat.cull_mode = BaseMaterial3D.CULL_BACK
	grass_mat.uv1_scale = Vector3(3600.0 / 4.0, 2900.0 / 4.0, 1.0)
	_mat_registry[-1]["uv"] = grass_mat.uv1_scale
	ground_mat = _pbr("Ground003", 0.0, Color(0.85, 0.8, 0.72), 1.0, true)
	ground_mat.uv1_scale = Vector3(16000.0 / 3.0, 16000.0 / 3.0, 1.0)
	_mat_registry[-1]["uv"] = ground_mat.uv1_scale

	# Wet looking asphalt that reflects the sky (SSR + sky reflections).
	asphalt = _pbr("Asphalt026C", ROAD_TILE, Color(0.62, 0.62, 0.66), 0.62)
	asphalt.cull_mode = BaseMaterial3D.CULL_BACK
	asphalt2 = _pbr("Asphalt019", ROAD_TILE, Color(0.6, 0.6, 0.62), 0.72)
	asphalt2.cull_mode = BaseMaterial3D.CULL_BACK
	asphalt3 = _pbr("Road006", ROAD_TILE, Color(0.58, 0.58, 0.6), 0.78)
	asphalt3.cull_mode = BaseMaterial3D.CULL_BACK
	sidewalk_mat = _pbr("PavingStones136", WALK_TILE, Color(0.86, 0.84, 0.8), 1.0)
	sidewalk_mat.cull_mode = BaseMaterial3D.CULL_BACK
	sidewalk_mat2 = _pbr("PavingStones138", WALK_TILE, Color(0.84, 0.84, 0.8), 1.0)
	sidewalk_mat2.cull_mode = BaseMaterial3D.CULL_BACK

	paint_white = _plain(Color(0.9, 0.9, 0.88), 0.55)
	paint_yellow = _plain(Color(0.9, 0.72, 0.1), 0.55)
	paint_white.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint_yellow.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Wall variants. "win" = we add our own window quads; facade textures bring their own windows.
	# [set, tile_u, tile_v, tint, own_windows]
	var wall_defs := [
		["Bricks075A", 2.6, 2.6, Color(1.0, 0.93, 0.86), true, false],
		["Bricks003", 2.4, 2.4, Color(0.95, 0.9, 0.86), true, false],
		["Bricks084", 2.6, 2.6, Color(0.98, 0.94, 0.86), true, false],
		["Bricks085", 2.4, 2.4, Color(0.9, 0.82, 0.78), true, false],
		["Bricks094", 2.4, 2.4, Color(0.9, 0.86, 0.82), true, false],
		["Plaster001", 3.2, 3.2, Color(0.97, 0.91, 0.79), true, false],
		["Plaster002", 3.2, 3.2, Color(0.9, 0.86, 0.78), true, false],
		["Plaster007", 3.2, 3.2, Color(0.95, 0.9, 0.8), true, false],
		["Concrete034", 3.2, 3.2, Color(0.86, 0.86, 0.84), true, false],
		["Concrete036", 3.2, 3.2, Color(0.82, 0.8, 0.78), true, false],
		["Concrete048", 3.2, 3.2, Color(0.92, 0.86, 0.76), true, false],
		["Tiles040", 2.4, 2.4, Color(0.95, 0.93, 0.88), true, false],
		["Tiles107", 2.2, 2.2, Color(0.92, 0.93, 0.95), true, false],
		["Tiles074", 2.4, 2.4, Color(0.93, 0.92, 0.88), true, false],
		["Tiles078", 2.6, 2.6, Color(0.9, 0.9, 0.88), true, false],
		["Tiles093", 2.4, 2.4, Color(0.85, 0.82, 0.78), true, false],
		["Facade024A", 22.4, 34.1, Color(0.92, 0.94, 0.97), false, false],
		["Facade001", 16.8, 16.8, Color(0.8, 0.9, 1.0), false, false],
		["Facade021A", 20.0, 30.0, Color(0.94, 0.92, 0.88), false, false],
		["Facade022A", 20.0, 30.0, Color(0.9, 0.9, 0.92), false, false],
		["Facade018A", 22.0, 44.0, Color(0.86, 0.9, 0.96), false, false],
	]
	wall_mats.clear()
	wall_tiles_u.clear()
	wall_tiles_v.clear()
	wall_geo_windows.clear()
	for d in wall_defs:
		var wm := _pbr(str(d[0]), 0.0, d[3], 1.0, true)
		wall_mats.append(wm)
		wall_tiles_u.append(float(d[1]))
		wall_tiles_v.append(float(d[2]))
		wall_geo_windows.append(bool(d[4]))

	# Trim (parapets / cornices), marble belt, wood doors, metal.
	trim_mat = _pbr("Travertine009", 2.0, Color(0.92, 0.9, 0.84), 0.9)
	marble_mat = _pbr("Marble014", 2.4, Color(0.92, 0.9, 0.86), 0.7)
	wood_mat = _pbr("Wood049", 1.2, Color(0.7, 0.5, 0.34), 0.85)
	metal_mat = _pbr("Metal032", 2.0, Color(0.55, 0.56, 0.58), 0.7)
	metal_rail_mat = _pbr("Metal049A", 1.6, Color(0.5, 0.52, 0.55), 0.55)

	shop_mat = _plain(Color(0.11, 0.12, 0.14), 0.3, 0.35)
	glass_mat = _plain(Color(0.05, 0.08, 0.12), 0.06, 0.9)

	# Glowing shop sign strips.
	var sign_colors := [Color(0.85, 0.12, 0.10), Color(0.1, 0.35, 0.8), Color(0.1, 0.6, 0.3), Color(0.95, 0.55, 0.1), Color(0.95, 0.95, 0.9)]
	sign_mats.clear()
	for c in sign_colors:
		var sm := _plain(c, 0.4)
		sm.emission_enabled = true
		sm.emission = c
		sm.emission_energy_multiplier = 0.7
		sign_mats.append(sm)

	# Roof materials: clay tiles, old city roof, brown modern tiles, metal sheet.
	var roof_defs := [
		["RoofingTiles013A", 2.4, Color(1.0, 0.96, 0.92), 1.0],
		["RoofingTiles006", 2.6, Color(0.95, 0.9, 0.86), 1.0],
		["RoofingTiles001", 2.4, Color(0.92, 0.88, 0.82), 1.0],
		["Metal032", 3.0, Color(0.62, 0.63, 0.66), 0.8],
	]
	roof_mats.clear()
	roof_tiles.clear()
	for d in roof_defs:
		roof_mats.append(_pbr(str(d[0]), 0.0, d[2], float(d[3]), true))
		roof_tiles.append(float(d[1]))

	if _missing_tex > 0:
		print("HD pack not found (%d textures missing): using plain fallback materials" % _missing_tex)

func _refresh_materials() -> void:
	for d in _mat_registry:
		_apply_pbr(d["mat"], d["set"], d["tint"], d["rough"], d["uv"])
	_refresh_sky()

func _refresh_sky() -> void:
	if _sky_pano == null:
		return
	var max_sz := 2048
	if _tier == "low":
		max_sz = 1024
	elif _tier == "ultra":
		max_sz = 4096
	var path := SKY_8K if _tier == "ultra" else SKY_2K
	var img := _decode(path, max_sz)
	if img == null and path != SKY_2K:
		img = _decode(SKY_2K, max_sz)
	if img != null:
		_sky_pano.panorama = ImageTexture.create_from_image(img)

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
	var sky_img := _decode(SKY_2K, 2048)
	if sky_img != null:
		_sky_pano = PanoramaSkyMaterial.new()
		_sky_pano.panorama = ImageTexture.create_from_image(sky_img)
		sky.sky_material = _sky_pano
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
	var old_tier := _tier
	_tier = level
	if old_tier != _tier:
		_refresh_materials()
	var high := level != "low"
	_env.sdfgi_enabled = high
	_env.ssr_enabled = high
	_env.ssao_enabled = high
	_env.volumetric_fog_enabled = high
	_env.glow_enabled = true
	if _sun != null:
		_sun.directional_shadow_max_distance = 90.0 if level == "low" else (240.0 if level == "ultra" else 180.0)

# ---------------------------------------------------------------- ground

func _build_ground() -> void:
	# Packed earth ring around the dense city.
	var dirt := MeshInstance3D.new()
	dirt.name = "GroundDirt"
	var big := PlaneMesh.new()
	big.size = Vector2(16000.0, 16000.0)
	dirt.mesh = big
	dirt.material_override = ground_mat
	dirt.position = Vector3(0.0, -0.2, 0.0)
	add_child(dirt)

	# Grass field under the city (PBR grass, tiled by uv1_scale).
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(3600.0, 2900.0)
	ground.mesh = plane
	ground.material_override = grass_mat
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

	_road_sts = [_new_st(), _new_st(), _new_st()]
	_walk_sts = [_new_st(), _new_st()]
	_paint_w = _new_st()
	_paint_y = _new_st()
	_walk_st = _new_st()
	_win_st = _new_st()
	_shop_st = _new_st()
	_door_st = _new_st()
	_trim_st = _new_st()
	_marble_st = _new_st()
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
	_detail_count = 0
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
			var rmat_i: int = roads % 3
			_push_ribbon(_road_sts[rmat_i], ring, w * 0.5, 0.02)
			if w >= 4.0:
				_push_sidewalks(_walk_sts[roads % 2], ring, w * 0.5, 1.6, 0.16)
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

	_add_mesh(_road_sts[0], asphalt, "Roads0")
	_add_mesh(_road_sts[1], asphalt2, "Roads1")
	_add_mesh(_road_sts[2], asphalt3, "Roads2")
	_add_mesh(_walk_sts[0], sidewalk_mat, "Sidewalks0")
	_add_mesh(_walk_sts[1], sidewalk_mat2, "Sidewalks1")
	_add_mesh(_paint_w, paint_white, "RoadLinesWhite")
	_add_mesh(_paint_y, paint_yellow, "RoadLinesYellow")
	_add_mesh(_shop_st, shop_mat, "ShopFronts")
	_add_mesh(_win_st, glass_mat, "Windows")
	_add_mesh(_door_st, wood_mat, "ShopDoors")
	_add_mesh(_trim_st, trim_mat, "Parapets")
	_add_mesh(_marble_st, marble_mat, "MarbleBelts")
	for i in wall_mats.size():
		_add_mesh(_walls_by_tone[i], wall_mats[i], "Walls%d" % i)
	for i in sign_mats.size():
		_add_mesh(_signs_by_tone[i], sign_mats[i], "ShopSigns%d" % i)
	for i in roof_mats.size():
		_add_mesh(_roofs_by_tone[i], roof_mats[i], "Roofs%d" % i)

	_build_details()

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

	print("City built: %d roads, %d buildings, %d windows, %d colliders, %d details" % [roads, buildings, _window_count, _col_faces.size() / 3, _detail_count])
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

# ---------------------------------------------------------------- details

func _make_mm(node_name: String, mesh: Mesh, mat: Material, xforms: Array, colors: Array = []) -> void:
	if xforms.is_empty():
		return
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

func _build_details() -> void:
	# Balconies: concrete slab + metal railing.
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(1.9, 0.14, 1.05)
	_make_mm("BalconySlabs", slab_mesh, trim_mat, _balcony_slabs)
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(1.9, 0.92, 0.07)
	_make_mm("BalconyRailings", rail_mesh, metal_rail_mat, _balcony_rails)

	# Wall mounted air conditioner units.
	var ac_mesh := BoxMesh.new()
	ac_mesh.size = Vector3(0.82, 0.55, 0.34)
	var ac_mat := _plain(Color(0.82, 0.82, 0.8), 0.6, 0.2)
	_make_mm("ACUnits", ac_mesh, ac_mat, _ac_units)

	# Shop awnings, tinted by instance color.
	var awn_mesh := BoxMesh.new()
	awn_mesh.size = Vector3(3.0, 0.08, 1.2)
	var awn_mat := _plain(Color(1, 1, 1), 0.8, 0.0)
	awn_mat.vertex_color_use_as_albedo = true
	_make_mm("Awnings", awn_mesh, awn_mat, _awnings, _awning_colors)

	# Rooftop: water tanks, HVAC boxes, antennas, satellite dishes.
	var tank_mesh := CylinderMesh.new()
	tank_mesh.top_radius = 0.78
	tank_mesh.bottom_radius = 0.78
	tank_mesh.height = 1.7
	tank_mesh.radial_segments = 12
	tank_mesh.rings = 1
	_make_mm("RooftopTanks", tank_mesh, metal_mat, _tanks)

	var hvac_mesh := BoxMesh.new()
	hvac_mesh.size = Vector3(1.25, 0.85, 0.95)
	var hvac_mat := _plain(Color(0.62, 0.63, 0.65), 0.55, 0.4)
	_make_mm("RooftopHVAC", hvac_mesh, hvac_mat, _roof_units)

	var ant_mesh := CylinderMesh.new()
	ant_mesh.top_radius = 0.025
	ant_mesh.bottom_radius = 0.04
	ant_mesh.height = 3.4
	ant_mesh.radial_segments = 5
	ant_mesh.rings = 1
	_make_mm("RooftopAntennas", ant_mesh, metal_rail_mat, _antennas)

	var dish_mesh := CylinderMesh.new()
	dish_mesh.top_radius = 0.5
	dish_mesh.bottom_radius = 0.5
	dish_mesh.height = 0.07
	dish_mesh.radial_segments = 12
	dish_mesh.rings = 1
	var dish_mat := _plain(Color(0.8, 0.8, 0.78), 0.5, 0.3)
	_make_mm("RooftopDishes", dish_mesh, dish_mat, _dishes)

	# Detail counters (for the build log).
	print("Details: %d balconies, %d AC units, %d awnings, %d tanks, %d roof units, %d antennas, %d dishes" % [
		_balcony_slabs.size(), _ac_units.size(), _awnings.size(), _tanks.size(), _roof_units.size(), _antennas.size(), _dishes.size()])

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
	var edges := w >= 7.0 and kind != "motorway_link" and kind != "trunk_link" and kind != "primary_link" and kind != "secondary_link" and kind != "tertiary_link"
	var along_total := 0.0
	var next_zebra := 8.0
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
		# Zebra crossings along the route.
		if seg > 8.0:
			while next_zebra < along_total + seg - 4.0:
				var frac := next_zebra - along_total
				if frac >= 0.5:
					_push_zebra(a + dir * frac, dir, n, w)
				next_zebra += ZEBRA_SPACING
		along_total += seg

func _push_zebra(p: Vector2, dir: Vector2, n: Vector2, w: float) -> void:
	var count := int((w - 1.4) / 0.95)
	if count < 2:
		return
	var start := -0.5 * float(count - 1) * 0.95
	for k in range(count):
		var off := start + k * 0.95
		var p0 := p + n * off
		var p1 := p0 + dir * 3.0
		_paint_quad(_paint_w, p0, p1, n, 0.26, 0.045)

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
	var tu := wall_tiles_u[tone]
	var tv := wall_tiles_v[tone]
	var wall := _walls_by_tone[tone]
	var geo_win: bool = wall_geo_windows[tone]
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

		# Shop band (ground floor) with dark glass.
		if h > shop_h:
			_add_wall_quad(_shop_st, a, b, 0.0, shop_h, seg / 2.0, shop_h / 2.5)
		# Upper floors with brick / plaster / tile / facade textures.
		if h > shop_h:
			_add_wall_quad(wall, a, b, shop_h, h, seg / tu, (h - shop_h) / tv)
		else:
			_add_wall_quad(wall, a, b, 0.0, h, seg / tu, h / tv)

		# Parapet (stone trim) along the roof edge: outer face and top cap.
		if h > 2.0:
			var p_out := nrm * 0.16
			var pa := a + p_out
			var pb := b + p_out
			_add_trim_face(_trim_st, pa, pb, h - 0.05, h + 0.65, seg / 2.0, 0.7 / 2.0, out3)
			_add_trim_top(_trim_st, pa, pb, a, b, h + 0.65, seg / 2.0, 0.32 / 2.0)
			# Cornice belt just under the parapet: marble band.
			_add_trim_face(_trim_st, a + nrm * 0.22, b + nrm * 0.22, h - 0.32, h - 0.02, seg / 2.4, 0.3 / 2.4, out3)

		# Marble belt between the shop band and the first floor.
		if h > shop_h + 0.4:
			_add_trim_face(_marble_st, a + nrm * 0.05, b + nrm * 0.05, shop_h - 0.02, shop_h + 0.24, seg / 2.4, 0.26 / 2.4, out3)

		# Glowing sign strip at the top of the shop band.
		if h > shop_h + 0.3 and seg > 2.4:
			var s0 := a + dir * 0.4 + nrm * 0.08
			var s1 := b - dir * 0.4 + nrm * 0.08
			var sy0 := shop_h - SIGN_BAND_H - 0.1
			var sy1 := shop_h - 0.15
			_add_quad_strip(_signs_by_tone[sign_tone], s0, s1, sy0, sy1, out3)

		# Wooden shop doors on the ground floor.
		if h > 2.6 and seg > 5.0:
			var doors := clampi(int(seg / 9.0), 0, 12)
			for k in range(doors):
				var dc := a + dir * ((float(k) + 0.5) * seg / float(doors)) + nrm * 0.07
				_add_quad_strip(_door_st, dc - dir * 0.7, dc + dir * 0.7, 0.05, 2.45, out3, 1.4 / 1.2, 2.4 / 1.2)

		# Awnings over some shop fronts.
		if h > shop_h + 0.4 and seg > 3.2 and _rng.randf() < 0.55:
			var abasis := _face_basis(dir, nrm)
			var apos := Vector3(mid.x + nrm.x * 0.52, shop_h - 0.08, mid.y + nrm.y * 0.52)
			var axf := Transform3D(abasis * Basis(Vector3.RIGHT, deg_to_rad(18.0)), apos)
			_awnings.append(axf)
			var pal := [Color(0.72, 0.16, 0.12), Color(0.14, 0.34, 0.62), Color(0.16, 0.48, 0.24), Color(0.85, 0.62, 0.18), Color(0.9, 0.88, 0.82), Color(0.38, 0.2, 0.42)]
			_awning_colors.append(pal[_rng.randi() % pal.size()])
			_detail_count += 1

		# Windows + balconies + AC units on the upper floors.
		if h > shop_h + 0.6 and seg > 2.2:
			var floors := clampi(int((h - shop_h) / FLOOR_H), 0, 24)
			var count := clampi(int(seg / WINDOW_SPACING), 1, 80)
			var spacing := seg / float(count)
			var fbasis := _face_basis(dir, nrm)
			for fl in range(floors):
				var wy0 := shop_h + fl * FLOOR_H + 0.8
				if wy0 + WINDOW_H > h - 0.25:
					continue
				for k in range(count):
					var c := a + dir * ((k + 0.5) * spacing)
					if geo_win:
						var hw := minf(WINDOW_W, spacing * 0.55) * 0.5
						var w0 := c - dir * hw + nrm * 0.06
						var w1 := c + dir * hw + nrm * 0.06
						_add_quad_strip(_win_st, w0, w1, wy0, wy0 + WINDOW_H, out3)
						_window_count += 1
					# Wall air conditioner unit under / beside a window.
					if _rng.randf() < 0.24:
						var acp := Vector3(c.x + nrm.x * 0.24, wy0 - 0.42, c.y + nrm.y * 0.24)
						_ac_units.append(Transform3D(fbasis, acp))
						_detail_count += 1
					# Balcony on some floors of wide facades.
					if geo_win and fl >= 1 and seg > 6.0 and _rng.randf() < 0.22:
						var slab_p := Vector3(c.x + nrm.x * 0.55, wy0 - 0.16, c.y + nrm.y * 0.55)
						_balcony_slabs.append(Transform3D(fbasis, slab_p))
						var rail_p := Vector3(c.x + nrm.x * 1.02, wy0 + 0.34, c.y + nrm.y * 1.02)
						_balcony_rails.append(Transform3D(fbasis, rail_p))
						_detail_count += 2

	# Roof surface with tile texture (UV in world XZ / tile).
	var c2 := Vector3(center.x, h, center.y)
	var rc := _roofs_by_tone[roof_tone]
	var rt := roof_tiles[roof_tone]
	for i in range(ring.size()):
		var a2 := ring[i]
		var b2 := ring[(i + 1) % ring.size()]
		_add_roof_tri(rc, c2, Vector3(a2.x, h, a2.y), Vector3(b2.x, h, b2.y), rt)

	# Rooftop details: tanks, HVAC boxes, antennas, satellite dishes.
	if h > 3.0 and ring.size() >= 3:
		var spread := 2.2
		if _rng.randf() < 0.55:
			var tp := _roof_point(center, spread)
			_tanks.append(Transform3D(Basis.IDENTITY, Vector3(tp.x, h + 0.85, tp.y)))
			_detail_count += 1
		var hv := _rng.randi_range(1, 2)
		for _i in range(hv):
			var hp := _roof_point(center, spread)
			_roof_units.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU), Vector3(hp.x, h + 0.43, hp.y)))
			_detail_count += 1
		if h > 7.0 and _rng.randf() < 0.55:
			var ap := _roof_point(center, spread)
			_antennas.append(Transform3D(Basis.IDENTITY, Vector3(ap.x, h + 1.7, ap.y)))
			_detail_count += 1
		if _rng.randf() < 0.45:
			var dp := _roof_point(center, spread)
			var db := Basis(Vector3.RIGHT, deg_to_rad(55.0)) * Basis(Vector3.UP, _rng.randf() * TAU)
			_dishes.append(Transform3D(db, Vector3(dp.x, h + 1.1, dp.y)))
			_detail_count += 1

func _face_basis(dir: Vector2, nrm: Vector2) -> Basis:
	# x = along the wall, y = up, -z = outward.
	return Basis(Vector3(dir.x, 0.0, dir.y), Vector3.UP, Vector3(-nrm.x, 0.0, -nrm.y))

func _roof_point(center: Vector2, spread: float) -> Vector2:
	return center + Vector2(_rng.randf_range(-spread, spread), _rng.randf_range(-spread, spread))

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

func _add_trim_face(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, u_max: float, v_max: float, normal: Vector3) -> void:
	var va := Vector3(a.x, y0, a.y)
	var vb := Vector3(b.x, y0, b.y)
	var vc := Vector3(b.x, y1, b.y)
	var vd := Vector3(a.x, y1, a.y)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(vb)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, v_max)); st.add_vertex(vd)

func _add_trim_top(st: SurfaceTool, a: Vector2, b: Vector2, a_in: Vector2, b_in: Vector2, y: float, u_max: float, v_max: float) -> void:
	# Top face of the parapet; winding chosen so the normal points up.
	var va := Vector3(a_in.x, y, a_in.y)
	var vb := Vector3(b_in.x, y, b_in.y)
	var vc := Vector3(b.x, y, b.y)
	var vd := Vector3(a.x, y, a.y)
	var n := Vector3.UP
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

func _add_quad_strip(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, y1: float, normal: Vector3, u_max: float = 1.0, v_max: float = 1.0) -> void:
	var va := Vector3(a.x, y0, a.y)
	var vb := Vector3(b.x, y0, b.y)
	var vc := Vector3(b.x, y1, b.y)
	var vd := Vector3(a.x, y1, a.y)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, 0.0)); st.add_vertex(vb)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(va)
	st.set_normal(normal)
	st.set_uv(Vector2(u_max, v_max)); st.add_vertex(vc)
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, v_max)); st.add_vertex(vd)

func _add_roof_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tile: float) -> void:
	var n := Vector3.UP
	st.set_normal(n)
	st.set_uv(Vector2(a.x / tile, a.z / tile)); st.add_vertex(a)
	st.set_normal(n)
	st.set_uv(Vector2(b.x / tile, b.z / tile)); st.add_vertex(b)
	st.set_normal(n)
	st.set_uv(Vector2(c.x / tile, c.z / tile)); st.add_vertex(c)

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
