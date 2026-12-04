extends CharacterBody2D

@export var thrust_acceleration: float = 420.0
@export var rotation_speed: float = 3.0
@export var max_speed: float = 500.0
@export var drag: float = 0.985
@export var braking_strength: float = 4.0
const PROJECTILE_SCENE = preload("res://Projectile.tscn")

var cam: Camera2D

func _ready() -> void:
	# Find existing Camera2D child, or create one automatically so zoom NEVER fails
	cam = get_node_or_null("Camera2D")
	if cam == null:
		cam = Camera2D.new()
		add_child(cam)
	cam.enabled = true
	cam.make_current()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(0.85)

func _zoom_camera(factor: float) -> void:
	if cam:
		cam.zoom = (cam.zoom * factor).clamp(Vector2(0.02, 0.02), Vector2(3.0, 3.0))
		print("Zoom: ", cam.zoom)

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("zoom_in"):
		_zoom_camera(1.2)
	if Input.is_action_just_pressed("zoom_out"):
		_zoom_camera(0.8)

	# Rotation
	var turn_input := Input.get_axis("turn_left", "turn_right")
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
		velocity = velocity.move_toward(Vector2.ZERO, braking_strength * 100.0 * delta)
		
	if Input.is_action_just_pressed("fire"):
		shoot()
	else:
		velocity *= pow(drag, delta * 60.0)

	velocity = velocity.limit_length(max_speed)
	move_and_slide()
	
func shoot() -> void:
	var projectile = PROJECTILE_SCENE.instantiate()

	var direction := Vector2.UP.rotated(rotation)

	get_tree().current_scene.add_child(projectile)

	projectile.global_position = global_position + direction * 35.0
	projectile.direction = direction
