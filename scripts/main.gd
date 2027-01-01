extends Node3D

# Wires the city, street props, traffic, landmarks, the car, the on foot player and the camera.

const CityScript := preload("res://scripts/city.gd")
const PropsScript := preload("res://scripts/props.gd")
const TrafficScript := preload("res://scripts/traffic.gd")
const PedestriansScript := preload("res://scripts/pedestrians.gd")
const LandmarksScript := preload("res://scripts/landmarks.gd")
const VehicleScript := preload("res://scripts/vehicle.gd")
const SkidScript := preload("res://scripts/skid_marks.gd")
const CarModelScript := preload("res://scripts/car_model.gd")
const DecalsScript := preload("res://scripts/decals.gd")

const SPAWN := Vector3(0.0, 2.2, 0.0)
const CAM_NAMES := ["Chase", "Hood", "Cinematic"]
const QUALITY_NAMES := ["High", "Low", "Ultra"]
const QUALITY_KEYS := ["high", "low", "ultra"]

var city
var car: VehicleBody3D
var skid_marks: MeshInstance3D
var decals_node: Node3D
var sun_light: DirectionalLight3D
var props_node: Node3D
var traffic_node: Node3D
var pedestrians_node: Node3D
var glb_cars := CarModelScript.USE_GLB
var player: CharacterBody3D
var camera: Camera3D
var speed_label: Label
var info_label: Label
var hint_label: Label
var in_car := true
var cam_mode := 0
var quality_idx := 0
var _cam_time := 0.0
var _shake_time := 0.0
var _speed_fx := 0.0

func _ready() -> void:
	_setup_environment()
	city = Node3D.new()
	city.set_script(CityScript)
	city.name = "City"
	add_child(city)
	print("CITY OK")

	props_node = Node3D.new()
	props_node.set_script(PropsScript)
	props_node.name = "Props"
	add_child(props_node)
	props_node.build(city.major_routes, city.all_routes, city)
	print("PROPS OK")

	decals_node = Node3D.new()
	decals_node.set_script(DecalsScript)
	decals_node.name = "Decals"
	add_child(decals_node)
	decals_node.build(city.all_routes)
	print("DECALS OK")

	# --- Dynamic actors (separate from the static city model) ---
	traffic_node = Node3D.new()
	traffic_node.set_script(TrafficScript)
	traffic_node.name = "Traffic"
	add_child(traffic_node)
	traffic_node.build(city.all_routes)
	print("TRAFFIC OK")

	pedestrians_node = Node3D.new()
	pedestrians_node.set_script(PedestriansScript)
	pedestrians_node.name = "Pedestrians"
	add_child(pedestrians_node)
	pedestrians_node.build(city.all_routes)

	var landmarks := Node3D.new()
	landmarks.set_script(LandmarksScript)
	landmarks.name = "Landmarks"
	add_child(landmarks)
	landmarks.build(city.landmark_anchors, city)
	print("LANDMARKS OK")

	car = VehicleBody3D.new()
	car.set_script(VehicleScript)
	car.name = "Car"
	car.position = SPAWN
	add_child(car)
	add_child(car.visual)

	skid_marks = MeshInstance3D.new()
	skid_marks.set_script(SkidScript)
	skid_marks.name = "SkidMarks"
	add_child(skid_marks)
	skid_marks.car = car
	glb_cars = car.use_glb
	print("CAR OK (model: %s)" % ("GLB" if glb_cars else "box"))

	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = SPAWN + Vector3(3.0, 1.0, 0.0)
	_build_player(player)
	player.visible = false
	add_child(player)
	print("PLAYER OK")

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	camera.current = true
	add_child(camera)
	print("CAM OK")
	camera.position = SPAWN + Vector3(0.0, 3.2, 7.5)

	var hud := CanvasLayer.new()
	add_child(hud)
	speed_label = Label.new()
	speed_label.position = Vector2(24.0, 20.0)
	speed_label.add_theme_font_size_override("font_size", 28)
	hud.add_child(speed_label)
	info_label = Label.new()
	info_label.position = Vector2(24.0, 62.0)
	info_label.add_theme_font_size_override("font_size", 18)
	info_label.text = "Graphics: High   Camera: Chase   Cars: %s" % ("GLB" if glb_cars else "box")
	hud.add_child(info_label)
	hint_label = Label.new()
	hint_label.position = Vector2(24.0, 90.0)
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.text = "F: get out / get in   W A S D: drive   Space: brake   C: camera   F1: graphics (High/Low/Ultra)   F2: cars (GLB/box)   R: reset car"
	hud.add_child(hint_label)
	print("HUD OK")

