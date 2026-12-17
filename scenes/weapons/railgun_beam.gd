class_name RailgunBeam
extends Node2D

## Fired once the charge period finishes and the red laser ignites.
signal beam_fired(muzzle_world_pos: Vector2, aim_dir: Vector2)
## Fired when the converging telegraph lines snap to center and lock aim.
signal aim_locked()
## Fired whenever the active laser damages a target.
signal beam_hit_target(target: Node, hit_pos: Vector2, damage_applied: float)
## Fired when the full charge -> fire -> cooldown cycle finishes (or is aborted).
signal beam_finished()

const SHADER_PATH := "res://shaders/railgun_laser.gdshader"

enum Phase {
	IDLE,
	CHARGING,
	FIRING,
	COOLDOWN,
}

@export_group("Timing")
@export_range(0.25, 4.0, 0.05) var charge_duration: float = 1.65
@export_range(0.45, 0.95, 0.02) var aim_lock_ratio: float = 0.76
@export_range(0.10, 2.0, 0.02) var fire_duration: float = 0.45
@export_range(0.10, 1.5, 0.02) var cooldown_duration: float = 0.36
## Set true to auto-loop Charge -> Fire -> Cooldown when running RailgunBeam.tscn standalone (F6).
@export var preview_loop: bool = false

@export_group("Geometry & Barrel Fit")
## Distance from this node's origin (breech behind cleared-out turret channel) to muzzle tip.
@export var barrel_length: float = 76.0
@export var max_beam_length: float = 1650.0
@export var canvas_width: float = 160.0
@export_range(1.0, 4.0, 1.0) var pixel_size: float = 1.0
@export_range(2.0, 10.0, 0.5) var barrel_half_width: float = 4.5
@export_range(4.0, 28.0, 0.5) var beam_half_width: float = 11.0

@export_group("Telegraph Lines")
@export_range(12.0, 74.0, 1.0) var telegraph_start_offset: float = 58.0
@export_range(1.0, 5.0, 0.5) var telegraph_line_width: float = 2.0
@export_range(0.6, 3.0, 0.05) var telegraph_converge_curve: float = 1.65
@export_range(0.0, 0.5, 0.02) var telegraph_lane_fill_alpha: float = 0.18
@export_range(16.0, 120.0, 2.0) var telegraph_tick_spacing: float = 48.0

@export_group("Combat & Hit Detection")
@export var damage_per_tick: float = 18.0
@export_range(0.03, 0.25, 0.01) var damage_tick_interval: float = 0.08
@export var beam_hit_half_width: float = 7.0
## Default 3 = Layer 1 (Player) + Layer 2 (Asteroid)
@export_flags_2d_physics var hit_collision_mask: int = 3
@export var stop_on_asteroids: bool = true
@export var stop_on_player: bool = false
@export var knockback_impulse: float = 180.0
@export var auto_free_on_finish: bool = true

@export_group("Lighting")
@export var enable_lights: bool = true
@export var light_color: Color = Color(1.0, 0.18, 0.16, 1.0)
@export var charge_light_max_energy: float = 1.6
@export var fire_light_energy: float = 3.4
@export var muzzle_light_scale: float = 1.8
@export var impact_light_energy: float = 2.8
@export var impact_light_scale: float = 1.5

var shooter: Node2D = null
var phase: Phase = Phase.IDLE

var _visual: ColorRect = null
var _mat: ShaderMaterial = null
var _muzzle_light: PointLight2D = null
var _impact_light: PointLight2D = null

var _phase_timer: float = 0.0
var _damage_tick_timer: float = 0.0
var _smoke_timer: float = 0.0
var _aim_locked_emitted: bool = false
var _current_beam_length: float = 1650.0
var _hit_active: bool = false
var _last_hit_world_pos: Vector2 = Vector2.ZERO
var _seed_val: float = 1.0

static var _shared_light_tex: GradientTexture2D = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_seed_val = randf() * 97.0 + 1.0
	_current_beam_length = max_beam_length
	_ensure_visual()
	if enable_lights:
		_ensure_lights()

	if preview_loop:
		auto_free_on_finish = false
		start_charge(null)


