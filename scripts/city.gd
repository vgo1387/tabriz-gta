extends Node3D

# STATIC CITY MODEL ONLY.
# Builds and manages everything that does not move: buildings, roads, sidewalks,
# crosswalks, squares, landmarks, street lamps, shop signs, terrain.
# Loaded/unloaded in chunks. Dynamic actors (traffic cars, police car, player
# car, pedestrians) are NOT created here; they live in traffic.gd,
# pedestrians.gd and vehicle.gd and move on top of this static model.

const LON0 = 46.29628
const LAT0 = 38.07412
const M_PER_DEG_LON = 87836.0
const M_PER_DEG_LAT = 110205.0
const CHUNK_SIZE = 500.0

var _meta = null
var _meta_loaded = false
var _meta_places = []
var _meta_dests = []
var _meta_squares = []
var _meta_chunks = []
var _city = null
var _city_loaded = false
var _terrain = null
var _terrain_loaded = false
var _terrain_lat0 = 0.0
var _terrain_lon0 = 0.0
var _terrain_step = 0.02
var _terrain_w = 0
var _terrain_h = 0
var _terrain_heights = []
var _base_elev = 1513.8733183804932

# Compatibility with props/traffic/pedestrians/landmarks.
var major_routes: Array = []
var all_routes: Array = []
var landmark_anchors: Dictionary = {}

var _chunks = {}          # key -> {roads:[], buildings:[], dests:[]}
var _loaded_chunks = {}   # key -> Node3D container
var _chunk_keys_sorted = []

var _ground = null
var _buildings_root = null
var _roads_root = null

# Real building models loaded at runtime from GLBs (Mint + Vinish).
var _real_scenes: Dictionary = {}
var _real_model_paths: Array = []
var _module_scenes: Dictionary = {}
var _module_names: Array = ["mod_ground_shop", "mod_res_window", "mod_res_balcony", "mod_res_detail", "mod_roof"]
var _real_tower_paths: Array = []
var _real_shop_paths: Array = []
const USE_REAL_BUILDINGS := true

func _ready():
    _load_meta()
    _load_city()
    _load_terrain()
    if _meta_loaded and _meta.has("base"):
        _base_elev = float(_meta["base"])
    _build_ground()
    _init_real_models()
    _index_chunks()
    _build_city()
    _build_meta_labels()

func _load_meta():
    var f = FileAccess.open("res://data/tabriz_meta.json", FileAccess.READ)
    if f == null:
        print("No tabriz_meta.json; meta features disabled.")
        return
    var txt = f.get_as_text()
    f.close()
    var j = JSON.new()
    if j.parse(txt) != OK:
        print("Meta parse error")
        return
    _meta = j.data
    _meta_loaded = true
    _meta_places = _meta.get("places", [])
    _meta_dests = _meta.get("destinations", [])
    _meta_squares = _meta.get("squares", [])
    _meta_chunks = _meta.get("chunks", [])
    print("Meta loaded: %d places, %d destinations, %d squares, %d chunks" % [_meta_places.size(), _meta_dests.size(), _meta_squares.size(), _meta_chunks.size()])

func _load_city():
    var f = FileAccess.open("res://data/tabriz_city.json", FileAccess.READ)
    if f == null:
        print("No tabriz_city.json; using OSM center only.")
        return
    var txt = f.get_as_text()
    f.close()
    var j = JSON.new()
    if j.parse(txt) != OK:
        print("City parse error")
        return
    _city = j.data
    _city_loaded = true
    if _city.has("origin"):
        # keep origin consistent
        pass
    print("City loaded: %d buildings, %d roads" % [_city["buildings"].size(), _city["roads"].size()])

func _load_terrain():
    var f = FileAccess.open("res://data/terrain_grid_fine.json", FileAccess.READ)
    if f == null:
        f = FileAccess.open("res://data/terrain_grid.json", FileAccess.READ)
    if f == null:
        print("No terrain grid; flat ground.")
        return
    var txt = f.get_as_text()
    f.close()
    var j = JSON.new()
    if j.parse(txt) != OK:
        print("Terrain parse error")
        return
    _terrain = j.data
    _terrain_loaded = true
    _terrain_lat0 = float(_terrain["lat0"])
    _terrain_lon0 = float(_terrain["lon0"])
    _terrain_step = float(_terrain["step"])
    _terrain_w = int(_terrain["w"])
    _terrain_h = int(_terrain["h"])
    _terrain_heights = _terrain["heights"]
    print("Terrain loaded: %dx%d step %.4f" % [_terrain_w, _terrain_h, _terrain_step])

func _local(lat, lon):
    var x = (lon - LON0) * M_PER_DEG_LON
    var z = (LAT0 - lat) * M_PER_DEG_LAT
    return Vector2(x, z)

func height_at(x, z):
    if not _terrain_loaded:
        return _base_elev
    # local -> lat/lon
    var lon = LON0 + x / M_PER_DEG_LON
    var lat = LAT0 - z / M_PER_DEG_LAT
    var c = (lon - _terrain_lon0) / _terrain_step
    var r = (lat - _terrain_lat0) / _terrain_step
    # clamp
    if r < 0: r = 0
    if c < 0: c = 0
    if r > _terrain_h - 2: r = _terrain_h - 2
    if c > _terrain_w - 2: c = _terrain_w - 2
    var r0 = int(floor(r))
    var c0 = int(floor(c))
    var r1 = r0 + 1
    var c1 = c0 + 1
    var fr = r - r0
    var fc = c - c0
    var h00 = float(_terrain_heights[r0 * _terrain_w + c0])
    var h10 = float(_terrain_heights[r0 * _terrain_w + c1])
    var h01 = float(_terrain_heights[r1 * _terrain_w + c0])
    var h11 = float(_terrain_heights[r1 * _terrain_w + c1])
    var val = (1.0 - fr) * (1.0 - fc) * h00 + (1.0 - fr) * fc * h10 + fr * (1.0 - fc) * h01 + fr * fc * h11
    return val

func _chunk_key(cx, cz):
    return "%d,%d" % [cx, cz]

func _chunk_coord(x, z):
    return Vector2i(int(floor(x / CHUNK_SIZE)), int(floor(z / CHUNK_SIZE)))

