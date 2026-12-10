extends TextureRect
class_name ProceduralAsteroid

## Assign one shared ShaderMaterial per asteroid class on the child Polygon2D.
@export var base_radius: float = 48.0
@export var vertex_count: int = 14
@export_range(0.05, 0.45) var jaggedness: float = 0.28
@export var generate_normalized_uvs: bool = false # Only needed if another shader reads built-in UV

## Child node references (update node names if they differ in your scene tree).
@onready var poly: Polygon2D = $Polygon2D
@onready var collision_polygon: CollisionPolygon2D = $CollisionPolygon2D

## Cached 1x1 white texture used only when generate_normalized_uvs is enabled.
static var _dummy_white_tex: ImageTexture

func _ready() -> void:
	poly.antialiased = false
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	setup_asteroid(randi(), base_radius)

func setup_asteroid(asteroid_seed: int, radius: float, star_world_pos: Vector2 = Vector2.ZERO) -> void:
	# Resolve children if setup_asteroid() is called before _ready() (e.g., right after instantiate()).
	if poly == null:
		poly = get_node("Polygon2D") as Polygon2D
	if collision_polygon == null:
		collision_polygon = get_node_or_null("CollisionPolygon2D") as CollisionPolygon2D

	var rng := RandomNumberGenerator.new()
	rng.seed = asteroid_seed
	base_radius = radius

	# 1. Build an irregular, non-self-intersecting rocky silhouette centered at (0, 0).
	var pts := PackedVector2Array()
	pts.resize(vertex_count)

	# Mild elongation yields natural oblong asteroid shapes rather than circles.
	var aspect_x := rng.randf_range(0.80, 1.25)
	var aspect_y := rng.randf_range(0.80, 1.25)
	var max_extent := 0.0

	for i in vertex_count:
		var base_angle := (TAU * float(i)) / float(vertex_count)
		# Small angular jitter avoids uniform spokes without creating self-intersections.
		var angle := base_angle + rng.randf_range(-0.18, 0.18) * (TAU / float(vertex_count))
		var r := radius * rng.randf_range(1.0 - jaggedness, 1.0 + jaggedness)
		var p := Vector2(cos(angle) * aspect_x, sin(angle) * aspect_y) * r
		pts[i] = p
		max_extent = maxf(max_extent, p.length())

	# Assign the packed array directly to both child nodes.
	poly.polygon = pts
	if collision_polygon != null:
		collision_polygon.polygon = pts

	# 2. Optional: Populate square-padded [0, 1] UVs on the child Polygon2D.
	if generate_normalized_uvs:
		_apply_square_normalized_uvs(pts)

	# 3. Randomize per-instance shader parameters on the child Polygon2D.
	var seed_float := float(asteroid_seed % 10000) * 0.137 + 1.0
	poly.set_instance_shader_parameter(&"seed", seed_float)
	poly.set_instance_shader_parameter(&"asteroid_radius", maxf(max_extent, 8.0))
	poly.set_instance_shader_parameter(&"crater_density", rng.randf_range(0.45, 0.78))
	poly.set_instance_shader_parameter(&"roughness", rng.randf_range(0.45, 0.72))
	poly.set_instance_shader_parameter(&"crater_scale", rng.randf_range(0.032, 0.055))
	update_star_light(star_world_pos)

func update_star_light(star_world_pos: Vector2) -> void:
	if poly == null:
		return
	# World-space bearing from the asteroid toward the system's active star.
	var to_star := star_world_pos - poly.global_position
	var angle := to_star.angle() if to_star.length_squared() > 0.001 else -PI * 0.25
	poly.set_instance_shader_parameter(&"light_angle", angle)

func _apply_square_normalized_uvs(pts: PackedVector2Array) -> void:
	if _dummy_white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color.WHITE)
		_dummy_white_tex = ImageTexture.create_from_image(img)
	poly.texture = _dummy_white_tex
	poly.texture_scale = Vector2.ONE
	poly.texture_offset = Vector2.ZERO

	# Pad the polygon's bounding box to a square so UVs never stretch non-square rocks.
	var min_v := pts[0]
	var max_v := pts[0]
	for p in pts:
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	var size := max_v - min_v
	var side := maxf(maxf(size.x, size.y), 1.0)
	var origin := (min_v + max_v) * 0.5 - Vector2(side, side) * 0.5

	var uvs := PackedVector2Array()
	uvs.resize(pts.size())
	for i in pts.size():
		uvs[i] = (pts[i] - origin) / side
	poly.uv = uvs
