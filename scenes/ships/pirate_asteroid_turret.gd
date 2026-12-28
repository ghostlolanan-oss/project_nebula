class_name PirateAsteroidTurret
extends StaticBody2D

signal turret_destroyed(turret: Node2D)

const DAMAGE_SHADER_PATH := "res://shaders/ship_damage_explosion.gdshader"
const ENEMY_HP_BAR_SCRIPT := preload("res://scenes/ui/enemy_health_bar.gd")

@export_group("Health & Combat")
@export var max_hp: float = 95.0
@export var projectile_scene: PackedScene = preload("res://scenes/weapons/EnemyProjectile.tscn")
@export var turn_speed: float = 2.4
@export var fire_range: float = 920.0
@export var fire_cooldown: float = 0.72
@export var aim_tolerance_deg: float = 12.0
@export var projectile_speed: float = 540.0
@export var projectile_damage: float = 11.0

@export_group("Explosion & Wreckage")
@export_range(0.25, 2.0, 0.05) var explosion_duration: float = 0.68
@export_range(4, 18, 1) var explosion_poof_count: int = 12
@export var base_debris_chunks: int = 5
@export var gun_debris_chunks: int = 4
@export var small_debris_count: int = 16
@export var death_blast_radius: float = 88.0
@export var death_explosion_duration: float = 0.74
@export var death_spark_count: int = 24
@export var death_light_energy: float = 4.2
@export var death_shake_strength: float = 4.0

@export_group("Visuals")
@export var sprite_tint: Color = Color(1.22, 1.24, 1.28, 1.0)
@export var recoil_flash_duration: float = 0.085
@export var recoil_recover_duration: float = 0.075

@onready var base_sprite: Sprite2D = $BaseSprite
@onready var gun_pivot: Node2D = $GunPivot
@onready var gun_sprite: Sprite2D = $GunPivot/GunSprite
@onready var muzzle_left: Marker2D = $GunPivot/MuzzleLeft
@onready var muzzle_right: Marker2D = $GunPivot/MuzzleRight

var current_hp: float = 95.0
var is_destroyed: bool = false
var host_asteroid: Node2D = null
var anchor_chunk_id: int = -1

var _target: Node2D = null
var _fire_timer: float = 0.4
var _next_barrel_left: bool = true
var _recoil_stage: int = 0 # 0 = idle, 1 = flash/recoil, 2 = recovery
var _recoil_timer: float = 0.0
var _hit_flash: float = 0.0
var _smoke_timer: float = 0.0
var _base_damage_mat: ShaderMaterial = null
var _gun_damage_mat: ShaderMaterial = null
var _explosion_light: PointLight2D = null
var _shattered: bool = false
var _hp_bar: Node2D = null


func _ready() -> void:
	current_hp = max_hp
	is_destroyed = false
	_shattered = false

	# Layer 4 (bit 8): PlayerProjectile hit layer (matches CapitalShipPart)
	# Mask 0: Never collides with parent Asteroid RigidBody2D
	collision_layer = 8
	collision_mask = 0
	z_index = 3

	add_to_group(&"enemies")
	add_to_group(&"pirate_turrets")

	_fire_timer = randf_range(0.35, fire_cooldown)

	if base_sprite != null:
		base_sprite.modulate = sprite_tint
		_base_damage_mat = _create_damage_material(base_sprite)
		ShipWreckage.warm_up_assets()
		ShipWreckage.warm_up_sprite(base_sprite)
	if gun_sprite != null:
		gun_sprite.modulate = sprite_tint
		gun_sprite.frame = 0
		_gun_damage_mat = _create_damage_material(gun_sprite)
		ShipWreckage.warm_up_sprite(gun_sprite)

	_hp_bar = ENEMY_HP_BAR_SCRIPT.attach_to(self, self, max_hp, Vector2(0.0, -42.0), &"hull", true)
	_acquire_player()


func bind_to_asteroid(p_asteroid: Node2D, p_chunk_id: int) -> void:
	host_asteroid = p_asteroid
	anchor_chunk_id = p_chunk_id


