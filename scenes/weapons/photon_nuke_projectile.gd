class_name PhotonNukeProjectile
extends Area2D

const CRYSTAL_SHADER_PATH := "res://shaders/photon_nuke_projectile.gdshader"
const EXPLOSION_SHADER_PATH := "res://shaders/photon_nuke_explosion.gdshader"

@export var speed: float = 430.0
@export var max_travel_distance: float = 500.0
@export var blast_radius: float = 165.0
@export var phase1_damage: float = 48.0
@export var phase2_damage: float = 98.0
@export var edge_damage_ratio: float = 0.50
@export var phase2_delay: float = 0.62
@export var explosion_duration: float = 1.15
@export var blast_knockback: float = 380.0
@export_flags_2d_physics var hit_mask: int = 14

@export_group("Dotted AoE Indicator")
@export var indicator_dash_count: int = 36
@export var indicator_color_idle: Color = Color(1.0, 0.92, 0.48, 0.82)
@export var indicator_color_armed: Color = Color(0.92, 0.78, 1.0, 0.98)
@export var indicator_fill_color: Color = Color(1.0, 0.88, 0.35, 0.07)

var direction: Vector2 = Vector2.RIGHT
var shooter: Node2D = null

var _traveled: float = 0.0
var _detonation_target_world: Vector2 = Vector2.ZERO
var _detonated: bool = false
var _age: float = 0.0

var _crystal_rect: ColorRect = null
var _crystal_mat: ShaderMaterial = null
var _wake_particles: CPUParticles2D = null
var _indicator_node: _PhotonAoEIndicator = null
var _light: PointLight2D = null

static var _shared_light_tex: GradientTexture2D = null
static var _shared_spark_tex: ImageTexture = null


class _PhotonAoEIndicator extends Node2D:
	var radius: float = 165.0
	var dash_count: int = 36
	var progress: float = 0.0
	var time_sec: float = 0.0
	var proj_offset: Vector2 = Vector2.ZERO
	var col_idle: Color = Color(1.0, 0.92, 0.48, 0.82)
	var col_armed: Color = Color(0.92, 0.78, 1.0, 0.98)
	var col_fill: Color = Color(1.0, 0.88, 0.35, 0.07)
	var fade_alpha: float = 1.0

	func _draw() -> void:
		if fade_alpha <= 0.01:
			return

		var urgency: float = clampf(progress, 0.0, 1.0)
		var pulse: float = sin(time_sec * lerpf(6.5, 26.0, urgency * urgency)) * 0.5 + 0.5
		var ring_col: Color = col_idle.lerp(col_armed, urgency * 0.55 + pulse * 0.45)
		ring_col.a *= fade_alpha

		var halo_col := Color(0.84, 0.66, 1.0, 0.30 * fade_alpha * (0.65 + pulse * 0.35))
		var fill_c: Color = col_fill
		fill_c.a *= fade_alpha * (0.65 + urgency * 0.80)

		draw_circle(Vector2.ZERO, radius, fill_c)

		var rot_offset: float = time_sec * lerpf(0.38, 1.50, urgency)
		var step_ang: float = TAU / float(maxi(dash_count, 8))
		var dash_arc: float = step_ang * 0.48
		for i: int in range(dash_count):
			var a0: float = rot_offset + float(i) * step_ang
			var a1: float = a0 + dash_arc
			var p0 := Vector2(cos(a0), sin(a0)) * radius
			var p1 := Vector2(cos(a1), sin(a1)) * radius
			draw_line(p0, p1, halo_col, 4.0, false)
			draw_line(p0, p1, ring_col, 2.0, false)

		# Inner converging crystal timing ring
		var inner_r: float = lerpf(radius * 0.94, 8.0, urgency)
		var inner_col := Color(ring_col.r, ring_col.g, ring_col.b, 0.42 * fade_alpha)
		var inner_steps: int = 20
		var inner_step_ang: float = TAU / float(inner_steps)
		for j: int in range(inner_steps):
			var ia0: float = -rot_offset * 0.85 + float(j) * inner_step_ang
			var ia1: float = ia0 + inner_step_ang * 0.40
			draw_line(Vector2(cos(ia0), sin(ia0)) * inner_r, Vector2(cos(ia1), sin(ia1)) * inner_r, inner_col, 1.5, false)

		# Diamond crystal center crosshair
		var c_sz: float = 6.5 + pulse * 2.2
		var d_pts := PackedVector2Array([
			Vector2(0.0, -c_sz),
			Vector2(c_sz, 0.0),
			Vector2(0.0, c_sz),
			Vector2(-c_sz, 0.0),
			Vector2(0.0, -c_sz),
		])
		draw_polyline(d_pts, ring_col, 1.5, false)

		var dist_to_center: float = proj_offset.length()
		if dist_to_center > 18.0:
			var seg_len: float = 10.0
			var dir_to_proj: Vector2 = proj_offset / dist_to_center
			var d: float = 10.0
			var guide_col := Color(ring_col.r, ring_col.g, ring_col.b, 0.34 * fade_alpha)
			while d < dist_to_center - 10.0:
				var gp0: Vector2 = dir_to_proj * d
				var gp1: Vector2 = dir_to_proj * minf(d + 4.0, dist_to_center - 10.0)
				draw_line(gp0, gp1, guide_col, 1.5, false)
				d += seg_len