func _index_chunks():
    _chunks.clear()
    # meta destinations
    if _meta_loaded:
        for ds in _meta_dests:
            var x = float(ds.get("x", 0))
            var z = float(ds.get("z", 0))
            var ck = _chunk_coord(x, z)
            var k = _chunk_key(ck.x, ck.y)
            if not _chunks.has(k):
                _chunks[k] = {"roads": [], "buildings": [], "dests": []}
            _chunks[k]["dests"].append(ds)
    # city buildings
    if _city_loaded:
        for b in _city["buildings"]:
            var c = b.get("c", [])
            if c.size() < 1: continue
            # centroid
            var xs = 0.0; var zs = 0.0; var n = 0
            for pt in c:
                var p = _local(float(pt[0]), float(pt[1]))
                xs += p.x; zs += p.y; n += 1
            var cx = xs / n; var cz = zs / n
            var ck = _chunk_coord(cx, cz)
            var k = _chunk_key(ck.x, ck.y)
            if not _chunks.has(k):
                _chunks[k] = {"roads": [], "buildings": [], "dests": []}
            _chunks[k]["buildings"].append(b)
        # city roads
        for r in _city["roads"]:
            var c = r.get("c", [])
            if c.size() < 2: continue
            # assign to chunk by midpoint
            var mid = c[int(c.size() / 2)]
            var p = _local(float(mid[0]), float(mid[1]))
            var ck = _chunk_coord(p.x, p.y)
            var k = _chunk_key(ck.x, ck.y)
            if not _chunks.has(k):
                _chunks[k] = {"roads": [], "buildings": [], "dests": []}
            _chunks[k]["roads"].append(r)
    # meta chunks list (ensure empty chunks exist for outline)
    if _meta_loaded:
        for ch in _meta_chunks:
            var k = _chunk_key(int(ch[0]), int(ch[1]))
            if not _chunks.has(k):
                _chunks[k] = {"roads": [], "buildings": [], "dests": []}
    var keys = _chunks.keys()
    _chunk_keys_sorted = keys
    print("Indexed %d chunks" % _chunks.size())

func _build_ground():
    _ground = MeshInstance3D.new()
    _ground.name = "Ground"
    var mi = _ground
    var im = ImmediateMesh.new()
    mi.mesh = im
    # build as ArrayMesh instead
    var arr_mesh = ArrayMesh.new()
    var verts = PackedVector3Array()
    var norms = PackedVector3Array()
    var uvs = PackedVector2Array()
    var indices = PackedInt32Array()
    var N = 100
    var M = 70
    var xs = []
    var zs = []
    for i in range(N + 1):
        xs.append(lerpf(-8515.0, 14116.0, float(i) / N))
    for j in range(M + 1):
        zs.append(lerpf(-6541.0, 7536.0, float(j) / M))
    # vertices
    var idx = 0
    var grid_idx = []
    for j in range(M + 1):
        var row = []
        for i in range(N + 1):
            var x = xs[i]
            var z = zs[j]
            var y = height_at(x, z) - _base_elev
            verts.append(Vector3(x, y, z))
            norms.append(Vector3(0, 1, 0))
            uvs.append(Vector2(float(i) / N, float(j) / M))
            row.append(idx)
            idx += 1
        grid_idx.append(row)
    # indices
    for j in range(M):
        for i in range(N):
            var a = grid_idx[j][i]
            var b = grid_idx[j][i + 1]
            var c = grid_idx[j + 1][i]
            var d = grid_idx[j + 1][i + 1]
            indices.append(a); indices.append(c); indices.append(b)
            indices.append(b); indices.append(c); indices.append(d)
    var arrays = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_NORMAL] = norms
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_INDEX] = indices
    arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mi.mesh = arr_mesh
    # material
    var mat = StandardMaterial3D.new()
    var gtex = get_hd_texture("Grass004", "Color")
    if gtex != null:
        mat.albedo_texture = gtex
        mat.albedo_color = Color(0.9, 0.95, 0.85)
        var gn = get_hd_texture("Grass004", "NormalGL")
        if gn != null:
            mat.normal_enabled = true
            mat.normal_texture = gn
        var gr = get_hd_texture("Grass004", "Roughness")
        if gr != null:
            mat.roughness_texture = gr
    else:
        mat.albedo_color = Color(0.35, 0.55, 0.3)
    mat.roughness = 0.9
    mat.uv1_scale = Vector3(0.02, 0.02, 0.02)
    mi.material_override = mat
    add_child(mi)
    _ground = mi
    # collision not strictly needed

func _init_real_models():
    if not USE_REAL_BUILDINGS:
        return
    var base := "res://assets/buildings/real"
    # Vinish (metres, textured)
    var vinish := ["balcony-apartment-building.glb","brick-apartment-building.glb","colorful-panel-apartments.glb","concrete-tower-block.glb","corner-apartments-with-shops.glb","courtyard-apartments.glb","gallery-access-apartments.glb","garden-apartments.glb","modern-apartment-building.glb","slab-block-on-pillars.glb","stepped-terrace-apartments.glb","walk-up-apartments.glb"]
    for n in vinish:
        var nn: String = n
        var p: String = base + "/vinish/" + nn
        if FileAccess.file_exists(p):
            _real_model_paths.append(p)
    # Mint (unit scale, textured) - need scale up
    var mint := ["abandoned-apartment-building.glb","apartment-building-cutaway.glb","apartment-tower-block.glb","art-deco-apartment-building.glb","brick-apartment-building.glb","egyptian-apartment-building.glb","garden-apartment-complex.glb","hong-kong-apartment-tower.glb","indian-apartment-building.glb","italian-apartment-building.glb","japanese-apartment-building.glb","korean-villa-apartment-building.glb","modern-apartment-building.glb","parisian-apartment-building.glb","residential-building.glb","small-apartment-building.glb","soviet-panel-apartment-block.glb","stucco-apartment-building.glb","turkish-apartment-building.glb"]
    for n in mint:
        var nn2: String = n
        var p: String = base + "/mint/" + nn2
        if FileAccess.file_exists(p):
            _real_model_paths.append(p)
    # towers
    for p in _real_model_paths:
        var pp: String = p
        var low: String = pp.to_lower()
        if "tower" in low or "slab-block" in low or "concrete-tower" in low:
            _real_tower_paths.append(pp)
    # shops
    for p in _real_model_paths:
        var pp2: String = p
        if "corner-apartments-with-shops" in pp2:
            _real_shop_paths.append(pp2)
    if _real_shop_paths.is_empty() and not _real_model_paths.is_empty():
        _real_shop_paths = [_real_model_paths[0]]
    if _real_tower_paths.is_empty():
        _real_tower_paths = _real_model_paths.duplicate()
    print("Real building models available: %d (towers %d)" % [_real_model_paths.size(), _real_tower_paths.size()])

