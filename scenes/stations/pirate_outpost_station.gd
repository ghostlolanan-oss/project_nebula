class_name PirateOutpostStation
extends StaticBody2D

## Planet-sized Asymmetric 2.5D Pirate Outpost Space Station (400x400 native, 640x640 at 1.6x scale).
## Layer Stack:
##   - UnderHullTurretLayer (z = -1) : Mounted SE Shaft Superlaser (RailgunBeam) shining through the
##                                     transparent SE channel and firing a shaft-thick beam from the tip
##   - BaseSprite           (z =  0) : Layer 1 — asymmetric outer ring, solar booms, drydock & black skull
##   - TurretRingSprite     (z =  1) : Layer 2 — rotating red-white turret ring with 6 short gun barrels
##   - Red Orb Projectiles  (z = +2) : Spawned above BaseSprite & TurretRingSprite, below RadarSprite
##   - RadarSprite          (z =  3) : Layer 3 — slowly rotating upper radar mechanism w/ slim center collar

@export_group("Radar Rotation")
## Independent slow rotation speed of the upper radar mechanism in rad/s
@export_range(-1.5, 1.5, 0.02) var radar_rotation_speed: float = 0.20
@export var radar_start_angle_deg: float = 0.0

@export_group("SE Shaft Superlaser (6000px Capital Beam)")
@export var laser_beam_scene: PackedScene = preload("res://scenes/weapons/RailgunBeam.tscn")
## Range for both tracking rotation and firing the shaft superlaser
@export var laser_tracking_range: float = 6000.0
## Slow hull rotation speed (rad/s) to aim the right/SE laser shaft toward the player
@export_range(0.05, 1.2, 0.01) var station_turn_speed: float = 0.22
## Local angle (degrees) of the cleared-out SE laser shaft inside BaseSprite
@export var laser_shaft_angle_deg: float = 42.0
## Breech position in local station coords (scaled for 1.6x BaseSprite)
@export var laser_breech_local_pos: Vector2 = Vector2(114.1, 100.4)
## Distance from breech to nozzle tip (145.6 world px = 91 native px at 1.6x scale)
@export var laser_barrel_length: float = 145.6
## Half-width inside the transparent shaft cutout (9.5 -> 19 px wide, matches 12.2px native slot)
@export_range(2.0, 14.0, 0.5) var laser_barrel_half_width: float = 9.5
## Half-width of the fired beam originating from the tip (22.0 -> 44 px wide = shaft thickness!)
@export_range(6.0, 32.0, 0.5) var laser_beam_half_width: float = 22.0
@export var laser_hit_half_width: float = 18.0
@export var laser_canvas_width: float = 180.0
@export_range(0.5, 4.0, 0.05) var laser_charge_duration: float = 2.0
@export_range(0.5, 0.95, 0.02) var laser_aim_lock_ratio: float = 0.76
@export_range(0.2, 2.0, 0.05) var laser_fire_duration: float = 0.75
@export_range(0.15, 1.5, 0.05) var laser_cooldown_fade: float = 0.45
## Cooldown in seconds between superlaser shots
@export var laser_cooldown: float = 10.0
@export var laser_aim_tolerance_deg: float = 4.5
@export var laser_damage_per_tick: float = 22.0
@export var laser_damage_tick_interval: float = 0.08
@export var laser_knockback_impulse: float = 220.0
@export_flags_2d_physics var laser_hit_mask: int = 3

@export_group("Red-White Turret Ring (6 Short Barrels)")
@export var red_orb_scene: PackedScene = preload("res://scenes/weapons/OutpostRedOrb.tscn")
## Distance at which the red-white turret ring activates and fires 6-way bursts
@export var close_burst_range: float = 1450.0
## Distance from turret ring center to each short barrel muzzle tip (56 native px * 1.6 scale = 89.6 px)
@export var turret_barrel_muzzle_radius: float = 89.6
## Rotation speed (rad/s) of the red-white turret ring when aligning barrels on target
@export_range(0.1, 4.0, 0.05) var turret_ring_turn_speed: float = 1.35
## Subtle counter-rotation speed when idle outside close_burst_range (set 0.0 to hold still)
@export_range(-1.5, 1.5, 0.02) var turret_ring_idle_speed: float = -0.10
@export_range(3, 12, 1) var radial_way_count: int = 6
@export_range(1, 6, 1) var radial_burst_count: int = 3
@export_range(0.05, 0.5, 0.01) var radial_burst_interval: float = 0.16
## Cooldown in seconds after each 3-projectile 6-way burst
@export var radial_cooldown: float = 2.0
@export var red_orb_speed: float = 440.0
@export var red_orb_damage: float = 12.0
## Alternates the red-white turret ring by +30 deg between volleys so the 6 barrels weave their pattern
@export var alternate_radial_offset: bool = true

