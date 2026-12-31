extends Node3D

# Wires the city, the car, the on foot player and the camera together.

const CityScript := preload("res://scripts/city.gd")
const VehicleScript := preload("res://scripts/vehicle.gd")

var car: VehicleBody3D
var player: CharacterBody3D
var camera: Camera3D
var speed_label: Label
var hint_label: Label
var in_car := true

const SPAWN := Vector3(0.0, 3.0, 0.0)

func _ready() -> void:
	_setup_light()
	var city := Node3D.new()
	city.set_script(CityScript)
	city.name = "City"
	add_child(city)

	car = VehicleBody3D.new()
	car.set_script(VehicleScript)
	car.name = "Car"
	car.position = SPAWN
	add_child(car)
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
	print("HUD LAYER OK")
	speed_label = Label.new()
	speed_label.position = Vector2(24.0, 20.0)
	speed_label.add_theme_font_size_override("font_size", 28)
	hud.add_child(speed_label)
	print("SPEED OK")
	hint_label = Label.new()
	hint_label.position = Vector2(24.0, 62.0)
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.text = "F: get out / get in   W A S D: drive   Space: brake"
	hud.add_child(hint_label)
	print("HINT OK")

func _setup_light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.68, 0.85)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.65, 0.75)
	e.ambient_light_energy = 0.75
	e.fog_enabled = false
	env.environment = e
	add_child(env)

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
	mesh.surface_set_material(0, mat)
	p.add_child(body)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F:
		_switch_mode()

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
		car.set_physics_process(true)
		player.set_physics_process(false)
		car.input_ray_pickable = false
		var behind := car.global_transform.basis.z * 7.6
		var up := Vector3.UP * 3.1
		var target := car.global_position + behind + up
		camera.global_position = camera.global_position.lerp(target, clampf(delta * 5.0, 0.0, 1.0))
		var look := car.global_position + Vector3.UP * 1.3 + car.global_transform.basis.z * -4.0
		camera.look_at(look, Vector3.UP)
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
