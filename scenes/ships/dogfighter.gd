class_name Dogfighter
extends CharacterBody2D

signal destroyed(enemy: Dogfighter)

const DAMAGE_SHADER_PATH := "res://shaders/ship_damage_explosion.gdshader"
const ENEMY_HP_BAR_SCRIPT := preload("res://scenes/ui/enemy_health_bar.gd")

enum AIState { IDLE, ATTACK_RUN, FLY_PAST, LOOP_AROUND, DYING }
enum WeaponMode { STRAIGHT_BURST, RAIL_LASER_BEAM, PLASMA_LASER_BEAM, AOE_CANNON }

@export var projectile_scene: PackedScene
@export var max_health: float = 80.0

@export_group("Dogfighter Flight")
## Base player max_speed is 500.0 -> 575.0 is +15% faster
@export var max_speed: float = 575.0
@export var attack_speed: float = 555.0
@export var fly_past_speed: float = 580.0
@export var loop_speed: float = 460.0
## Automatically scales speeds relative to player's max_speed (1.15 = +15% faster)
@export var sync_speed_to_player: bool = true
@export var player_speed_multiplier: float = 1.15
@export var throttle_responsiveness: float = 4.6
## Higher = tighter nose-driven plane flight; lower = more space drift
@export var lateral_grip: float = 5.8
@export var turn_speed: float = 3.4
## Turn rate used while carving each wide Figure-8 loop lobe
@export var loop_turn_speed: float = 1.32

@export_group("Figure-8 Attack Pathing")
## Detects player well beyond the 2X minimap range (12,000 px)
@export var detection_range: float = 18000.0
## Distance to player at which the dogfighter breaks into FLY_PAST
@export var intercept_distance: float = 225.0
## Distance past the player before banking into the next Figure-8 loop lobe (~2,500-4,000 px total span)
@export var breakaway_distance: float = 1020.0
@export var fly_past_max_time: float = 2.05
## Minimum sweep angle (degrees) carved before aligning back onto the player
@export_range(90.0, 210.0, 5.0) var loop_min_sweep_deg: float = 140.0
## Nose alignment angle (degrees) to transition from LOOP_AROUND back to ATTACK_RUN
@export_range(10.0, 45.0, 1.0) var reengage_angle_deg: float = 24.0
## Slight lateral offset on close approach so the fighter streaks cleanly past the hull
@export var pass_side_clearance: float = 68.0
## Keep at 0.0 so dogfighters never collide or push off each other
@export var separation_radius: float = 0.0
@export var separation_weight: float = 0.0

@export_group("Weapons (Straight Dogfighter Guns)")
@export var fire_range: float = 980.0
@export var aim_tolerance_deg: float = 12.0
## Low prediction (0.0 = pure direct pursuit, 1.0 = full Sickle Raider lead)
@export_range(0.0, 1.0, 0.02) var lead_prediction_factor: float = 0.16
@export var projectile_speed_for_lead: float = 1480.0
@export var fire_cooldown: float = 0.85
@export_range(1, 6, 1) var burst_count: int = 3
@export_range(0.05, 0.5, 0.01) var burst_interval: float = 0.11
## Limit each attack pass to `volleys_per_attack_run` volleys while targeted on the player
@export var one_burst_per_attack_run: bool = true
@export_range(1, 4, 1) var volleys_per_attack_run: int = 1
## True = fire all wing muzzles simultaneously; False = alternate left/right muzzles
@export var fire_paired_muzzles: bool = false
@export var weapon_mode: WeaponMode = WeaponMode.STRAIGHT_BURST
## Physics mask hit by enemy beam & AoE weapons (3 = Layer 1 Player + Layer 2 Asteroid)
@export_flags_2d_physics var enemy_weapon_hit_mask: int = 3

@export_group("Laser Beam Weapons (Laser Variants)")
@export var beam_scene: PackedScene
@export var beam_charge_duration: float = 0.48
@export var beam_fire_duration: float = 0.28
@export var beam_cooldown_duration: float = 0.18
@export var beam_damage_per_tick: float = 6.5
@export var beam_half_width: float = 6.0
@export var beam_max_length: float = 1050.0
@export_range(0.45, 1.0, 0.05) var beam_charge_speed_mult: float = 0.72

