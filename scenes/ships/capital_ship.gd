class_name CapitalShip
extends CharacterBody2D

signal ship_destroyed(ship: CapitalShip)
## Iron Hammer Siege weapon hooks
signal railgun_fire_requested(ship: CapitalShip, muzzle_pos: Vector2, aim_dir: Vector2)
signal side_missile_requested(ship: CapitalShip, muzzle_pos: Vector2, launch_dir: Vector2, target: Node2D)

enum ShipArchetype {
	IRON_HAMMER_SIEGE,
	SLAB_JUGGERNAUT,
	STEPPED_SLAB,
}

@export_group("Archetype")
@export var archetype: ShipArchetype = ShipArchetype.SLAB_JUGGERNAUT

@export_group("Heavy Capital Movement")
@export var max_speed: float = 90.0
@export var acceleration: float = 65.0
@export var turn_speed: float = 0.55
@export var preferred_range: float = 480.0
@export var detection_range: float = 5200.0
@export var dead_drift_drag: float = 32.0

@export_group("Hull Collision (Player & Asteroids)")
@export var enable_hull_collisions: bool = true
@export var player_bump_impulse: float = 190.0
@export var asteroid_push_impulse: float = 420.0
@export_range(0.0, 1.0, 0.05) var asteroid_impact_slowdown: float = 0.35

@export_group("360 Rotating Turrets (Slab Juggernaut & Stepped Slab)")
@export var turret_projectile_scene: PackedScene = preload("res://scenes/weapons/EnemyProjectile.tscn")
@export var turret_turn_speed: float = 2.2
@export var turret_fire_range: float = 880.0
@export var turret_fire_cooldown: float = 1.35
@export var turret_aim_tolerance_deg: float = 10.0
@export var turret_projectile_speed: float = 520.0

@export_group("Iron Hammer Siege Railgun")
@export var railgun_beam_scene: PackedScene = preload("res://scenes/weapons/RailgunBeam.tscn")
@export var railgun_cooldown: float = 4.2
@export var railgun_range: float = 1350.0
@export var railgun_aim_start_deg: float = 16.0
@export_range(0.0, 1.0, 0.05) var railgun_charge_turn_mult: float = 0.55
@export var railgun_recoil_impulse: float = 42.0

@export_group("Iron Hammer Siege Side Missiles (Unplugged)")
@export var side_missile_cooldown: float = 5.5

var _target: Node2D = null
var _parts: Array[CapitalShipPart] = []
var _core_part: CapitalShipPart = null
var _thruster_part: CapitalShipPart = null
var _turret_block_part: CapitalShipPart = null
var _shield_part: CapitalShipPart = null

var _turret_pivots: Array[Node2D] = []
var _turret_timers: Array[float] = []
var _railgun_mount: Node2D = null
var _active_railgun: RailgunBeam = null
var _railgun_timer: float = 1.8
var _missile_timer: float = 3.0
var _missile_side_toggle: int = 1
var _last_angular_vel: float = 0.0
var _is_dying: bool = false
var _waiting_to_free_empty_root: bool = false


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 0
	add_to_group(&"enemies")
	add_to_group(&"capital_ships")

	_bind_parts()
	_collect_turret_pivots()
	_resolve_railgun_mount()
	_acquire_player()


func _bind_parts() -> void:
	_parts.clear()
	for child in get_children():
		if child is CapitalShipPart:
			var part := child as CapitalShipPart
			part.setup_part(self)
			part.part_detached.connect(_on_part_detached)
			part.part_destroyed.connect(_on_part_destroyed)
			part.hit_blocked_by_shield.connect(_on_hit_blocked_by_shield)
			_parts.append(part)

			match part.role:
				CapitalShipPart.PartRole.CORE_BODY:
					_core_part = part
				CapitalShipPart.PartRole.THRUSTER:
					_thruster_part = part
				CapitalShipPart.PartRole.TURRET_BLOCK:
					_turret_block_part = part
				CapitalShipPart.PartRole.SHIELD:
					_shield_part = part

	if archetype == ShipArchetype.STEPPED_SLAB:
		if _core_part != null:
			_core_part.protected_by_shield = true
		if _turret_block_part != null:
			_turret_block_part.protected_by_shield = true