func _load_real_scene(path: String) -> PackedScene:
    if _real_scenes.has(path):
        return _real_scenes[path]
    if not FileAccess.file_exists(path):
        return null
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file(path, state) != OK:
        push_warning("Real building GLB failed to load: " + path)
        return null
    var scene := doc.generate_scene(state)
    if scene == null:
        return null
    var packed := PackedScene.new()
    if packed.pack(scene) != OK:
        scene.free()
        return null
    _real_scenes[path] = packed
    return packed

func _model_aabb(root: Node3D) -> AABB:
    var aabb := AABB()
    var first := true
    # traverse
    var stack: Array = [root]
    while stack.size() > 0:
        var n = stack.pop_back()
        if n is MeshInstance3D:
            var mi := n as MeshInstance3D
            if mi.mesh != null:
                var la := mi.mesh.get_aabb()
                # transform to root space
                var t := mi.transform
                var pts := [la.position, la.position + Vector3(la.size.x,0,0), la.position + Vector3(0,la.size.y,0), la.position + Vector3(0,0,la.size.z), la.position + la.size]
                # simpler: use aabb merge via transformed min/max
                var mn := la.position
                var mx := la.position + la.size
                # transform 8 corners
                var corners := [
                    Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z),
                    Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z),
                    Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z),
                    Vector3(mn.x, mx.y, mx.z), Vector3(mx.x, mx.y, mx.z),
                ]
                for cc in corners:
                    var wc: Vector3 = t * cc
                    if first:
                        aabb.position = wc
                        aabb.size = Vector3.ZERO
                        first = false
                    else:
                        var cur_min := aabb.position
                        var cur_max := aabb.position + aabb.size
                        cur_min.x = min(cur_min.x, wc.x); cur_min.y = min(cur_min.y, wc.y); cur_min.z = min(cur_min.z, wc.z)
                        cur_max.x = max(cur_max.x, wc.x); cur_max.y = max(cur_max.y, wc.y); cur_max.z = max(cur_max.z, wc.z)
                        aabb.position = cur_min
                        aabb.size = cur_max - cur_min
        for ch in n.get_children():
            stack.append(ch)
    if first:
        aabb = AABB(Vector3.ZERO, Vector3(1,1,1))
    return aabb

func _build_city():
    _buildings_root = Node3D.new()
    _buildings_root.name = "Buildings"
    add_child(_buildings_root)
    _roads_root = Node3D.new()
    _roads_root.name = "Roads"
    add_child(_roads_root)
    update_chunks(Vector2.ZERO, 250.0)
    _populate_routes()
    _populate_landmark_anchors()
    # landmarks from OSM center file (still available)
    _build_landmarks()
    print("City chunk system ready")

func update_chunks(center, radius):
    var cx0 = int(floor((center.x - radius) / CHUNK_SIZE))
    var cx1 = int(floor((center.x + radius) / CHUNK_SIZE))
    var cz0 = int(floor((center.y - radius) / CHUNK_SIZE))
    var cz1 = int(floor((center.y + radius) / CHUNK_SIZE))
    var wanted = {}
    for cx in range(cx0, cx1 + 1):
        for cz in range(cz0, cz1 + 1):
            var k = _chunk_key(cx, cz)
            if _chunks.has(k):
                wanted[k] = true
    # unload
    var to_unload = []
    for k in _loaded_chunks.keys():
        if not wanted.has(k):
            to_unload.append(k)
    for k in to_unload:
        unload_chunk(k)
    # load
    for k in wanted.keys():
        if not _loaded_chunks.has(k):
            load_chunk(k)

func load_chunk(key):
    if _loaded_chunks.has(key): return
    var data = _chunks.get(key, null)
    if data == null: return
    var container = Node3D.new()
    container.name = "Chunk_" + key
    add_child(container)
    # roads
    for r in data["roads"]:
        var node = _build_road(r)
        if node != null:
            container.add_child(node)
        var tname = str(r.get("t", ""))
        if tname in ["primary", "secondary", "tertiary", "trunk", "motorway"]:
            _add_street_lamps(container, r)
            _add_crosswalks(container, r)
        if tname in ["primary", "secondary", "trunk", "motorway"]:
            _add_sidewalks(container, r)
    # buildings
    for b in data["buildings"]:
        var node = _build_building(b)
        if node != null:
            container.add_child(node)
    # dest labels
    for ds in data["dests"]:
        _add_dest_label(container, ds)
    _loaded_chunks[key] = container

func unload_chunk(key):
    if not _loaded_chunks.has(key): return
    var node = _loaded_chunks[key]
    if node != null and is_instance_valid(node):
        node.queue_free()
    _loaded_chunks.erase(key)

func _road_width(r):
    if r.get("w") != null:
        return float(r["w"])
    var lanes = r.get("lanes")
    if lanes != null:
        var l = 0
        # lanes may be string like "2"
        var s = str(lanes)
        if s.is_valid_int():
            l = int(s)
        if l > 0:
            return float(l) * 3.5
    var t = str(r.get("t", ""))
    match t:
        "motorway", "trunk": return 10.0
        "primary": return 8.0
        "secondary": return 7.0
        "tertiary": return 6.0
        "residential", "living_street": return 5.0
        "service": return 4.0
        "footway", "path", "steps": return 1.5
        _: return 4.0