@export_group("AoE Cannon Weapons (Bomber Variants)")
@export var aoe_projectile_speed: float = 450.0
@export var aoe_blast_radius: float = 98.0
@export var aoe_center_damage: float = 20.0
@export var aoe_edge_damage_ratio: float = 0.45
@export var aoe_blast_knockback: float = 200.0
@export var aoe_explosion_duration: float = 0.72
@export var aoe_min_range: float = 220.0
@export var aoe_max_range: float = 680.0

@export_group("Crimson Thrusters")
@export var tint_thrusters_red: bool = true
@export var thruster_core_color: Color = Color("#fff2d6")
@export var thruster_inner_color: Color = Color("#ff7a38")
@export var thruster_mid_color: Color = Color("#e82c2c")
@export var thruster_outer_color: Color = Color("#6e0e18")

@export_group("Explosion Controls")
@export_range(0.2, 2.0, 0.05) var explosion_duration: float = 0.58
@export_range(3, 18, 1) var explosion_poof_count: int = 10
@export_range(6.0, 28.0, 1.0) var explosion_poof_min_radius: float = 9.0
@export_range(12.0, 44.0, 1.0) var explosion_poof_max_radius: float = 21.0
@export_range(3, 5, 1) var explosion_cloud_lobes: int = 4
@export_range(0.0, 0.72, 0.02) var explosion_stagger: float = 0.48
@export_range(1.0, 4.5, 0.1) var explosion_expand_speed: float = 2.8
@export_range(0.25, 0.80, 0.02) var explosion_smoke_phase: float = 0.52
@export_range(0.0, 1.0, 0.05) var explosion_dither_amount: float = 0.75

@export_group("Death Variants & Debris")
@export_range(0.0, 1.0, 0.05) var drift_death_chance: float = 0.25
@export_range(0.0, 1.0, 0.05) var extended_death_chance: float = 0.20
@export var drift_min_speed: float = 160.0
@export var drift_distance_min: float = 140.0
@export var drift_distance_max: float = 240.0
@export var debris_chunk_count: int = 5
@export var small_debris_count: int = 16

@export_group("Plasma Death Explosion")
@export var death_blast_radius: float = 96.0
@export var death_explosion_duration: float = 0.78
@export var death_spark_count: int = 28
@export var death_light_energy: float = 4.6
@export var death_shake_strength: float = 4.5

@onready var sprite: Sprite2D = $Sprite2D

var health: float
var state: AIState = AIState.IDLE
var target: Node2D = null

var _muzzles: Array[Marker2D] = []
var _muzzle_index: int = 0

var _fire_timer: float = 0.0
var _burst_remaining: int = 0
var _burst_timer: float = 0.0
var _burst_started_this_run: bool = false
var _volleys_fired_this_run: int = 0
var _mounted_beam: Node2D = null
var _was_beam_busy: bool = false
var _beam_trajectory_locked: bool = false
var _locked_beam_rotation: float = 0.0

var _loop_side: float = 1.0
var _pass_heading: Vector2 = Vector2.UP
var _state_timer: float = 0.0
var _loop_angle_accum: float = 0.0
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
	# Non-solid ghost physics: zero physical collision with player, asteroids, or other ships.
	# Layer 4 (bit value 8) still receives hits from PlayerProjectile (collision_mask = 10 = 2 | 8).
	collision_layer = 8
	collision_mask = 0
	add_to_group("enemies")
	_loop_side = 1.0 if randf() > 0.5 else -1.0
	_collect_muzzles()
	_setup_mounted_beam()
	_setup_damage_shader()
	_hp_bar = ENEMY_HP_BAR_SCRIPT.attach_to(self, self, max_health, Vector2(0.0, -44.0), &"hull", true)
	if tint_thrusters_red:
		call_deferred(&"_apply_red_thruster_palette")
	_find_player()
	_sync_speeds_with_player()


func _sync_speeds_with_player() -> void:
	if not sync_speed_to_player or not is_instance_valid(target):
		return
	var p_spd_var: Variant = target.get("max_speed")
	if p_spd_var == null:
		return
	var player_base_speed := float(p_spd_var)
	if player_base_speed <= 1.0:
		return
	var target_top := player_base_speed * player_speed_multiplier
	var prev_max := maxf(max_speed, 1.0)
	var ratio := target_top / prev_max
	max_speed = target_top
	attack_speed *= ratio
	fly_past_speed *= ratio
	loop_speed *= ratio


