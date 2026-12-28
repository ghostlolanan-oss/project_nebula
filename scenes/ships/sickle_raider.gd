class_name SickleRaider
extends CharacterBody2D

signal destroyed(enemy: SickleRaider)

const DAMAGE_SHADER_PATH := "res://shaders/ship_damage_explosion.gdshader"
const ENEMY_HP_BAR_SCRIPT := preload("res://scenes/ui/enemy_health_bar.gd")

enum AIState { IDLE, PURSUE, STRAFE, DYING }

@export var projectile_scene: PackedScene
@export var max_health: float = 60.0

@export_group("Movement")
@export var max_speed: float = 240.0
@export var acceleration: float = 340.0
@export var drag: float = 1.6
@export var turn_speed: float = 3.2

@export_group("Combat AI")
@export var detection_range: float = 1300.0
@export var engage_range: float = 520.0
@export var preferred_range: float = 340.0
@export var fire_cooldown: float = 1.15
@export var aim_tolerance_deg: float = 14.0
@export var projectile_speed_for_lead: float = 520.0

@export_group("Explosion Controls")
@export_range(0.2, 2.0, 0.05) var explosion_duration: float = 0.65
@export_range(3, 18, 1) var explosion_poof_count: int = 12
@export_range(6.0, 28.0, 1.0) var explosion_poof_min_radius: float = 11.0
@export_range(12.0, 44.0, 1.0) var explosion_poof_max_radius: float = 26.0
@export_range(3, 5, 1) var explosion_cloud_lobes: int = 4
## 0.0 = all clouds pop at once, 0.7 = cascading chain reaction across hull
@export_range(0.0, 0.72, 0.02) var explosion_stagger: float = 0.52
## Higher = punchier cloud expansion
@export_range(1.0, 4.5, 0.1) var explosion_expand_speed: float = 2.6
## Point in each poof's life (0.25..0.80) when fire shifts to dark billowing smoke
@export_range(0.25, 0.80, 0.02) var explosion_smoke_phase: float = 0.54
## 0.0 = solid cel bands, 1.0 = heavy 4x4 Bayer dithering
@export_range(0.0, 1.0, 0.05) var explosion_dither_amount: float = 0.75

@export_group("Death Variants & Debris")
@export_range(0.0, 1.0, 0.05) var drift_death_chance: float = 0.25
@export_range(0.0, 1.0, 0.05) var extended_death_chance: float = 0.25
@export var drift_min_speed: float = 115.0
@export var drift_distance_min: float = 140.0
@export var drift_distance_max: float = 230.0
@export var debris_chunk_count: int = 5
@export var small_debris_count: int = 20

@export_group("Plasma Death Explosion")
@export var death_blast_radius: float = 128.0
@export var death_explosion_duration: float = 0.86
@export var death_spark_count: int = 36
@export var death_light_energy: float = 5.4
@export var death_shake_strength: float = 6.2

@onready var sprite: Sprite2D = $Sprite2D
@onready var muzzle: Marker2D = $Muzzle

var health: float
var state: AIState = AIState.IDLE
var target: Node2D = null

var _fire_timer: float = 0.0
var _strafe_dir: float = 1.0
var _strafe_switch_timer: float = 2.5
var _bank_amount: float = 0.0

var _damage_mat: ShaderMaterial = null
var _hp_bar: Node2D = null
var _is_dying: bool = false
var _death_phase: String = ""
var _locked_velocity: Vector2 = Vector2.ZERO
var _death_spin: float = 0.0
var _drift_traveled: float = 0.0
var _drift_target_dist: float = 180.0
var _smoke_emit_timer: float = 0.0
var _next_after_explode: String = "breakup"
var _death_light: PointLight2D = null


func _ready() -> void:
	health = max_health
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("enemies")
	_strafe_dir = 1.0 if randf() > 0.5 else -1.0
	_setup_damage_shader()
	_hp_bar = ENEMY_HP_BAR_SCRIPT.attach_to(self, self, max_health, Vector2(0.0, -68.0), &"hull", true)
	_find_player()


func _setup_damage_shader() -> void:
	if not is_instance_valid(sprite) or not ResourceLoader.exists(DAMAGE_SHADER_PATH):
		return

	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = load(DAMAGE_SHADER_PATH) as Shader
	_damage_mat.set_shader_parameter("hframes", float(maxi(sprite.hframes, 1)))
	_damage_mat.set_shader_parameter("vframes", float(maxi(sprite.vframes, 1)))

	var tex := sprite.texture
	if tex is CanvasTexture:
		tex = (tex as CanvasTexture).diffuse_texture
	if tex != null:
		var fw := float(tex.get_width()) / float(maxi(sprite.hframes, 1))
		var fh := float(tex.get_height()) / float(maxi(sprite.vframes, 1))
		_damage_mat.set_shader_parameter("frame_size", Vector2(fw, fh))

	_damage_mat.set_shader_parameter("health_ratio", 1.0)
	_damage_mat.set_shader_parameter("char_amount", 0.0)
	_damage_mat.set_shader_parameter("explosion_progress", 0.0)
	_damage_mat.set_shader_parameter("drift_burn", 0.0)
	_damage_mat.set_shader_parameter("seed", randf() * 99.0 + 1.0)
	_sync_explosion_uniforms()
	sprite.material = _damage_mat


