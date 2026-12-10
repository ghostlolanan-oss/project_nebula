class_name SickleRaider
extends CharacterBody2D

signal destroyed(enemy: SickleRaider)

enum AIState { IDLE, PURSUE, STRAFE }

@export var projectile_scene: PackedScene
@export var max_health: float = 60.0

@export_group("Movement")
@export var max_speed: float = 240.0
@export var acceleration: float = 340.0
@export var drag: float = 1.6
@export var turn_speed: float = 3.2 # radians/sec

@export_group("Combat AI")
@export var detection_range: float = 1300.0
@export var engage_range: float = 520.0
@export var preferred_range: float = 340.0
@export var fire_cooldown: float = 1.15
@export var aim_tolerance_deg: float = 14.0
@export var projectile_speed_for_lead: float = 520.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var muzzle: Marker2D = $Muzzle

var health: float
var state: AIState = AIState.IDLE
var target: Node2D = null

var _fire_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_switch_timer: float = 2.5
var _bank_amount: float = 0.0 # -1.0 (left) to +1.0 (right) -> frames 0..8


func _ready() -> void:
	health = max_health
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("enemies")
	_strafe_dir = 1.0 if randf() > 0.5 else -1.0
	_find_player()
	if target == null:
		push_warning("SickleRaider: Could not find PlayerShip or any node in group 'player'.")

func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		_find_player()
		_apply_drag(delta)
		move_and_slide()
		return

	_fire_timer = maxf(_fire_timer - delta, 0.0)

	var to_target := target.global_position - global_position
	var dist := to_target.length()

	# State transitions
	match state:
		AIState.IDLE:
			if dist <= detection_range:
				state = AIState.PURSUE
		AIState.PURSUE:
			if dist <= engage_range:
				state = AIState.STRAFE
			elif dist > detection_range * 1.4:
				state = AIState.IDLE
		AIState.STRAFE:
			if dist > engage_range * 1.35:
				state = AIState.PURSUE

	var forward := -transform.y # Sprite faces Up (-Y)
	var right := transform.x
	var turn_delta := 0.0
	var desired_thrust := Vector2.ZERO

	if state != AIState.IDLE:
		# Aim with simple velocity lead prediction
		var aim_pos := _get_lead_aim_position(dist)
		var aim_dir := (aim_pos - global_position).normalized()
		# Up (-Y) is 0 rad when offset by +PI/2 from Godot's +X angle
		var target_rot := aim_dir.angle() + PI * 0.5
		var angle_diff := angle_difference(rotation, target_rot)
		turn_delta = clampf(angle_diff, -turn_speed * delta, turn_speed * delta)
		rotation += turn_delta

		if state == AIState.PURSUE:
			desired_thrust = forward
		elif state == AIState.STRAFE:
			_strafe_switch_timer -= delta
			if _strafe_switch_timer <= 0.0:
				_strafe_dir = -_strafe_dir
				_strafe_switch_timer = randf_range(2.2, 4.0)

			var radial_dir := to_target.normalized()
			var tangent_dir := Vector2(-radial_dir.y, radial_dir.x) * _strafe_dir
			var range_error := clampf((dist - preferred_range) / 140.0, -1.0, 1.0)
			desired_thrust = (tangent_dir * 0.85 + radial_dir * range_error * 0.65).normalized()

		# Fire when aligned with lead target
		if dist <= engage_range * 1.15 \
			and absf(rad_to_deg(angle_diff)) <= aim_tolerance_deg \
			and _fire_timer <= 0.0:
			_fire_projectile(aim_dir)

	if desired_thrust.length_squared() > 0.001:
		velocity += desired_thrust * acceleration * delta
	_apply_drag(delta)

	if velocity.length() > max_speed:
		velocity = velocity.normalized() * max_speed

	move_and_slide()
	_update_strafe_animation(right, turn_delta, delta)


func _get_lead_aim_position(dist: float) -> Vector2:
	var target_vel := Vector2.ZERO
	if target is CharacterBody2D:
		target_vel = target.velocity
	elif target is RigidBody2D:
		target_vel = target.linear_velocity
	var time_to_hit := dist / maxf(projectile_speed_for_lead, 1.0)
	return target.global_position + target_vel * clampf(time_to_hit, 0.0, 1.2)


func _fire_projectile(aim_dir: Vector2) -> void:
	if projectile_scene == null:
		return
	_fire_timer = fire_cooldown

	var proj := projectile_scene.instantiate() as EnemyProjectile
	proj.shooter = self
	proj.direction = aim_dir.normalized()
	proj.rotation = proj.direction.angle()

	get_tree().current_scene.add_child(proj)
	# Clear the sickle blade tip at (42, -46) so the 16 px bolt spawns cleanly in front
	proj.global_position = muzzle.global_position + proj.direction * 14.0


func _update_strafe_animation(right_axis: Vector2, turn_delta: float, delta: float) -> void:
	# Blend lateral velocity and turning into a -1..+1 banking value
	var lateral_ratio := clampf(velocity.dot(right_axis) / maxf(max_speed, 1.0), -1.0, 1.0)
	var turn_ratio := clampf(turn_delta / maxf(turn_speed * delta, 0.001), -1.0, 1.0)
	var desired_bank := clampf(lateral_ratio * 0.75 + turn_ratio * 0.45, -1.0, 1.0)

	_bank_amount = lerpf(_bank_amount, desired_bank, clampf(delta * 8.0, 0.0, 1.0))
	var frame_idx := roundi((_bank_amount * 0.5 + 0.5) * float(sprite.hframes - 1))
	sprite.frame = clampi(frame_idx, 0, sprite.hframes - 1)


func _apply_drag(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, velocity.length() * drag * delta)


func take_damage(amount: float) -> void:
	health -= amount
	# Brief warm hit flash
	var tween := create_tween()
	sprite.modulate = Color(1.8, 1.3, 1.0, 1.0)
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)

	if health <= 0.0:
		destroyed.emit(self)
		queue_free()


func _find_player() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		target = players[0] as Node2D
		return

	# Fallback if PlayerShip hasn't been added to the "player" group yet
	var root := get_tree().current_scene
	if root != null:
		target = root.find_child("PlayerShip", true, false) as Node2D
