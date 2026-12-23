extends CharacterBody2D

@export var thrust_acceleration: float = 420.0
@export var strafe_acceleration: float = 340.0
@export var reverse_multiplier: float = 0.6
@export var turn_responsiveness: float = 12.0 # Higher = snappier mouse aim
@export var max_speed: float = 500.0
@export var drag: float = 0.985
@export var braking_strength: float = 4.0
@export var bank_speed: float = 6.0 # How fast the ship tilts into a strafe

@export_group("Planet Area Tinting")
@export_range(0.0, 1.0, 0.02) var planet_tint_max_blend: float = 0.60
@export_range(0.5, 1.8, 0.05) var planet_tint_brightness: float = 0.90
@export_range(1.0, 20.0, 0.5) var planet_tint_smooth_speed: float = 6.5

@export_group("Weapon Recoil & Camera Shake")
@export var recoil_return_speed: float = 16.0
@export var recoil_max_visual_kick: float = 9.0
@export var camera_shake_decay: float = 18.0
## Allows weapon kickback to momentarily push the ship slightly past normal thrust cap
@export var recoil_overcap_bonus: float = 140.0

var cam: Camera2D
var ship_sprite: Sprite2D
var weapon_mount: PlayerWeaponMount
var bank_blend: float = 0.0 # -1.0 (max left) to +1.0 (max right)

var _base_hull_tint: Color = Color.WHITE
var _base_sprite_pos: Vector2 = Vector2.ZERO
var _recoil_visual_y: float = 0.0
var _recoil_tremor: Vector2 = Vector2.ZERO
var _shake_strength: float = 0.0


func _ready() -> void:
	add_to_group(&"player")

	cam = get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		cam = Camera2D.new()
		add_child(cam)
	cam.ignore_rotation = true
	cam.enabled = true
	cam.make_current()

	ship_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if ship_sprite != null:
		_base_hull_tint = ship_sprite.self_modulate
		_base_sprite_pos = ship_sprite.position

	weapon_mount = get_node_or_null("WeaponMount") as PlayerWeaponMount
	if weapon_mount == null:
		weapon_mount = PlayerWeaponMount.new()
		weapon_mount.name = "WeaponMount"
		add_child(weapon_mount)


func set_planet_tint(tint_color: Color, strength: float, delta: float = 0.016) -> void:
	if ship_sprite == null:
		return
	var blend: float = clampf(strength, 0.0, planet_tint_max_blend)
	var target_tint := Color(
		tint_color.r * planet_tint_brightness,
		tint_color.g * planet_tint_brightness,
		tint_color.b * planet_tint_brightness,
		_base_hull_tint.a
	)
	var target: Color = _base_hull_tint.lerp(target_tint, blend)
	var step: float = 1.0 - exp(-planet_tint_smooth_speed * maxf(delta, 0.001))
	ship_sprite.self_modulate = ship_sprite.self_modulate.lerp(target, step)


func apply_recoil(impulse: float, visual_kick_px: float = 3.5, shake: float = 2.0) -> void:
	var forward := Vector2.UP.rotated(rotation)
	velocity -= forward * impulse
	_recoil_visual_y = minf(_recoil_visual_y + visual_kick_px, recoil_max_visual_kick)
	add_camera_shake(shake)


func apply_continuous_recoil(force_per_sec: float, tremor_px: float, shake: float, delta: float) -> void:
	var forward := Vector2.UP.rotated(rotation)
	velocity -= forward * force_per_sec * delta
	_recoil_visual_y = lerpf(_recoil_visual_y, clampf(tremor_px * 2.2, 1.0, recoil_max_visual_kick), 1.0 - exp(-22.0 * delta))
	_recoil_tremor = Vector2(randf_range(-tremor_px, tremor_px), randf_range(-tremor_px * 0.5, tremor_px * 0.5))
	_shake_strength = maxf(_shake_strength, shake)


func add_camera_shake(amount: float) -> void:
	_shake_strength = minf(_shake_strength + amount, 14.0)