func _ready() -> void:
	z_index = 13
	collision_layer = 0
	collision_mask = hit_mask
	monitoring = true
	monitorable = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	direction = direction.normalized()
	rotation = direction.angle()
	if _detonation_target_world == Vector2.ZERO:
		_detonation_target_world = global_position + direction * max_travel_distance

	_setup_crystal_visual()
	_setup_wake_particles()
	_setup_indicator()
	_setup_light()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func launch(spawn_pos: Vector2, launch_dir: Vector2, owner_ship: Node2D) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized()
	shooter = owner_ship
	rotation = direction.angle()
	_detonation_target_world = spawn_pos + direction * max_travel_distance
	if _indicator_node != null:
		_indicator_node.global_position = _detonation_target_world


func _setup_crystal_visual() -> void:
	_crystal_rect = ColorRect.new()
	_crystal_rect.name = "CrystalNukeVisual"
	_crystal_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crystal_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var csz := Vector2(64.0, 48.0)
	_crystal_rect.size = csz
	_crystal_rect.position = -csz * 0.5
	add_child(_crystal_rect)

	if ResourceLoader.exists(CRYSTAL_SHADER_PATH):
		_crystal_mat = ShaderMaterial.new()
		_crystal_mat.shader = load(CRYSTAL_SHADER_PATH) as Shader
		_crystal_mat.set_shader_parameter(&"canvas_size", csz)
		_crystal_mat.set_shader_parameter(&"arm_progress", 0.0)
		_crystal_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_crystal_rect.material = _crystal_mat


func _setup_wake_particles() -> void:
	_wake_particles = CPUParticles2D.new()
	_wake_particles.name = "CrystalWakeMotes"
	_wake_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_wake_particles.texture = _get_spark_texture()
	_wake_particles.position = Vector2(-10.0, 0.0)
	_wake_particles.local_coords = false
	_wake_particles.amount = 24
	_wake_particles.lifetime = 0.36
	_wake_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_wake_particles.emission_sphere_radius = 6.0
	_wake_particles.direction = Vector2(-1.0, 0.0)
	_wake_particles.spread = 45.0
	_wake_particles.gravity = Vector2.ZERO
	_wake_particles.initial_velocity_min = 30.0
	_wake_particles.initial_velocity_max = 95.0
	_wake_particles.scale_amount_min = 0.8
	_wake_particles.scale_amount_max = 1.6
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 0.92, 1.0),
		Color(1.0, 0.92, 0.45, 0.95),
		Color(0.84, 0.66, 1.0, 0.70),
		Color(0.52, 0.28, 0.88, 0.0),
	])
	_wake_particles.color_ramp = ramp
	add_child(_wake_particles)


func _setup_indicator() -> void:
	_indicator_node = _PhotonAoEIndicator.new()
	_indicator_node.name = "PhotonBlastIndicator"
	_indicator_node.top_level = true
	_indicator_node.z_index = 8
	_indicator_node.radius = blast_radius
	_indicator_node.dash_count = indicator_dash_count
	_indicator_node.col_idle = indicator_color_idle
	_indicator_node.col_armed = indicator_color_armed
	_indicator_node.col_fill = indicator_fill_color
	_indicator_node.global_position = _detonation_target_world
	add_child(_indicator_node)


func _setup_light() -> void:
	_light = PointLight2D.new()
	_light.name = "PhotonNukeGlow"
	_light.texture = _get_radial_light_texture()
	_light.color = Color(1.0, 0.92, 0.48, 1.0)
	_light.energy = 1.85
	_light.texture_scale = 1.45
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.range_item_cull_mask = 3
	add_child(_light)


