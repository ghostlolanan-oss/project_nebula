extends RigidBody2D
class_name Asteroid

@export var asteroid_radius: float = 90.0
@export var health: float = 30.0
@export var vertex_count: int = 20
@export var split_threshold: float = 35.0
@export var min_spin_speed: float = 0.08
@export var max_spin_speed: float = 0.28
@export var split_impulse_min: float = 20.0
@export var split_impulse_max: float = 55.0

@export var resource_chunk_scene: PackedScene = preload("res://ResourceChunk.tscn")
@export var drops_on_split: int = 1
@export var drops_on_destroy_min: int = 2
@export var drops_on_destroy_max: int = 3

@onready var polygon: Polygon2D = $Polygon2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

static var _dummy_white_tex: ImageTexture

var asteroid_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_destroying: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	gravity_scale = 0.0
	lock_rotation = false
	can_sleep = false
	angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	angular_damp = 0.0

	polygon.antialiased = false
	polygon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	polygon.color = Color.WHITE

	generate_asteroid()

func generate_asteroid() -> void:
	if asteroid_seed == 0:
		asteroid_seed = randi()

	var rng := RandomNumberGenerator.new()
	rng.seed = asteroid_seed

	# 1. Build a smooth, chunky multi-harmonic silhouette (no spiky corners).
	# Pad outer polygon by ~1.15x so the shader can carve pixelated edges inside it.
	var aspect_x := rng.randf_range(0.82, 1.22)
	var aspect_y := rng.randf_range(0.82, 1.22)
	var phase_2 := rng.randf_range(0.0, TAU)
	var phase_3 := rng.randf_range(0.0, TAU)
	var phase_5 := rng.randf_range(0.0, TAU)
	var amp_2 := rng.randf_range(0.08, 0.16)
	var amp_3 := rng.randf_range(0.06, 0.14)
	var amp_5 := rng.randf_range(0.02, 0.06)

	var perimeter := PackedVector2Array()
	perimeter.resize(vertex_count)
	var collision_pts := PackedVector2Array()
	collision_pts.resize(vertex_count)
	var max_visible_extent := 0.0

	for i in range(vertex_count):
		var angle := TAU * float(i) / float(vertex_count)
		var lobe := 1.0 \
			+ cos(angle * 2.0 + phase_2) * amp_2 \
			+ cos(angle * 3.0 + phase_3) * amp_3 \
			+ cos(angle * 5.0 + phase_5) * amp_5
		var visible_r := asteroid_radius * lobe
		var padded_r := visible_r * 1.15

		var dir := Vector2(cos(angle) * aspect_x, sin(angle) * aspect_y)
		perimeter[i] = dir * padded_r
		collision_pts[i] = dir * visible_r
		max_visible_extent = maxf(max_visible_extent, collision_pts[i].length())

	# 2. Build a center-fan Polygon2D with UV.x = 0.0 at center and 1.0 at border.
	# UV.y = 1.0 signals to the shader that exact polygon edge UVs are active.
	_ensure_dummy_texture()
	polygon.texture = _dummy_white_tex
	polygon.texture_scale = Vector2.ONE
	polygon.texture_offset = Vector2.ZERO
	polygon.texture_rotation = 0.0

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
		var next_idx := (i + 1) % vertex_count + 1
		tris.append(PackedInt32Array([0, i + 1, next_idx]))

	polygon.polygon = fan_pts
	polygon.uv = fan_uvs
	polygon.polygons = tris

	# Match collision hitbox to the visible pixel-carved rock (~0.86 of padded hull)
	var convex_shape := ConvexPolygonShape2D.new()
	convex_shape.points = Geometry2D.convex_hull(collision_pts)
	collision_shape.shape = convex_shape

	# 3. Give the asteroid a gentle slow tumble so crater lighting updates interactively
	var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
	angular_velocity = spin_dir * rng.randf_range(min_spin_speed, max_spin_speed)

	# 4. Apply scaled-up, uncluttered per-instance shader parameters
	var seed_float := float(asteroid_seed % 10000) * 0.137 + 1.0
	polygon.set_instance_shader_parameter(&"seed", seed_float)
	polygon.set_instance_shader_parameter(&"asteroid_radius", maxf(max_visible_extent, 12.0))
	polygon.set_instance_shader_parameter(&"crater_density", rng.randf_range(0.35, 0.55))
	polygon.set_instance_shader_parameter(&"crater_scale", rng.randf_range(0.014, 0.021))
	polygon.set_instance_shader_parameter(&"roughness", rng.randf_range(0.42, 0.62))
	update_star_light(star_world_pos)


func update_star_light(star_pos: Vector2) -> void:
	star_world_pos = star_pos
	if polygon == null:
		return
	var to_star := star_world_pos - polygon.global_position
	var angle := to_star.angle() if to_star.length_squared() > 0.001 else -PI * 0.25
	polygon.set_instance_shader_parameter(&"light_angle", angle)


func take_damage(amount: float) -> void:
	if is_destroying:
		return

	health -= amount
	if health <= 0:
		is_destroying = true
		call_deferred("destroy_asteroid")


func destroy_asteroid() -> void:
	if asteroid_radius > split_threshold:
		split_asteroid()
		_spawn_resource_drops(drops_on_split)
	else:
		_spawn_resource_drops(randi_range(drops_on_destroy_min, drops_on_destroy_max))

	queue_free()

func split_asteroid() -> void:
	var scene_path := scene_file_path
	var asteroid_scene := load(scene_path) as PackedScene
	if asteroid_scene == null:
		push_error("Could not load asteroid scene!")
		return

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var piece_count := rng.randi_range(2, 3)

	for i in range(piece_count):
		var piece := asteroid_scene.instantiate() as Asteroid
		if piece == null:
			continue

		piece.asteroid_radius = asteroid_radius * 0.48
		piece.health = 15.0
		piece.asteroid_seed = rng.randi()
		piece.star_world_pos = star_world_pos

		get_tree().current_scene.add_child(piece)
		piece.global_position = global_position
		piece.update_star_light(star_world_pos)

		# Gentle outward drift instead of shooting out fast
		var direction := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
		piece.apply_central_impulse(direction * rng.randf_range(split_impulse_min, split_impulse_max))

		# Random clockwise or counterclockwise spin for each smaller chunk
		var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
		piece.angular_velocity = spin_dir * rng.randf_range(min_spin_speed * 1.2, max_spin_speed * 1.5)

func _ensure_dummy_texture() -> void:
	if _dummy_white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color.WHITE)
		_dummy_white_tex = ImageTexture.create_from_image(img)

func _spawn_resource_drops(count: int) -> void:
	if resource_chunk_scene == null or count <= 0:
		return

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	for i in range(count):
		var chunk := resource_chunk_scene.instantiate() as ResourceChunk
		if chunk == null:
			continue

		chunk.resource_type = Inventory.pick_random_resource(rng)
		chunk.chunk_seed = rng.randi()
		chunk.chunk_radius = rng.randf_range(11.0, 15.0)
		chunk.star_world_pos = star_world_pos

		get_tree().current_scene.add_child(chunk)
		var offset := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU)) * rng.randf_range(6.0, 18.0)
		chunk.global_position = global_position + offset
		chunk.update_star_light(star_world_pos)

		# Gentle scatter impulse so chunks drift outward and settle nearby
		var dir := offset.normalized()
		chunk.apply_central_impulse(dir * rng.randf_range(28.0, 65.0))
