class_name OutpostRedOrb
extends Area2D

const SHADER_PATH := "res://shaders/outpost_red_orb.gdshader"

@export var speed: float = 440.0
@export var damage: float = 12.0
@export var max_lifetime: float = 4.2
@export var orb_canvas_size: float = 20.0
@export var orb_radius: float = 6.8
@export_flags_2d_physics var hit_mask: int = 3 # Layer 1 (Player) + Layer 2 (Asteroid)

var direction: Vector2 = Vector2.RIGHT
var shooter: Node2D = null

var _age: float = 0.0
var _impacted: bool = false
var _impact_timer: float = 0.0
var _impact_duration: float = 0.16
var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _light: PointLight2D = null

static var _cached_shader: Shader = null
static var _cached_light_tex: GradientTexture2D = null


func _ready() -> void:
	z_as_relative = false
	z_index = 4
	collision_layer = 0
	collision_mask = hit_mask
	monitoring = true
	monitorable = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_setup_visuals()
	_setup_light()

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func launch(
	spawn_pos: Vector2,
	launch_dir: Vector2,
	owner_node: Node2D,
	override_speed: float = -1.0,
	override_damage: float = -1.0
) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized() if launch_dir.length_squared() > 0.0001 else Vector2.RIGHT
	shooter = owner_node
	if override_speed > 0.0:
		speed = override_speed
	if override_damage > 0.0:
		damage = override_damage
	rotation = 0.0


func _setup_visuals() -> void:
	if _cached_shader == null and ResourceLoader.exists(SHADER_PATH):
		_cached_shader = load(SHADER_PATH) as Shader

	_rect = ColorRect.new()
	_rect.name = "OrbVisual"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.size = Vector2(orb_canvas_size, orb_canvas_size)
	_rect.position = -_rect.size * 0.5
	if _cached_shader != null:
		_mat = ShaderMaterial.new()
		_mat.shader = _cached_shader
		_mat.set_shader_parameter(&"canvas_pixels", orb_canvas_size)
		_mat.set_shader_parameter(&"orb_radius", orb_radius)
		_mat.set_shader_parameter(&"impact_progress", 0.0)
		_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_rect.material = _mat
	else:
		_rect.color = Color("#ff2a3c")
	add_child(_rect)


func _setup_light() -> void:
	if _cached_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.36, 0.36, 1.0),
			Color(0.85, 0.12, 0.18, 0.45),
			Color(0.0, 0.0, 0.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_cached_light_tex = tex

	_light = PointLight2D.new()
	_light.name = "OrbGlow"
	_light.texture = _cached_light_tex
	_light.color = Color(1.0, 0.22, 0.26, 1.0)
	_light.energy = 1.15
	_light.texture_scale = 0.72
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.range_item_cull_mask = 3
	add_child(_light)


func _physics_process(delta: float) -> void:
	if _impacted:
		_impact_timer += delta
		var t: float = clampf(_impact_timer / maxf(_impact_duration, 0.01), 0.0, 1.0)
		if _mat != null:
			_mat.set_shader_parameter(&"impact_progress", t)
		if _light != null:
			_light.energy = lerpf(2.2, 0.0, t)
		if _impact_timer >= _impact_duration:
			queue_free()
		return

	_age += delta
	if _age >= max_lifetime:
		queue_free()
		return

	var prev_pos: Vector2 = global_position
	var next_pos: Vector2 = prev_pos + direction * (speed * delta)

	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, hit_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var col_obj: Object = hit["collider"]
		if col_obj is Node and not _is_from_shooter(col_obj as Node):
			global_position = hit["position"] as Vector2
			_trigger_hit(col_obj as Node, global_position)
			return

	global_position = next_pos


func _on_body_entered(body: Node2D) -> void:
	if _impacted or _is_from_shooter(body):
		return
	_trigger_hit(body, global_position)


func _trigger_hit(target_node: Node, hit_pos: Vector2) -> void:
	if _impacted:
		return
	_impacted = true
	_impact_timer = 0.0
	set_deferred(&"monitoring", false)

	if target_node is Asteroid:
		(target_node as Asteroid).take_damage(damage, hit_pos)
	elif target_node is CapitalShipPart:
		(target_node as CapitalShipPart).take_damage(damage, hit_pos)
	elif target_node.has_method(&"take_damage"):
		target_node.call(&"take_damage", damage)

	if target_node.has_method(&"flash_impact_light"):
		target_node.call(&"flash_impact_light", hit_pos, Color(1.0, 0.24, 0.28, 1.0))

	if _mat != null:
		_mat.set_shader_parameter(&"impact_progress", 0.01)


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
