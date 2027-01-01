extends MeshInstance3D

# Tyre marks. The rear wheels stamp short dark strips on the ground while the car
# brakes hard or slides. Old strips fade out, and only a ring of recent strips is
# kept, so the memory cost stays small. Works for asphalt and for sand (lighter, browner).

const MAX_QUADS := 700
const MARK_WIDTH := 0.24
const SEG_MIN := 0.28
const LIFETIME := 14.0
const FADE_TIME := 5.0

var car: VehicleBody3D
var surface := "asphalt"   # "asphalt" or "sand"

var _quads: Array = []     # [{a, b, side: Vector3, age: float}]
var _last: Array = [null, null]   # last contact point of the two rear wheels
var _mat: StandardMaterial3D
var _dirty := false
var _fade_timer := 0.0
var _mark_count := 0

func _ready() -> void:
	top_level = true
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(1, 1, 1)
	_mat.vertex_color_use_as_albedo = true
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.roughness = 0.95
	_mat.metallic = 0.0
	mesh = ArrayMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_surface(kind: String) -> void:
	surface = kind
	_dirty = true

func _mark_color() -> Color:
	if surface == "sand":
		return Color(0.40, 0.32, 0.21, 0.55)
	return Color(0.02, 0.02, 0.022, 0.62)

func update_marks(delta: float) -> void:
	for q in _quads:
		q["age"] = float(q["age"]) + delta
	while not _quads.is_empty() and float(_quads[0]["age"]) > LIFETIME:
		_quads.pop_front()
		_dirty = true

	if car != null and is_instance_valid(car) and car.wheels.size() >= 4:
		var active: bool = car.skid > 0.35
		for k in 2:
			var w: VehicleWheel3D = car.wheels[2 + k]
			if not active or not w.is_in_contact():
				_last[k] = null
				continue
			var cp: Vector3 = w.get_contact_point()
			var p := Vector3(cp.x, 0.045, cp.z)
			if _last[k] == null:
				_last[k] = p
				continue
			var prev: Vector3 = _last[k]
			var d := p - prev
			var dist := d.length()
			if dist < SEG_MIN:
				continue
			if dist > 6.0:
				# teleport (reset car): start a new strip
				_last[k] = p
				continue
			var flat := Vector3(d.x, 0.0, d.z)
			if flat.length() < 0.01:
				_last[k] = p
				continue
			var side := flat.normalized().cross(Vector3.UP) * (MARK_WIDTH * 0.5)
			_quads.append({"a": prev, "b": p, "side": side, "age": 0.0})
			_last[k] = p
			_dirty = true
			_mark_count += 1
	while _quads.size() > MAX_QUADS:
		_quads.pop_front()
		_dirty = true

	_fade_timer += delta
	if _dirty or _fade_timer > 0.25:
		_rebuild()
		_dirty = false
		_fade_timer = 0.0

func _rebuild() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := _mark_color()
	for q in _quads:
		var age: float = q["age"]
		var fade := clampf((LIFETIME - age) / FADE_TIME, 0.0, 1.0)
		var c := Color(base.r, base.g, base.b, base.a * fade)
		var a: Vector3 = q["a"]
		var b: Vector3 = q["b"]
		var s: Vector3 = q["side"]
		var p0 := a - s
		var p1 := a + s
		var p2 := b + s
		var p3 := b - s
		st.set_normal(Vector3.UP)
		st.set_color(c)
		st.add_vertex(p0)
		st.set_color(c)
		st.add_vertex(p1)
		st.set_color(c)
		st.add_vertex(p2)
		st.set_color(c)
		st.add_vertex(p0)
		st.set_color(c)
		st.add_vertex(p2)
		st.set_color(c)
		st.add_vertex(p3)
	var m := ArrayMesh.new()
	if _quads.size() > 0:
		st.commit(m)
		m.surface_set_material(0, _mat)
	mesh = m