func _collect_turret_pivots() -> void:
	_turret_pivots.clear()
	_turret_timers.clear()
	for node in find_children("Turret*", "Node2D", true, false):
		if node is CapitalShipPart:
			continue
		if node.name.begins_with("TurretDorsal") or node.name.begins_with("TurretMain") or node.name.begins_with("TurretGun"):
			_turret_pivots.append(node as Node2D)
			_turret_timers.append(randf_range(0.4, turret_fire_cooldown))


func _resolve_railgun_mount() -> void:
	if archetype != ShipArchetype.IRON_HAMMER_SIEGE or _core_part == null:
		return
	_railgun_mount = _core_part.get_node_or_null("RailgunMount") as Node2D
	if _railgun_mount == null:
		_railgun_mount = Node2D.new()
		_railgun_mount.name = "RailgunMount"
		_railgun_mount.position = Vector2(0.0, -62.0)
		_core_part.add_child(_railgun_mount)
		_core_part.move_child(_railgun_mount, 0)


func is_shield_intact() -> bool:
	return _shield_part != null and is_instance_valid(_shield_part) and _shield_part.is_attached()


func has_thrusters() -> bool:
	if archetype == ShipArchetype.STEPPED_SLAB:
		# Stepped Slab only thrusts while BOTH its thruster body and turret block are attached
		return (
			_core_part != null and is_instance_valid(_core_part) and _core_part.is_attached()
			and _turret_block_part != null and is_instance_valid(_turret_block_part) and _turret_block_part.is_attached()
		)
	return _thruster_part != null and is_instance_valid(_thruster_part) and _thruster_part.is_attached()


func can_aim_railgun() -> bool:
	# Iron Hammer Siege: destroying/detaching the engine/thruster kills railgun aiming!
	return (
		archetype == ShipArchetype.IRON_HAMMER_SIEGE
		and has_thrusters()
		and _core_part != null and is_instance_valid(_core_part) and _core_part.is_attached()
	)


func can_turrets_operate() -> bool:
	if archetype == ShipArchetype.SLAB_JUGGERNAUT:
		# Slab Juggernaut: turrets keep rotating 360 & shooting even when thrusters break!
		return _core_part != null and is_instance_valid(_core_part) and _core_part.is_attached()
	if archetype == ShipArchetype.STEPPED_SLAB:
		return _turret_block_part != null and is_instance_valid(_turret_block_part) and _turret_block_part.is_attached()
	return false


func _get_turret_config() -> Dictionary:
	return {
		"projectile_scene": turret_projectile_scene,
		"turn_speed": turret_turn_speed,
		"fire_range": turret_fire_range,
		"fire_cooldown": turret_fire_cooldown,
		"aim_tolerance_deg": turret_aim_tolerance_deg,
		"projectile_speed": turret_projectile_speed,
	}


func _physics_process(delta: float) -> void:
	if _waiting_to_free_empty_root:
		# Wait until all detached CapitalShipPart children finish deferred reparenting to world root
		var remaining_parts := 0
		for child in get_children():
			if child is CapitalShipPart:
				remaining_parts += 1
		if remaining_parts == 0:
			queue_free()
		return

	if _is_dying:
		return

	if _target == null or not is_instance_valid(_target):
		_acquire_player()
		if _target == null:
			return

	var to_target := _target.global_position - global_position
	var dist := to_target.length()

	var prev_rot := rotation
	_update_heavy_locomotion(delta, to_target, dist)
	_last_angular_vel = angle_difference(prev_rot, rotation) / maxf(delta, 0.001)

	global_position += velocity * delta
	_sync_attached_part_physics(delta)

	if dist <= detection_range:
		match archetype:
			ShipArchetype.IRON_HAMMER_SIEGE:
				_update_iron_hammer_hooks(delta, to_target, dist)
			ShipArchetype.SLAB_JUGGERNAUT, ShipArchetype.STEPPED_SLAB:
				_update_rotating_turrets(delta, dist)