func _build_road(r):
    var c = r.get("c", [])
    if c.size() < 2: return null
    # convert to local points
    var pts = []
    for pt in c:
        var p = _local(float(pt[0]), float(pt[1]))
        pts.append(p)
    var w = _road_width(r)
    var is_one = str(r.get("one")) == "yes"
    # build a strip mesh
    var im = ImmediateMesh.new()
    var mesh_inst = MeshInstance3D.new()
    mesh_inst.mesh = im
    im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    var half = w * 0.5
    # compute per-segment perpendicular
    var left_pts = []
    var right_pts = []
    for i in range(pts.size()):
        var prev = pts[max(0, i - 1)]
        var next = pts[min(pts.size() - 1, i + 1)]
        var dir = (next - prev).normalized()
        var perp = Vector2(-dir.y, dir.x)
        left_pts.append(pts[i] + perp * half)
        right_pts.append(pts[i] - perp * half)
    # triangles
    for i in range(pts.size() - 1):
        var a = Vector3(left_pts[i].x, height_at(left_pts[i].x, left_pts[i].y) - _base_elev + 0.05, left_pts[i].y)
        var b = Vector3(right_pts[i].x, height_at(right_pts[i].x, right_pts[i].y) - _base_elev + 0.05, right_pts[i].y)
        var c1 = Vector3(left_pts[i + 1].x, height_at(left_pts[i + 1].x, left_pts[i + 1].y) - _base_elev + 0.05, left_pts[i + 1].y)
        var d = Vector3(right_pts[i + 1].x, height_at(right_pts[i + 1].x, right_pts[i + 1].y) - _base_elev + 0.05, right_pts[i + 1].y)
        im.surface_add_vertex(a)
        im.surface_add_vertex(b)
        im.surface_add_vertex(c1)
        im.surface_add_vertex(b)
        im.surface_add_vertex(d)
        im.surface_add_vertex(c1)
    im.surface_end()
    var mat = StandardMaterial3D.new()
    var t = str(r.get("t", ""))
    if t in ["primary", "trunk", "motorway"]:
        mat.albedo_color = Color(0.3, 0.3, 0.32)
    elif t in ["secondary", "tertiary"]:
        mat.albedo_color = Color(0.38, 0.38, 0.4)
    else:
        mat.albedo_color = Color(0.48, 0.48, 0.5)
    var atex = get_hd_texture("Asphalt026C", "Color")
    if atex != null:
        mat.albedo_texture = atex
        mat.uv1_triplanar = true
        mat.uv1_scale = Vector3(0.15, 0.15, 0.15)
        var an = get_hd_texture("Asphalt026C", "NormalGL")
        if an != null:
            mat.normal_enabled = true
            mat.normal_texture = an
        var ar = get_hd_texture("Asphalt026C", "Roughness")
        if ar != null:
            mat.roughness_texture = ar
    mat.roughness = 0.85
    mesh_inst.material_override = mat
    # name label for named roads? skip for performance
    return mesh_inst

func _load_module_scene(name: String) -> PackedScene:
    if _module_scenes.has(name):
        return _module_scenes[name]
    var p := "res://assets/modules/" + name + ".glb"
    if not FileAccess.file_exists(p):
        return null
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    if doc.append_from_file(p, state) != OK:
        return null
    var scene := doc.generate_scene(state)
    if scene == null:
        return null
    var packed := PackedScene.new()
    if packed.pack(scene) != OK:
        scene.free()
        return null
    _module_scenes[name] = packed
    return packed

func _build_modular_building(b, pts2, h, base_y, cx, cz) -> Node3D:
    # Stack our single-floor modules to roughly match height h.
    var floors := int(h / 3.2)
    if floors < 2:
        floors = 2
    if floors > 8:
        floors = 8
    var root := Node3D.new()
    root.name = "ModularBldg"
    # ground floor shop
    var shop_ps := _load_module_scene("mod_ground_shop")
    if shop_ps != null:
        var inst := shop_ps.instantiate() as Node3D
        if inst != null:
            inst.position = Vector3(0.0, 0.0, 0.0)
            root.add_child(inst)
    # middle floors
    var res_options := ["mod_res_window", "mod_res_balcony", "mod_res_detail"]
    for f in range(1, floors - 1):
        var choice: String = res_options[abs(hash(b.get("id", 0) + f)) % res_options.size()]
        var ps := _load_module_scene(choice)
        if ps != null:
            var inst := ps.instantiate() as Node3D
            if inst != null:
                inst.position = Vector3(0.0, f * 3.2, 0.0)
                root.add_child(inst)
    # roof
    var roof_ps := _load_module_scene("mod_roof")
    if roof_ps != null:
        var inst := roof_ps.instantiate() as Node3D
        if inst != null:
            inst.position = Vector3(0.0, (floors - 1) * 3.2, 0.0)
            root.add_child(inst)
    # scale to fit? modules are 4x4; if footprint bigger, scale xz
    # compute footprint bbox
    var minx := 1e9; var maxx := -1e9; var minz := 1e9; var maxz := -1e9
    for p in pts2:
        minx = min(minx, p.x); maxx = max(maxx, p.x)
        minz = min(minz, p.y); maxz = max(maxz, p.y)
    var fw := maxx - minx
    var fd := maxz - minz
    var sx := 1.0
    var sz := 1.0
    if fw > 4.0:
        sx = fw / 4.0
    if fd > 4.0:
        sz = fd / 4.0
    if sx < 0.6: sx = 0.6
    if sz < 0.6: sz = 0.6
    if sx > 3.0: sx = 3.0
    if sz > 3.0: sz = 3.0
    root.scale = Vector3(sx, 1.0, sz)
    # position at centroid, bottom on ground
    root.position = Vector3(cx, base_y, cz)
    # orient to longest edge
    var best_i := 0
    var best_len := 0.0
    var nn: int = pts2.size()
    for i in range(nn):
        var a = pts2[i]
        var bb = pts2[(i + 1) % nn]
        var l = (bb - a).length()
        if l > best_len:
            best_len = l
            best_i = i
    if best_len > 0.5:
        var a = pts2[best_i]
        var bb = pts2[(best_i + 1) % nn]
        var edge = bb - a
        var yaw = atan2(edge.x, edge.y)
        root.rotation.y = yaw
    var tstr := str(b.get("t", ""))
    var nm = b.get("n")
    if nm != null and str(nm) != "":
        _add_name_label(root, str(nm), Vector3(0, h + 1.0, 0), tstr)
    root.name = "ModularBldg_" + str(b.get("id", 0))
    return root