func _collect_muzzles() -> void:
	_muzzles.clear()
	for child in get_children():
		if child is Marker2D and child.name.begins_with("Muzzle"):
			_muzzles.append(child as Marker2D)


func _apply_red_thruster_palette() -> void:
	for child in get_children():
		if child is ShipThruster:
			var thr := child as ShipThruster
			thr.light_color = Color(1.0, 0.28, 0.20, 1.0)
			var glow := thr.get_node_or_null("EngineGlow") as PointLight2D
			if glow != null:
				glow.color = thr.light_color
			var canvas := thr.get_node_or_null("ThrusterCanvas") as ColorRect
			if canvas != null and canvas.material is ShaderMaterial:
				var mat := canvas.material as ShaderMaterial
				mat.set_shader_parameter(&"col_core", thruster_core_color)
				mat.set_shader_parameter(&"col_neon_cyan", thruster_inner_color)
				mat.set_shader_parameter(&"col_neon_blue", thruster_mid_color)
				mat.set_shader_parameter(&"col_deep_blue", thruster_outer_color)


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
		_sync_speeds_with_player()
		velocity = velocity.move_toward(Vector2.ZERO, 120.0 * delta)
		_advance_non_colliding(delta)
		return

	var beam_busy_now: bool = _is_beam_busy()
	if _was_beam_busy and not beam_busy_now:
		_fire_timer = fire_cooldown
		_beam_trajectory_locked = false
	elif not beam_busy_now:
		_beam_trajectory_locked = false
	_was_beam_busy = beam_busy_now
	if not beam_busy_now:
		_fire_timer = maxf(_fire_timer - delta, 0.0)
	_state_timer += delta

	var hp_ratio := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if hp_ratio < 0.55:
		_smoke_emit_timer -= delta
		if _smoke_emit_timer <= 0.0:
			_smoke_emit_timer = lerpf(0.08, 0.25, hp_ratio / 0.55)
			_emit_hull_smoke(false, randf_range(0.55, 0.85))

	var to_target := target.global_position - global_position
	var dist := to_target.length()
	var dir_to_target := to_target / maxf(dist, 0.001)

	var desired_speed := 0.0
	var turn_delta := 0.0
	var sep_steer := _compute_wingman_separation()

	match state:
		AIState.IDLE:
			if dist <= detection_range:
				state = AIState.ATTACK_RUN
				_state_timer = 0.0
				_burst_started_this_run = false
				_volleys_fired_this_run = 0
				_burst_remaining = 0
			desired_speed = 0.0

		AIState.ATTACK_RUN:
			if dist > detection_range * 1.65:
				state = AIState.IDLE
				_state_timer = 0.0
			else:
				var aim_pos := _get_low_lead_aim_position(dist)
				if dist < intercept_distance * 2.2:
					var side_perp := Vector2(-dir_to_target.y, dir_to_target.x) * _loop_side
					aim_pos += side_perp * pass_side_clearance

				if _beam_trajectory_locked:
					rotation = _locked_beam_rotation
					turn_delta = 0.0
				else:
					var steer_dir := ((aim_pos - global_position).normalized() + sep_steer * 0.45).normalized()
					var target_rot := steer_dir.angle() + PI * 0.5
					var angle_diff := angle_difference(rotation, target_rot)
					turn_delta = clampf(angle_diff, -turn_speed * delta, turn_speed * delta)
					rotation += turn_delta
				desired_speed = attack_speed * beam_charge_speed_mult if beam_busy_now else attack_speed

				# Fire up to `volleys_per_attack_run` volleys per loop while targeted on player
				var max_volleys: int = maxi(volleys_per_attack_run, 1)
				var can_start_volley: bool = (not one_burst_per_attack_run) or (_volleys_fired_this_run < max_volleys)
				if can_start_volley and _is_targeted_on_player(dist, dir_to_target):
					if _is_beam_weapon():
						if not beam_busy_now and _fire_timer <= 0.0:
							_volleys_fired_this_run += 1
							_burst_started_this_run = true
							_trigger_mounted_beam()
					elif _burst_remaining <= 0 and _fire_timer <= 0.0:
						_volleys_fired_this_run += 1
						_burst_started_this_run = true
						_burst_remaining = maxi(burst_count, 1)
						_burst_timer = 0.0

				# Intercept / overshoot trigger -> streak past the player off-screen!
				var new_fwd := -transform.y
				var passed_player := (dir_to_target.dot(new_fwd) < 0.08) and (dist < intercept_distance * 1.8)
				if dist <= intercept_distance or passed_player:
					state = AIState.FLY_PAST
					_state_timer = 0.0
					_burst_remaining = 0
					_pass_heading = new_fwd
					_cancel_charging_beam_only()

		AIState.FLY_PAST:
			# Streak straight past the player out to breakaway_distance before looping
			if _beam_trajectory_locked:
				rotation = _locked_beam_rotation
				turn_delta = 0.0
				desired_speed = attack_speed * beam_charge_speed_mult
			else:
				var fly_dir := (_pass_heading + sep_steer * 0.25).normalized()
				var target_rot := fly_dir.angle() + PI * 0.5
				var angle_diff := angle_difference(rotation, target_rot)
				turn_delta = clampf(angle_diff, -turn_speed * 0.55 * delta, turn_speed * 0.55 * delta)
				rotation += turn_delta
				desired_speed = fly_past_speed

			var new_fwd := -transform.y
			var cleared_behind := (dist >= breakaway_distance) and (dir_to_target.dot(new_fwd) < -0.20)
			if cleared_behind or _state_timer >= fly_past_max_time:
				state = AIState.LOOP_AROUND
				_state_timer = 0.0
				_loop_angle_accum = 0.0
				# Alternate left / right loop every pass -> wide Figure-8 (~2,500-4,000 px span)
				_loop_side = -_loop_side

		AIState.LOOP_AROUND:
			# Carve a wide sweeping banked turn in _loop_side direction, then crash back in
			var target_rot := dir_to_target.angle() + PI * 0.5
			var angle_diff := angle_difference(rotation, target_rot)
			var min_sweep_rad := deg_to_rad(loop_min_sweep_deg)

			if _beam_trajectory_locked:
				rotation = _locked_beam_rotation
				turn_delta = 0.0
				desired_speed = attack_speed * beam_charge_speed_mult
			else:
				if _loop_angle_accum < min_sweep_rad:
					turn_delta = _loop_side * loop_turn_speed * delta
				else:
					turn_delta = clampf(angle_diff, -turn_speed * 0.90 * delta, turn_speed * 0.90 * delta)

				rotation += turn_delta
				_loop_angle_accum += absf(turn_delta)
				desired_speed = loop_speed

			if (_loop_angle_accum >= min_sweep_rad and absf(angle_diff) <= deg_to_rad(reengage_angle_deg)) \
				or _state_timer >= 5.0:
				state = AIState.ATTACK_RUN
				_state_timer = 0.0
				_burst_started_this_run = false
				_volleys_fired_this_run = 0
				_burst_remaining = 0

	_process_burst_fire(delta, dist, dir_to_target)

	var fwd_axis := -transform.y
	var right_axis := transform.x
	if state == AIState.IDLE:
		velocity = velocity.move_toward(Vector2.ZERO, 160.0 * delta)
	else:
		var fwd_spd := velocity.dot(fwd_axis)
		var lat_spd := velocity.dot(right_axis)
		var accel_step := 1.0 - exp(-throttle_responsiveness * delta)
		fwd_spd = lerpf(fwd_spd, minf(desired_speed, max_speed), accel_step)
		if _beam_trajectory_locked:
			lat_spd = 0.0
		else:
			lat_spd *= exp(-lateral_grip * delta)
		velocity = fwd_axis * fwd_spd + right_axis * lat_spd
		if velocity.length() > max_speed:
			velocity = velocity.normalized() * max_speed

	_advance_non_colliding(delta)
	_update_banking_animation(right_axis, turn_delta, delta)