func _update_heavy_locomotion(delta: float, to_target: Vector2, dist: float) -> void:
	if not has_thrusters():
		velocity = velocity.move_toward(Vector2.ZERO, dead_drift_drag * delta)
		return

	if dist > detection_range:
		velocity = velocity.move_toward(Vector2.ZERO, acceleration * 0.5 * delta)
		return

	var turn_mult := 1.0
	var throttle := 1.0 if dist > preferred_range else 0.25

	# Iron Hammer Siege slows turning while charging and locks heading once aim-locked / firing
	if archetype == ShipArchetype.IRON_HAMMER_SIEGE and is_instance_valid(_active_railgun) and _active_railgun.is_active():
		if _active_railgun.is_aim_locked():
			turn_mult = 0.0
			throttle = 0.12
		elif _active_railgun.is_charging():
			turn_mult = railgun_charge_turn_mult
			throttle = minf(throttle, 0.35)

	if turn_mult > 0.0:
		var desired_angle := to_target.angle() + PI * 0.5
		if archetype == ShipArchetype.STEPPED_SLAB and is_shield_intact():
			# Angle starboard spiked ramming shield toward player (+X local = starboard -> angle())
			desired_angle = to_target.angle()

		var diff := angle_difference(rotation, desired_angle)
		var max_turn := turn_speed * turn_mult * delta
		rotation += clampf(diff, -max_turn, max_turn)

	var forward := -global_transform.y
	velocity = velocity.move_toward(forward * max_speed * throttle, acceleration * delta)


func _sync_attached_part_physics(delta: float) -> void:
	var own_rids: Array[RID] = []
	for p in _parts:
		if is_instance_valid(p) and p.is_attached():
			p.constant_linear_velocity = velocity
			p.constant_angular_velocity = _last_angular_vel
			own_rids.append(p.get_rid())

	if not enable_hull_collisions or own_rids.is_empty():
		return

	var space_state := get_world_2d().direct_space_state
	var handled_ids: Dictionary = {}

	for p in _parts:
		if not is_instance_valid(p) or not p.is_attached():
			continue
		var col_shape := p.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if col_shape == null or col_shape.disabled or col_shape.shape == null:
			continue

		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = col_shape.shape
		query.transform = col_shape.global_transform
		query.collision_mask = 3 # Layer 1 (Player) + Layer 2 (Asteroid)
		query.collide_with_bodies = true
		query.collide_with_areas = false
		query.exclude = own_rids

		var hits := space_state.intersect_shape(query, 8)
		for h in hits:
			var collider: Object = h.get("collider", null)
			if collider == null or collider is CapitalShipPart:
				continue
			var cid := collider.get_instance_id()
			if handled_ids.has(cid):
				continue
			handled_ids[cid] = true

			if collider is CharacterBody2D:
				_resolve_player_hull_contact(col_shape, collider as CharacterBody2D, delta)
			elif collider is RigidBody2D:
				_resolve_asteroid_hull_contact(col_shape, collider as RigidBody2D, delta)


func _compute_obb_push_normal(col_shape: CollisionShape2D, body_pos: Vector2) -> Vector2:
	if col_shape.shape is RectangleShape2D:
		var half := (col_shape.shape as RectangleShape2D).size * 0.5
		var local_pt := col_shape.to_local(body_pos)
		var clamped := Vector2(clampf(local_pt.x, -half.x, half.x), clampf(local_pt.y, -half.y, half.y))
		var local_diff := local_pt - clamped
		var local_n: Vector2
		if local_diff.length_squared() > 0.01:
			local_n = local_diff.normalized()
		else:
			# Body center inside rectangle: push out toward nearest face
			var dx := half.x - absf(local_pt.x)
			var dy := half.y - absf(local_pt.y)
			if dx < dy:
				local_n = Vector2(1.0 if local_pt.x >= 0.0 else -1.0, 0.0)
			else:
				local_n = Vector2(0.0, 1.0 if local_pt.y >= 0.0 else -1.0)
		return local_n.rotated(col_shape.global_rotation).normalized()

	var diff := body_pos - col_shape.global_position
	return diff.normalized() if diff.length_squared() > 0.01 else Vector2.UP


func _resolve_player_hull_contact(col_shape: CollisionShape2D, player_body: CharacterBody2D, delta: float) -> void:
	var n := _compute_obb_push_normal(col_shape, player_body.global_position)
	# Gently separate player from advancing/rotating capital hull so they never get trapped inside
	player_body.global_position += n * maxf(180.0 * delta, 2.5)
	var rel_speed := (player_body.velocity - velocity).dot(n)
	if rel_speed < player_bump_impulse:
		player_body.velocity += n * (player_bump_impulse - rel_speed)