func _build_player(p: CharacterBody3D) -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	p.add_child(col)
	var body := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	body.mesh = mesh
	body.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.20, 0.35, 0.62)
	mesh.material = mat
	p.add_child(body)

func _exit_tree() -> void:
	# Drop mesh references before the renderer shuts down. The headless dummy renderer
	# prints a "Parameter m is null" error at exit otherwise.
	for n in find_children("*", "MeshInstance3D", true, false):
		n.mesh = null
	for n in find_children("*", "MultiMeshInstance3D", true, false):
		n.multimesh = null
	CarModelScript.cleanup()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				_switch_mode()
			KEY_C:
				cam_mode = (cam_mode + 1) % CAM_NAMES.size()
				_update_info()
			KEY_F1:
				quality_idx = (quality_idx + 1) % QUALITY_KEYS.size()
				city.set_quality(QUALITY_KEYS[quality_idx])
				_update_info()
			KEY_F2:
				glb_cars = not glb_cars
				car.set_glb_mode(glb_cars)
				traffic_node.set_glb_mode(glb_cars)
				props_node.set_glb_mode(glb_cars)
				_update_info()
			KEY_R:
				car.global_transform = Transform3D(Basis.IDENTITY, SPAWN)
				car.linear_velocity = Vector3.ZERO
				car.angular_velocity = Vector3.ZERO
			KEY_L:
				if car != null and car.has_method("set_headlights"):
					car._headlights_on = not car._headlights_on
					car.set_headlights(car._headlights_on)

func _update_info() -> void:
	info_label.text = "Graphics: %s   Camera: %s   Cars: %s" % [QUALITY_NAMES[quality_idx], CAM_NAMES[cam_mode], ("GLB" if glb_cars else "box")]

func _switch_mode() -> void:
	if in_car:
		var exit_pos := car.global_position + car.global_transform.basis.x * 2.6 + Vector3.UP * 1.2
		player.global_position = exit_pos
		player.visible = true
		in_car = false
	else:
		if player.global_position.distance_to(car.global_position) < 8.0:
			in_car = true
			player.visible = false
			car.global_position = player.global_position + Vector3.UP * 1.5

func _physics_process(delta: float) -> void:
	if skid_marks != null:
		skid_marks.update_marks(delta)
	if in_car:
		_car_camera(delta)
		player.set_physics_process(false)
		var kmh: int = int(round(car.linear_velocity.length() * 3.6))
		speed_label.text = "%d km/h" % kmh
		if city != null and city.has_method("update_chunks"):
			city.update_chunks(Vector2(car.global_position.x, car.global_position.z), 250.0)
	else:
		_speed_fx = lerpf(_speed_fx, 0.0, clampf(delta * 6.0, 0.0, 1.0))
		car.set_physics_process(false)
		player.set_physics_process(true)
		var dir := Vector3.ZERO
		if Input.is_action_pressed("forward") or Input.is_key_pressed(KEY_W):
			dir -= camera.global_transform.basis.z
		if Input.is_action_pressed("backward") or Input.is_key_pressed(KEY_S):
			dir += camera.global_transform.basis.z
		if Input.is_action_pressed("left") or Input.is_key_pressed(KEY_A):
			dir -= camera.global_transform.basis.x
		if Input.is_action_pressed("right") or Input.is_key_pressed(KEY_D):
			dir += camera.global_transform.basis.x
		dir.y = 0.0
		if dir.length() > 0.0:
			player.velocity.x = dir.normalized().x * 4.2
			player.velocity.z = dir.normalized().z * 4.2
		else:
			player.velocity.x = move_toward(player.velocity.x, 0.0, delta * 20.0)
			player.velocity.z = move_toward(player.velocity.z, 0.0, delta * 20.0)
		player.velocity.y -= 9.8 * delta
		player.move_and_slide()
		var cam_target := player.global_position + Vector3(0.0, 2.2, 0.0) + camera.global_transform.basis.z * 5.0
		camera.global_position = camera.global_position.lerp(cam_target, clampf(delta * 4.0, 0.0, 1.0))
		camera.look_at(player.global_position + Vector3.UP * 1.2, Vector3.UP)
		speed_label.text = ""

