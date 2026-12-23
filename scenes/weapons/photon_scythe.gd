class_name PhotonScytheSlash
extends Node2D

const SHADER_PATH := "res://shaders/photon_scythe.gdshader"

@export var blade_reach_px: float = 104.0
@export var inner_hit_radius_px: float = 26.0
@export var canvas_pixels: float = 240.0
@export var swing_duration: float = 0.34
@export var damage: float = 34.0
@export var knockback_force: float = 240.0
@export_flags_2d_physics var hit_mask: int = 14

var shooter: Node2D = null
## -1.0 = Left Swing, +1.0 = Right Swing, 0.0 = Dual Both-Directions Finisher!
var swing_mode: float = -1.0
var is_finisher: bool = false

var _age: float = 0.0
var _rects: Array[ColorRect] = []
var _mats: Array[ShaderMaterial] = []
var _light: PointLight2D = null
var _damaged_ids: Dictionary = {}

static var _shared_light_tex: GradientTexture2D = null
static var _shared_shard_tex: ImageTexture = null


func setup(owner_ship: Node2D, mode: float, finisher: bool = false) -> void:
	shooter = owner_ship
	swing_mode = mode
	is_finisher = finisher
	if is_finisher:
		damage = 52.0
		swing_duration = 0.42
		blade_reach_px = 114.0
		canvas_pixels = 260.0
		knockback_force = 340.0


func _ready() -> void:
	z_index = 16
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_setup_visuals()
	_setup_light()
	_spawn_prism_shard_particles()


func _setup_visuals() -> void:
	var dirs: Array[float] = []
	if is_finisher or absf(swing_mode) < 0.1:
		# Combo Hit 3: BOTH directions simultaneously (crossing left & right crystal scythes!)
		dirs = [-1.0, 1.0]
	else:
		dirs = [1.0 if swing_mode > 0.0 else -1.0]

	var shader_res: Shader = load(SHADER_PATH) as Shader if ResourceLoader.exists(SHADER_PATH) else null
	for idx: int in range(dirs.size()):
		var rect := ColorRect.new()
		rect.name = "ScytheVisual_%d" % idx
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.size = Vector2(canvas_pixels, canvas_pixels)
		rect.position = -Vector2(canvas_pixels, canvas_pixels) * 0.5
		add_child(rect)
		_rects.append(rect)

		if shader_res != null:
			var mat := ShaderMaterial.new()
			mat.shader = shader_res
			mat.set_shader_parameter(&"canvas_pixels", canvas_pixels)
			mat.set_shader_parameter(&"pixel_size", 2.0)
			mat.set_shader_parameter(&"blade_reach_px", blade_reach_px)
			mat.set_shader_parameter(&"progress", 0.0)
			mat.set_shader_parameter(&"swing_dir", dirs[idx])
			mat.set_shader_parameter(&"finisher_boost", 1.0 if is_finisher else 0.0)
			mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0 + float(idx) * 19.3)
			rect.material = mat
			_mats.append(mat)


func _setup_light() -> void:
	_light = PointLight2D.new()
	_light.name = "ScythePrismLight"
	_light.texture = _get_radial_light_texture()
	_light.color = Color(0.92, 0.78, 1.0, 1.0) if not is_finisher else Color(1.0, 0.94, 0.78, 1.0)
	_light.energy = 2.6 if not is_finisher else 3.8
	_light.texture_scale = 2.4 if not is_finisher else 3.1
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.range_item_cull_mask = 3
	_light.position = Vector2(0.0, -blade_reach_px * 0.52)
	add_child(_light)


func _spawn_prism_shard_particles() -> void:
	var shards := CPUParticles2D.new()
	shards.name = "CrystalShardMotes"
	shards.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shards.texture = _get_shard_texture()
	shards.local_coords = false
	shards.position = Vector2(0.0, -blade_reach_px * 0.55)
	shards.one_shot = true
	shards.explosiveness = 0.65
	shards.amount = 26 if not is_finisher else 44
	shards.lifetime = 0.48
	shards.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	shards.emission_sphere_radius = blade_reach_px * 0.45
	shards.direction = Vector2(0.0, -1.0)
	shards.spread = 115.0
	shards.gravity = Vector2.ZERO
	shards.initial_velocity_min = 45.0
	shards.initial_velocity_max = 175.0
	shards.damping_min = 110.0
	shards.damping_max = 220.0
	shards.scale_amount_min = 0.85
	shards.scale_amount_max = 1.65

	# Prismatic light yellow -> light cyan -> light purple -> magenta fade
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 0.80, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.00, 1.00, 0.96, 1.0),
		Color(1.00, 0.94, 0.62, 0.95),
		Color(0.64, 0.95, 1.00, 0.88),
		Color(0.92, 0.66, 1.00, 0.65),
		Color(1.00, 0.62, 0.92, 0.0),
	])
	shards.color_ramp = ramp
	shards.emitting = true
	add_child(shards)


