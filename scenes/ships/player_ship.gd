extends CharacterBody2D

@export var thrust_acceleration: float = 420.0
@export var strafe_acceleration: float = 340.0
@export var reverse_multiplier: float = 0.6
@export var turn_responsiveness: float = 12.0 # Higher = snappier mouse aim
@export var max_speed: float = 500.0
@export var drag: float = 0.985
@export var braking_strength: float = 4.0
@export var bank_speed: float = 6.0 # How fast the ship tilts into a strafe

@export var projectile_scene: PackedScene = preload("res://scenes/weapons/PlayerProjectile.tscn")

var cam: Camera2D
var ship_sprite: Sprite2D
var bank_blend: float = 0.0 # -1.0 (max left) to +1.0 (max right)

func _ready() -> void:
	# Find existing Camera2D child, or create one automatically so zoom works
	cam = get_node_or_null("Camera2D")
	if cam == null:
		cam = Camera2D.new()
		add_child(cam)
	cam.ignore_rotation = true # Keep camera upright while the ship aims at the mouse
	cam.enabled = true
	cam.make_current()

	# Auto-detect your 9-frame Sprite2D for banking animation
	ship_sprite = get_node_or_null("Sprite2D")



func _zoom_camera(factor: float) -> void:
	if cam == null:
		return
	if cam.has_method(&"step_zoom"):
		cam.step_zoom(1 if factor > 1.0 else -1)
	else:
		cam.zoom = (cam.zoom * factor).clamp(Vector2(0.25, 0.25), Vector2(3.0, 3.0))


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("zoom_in"):
		_zoom_camera(1.2)
	if Input.is_action_just_pressed("zoom_out"):
		_zoom_camera(0.8)

	# 1. Mouse Aiming (+PI/2 because the ship sprite faces Vector2.UP at rotation 0)
	var to_mouse := get_global_mouse_position() - global_position
	if to_mouse.length_squared() > 4.0:
		var target_angle := to_mouse.angle() + PI / 2.0
		rotation = lerp_angle(rotation, target_angle, 1.0 - exp(-turn_responsiveness * delta))

	# Local ship basis vectors
	var forward := Vector2.UP.rotated(rotation)
	var right := Vector2.RIGHT.rotated(rotation)

	# 2. Forward & Reverse Thrust (along where the ship is facing)
	if Input.is_action_pressed("thrust"):
		velocity += forward * thrust_acceleration * delta
	if Input.is_action_pressed("reverse_thrust"):
		velocity -= forward * thrust_acceleration * reverse_multiplier * delta

	# 3. Left & Right Strafe (perpendicular to where the ship is facing)
	var strafe_input := Input.get_axis("strafe_left", "strafe_right")
	if strafe_input != 0.0:
		velocity += right * strafe_input * strafe_acceleration * delta

	# Update 9-frame banking animation if using the strafe spritesheet
	_update_banking_animation(strafe_input, delta)

# 4. Braking & Drag
	var is_thrusting := (
		Input.is_action_pressed("thrust")
		or Input.is_action_pressed("reverse_thrust")
		or strafe_input != 0.0
	)
	if Input.is_action_pressed("brake"):
		velocity = velocity.move_toward(Vector2.ZERO, braking_strength * 100.0 * delta)
	else:
		velocity *= pow(drag, delta * 60.0)
		if not is_thrusting and velocity.length_squared() < 25.0: # < 5 px/sec
			velocity = velocity.move_toward(Vector2.ZERO, 40.0 * delta)
	
	# 5. Firing
	if Input.is_action_just_pressed("fire"):
		shoot()
	
	velocity = velocity.limit_length(max_speed)
	move_and_slide()
	


func _update_banking_animation(strafe_input: float, delta: float) -> void:
	bank_blend = move_toward(bank_blend, strafe_input, bank_speed * delta)
	if ship_sprite and ship_sprite.hframes == 9:
		ship_sprite.frame = clampi(roundi((bank_blend + 1.0) * 4.0), 0, 8)


func shoot() -> void:
	if projectile_scene == null:
		return

	var forward := -global_transform.y # PlayerShip faces Up (-Y)
	# If you have a Muzzle Marker2D, replace the line below with:
	# var spawn_pos := muzzle.global_position + forward * 14.0
	var spawn_pos := global_position + forward * 64.0

	var proj := projectile_scene.instantiate() as EnemyProjectile
	proj.shooter = self
	proj.direction = forward
	proj.rotation = forward.angle()

	get_tree().current_scene.add_child(proj)
	proj.global_position = spawn_pos
