extends Node3D

# Stylized 3D landmarks of Tabriz built from simple primitives and placed at real map
# positions. Anchors come from matching OSM building names; a few are approximate.

const LON0 := 46.29628
const LAT0 := 38.07412
const M_PER_DEG_LON := 87836.0
const M_PER_DEG_LAT := 110205.0

# Approximate positions (lat, lon) used when the OSM data has no named anchor.
const FALLBACK := {
	"saat": Vector2(38.07385, 46.29240),
	"arg": Vector2(38.07243, 46.28886),
	"blue_mosque": Vector2(38.07369, 46.30111),
	"bazaar": Vector2(38.0805, 46.2935),
	"maqbarat": Vector2(38.0855, 46.2955),
	"qari_bridge": Vector2(38.0880, 46.2895),
	"museum": Vector2(38.07359, 46.30004),
	"constitution": Vector2(38.08175, 46.28869),
	"jameh_mosque": Vector2(38.08094, 46.29087),
	"elgoli": Vector2(38.0460, 46.3270),
}

var brick: StandardMaterial3D
var brick_red: StandardMaterial3D
var plaster: StandardMaterial3D
var stone: StandardMaterial3D
var rock: StandardMaterial3D
var turquoise: StandardMaterial3D
var gold: StandardMaterial3D
var water: StandardMaterial3D
var dark: StandardMaterial3D
var white_face: StandardMaterial3D
var built: Array[String] = []

func build(anchors: Dictionary, city = null) -> void:
	_make_materials(city)
	# anchors store world XZ Vector2 keyed by landmark key.
	_build_saat(_site("saat", anchors))
	_build_arg(_site("arg", anchors))
	_build_blue_mosque(_site("blue_mosque", anchors))
	_build_bazaar(_site("bazaar", anchors))
	_build_maqbarat(_site("maqbarat", anchors))
	_build_qari_bridge(_site("qari_bridge", anchors))
	_build_museum(_site("museum", anchors))
	_build_constitution(_site("constitution", anchors))
	_build_jameh(_site("jameh_mosque", anchors))
	_build_elgoli(_site("elgoli", anchors))
	print("Landmarks built: " + ", ".join(built))

func _site(key: String, anchors: Dictionary) -> Vector2:
	if anchors.has(key):
		return anchors[key]
	if FALLBACK.has(key):
		var ll: Vector2 = FALLBACK[key]
		return Vector2((ll.y - LON0) * M_PER_DEG_LON, (LAT0 - ll.x) * M_PER_DEG_LAT)
	return Vector2.ZERO