func _advance_non_colliding(delta: float) -> void:
	# Pure non-colliding flight: never bumps, snags, or pushes players, asteroids, or other ships
	global_position += velocity * delta


func _get_low_lead_aim_position(dist: float) -> Vector2:
	if lead_prediction_factor <= 0.001:
		return target.global_position
	var target_vel := Vector2.ZERO
	if target is CharacterBody2D:
		target_vel = (target as CharacterBody2D).velocity
	elif target is RigidBody2D:
		target_vel = (target as RigidBody2D).linear_velocity
	var time_to_hit := clampf(dist / maxf(projectile_speed_for_lead, 1.0), 0.0, 0.70)
	return target.global_position + target_vel * time_to_hit * lead_prediction_factor


func _compute_wingman_separation() -> Vector2:
	if separation_radius <= 1.0 or separation_weight <= 0.0:
		return Vector2.ZERO
	var push := Vector2.ZERO
	var r_sq := separation_radius * separation_radius
	for node in get_tree().get_nodes_in_group("enemies"):
		if node == self or not (node is Node2D):
			continue
		var diff := global_position - (node as Node2D).global_position
		var d_sq := diff.length_squared()
		if d_sq > 0.01 and d_sq < r_sq:
			var d := sqrt(d_sq)
			push += (diff / d) * (1.0 - d / separation_radius)
	if push.length_squared() > 0.001:
		return push.limit_length(1.0) * separation_weight
	return Vector2.ZERO