func _sync_explosion_uniforms() -> void:
	if _damage_mat == null:
		return
	_damage_mat.set_shader_parameter("explosion_poof_count", explosion_poof_count)
	_damage_mat.set_shader_parameter("explosion_poof_min_radius", explosion_poof_min_radius)
	_damage_mat.set_shader_parameter("explosion_poof_max_radius", explosion_poof_max_radius)
	_damage_mat.set_shader_parameter("explosion_cloud_lobes", explosion_cloud_lobes)
	_damage_mat.set_shader_parameter("explosion_stagger", explosion_stagger)
	_damage_mat.set_shader_parameter("explosion_expand_speed", explosion_expand_speed)
	_damage_mat.set_shader_parameter("explosion_smoke_phase", explosion_smoke_phase)
	_damage_mat.set_shader_parameter("explosion_dither_amount", explosion_dither_amount)


func _physics_process(delta: float) -> void:
	if _is_dying:
		_process_death(delta)
		return

	if not is_instance_valid(target):
		_find_player()
		_apply_drag(delta)
		move_and_slide()
		return

	_fire_timer = maxf(_fire_timer - delta, 0.0)

	# Trailing dithered smoke puffs when hull is heavily damaged
	var hp_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if hp_ratio < 0.55:
		_smoke_emit_timer -= delta
		if _smoke_emit_timer <= 0.0:
			_smoke_emit_timer = lerpf(0.08, 0.26, hp_ratio / 0.55)
			_emit_hull_smoke(false, randf_range(0.65, 0.95))

	var to_target := target.global_position - global_position
	var dist := to_target.length()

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

	var forward := -transform.y
	var right := transform.x
	var turn_delta := 0.0
	var desired_thrust := Vector2.ZERO

	if state != AIState.IDLE:
		var aim_pos := _get_lead_aim_position(dist)
		var aim_dir := (aim_pos - global_position).normalized()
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
	proj.global_position = muzzle.global_position + proj.direction * 14.0


func _update_strafe_animation(right_axis: Vector2, turn_delta: float, delta: float) -> void:
	var lateral_ratio := clampf(velocity.dot(right_axis) / maxf(max_speed, 1.0), -1.0, 1.0)
	var turn_ratio := clampf(turn_delta / maxf(turn_speed * delta, 0.001), -1.0, 1.0)
	var desired_bank := clampf(lateral_ratio * 0.75 + turn_ratio * 0.45, -1.0, 1.0)

	_bank_amount = lerpf(_bank_amount, desired_bank, clampf(delta * 8.0, 0.0, 1.0))
	var frame_idx := roundi((_bank_amount * 0.5 + 0.5) * float(sprite.hframes - 1))
	sprite.frame = clampi(frame_idx, 0, sprite.hframes - 1)


func _apply_drag(delta: float) -> void:
	velocity = velocity.move_toward(Vector2.ZERO, velocity.length() * drag * delta)


func take_damage(amount: float) -> void:
	if _is_dying:
		return

	health = maxf(health - amount, 0.0)
	var hp_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)

	if _damage_mat != null:
		_damage_mat.set_shader_parameter("health_ratio", hp_ratio)
	if _hp_bar != null:
		_hp_bar.call(&"set_health", health, max_health, true)

	var tween := create_tween()
	sprite.modulate = Color(1.7, 1.25, 1.0, 1.0)
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)

	if health <= 0.0:
		_begin_death_sequence()


# ------------------------------------------------------------------------------
# DEATH ANIMATION STATE MACHINE
# ------------------------------------------------------------------------------
func _begin_death_sequence() -> void:
	_is_dying = true
	state = AIState.DYING
	if _hp_bar != null:
		_hp_bar.call(&"hide_bar")
	destroyed.emit(self)

	if is_in_group("enemies"):
		remove_from_group("enemies")
	collision_layer = 0
	collision_mask = 0
	for child in find_children("*", "CollisionShape2D", true, false):
		(child as CollisionShape2D).set_deferred("disabled", true)
	for child in find_children("*", "CollisionPolygon2D", true, false):
		(child as CollisionPolygon2D).set_deferred("disabled", true)

	_locked_velocity = velocity
	if _locked_velocity.length() < drift_min_speed:
		var dir := velocity.normalized() if velocity.length_squared() > 4.0 else -transform.y
		_locked_velocity = dir * drift_min_speed
	_death_spin = randf_range(-0.9, 0.9)
	_drift_traveled = 0.0
	_drift_target_dist = randf_range(drift_distance_min, drift_distance_max)

	var roll := randf()
	if roll < drift_death_chance:
		_start_drift_phase()
	elif roll < drift_death_chance + extended_death_chance:
		_next_after_explode = "drift"
		_start_explosion_phase(explosion_duration * 0.65, false)
	else:
		_next_after_explode = "breakup"
		_shatter_into_debris()


