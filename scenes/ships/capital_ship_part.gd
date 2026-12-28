class_name CapitalShipPart
extends StaticBody2D

signal part_damaged(part: CapitalShipPart, current_hp: float, max_hp: float)
signal part_detached(part: CapitalShipPart)
signal part_destroyed(part: CapitalShipPart)
signal hit_blocked_by_shield(part: CapitalShipPart)

const DAMAGE_SHADER_PATH := "res://shaders/ship_damage_explosion.gdshader"
const ENEMY_HP_BAR_SCRIPT := preload("res://scenes/ui/enemy_health_bar.gd")
# Attached: Layer 2 (Player & Asteroid solid collision) + Layer 4 (PlayerProjectile hits)
const LAYER_ATTACHED: int = 10
const MASK_ATTACHED: int = 3
# Detached: Layer 4 ONLY (NO collision with Player or Asteroids; still shootable for Stage 2 destroy)
const LAYER_DETACHED: int = 8

enum PartRole {
	CORE_BODY,
	THRUSTER,
	TURRET_BLOCK,
	SHIELD,
}

enum PartState {
	ATTACHED,
	DETACHED,
	DESTROYED,
}

@export var part_id: StringName = &"body"
@export var role: PartRole = PartRole.CORE_BODY
@export var max_hp: float = 160.0
@export var protected_by_shield: bool = false
@export var detach_on_destroy: bool = true

@export_group("Stage 1 - Detached State")
## Stage 2 HP ratio relative to max_hp once detached (shoot again to trigger explosion)
@export_range(0.15, 1.0, 0.05) var detached_hp_ratio: float = 0.45
## Darkening tint applied when a part detaches into Stage 1
@export var detached_darken_color: Color = Color(0.56, 0.54, 0.58, 1.0)
@export_range(0.0, 0.8, 0.02) var detached_char_amount: float = 0.28
## Chance that a Stage-1 detached part stays on fire (remainder billow rising white/gray smoke)
@export_range(0.0, 1.0, 0.05) var detached_fire_chance: float = 0.55
## Shader fire/smoke luminosity on Stage-1 detached parts (matches darkened hull for background look)
@export_range(0.35, 1.0, 0.02) var detached_fire_luminosity: float = 0.72
## Warm flickering PointLight2D glow energy emitted onto burning detached parts
@export_range(0.0, 2.5, 0.05) var detached_fire_light_energy: float = 1.05
@export var detach_kick_speed: float = 34.0
@export var detach_spin_max: float = 0.28
@export var detached_linear_drag: float = 36.0
@export var detached_angular_drag: float = 0.55
@export var stationary_linear_drag: float = 140.0

@export_group("Stage 2 - Explosion & Wreckage")
@export_range(0.25, 2.0, 0.05) var explosion_duration: float = 0.72
@export_range(4, 18, 1) var explosion_poof_count: int = 12
@export var debris_chunk_count: int = 7
@export var small_debris_count: int = 20
## <= 0.0 auto-scales plasma blast radius from the part's sprite size (92..168 px)
@export var death_blast_radius: float = 0.0
@export var death_explosion_duration: float = 0.88
@export var death_spark_count: int = 38
@export var death_light_energy: float = 5.6
@export var death_shake_strength: float = 7.0

var state: PartState = PartState.ATTACHED
var current_hp: float = 160.0
var stage_max_hp: float = 160.0
var is_detached: bool = false
var is_destroyed: bool = false

var _parent_ship: Node = null
var _sprite: Sprite2D = null
var _damage_mat: ShaderMaterial = null
var _hp_bar: Node2D = null
var _smoke_timer: float = 0.0
var _base_modulate: Color = Color.WHITE
var _hit_flash: float = 0.0

