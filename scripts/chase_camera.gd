extends Node3D

# Simple Chase Camera
@export var target: Node3D
@export var offset: Vector3 = Vector3(0, 5, 10)
@export var lerp_speed: float = 10.0

func _process(delta):
    if not target:
        return
        
    var target_pos = target.global_position + offset
    global_position = global_position.lerp(target_pos, lerp_speed * delta)
    look_at(target.global_position, Vector3.UP)
