class_name BurstLaserProjectile
extends Area2D

const SHADER_PATH := "res://shaders/burst_laser_projectile.gdshader"

@export var speed: float = 1480.0
## Guarantees the bolt always outruns fast dogfighters by at least this much forward speed.
@export var min_speed_above_shooter: float = 950.0
@export var damage: float = 8.0
@export var max_lifetime: float = 1.8

@export_group("Visual Pulse Shape")
@export var canvas_size: Vector2 = Vector2(72.0, 48.0)
@export_range(10.0, 44.0, 1.0) var bolt_length: float = 26.0
@export_range(1.0, 6.0, 0.5) var bolt_half_width: float = 2.5
@export_range(2.0, 24.0, 1.0) var tail_length: float = 12.0
@export_range(0.08, 0.60, 0.02) var impact_duration: float = 0.22
@export_range(0, 14, 1) var spark_count: int = 8
@export_range(8.0, 32.0, 1.0) var spark_max_dist: float = 20.0

@export_group("Lighting")
@export var enable_light: bool = true
@export var light_color: Color = Color(1.0, 0.20, 0.16, 1.0)
@export var light_energy: float = 1.35
@export var light_scale: float = 0.95
@export var impact_light_energy: float = 2.6

var direction: Vector2 = Vector2.RIGHT
var shooter: Node2D = null

var _age: float = 0.0
var _visual: ColorRect = null
var _shader_mat: ShaderMaterial = null
var _live_light: PointLight2D = null
var _hit_triggered: bool = false

static var _shared_light_tex: GradientTexture2D = null


func _ready() -> void:
	if z_index == 0:
		z_index = 10

	# Never collide with player shots mid-air; only detect Player (Layer 1) + Asteroid (Layer 2)
	collision_layer = 0
	if collision_mask == 0:
		collision_mask = 3
	monitoring = true
	monitorable = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	direction = direction.normalized()
	rotation = direction.angle()
	_ensure_visual()
	if enable_light:
		_ensure_light()

	body_entered.connect(_on_body_entered)


func launch(spawn_pos: Vector2, launch_dir: Vector2, owner_ship: Node2D, shooter_forward_speed: float = 0.0) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized()
	shooter = owner_ship
	rotation = direction.angle()
	if shooter_forward_speed > 0.0:
		speed = maxf(speed, shooter_forward_speed + min_speed_above_shooter)


func _ensure_visual() -> void:
	_visual = get_node_or_null("Visual") as ColorRect
	if _visual == null:
		_visual = ColorRect.new()
		_visual.name = "Visual"
		_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_visual)

	_visual.size = canvas_size
	_visual.position = -canvas_size * 0.5

	if ResourceLoader.exists(SHADER_PATH):
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = load(SHADER_PATH) as Shader
		_shader_mat.set_shader_parameter(&"canvas_size", canvas_size)
		_shader_mat.set_shader_parameter(&"bolt_length", bolt_length)
		_shader_mat.set_shader_parameter(&"bolt_half_width", bolt_half_width)
		_shader_mat.set_shader_parameter(&"tail_length", tail_length)
		_shader_mat.set_shader_parameter(&"spark_count", spark_count)
		_shader_mat.set_shader_parameter(&"spark_max_dist", spark_max_dist)
		_shader_mat.set_shader_parameter(&"impact_progress", 0.0)
		_shader_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_visual.material = _shader_mat
	else:
		push_error("BurstLaserProjectile: Shader not found at '%s'." % SHADER_PATH)


func _ensure_light() -> void:
	_live_light = PointLight2D.new()
	_live_light.name = "LaserGlow"
	_live_light.texture = _get_radial_light_texture()
	_live_light.color = light_color
	_live_light.energy = light_energy
	_live_light.texture_scale = light_scale
	_live_light.blend_mode = Light2D.BLEND_MODE_ADD
	_live_light.range_item_cull_mask = 3
	add_child(_live_light)


func _physics_process(delta: float) -> void:
	if _hit_triggered:
		return

	_age += delta
	if _age >= max_lifetime:
		queue_free()
		return

	direction = direction.normalized()
	rotation = direction.angle()

	var prev_pos := global_position
	var next_pos := prev_pos + direction * speed * delta

	# Swept raycast prevents tunneling at 1480+ px/s
	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var collider: Object = hit["collider"]
		if collider is Node and not _is_from_shooter(collider as Node):
			global_position = hit["position"]
			var hit_normal: Vector2 = hit["normal"]
			if hit_normal.length_squared() < 0.01:
				hit_normal = -direction
			_handle_hit(collider as Node, hit_normal)
			return

	global_position = next_pos


func _on_body_entered(body: Node2D) -> void:
	if _hit_triggered or _is_from_shooter(body):
		return
	_handle_hit(body, -direction)


func _handle_hit(target: Node, surface_normal: Vector2) -> void:
	_hit_triggered = true
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)

	if target is Asteroid:
		(target as Asteroid).take_damage(damage, global_position)
	elif target.has_method(&"take_damage"):
		target.take_damage(damage)

	if target.has_method(&"flash_impact_light"):
		target.flash_impact_light(global_position, light_color)

	var local_rebound := surface_normal.rotated(-rotation).normalized()
	var tw := create_tween().set_parallel(true)

	if _shader_mat != null:
		_shader_mat.set_shader_parameter(&"rebound_dir", local_rebound)
		tw.tween_method(
			func(val: float) -> void:
				if is_instance_valid(_shader_mat):
					_shader_mat.set_shader_parameter(&"impact_progress", val),
			0.002,
			1.0,
			impact_duration
		).set_trans(Tween.TRANS_LINEAR)

	if is_instance_valid(_live_light):
		_live_light.energy = impact_light_energy
		tw.tween_property(_live_light, "energy", 0.0, impact_duration) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	tw.finished.connect(queue_free)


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
			Color(0.88, 0.42, 0.36, 0.72),
			Color(0.45, 0.09, 0.11, 0.28),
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
