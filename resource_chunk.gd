extends RigidBody2D
class_name ResourceChunk

const RESOURCE_SHADER := preload("res://shaders/resource_chunk.gdshader")
const FIXED_CHUNK_RADIUS: float = 20.0

const SHAPE_INDEX := {
	&"silica": 0,
	&"ferrum": 1,
	&"oxa": 2,
	&"ndymium": 3,
	&"hydro": 4,
	&"nevun": 5,
	&"aurum": 6,
	&"lithium": 7,
	&"nitrogen": 8,
	&"cuprum": 9,
	&"copper": 9,
	&"cyalite": 10,
	&"xenon": 11,
	&"iridium": 12,
	&"titanium": 13,
	&"ad": 14,
	&"uranium": 15,
}

@export var resource_type: StringName = &"ferrum"
@export var amount: int = 1
@export var chunk_radius: float = FIXED_CHUNK_RADIUS
@export var art_pixel_size: float = 1.0

@onready var polygon: Polygon2D = $Polygon2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var chunk_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_highlighted: bool = false
var is_tethered: bool = false

var _pulse_time: float = 0.0
var _mat: ShaderMaterial


func _ready() -> void:
	add_to_group(&"resource_chunks")

	collision_layer = 16
	collision_mask = 2
	gravity_scale = 0.0
	# Lock 2D Z-spin so the shader's 3D volumetric rotation tumbles cleanly without fighting it
	lock_rotation = false
	rotation = 0.0
	can_sleep = false
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = 1.35
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp = 0.0

	polygon.antialiased = false
	polygon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	polygon.color = Color.WHITE

	_mat = ShaderMaterial.new()
	_mat.shader = RESOURCE_SHADER
	polygon.material = _mat

	_generate_chunk()


func _process(delta: float) -> void:
	if is_highlighted or is_tethered:
		_pulse_time += delta
		queue_redraw()


func _draw() -> void:
	if not is_highlighted and not is_tethered:
		return

	draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)

	var pulse := roundf(sin(_pulse_time * 7.0) * 1.5)
	var half := roundf(FIXED_CHUNK_RADIUS + 7.0 + pulse)
	var arm := 5.0
	var col := Color(1.0, 1.0, 1.0, 0.95)

	var signs: Array[float] = [-1.0, 1.0]
	for sx in signs:
		for sy in signs:
			var corner := Vector2(sx * half, sy * half)
			draw_line(corner, corner + Vector2(-sx * arm, 0.0), col, 2.0, false)
			draw_line(corner, corner + Vector2(0.0, -sy * arm), col, 2.0, false)


func set_highlighted(active: bool) -> void:
	if is_highlighted == active:
		return
	is_highlighted = active
	polygon.color = Color(1.18, 1.18, 1.18, 1.0) if active else Color.WHITE
	if _mat != null:
		_mat.set_shader_parameter(&"is_targeted", active)
	queue_redraw()


func update_star_light(star_pos: Vector2) -> void:
	star_world_pos = star_pos
	if _mat == null or polygon == null:
		return
	var to_star := star_world_pos - polygon.global_position
	var angle := to_star.angle() if to_star.length_squared() > 0.001 else -PI * 0.25
	_mat.set_shader_parameter(&"light_angle", angle)


func _generate_chunk() -> void:
	if chunk_seed == 0:
		chunk_seed = randi()

	# Force fixed uniform size for every resource chunk
	chunk_radius = FIXED_CHUNK_RADIUS

	var eff_px := maxf(art_pixel_size, 1.0)
	var half_extent := chunk_radius + eff_px * 3.0
	polygon.texture = null
	polygon.polygons = []
	polygon.polygon = PackedVector2Array([
		Vector2(-half_extent, -half_extent),
		Vector2(half_extent, -half_extent),
		Vector2(half_extent, half_extent),
		Vector2(-half_extent, half_extent),
	])

	var circle := CircleShape2D.new()
	circle.radius = chunk_radius
	collision_shape.shape = circle

	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed
	var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
	angular_velocity = spin_dir * rng.randf_range(0.25, 0.70)

	if _mat != null:
		var seed_float := float(chunk_seed % 10000) * 0.137 + 1.0
		_mat.set_shader_parameter(&"shape_type", int(SHAPE_INDEX.get(resource_type, 1)))
		_mat.set_shader_parameter(&"seed", seed_float)
		_mat.set_shader_parameter(&"chunk_radius", chunk_radius)
		_mat.set_shader_parameter(&"art_pixel_world", eff_px)
		_mat.set_shader_parameter(&"is_targeted", false)

	update_star_light(star_world_pos)