func _apply_tint(root: Node3D, tint: Color) -> void:
    var stack: Array = [root]
    while stack.size() > 0:
        var n = stack.pop_back()
        if n is MeshInstance3D:
            var mi := n as MeshInstance3D
            if mi.mesh != null:
                # duplicate material if StandardMaterial3D
                var mat = mi.material_override
                if mat is StandardMaterial3D:
                    var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
                    sm.albedo_color = Color(sm.albedo_color.r * tint.r, sm.albedo_color.g * tint.g, sm.albedo_color.b * tint.b, sm.albedo_color.a)
                    mi.material_override = sm
                else:
                    # per-surface materials
                    for i in range(mi.mesh.get_surface_count()):
                        var m = mi.mesh.surface_get_material(i)
                        if m is StandardMaterial3D:
                            var sm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
                            sm.albedo_color = Color(sm.albedo_color.r * tint.r, sm.albedo_color.g * tint.g, sm.albedo_color.b * tint.b, sm.albedo_color.a)
                            mi.mesh.surface_set_material(i, sm)
        for ch in n.get_children():
            stack.append(ch)

func _build_building(b):
    var c = b.get("c", [])
    if c.size() < 3: return null
    var pts2 = []
    for pt in c:
        var p = _local(float(pt[0]), float(pt[1]))
        pts2.append(p)
    # height
    var h = 0.0
    if b.get("h") != null:
        var hs = str(b["h"]).replace("m", "").strip_edges()
        if hs.is_valid_float():
            h = float(hs)
    if h <= 0 and b.get("lv") != null:
        var lv = b["lv"]
        var li = 0
        var s = str(lv)
        if s.is_valid_float():
            li = int(float(s))
        if li > 0:
            h = float(li) * 3.0
    if h <= 0:
        h = 6.0
    # base height from centroid
    var cx = 0.0; var cz = 0.0
    for p in pts2:
        cx += p.x; cz += p.y
    cx /= pts2.size(); cz /= pts2.size()
    var base_y = height_at(cx, cz) - _base_elev
    # MODULAR BUILDING (our own modules stacked) for some mid-height buildings
    var use_modular: bool = (h >= 6.0 and h <= 18.0 and (abs(hash(b.get("id", 0) + int(cx * 5.0) + int(cz * 5.0))) % 3 == 0))
    if use_modular:
        return _build_modular_building(b, pts2, h, base_y, cx, cz)
    # REAL BUILDING MODEL PATH
    if USE_REAL_BUILDINGS and _real_model_paths.size() > 0:
        var tstr = str(b.get("t", ""))
        var pool := _real_model_paths
        if h > 40.0 and _real_tower_paths.size() > 0:
            pool = _real_tower_paths
        elif tstr in ["commercial", "retail", "shop"] and _real_shop_paths.size() > 0:
            pool = _real_shop_paths
        var bid = b.get("id", 0)
        # incorporate position so neighbours get different models
        var spatial_hash = abs(hash(bid + int(cx * 10.0) + int(cz * 10.0)))
        var idx = spatial_hash % pool.size()
        var mpath = pool[idx]
        var packed = _load_real_scene(mpath)
        if packed != null:
            var inst = packed.instantiate() as Node3D
            if inst != null:
                # compute model aabb
                var aabb = _model_aabb(inst)
                var model_h = aabb.size.y
                if model_h < 0.1:
                    model_h = 1.0
                var sc = h / model_h
                if sc < 0.5:
                    sc = 0.5
                if sc > 20.0:
                    sc = 20.0
                # random scale variation 0.85 - 1.30
                var scale_var := 0.85 + float(abs(hash(bid * 7 + int(cx) + int(cz))) % 46) / 100.0
                sc *= scale_var
                inst.scale = Vector3(sc, sc, sc)
                # tint variation (Tabriz-like facade colours)
                var tint_options := [Color(1.0, 0.85, 0.75), Color(1.05, 1.0, 0.9), Color(0.9, 0.9, 0.92), Color(1.05, 1.05, 1.0)]
                var tint: Color = tint_options[abs(hash(bid * 13 + int(cx * 3.0) + int(cz * 3.0))) % tint_options.size()]
                _apply_tint(inst, tint)
                # bottom to ground
                var min_y = aabb.position.y * sc
                inst.position = Vector3(cx, base_y - min_y, cz)
                # orient to longest edge
                var best_i := 0
                var best_len := 0.0
                var nn: int = pts2.size()
                for i in range(nn):
                    var a = pts2[i]
                    var bb = pts2[(i + 1) % nn]
                    var l = (bb - a).length()
                    if l > best_len:
                        best_len = l
                        best_i = i
                if best_len > 0.5:
                    var a = pts2[best_i]
                    var bb = pts2[(best_i + 1) % nn]
                    var edge = bb - a
                    var yaw = atan2(edge.x, edge.y)
                    inst.rotation.y = yaw
                # name label
                var nm = b.get("n")
                if nm != null and str(nm) != "":
                    _add_name_label(inst, str(nm), Vector3(0, h + 1.0, 0), tstr)
                inst.name = "RealBldg_" + str(bid)
                return inst
    # build mesh
    var arr_mesh = ArrayMesh.new()
    var verts = PackedVector3Array()
    var norms = PackedVector3Array()
    var indices = PackedInt32Array()
    var n = pts2.size()
    # bottom ring index 0..n-1, top ring n..2n-1
    for i in range(n):
        var p = pts2[i]
        var yb = height_at(p.x, p.y) - _base_elev
        verts.append(Vector3(p.x, yb, p.y))
    for i in range(n):
        var p = pts2[i]
        var yt = base_y + h
        verts.append(Vector3(p.x, yt, p.y))
    # bottom fan
    for i in range(1, n - 1):
        indices.append(0); indices.append(i + 1); indices.append(i)
    # top fan (reversed)
    for i in range(1, n - 1):
        indices.append(n); indices.append(n + i); indices.append(n + i + 1)
    # sides
    for i in range(n):
        var j = (i + 1) % n
        var bi = i
        var bj = j
        var ti = n + i
        var tj = n + j
        indices.append(bi); indices.append(bj); indices.append(ti)
        indices.append(bj); indices.append(tj); indices.append(ti)
    var arrays = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = verts
    arrays[Mesh.ARRAY_INDEX] = indices
    arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var mesh_inst = MeshInstance3D.new()
    mesh_inst.mesh = arr_mesh
    var mat = StandardMaterial3D.new()
    var tstr = str(b.get("t", ""))
    if tstr in ["mosque", "place_of_worship"]:
        mat.albedo_color = Color(0.85, 0.8, 0.6)
    elif tstr in ["commercial", "retail"]:
        mat.albedo_color = Color(0.75, 0.7, 0.6)
    else:
        mat.albedo_color = Color(0.7, 0.68, 0.62)
    mat.roughness = 0.85
    mesh_inst.material_override = mat
    # name label
    var nm = b.get("n")
    if nm != null and str(nm) != "":
        _add_name_label(mesh_inst, str(nm), Vector3(cx, base_y + h + 1.0, cz), tstr)
    # details: windows, shop fronts, balconies
    _add_building_windows(mesh_inst, pts2, h, base_y)
    if tstr in ["commercial", "retail", "shop"] or (nm != null and str(nm) != ""):
        _add_shop_front(mesh_inst, pts2, base_y)
    return mesh_inst

