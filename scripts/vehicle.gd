extends VehicleBody3D

# A drivable car with real wheel grip, built in code.
# The visible meshes live in a separate "visual" node (sibling of the body) so the
# headless dummy renderer does not complain about children of a VehicleBody3D.
# Engine sound is generated at runtime with AudioStreamGenerator (no audio files).

const CarModel := preload("res://scripts/car_model.gd")
const MAX_ENGINE_FORCE := 420.0
const MAX_BRAKE := 12.0
const MAX_STEER := 0.52
const WHEEL_RADIUS := 0.355
const GEAR_RATIOS := [3.40, 2.20, 1.55, 1.15, 0.90]
const FINAL_DRIVE := 3.90
const IDLE_RPM := 850.0
const REDLINE_RPM := 6500.0
const SHIFT_UP_RPM := 5800.0
const SHIFT_DOWN_RPM := 1900.0
const AUDIO_MIX_RATE := 22050.0
const MAX_FORWARD_SPEED := 62.0

var wheels: Array[VehicleWheel3D] = []
var visual: Node3D
var steer := 0.0
var gear := 0
var rpm := IDLE_RPM
var engine_player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _phase := 0.0
var _throttle := 0.0
var _noise := 0.3482
var use_glb := CarModel.USE_GLB
var _model_root: Node3D
var _wheel_nodes: Array = []
var _wheel_bases: Array = []
var _wheel_positions: Array = []
var _wheel_spin := 0.0
var _brake_input := 0.0
var skid := 0.0
var _headlights: Array = []
var _headlights_on := true
var _tail_lights: Array = []

func _ready() -> void:
	mass = 1250.0
	# body shape
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.85, 1.0, 4.3)
	col.shape = box
	col.position.y = 0.15
	add_child(col)

	# Visual node (added to the scene by main.gd next to the car).
	visual = Node3D.new()
	visual.name = "CarVisual"
	_build_visual(CarModel.USE_GLB)
	_build_headlights()

	# wheels: front left/right steer, rear drive
	var spots := [
		Vector3(-0.83, -0.28, -1.46), Vector3(0.83, -0.28, -1.46),
		Vector3(-0.83, -0.28, 1.46), Vector3(0.83, -0.28, 1.46),
	]
	for i in spots.size():
		var w := VehicleWheel3D.new()
		w.position = spots[i]
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = 0.22
		w.suspension_travel = 0.22
		w.suspension_stiffness = 32.0
		w.damping_compression = 1.4
		w.damping_relaxation = 2.0
		w.wheel_friction_slip = 3.6
		w.wheel_roll_influence = 0.25
		if i < 2:
			w.use_as_steering = true
		else:
			w.use_as_traction = true
		add_child(w)
		wheels.append(w)

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)
	angular_damp = 0.35

	# procedural engine sound
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = AUDIO_MIX_RATE
	gen.buffer_length = 0.12
	engine_player = AudioStreamPlayer.new()
	engine_player.name = "EngineAudio"
	engine_player.stream = gen
	engine_player.volume_db = -6.0
	add_child(engine_player)
	engine_player.play()
	_playback = engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _build_visual(glb: bool) -> void:
	for c in visual.get_children():
		c.free()
	_model_root = null
	_wheel_nodes.clear()
	_wheel_bases.clear()
	_wheel_positions.clear()
	use_glb = glb
	if glb:
		var info := CarModel.build_player_visual(visual)
		if not info.is_empty():
			_model_root = info["root"]
			_wheel_nodes = info["wheels"]
			_wheel_bases = info["bases"]
			_wheel_positions = info["positions"]
			return
	# Old box car (fallback, F2 in game).
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.84, 0.72, 4.2)
	body.mesh = body_mesh
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.72, 0.12, 0.10)
	body_mat.metallic = 0.45
	body_mat.roughness = 0.28
	body_mesh.material = body_mat
	body.position.y = 0.35
	visual.add_child(body)
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.62, 0.62, 2.1)
	cabin.mesh = cabin_mesh
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.10, 0.13, 0.16)
	glass.metallic = 0.6
	glass.roughness = 0.08
	cabin_mesh.material = glass
	cabin.position = Vector3(0.0, 0.92, -0.20)
	visual.add_child(cabin)
	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.albedo_color = Color(0.05, 0.05, 0.055)
	tyre_mat.roughness = 0.9
	var spots := [
		Vector3(-0.82, -0.06, -1.38), Vector3(0.82, -0.06, -1.38),
		Vector3(-0.82, -0.06, 1.34), Vector3(0.82, -0.06, 1.34),
	]
	for p in spots:
		var wheel_mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.34
		cyl.bottom_radius = 0.34
		cyl.height = 0.24
		cyl.radial_segments = 14
		cyl.rings = 1
		cyl.material = tyre_mat
		wheel_mesh.mesh = cyl
		wheel_mesh.position = p
		wheel_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		visual.add_child(wheel_mesh)