var _detach_velocity: Vector2 = Vector2.ZERO
var _detach_angular_vel: float = 0.0
var _detach_stationary: bool = false
var _detached_hazard: String = "none" # "fire" or "smoke" when in Stage 1 DETACHED
var _fire_light: PointLight2D = null
var _fire_light_phase: float = 0.0
var _pending_world_transform: Transform2D = Transform2D.IDENTITY
var _pending_reparent: bool = false

# Autonomous turret mode (e.g. Stepped Slab TurretBlockPart detached when thrusters break)
var _autonomous_turrets_active: bool = false
var _turret_pivots: Array[Node2D] = []
var _turret_timers: Array[float] = []
var _turret_projectile_scene: PackedScene = null
var _turret_turn_speed: float = 2.2
var _turret_fire_range: float = 880.0
var _turret_fire_cooldown: float = 1.25
var _turret_aim_tolerance_deg: float = 10.0
var _turret_projectile_speed: float = 520.0
var _turret_target: Node2D = null


func _ready() -> void:
	current_hp = max_hp
	stage_max_hp = max_hp
	state = PartState.ATTACHED
	is_detached = false
	is_destroyed = false

	# Solid collision with Player (mask 3) & Asteroids (mask 2) + PlayerProjectile (mask 10)
	collision_layer = LAYER_ATTACHED
	collision_mask = MASK_ATTACHED
	add_to_group(&"capital_ship_parts")

	_sprite = get_node_or_null("Sprite2D") as Sprite2D
	if _sprite != null:
		_base_modulate = _sprite.self_modulate
		_setup_damage_shader()
		# Pre-warm RGBA cache + smoke/debris sheets so Stage 2 shatter causes zero micro-lag
		ShipWreckage.warm_up_assets()
		ShipWreckage.warm_up_sprite(_sprite)
	_setup_hp_bar()


func setup_part(owner_ship: Node) -> void:
	_parent_ship = owner_ship
	if _hp_bar != null and state == PartState.ATTACHED:
		_hp_bar.call(&"set_style", _resolve_initial_bar_style())


func _setup_hp_bar() -> void:
	if _hp_bar != null:
		return
	var anchor: Node2D = get_node_or_null("CollisionShape2D") as Node2D
	if anchor == null:
		anchor = self
	_hp_bar = ENEMY_HP_BAR_SCRIPT.attach_to(
		self,
		anchor,
		stage_max_hp,
		Vector2(0.0, -18.0),
		_resolve_initial_bar_style(),
		true
	)


func _is_shield_currently_protecting() -> bool:
	return protected_by_shield and _parent_ship != null and is_instance_valid(_parent_ship) and _parent_ship.has_method(&"is_shield_intact") and bool(_parent_ship.call(&"is_shield_intact"))


func _resolve_initial_bar_style() -> StringName:
	if role == PartRole.SHIELD:
		return &"shield"
	if _is_shield_currently_protecting():
		return &"shielded_hull"
	return &"hull"


func is_attached() -> bool:
	return state == PartState.ATTACHED


func _setup_damage_shader() -> void:
	if _sprite == null or not ResourceLoader.exists(DAMAGE_SHADER_PATH):
		return
	_damage_mat = ShaderMaterial.new()
	_damage_mat.shader = load(DAMAGE_SHADER_PATH) as Shader
	_damage_mat.set_shader_parameter(&"hframes", 1.0)
	_damage_mat.set_shader_parameter(&"vframes", 1.0)

	var tex := _sprite.texture
	if tex is CanvasTexture:
		tex = (tex as CanvasTexture).diffuse_texture
	if tex != null:
		_damage_mat.set_shader_parameter(&"frame_size", Vector2(float(tex.get_width()), float(tex.get_height())))

	_damage_mat.set_shader_parameter(&"health_ratio", 1.0)
	_damage_mat.set_shader_parameter(&"char_amount", 0.0)
	_damage_mat.set_shader_parameter(&"explosion_progress", 0.0)
	_damage_mat.set_shader_parameter(&"drift_burn", 0.0)
	_damage_mat.set_shader_parameter(&"seed", randf() * 99.0 + 1.0)
	_damage_mat.set_shader_parameter(&"explosion_poof_count", explosion_poof_count)
	_damage_mat.set_shader_parameter(&"explosion_poof_min_radius", 12.0)
	_damage_mat.set_shader_parameter(&"explosion_poof_max_radius", 30.0)
	_damage_mat.set_shader_parameter(&"fire_luminosity", 1.0)
	_damage_mat.set_shader_parameter(&"fire_glow_strength", 0.85)
	_sprite.material = _damage_mat