func _mat(color: Color, roughness: float, metallic: float = 0.0, emission: Color = Color.BLACK, energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
	return m

func _pbr_triplanar(city, set_name: String, tile: float, tint: Color, rough_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = city.get_hd_texture(set_name, "Color")
	var n: Texture2D = city.get_hd_texture(set_name, "NormalGL")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
	var r: Texture2D = city.get_hd_texture(set_name, "Roughness")
	if r != null:
		m.roughness_texture = r
		m.roughness_texture_channel = 0
	m.roughness = rough_scale
	var ao: Texture2D = city.get_hd_texture(set_name, "AmbientOcclusion")
	if ao != null:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_texture_channel = 0
	# Triplanar in object space: tiling stays correct on boxes of any size.
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(1.0 / tile, 1.0 / tile, 1.0 / tile)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _make_materials(city = null) -> void:
	if city != null:
		brick = _pbr_triplanar(city, "Bricks075A", 2.6, Color(1.0, 0.94, 0.88), 1.0)
		brick_red = _pbr_triplanar(city, "Bricks003", 2.4, Color(0.95, 0.9, 0.86), 1.0)
		plaster = _pbr_triplanar(city, "Plaster001", 3.2, Color(0.97, 0.92, 0.82), 1.0)
		stone = _pbr_triplanar(city, "Travertine009", 2.0, Color(0.92, 0.9, 0.84), 0.9)
		rock = _pbr_triplanar(city, "Rock030", 2.2, Color(0.8, 0.78, 0.74), 0.95)
	else:
		brick = _mat(Color(0.62, 0.36, 0.24), 0.9)
		brick_red = _mat(Color(0.55, 0.26, 0.18), 0.9)
		plaster = _mat(Color(0.85, 0.78, 0.64), 0.85)
		stone = _mat(Color(0.7, 0.66, 0.58), 0.8)
		rock = _mat(Color(0.55, 0.53, 0.5), 0.9)
	turquoise = _mat(Color(0.1, 0.42, 0.55), 0.35, 0.2)
	gold = _mat(Color(0.85, 0.65, 0.2), 0.25, 0.9)
	water = _mat(Color(0.05, 0.16, 0.24), 0.05, 0.3)
	dark = _mat(Color(0.08, 0.07, 0.06), 0.9)
	white_face = _mat(Color(0.95, 0.93, 0.88), 0.5, 0.0, Color(0.9, 0.88, 0.8), 0.25)

func _group(pos: Vector2, title: String, node_name: String, label_h: float) -> Node3D:
	var g := Node3D.new()
	g.name = node_name
	g.position = Vector3(pos.x, 0.0, pos.y)
	add_child(g)
	var lbl := Label3D.new()
	lbl.text = title
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 96
	lbl.pixel_size = 0.04
	lbl.outline_size = 18
	lbl.modulate = Color(1.0, 0.95, 0.8)
	lbl.position = Vector3(0.0, label_h, 0.0)
	g.add_child(lbl)
	built.append(title)
	return g

func _part(g: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if mesh is PrimitiveMesh:
		mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	g.add_child(mi)
	return mi

func _box(g: Node3D, size: Vector3, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _part(g, m, mat, pos, rot_deg)

func _cyl(g: Node3D, r_top: float, r_bottom: float, h: float, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return _part(g, m, mat, pos, rot_deg)

func _sphere(g: Node3D, r: float, h: float, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 20
	m.rings = 10
	return _part(g, m, mat, pos, Vector3.ZERO, scl)

func _cone(g: Node3D, r: float, h: float, mat: Material, pos: Vector3, segs: int = 16) -> MeshInstance3D:
	return _cyl(g, 0.12, r, h, mat, pos, Vector3.ZERO, segs)

# ---------------------------------------------------------------- models

func _build_saat(pos: Vector2) -> void:
	var g := _group(pos, "Saat Tower", "SaatTower", 46.0)
	_box(g, Vector3(30.0, 9.0, 13.0), plaster, Vector3(0.0, 4.5, 0.0))
	_box(g, Vector3(11.0, 38.0, 11.0), stone, Vector3(0.0, 19.0, 0.0))
	_box(g, Vector3(12.4, 1.4, 12.4), brick_red, Vector3(0.0, 31.0, 0.0))
	# Four clock faces.
	var clock := CylinderMesh.new()
	clock.top_radius = 2.4
	clock.bottom_radius = 2.4
	clock.height = 0.25
	clock.radial_segments = 20
	clock.rings = 1
	var hand := BoxMesh.new()
	hand.size = Vector3(0.25, 1.7, 0.12)
	for side in 4:
		var ang := side * 90.0
		var dir := Vector3(sin(deg_to_rad(ang)), 0.0, cos(deg_to_rad(ang)))
		_part(g, clock, white_face, Vector3(0.0, 31.0, 0.0) + dir * 5.6, Vector3(90.0, ang, 0.0))
		_part(g, hand, dark, Vector3(0.0, 31.6, 0.0) + dir * 5.8, Vector3(0.0, ang, 20.0))
	_cyl(g, 3.4, 4.2, 2.0, stone, Vector3(0.0, 38.8, 0.0))
	_cone(g, 3.2, 5.5, turquoise, Vector3(0.0, 42.6, 0.0))
	# Side roofs.
	_box(g, Vector3(31.0, 0.6, 14.0), brick_red, Vector3(0.0, 9.3, 0.0))

func _build_arg(pos: Vector2) -> void:
	var g := _group(pos, "Arg-e Alishah", "ArgAlishah", 27.0)
	_box(g, Vector3(58.0, 22.0, 4.5), brick, Vector3(0.0, 11.0, 0.0))
	_box(g, Vector3(4.5, 22.0, 26.0), brick, Vector3(-27.0, 11.0, 0.0))
	_box(g, Vector3(4.5, 22.0, 26.0), brick, Vector3(27.0, 11.0, 0.0))
	# Deep arch portal: dark recessed half disc plus piers.
	_box(g, Vector3(11.0, 9.0, 1.0), dark, Vector3(0.0, 4.5, 2.4))
	var half := CylinderMesh.new()
	half.top_radius = 5.5
	half.bottom_radius = 5.5
	half.height = 1.0
	half.radial_segments = 20
	half.rings = 1
	_part(g, half, dark, Vector3(0.0, 9.0, 2.4), Vector3(90.0, 0.0, 0.0))
	_box(g, Vector3(3.0, 22.0, 6.0), brick_red, Vector3(-14.0, 11.0, 2.0))
	_box(g, Vector3(3.0, 22.0, 6.0), brick_red, Vector3(14.0, 11.0, 2.0))
	_box(g, Vector3(62.0, 1.2, 6.0), brick_red, Vector3(0.0, 22.4, 0.0))
	# Stone plinth at the base of the wall.
	_box(g, Vector3(64.0, 1.1, 8.0), rock, Vector3(0.0, 0.55, 0.0))

func _build_blue_mosque(pos: Vector2) -> void:
	var g := _group(pos, "Blue Mosque", "BlueMosque", 34.0)
	_box(g, Vector3(32.0, 13.0, 26.0), turquoise, Vector3(0.0, 6.5, 0.0))
	_box(g, Vector3(34.0, 1.0, 28.0), stone, Vector3(0.0, 13.4, 0.0))
	_sphere(g, 9.0, 17.0, turquoise, Vector3(0.0, 14.5, 0.0), Vector3(1.0, 0.95, 1.0))
	_cone(g, 1.0, 3.0, gold, Vector3(0.0, 24.0, 0.0))
	for sx in [-13.0, 13.0]:
		_cyl(g, 1.0, 1.4, 34.0, turquoise, Vector3(sx, 17.0, 11.0))
		_cyl(g, 1.9, 1.9, 1.0, stone, Vector3(sx, 26.0, 11.0))
		_cyl(g, 1.9, 1.9, 1.0, stone, Vector3(sx, 18.0, 11.0))
		_cone(g, 1.2, 5.0, turquoise, Vector3(sx, 36.5, 11.0))
	# Front portal.
	_box(g, Vector3(10.0, 15.0, 3.0), turquoise, Vector3(0.0, 7.5, 14.0))
	_box(g, Vector3(6.0, 9.0, 0.6), dark, Vector3(0.0, 4.5, 15.6))
	_cone(g, 3.6, 4.5, turquoise, Vector3(0.0, 17.5, 14.0))

func _build_bazaar(pos: Vector2) -> void:
	var g := _group(pos, "Tabriz Bazaar", "TabrizBazaar", 15.0)
	for i in 7:
		var z := -48.0 + i * 15.0
		_box(g, Vector3(52.0, 7.2, 12.0), brick, Vector3(0.0, 3.6, z))
		var vault := CylinderMesh.new()
		vault.top_radius = 6.0
		vault.bottom_radius = 6.0
		vault.height = 52.0
		vault.radial_segments = 14
		vault.rings = 1
		_part(g, vault, brick_red, Vector3(0.0, 7.4, z), Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.22))
		_box(g, Vector3(3.0, 4.0, 3.0), turquoise, Vector3(-18.0 + (i % 3) * 18.0, 11.0, z))
	# Entrance arcade.
	_box(g, Vector3(20.0, 14.0, 4.0), brick_red, Vector3(0.0, 7.0, -57.0))
	_box(g, Vector3(9.0, 10.0, 1.0), dark, Vector3(0.0, 5.0, -54.7))

func _build_maqbarat(pos: Vector2) -> void:
	var g := _group(pos, "Maqbaratoshoara", "Maqbaratoshoara", 21.0)
	_box(g, Vector3(42.0, 2.0, 18.0), rock, Vector3(0.0, 1.0, 0.0))
	for i in 5:
		var x := -16.0 + i * 8.0
		_box(g, Vector3(4.6, 11.0, 4.6), brick, Vector3(x, 7.5, 0.0))
		_cone(g, 3.0, 5.0, turquoise, Vector3(x, 16.0, 0.0), 4)
		_box(g, Vector3(6.0, 0.8, 6.0), brick_red, Vector3(x, 13.4, 0.0))
	_box(g, Vector3(44.0, 4.0, 2.0), plaster, Vector3(0.0, 4.0, -8.0))

func _build_qari_bridge(pos: Vector2) -> void:
	var g := _group(pos, "Qari Bridge", "QariBridge", 13.0)
	_box(g, Vector3(74.0, 1.2, 9.0), brick, Vector3(0.0, 6.4, 0.0))
	_box(g, Vector3(74.0, 1.6, 0.6), brick_red, Vector3(0.0, 7.8, 4.3))
	_box(g, Vector3(74.0, 1.6, 0.6), brick_red, Vector3(0.0, 7.8, -4.3))
	for i in 5:
		var x := -29.0 + i * 14.5
		_box(g, Vector3(3.2, 6.0, 10.5), brick, Vector3(x, 3.0, 0.0))
		_cyl(g, 4.2, 4.2, 10.0, brick_red, Vector3(x + 7.25, 5.0, 0.0), Vector3(90.0, 0.0, 0.0), 12)
	# River strip running under the bridge.
	_box(g, Vector3(150.0, 0.08, 26.0), water, Vector3(0.0, 0.04, 0.0))

func _build_museum(pos: Vector2) -> void:
	var g := _group(pos, "Azerbaijan Museum", "AzerbaijanMuseum", 17.0)
	_box(g, Vector3(32.0, 11.0, 18.0), brick_red, Vector3(0.0, 5.5, 0.0))
	_box(g, Vector3(34.0, 0.8, 20.0), stone, Vector3(0.0, 11.4, 0.0))
	for i in 6:
		_cyl(g, 0.55, 0.65, 9.0, stone, Vector3(-12.5 + i * 5.0, 4.5, 10.2))
	_box(g, Vector3(32.0, 1.5, 3.6), stone, Vector3(0.0, 9.6, 10.2))
	_box(g, Vector3(8.0, 5.0, 0.8), dark, Vector3(0.0, 2.5, 9.2))

func _build_constitution(pos: Vector2) -> void:
	var g := _group(pos, "Constitution House", "ConstitutionHouse", 14.0)
	_box(g, Vector3(20.0, 8.0, 13.0), plaster, Vector3(0.0, 4.0, 0.0))
	_box(g, Vector3(21.0, 0.8, 14.0), brick_red, Vector3(0.0, 8.4, 0.0))
	for i in 4:
		_cyl(g, 0.3, 0.36, 6.5, stone, Vector3(-7.5 + i * 5.0, 3.3, 7.4))
	_box(g, Vector3(20.0, 0.8, 2.6), stone, Vector3(0.0, 6.9, 7.0))
	_box(g, Vector3(5.0, 3.6, 0.6), dark, Vector3(0.0, 1.8, 6.6))
	# Corner towers.
	_cyl(g, 1.2, 1.4, 9.0, brick, Vector3(-10.0, 4.5, 6.5))
	_cyl(g, 1.2, 1.4, 9.0, brick, Vector3(10.0, 4.5, 6.5))

func _build_jameh(pos: Vector2) -> void:
	var g := _group(pos, "Jameh Mosque", "JamehMosque", 26.0)
	_box(g, Vector3(30.0, 12.0, 26.0), brick, Vector3(0.0, 6.0, 0.0))
	_sphere(g, 7.5, 13.0, turquoise, Vector3(0.0, 13.0, 0.0), Vector3(1.0, 0.9, 1.0))
	_cone(g, 0.9, 2.6, gold, Vector3(0.0, 20.5, 0.0))
	for sx in [-12.0, 12.0]:
		_cyl(g, 0.9, 1.3, 28.0, brick_red, Vector3(sx, 14.0, 12.5))
		_cone(g, 1.3, 4.5, turquoise, Vector3(sx, 30.0, 12.5))
	_box(g, Vector3(11.0, 15.0, 4.0), brick_red, Vector3(0.0, 7.5, 13.5))
	_box(g, Vector3(6.5, 9.0, 0.8), dark, Vector3(0.0, 4.5, 15.6))

func _build_elgoli(pos: Vector2) -> void:
	var g := _group(pos, "El Goli", "ElGoli", 18.0)
	# Octagonal-ish lake: use a cylinder.
	_cyl(g, 110.0, 110.0, 0.6, water, Vector3(0.0, 0.3, 0.0), Vector3.ZERO, 8)
	# Lake rim / walkway.
	_cyl(g, 112.0, 112.0, 0.4, stone, Vector3(0.0, 0.5, 0.0), Vector3.ZERO, 8)
	# Causeway from south.
	_box(g, Vector3(6.0, 0.5, 90.0), stone, Vector3(0.0, 0.45, 55.0))
	# Pavilion in center.
	_box(g, Vector3(14.0, 6.0, 14.0), plaster, Vector3(0.0, 3.0, 0.0))
	_box(g, Vector3(16.0, 0.8, 16.0), brick_red, Vector3(0.0, 6.4, 0.0))
	_sphere(g, 5.0, 9.0, turquoise, Vector3(0.0, 8.0, 0.0), Vector3(1.0, 0.85, 1.0))
	_cone(g, 1.0, 3.5, gold, Vector3(0.0, 13.5, 0.0))
	# Corner turrets.
	for sx in [-6.0, 6.0]:
		for sz in [-6.0, 6.0]:
			_cyl(g, 1.2, 1.4, 7.0, brick, Vector3(sx, 3.5, sz))
			_cone(g, 1.3, 3.0, turquoise, Vector3(sx, 8.5, sz))
