extends Node3D

var current_vehicle = null

func _ready():
    # Setup floor
    var static_body = StaticBody3D.new()
    var mesh = MeshInstance3D.new()
    mesh.mesh = PlaneMesh.new()
    mesh.mesh.size = Vector2(1000, 1000)
    static_body.add_child(mesh)
    var shape = CollisionShape3D.new()
    shape.shape = WorldBoundaryShape3D.new()
    static_body.add_child(shape)
    add_child(static_body)

    # Setup car
    var car = VehicleBody3D.new()
    car.set_script(load("res://scripts/car.gd"))
    var wheel = VehicleWheel3D.new()
    car.add_child(wheel)
    add_child(car)
    current_vehicle = car

    # Setup camera
    var cam = Camera3D.new()
    cam.set_script(load("res://scripts/chase_camera.gd"))
    cam.target = car
    add_child(cam)