func _process(delta: float) -> void:
	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 6.0, 0.0)
		if _sprite != null and not is_destroyed:
			_sprite.self_modulate = _base_modulate.lerp(Color(1.75, 1.35, 1.25, 1.0), _hit_flash)

	if is_instance_valid(_fire_light):
		if is_destroyed:
			_fire_light.energy = maxf(_fire_light.energy - delta * 4.5, 0.0)
			if _fire_light.energy <= 0.01:
				_fire_light.enabled = false
		else:
			var t_sec := float(Time.get_ticks_msec()) * 0.001
			var flick := 0.82 + 0.18 * sin(t_sec * 12.8 + _fire_light_phase) + 0.08 * sin(t_sec * 25.5 + _fire_light_phase * 1.7)
			_fire_light.energy = detached_fire_light_energy * flick

	if not is_destroyed:
		if _hp_bar != null and state == PartState.ATTACHED and protected_by_shield:
			_hp_bar.call(&"set_style", &"shielded_hull" if _is_shield_currently_protecting() else &"hull")
		var hp_ratio := clampf(current_hp / maxf(stage_max_hp, 1.0), 0.0, 1.0)
		if is_detached:
			_smoke_timer -= delta
			if _smoke_timer <= 0.0:
				if _detached_hazard == "fire":
					_smoke_timer = randf_range(0.09, 0.17)
					_emit_rising_hazard_particle(randf() < 0.45, randf_range(0.95, 1.35))
				else:
					_smoke_timer = randf_range(0.11, 0.22)
					_emit_rising_hazard_particle(false, randf_range(1.0, 1.45))
		elif hp_ratio < 0.55:
			_smoke_timer -= delta
			if _smoke_timer <= 0.0:
				_smoke_timer = lerpf(0.09, 0.24, hp_ratio / 0.55)
				var emit_fire := hp_ratio < 0.30 and randf() < 0.35
				_emit_rising_hazard_particle(emit_fire, randf_range(0.85, 1.25))


func _physics_process(delta: float) -> void:
	if state != PartState.DETACHED:
		return

	if _pending_reparent:
		# Hold world transform cleanly until deferred reparent completes at end of frame
		global_transform = _pending_world_transform
		return

	if _detach_stationary:
		_detach_velocity = _detach_velocity.move_toward(Vector2.ZERO, stationary_linear_drag * delta)
		_detach_angular_vel = move_toward(_detach_angular_vel, 0.0, 4.0 * delta)
	else:
		_detach_velocity = _detach_velocity.move_toward(Vector2.ZERO, detached_linear_drag * delta)
		_detach_angular_vel = move_toward(_detach_angular_vel, 0.0, detached_angular_drag * delta)

	if _detach_velocity.length_squared() > 0.04:
		global_position += _detach_velocity * delta
	else:
		_detach_velocity = Vector2.ZERO

	if absf(_detach_angular_vel) > 0.002:
		rotation += _detach_angular_vel * delta
	else:
		_detach_angular_vel = 0.0

	if _autonomous_turrets_active:
		_update_autonomous_turrets(delta)


