extends RigidBody2D
class_name ResourceChunk

const ASTEROID_SHADER := preload("res://shaders/pixel_asteroid_polygon2d.gdshader")

@export var resource_type: StringName = &"gray" # &"gray" or &"gold"
@export var amount: int = 1
@export var chunk_radius: float = 13.0
@export var vertex_count: int = 12

@onready var polygon: Polygon2D = $Polygon2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

static var _dummy_white_tex: ImageTexture
static var _shared_materials: Dictionary = {}

var chunk_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_highlighted: bool = false
var is_tethered: bool = false
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group(&"resource_chunks")

	# Float freely, slow down after ejection, keep tumbling slowly
	collision_layer = 4
	collision_mask = 0
	gravity_scale = 0.0
	lock_rotation = false
	can_sleep = false
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = 1.35
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp = 0.0

	polygon.antialiased = false
	polygon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	polygon.color = Color.WHITE
	polygon.material = _get_resource_material(resource_type)

	_generate_chunk()


func _process(delta: float) -> void:
	if is_highlighted or is_tethered:
		_pulse_time += delta
		queue_redraw()


func _draw() -> void:
	if not is_highlighted and not is_tethered:
		return

	# Counter-rotate so the pixel targeting brackets stay upright while the rock spins
	draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)

	var pulse := roundf(sin(_pulse_time * 7.0) * 1.5)
	var half := roundf(chunk_radius + 7.0 + pulse)
	var arm := 5.0
	var col := Color(1.0, 0.90, 0.35, 0.95) if resource_type == &"gold" else Color(0.55, 0.92, 1.0, 0.95)
	if is_tethered:
		col = Color(0.45, 1.0, 0.65, 0.95)

	# Four crisp pixel corner brackets
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := Vector2(sx * half, sy * half)
			draw_line(corner, corner + Vector2(-sx * arm, 0.0), col, 2.0, false)
			draw_line(corner, corner + Vector2(0.0, -sy * arm), col, 2.0, false)


func set_highlighted(active: bool) -> void:
	if is_highlighted == active:
		return
	is_highlighted = active
	# Subtle brightness lift on the targeted chunk
	polygon.color = Color(1.18, 1.18, 1.18, 1.0) if active else Color.WHITE
	queue_redraw()


func update_star_light(star_pos: Vector2) -> void:
	star_world_pos = star_pos
	if polygon == null:
		return
	var to_star := star_world_pos - polygon.global_position
	var angle := to_star.angle() if to_star.length_squared() > 0.001 else -PI * 0.25
	polygon.set_instance_shader_parameter(&"light_angle", angle)