func _add_name_label(parent, name, pos, typ):
    var lbl = Label3D.new()
    lbl.text = name
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 14
    lbl.position = pos
    lbl.no_depth_test = true
    match typ:
        "bank", "atm":
            lbl.modulate = Color(0.2, 0.4, 1.0)
        "pharmacy":
            lbl.modulate = Color(0.2, 0.8, 0.3)
        "place_of_worship", "mosque":
            lbl.modulate = Color(0.8, 0.6, 0.2)
        "restaurant", "fast_food", "cafe":
            lbl.modulate = Color(1.0, 0.5, 0.1)
        "fuel":
            lbl.modulate = Color(0.9, 0.2, 0.2)
        _:
            lbl.modulate = Color(1.0, 1.0, 1.0)
    parent.add_child(lbl)

func _add_dest_label(parent, ds):
    var x = float(ds.get("x", 0))
    var z = float(ds.get("z", 0))
    var y = height_at(x, z) - _base_elev + 1.0
    var lbl = Label3D.new()
    lbl.text = str(ds.get("n", ""))
    lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    lbl.font_size = 12
    lbl.position = Vector3(x, y, z)
    lbl.no_depth_test = true
    var t = str(ds.get("t", ""))
    match t:
        "bank":
            lbl.modulate = Color(0.2, 0.4, 1.0)
        "pharmacy":
            lbl.modulate = Color(0.2, 0.8, 0.3)
        "place_of_worship":
            lbl.modulate = Color(0.8, 0.6, 0.2)
        "restaurant", "fast_food", "cafe":
            lbl.modulate = Color(1.0, 0.5, 0.1)
        "fuel":
            lbl.modulate = Color(0.9, 0.2, 0.2)
        "school", "university":
            lbl.modulate = Color(0.6, 0.2, 0.8)
        "hospital", "clinic":
            lbl.modulate = Color(0.9, 0.1, 0.1)
        "hotel":
            lbl.modulate = Color(0.1, 0.7, 0.8)
        _:
            lbl.modulate = Color(1.0, 1.0, 0.85)
    parent.add_child(lbl)

func _build_meta_labels():
    if not _meta_loaded: return
    # places as labels on ground
    var places_root = Node3D.new()
    places_root.name = "Places"
    add_child(places_root)
    var cnt = 0
    for pl in _meta_places:
        if cnt >= 60: break
        var x = float(pl.get("x", 0)); var z = float(pl.get("z", 0))
        var y = height_at(x, z) - _base_elev + 2.0
        var lbl = Label3D.new()
        lbl.text = str(pl.get("n", ""))
        lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        lbl.font_size = 18
        lbl.position = Vector3(x, y, z)
        lbl.modulate = Color(1.0, 0.9, 0.3)
        lbl.no_depth_test = true
        places_root.add_child(lbl)
        cnt += 1
    # squares
    var sq_root = Node3D.new()
    sq_root.name = "Squares"
    add_child(sq_root)
    for sq in _meta_squares:
        var x = float(sq.get("x", 0)); var z = float(sq.get("z", 0))
        var y = height_at(x, z) - _base_elev + 2.0
        var lbl = Label3D.new()
        lbl.text = str(sq.get("n", ""))
        lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        lbl.font_size = 16
        lbl.position = Vector3(x, y, z)
        lbl.modulate = Color(1.0, 0.5, 0.8)
        lbl.no_depth_test = true
        sq_root.add_child(lbl)

func _build_landmarks():
    # Try to find landmarks by name in city buildings; add a marker label
    if not _city_loaded: return
    var names = ["میدان ساعت", "عمارت شهرداری", "بازار", "ارگ علیشاه", "مسجد کبود", "ائل گلی", "ائل‌گلی"]
    var root = Node3D.new()
    root.name = "LandmarkLabels"
    add_child(root)
    for b in _city["buildings"]:
        var nm = b.get("n")
        if nm == null: continue
        var s = str(nm)
        var matched = false
        for ln in names:
            if s.find(ln) != -1:
                matched = true
                break
        if not matched: continue
        var c = b.get("c", [])
        if c.size() < 1: continue
        var xs = 0.0; var zs = 0.0
        for pt in c:
            var p = _local(float(pt[0]), float(pt[1]))
            xs += p.x; zs += p.y
        var cx = xs / c.size(); var cz = zs / c.size()
        var y = height_at(cx, cz) - _base_elev + 5.0
        var lbl = Label3D.new()
        lbl.text = s
        lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        lbl.font_size = 22
        lbl.position = Vector3(cx, y, cz)
        lbl.modulate = Color(1.0, 0.2, 0.2)
        lbl.no_depth_test = true
        root.add_child(lbl)
    print("Landmarks labeled")