func take_damage(amount: float, _hit_pos: Vector2 = Vector2.ZERO) -> void:
	if is_destroyed or amount <= 0.0:
		return

	# Stepped Slab shield gate only applies while attached
	if state == PartState.ATTACHED and protected_by_shield and _parent_ship != null and _parent_ship.has_method(&"is_shield_intact"):
		if _parent_ship.is_shield_intact():
			hit_blocked_by_shield.emit(self)
			return

	current_hp = maxf(current_hp - amount, 0.0)
	_hit_flash = 1.0
	var hp_ratio := clampf(current_hp / maxf(stage_max_hp, 1.0), 0.0, 1.0)
	if _damage_mat != null:
		var shader_hp := minf(hp_ratio, 0.28) if (is_detached and _detached_hazard == "fire") else hp_ratio
		_damage_mat.set_shader_parameter(&"health_ratio", shader_hp)

	if _hp_bar != null:
		_hp_bar.call(&"set_health", current_hp, stage_max_hp, true)
	part_damaged.emit(self, current_hp, stage_max_hp)

	if current_hp <= 0.0:
		if state == PartState.ATTACHED:
			# Stage 1: Detach & darken (loses player/asteroid collision)
			var base_vel := Vector2.ZERO
			if _parent_ship is CharacterBody2D:
				base_vel = (_parent_ship as CharacterBody2D).velocity
			var should_be_stationary: bool = (role == PartRole.THRUSTER) or (_parent_ship != null and int(_parent_ship.get("archetype")) == 2 and role == PartRole.CORE_BODY)
			detach_part(base_vel, should_be_stationary, false, false, {})
		elif state == PartState.DETACHED:
			# Stage 2: Destroy animation (cloud explosion + Voronoi wreckage)
			_destroy_part()


func flash_shield_deflect() -> void:
	_hit_flash = 0.90
	if _sprite != null and not is_destroyed:
		_sprite.self_modulate = Color(1.5, 1.9, 2.1, 1.0)
	if _hp_bar != null:
		_hp_bar.call(&"trigger_deflect_flash")


func disable_child_thrusters() -> void:
	for child in get_children():
		if child is ShipThruster:
			(child as ShipThruster).set_thruster_disabled(true)


## Transitions an attached part into Stage 1 (Detached):
## - Detaches to world space and darkens slightly
## - Disables collision with Player and Asteroids (Layer 4 only -> still shootable)
## - Turns off any child thruster animations/lights
## - Optionally keeps child turrets autonomously targeting & shooting the player
func detach_part(
	inherited_velocity: Vector2 = Vector2.ZERO,
	stationary: bool = false,
	keep_turrets_active: bool = false,
	preserve_remaining_hp: bool = false,
	turret_config: Dictionary = {}
) -> void:
	if state != PartState.ATTACHED:
		return

	state = PartState.DETACHED
	is_detached = true
	protected_by_shield = false
	_detach_stationary = stationary

	# Detached parts do NOT collide with Player or Asteroids, only receive PlayerProjectile hits
	collision_layer = LAYER_DETACHED
	collision_mask = 0
	constant_linear_velocity = Vector2.ZERO
	constant_angular_velocity = 0.0

	# Always shut down thruster flames & lights on detached parts
	disable_child_thrusters()

	# Stage 2 HP setup
	var min_detached_hp := maxf(max_hp * detached_hp_ratio, 30.0)
	if preserve_remaining_hp and current_hp > 0.0:
		stage_max_hp = maxf(current_hp, min_detached_hp)
		current_hp = stage_max_hp
	else:
		stage_max_hp = min_detached_hp
		current_hp = stage_max_hp

	# Stage 1 detached parts drop to background z_index so live ships & projectiles fly cleanly over them
	z_index = -1

	# Stage 1 detached parts are either visibly burning or billowing rising white/gray smoke
	_detached_hazard = "fire" if randf() < detached_fire_chance else "smoke"

	# Darken hull slightly so Stage 1 detached state reads unmistakably, and enable firelight mask bit
	_base_modulate = detached_darken_color
	if _sprite != null:
		_sprite.self_modulate = _base_modulate
		_sprite.light_mask = _sprite.light_mask | ShipWreckage.DESTROYED_FIRE_LIGHT_BIT
	if _damage_mat != null:
		_damage_mat.set_shader_parameter(&"health_ratio", 0.28 if _detached_hazard == "fire" else 1.0)
		_damage_mat.set_shader_parameter(&"char_amount", detached_char_amount)
		_damage_mat.set_shader_parameter(&"fire_luminosity", detached_fire_luminosity)
		_damage_mat.set_shader_parameter(&"fire_glow_strength", 1.05 if _detached_hazard == "fire" else 0.75)

	if _detached_hazard == "fire" and detached_fire_light_energy > 0.01:
		_spawn_detached_fire_light()

	# Configure child turrets (either autonomous targeting or powered-down dark)
	_configure_detached_turrets(keep_turrets_active, turret_config)

	# Compute initial drift / stationary velocity
	if stationary:
		_detach_velocity = inherited_velocity * 0.20
		_detach_angular_vel = 0.0
	else:
		var kick_dir := _compute_outward_kick_dir()
		_detach_velocity = inherited_velocity * 0.50 + kick_dir * detach_kick_speed
		_detach_angular_vel = randf_range(-detach_spin_max, detach_spin_max)

	# Burst a few crisp smoke puffs at the break seam
	for _i in 4:
		_emit_smoke_puff(true, randf_range(0.75, 1.15))

	# Safely reparent to world root at end of physics frame while preserving exact global transform
	_pending_world_transform = global_transform
	_pending_reparent = true
	call_deferred(&"_deferred_reparent_to_world")

	if _hp_bar != null:
		_hp_bar.call(&"set_style", &"detached")
		_hp_bar.call(&"set_health", current_hp, stage_max_hp, false)
	part_detached.emit(self)