func _zoom_camera(factor: float) -> void:
	if cam == null:
		return
	if cam.has_method(&"step_zoom"):
		cam.step_zoom(1 if factor > 1.0 else -1)
	else:
		cam.zoom = (cam.zoom * factor).clamp(Vector2(0.25, 0.25), Vector2(3.0, 3.0))


func _is_ui_blocking_fire() -> bool:
	var root := get_tree().current_scene
	if root != null:
		var pda := root.get_node_or_null("HUD/GamePDA")
		if pda != null and pda.has_method(&"is_pda_open") and pda.is_pda_open():
			return true
		var mm := root.get_node_or_null("HUD/MinimapDisplay")
		if mm != null and mm.has_method(&"is_expanded") and mm.is_expanded():
			return true
	return false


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

	var forward := Vector2.UP.rotated(rotation)
	var right := Vector2.RIGHT.rotated(rotation)

	# 2. Forward & Reverse Thrust
	if Input.is_action_pressed("thrust"):
		velocity += forward * thrust_acceleration * delta
	if Input.is_action_pressed("reverse_thrust"):
		velocity -= forward * thrust_acceleration * reverse_multiplier * delta

	# 3. Left & Right Strafe
	var strafe_input := Input.get_axis("strafe_left", "strafe_right")
	if strafe_input != 0.0:
		velocity += right * strafe_input * strafe_acceleration * delta

	_update_banking_animation(strafe_input, delta)

	# 4. Braking & Drag (Note: LMB fires without braking; Spacebar still brakes if pressed)
	var is_thrusting := (
		Input.is_action_pressed("thrust")
		or Input.is_action_pressed("reverse_thrust")
		or strafe_input != 0.0
	)
	if Input.is_action_pressed("brake") and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		velocity = velocity.move_toward(Vector2.ZERO, braking_strength * 100.0 * delta)
	else:
		velocity *= pow(drag, delta * 60.0)
		if not is_thrusting and velocity.length_squared() < 25.0:
			velocity = velocity.move_toward(Vector2.ZERO, 40.0 * delta)

	# 5. Weapons (Plasma Cannon / Plasma Nuke / Plasma Laser)
	if weapon_mount != null:
		weapon_mount.tick_weapon(
			delta,
			Input.is_action_pressed("fire"),
			Input.is_action_just_pressed("fire"),
			Input.is_action_just_released("fire"),
			_is_ui_blocking_fire()
		)

	# 6. Recoil visual spring recovery & camera shake
	_update_recoil_and_shake(delta)

	var effective_cap := max_speed + (recoil_overcap_bonus if _recoil_visual_y > 0.5 else 0.0)
	velocity = velocity.limit_length(effective_cap)
	move_and_slide()


func _update_recoil_and_shake(delta: float) -> void:
	_recoil_visual_y = lerpf(_recoil_visual_y, 0.0, 1.0 - exp(-recoil_return_speed * delta))
	if _recoil_visual_y < 0.05:
		_recoil_visual_y = 0.0

	if ship_sprite != null:
		# Local +Y is backward on the ship sprite
		ship_sprite.position = _base_sprite_pos + Vector2(0.0, _recoil_visual_y) + _recoil_tremor
	_recoil_tremor = Vector2.ZERO

	if cam != null:
		if _shake_strength > 0.08:
			cam.offset = Vector2(
				randf_range(-_shake_strength, _shake_strength),
				randf_range(-_shake_strength, _shake_strength)
			)
			_shake_strength = maxf(_shake_strength - camera_shake_decay * delta, 0.0)
		else:
			_shake_strength = 0.0
			cam.offset = Vector2.ZERO


func _update_banking_animation(strafe_input: float, delta: float) -> void:
	bank_blend = move_toward(bank_blend, strafe_input, bank_speed * delta)
	if ship_sprite and ship_sprite.hframes == 9:
		ship_sprite.frame = clampi(roundi((bank_blend + 1.0) * 4.0), 0, 8)
