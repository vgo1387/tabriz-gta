extends VehicleBody3D

func _physics_process(delta):
    steering = Input.get_axis("ui_right", "ui_left") * 0.5
    engine_force = Input.get_axis("ui_down", "ui_up") * 500