func _is_targeted_on_player(dist: float, dir_to_target: Vector2) -> bool:
	if dist > fire_range or dist <= intercept_distance * 0.70:
		return false
	var nose_err_deg := absf(rad_to_deg(angle_difference(rotation, dir_to_target.angle() + PI * 0.5)))
	return nose_err_deg <= aim_tolerance_deg


func _process_burst_fire(delta: float, dist: float, dir_to_target: Vector2) -> void:
	if _burst_remaining <= 0 or state != AIState.ATTACK_RUN:
		return
	# Cancel remaining pulses if the player dodges out of the firing arc
	if not _is_targeted_on_player(dist, dir_to_target):
		_burst_remaining = 0
		_fire_timer = fire_cooldown
		return

	_burst_timer -= delta
	if _burst_timer > 0.0:
		return

	_fire_straight_shot()
	_burst_remaining -= 1
	if _burst_remaining > 0:
		_burst_timer = burst_interval
	else:
		_fire_timer = fire_cooldown


func _fire_straight_shot() -> void:
	if projectile_scene == null:
		return
	var forward := -global_transform.y

	if _muzzles.is_empty():
		_spawn_projectile_at(global_position + forward * 30.0, forward)
		return

	if fire_paired_muzzles:
		for mz in _muzzles:
			_spawn_projectile_at(mz.global_position + forward * 10.0, forward)
	else:
		var mz := _muzzles[_muzzle_index % _muzzles.size()]
		_muzzle_index = (_muzzle_index + 1) % _muzzles.size()
		_spawn_projectile_at(mz.global_position + forward * 10.0, forward)


func _spawn_projectile_at(spawn_pos: Vector2, dir: Vector2) -> void:
	var proj := projectile_scene.instantiate() as Node2D
	if proj == null:
		return
	var fire_dir := dir.normalized()
	var ship_fwd_spd := maxf(velocity.dot(fire_dir), 0.0)

	if proj is BurstLaserProjectile:
		var bl := proj as BurstLaserProjectile
		bl.shooter = self
		bl.direction = fire_dir
		bl.rotation = fire_dir.angle()
		bl.speed = maxf(bl.speed, ship_fwd_spd + bl.min_speed_above_shooter)
		get_tree().current_scene.add_child(bl)
		bl.global_position = spawn_pos
	elif proj is PlasmaNukeProjectile:
		var pn := proj as PlasmaNukeProjectile
		pn.speed = aoe_projectile_speed
		pn.blast_radius = aoe_blast_radius
		pn.center_damage = aoe_center_damage
		pn.edge_damage_ratio = aoe_edge_damage_ratio
		pn.blast_knockback = aoe_blast_knockback
		pn.explosion_duration = aoe_explosion_duration
		pn.hit_mask = enemy_weapon_hit_mask
		pn.max_travel_distance = _compute_aoe_travel_distance(spawn_pos)
		get_tree().current_scene.add_child(pn)
		pn.launch(spawn_pos, fire_dir, self)
	elif proj is MagNukeProjectile:
		var mn := proj as MagNukeProjectile
		mn.speed = aoe_projectile_speed
		mn.blast_radius = aoe_blast_radius
		mn.center_damage = aoe_center_damage
		mn.edge_damage_ratio = aoe_edge_damage_ratio
		mn.blast_knockback = aoe_blast_knockback
		mn.explosion_duration = aoe_explosion_duration
		mn.hit_mask = enemy_weapon_hit_mask
		mn.max_travel_distance = _compute_aoe_travel_distance(spawn_pos)
		get_tree().current_scene.add_child(mn)
		mn.launch(spawn_pos, fire_dir, self)
	elif proj is EnemyProjectile:
		var ep := proj as EnemyProjectile
		ep.shooter = self
		ep.direction = fire_dir
		ep.rotation = fire_dir.angle()
		get_tree().current_scene.add_child(ep)
		ep.global_position = spawn_pos
	else:
		get_tree().current_scene.add_child(proj)
		if proj.has_method(&"launch"):
			proj.launch(spawn_pos, fire_dir, self)
		else:
			proj.global_position = spawn_pos
			proj.rotation = fire_dir.angle()