func _create_damage_material(spr: Sprite2D) -> ShaderMaterial:
	if spr == null or not ResourceLoader.exists(DAMAGE_SHADER_PATH):
		return null

	var mat := ShaderMaterial.new()
	mat.shader = load(DAMAGE_SHADER_PATH) as Shader
	var hf: int = maxi(spr.hframes, 1)
	var vf: int = maxi(spr.vframes, 1)
	mat.set_shader_parameter(&"hframes", float(hf))
	mat.set_shader_parameter(&"vframes", float(vf))

	var tex: Texture2D = spr.texture
	if tex is CanvasTexture:
		tex = (tex as CanvasTexture).diffuse_texture
	if tex != null:
		var fw: float = float(tex.get_width()) / float(hf)
		var fh: float = float(tex.get_height()) / float(vf)
		mat.set_shader_parameter(&"frame_size", Vector2(fw, fh))
	else:
		mat.set_shader_parameter(&"frame_size", Vector2(96.0, 96.0))

	mat.set_shader_parameter(&"health_ratio", 1.0)
	mat.set_shader_parameter(&"char_amount", 0.0)
	mat.set_shader_parameter(&"explosion_progress", 0.0)
	mat.set_shader_parameter(&"drift_burn", 0.0)
	mat.set_shader_parameter(&"seed", randf() * 99.0 + 1.0)
	mat.set_shader_parameter(&"explosion_poof_count", explosion_poof_count)
	mat.set_shader_parameter(&"explosion_poof_min_radius", 10.0)
	mat.set_shader_parameter(&"explosion_poof_max_radius", 26.0)
	mat.set_shader_parameter(&"fire_luminosity", 1.0)
	mat.set_shader_parameter(&"fire_glow_strength", 0.90)

	spr.material = mat
	return mat


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta * 8.0)
		var c: Color = sprite_tint.lerp(Color(1.85, 1.75, 1.65, 1.0), _hit_flash)
		if base_sprite != null:
			base_sprite.modulate = c
		if gun_sprite != null:
			gun_sprite.modulate = c

	if is_destroyed:
		return

	# Emit subtle pixel-art smoke puffs when damaged below 60% HP
	var hp_ratio: float = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if hp_ratio < 0.60:
		_smoke_timer -= delta
		if _smoke_timer <= 0.0:
			_smoke_timer = lerpf(0.14, 0.42, hp_ratio / 0.60)
			var root: Node = get_tree().current_scene
			if root != null:
				var off := Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
				var is_fire: bool = hp_ratio < 0.35 and randf() < 0.55
				ShipWreckage.spawn_rising_dither_particle(
					root,
					global_position + off,
					is_fire,
					randf_range(0.75, 1.15),
					Vector2.ZERO,
					0.95,
					8
				)


func _physics_process(delta: float) -> void:
	if is_destroyed:
		return

	_update_recoil_animation(delta)

	if _target == null or not is_instance_valid(_target):
		_acquire_player()
		if _target == null:
			return

	var to_player: Vector2 = _target.global_position - gun_pivot.global_position
	var dist: float = to_player.length()

	# Smooth 360-degree tracking in world space (automatically compensates for asteroid spin)
	if dist <= fire_range * 1.45 and dist > 4.0:
		var desired_global: float = to_player.angle() + PI * 0.5
		var diff: float = angle_difference(gun_pivot.global_rotation, desired_global)
		gun_pivot.global_rotation += clampf(diff, -turn_speed * delta, turn_speed * delta)

		_fire_timer -= delta
		var tol: float = deg_to_rad(aim_tolerance_deg)
		if _fire_timer <= 0.0 and dist <= fire_range and absf(diff) <= tol:
			_fire_timer = fire_cooldown
			_fire_next_barrel()


func _fire_next_barrel() -> void:
	if projectile_scene == null or gun_pivot == null:
		return

	var use_left: bool = _next_barrel_left
	_next_barrel_left = not _next_barrel_left

	var muzzle: Marker2D = muzzle_left if use_left else muzzle_right
	var spawn_pos: Vector2 = muzzle.global_position if muzzle != null else gun_pivot.global_position
	var fire_dir: Vector2 = -gun_pivot.global_transform.y.normalized()

	var proj := projectile_scene.instantiate() as EnemyProjectile
	if proj != null:
		proj.direction = fire_dir
		proj.speed = projectile_speed
		proj.damage = projectile_damage
		proj.rotation = fire_dir.angle()

		var proj_parent: Node = get_tree().current_scene
		if host_asteroid != null and is_instance_valid(host_asteroid) and host_asteroid.get_parent() != null:
			proj_parent = host_asteroid.get_parent()
		proj_parent.add_child(proj)

		var shooter_node: Node2D = host_asteroid if (host_asteroid != null and is_instance_valid(host_asteroid)) else self
		proj.launch(spawn_pos, fire_dir, shooter_node)

	if gun_sprite != null:
		gun_sprite.frame = 1 if use_left else 2
		_recoil_stage = 1
		_recoil_timer = recoil_flash_duration


func _update_recoil_animation(delta: float) -> void:
	if _recoil_stage == 0 or gun_sprite == null:
		return
	_recoil_timer -= delta
	if _recoil_timer > 0.0:
		return

	if _recoil_stage == 1:
		gun_sprite.frame = 3
		_recoil_stage = 2
		_recoil_timer = recoil_recover_duration
	else:
		gun_sprite.frame = 0
		_recoil_stage = 0