func _ensure_visual() -> void:
	_visual = get_node_or_null("Visual") as ColorRect
	if _visual == null:
		_visual = ColorRect.new()
		_visual.name = "Visual"
		_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_visual)

	if ResourceLoader.exists(SHADER_PATH):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER_PATH) as Shader
		_visual.material = _mat
	else:
		push_error("RailgunBeam: Shader not found at '%s'." % SHADER_PATH)

	_update_canvas_geometry(max_beam_length)
	_push_static_uniforms()
	_push_runtime_uniforms(0.0, 0.0, 0.0, 0.0, 0.0)
	_visual.visible = false


func _ensure_lights() -> void:
	_muzzle_light = PointLight2D.new()
	_muzzle_light.name = "MuzzleLight"
	_muzzle_light.texture = _get_radial_light_texture()
	_muzzle_light.color = light_color
	_muzzle_light.energy = 0.0
	_muzzle_light.texture_scale = muzzle_light_scale
	_muzzle_light.blend_mode = Light2D.BLEND_MODE_ADD
	_muzzle_light.position = Vector2(0.0, -barrel_length)
	_muzzle_light.range_item_cull_mask = 3
	add_child(_muzzle_light)

	_impact_light = PointLight2D.new()
	_impact_light.name = "ImpactLight"
	_impact_light.texture = _get_radial_light_texture()
	_impact_light.color = light_color
	_impact_light.energy = 0.0
	_impact_light.texture_scale = impact_light_scale
	_impact_light.blend_mode = Light2D.BLEND_MODE_ADD
	_impact_light.visible = false
	_impact_light.range_item_cull_mask = 3
	add_child(_impact_light)


func _update_canvas_geometry(cur_beam_len: float) -> void:
	_current_beam_length = maxf(cur_beam_len, 16.0)
	var total_len := barrel_length + _current_beam_length
	if _visual != null:
		_visual.size = Vector2(canvas_width, total_len)
		_visual.position = Vector2(-canvas_width * 0.5, -total_len)
	if _mat != null:
		_mat.set_shader_parameter(&"canvas_width", canvas_width)
		_mat.set_shader_parameter(&"barrel_length", barrel_length)
		_mat.set_shader_parameter(&"beam_length", _current_beam_length)


func _push_static_uniforms() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter(&"pixel_size", pixel_size)
	_mat.set_shader_parameter(&"seed", _seed_val)
	_mat.set_shader_parameter(&"aim_lock_ratio", aim_lock_ratio)
	_mat.set_shader_parameter(&"barrel_half_width", barrel_half_width)
	_mat.set_shader_parameter(&"beam_half_width", beam_half_width)
	_mat.set_shader_parameter(&"telegraph_start_offset", telegraph_start_offset)
	_mat.set_shader_parameter(&"telegraph_line_width", telegraph_line_width)
	_mat.set_shader_parameter(&"telegraph_converge_curve", telegraph_converge_curve)
	_mat.set_shader_parameter(&"telegraph_lane_fill_alpha", telegraph_lane_fill_alpha)
	_mat.set_shader_parameter(&"telegraph_tick_spacing", telegraph_tick_spacing)


func _push_runtime_uniforms(
	is_firing_val: float,
	charge_val: float,
	fire_int_val: float,
	hit_val: float,
	barrel_cd_val: float
) -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter(&"is_firing", is_firing_val)
	_mat.set_shader_parameter(&"charge_progress", charge_val)
	_mat.set_shader_parameter(&"fire_intensity", fire_int_val)
	_mat.set_shader_parameter(&"hit_active", hit_val)
	_mat.set_shader_parameter(&"barrel_cooldown", barrel_cd_val)


## Begins the charge -> lock -> fire -> cooldown sequence.
func start_charge(owner_ship: Node2D = null) -> void:
	shooter = owner_ship
	phase = Phase.CHARGING
	_phase_timer = 0.0
	_damage_tick_timer = 0.0
	_smoke_timer = 0.0
	_aim_locked_emitted = false
	_hit_active = false
	_update_canvas_geometry(max_beam_length)
	if _visual != null:
		_visual.visible = true


## Cancels an active charge or blast (e.g. when Iron Hammer's thrusters or core are destroyed).
func abort(immediate: bool = false) -> void:
	if phase == Phase.IDLE:
		return
	if immediate:
		_finish_sequence()
	else:
		# Quick fizzle out
		phase = Phase.COOLDOWN
		_phase_timer = cooldown_duration * 0.45
		_hit_active = false


func is_active() -> bool:
	return phase != Phase.IDLE


func is_charging() -> bool:
	return phase == Phase.CHARGING


func is_firing_beam() -> bool:
	return phase == Phase.FIRING


