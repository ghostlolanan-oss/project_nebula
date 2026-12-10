class_name EnemyProjectile
extends Area2D

const SHADER_PATH := "res://shaders/enemy_plasma_projectile.gdshader"
const CANVAS_PX := 80.0

@export var speed: float = 520.0
@export var damage: float = 12.0
@export var max_lifetime: float = 3.5

@export_group("Projectile Fadeout Control")
@export_range(0.02, 0.5, 0.01) var projectile_fade_duration: float = 0.08
@export_range(0.5, 4.0, 0.1) var projectile_shrink_curve: float = 1.6

@export_group("Impact Particle Control")
@export_range(0.1, 1.5, 0.02) var particle_duration: float = 0.38
@export_range(1, 20, 1) var particle_count: int = 12
@export_range(10.0, 180.0, 1.0) var particle_spread_deg: float = 58.0
@export_range(4.0, 36.0, 1.0) var particle_min_dist: float = 14.0
@export_range(8.0, 38.0, 1.0) var particle_max_dist: float = 28.0
@export_range(0.0, 10.0, 0.2) var particle_wave_amp: float = 3.8
@export_range(2.0, 40.0, 0.5) var particle_wave_freq: float = 18.0
@export_range(0.1, 0.95, 0.05) var particle_fade_start: float = 0.55

@export_group("Lighting")
@export var light_color: Color = Color(1.0, 0.70, 0.20, 1.0)
@export var light_base_energy: float = 1.4
@export var light_pulse_amp: float = 0.45
@export var light_pulse_speed: float = 11.0
@export var light_scale: float = 1.15
@export var impact_light_energy: float = 3.3
@export var impact_light_scale: float = 1.9

var direction: Vector2 = Vector2.UP
var shooter: Node2D = null

var _age: float = 0.0
var _live_light: PointLight2D = null
var _shader_mat: ShaderMaterial = null
var _hit_triggered: bool = false

static var _shared_light_tex: GradientTexture2D = null


func _ready() -> void:
	if z_index == 0:
		z_index = 10

	rotation = direction.angle()
	_ensure_visual()

	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	_live_light = PointLight2D.new()
	_live_light.texture = _get_radial_light_texture()
	_live_light.color = light_color
	_live_light.energy = light_base_energy
	_live_light.texture_scale = light_scale
	_live_light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(_live_light)


func _ensure_visual() -> void:
	var vis := get_node_or_null("Visual") as CanvasItem
	var half := CANVAS_PX * 0.5

	if vis is Control:
		var ctrl := vis as Control
		ctrl.custom_minimum_size = Vector2(CANVAS_PX, CANVAS_PX)
		ctrl.size = Vector2(CANVAS_PX, CANVAS_PX)
		ctrl.position = Vector2(-half, -half)
	elif vis == null:
		var rect := ColorRect.new()
		rect.name = "Visual"
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.custom_minimum_size = Vector2(CANVAS_PX, CANVAS_PX)
		rect.size = Vector2(CANVAS_PX, CANVAS_PX)
		rect.position = Vector2(-half, -half)
		add_child(rect)
		vis = rect

	if ResourceLoader.exists(SHADER_PATH):
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = load(SHADER_PATH) as Shader
		_apply_shader_params()
		vis.material = _shader_mat
	else:
		push_error("EnemyProjectile: Shader not found at '%s'." % SHADER_PATH)


func _apply_shader_params() -> void:
	if _shader_mat == null:
		return

	var total_dur := maxf(particle_duration, projectile_fade_duration)
	var fade_end_ratio := clampf(projectile_fade_duration / maxf(total_dur, 0.01), 0.02, 1.0)

	_shader_mat.set_shader_parameter("canvas_pixels", CANVAS_PX)
	_shader_mat.set_shader_parameter("projectile_fade_end", fade_end_ratio)
	_shader_mat.set_shader_parameter("projectile_shrink_curve", projectile_shrink_curve)

	_shader_mat.set_shader_parameter("particle_count", particle_count)
	_shader_mat.set_shader_parameter("particle_spread_deg", particle_spread_deg)
	_shader_mat.set_shader_parameter("particle_min_dist", particle_min_dist)
	_shader_mat.set_shader_parameter("particle_max_dist", particle_max_dist)
	_shader_mat.set_shader_parameter("particle_wave_amp", particle_wave_amp)
	_shader_mat.set_shader_parameter("particle_wave_freq", particle_wave_freq)
	_shader_mat.set_shader_parameter("particle_fade_start", particle_fade_start)

	_shader_mat.set_shader_parameter("impact_progress", 0.0)
	_shader_mat.set_shader_parameter("seed", randf() * 100.0)