func _resolve_asteroid_hull_contact(col_shape: CollisionShape2D, asteroid_body: RigidBody2D, delta: float) -> void:
	var n := _compute_obb_push_normal(col_shape, asteroid_body.global_position)
	# Heavy capital ship shoves asteroids cleanly out of its path and feels mild resistance
	var impulse_mag := asteroid_push_impulse * maxf(asteroid_body.mass * 0.15, 0.6)
	asteroid_body.apply_central_impulse(n * impulse_mag * delta * 6.0)
	var into_rock := velocity.dot(n)
	if into_rock > 0.0:
		velocity -= n * into_rock * asteroid_impact_slowdown


func _update_iron_hammer_hooks(delta: float, to_target: Vector2, dist: float) -> void:
	# 1. Spinal Red Railgun (mounted behind cleared-out BodyPart channel)
	if is_instance_valid(_active_railgun) and _active_railgun.is_active():
		# Destroying/detaching thrusters mid-charge aborts the railgun charge immediately
		if _active_railgun.is_charging() and not can_aim_railgun():
			_active_railgun.abort(false)
	else:
		_active_railgun = null
		if can_aim_railgun():
			_railgun_timer -= delta
			var forward := -global_transform.y
			var aim_err := absf(forward.angle_to(to_target.normalized()))
			if _railgun_timer <= 0.0 and dist <= railgun_range and aim_err <= deg_to_rad(railgun_aim_start_deg):
				_start_iron_hammer_railgun()

	# 2. Side homing-missile launch hook (unplugged — coming next)
	if _core_part != null and is_instance_valid(_core_part) and _core_part.is_attached():
		_missile_timer -= delta
		if _missile_timer <= 0.0 and dist <= turret_fire_range * 1.5:
			_missile_timer = side_missile_cooldown
			var bay_name := &"MissileBayRight" if _missile_side_toggle > 0 else &"MissileBayLeft"
			var launch_sign := float(_missile_side_toggle)
			_missile_side_toggle = -_missile_side_toggle
			var bay := _find_marker(bay_name)
			var m_pos := bay.global_position if bay != null else global_position
			var side_dir := global_transform.x * launch_sign
			side_missile_requested.emit(self, m_pos, side_dir, _target)


func _start_iron_hammer_railgun() -> void:
	if railgun_beam_scene == null:
		return
	if _railgun_mount == null or not is_instance_valid(_railgun_mount):
		_resolve_railgun_mount()
	if _railgun_mount == null:
		return

	var beam := railgun_beam_scene.instantiate() as RailgunBeam
	if beam == null:
		return
	_railgun_mount.add_child(beam)
	beam.position = Vector2.ZERO
	beam.rotation = 0.0

	beam.beam_fired.connect(func(muzzle_pos: Vector2, aim_dir: Vector2) -> void:
		if is_instance_valid(self) and not _is_dying:
			velocity -= aim_dir * railgun_recoil_impulse
			railgun_fire_requested.emit(self, muzzle_pos, aim_dir)
	)
	beam.beam_finished.connect(func() -> void:
		if is_instance_valid(self):
			if _active_railgun == beam:
				_active_railgun = null
			_railgun_timer = railgun_cooldown
	)

	_active_railgun = beam
	beam.start_charge(self)


func _update_rotating_turrets(delta: float, dist: float) -> void:
	if not can_turrets_operate():
		return

	var tol := deg_to_rad(turret_aim_tolerance_deg)
	for i in range(_turret_pivots.size()):
		var turret := _turret_pivots[i]
		if not is_instance_valid(turret) or not turret.is_visible_in_tree():
			continue
		var owner_part := turret.get_parent() as CapitalShipPart
		if owner_part != null and not owner_part.is_attached():
			continue

		var to_player := _target.global_position - turret.global_position
		var desired_global := to_player.angle() + PI * 0.5
		var diff := angle_difference(turret.global_rotation, desired_global)
		turret.global_rotation += clampf(diff, -turret_turn_speed * delta, turret_turn_speed * delta)

		_turret_timers[i] -= delta
		if _turret_timers[i] <= 0.0 and dist <= turret_fire_range and absf(diff) <= tol:
			_turret_timers[i] = turret_fire_cooldown
			_fire_turret_projectiles(turret)