func take_damage(amount: float, _hit_global_pos: Vector2 = Vector2.ZERO) -> void:
	if is_destroyed or amount <= 0.0:
		return

	current_hp = maxf(0.0, current_hp - amount)
	_hit_flash = 1.0

	var hp_ratio: float = clampf(current_hp / maxf(max_hp, 1.0), 0.0, 1.0)
	if _base_damage_mat != null:
		_base_damage_mat.set_shader_parameter(&"health_ratio", hp_ratio)
	if _gun_damage_mat != null:
		_gun_damage_mat.set_shader_parameter(&"health_ratio", hp_ratio)
	if _hp_bar != null:
		_hp_bar.call(&"set_health", current_hp, max_hp, true)

	if current_hp <= 0.0:
		destroy_turret()


func _disable_hitboxes_safe() -> void:
	set_deferred(&"collision_layer", 0)
	set_deferred(&"collision_mask", 0)
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred(&"disabled", true)


func destroy_turret(instant: bool = false) -> void:
	if is_destroyed:
		return
	is_destroyed = true
	if _hp_bar != null:
		_hp_bar.call(&"hide_bar")
	_disable_hitboxes_safe()

	if is_in_group(&"enemies"):
		remove_from_group(&"enemies")
	if is_in_group(&"pirate_turrets"):
		remove_from_group(&"pirate_turrets")

	# Reset gun to neutral frame so explosion & wreckage slice the clean gun silhouette
	if gun_sprite != null:
		gun_sprite.frame = 0

	# Notify host asteroid & cluster immediately so the asteroid unlocks collision & damage!
	turret_destroyed.emit(self)

	if instant:
		call_deferred(&"_shatter_and_free")
		return

	# Defer spawning explosion light + starting shader explosion tween so it is 100% safe
	# even when take_damage() is invoked inside a physics body_entered callback!
	call_deferred(&"_play_explosion_sequence")


func _play_explosion_sequence() -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_shatter_and_free()


func _set_explosion_char(v: float) -> void:
	if is_instance_valid(_base_damage_mat):
		_base_damage_mat.set_shader_parameter(&"char_amount", v)
	if is_instance_valid(_gun_damage_mat):
		_gun_damage_mat.set_shader_parameter(&"char_amount", v)


func _set_explosion_progress(v: float) -> void:
	if is_instance_valid(_base_damage_mat):
		_base_damage_mat.set_shader_parameter(&"explosion_progress", v)
	if is_instance_valid(_gun_damage_mat):
		_gun_damage_mat.set_shader_parameter(&"explosion_progress", v)


func _spawn_explosion_light() -> void:
	if _explosion_light != null and is_instance_valid(_explosion_light):
		return
	_explosion_light = PointLight2D.new()
	_explosion_light.texture = ShipWreckage.get_fire_glow_light_texture()
	_explosion_light.color = Color(1.0, 0.56, 0.18, 1.0)
	_explosion_light.energy = 2.6
	_explosion_light.texture_scale = 2.4
	_explosion_light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(_explosion_light)

	var ltw := create_tween()
	ltw.tween_property(_explosion_light, "energy", 0.0, explosion_duration)


func _shatter_and_free() -> void:
	if _shattered:
		return
	_shattered = true

	var tree := get_tree()
	var fx_parent: Node = tree.current_scene if tree != null else null
	var inherit_vel: Vector2 = Vector2.ZERO
	if host_asteroid != null and is_instance_valid(host_asteroid) and host_asteroid is RigidBody2D:
		inherit_vel = (host_asteroid as RigidBody2D).linear_velocity

	if fx_parent != null and is_instance_valid(fx_parent):
		ShipWreckage.spawn_plasma_explosion(
			fx_parent,
			global_position,
			death_blast_radius,
			death_explosion_duration,
			death_spark_count,
			death_light_energy,
			death_shake_strength
		)
		if gun_sprite != null and is_instance_valid(gun_sprite):
			gun_sprite.frame = 0
			ShipWreckage.spawn_wreckage(
				fx_parent,
				gun_sprite,
				gun_pivot.global_position,
				gun_pivot.global_rotation,
				inherit_vel,
				gun_debris_chunks,
				maxi(small_debris_count / 2, 6)
			)
		if base_sprite != null and is_instance_valid(base_sprite):
			ShipWreckage.spawn_wreckage(
				fx_parent,
				base_sprite,
				global_position,
				global_rotation,
				inherit_vel,
				base_debris_chunks,
				maxi(small_debris_count / 2, 8)
			)

	visible = false
	queue_free()


func _acquire_player() -> void:
	var players := get_tree().get_nodes_in_group(&"player")
	if not players.is_empty():
		_target = players[0] as Node2D
		return
	var root := get_tree().current_scene
	if root != null:
		_target = root.find_child("PlayerShip", true, false) as Node2D