func launch(spawn_pos: Vector2, launch_dir: Vector2, owner_ship: Node2D) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized()
	shooter = owner_ship
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	if _hit_triggered:
		return

	_age += delta
	if _age >= max_lifetime:
		_fade_out_on_timeout()
		return

	direction = direction.normalized()
	rotation = direction.angle()

	var prev_pos := global_position
	var next_pos := prev_pos + direction * speed * delta

	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit["collider"]
		if collider is Node and not _is_from_shooter(collider as Node) and not (collider is EnemyProjectile):
			global_position = hit["position"]
			var hit_normal: Vector2 = hit["normal"]
			if hit_normal.length_squared() < 0.01:
				hit_normal = -direction
			_handle_hit(collider as Node, hit_normal)
			return

	global_position = next_pos

	if _live_light:
		var pulse := sin(_age * light_pulse_speed) * 0.5 + 0.5
		_live_light.energy = light_base_energy + pulse * light_pulse_amp


func _fade_out_on_timeout() -> void:
	_hit_triggered = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

	var tween := create_tween().set_parallel(true)
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("particle_count", 0)
		_shader_mat.set_shader_parameter("projectile_fade_end", 1.0)
		tween.tween_method(
			func(val: float) -> void:
				if is_instance_valid(_shader_mat):
					_shader_mat.set_shader_parameter("impact_progress", val),
			0.002,
			1.0,
			projectile_fade_duration
		)
	if is_instance_valid(_live_light):
		tween.tween_property(_live_light, "energy", 0.0, projectile_fade_duration)
	tween.finished.connect(queue_free)


func _is_from_shooter(node: Node) -> bool:
	if not is_instance_valid(shooter) or node == null:
		return false
	return node == shooter or shooter.is_ancestor_of(node)


func _get_shooter_rids() -> Array[RID]:
	var excluded_rids: Array[RID] = []
	if not is_instance_valid(shooter):
		shooter = null
		return excluded_rids

	if shooter is CollisionObject2D:
		excluded_rids.append(shooter.get_rid())
	for child in shooter.find_children("*", "CollisionObject2D", true, false):
		excluded_rids.append((child as CollisionObject2D).get_rid())
	return excluded_rids
	

func _on_body_entered(body: Node2D) -> void:
	if _hit_triggered or _is_from_shooter(body):
		return
	_handle_hit(body, -direction)


func _on_area_entered(area: Area2D) -> void:
	if _hit_triggered or _is_from_shooter(area) or area is EnemyProjectile:
		return
	_handle_hit(area, -direction)


func _handle_hit(target: Node, surface_normal: Vector2) -> void:
	_hit_triggered = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)

	if target is Asteroid:
		(target as Asteroid).take_damage(damage, global_position)
	elif target.has_method("take_damage"):
		target.take_damage(damage)

	if target.has_method("flash_impact_light"):
		target.flash_impact_light(global_position, light_color)

	var local_rebound := surface_normal.rotated(-rotation).normalized()
	var total_dur := maxf(particle_duration, projectile_fade_duration)

	var tween := create_tween().set_parallel(true)

	if _shader_mat != null:
		_apply_shader_params()
		_shader_mat.set_shader_parameter("rebound_dir", local_rebound)
		tween.tween_method(
			func(val: float) -> void:
				if is_instance_valid(_shader_mat):
					_shader_mat.set_shader_parameter("impact_progress", val),
			0.002,
			1.0,
			total_dur
		).set_trans(Tween.TRANS_LINEAR)

	if is_instance_valid(_live_light):
		_live_light.energy = impact_light_energy
		_live_light.texture_scale = impact_light_scale
		tween.tween_property(_live_light, "energy", 0.0, total_dur * 0.85) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(_live_light, "texture_scale", impact_light_scale * 1.35, total_dur * 0.85) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	tween.finished.connect(queue_free)


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.80, 0.95])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.70, 0.60, 0.42, 0.70),
			Color(0.28, 0.20, 0.10, 0.28),
			Color(0.06, 0.04, 0.02, 0.06),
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