func is_aim_locked() -> bool:
	if phase == Phase.FIRING:
		return true
	if phase == Phase.CHARGING:
		return (_phase_timer / maxf(charge_duration, 0.01)) >= aim_lock_ratio
	return false


func get_muzzle_world_position() -> Vector2:
	return global_transform * Vector2(0.0, -barrel_length)


func get_aim_direction() -> Vector2:
	return (-global_transform.y).normalized()


func _physics_process(delta: float) -> void:
	if phase == Phase.IDLE:
		return

	_phase_timer += delta

	match phase:
		Phase.CHARGING:
			var cp := clampf(_phase_timer / maxf(charge_duration, 0.01), 0.0, 1.0)
			if not _aim_locked_emitted and cp >= aim_lock_ratio:
				_aim_locked_emitted = true
				aim_locked.emit()

			# Keep telegraph lines clipped cleanly against asteroids if stop_on_asteroids is true
			var preview_hit := _cast_beam_rays(false)
			_update_canvas_geometry(preview_hit["length"])
			_push_runtime_uniforms(0.0, cp, 0.0, 0.0, 0.0)
			_update_lights(cp * charge_light_max_energy, 0.0, false)

			if _phase_timer >= charge_duration:
				phase = Phase.FIRING
				_phase_timer = 0.0
				_damage_tick_timer = 0.0 # Deal damage immediately on frame 1 of ignition
				beam_fired.emit(get_muzzle_world_position(), get_aim_direction())

		Phase.FIRING:
			var hit_info := _cast_beam_rays(true)
			_update_canvas_geometry(hit_info["length"])
			_hit_active = hit_info["hit_active"]
			_last_hit_world_pos = hit_info["hit_pos"]

			_damage_tick_timer -= delta
			if _damage_tick_timer <= 0.0:
				_damage_tick_timer = damage_tick_interval
				_apply_beam_hits(hit_info["targets"])

			if _hit_active:
				_smoke_timer -= delta
				if _smoke_timer <= 0.0:
					_smoke_timer = 0.06
					_spawn_impact_smoke(_last_hit_world_pos)

			var pulse := 0.94 + 0.06 * sin(Time.get_ticks_msec() * 0.06)
			_push_runtime_uniforms(1.0, 1.0, pulse, 1.0 if _hit_active else 0.0, 0.35)
			_update_lights(fire_light_energy * pulse, impact_light_energy, _hit_active)

			if _phase_timer >= fire_duration:
				phase = Phase.COOLDOWN
				_phase_timer = 0.0

		Phase.COOLDOWN:
			var t := clampf(_phase_timer / maxf(cooldown_duration, 0.01), 0.0, 1.0)
			var fi := pow(1.0 - t, 1.75)
			var barrel_glow := pow(1.0 - t, 1.15) * 0.85
			_push_runtime_uniforms(1.0, 0.0, fi, 1.0 if (_hit_active and fi > 0.25) else 0.0, barrel_glow)
			_update_lights(fire_light_energy * fi * 0.7, impact_light_energy * fi, _hit_active and fi > 0.2)

			if _phase_timer >= cooldown_duration:
				_finish_sequence()


func _cast_beam_rays(collect_targets: bool) -> Dictionary:
	var muzzle := get_muzzle_world_position()
	var dir := get_aim_direction()
	var perp := Vector2(-dir.y, dir.x)
	var excluded := _get_shooter_rids()
	var space_state := get_world_2d().direct_space_state

	var offsets := PackedFloat32Array([0.0, -beam_hit_half_width, beam_hit_half_width])
	var best_len := max_beam_length
	var best_hit_pos := muzzle + dir * max_beam_length
	var any_stop_hit := false
	var hit_targets: Array[Dictionary] = []
	var seen_ids: Dictionary = {}

	for lat in offsets:
		var ray_origin := muzzle + perp * lat
		var ray_end := ray_origin + dir * max_beam_length
		var ray_exclude: Array[RID] = excluded.duplicate()

		# Step along the ray so piercing hits (e.g. player or pierced asteroids) all register
		for _step in 6:
			var query := PhysicsRayQueryParameters2D.create(ray_origin, ray_end, hit_collision_mask)
			query.collide_with_bodies = true
			query.collide_with_areas = false
			query.hit_from_inside = true
			query.exclude = ray_exclude

			var res := space_state.intersect_ray(query)
			if res.is_empty():
				break

			var collider: Object = res["collider"]
			var h_pos: Vector2 = res["position"]
			var dist := clampf((h_pos - muzzle).dot(dir), 8.0, max_beam_length)

			var is_asteroid := collider is Asteroid
			var is_player := (collider is Node) and ((collider as Node).is_in_group(&"player") or (collider as Node).name == "PlayerShip")
			var stops_beam := (is_asteroid and stop_on_asteroids) or (is_player and stop_on_player)

			if stops_beam and dist < best_len:
				best_len = dist
				best_hit_pos = h_pos
				any_stop_hit = true

			if collect_targets and collider is Node:
				var cid := collider.get_instance_id()
				if not seen_ids.has(cid):
					seen_ids[cid] = true
					hit_targets.append({
						"node": collider as Node,
						"pos": h_pos,
						"dist": dist,
					})

			if stops_beam:
				break
			if res.has("rid"):
				ray_exclude.append(res["rid"])
			else:
				break

	# Filter out any targets standing behind a blocking obstacle
	var valid_targets: Array[Dictionary] = []
	if collect_targets:
		for entry in hit_targets:
			if float(entry["dist"]) <= best_len + 12.0:
				valid_targets.append(entry)

	return {
		"length": best_len,
		"hit_active": any_stop_hit,
		"hit_pos": best_hit_pos,
		"targets": valid_targets,
	}


