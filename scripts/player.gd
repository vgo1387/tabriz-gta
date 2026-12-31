extends CharacterBody3D

const SPEED = 5.0

func _physics_process(delta):
    var input_dir = Vector3(Input.get_axis("left", "right"), 0, Input.get_axis("forward", "backward"))
    var direction = (transform.basis * input_dir).normalized()
    if direction:
        velocity.x = direction.x * SPEED
        velocity.z = direction.z * SPEED
    else:
        velocity.x = move_toward(velocity.x, 0, SPEED)
        velocity.z = move_toward(velocity.z, 0, SPEED)

    move_and_slide()