@export_group("2.5D Star Lighting")
@export var star_world_pos: Vector2 = Vector2(-2000.0, -2000.0)
@export var star_color: Color = Color(1.0, 0.93, 0.82, 1.0)
@export var rim_color: Color = Color(0.55, 0.80, 0.92, 1.0)
@export_range(0.1, 1.0, 0.05) var light_elevation: float = 0.45
@export_range(0.0, 1.0, 0.05) var ambient_strength: float = 0.42
@export_range(0.0, 2.0, 0.05) var rim_strength: float = 0.78
@export_range(0.5, 2.5, 0.05) var emissive_boost: float = 1.25

@onready var under_hull_turret_layer: Node2D = $UnderHullTurretLayer
@onready var base_sprite: Sprite2D = $BaseSprite
@onready var turret_ring_sprite: Sprite2D = $TurretRingSprite
@onready var radar_sprite: Sprite2D = $RadarSprite

var _base_mat: ShaderMaterial = null
var _turret_ring_mat: ShaderMaterial = null
var _radar_mat: ShaderMaterial = null
var _world_light_dir: Vector2 = Vector2(-0.707, -0.707)

var _target: Node2D = null
var _laser_beam: RailgunBeam = null
var _laser_cooldown_timer: float = 2.0

var _radial_cooldown_timer: float = 0.8
var _radial_burst_remaining: int = 0
var _radial_burst_timer: float = 0.0
var _radial_volley_index: int = 0
var _turret_flash_timer: float = 0.0


func _ready() -> void:
	add_to_group(&"pirate_outposts")

	if base_sprite != null and base_sprite.material is ShaderMaterial:
		_base_mat = base_sprite.material as ShaderMaterial
	if turret_ring_sprite != null and turret_ring_sprite.material is ShaderMaterial:
		_turret_ring_mat = turret_ring_sprite.material as ShaderMaterial
	if radar_sprite != null:
		radar_sprite.rotation = deg_to_rad(radar_start_angle_deg)
		if radar_sprite.material is ShaderMaterial:
			_radar_mat = radar_sprite.material as ShaderMaterial

	_apply_shader_params(_base_mat)
	_apply_shader_params(_turret_ring_mat)
	_apply_shader_params(_radar_mat)
	_setup_shaft_laser()
	_acquire_player()
	update_star_light(star_world_pos)


func _process(delta: float) -> void:
	if radar_sprite != null and not is_zero_approx(radar_rotation_speed):
		radar_sprite.rotation = wrapf(radar_sprite.rotation + radar_rotation_speed * delta, -PI, PI)

	if _turret_flash_timer > 0.0:
		_turret_flash_timer = maxf(_turret_flash_timer - delta, 0.0)
		if _turret_ring_mat != null:
			var flash_t: float = clampf(_turret_flash_timer / 0.10, 0.0, 1.0)
			_turret_ring_mat.set_shader_parameter(&"emissive_boost", lerpf(emissive_boost, emissive_boost * 1.95, flash_t))

	_sync_base_light_dir()
	_sync_turret_ring_light_dir()
	_sync_radar_light_dir()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_target):
		_acquire_player()
		if not is_instance_valid(_target):
			_idle_rotate_turret_ring(delta)
			return

	var to_target: Vector2 = _target.global_position - global_position
	var dist: float = to_target.length()

	_update_shaft_laser_ai(delta, to_target, dist)
	_update_turret_ring_ai(delta, to_target, dist)