func _update_banking_animation(right_axis: Vector2, turn_delta: float, delta: float) -> void:
	if sprite == null or sprite.hframes <= 1:
		return
	var max_step := maxf(loop_turn_speed * delta, 0.0001)
	var turn_ratio := clampf(turn_delta / max_step, -1.0, 1.0)
	var lateral_ratio := clampf(velocity.dot(right_axis) / maxf(max_speed, 1.0), -1.0, 1.0)
	var desired_bank := clampf(turn_ratio * 0.92 + lateral_ratio * 0.25, -1.0, 1.0)

	_bank_amount = lerpf(_bank_amount, desired_bank, clampf(delta * 9.0, 0.0, 1.0))
	var frame_idx := roundi((_bank_amount * 0.5 + 0.5) * float(sprite.hframes - 1))
	sprite.frame = clampi(frame_idx, 0, sprite.hframes - 1)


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
	sprite.modulate = Color(1.75, 1.20, 1.0, 1.0)
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.12)

	if health <= 0.0:
		_begin_death_sequence()


# ------------------------------------------------------------------------------
# DEATH ANIMATION STATE MACHINE
# ------------------------------------------------------------------------------
func _begin_death_sequence() -> void:
	_is_dying = true
	state = AIState.DYING
	_burst_remaining = 0
	_abort_mounted_beam()
	if _hp_bar != null:
		_hp_bar.call(&"hide_bar")
	destroyed.emit(self)

	for child in get_children():
		if child is ShipThruster:
			child.visible = false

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
	_death_spin = randf_range(-1.4, 1.4)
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
		_emit_hull_smoke(true, randf_range(0.85, 1.25))
		if is_drifting:
			_emit_hull_smoke(false, randf_range(0.9, 1.35))

	if _death_phase == "drifting":
		_drift_traveled += step.length()
		if _drift_traveled >= _drift_target_dist:
			_shatter_into_debris()


func _emit_hull_smoke(allow_fire: bool, puff_scale: float = 1.0) -> void:
	var offset := Vector2(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0)).rotated(rotation)
	var puff_vel := -_locked_velocity * 0.25 + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(15.0, 48.0)
	var is_fire := allow_fire and randf() < 0.42
	ShipWreckage.spawn_dithered_smoke(get_tree().current_scene, global_position + offset, puff_vel, is_fire, puff_scale)