func _physics_process(delta: float) -> void:
	if _detonated:
		return

	_age += delta
	var step_dist: float = speed * delta
	var remaining: float = max_travel_distance - _traveled
	var actual_step: float = minf(step_dist, remaining)
	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos + direction * actual_step

	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var col_obj: Object = hit["collider"]
		if col_obj is Node and not _is_from_shooter(col_obj as Node):
			global_position = hit["position"]
			_trigger_two_phase_detonation()
			return

	global_position = next_pos
	_traveled += actual_step

	var ratio: float = clampf(_traveled / maxf(max_travel_distance, 1.0), 0.0, 1.0)
	if _crystal_mat != null:
		_crystal_mat.set_shader_parameter(&"arm_progress", ratio)
	if _indicator_node != null:
		_indicator_node.global_position = _detonation_target_world
		_indicator_node.progress = ratio
		_indicator_node.time_sec = _age
		_indicator_node.proj_offset = global_position - _detonation_target_world
		_indicator_node.queue_redraw()
	if _light != null:
		_light.energy = 1.8 + ratio * 1.2 + sin(_age * lerpf(8.0, 26.0, ratio)) * 0.35

	if _traveled >= max_travel_distance - 0.5:
		_trigger_two_phase_detonation()


func _on_body_entered(body: Node2D) -> void:
	if _detonated or _is_from_shooter(body):
		return
	_trigger_two_phase_detonation()


func _trigger_two_phase_detonation() -> void:
	if _detonated:
		return
	_detonated = true
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)

	if _crystal_rect != null:
		_crystal_rect.visible = false
	if _wake_particles != null:
		_wake_particles.emitting = false

	# Keep the dotted AoE circle dimly visible while the 2 beams spin up for Phase 2, then fade on Phase 2 blast!
	if _indicator_node != null:
		_indicator_node.global_position = global_position
		_indicator_node.progress = 1.0
		_indicator_node.proj_offset = Vector2.ZERO
		_indicator_node.queue_redraw()
		var ind_tw := create_tween()
		ind_tw.tween_interval(phase2_delay * 0.85)
		ind_tw.tween_method(
			func(a: float) -> void:
				if is_instance_valid(_indicator_node):
					_indicator_node.fade_alpha = a
					_indicator_node.queue_redraw(),
			1.0,
			0.0,
			0.22
		)

	# =========================================================================
	# PHASE 1: INSTANT CRYSTALLINE BLAST!
	# =========================================================================
	_apply_aoe_damage(phase1_damage, blast_knockback * 0.45)
	_spawn_burst_particles(22, 160.0)
	_trigger_shooter_shake(4.5)

	# Spawn 2-Phase Explosion Shader (Instant flash -> 2 rotating beams -> Solid Block Circle!)
	var canvas_px: float = maxf(ceilf(blast_radius * 2.38), 260.0)
	var exp_rect := ColorRect.new()
	exp_rect.name = "PhotonTwoPhaseExplosion"
	exp_rect.top_level = true
	exp_rect.z_index = 18
	exp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	exp_rect.size = Vector2(canvas_px, canvas_px)
	exp_rect.global_position = global_position - Vector2(canvas_px, canvas_px) * 0.5
	add_child(exp_rect)

	var exp_mat: ShaderMaterial = null
	if ResourceLoader.exists(EXPLOSION_SHADER_PATH):
		exp_mat = ShaderMaterial.new()
		exp_mat.shader = load(EXPLOSION_SHADER_PATH) as Shader
		exp_mat.set_shader_parameter(&"canvas_pixels", canvas_px)
		exp_mat.set_shader_parameter(&"pixel_size", 2.0)
		exp_mat.set_shader_parameter(&"blast_radius_px", blast_radius)
		exp_mat.set_shader_parameter(&"progress", 0.0)
		exp_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		exp_rect.material = exp_mat

	# =========================================================================
	# PHASE 2: DELAYED MAIN BLAST WHEN THE 2 ROTATING BEAMS MERGE INTO A SOLID BLOCK CIRCLE!
	# =========================================================================
	get_tree().create_timer(phase2_delay).timeout.connect(_execute_phase2_blast)

	# Animate Explosion Shader + Two-Peak PointLight2D Flash
	var tw := create_tween().set_parallel(true)
	if exp_mat != null:
		tw.tween_method(
			func(v: float) -> void:
				if is_instance_valid(exp_mat):
					exp_mat.set_shader_parameter(&"progress", v),
			0.0,
			1.0,
			explosion_duration
		).set_trans(Tween.TRANS_LINEAR)

	if _light != null:
		_light.color = Color(1.0, 0.94, 0.62, 1.0)
		_light.energy = 4.6
		_light.texture_scale = 3.2
		var light_seq := create_tween()
		# Phase 1 flash drops slightly while beams rotate -> then spikes blindingly on Phase 2 solid circle!
		light_seq.tween_property(_light, "energy", 2.2, phase2_delay * 0.85)
		light_seq.tween_property(_light, "energy", 7.8, 0.08)
		light_seq.tween_property(_light, "energy", 0.0, maxf(explosion_duration - phase2_delay, 0.35)) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	tw.finished.connect(queue_free)