func _setup_shaft_laser() -> void:
	if laser_beam_scene == null or under_hull_turret_layer == null:
		return

	var inst := laser_beam_scene.instantiate() as RailgunBeam
	if inst == null:
		return

	inst.name = "ShaftSuperlaser"
	inst.position = laser_breech_local_pos
	# RailgunBeam fires along local -Y; +PI/2 aligns -Y to +laser_shaft_angle_deg
	inst.rotation = deg_to_rad(laser_shaft_angle_deg) + PI * 0.5
	inst.auto_free_on_finish = false
	inst.charge_duration = laser_charge_duration
	inst.aim_lock_ratio = laser_aim_lock_ratio
	inst.fire_duration = laser_fire_duration
	inst.cooldown_duration = laser_cooldown_fade
	inst.barrel_length = laser_barrel_length
	inst.max_beam_length = laser_tracking_range
	inst.canvas_width = laser_canvas_width
	inst.pixel_size = 2.0
	inst.barrel_half_width = laser_barrel_half_width
	inst.beam_half_width = laser_beam_half_width
	inst.beam_hit_half_width = laser_hit_half_width
	inst.telegraph_start_offset = 68.0
	inst.telegraph_line_width = 2.5
	inst.damage_per_tick = laser_damage_per_tick
	inst.damage_tick_interval = laser_damage_tick_interval
	inst.hit_collision_mask = laser_hit_mask
	inst.stop_on_asteroids = true
	inst.stop_on_player = false
	inst.knockback_impulse = laser_knockback_impulse
	inst.beam_finished.connect(_on_shaft_laser_finished)

	under_hull_turret_layer.add_child(inst)
	_laser_beam = inst


func _update_shaft_laser_ai(delta: float, to_target: Vector2, dist: float) -> void:
	var beam_active: bool = _laser_beam != null and _laser_beam.is_active()
	if not beam_active:
		_laser_cooldown_timer = maxf(_laser_cooldown_timer - delta, 0.0)

	if dist > laser_tracking_range:
		if beam_active and _laser_beam.is_charging() and not _laser_beam.is_aim_locked() and dist > laser_tracking_range * 1.1:
			_laser_beam.abort(true)
			_laser_cooldown_timer = minf(_laser_cooldown_timer, 2.0)
		return

	var shaft_local_rad: float = deg_to_rad(laser_shaft_angle_deg)
	var desired_station_rot: float = to_target.angle() - shaft_local_rad
	var angle_diff: float = angle_difference(rotation, desired_station_rot)

	var locked: bool = beam_active and (_laser_beam.is_aim_locked() or _laser_beam.is_firing_beam() or not _laser_beam.is_charging())
	if not locked:
		var eff_turn: float = station_turn_speed * (0.65 if beam_active else 1.0)
		var step: float = clampf(angle_diff, -eff_turn * delta, eff_turn * delta)
		rotation = wrapf(rotation + step, -PI, PI)
		angle_diff = angle_difference(rotation, desired_station_rot)

	if not beam_active and _laser_beam != null and _laser_cooldown_timer <= 0.0:
		if absf(angle_diff) <= deg_to_rad(laser_aim_tolerance_deg):
			_laser_beam.start_charge(self)


func _on_shaft_laser_finished() -> void:
	_laser_cooldown_timer = laser_cooldown


func _idle_rotate_turret_ring(delta: float) -> void:
	if turret_ring_sprite != null and not is_zero_approx(turret_ring_idle_speed):
		turret_ring_sprite.rotation = wrapf(turret_ring_sprite.rotation + turret_ring_idle_speed * delta, -PI, PI)


func _update_turret_ring_ai(delta: float, to_target: Vector2, dist: float) -> void:
	# While actively discharging a 3-round burst, hold turret ring steady so all 3 pulses stream straight out of the 6 short barrels
	if _radial_burst_remaining > 0:
		_radial_burst_timer -= delta
		if _radial_burst_timer <= 0.0:
			_fire_from_turret_ring_barrels()
			_radial_burst_remaining -= 1
			if _radial_burst_remaining > 0:
				_radial_burst_timer = radial_burst_interval
			else:
				_radial_cooldown_timer = radial_cooldown
		return

	_radial_cooldown_timer = maxf(_radial_cooldown_timer - delta, 0.0)

	if dist > close_burst_range:
		_idle_rotate_turret_ring(delta)
		return

	# Rotate the red-white turret ring to align the nearest of its 6 short barrels toward the player
	# (alternating by +30 deg on odd volleys so the red-white ring visibly cranks between salvos)
	var ways: int = maxi(radial_way_count, 1)
	var step_ang: float = TAU / float(ways)
	var alt_offset: float = (step_ang * 0.5) if (alternate_radial_offset and (_radial_volley_index % 2 == 1)) else 0.0
	var desired_world_ang: float = to_target.angle() + alt_offset
	var aligned: bool = true

	if turret_ring_sprite != null:
		var cur_world_rot: float = turret_ring_sprite.global_rotation
		# Pick the nearest of the 6 symmetrical barrel orientations (within +-30 deg)
		var raw_diff: float = angle_difference(cur_world_rot, desired_world_ang)
		var mod_diff: float = wrapf(raw_diff, -step_ang * 0.5, step_ang * 0.5)
		var rot_step: float = clampf(mod_diff, -turret_ring_turn_speed * delta, turret_ring_turn_speed * delta)
		turret_ring_sprite.rotation = wrapf(turret_ring_sprite.rotation + rot_step, -PI, PI)
		aligned = absf(mod_diff - rot_step) <= deg_to_rad(5.0)

	if aligned and _radial_cooldown_timer <= 0.0:
		_radial_volley_index += 1
		_radial_burst_remaining = maxi(radial_burst_count, 1)
		_radial_burst_timer = 0.0


