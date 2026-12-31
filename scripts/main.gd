extends Node3D

# Wires the city, street props, traffic, landmarks, the car, the on foot player and the camera.

const CityScript := preload("res://scripts/city.gd")
const PropsScript := preload("res://scripts/props.gd")
const TrafficScript := preload("res://scripts/traffic.gd")
const LandmarksScript := preload("res://scripts/landmarks.gd")
const VehicleScript := preload("res://scripts/vehicle.gd")

const SPAWN := Vector3(0.0, 2.2, 0.0)
const CAM_NAMES := ["Chase", "Hood", "Cinematic"]

var city
var car: VehicleBody3D
var player: CharacterBody3D
var camera: Camera3D
var speed_label: Label
var info_label: Label
var hint_label: Label
var in_car := true
var cam_mode := 0
var high_quality := true
var _cam_time := 0.0

func _ready() -> void:
	city = Node3D.new()
	city.set_script(CityScript)
	city.name = "City"
	add_child(city)
	print("CITY OK")

	var props := Node3D.new()
	props.set_script(PropsScript)
	props.name = "Props"
	add_child(props)
	props.build(city.major_routes, city.all_routes)
	print("PROPS OK")

	var traffic := Node3D.new()
	traffic.set_script(TrafficScript)
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.build(city.all_routes)
	print("TRAFFIC OK")

	var landmarks := Node3D.new()
	landmarks.set_script(LandmarksScript)
	landmarks.name = "Landmarks"
	add_child(landmarks)
	landmarks.build(city.landmark_anchors)
	print("LANDMARKS OK")

	car = VehicleBody3D.new()
	car.set_script(VehicleScript)
	car.name = "Car"
	car.position = SPAWN
	add_child(car)
	add_child(car.visual)
	print("CAR OK")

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
	info_label.text = "Graphics: High   Camera: Chase"
	hud.add_child(info_label)
	hint_label = Label.new()
	hint_label.position = Vector2(24.0, 90.0)
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.text = "F: get out / get in   W A S D: drive   Space: brake   C: camera   F1: graphics   R: reset car"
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

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				_switch_mode()
			KEY_C:
				cam_mode = (cam_mode + 1) % CAM_NAMES.size()
			KEY_F1:
				high_quality = not high_quality
				city.set_quality("high" if high_quality else "low")
				info_label.text = "Graphics: " + ("High" if high_quality else "Low") + "   Camera: " + CAM_NAMES[cam_mode]
			KEY_R:
				car.global_transform = Transform3D(Basis.IDENTITY, SPAWN)
				car.linear_velocity = Vector3.ZERO
				car.angular_velocity = Vector3.ZERO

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
	if in_car:
		_car_camera(delta)
		player.set_physics_process(false)
		var kmh: int = int(round(car.linear_velocity.length() * 3.6))
		speed_label.text = "%d km/h" % kmh
	else:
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
	if cam_mode == 0:
		var behind := car.global_transform.basis.z * 7.6
		var up := Vector3.UP * 3.1
		var target := car.global_position + behind + up
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 5.0, 0.0, 1.0))
		var look := car.global_position + Vector3.UP * 1.3 + car.global_transform.basis.z * -4.0
		camera.look_at(look, Vector3.UP)
		camera.fov = 72.0
	elif cam_mode == 1:
		# Hood camera: fixed to the car, looks forward.
		var t := car.global_transform
		camera.global_position = t.origin + t.basis * Vector3(0.0, 1.2, 0.4)
		var look2 := camera.global_position - t.basis.z * 12.0 + Vector3.UP * 0.3
		camera.look_at(look2, Vector3.UP)
		camera.fov = 78.0
	else:
		# Slow orbit around the car.
		var ang := _cam_time * 0.3
		var r := 11.0
		var p := car.global_position + Vector3(cos(ang) * r, 2.6, sin(ang) * r)
		camera.global_position = camera.global_position.lerp(p, clampf(delta * 3.0, 0.0, 1.0))
		camera.look_at(car.global_position + Vector3.UP * 0.9, Vector3.UP)
		camera.fov = 60.0
