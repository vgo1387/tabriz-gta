extends VehicleBody3D

# A drivable car with real wheel grip, built in code.
# The visible meshes live in a separate "visual" node (sibling of the body) so the
# headless dummy renderer does not complain about children of a VehicleBody3D.

const MAX_ENGINE_FORCE := 420.0
const MAX_BRAKE := 12.0
const MAX_STEER := 0.52

var wheels: Array[VehicleWheel3D] = []
var visual: Node3D
var steer := 0.0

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

	# body mesh, low and wide, so it reads as a car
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

	# wheels: front left/right steer, rear drive
	var spots := [
		Vector3(-0.82, -0.28, -1.38), Vector3(0.82, -0.28, -1.38),
		Vector3(-0.82, -0.28, 1.34), Vector3(0.82, -0.28, 1.34),
	]
	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.albedo_color = Color(0.05, 0.05, 0.055)
	tyre_mat.roughness = 0.9
	for i in spots.size():
		var w := VehicleWheel3D.new()
		w.position = spots[i]
		w.wheel_radius = 0.34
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

		var wheel_mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.34
		cyl.bottom_radius = 0.34
		cyl.height = 0.24
		cyl.radial_segments = 14
		cyl.rings = 1
		cyl.material = tyre_mat
		wheel_mesh.mesh = cyl
		wheel_mesh.position = Vector3(spots[i].x, -0.06, spots[i].z)
		wheel_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		visual.add_child(wheel_mesh)

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.25, 0.0)
	angular_damp = 0.35

func _process(_delta: float) -> void:
	if visual != null and is_instance_valid(visual):
		visual.global_transform = global_transform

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

	var speed := linear_velocity.length()
	var target_steer := steer_in * MAX_STEER * clampf(1.0 - speed / 60.0, 0.35, 1.0)
	steer = lerpf(steer, target_steer, clampf(delta * 7.0, 0.0, 1.0))
	for i in wheels.size():
		wheels[i].steering = steer

	var force := throttle * MAX_ENGINE_FORCE
	for w in wheels:
		if w.use_as_traction:
			w.engine_force = force
		w.brake = brake
