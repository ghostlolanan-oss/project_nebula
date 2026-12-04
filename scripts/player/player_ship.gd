extends CharacterBody2D

@export var thrust_acceleration: float = 420.0
@export var rotation_speed: float = 3.0
@export var max_speed: float = 500.0
@export var drag: float = 0.985
@export var braking_strength: float = 4.0

func _input(event: InputEvent) -> void:
	var active_cam := get_viewport().get_camera_2d()
	if active_cam == null:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			active_cam.zoom = (active_cam.zoom * 1.15).clamp(Vector2(0.02, 0.02), Vector2(3.0, 3.0))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			active_cam.zoom = (active_cam.zoom * 0.85).clamp(Vector2(0.02, 0.02), Vector2(3.0, 3.0))



func _physics_process(delta: float) -> void:
	
	var active_cam := get_viewport().get_camera_2d()
	if active_cam:
		if Input.is_action_just_pressed("zoom_in"):
			active_cam.zoom = (active_cam.zoom * 1.2).clamp(Vector2(0.02, 0.02), Vector2(3.0, 3.0))
		if Input.is_action_just_pressed("zoom_out"):
			active_cam.zoom = (active_cam.zoom * 0.8).clamp(Vector2(0.02, 0.02), Vector2(3.0, 3.0))


	# Rotation
	var turn_input := Input.get_axis(
		"turn_left",
        "turn_right"
	)

	rotation += turn_input * rotation_speed * delta

	# Forward thrust
	if Input.is_action_pressed("thrust"):
		var direction := Vector2.UP.rotated(rotation)
		velocity += direction * thrust_acceleration * delta

	# Reverse thrust
	if Input.is_action_pressed("reverse_thrust"):
		var direction := Vector2.UP.rotated(rotation)
		velocity -= direction * thrust_acceleration * 0.6 * delta

	# Apply braking
	if Input.is_action_pressed("brake"):
		velocity = velocity.move_toward(
			Vector2.ZERO,
			braking_strength * 100.0 * delta
		)
	else:
		# Natural space drag
		velocity *= pow(drag, delta * 60.0)

	# Maximum speed
	velocity = velocity.limit_length(max_speed)

	# Movement
	move_and_slide()