func _build_headlights() -> void:
	# Front headlights (spot lights) and rear tail lights.
	var hl_positions := [Vector3(-0.72, 0.55, -2.05), Vector3(0.72, 0.55, -2.05)]
	for hp in hl_positions:
		var sl := SpotLight3D.new()
		sl.position = hp
		sl.light_color = Color(1.0, 0.95, 0.82)
		sl.light_energy = 3.2
		sl.spot_range = 45.0
		sl.spot_angle = 32.0
		sl.shadow_enabled = true
		visual.add_child(sl)
		_headlights.append(sl)
	# Rear tail lights (red).
	var tail_positions := [Vector3(-0.72, 0.55, 2.05), Vector3(0.72, 0.55, 2.05)]
	for tp in tail_positions:
		var ol := OmniLight3D.new()
		ol.position = tp
		ol.light_color = Color(0.9, 0.1, 0.05)
		ol.light_energy = 0.6
		ol.omni_range = 4.0
		visual.add_child(ol)
		_tail_lights.append(ol)
	set_headlights(_headlights_on)

func set_headlights(on: bool) -> void:
	_headlights_on = on
	for sl in _headlights:
		(sl as SpotLight3D).visible = on

func set_glb_mode(on: bool) -> void:
	if visual == null or on == use_glb:
		return
	_build_visual(on)

func get_speed_kmh() -> int:
	return int(round(linear_velocity.length() * 3.6))

func _exit_tree() -> void:
	# Release the generator playback and stop the player so headless runs exit clean.
	if engine_player != null:
		engine_player.stop()
	_playback = null