func _start_drift_phase() -> void:
	_death_phase = "drifting"
	_drift_traveled = 0.0

	if _damage_mat != null:
		_damage_mat.set_shader_parameter("explosion_progress", 0.0)
		_damage_mat.set_shader_parameter("drift_burn", 1.0)
		var char_tween := create_tween()
		char_tween.tween_method(_set_damage_char, 0.35, 0.92, 0.22)


func _start_explosion_phase(duration: float, is_final: bool) -> void:
	if is_final:
		_shatter_into_debris()
		return

	_death_phase = "exploding"
	_spawn_or_flare_death_light(duration)

	if _damage_mat != null:
		_sync_explosion_uniforms()
		_damage_mat.set_shader_parameter("seed", randf() * 99.0 + 1.0)
		var tween := create_tween().set_parallel(true)
		tween.tween_method(_set_damage_char, 0.25, 0.95, duration * 0.45)
		tween.tween_method(_set_damage_explosion_progress, 0.002, 1.0, duration).set_trans(Tween.TRANS_LINEAR)
		tween.finished.connect(_on_nonfinal_explosion_finished)
	else:
		_start_drift_phase()


func _set_damage_char(v: float) -> void:
	if is_instance_valid(_damage_mat):
		_damage_mat.set_shader_parameter("char_amount", v)


func _set_damage_explosion_progress(v: float) -> void:
	if is_instance_valid(_damage_mat):
		_damage_mat.set_shader_parameter("explosion_progress", v)


func _on_nonfinal_explosion_finished() -> void:
	if not is_instance_valid(self):
		return
	if _next_after_explode == "breakup":
		_shatter_into_debris()
	else:
		_next_after_explode = "breakup"
		_start_drift_phase()


func _process_death(delta: float) -> void:
	var step := _locked_velocity * delta
	global_position += step
	rotation += _death_spin * delta

	_smoke_emit_timer -= delta
	if _smoke_emit_timer <= 0.0:
		var is_drifting := (_death_phase == "drifting")
		_smoke_emit_timer = randf_range(0.045, 0.085) if is_drifting else randf_range(0.06, 0.11)
		_emit_hull_smoke(true, randf_range(0.95, 1.35))
		if is_drifting:
			_emit_hull_smoke(false, randf_range(1.0, 1.45))

	if _death_phase == "drifting":
		_drift_traveled += step.length()
		if _drift_traveled >= _drift_target_dist:
			_shatter_into_debris()


func _emit_hull_smoke(allow_fire: bool, puff_scale: float = 1.0) -> void:
	var offset := Vector2(randf_range(-26.0, 26.0), randf_range(-26.0, 26.0)).rotated(rotation)
	var puff_vel := -_locked_velocity * 0.25 + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(15.0, 50.0)
	var is_fire := allow_fire and randf() < 0.40
	ShipWreckage.spawn_dithered_smoke(get_tree().current_scene, global_position + offset, puff_vel, is_fire, puff_scale)


func _spawn_or_flare_death_light(duration: float) -> void:
	if not is_instance_valid(_death_light):
		_death_light = PointLight2D.new()
		_death_light.texture = EnemyProjectile._get_radial_light_texture()
		_death_light.color = Color(1.0, 0.62, 0.16, 1.0)
		_death_light.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(_death_light)

	_death_light.energy = 3.6
	_death_light.texture_scale = 2.6
	var lt := create_tween().set_parallel(true)
	lt.tween_property(_death_light, "energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	lt.tween_property(_death_light, "texture_scale", 3.6, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _shatter_into_debris() -> void:
	if _death_phase == "shattered":
		return
	_death_phase = "shattered"
	var fx_parent: Node = get_tree().current_scene if get_tree() != null else null
	if fx_parent != null:
		ShipWreckage.spawn_plasma_explosion(
			fx_parent,
			global_position,
			death_blast_radius,
			death_explosion_duration,
			death_spark_count,
			death_light_energy,
			death_shake_strength
		)
		ShipWreckage.spawn_wreckage(
			fx_parent,
			sprite,
			global_position,
			global_rotation,
			_locked_velocity,
			debris_chunk_count,
			small_debris_count
		)
	queue_free()


func _find_player() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		target = players[0] as Node2D
		return

	var root := get_tree().current_scene
	if root != null:
		target = root.find_child("PlayerShip", true, false) as Node2D