func _populate_routes():
    major_routes.clear()
    all_routes.clear()
    if not _city_loaded:
        return
    var major_kinds = ["motorway", "motorway_link", "trunk", "trunk_link", "primary", "primary_link", "secondary", "secondary_link", "tertiary", "tertiary_link"]
    for r in _city["roads"]:
        var c = r.get("c", [])
        if c.size() < 2:
            continue
        var ring = PackedVector2Array()
        for pt in c:
            var p = _local(float(pt[0]), float(pt[1]))
            ring.append(p)
        var w = _road_width(r)
        var kind = str(r.get("t", ""))
        var route = {"pts": ring, "hw": w * 0.5, "kind": kind}
        all_routes.append(route)
        if major_kinds.has(kind):
            major_routes.append(route)

func _populate_landmark_anchors():
    landmark_anchors.clear()
    if not _city_loaded:
        return
    var keys = {
        "ارگ": "arg",
        "کبود": "blue_mosque",
        "جامع تبریز": "jameh_mosque",
        "موزه آذربایجان": "museum",
        "مشروطه": "constitution",
    }
    for b in _city["buildings"]:
        var nm = b.get("n")
        if nm == null:
            continue
        var s = str(nm)
        for key in keys.keys():
            var lk = keys[key]
            if landmark_anchors.has(lk):
                continue
            if s.find(key) != -1:
                var c = b.get("c", [])
                if c.size() < 1:
                    continue
                var xs = 0.0
                var zs = 0.0
                for pt in c:
                    var p = _local(float(pt[0]), float(pt[1]))
                    xs += p.x
                    zs += p.y
                landmark_anchors[lk] = Vector2(xs / c.size(), zs / c.size())

func get_hd_texture(set_name: String, map_name: String) -> Texture2D:
    var path = "res://assets/hd/1k/%s/%s_%s.jpg" % [set_name, set_name, map_name]
    if not FileAccess.file_exists(path):
        return null
    var img = Image.new()
    var err = img.load(ProjectSettings.globalize_path(path))
    if err != OK:
        var bytes = FileAccess.get_file_as_bytes(path)
        if bytes.is_empty():
            return null
        err = img.load_jpg_from_buffer(bytes)
        if err != OK:
            return null
    var tex = ImageTexture.create_from_image(img)
    return tex

func set_quality(level: String) -> void:
    pass

func _add_street_lamps(container, r):
    var c = r.get("c", [])
    if c.size() < 2: return
    var pts = []
    for pt in c:
        var p = _local(float(pt[0]), float(pt[1]))
        pts.append(p)
    var accum = 0.0
    var last = pts[0]
    for i in range(1, pts.size()):
        var seg = pts[i] - pts[i-1]
        var seglen = seg.length()
        var dir = seg.normalized()
        var perp = Vector2(-dir.y, dir.x)
        var pos = pts[i-1]
        var remaining = seglen
        var step = 35.0
        var traveled = 0.0
        while traveled < seglen:
            var t = traveled / seglen
            var x = pts[i-1].x + seg.x * t
            var z = pts[i-1].y + seg.y * t
            # lamp on one side
            var lx = x + perp.x * 6.0
            var lz = z + perp.y * 6.0
            var ly = height_at(lx, lz) - _base_elev
            var lamp = MeshInstance3D.new()
            var pole = CylinderMesh.new()
            pole.top_radius = 0.08
            pole.bottom_radius = 0.12
            pole.height = 5.0
            lamp.mesh = pole
            lamp.position = Vector3(lx, ly + 2.5, lz)
            var mat = StandardMaterial3D.new()
            mat.albedo_color = Color(0.3, 0.3, 0.32)
            lamp.material_override = mat
            container.add_child(lamp)
            # lamp head
            var head = MeshInstance3D.new()
            var hm = SphereMesh.new()
            hm.radius = 0.25
            head.mesh = hm
            head.position = Vector3(lx, ly + 5.2, lz)
            var hmat = StandardMaterial3D.new()
            hmat.albedo_color = Color(1.0, 0.95, 0.7)
            hmat.emission_enabled = true
            hmat.emission = Color(1.0, 0.9, 0.6)
            hmat.emission_energy_multiplier = 2.0
            head.material_override = hmat
            container.add_child(head)
            traveled += step
        # end

func _add_sidewalks(container, r):
    var c = r.get("c", [])
    if c.size() < 2: return
    var pts = []
    for pt in c:
        var p = _local(float(pt[0]), float(pt[1]))
        pts.append(p)
    var w = _road_width(r)
    var half = w * 0.5
    var sw = 1.5
    var im = ImmediateMesh.new()
    var mesh_inst = MeshInstance3D.new()
    mesh_inst.mesh = im
    im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for side_sign in [1.0, -1.0]:
        for i in range(pts.size() - 1):
            var a = pts[i]
            var b = pts[i + 1]
            var d = (b - a)
            var seglen = d.length()
            if seglen < 0.5:
                continue
            d = d.normalized()
            var perp = Vector2(-d.y, d.x)
            var inner_a = a + perp * (side_sign * half)
            var outer_a = a + perp * (side_sign * (half + sw))
            var inner_b = b + perp * (side_sign * half)
            var outer_b = b + perp * (side_sign * (half + sw))
            var y_ia = height_at(inner_a.x, inner_a.y) - _base_elev + 0.07
            var y_oa = height_at(outer_a.x, outer_a.y) - _base_elev + 0.07
            var y_ib = height_at(inner_b.x, inner_b.y) - _base_elev + 0.07
            var y_ob = height_at(outer_b.x, outer_b.y) - _base_elev + 0.07
            var v_ia = Vector3(inner_a.x, y_ia, inner_a.y)
            var v_oa = Vector3(outer_a.x, y_oa, outer_a.y)
            var v_ib = Vector3(inner_b.x, y_ib, inner_b.y)
            var v_ob = Vector3(outer_b.x, y_ob, outer_b.y)
            im.surface_set_uv(Vector2(0, 0))
            im.surface_add_vertex(v_ia)
            im.surface_set_uv(Vector2(1, 0))
            im.surface_add_vertex(v_oa)
            im.surface_set_uv(Vector2(0, 1))
            im.surface_add_vertex(v_ib)
            im.surface_set_uv(Vector2(1, 0))
            im.surface_add_vertex(v_oa)
            im.surface_set_uv(Vector2(1, 1))
            im.surface_add_vertex(v_ob)
            im.surface_set_uv(Vector2(0, 1))
            im.surface_add_vertex(v_ib)
    im.surface_end()
    var mat = StandardMaterial3D.new()
    var ptex = get_hd_texture("PavingStones136", "Color")
    if ptex != null:
        mat.albedo_texture = ptex
        mat.uv1_triplanar = true
        mat.uv1_scale = Vector3(0.5, 0.5, 0.5)
        var pn = get_hd_texture("PavingStones136", "NormalGL")
        if pn != null:
            mat.normal_enabled = true
            mat.normal_texture = pn
        var pr = get_hd_texture("PavingStones136", "Roughness")
        if pr != null:
            mat.roughness_texture = pr
    else:
        mat.albedo_color = Color(0.62, 0.6, 0.58)
    mat.roughness = 0.9
    mesh_inst.material_override = mat
    container.add_child(mesh_inst)