func _process(delta: float) -> void:
	if visual != null and is_instance_valid(visual):
		visual.global_transform = global_transform
	if _model_root != null:
		# Spin the wheels with the real speed and steer the front pair.
		var fwd_speed := linear_velocity.dot(-global_transform.basis.z)
		_wheel_spin -= fwd_speed * delta / CarModel.WHEEL_RADIUS
		var spin_basis := Basis(Vector3.RIGHT, _wheel_spin)
		for i in _wheel_nodes.size():
			var n := _wheel_nodes[i] as Node3D
			if n == null:
				continue
			var st := steer if i < 2 else 0.0
			n.transform = Transform3D(Basis(Vector3.UP, st) * (_wheel_bases[i] as Basis) * spin_basis, _wheel_positions[i])
	_fill_audio()

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var brake := 0.0
	var steer_in := 0.0
	if Input.is_action_pressed("forward") or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_action_pressed("backward") or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0
	if Input.is_action_pressed("left") or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer_in += 1.0
	if Input.is_action_pressed("right") or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer_in -= 1.0
	if Input.is_key_pressed(KEY_SPACE):
		brake = MAX_BRAKE
	_throttle = throttle
	_brake_input = brake

	var speed := linear_velocity.length()
	var target_steer := steer_in * MAX_STEER * clampf(1.0 - speed / 60.0, 0.35, 1.0)
	steer = lerpf(steer, target_steer, clampf(delta * 7.0, 0.0, 1.0))
	for i in wheels.size():
		wheels[i].steering = steer

	# Engine force fades out near top speed so the car does not run away.
	var force_scale := clampf(1.0 - speed / MAX_FORWARD_SPEED, 0.0, 1.0)
	var force := throttle * MAX_ENGINE_FORCE * (force_scale if throttle > 0.0 else 0.6)
	# When rolling forward and pressing back, brake first; reverse after stopping.
	if throttle < 0.0 and linear_velocity.dot(-global_transform.basis.z) > 0.0:
		force = 0.0
		brake = maxf(brake, 4.0)
	for w in wheels:
		if w.use_as_traction:
			w.engine_force = force
		w.brake = brake

	# Gear and RPM simulation: RPM follows wheel speed through the gear ratio.
	var wheel_rpm := speed / (TAU * WHEEL_RADIUS) * 60.0
	var target_rpm: float = wheel_rpm * float(GEAR_RATIOS[gear]) * FINAL_DRIVE
	if target_rpm > SHIFT_UP_RPM and gear < GEAR_RATIOS.size() - 1:
		gear += 1
	elif target_rpm < SHIFT_DOWN_RPM and gear > 0:
		gear -= 1
	target_rpm = wheel_rpm * float(GEAR_RATIOS[gear]) * FINAL_DRIVE
	# Idle and free revving when the car is slow or stopped.
	var rev_rpm := IDLE_RPM + absf(throttle) * 2400.0
	if throttle < 0.0 and speed < 1.0:
		rev_rpm = IDLE_RPM + 1400.0
	target_rpm = clampf(maxf(target_rpm, rev_rpm), IDLE_RPM, REDLINE_RPM)
	rpm = lerpf(rpm, target_rpm, clampf(delta * 7.0, 0.0, 1.0))

	# Tyre slip for the skid marks: hard braking, or side slide at speed.
	var slip := 0.0
	if brake > 0.5 and speed > 2.5:
		slip = 1.0
	# Burnout / hard launch leaves marks too.
	if throttle > 0.85 and speed < 9.0:
		slip = maxf(slip, 0.85)
	var lat_speed := absf(linear_velocity.dot(global_transform.basis.x))
	if lat_speed > 2.2 and speed > 4.0:
		slip = maxf(slip, clampf((lat_speed - 2.2) / 3.0 + 0.35, 0.0, 1.0))
	skid = lerpf(skid, slip, clampf(delta * 8.0, 0.0, 1.0))

	# Tail lights brighten under braking.
	for ol in _tail_lights:
		if ol != null:
			(ol as OmniLight3D).light_energy = 4.0 if brake > 0.5 else 0.6

func _fill_audio() -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var rpm_n := clampf(rpm / REDLINE_RPM, 0.0, 1.0)
	var load := clampf(absf(_throttle), 0.0, 1.0)
	# Four cylinder four stroke: two firings per engine turn.
	var fire_hz := rpm / 60.0 * 2.0
	var step := TAU * fire_hz / AUDIO_MIX_RATE
	var vol := 0.22 * (0.35 + 0.45 * load + 0.35 * rpm_n)
	var buf := PackedVector2Array()
	buf.resize(frames)
	for i in frames:
		_phase += step
		if _phase > TAU:
			_phase -= TAU
		# Slightly detuned harmonics + sub tone give a rough engine note.
		var s := sin(_phase) * 0.55 + sin(_phase * 2.0 + 0.4) * 0.28 + sin(_phase * 3.0) * 0.14 + sin(_phase * 0.5) * 0.20
		# Deterministic noise for intake/exhaust rasp, louder under throttle.
		_noise = fposmod(_noise * 16807.0, 1.0)
		s += (_noise - 0.5) * (0.10 + 0.22 * load)
		s *= vol
		buf[i] = Vector2(s, s)
	_playback.push_buffer(buf)