func _apply_beam_hits(targets: Array[Dictionary]) -> void:
	var dir := get_aim_direction()
	for entry in targets:
		var target := entry["node"] as Node
		var h_pos: Vector2 = entry["pos"]
		if not is_instance_valid(target):
			continue

		if target is Asteroid:
			(target as Asteroid).take_damage(damage_per_tick, h_pos)
		elif target.has_method(&"take_damage"):
			target.take_damage(damage_per_tick)

		if target.has_method(&"flash_impact_light"):
			target.flash_impact_light(h_pos, light_color)

		if knockback_impulse > 0.0 and target is CharacterBody2D:
			var cb := target as CharacterBody2D
			cb.velocity += dir * knockback_impulse * (damage_tick_interval * 4.5)

		if not (target is Asteroid):
			_spawn_impact_smoke(h_pos)
		beam_hit_target.emit(target, h_pos, damage_per_tick)


func _spawn_impact_smoke(world_pos: Vector2) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var back_dir := -get_aim_direction()
	var spread_dir := back_dir.rotated(randf_range(-0.9, 0.9))
	ShipWreckage.spawn_dithered_smoke(
		root,
		world_pos,
		spread_dir * randf_range(35.0, 95.0),
		true,
		randf_range(0.65, 1.05)
	)


func _update_lights(muzzle_energy: float, impact_energy: float, show_impact: bool) -> void:
	if is_instance_valid(_muzzle_light):
		_muzzle_light.position = Vector2(0.0, -barrel_length)
		_muzzle_light.energy = muzzle_energy
	if is_instance_valid(_impact_light):
		_impact_light.visible = show_impact and impact_energy > 0.05
		if _impact_light.visible:
			_impact_light.position = Vector2(0.0, -(barrel_length + _current_beam_length))
			_impact_light.energy = impact_energy


func _finish_sequence() -> void:
	phase = Phase.IDLE
	_hit_active = false
	_push_runtime_uniforms(0.0, 0.0, 0.0, 0.0, 0.0)
	_update_lights(0.0, 0.0, false)
	if _visual != null:
		_visual.visible = false

	beam_finished.emit()

	if preview_loop:
		get_tree().create_timer(0.75).timeout.connect(func() -> void:
			if is_instance_valid(self) and preview_loop:
				start_charge(shooter)
		)
	elif auto_free_on_finish:
		queue_free()


func _get_shooter_rids() -> Array[RID]:
	var excluded_rids: Array[RID] = []
	if not is_instance_valid(shooter):
		return excluded_rids
	if shooter is CollisionObject2D:
		excluded_rids.append((shooter as CollisionObject2D).get_rid())
	for child in shooter.find_children("*", "CollisionObject2D", true, false):
		excluded_rids.append((child as CollisionObject2D).get_rid())
	return excluded_rids


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.80, 0.95])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.85, 0.45, 0.40, 0.72),
			Color(0.45, 0.10, 0.12, 0.28),
			Color(0.12, 0.02, 0.03, 0.06),
			Color(0.0, 0.0, 0.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 128
		tex.height = 128
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_shared_light_tex = tex
	return _shared_light_tex