func _add_crosswalks(container, r):
    var c = r.get("c", [])
    if c.size() < 2: return
    var pts = []
    for pt in c:
        var p = _local(float(pt[0]), float(pt[1]))
        pts.append(p)
    # add a zebra crossing every ~120m along the road
    var total = 0.0
    for i in range(pts.size() - 1):
        var seg = pts[i+1] - pts[i]
        var seglen = seg.length()
        var steps = max(1, int(seglen / 120.0))
        for s in range(steps):
            var t = float(s) / float(steps)
            var x = pts[i].x + seg.x * t
            var z = pts[i].y + seg.y * t
            var dir = seg.normalized()
            var perp = Vector2(-dir.y, dir.x)
            # zebra quad
            var mesh_inst = MeshInstance3D.new()
            var im = ImmediateMesh.new()
            mesh_inst.mesh = im
            im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
            var halfw = 4.0
            var depth = 3.0
            var p0 = Vector3(x + perp.x*halfw + dir.x*(-depth/2), height_at(x + perp.x*halfw, z + perp.y*halfw) - _base_elev + 0.06, z + perp.y*halfw + dir.y*(-depth/2))
            # simplify: flat quad
            var a = Vector3(x - perp.x*halfw + dir.x*(-depth/2), height_at(x, z) - _base_elev + 0.06, z - perp.y*halfw + dir.y*(-depth/2))
            var b = Vector3(x + perp.x*halfw + dir.x*(-depth/2), height_at(x, z) - _base_elev + 0.06, z + perp.y*halfw + dir.y*(-depth/2))
            var cc = Vector3(x + perp.x*halfw + dir.x*(depth/2), height_at(x, z) - _base_elev + 0.06, z + perp.y*halfw + dir.y*(depth/2))
            var d = Vector3(x - perp.x*halfw + dir.x*(depth/2), height_at(x, z) - _base_elev + 0.06, z - perp.y*halfw + dir.y*(depth/2))
            im.surface_add_vertex(a); im.surface_add_vertex(b); im.surface_add_vertex(cc)
            im.surface_add_vertex(a); im.surface_add_vertex(cc); im.surface_add_vertex(d)
            im.surface_end()
            var mat = StandardMaterial3D.new()
            mat.albedo_color = Color(0.95, 0.95, 0.95)
            mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            mesh_inst.material_override = mat
            container.add_child(mesh_inst)

func _add_building_windows(parent, pts2, h, base_y):
    if pts2.size() < 3: return
    var floors = int(h / 3.0)
    if floors < 1: floors = 1
    if floors > 8: floors = 8
    var n = pts2.size()
    # glass material
    var gmat = StandardMaterial3D.new()
    gmat.albedo_color = Color(0.6, 0.75, 0.9, 0.7)
    gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    gmat.emission_enabled = true
    gmat.emission = Color(0.8, 0.85, 1.0)
    gmat.emission_energy_multiplier = 0.3
    for i in range(n):
        var a = pts2[i]
        var b = pts2[(i+1) % n]
        var edge = b - a
        var elen = edge.length()
        if elen < 2.0: continue
        var dir = edge.normalized()
        var outward = Vector2(-dir.y, dir.x)
        # number of windows along edge
        var nwin = max(1, int(elen / 2.5))
        for w in range(nwin):
            var t = (float(w) + 0.5) / float(nwin)
            var wx = a.x + edge.x * t
            var wz = a.y + edge.y * t
            # push slightly outward
            wx += outward.x * 0.05
            wz += outward.y * 0.05
            for fl in range(1, floors):
                var wy = base_y + fl * 3.0 + 1.2
                var box = MeshInstance3D.new()
                var bm = BoxMesh.new()
                bm.size = Vector3(0.9, 1.1, 0.12)
                box.mesh = bm
                box.position = Vector3(wx, wy, wz)
                # orient: face outward
                box.look_at(Vector3(wx + outward.x, wy, wz + outward.y), Vector3.UP)
                box.material_override = gmat
                parent.add_child(box)

func _add_shop_front(parent, pts2, base_y):
    if pts2.size() < 3: return
    # find longest edge
    var best_i = 0
    var best_len = 0.0
    var n = pts2.size()
    for i in range(n):
        var a = pts2[i]
        var b = pts2[(i+1) % n]
        var l = (b - a).length()
        if l > best_len:
            best_len = l
            best_i = i
    if best_len < 2.0: return
    var a = pts2[best_i]
    var b = pts2[(best_i+1) % n]
    var edge = b - a
    var dir = edge.normalized()
    var outward = Vector2(-dir.y, dir.x)
    var mid = (a + b) * 0.5
    # glass panel
    var panel = MeshInstance3D.new()
    var pm = BoxMesh.new()
    pm.size = Vector3(best_len * 0.8, 2.6, 0.08)
    panel.mesh = pm
    var px = mid.x + outward.x * 0.1
    var pz = mid.y + outward.y * 0.1
    panel.position = Vector3(px, base_y + 1.3, pz)
    panel.look_at(Vector3(px + outward.x, base_y + 1.3, pz + outward.y), Vector3.UP)
    var pmat = StandardMaterial3D.new()
    pmat.albedo_color = Color(0.7, 0.85, 1.0, 0.45)
    pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    pmat.emission_enabled = true
    pmat.emission = Color(1.0, 0.95, 0.8)
    pmat.emission_energy_multiplier = 1.5
    panel.material_override = pmat
    parent.add_child(panel)