func _compute_outward_kick_dir() -> Vector2:
	var col_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col_shape != null and col_shape.position.length_squared() > 4.0:
		return col_shape.position.rotated(global_rotation).normalized()
	return Vector2.RIGHT.rotated(randf() * TAU)


func _deferred_reparent_to_world() -> void:
	_pending_reparent = false
	if not is_instance_valid(self) or is_destroyed:
		return
	var world_root := get_tree().current_scene
	if world_root != null and get_parent() != world_root:
		reparent(world_root, true)
		global_transform = _pending_world_transform


func _configure_detached_turrets(keep_active: bool, cfg: Dictionary) -> void:
	_autonomous_turrets_active = keep_active
	_turret_pivots.clear()
	_turret_timers.clear()

	for child in get_children():
		if child is Node2D and (child.name.begins_with("TurretDorsal") or child.name.begins_with("TurretMain") or child.name.begins_with("TurretGun")):
			var turret := child as Node2D
			var t_spr := turret.get_node_or_null("Sprite2D") as Sprite2D
			if keep_active:
				_turret_pivots.append(turret)
				_turret_timers.append(randf_range(0.35, 0.9))
				# Keep active detached gun slightly brighter than darkened hull so player sees it's live
				if t_spr != null:
					t_spr.self_modulate = Color(0.92, 0.90, 0.92, 1.0)
			else:
				if t_spr != null:
					t_spr.self_modulate = detached_darken_color

	if keep_active:
		_turret_projectile_scene = cfg.get("projectile_scene", null) as PackedScene
		_turret_turn_speed = float(cfg.get("turn_speed", 2.2))
		_turret_fire_range = float(cfg.get("fire_range", 880.0))
		_turret_fire_cooldown = float(cfg.get("fire_cooldown", 1.2))
		_turret_aim_tolerance_deg = float(cfg.get("aim_tolerance_deg", 10.0))
		_turret_projectile_speed = float(cfg.get("projectile_speed", 520.0))
		_acquire_turret_target()