func _car_camera(delta: float) -> void:
	_cam_time += delta
	_shake_time += delta
	# Speed effect: 0 at low speed, 1 at high speed.
	var speed := car.linear_velocity.length()
	var target_fx := clampf((speed - 8.0) / 34.0, 0.0, 1.0)
	_speed_fx = lerpf(_speed_fx, target_fx, clampf(delta * 2.5, 0.0, 1.0))
	var shake_amp := _speed_fx * _speed_fx
	if cam_mode == 0:
		var behind := car.global_transform.basis.z * 7.6
		var up := Vector3.UP * 3.1
		var target := car.global_position + behind + up
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 5.0, 0.0, 1.0))
		var look := car.global_position + Vector3.UP * 1.3 + car.global_transform.basis.z * -4.0
		camera.look_at(look, Vector3.UP)
		camera.fov = 72.0 + 20.0 * _speed_fx
		_apply_shake(shake_amp)
	elif cam_mode == 1:
		# Hood camera: fixed to the car, looks forward.
		var t := car.global_transform
		camera.global_position = t.origin + t.basis * Vector3(0.0, 1.2, 0.4)
		var look2 := camera.global_position - t.basis.z * 12.0 + Vector3.UP * 0.3
		camera.look_at(look2, Vector3.UP)
		camera.fov = 78.0 + 16.0 * _speed_fx
		_apply_shake(shake_amp * 1.3)
	else:
		# Slow orbit around the car.
		var ang := _cam_time * 0.3
		var r := 11.0
		var p := car.global_position + Vector3(cos(ang) * r, 2.6, sin(ang) * r)
		camera.global_position = camera.global_position.lerp(p, clampf(delta * 3.0, 0.0, 1.0))
		camera.look_at(car.global_position + Vector3.UP * 0.9, Vector3.UP)
		camera.fov = 60.0 + 6.0 * _speed_fx

func _apply_shake(amount: float) -> void:
	if amount <= 0.0001:
		return
	# Small camera rotation jitter; grows with the square of speed.
	var pitch := sin(_shake_time * 41.0) * 0.012 * amount
	var yaw := sin(_shake_time * 33.0 + 1.7) * 0.010 * amount
	var roll := sin(_shake_time * 27.0 + 0.6) * 0.006 * amount
	camera.rotate_object_local(Vector3.RIGHT, pitch)
	camera.rotate_object_local(Vector3.UP, yaw)
	camera.rotate_object_local(Vector3.FORWARD, roll)

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.50, 0.82)
	sky_mat.sky_horizon_color = Color(0.95, 0.62, 0.38)
	sky_mat.ground_bottom_color = Color(0.18, 0.14, 0.10)
	sky_mat.ground_horizon_color = Color(0.62, 0.48, 0.32)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	# Warm sunset fog.
	env.fog_enabled = true
	env.fog_light_color = Color(0.95, 0.72, 0.48)
	env.fog_light_energy = 0.85
	env.fog_density = 0.007
	env.fog_sky_affect = 0.35
	env.fog_height = 2.0
	env.fog_height_density = 0.04
	# Volumetric fog that catches the light (Forward+ only; disabled on
	# Compatibility/Mobile renderers where it is unsupported, to avoid an
	# empty frame).
	var _rd := RenderingServer.get_rendering_device()
	var _vf_ok := (_rd != null)
	env.volumetric_fog_enabled = _vf_ok
	if _vf_ok:
		env.volumetric_fog_density = 0.012
		env.volumetric_fog_albedo = Color(0.92, 0.78, 0.58)
		env.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
		env.volumetric_fog_anisotropy = 0.35
		env.volumetric_fog_length = 64.0
	# Glow for headlights and emissive materials.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	# Low golden sun.
	sun_light = DirectionalLight3D.new()
	sun_light.name = "Sun"
	sun_light.rotation_degrees = Vector3(-16.0, 35.0, 0.0)
	sun_light.light_color = Color(1.0, 0.86, 0.62)
	sun_light.light_energy = 1.7
	sun_light.shadow_enabled = true
	add_child(sun_light)