func _execute_phase2_blast() -> void:
	if not is_inside_tree():
		return
	_apply_aoe_damage(phase2_damage, blast_knockback)
	_spawn_burst_particles(44, 320.0)
	_trigger_shooter_shake(10.0)
	if _light != null:
		_light.texture_scale = 5.4


func _spawn_burst_particles(count: int, max_vel: float) -> void:
	var burst := CPUParticles2D.new()
	burst.top_level = true
	burst.z_index = 19
	burst.global_position = global_position
	burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	burst.texture = _get_spark_texture()
	burst.one_shot = true
	burst.explosiveness = 0.94
	burst.amount = count
	burst.lifetime = 0.62
	burst.spread = 180.0
	burst.gravity = Vector2.ZERO
	burst.initial_velocity_min = max_vel * 0.35
	burst.initial_velocity_max = max_vel
	burst.damping_min = 160.0
	burst.damping_max = 280.0
	burst.scale_amount_min = 1.0
	burst.scale_amount_max = 2.2
	var b_ramp := Gradient.new()
	b_ramp.offsets = PackedFloat32Array([0.0, 0.30, 0.68, 1.0])
	b_ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 0.94, 1.0),
		Color(1.0, 0.94, 0.52, 1.0),
		Color(0.84, 0.66, 1.0, 0.82),
		Color(0.45, 0.24, 0.84, 0.0),
	])
	burst.color_ramp = b_ramp
	burst.emitting = true
	add_child(burst)


func _trigger_shooter_shake(max_shake: float) -> void:
	if is_instance_valid(shooter) and shooter.has_method(&"add_camera_shake"):
		var dist_to_player: float = shooter.global_position.distance_to(global_position)
		var shake_amt: float = clampf(1.0 - dist_to_player / 1200.0, 0.25, 1.0) * max_shake
		shooter.add_camera_shake(shake_amt)


func _apply_aoe_damage(base_dmg: float, knockback: float) -> void:
	var shape := CircleShape2D.new()
	shape.radius = blast_radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = hit_mask
	params.collide_with_bodies = true
	params.collide_with_areas = true
	params.exclude = _get_shooter_rids()

	var results: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(params, 64)
	var damaged_ids: Dictionary = {}

	for hit: Dictionary in results:
		var col_obj: Object = hit["collider"]
		if not (col_obj is Node):
			continue
		var node := col_obj as Node
		if _is_from_shooter(node):
			continue
		var iid: int = node.get_instance_id()
		if damaged_ids.has(iid):
			continue
		damaged_ids[iid] = true

		var target_pos: Vector2 = global_position
		if node is Node2D:
			target_pos = (node as Node2D).global_position
		var dist: float = global_position.distance_to(target_pos)
		var falloff: float = lerpf(1.0, edge_damage_ratio, clampf(dist / maxf(blast_radius, 1.0), 0.0, 1.0))
		var dmg: float = base_dmg * falloff

		if node is Asteroid:
			(node as Asteroid).take_damage(dmg, global_position)
		elif node is CapitalShipPart:
			(node as CapitalShipPart).take_damage(dmg, global_position)
		elif node.has_method(&"take_damage"):
			node.take_damage(dmg)

		if node.has_method(&"flash_impact_light"):
			node.flash_impact_light(global_position, Color(1.0, 0.92, 0.56, 1.0))

		if node is CharacterBody2D and dist > 1.0:
			var push_dir: Vector2 = (target_pos - global_position) / dist
			(node as CharacterBody2D).velocity += push_dir * knockback * falloff


func _is_from_shooter(node: Node) -> bool:
	if not is_instance_valid(shooter) or node == null:
		return false
	return node == shooter or shooter.is_ancestor_of(node)


func _get_shooter_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if not is_instance_valid(shooter):
		return rids
	if shooter is CollisionObject2D:
		rids.append((shooter as CollisionObject2D).get_rid())
	for child: Node in shooter.find_children("*", "CollisionObject2D", true, false):
		rids.append((child as CollisionObject2D).get_rid())
	return rids


static func _get_spark_texture() -> ImageTexture:
	if _shared_spark_tex == null:
		var img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		img.set_pixel(1, 0, Color(1.0, 0.96, 0.72, 0.9))
		img.set_pixel(0, 1, Color(0.90, 0.78, 1.0, 0.9))
		img.set_pixel(1, 1, Color(1.0, 1.0, 1.0, 1.0))
		img.set_pixel(2, 1, Color(0.90, 0.78, 1.0, 0.9))
		img.set_pixel(1, 2, Color(1.0, 0.96, 0.72, 0.9))
		_shared_spark_tex = ImageTexture.create_from_image(img)
	return _shared_spark_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.82, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 0.95, 1.0),
			Color(0.92, 0.82, 0.52, 0.78),
			Color(0.45, 0.30, 0.62, 0.32),
			Color(0.10, 0.06, 0.18, 0.06),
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