func _acquire_turret_target() -> void:
	var players := get_tree().get_nodes_in_group(&"player")
	if not players.is_empty():
		_turret_target = players[0] as Node2D
		return
	var root := get_tree().current_scene
	if root != null:
		_turret_target = root.find_child("PlayerShip", true, false) as Node2D


func _update_autonomous_turrets(delta: float) -> void:
	if _turret_pivots.is_empty():
		return
	if _turret_target == null or not is_instance_valid(_turret_target):
		_acquire_turret_target()
		if _turret_target == null:
			return

	var tol := deg_to_rad(_turret_aim_tolerance_deg)
	for i in range(_turret_pivots.size()):
		var turret := _turret_pivots[i]
		if not is_instance_valid(turret) or not turret.is_visible_in_tree():
			continue

		var to_player := _turret_target.global_position - turret.global_position
		var dist := to_player.length()
		var desired_global := to_player.angle() + PI * 0.5
		var diff := angle_difference(turret.global_rotation, desired_global)
		turret.global_rotation += clampf(diff, -_turret_turn_speed * delta, _turret_turn_speed * delta)

		_turret_timers[i] -= delta
		if _turret_timers[i] <= 0.0 and dist <= _turret_fire_range and absf(diff) <= tol:
			_turret_timers[i] = _turret_fire_cooldown
			_fire_autonomous_turret(turret)


func _fire_autonomous_turret(turret: Node2D) -> void:
	if _turret_projectile_scene == null:
		return
	var world_root := get_tree().current_scene
	if world_root == null:
		return

	var fire_dir := -turret.global_transform.y
	var muzzles: Array[Node2D] = []
	for child in turret.get_children():
		if child is Marker2D:
			muzzles.append(child as Marker2D)
	if muzzles.is_empty():
		muzzles.append(turret)

	for m in muzzles:
		var proj := _turret_projectile_scene.instantiate() as EnemyProjectile
		if proj == null:
			continue
		proj.shooter = self
		proj.direction = fire_dir
		proj.speed = _turret_projectile_speed
		proj.rotation = fire_dir.angle()
		world_root.add_child(proj)
		proj.global_position = m.global_position


func force_shatter_now() -> void:
	if is_destroyed:
		return
	state = PartState.DESTROYED
	is_destroyed = true
	_autonomous_turrets_active = false
	_disable_hitboxes()
	if _hp_bar != null:
		_hp_bar.call(&"hide_bar")
	_spawn_wreckage_and_hide()


func _disable_hitboxes() -> void:
	collision_layer = 0
	collision_mask = 0
	disable_child_thrusters()
	for child in get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred(&"disabled", true)


func _destroy_part() -> void:
	if is_destroyed:
		return
	state = PartState.DESTROYED
	is_destroyed = true
	_autonomous_turrets_active = false
	_disable_hitboxes()
	if _hp_bar != null:
		_hp_bar.call(&"hide_bar")

	# Hide any rotating turret mounted directly on this destroyed part
	for child in get_children():
		if child is Node2D and child.name.begins_with("Turret"):
			child.visible = false

	part_destroyed.emit(self)

	if not detach_on_destroy:
		_spawn_part_plasma_explosion()
		visible = false
		if get_tree() != null and get_parent() == get_tree().current_scene:
			queue_free()
		return

	_spawn_wreckage_and_hide()


func _compute_part_blast_radius() -> float:
	if death_blast_radius > 0.0:
		return death_blast_radius
	if _sprite != null and _sprite.texture != null:
		var tex: Texture2D = _sprite.texture
		if tex is CanvasTexture and (tex as CanvasTexture).diffuse_texture != null:
			tex = (tex as CanvasTexture).diffuse_texture
		var fw: float = float(tex.get_width()) / float(maxi(_sprite.hframes, 1)) * absf(_sprite.global_scale.x)
		var fh: float = float(tex.get_height()) / float(maxi(_sprite.vframes, 1)) * absf(_sprite.global_scale.y)
		var diag_r: float = maxf(fw, fh) * 0.78
		return clampf(diag_r, 92.0, 168.0)
	return 128.0


