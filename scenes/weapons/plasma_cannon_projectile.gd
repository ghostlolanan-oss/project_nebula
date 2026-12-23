class_name PlasmaCannonProjectile
extends Area2D

const SHADER_PATH := "res://shaders/plasma_cannon_projectile.gdshader"

@export var speed: float = 980.0
@export var damage: float = 24.0
@export var max_lifetime: float = 1.85
## Hits Asteroid (2) + Enemies (4) + Dogfighters/CapitalParts (8) = 14
@export_flags_2d_physics var hit_mask: int = 14

@export_group("Visual & Burning Trail")
@export var canvas_size: Vector2 = Vector2(96.0, 48.0)
@export var orb_radius_px: float = 8.5
@export var trail_length_px: float = 44.0
@export var orb_offset_x_px: float = 18.0
@export var impact_duration: float = 0.28

@export_group("Lighting")
@export var light_color: Color = Color(1.0, 0.62, 0.16, 1.0)
@export var light_energy: float = 1.55
@export var light_scale: float = 1.15
@export var impact_light_energy: float = 3.2

var direction: Vector2 = Vector2.RIGHT
var shooter: Node2D = null

var _age: float = 0.0
var _visual: ColorRect = null
var _mat: ShaderMaterial = null
var _trail_particles: CPUParticles2D = null
var _light: PointLight2D = null
var _hit_triggered: bool = false

static var _shared_light_tex: GradientTexture2D = null
static var _shared_pixel_tex: ImageTexture = null


func _ready() -> void:
	z_index = 12
	collision_layer = 0
	collision_mask = hit_mask
	monitoring = true
	monitorable = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	direction = direction.normalized()
	rotation = direction.angle()
	_setup_visual()
	_setup_trail_particles()
	_setup_light()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)


func launch(spawn_pos: Vector2, launch_dir: Vector2, owner_ship: Node2D, inherited_vel: Vector2 = Vector2.ZERO) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized()
	shooter = owner_ship
	rotation = direction.angle()
	# Ensure shot cleanly outruns the player ship even at max forward speed
	var fwd_speed := maxf(0.0, inherited_vel.dot(direction))
	speed = maxf(speed, fwd_speed + 680.0)


func _setup_visual() -> void:
	_visual = get_node_or_null("Visual") as ColorRect
	if _visual == null:
		_visual = ColorRect.new()
		_visual.name = "Visual"
		_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_visual)

	_visual.size = canvas_size
	# Align orb_center (at +orb_offset_x_px inside the rect) directly onto node origin (0, 0)
	_visual.position = Vector2(-canvas_size.x * 0.5 - orb_offset_x_px, -canvas_size.y * 0.5)

	if ResourceLoader.exists(SHADER_PATH):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER_PATH) as Shader
		_mat.set_shader_parameter(&"canvas_size", canvas_size)
		_mat.set_shader_parameter(&"orb_radius_px", orb_radius_px)
		_mat.set_shader_parameter(&"trail_length_px", trail_length_px)
		_mat.set_shader_parameter(&"orb_offset_x_px", orb_offset_x_px)
		_mat.set_shader_parameter(&"impact_progress", 0.0)
		_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_visual.material = _mat


func _setup_trail_particles() -> void:
	_trail_particles = CPUParticles2D.new()
	_trail_particles.name = "BurnTrailParticles"
	_trail_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_trail_particles.texture = _get_pixel_texture()
	_trail_particles.position = Vector2(-orb_radius_px * 0.65, 0.0)
	_trail_particles.local_coords = false
	_trail_particles.amount = 28
	_trail_particles.lifetime = 0.28
	_trail_particles.preprocess = 0.0
	_trail_particles.explosiveness = 0.0
	_trail_particles.randomness = 0.35
	_trail_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	_trail_particles.emission_sphere_radius = 4.5
	_trail_particles.direction = Vector2(-1.0, 0.0)
	_trail_particles.spread = 28.0
	_trail_particles.gravity = Vector2.ZERO
	_trail_particles.initial_velocity_min = 45.0
	_trail_particles.initial_velocity_max = 135.0
	_trail_particles.damping_min = 120.0
	_trail_particles.damping_max = 220.0
	_trail_particles.scale_amount_min = 1.0
	_trail_particles.scale_amount_max = 2.0

	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.30, 0.68, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.00, 0.98, 0.78, 1.0),
		Color(1.00, 0.78, 0.18, 0.95),
		Color(0.96, 0.32, 0.06, 0.75),
		Color(0.42, 0.08, 0.04, 0.0),
	])
	_trail_particles.color_ramp = ramp
	add_child(_trail_particles)