func _fire_turret_projectiles(turret: Node2D) -> void:
	if turret_projectile_scene == null:
		return
	var fire_dir := -turret.global_transform.y
	var muzzles: Array[Node2D] = []
	for child in turret.get_children():
		if child is Marker2D:
			muzzles.append(child as Marker2D)
	if muzzles.is_empty():
		muzzles.append(turret)

	var world_root := get_tree().current_scene
	if world_root == null:
		return

	for m in muzzles:
		var proj := turret_projectile_scene.instantiate() as EnemyProjectile
		proj.shooter = self
		proj.direction = fire_dir
		proj.speed = turret_projectile_speed
		proj.rotation = fire_dir.angle()
		world_root.add_child(proj)
		proj.global_position = m.global_position


func _on_hit_blocked_by_shield(_part: CapitalShipPart) -> void:
	if _shield_part != null and is_instance_valid(_shield_part):
		_shield_part.flash_shield_deflect()


func _on_part_detached(part: CapitalShipPart) -> void:
	match archetype:
		ShipArchetype.IRON_HAMMER_SIEGE:
			if part == _thruster_part:
				if is_instance_valid(_active_railgun) and _active_railgun.is_charging():
					_active_railgun.abort(false)
			elif part == _core_part:
				if is_instance_valid(_active_railgun):
					_active_railgun.abort(true)
					_active_railgun = null
				# Thrusters still exist! Detach them stationary with thruster animation OFF (NOT destroyed)
				if _thruster_part != null and is_instance_valid(_thruster_part) and _thruster_part.is_attached():
					_thruster_part.detach_part(velocity, true, false, true, {})
				_mark_ship_defeated()

		ShipArchetype.SLAB_JUGGERNAUT:
			if part == _core_part:
				# Detach thrusters stationary with thruster animation OFF (NOT destroyed)
				if _thruster_part != null and is_instance_valid(_thruster_part) and _thruster_part.is_attached():
					_thruster_part.detach_part(velocity, true, false, true, {})
				_mark_ship_defeated()

		ShipArchetype.STEPPED_SLAB:
			if part == _core_part:
				# Thruster body shot out -> DO NOT destroy whole body!
				# Detach TurretBlockPart and keep its turret autonomously targeting & shooting the player!
				if _turret_block_part != null and is_instance_valid(_turret_block_part) and _turret_block_part.is_attached():
					_turret_block_part.detach_part(velocity, false, true, true, _get_turret_config())
				if _shield_part != null and is_instance_valid(_shield_part) and _shield_part.is_attached():
					_shield_part.detach_part(velocity, false, false, true, {})
				_mark_ship_defeated()
			elif part == _turret_block_part:
				# Turret block shot out -> turn off engine animation & make thrusters stationary (stops following player)
				if _core_part != null and is_instance_valid(_core_part) and _core_part.is_attached():
					_core_part.detach_part(velocity, true, false, true, {})
				if _shield_part != null and is_instance_valid(_shield_part) and _shield_part.is_attached():
					_shield_part.detach_part(velocity, false, false, true, {})
				_mark_ship_defeated()

	# Fallback cleanup if all parts have detached for any reason
	_check_if_all_parts_detached()


func _on_part_destroyed(_part: CapitalShipPart) -> void:
	_check_if_all_parts_detached()


func _check_if_all_parts_detached() -> void:
	if _waiting_to_free_empty_root:
		return
	for p in _parts:
		if is_instance_valid(p) and p.is_attached():
			return
	_mark_ship_defeated()


func _mark_ship_defeated() -> void:
	if _is_dying:
		return
	_is_dying = true
	_waiting_to_free_empty_root = true
	velocity = Vector2.ZERO
	_last_angular_vel = 0.0
	if is_in_group(&"enemies"):
		remove_from_group(&"enemies")
	if is_in_group(&"capital_ships"):
		remove_from_group(&"capital_ships")
	ship_destroyed.emit(self)


func _find_marker(marker_name: StringName) -> Marker2D:
	return find_child(String(marker_name), true, false) as Marker2D


func _acquire_player() -> void:
	var players := get_tree().get_nodes_in_group(&"player")
	if not players.is_empty():
		_target = players[0] as Node2D
		return
	var root := get_tree().current_scene
	if root != null:
		_target = root.find_child("PlayerShip", true, false) as Node2D