func _fire_from_turret_ring_barrels() -> void:
	if red_orb_scene == null:
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return

	var ways: int = maxi(radial_way_count, 1)
	var step_ang: float = TAU / float(ways)
	var ring_origin: Vector2 = turret_ring_sprite.global_position if turret_ring_sprite != null else global_position
	var ring_world_rot: float = turret_ring_sprite.global_rotation if turret_ring_sprite != null else global_rotation
	var proj_parent: Node = tree.current_scene
	# Draw projectiles strictly above BaseSprite (+0) & TurretRingSprite (+1), below RadarSprite (+3)
	var orb_abs_z: int = _get_effective_z_index() + 2

	for i: int in range(ways):
		var barrel_ang: float = ring_world_rot + float(i) * step_ang
		var fire_dir: Vector2 = Vector2.from_angle(barrel_ang)
		var muzzle_pos: Vector2 = ring_origin + fire_dir * turret_barrel_muzzle_radius

		var orb := red_orb_scene.instantiate() as Node2D
		if orb == null:
			continue
		proj_parent.add_child(orb)
		orb.z_as_relative = false
		orb.z_index = orb_abs_z
		if orb.has_method(&"launch"):
			orb.call(&"launch", muzzle_pos, fire_dir, self, red_orb_speed, red_orb_damage)
		else:
			orb.global_position = muzzle_pos
			orb.rotation = barrel_ang

	# Brief emissive muzzle flare on all 6 short barrel bores
	_turret_flash_timer = 0.10


func update_star_light(new_star_world_pos: Vector2) -> void:
	star_world_pos = new_star_world_pos
	var to_star: Vector2 = star_world_pos - global_position
	if to_star.length_squared() > 0.001:
		_world_light_dir = to_star.normalized()
	else:
		_world_light_dir = Vector2(-0.707, -0.707)

	_sync_base_light_dir()
	_sync_turret_ring_light_dir()
	_sync_radar_light_dir()


func _sync_base_light_dir() -> void:
	if _base_mat == null or base_sprite == null:
		return
	var base_local_dir: Vector2 = _world_light_dir.rotated(-base_sprite.global_rotation)
	_base_mat.set_shader_parameter(&"star_light_dir", base_local_dir)


func _sync_turret_ring_light_dir() -> void:
	if _turret_ring_mat == null or turret_ring_sprite == null:
		return
	var ring_local_dir: Vector2 = _world_light_dir.rotated(-turret_ring_sprite.global_rotation)
	_turret_ring_mat.set_shader_parameter(&"star_light_dir", ring_local_dir)


func _sync_radar_light_dir() -> void:
	if _radar_mat == null or radar_sprite == null:
		return
	var radar_local_dir: Vector2 = _world_light_dir.rotated(-radar_sprite.global_rotation)
	_radar_mat.set_shader_parameter(&"star_light_dir", radar_local_dir)


func _apply_shader_params(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter(&"star_color", Vector3(star_color.r, star_color.g, star_color.b))
	mat.set_shader_parameter(&"rim_color", Vector3(rim_color.r, rim_color.g, rim_color.b))
	mat.set_shader_parameter(&"light_elevation", light_elevation)
	mat.set_shader_parameter(&"ambient_strength", ambient_strength)
	mat.set_shader_parameter(&"rim_strength", rim_strength)
	mat.set_shader_parameter(&"emissive_boost", emissive_boost)


func _acquire_player() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var p_node: Node = tree.get_first_node_in_group(&"player")
	if p_node != null and is_instance_valid(p_node) and p_node is Node2D:
		_target = p_node as Node2D
		return
	if tree.current_scene != null:
		_target = tree.current_scene.find_child("PlayerShip", true, false) as Node2D
func _get_effective_z_index() -> int:
	var total_z: int = z_index
	var cur: Node = self
	while cur is CanvasItem and (cur as CanvasItem).z_as_relative:
		var p: Node = cur.get_parent()
		if p is CanvasItem:
			total_z += (p as CanvasItem).z_index
			cur = p
		else:
			break
	return total_z