func _generate_chunk() -> void:
	if chunk_seed == 0:
		chunk_seed = randi()

	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed

	var aspect_x := rng.randf_range(0.75, 1.30)
	var aspect_y := rng.randf_range(0.75, 1.30)
	var phase_2 := rng.randf_range(0.0, TAU)
	var phase_3 := rng.randf_range(0.0, TAU)

	var perimeter := PackedVector2Array()
	perimeter.resize(vertex_count)
	var max_extent := 0.0

	for i in range(vertex_count):
		var angle := TAU * float(i) / float(vertex_count)
		var lobe := 1.0 + cos(angle * 2.0 + phase_2) * 0.16 + cos(angle * 3.0 + phase_3) * 0.12
		var p := Vector2(cos(angle) * aspect_x, sin(angle) * aspect_y) * (chunk_radius * lobe * 1.15)
		perimeter[i] = p
		max_extent = maxf(max_extent, p.length() * 0.86)

	_ensure_dummy_texture()
	polygon.texture = _dummy_white_tex
	polygon.texture_scale = Vector2.ONE
	polygon.texture_offset = Vector2.ZERO

	var fan_pts := PackedVector2Array()
	fan_pts.resize(vertex_count + 1)
	fan_pts[0] = Vector2.ZERO

	var fan_uvs := PackedVector2Array()
	fan_uvs.resize(vertex_count + 1)
	fan_uvs[0] = Vector2(0.0, 1.0)

	var tris: Array = []
	for i in range(vertex_count):
		fan_pts[i + 1] = perimeter[i]
		fan_uvs[i + 1] = Vector2(1.0, 1.0)
		tris.append(PackedInt32Array([0, i + 1, (i + 1) % vertex_count + 1]))

	polygon.polygon = fan_pts
	polygon.uv = fan_uvs
	polygon.polygons = tris

	var circle := CircleShape2D.new()
	circle.radius = chunk_radius
	collision_shape.shape = circle

	# Slow tumble so starlight shifts across the chunk's facets
	var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
	angular_velocity = spin_dir * rng.randf_range(0.25, 0.70)

	# Per-instance shader parameters matching pixel_asteroid_polygon2d.gdshader
	var seed_float := float(chunk_seed % 10000) * 0.137 + 1.0
	polygon.set_instance_shader_parameter(&"seed", seed_float)
	polygon.set_instance_shader_parameter(&"asteroid_radius", maxf(max_extent, 6.0))
	polygon.set_instance_shader_parameter(&"crater_density", 0.0) # Clean fractured ore chunk
	polygon.set_instance_shader_parameter(&"crater_scale", 0.03)
	polygon.set_instance_shader_parameter(&"roughness", rng.randf_range(0.48, 0.68))
	update_star_light(star_world_pos)


static func _get_resource_material(res_type: StringName) -> ShaderMaterial:
	if _shared_materials.has(res_type):
		return _shared_materials[res_type]

	var mat := ShaderMaterial.new()
	mat.shader = ASTEROID_SHADER
	mat.set_shader_parameter(&"pixel_size", 2.5)
	mat.set_shader_parameter(&"noise_scale", 0.075)
	mat.set_shader_parameter(&"fbm_octaves", 3)
	mat.set_shader_parameter(&"outline_width", 0.10)
	mat.set_shader_parameter(&"edge_roughness", 0.22)
	mat.set_shader_parameter(&"dome_curvature", 0.72)
	mat.set_shader_parameter(&"crater_depth", 0.0)
	mat.set_shader_parameter(&"micro_crater_mix", 0.0)
	mat.set_shader_parameter(&"color_steps", 5)

	if res_type == &"gold":
		mat.set_shader_parameter(&"color_ramp", _make_ramp([
			Color("#2c1907"),
			Color("#6e4312"),
			Color("#b87c1c"),
			Color("#f0c238"),
			Color("#fff6b3"),
		]))
		mat.set_shader_parameter(&"bump_strength", 7.2)
		mat.set_shader_parameter(&"specular_boost", 0.52)
		mat.set_shader_parameter(&"dither_strength", 0.08)
	else:
		# Gray rocky/iron ore placeholder
		mat.set_shader_parameter(&"color_ramp", _make_ramp([
			Color("#1c1f26"),
			Color("#3d4352"),
			Color("#697285"),
			Color("#9aa5ba"),
			Color("#d5deed"),
		]))
		mat.set_shader_parameter(&"bump_strength", 5.8)
		mat.set_shader_parameter(&"specular_boost", 0.12)
		mat.set_shader_parameter(&"dither_strength", 0.12)

	_shared_materials[res_type] = mat
	return mat


static func _make_ramp(colors: Array[Color]) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	grad.offsets = PackedFloat32Array()
	grad.colors = PackedColorArray()
	for i in range(colors.size()):
		grad.add_point(float(i) / float(colors.size()), colors[i])
	var tex := GradientTexture1D.new()
	tex.gradient = grad
	tex.width = 64
	return tex


static func _ensure_dummy_texture() -> void:
	if _dummy_white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color.WHITE)
		_dummy_white_tex = ImageTexture.create_from_image(img)