func _setup_light() -> void:
	_light = PointLight2D.new()
	_light.name = "PlasmaGlow"
	_light.texture = _get_radial_light_texture()
	_light.color = light_color
	_light.energy = light_energy
	_light.texture_scale = light_scale
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.range_item_cull_mask = 3
	add_child(_light)


func _physics_process(delta: float) -> void:
	if _hit_triggered:
		return

	_age += delta
	if _age >= max_lifetime:
		_trigger_impact(null, global_position)
		return

	var prev_pos := global_position
	var next_pos := prev_pos + direction * speed * delta

	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var col_obj: Object = hit["collider"]
		if col_obj is Node and not _is_from_shooter(col_obj as Node):
			global_position = hit["position"]
			_trigger_impact(col_obj as Node, hit["position"])
			return

	global_position = next_pos
	if _light != null:
		_light.energy = light_energy + sin(_age * 14.0) * 0.30


func _on_body_entered(body: Node2D) -> void:
	if _hit_triggered or _is_from_shooter(body):
		return
	_trigger_impact(body, global_position)


func _on_area_entered(area: Area2D) -> void:
	if _hit_triggered or _is_from_shooter(area):
		return
	if area is PlasmaCannonProjectile or area is PlasmaNukeProjectile:
		return
	_trigger_impact(area, global_position)


func _trigger_impact(target: Node, hit_pos: Vector2) -> void:
	if _hit_triggered:
		return
	_hit_triggered = true
	set_deferred(&"monitoring", false)
	set_deferred(&"monitorable", false)

	if target != null and is_instance_valid(target):
		_apply_damage_to_target(target, damage, hit_pos)

	if _trail_particles != null:
		_trail_particles.emitting = false

	var tween := create_tween().set_parallel(true)
	if _mat != null:
		tween.tween_method(
			func(v: float) -> void:
				if is_instance_valid(_mat):
					_mat.set_shader_parameter(&"impact_progress", v),
			0.005,
			1.0,
			impact_duration
		)
	if _light != null:
		_light.energy = impact_light_energy
		_light.texture_scale = light_scale * 1.55
		tween.tween_property(_light, "energy", 0.0, impact_duration * 0.9) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# Keep alive slightly longer so trailing ember particles fade naturally
	var cleanup_delay := maxf(impact_duration, 0.30)
	get_tree().create_timer(cleanup_delay).timeout.connect(queue_free)


func _apply_damage_to_target(target: Node, amount: float, hit_pos: Vector2) -> void:
	if target is Asteroid:
		(target as Asteroid).take_damage(amount, hit_pos)
	elif target is CapitalShipPart:
		(target as CapitalShipPart).take_damage(amount, hit_pos)
	elif target.has_method(&"take_damage"):
		target.take_damage(amount)

	if target.has_method(&"flash_impact_light"):
		target.flash_impact_light(hit_pos, light_color)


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


static func _get_pixel_texture() -> ImageTexture:
	if _shared_pixel_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_shared_pixel_tex = ImageTexture.create_from_image(img)
	return _shared_pixel_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.28, 0.60, 0.88, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.72, 0.58, 0.36, 0.72),
			Color(0.28, 0.18, 0.08, 0.28),
			Color(0.05, 0.03, 0.01, 0.05),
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