func _spawn_part_plasma_explosion() -> void:
	var fx_parent: Node = get_tree().current_scene if get_tree() != null else null
	if fx_parent == null:
		return
	var blast_pos: Vector2 = _sprite.global_position if _sprite != null else global_position
	ShipWreckage.spawn_plasma_explosion(
		fx_parent,
		blast_pos,
		_compute_part_blast_radius(),
		death_explosion_duration,
		death_spark_count,
		death_light_energy,
		death_shake_strength
	)


func _spawn_wreckage_and_hide() -> void:
	_spawn_part_plasma_explosion()
	var fx_parent: Node = get_tree().current_scene if get_tree() != null else null
	if _sprite != null and fx_parent != null:
		var base_vel := _detach_velocity
		if not is_detached and _parent_ship is CharacterBody2D:
			base_vel = (_parent_ship as CharacterBody2D).velocity
		ShipWreckage.spawn_wreckage(
			fx_parent,
			_sprite,
			_sprite.global_position,
			_sprite.global_rotation,
			base_vel,
			debris_chunk_count,
			small_debris_count
		)
	visible = false
	if is_detached:
		queue_free()


func _emit_smoke_puff(allow_fire: bool, puff_scale: float) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var offset := Vector2(randf_range(-28.0, 28.0), randf_range(-28.0, 28.0)).rotated(global_rotation)
	var drift := Vector2.RIGHT.rotated(randf() * TAU) * randf_range(16.0, 44.0)
	var col_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var origin := col_shape.global_position if col_shape != null else global_position
	ShipWreckage.spawn_dithered_smoke(root, origin + offset, drift, allow_fire and randf() < 0.4, puff_scale)


func _emit_rising_hazard_particle(is_fire: bool, p_scale: float) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var col_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var origin := col_shape.global_position if col_shape != null else global_position
	var spread := Vector2(26.0, 26.0)
	if col_shape != null and col_shape.shape is RectangleShape2D:
		spread = (col_shape.shape as RectangleShape2D).size * 0.34
	var offset := Vector2(randf_range(-spread.x, spread.x), randf_range(-spread.y, spread.y)).rotated(global_rotation)
	var base_vel := _detach_velocity
	if not is_detached and _parent_ship is CharacterBody2D:
		base_vel = (_parent_ship as CharacterBody2D).velocity
	var part_luma := clampf((detached_darken_color.r + detached_darken_color.g + detached_darken_color.b) / 3.0, 0.35, 0.85)
	var particle_lum := part_luma if is_detached else 0.94
	var particle_z := -1 if is_detached else (10 if is_fire else 9)
	ShipWreckage.spawn_rising_dither_particle(root, origin + offset, is_fire, p_scale, base_vel, particle_lum, particle_z)


func _spawn_detached_fire_light() -> void:
	if is_instance_valid(_fire_light):
		return
	_fire_light_phase = randf() * TAU
	var col_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var light_pos := col_shape.position if col_shape != null else Vector2.ZERO
	var span := 140.0
	if col_shape != null and col_shape.shape is RectangleShape2D:
		var sz := (col_shape.shape as RectangleShape2D).size
		span = maxf(sz.x, sz.y)

	_fire_light = PointLight2D.new()
	_fire_light.name = "DetachedFireGlow"
	_fire_light.texture = ShipWreckage.get_fire_glow_light_texture()
	_fire_light.color = Color(1.0, 0.46, 0.14, 1.0)
	_fire_light.blend_mode = Light2D.BLEND_MODE_ADD
	_fire_light.range_item_cull_mask = ShipWreckage.DESTROYED_FIRE_LIGHT_BIT
	_fire_light.texture_scale = clampf(span / 82.0, 1.25, 2.8)
	_fire_light.energy = detached_fire_light_energy
	_fire_light.position = light_pos
	add_child(_fire_light)
