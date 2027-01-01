extends Node3D

# Simple pedestrian crowd. Uses a rigged human GLB (car_model/pedestrian/cesiumman.glb)
# with a walk animation. Pedestrians follow footway segments from the city's routes.
# Replace the GLB with a MakeHuman export (same skeleton/animation names) for realistic bodies.

const MODEL_PATH := "res://car_model/pedestrian/soldier.glb"
const MAX_PEDS := 30
const WALK_SPEED := 1.2

var _model: Node3D = null
var _anim_name := "Walk"
var _peds: Array = []  # [{node, path_pts, idx, t, speed, dir}]
var _rng := RandomNumberGenerator.new()

func build(footways: Array) -> void:
	_rng.seed = 999
	if not _load_model():
		push_warning("Pedestrian model not found")
		return
	# collect footway segments as flat list of point arrays
	var segs: Array = []
	for r in footways:
		if not (r is Dictionary):
			continue
		var pts = r.get("pts", null)
		if pts == null or pts.size() < 2:
			continue
		segs.append(pts)
	if segs.is_empty():
		return
	for i in MAX_PEDS:
		var pts = segs[_rng.randi() % segs.size()]
		var ped = _spawn(pts)
		if ped != null:
			_peds.append(ped)
	print("PEDESTRIANS OK (%d)" % _peds.size())

func _load_model() -> bool:
	if not FileAccess.file_exists(MODEL_PATH):
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(MODEL_PATH, state) != OK:
		return false
	_model = doc.generate_scene(state)
	return _model != null

func _spawn(pts: PackedVector2Array) -> Dictionary:
	var inst := _model.duplicate() as Node3D
	if inst == null:
		return {}
	add_child(inst)
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap != null:
		var anims := ["Walk", "Idle"]
		_anim_name = anims[_rng.randi() % anims.size()]
		if ap.has_animation(_anim_name):
			ap.play(_anim_name)
	# model is in cm, Z-up; convert to metres, Y-up
	var sc := 0.01 * (0.95 + _rng.randf() * 0.10)
	inst.scale = Vector3(sc, sc, sc)
	inst.rotation_degrees = Vector3(-90, 0, 0)
	# pick start
	var i0 := _rng.randi() % (pts.size() - 1)
	var a := pts[i0]
	var b := pts[i0 + 1]
	var t := _rng.randf()
	var px := a.x + (b.x - a.x) * t
	var pz := a.y + (b.y - a.y) * t
	inst.position = Vector3(px, 0.0, pz)
	# face along segment
	var d := b - a
	var yaw := atan2(-d.x, -d.y)
	inst.rotation.y = yaw
	return {"node": inst, "pts": pts, "seg": i0, "t": t, "speed": WALK_SPEED, "dir": 1}

func _process(delta: float) -> void:
	for ped in _peds:
		var inst: Node3D = ped["node"]
		var pts: PackedVector2Array = ped["pts"]
		var seg: int = ped["seg"]
		var t: float = ped["t"]
		var dir: int = ped["dir"]
		var a := pts[seg]
		var b := pts[seg + 1]
		var sl := a.distance_to(b)
		if sl < 0.001:
			continue
		var adv: float = (float(ped["speed"]) * delta) / sl
		t += adv * dir
		if t >= 1.0:
			t = 1.0
			# advance segment
			if seg + dir >= pts.size() - 1 or seg + dir < 0:
				dir *= -1
				ped["dir"] = dir
			else:
				seg += dir
				ped["seg"] = seg
				t = 0.0
		elif t <= 0.0:
			t = 0.0
			if seg + dir < 0:
				dir *= -1
				ped["dir"] = dir
			else:
				seg += dir
				ped["seg"] = seg
				t = 1.0
		ped["t"] = t
		var p := a.lerp(b, t) if dir > 0 else pts[seg].lerp(pts[seg+1], t)
		# recompute current segment endpoints after possible change
		a = pts[ped["seg"]]
		b = pts[ped["seg"] + 1]
		p = a.lerp(b, ped["t"])
		inst.position = Vector3(p.x, 0.0, p.y)
		var d := b - a
		var yaw := atan2(-d.x, -d.y)
		if ped["dir"] < 0:
			yaw += PI
		inst.rotation.y = yaw