func _physics_process(delta: float) -> void:
	_age += delta
	var t: float = clampf(_age / maxf(swing_duration, 0.01), 0.0, 1.0)

	for mat: ShaderMaterial in _mats:
		if is_instance_valid(mat):
			mat.set_shader_parameter(&"progress", t)

	if _light != null:
		var env: float = sin(t * PI)
		_light.energy = (2.8 if not is_finisher else 4.2) * env

	# Active sweeping arc hit detection during the middle slash frames (0.12 .. 0.78)
	if t >= 0.12 and t <= 0.78:
		_check_arc_hits()

	if t >= 1.0:
		queue_free()


func _check_arc_hits() -> void:
	var shape := CircleShape2D.new()
	shape.radius = blade_reach_px * 1.04
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, global_position)
	params.collision_mask = hit_mask
	params.collide_with_bodies = true
	params.collide_with_areas = true
	params.exclude = _get_shooter_rids()

	var results: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(params, 48)
	var forward: Vector2 = -global_transform.y.normalized()

	for hit: Dictionary in results:
		var col_obj: Object = hit["collider"]
		if not (col_obj is Node):
			continue
		var node := col_obj as Node
		if _is_from_shooter(node):
			continue
		var iid: int = node.get_instance_id()
		if _damaged_ids.has(iid):
			continue

		var target_pos: Vector2 = global_position
		if node is Node2D:
			target_pos = (node as Node2D).global_position
		var to_target: Vector2 = target_pos - global_position
		var dist: float = to_target.length()
		if dist > 4.0:
			var dir_to_target: Vector2 = to_target / dist
			# Wide 220-degree front scythe arc (dot >= -0.35 covers +-110 deg cleanly!)
			if forward.dot(dir_to_target) < -0.38:
				continue

		_damaged_ids[iid] = true
		var hit_point: Vector2 = global_position + to_target.limit_length(blade_reach_px * 0.85)
		if node is Asteroid:
			(node as Asteroid).take_damage(damage, hit_point)
		elif node is CapitalShipPart:
			(node as CapitalShipPart).take_damage(damage, hit_point)
		elif node.has_method(&"take_damage"):
			node.take_damage(damage)

		if node.has_method(&"flash_impact_light"):
			node.flash_impact_light(hit_point, Color(0.92, 0.78, 1.0, 1.0))

		if node is CharacterBody2D and dist > 1.0:
			var push_dir: Vector2 = (to_target / dist + forward * 0.45).normalized()
			(node as CharacterBody2D).velocity += push_dir * knockback_force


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


static func _get_shard_texture() -> ImageTexture:
	if _shared_shard_tex == null:
		# Crisp 4x4 polygonal crystal diamond shard!
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		img.set_pixel(1, 0, Color(1.0, 1.0, 1.0, 0.9))
		img.set_pixel(2, 0, Color(0.95, 0.90, 1.0, 0.7))
		img.set_pixel(0, 1, Color(0.95, 0.90, 1.0, 0.8))
		img.set_pixel(1, 1, Color(1.0, 1.0, 1.0, 1.0))
		img.set_pixel(2, 1, Color(1.0, 1.0, 1.0, 1.0))
		img.set_pixel(3, 1, Color(0.95, 0.90, 1.0, 0.8))
		img.set_pixel(1, 2, Color(1.0, 1.0, 1.0, 0.95))
		img.set_pixel(2, 2, Color(0.95, 0.90, 1.0, 0.85))
		img.set_pixel(1, 3, Color(0.90, 0.85, 1.0, 0.75))
		_shared_shard_tex = ImageTexture.create_from_image(img)
	return _shared_shard_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.30, 0.62, 0.88, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.98, 1.0, 1.0),
			Color(0.85, 0.72, 1.0, 0.72),
			Color(0.45, 0.36, 0.72, 0.28),
			Color(0.12, 0.08, 0.24, 0.05),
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