func _spawn_or_flare_death_light(duration: float) -> void:
	if not is_instance_valid(_death_light):
		_death_light = PointLight2D.new()
		_death_light.texture = EnemyProjectile._get_radial_light_texture()
		_death_light.color = Color(1.0, 0.56, 0.16, 1.0)
		_death_light.blend_mode = Light2D.BLEND_MODE_ADD
		add_child(_death_light)

	_death_light.energy = 3.2
	_death_light.texture_scale = 2.2
	var lt := create_tween().set_parallel(true)
	lt.tween_property(_death_light, "energy", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	lt.tween_property(_death_light, "texture_scale", 3.1, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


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
# ------------------------------------------------------------------------------
# BEAM & AOE CANNON HELPERS (LASER & BOMBER ENEMY VARIANTS)
# ------------------------------------------------------------------------------
func _is_beam_weapon() -> bool:
	return weapon_mode == WeaponMode.RAIL_LASER_BEAM or weapon_mode == WeaponMode.PLASMA_LASER_BEAM


func _setup_mounted_beam() -> void:
	if not _is_beam_weapon() or beam_scene == null:
		return

	var parent_mount: Node2D = _muzzles[0] if not _muzzles.is_empty() else self
	var inst := beam_scene.instantiate() as Node2D
	if inst == null:
		return

	inst.name = "MountedEnemyBeam"
	inst.position = Vector2.ZERO if parent_mount != self else Vector2(0.0, -24.0)
	inst.z_index = 12

	if inst is RailgunBeam:
		var rb := inst as RailgunBeam
		rb.auto_free_on_finish = false
		rb.charge_duration = beam_charge_duration
		rb.aim_lock_ratio = 0.74
		rb.fire_duration = beam_fire_duration
		rb.cooldown_duration = beam_cooldown_duration
		rb.barrel_length = 8.0
		rb.max_beam_length = beam_max_length
		rb.canvas_width = 96.0
		rb.beam_half_width = beam_half_width
		rb.beam_hit_half_width = maxf(beam_half_width - 1.0, 4.0)
		rb.damage_per_tick = beam_damage_per_tick
		rb.hit_collision_mask = enemy_weapon_hit_mask
		rb.telegraph_start_offset = 28.0
		rb.knockback_impulse = 110.0
	elif inst is PlasmaLaserBeam:
		var plb := inst as PlasmaLaserBeam
		plb.charge_duration = beam_charge_duration
		plb.fire_duration = beam_fire_duration
		plb.fade_duration = 0.14
		plb.charge_arc_deg = 44.0
		plb.telegraph_length = 560.0
		plb.max_beam_length = beam_max_length
		plb.canvas_width = 56.0
		plb.beam_half_width = beam_half_width
		plb.damage_per_tick = beam_damage_per_tick
		plb.hit_mask = enemy_weapon_hit_mask
		plb.charge_ready.connect(_on_plasma_beam_charge_ready)

	parent_mount.add_child(inst)
	_mounted_beam = inst


func _trigger_mounted_beam() -> void:
	if _mounted_beam == null or not is_instance_valid(_mounted_beam):
		return
	# Lock ship heading & beam trajectory the instant the shot is aimed — zero tracking after trigger
	_locked_beam_rotation = rotation
	_beam_trajectory_locked = true
	var fwd_dir := -transform.y
	velocity = fwd_dir * maxf(velocity.dot(fwd_dir), 0.0)
	if _mounted_beam is RailgunBeam:
		(_mounted_beam as RailgunBeam).start_charge(self)
	elif _mounted_beam is PlasmaLaserBeam:
		(_mounted_beam as PlasmaLaserBeam).begin_charge(self)


func _on_plasma_beam_charge_ready() -> void:
	if _is_dying or _mounted_beam == null or not is_instance_valid(_mounted_beam):
		return
	if _mounted_beam is PlasmaLaserBeam:
		(_mounted_beam as PlasmaLaserBeam).release_fire()


func _is_beam_busy() -> bool:
	if _mounted_beam == null or not is_instance_valid(_mounted_beam):
		return false
	if _mounted_beam is RailgunBeam:
		return (_mounted_beam as RailgunBeam).is_active()
	if _mounted_beam is PlasmaLaserBeam:
		return (_mounted_beam as PlasmaLaserBeam).is_busy()
	return false


func _is_beam_aim_locked() -> bool:
	return _beam_trajectory_locked


func _cancel_charging_beam_only() -> void:
	if _mounted_beam == null or not is_instance_valid(_mounted_beam):
		return
	if _mounted_beam is RailgunBeam:
		var rb := _mounted_beam as RailgunBeam
		if rb.is_charging():
			rb.abort(true)
			_beam_trajectory_locked = false
	elif _mounted_beam is PlasmaLaserBeam:
		var plb := _mounted_beam as PlasmaLaserBeam
		if not plb.is_firing():
			plb.cancel_charge()
			_beam_trajectory_locked = false


func _abort_mounted_beam() -> void:
	_beam_trajectory_locked = false
	if _mounted_beam == null or not is_instance_valid(_mounted_beam):
		return
	if _mounted_beam is RailgunBeam:
		(_mounted_beam as RailgunBeam).abort(true)
	elif _mounted_beam is PlasmaLaserBeam:
		var plb := _mounted_beam as PlasmaLaserBeam
		plb.cancel_charge()
		plb.visible = false
		plb.set_physics_process(false)


func _compute_aoe_travel_distance(spawn_pos: Vector2) -> float:
	if not is_instance_valid(target):
		return (aoe_min_range + aoe_max_range) * 0.5
	var raw_dist: float = spawn_pos.distance_to(target.global_position)
	var aim_pt: Vector2 = _get_low_lead_aim_position(raw_dist)
	return clampf(spawn_pos.distance_to(aim_pt), aoe_min_range, aoe_max_range)
