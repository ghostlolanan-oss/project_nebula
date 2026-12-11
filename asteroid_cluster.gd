class_name AsteroidCluster
extends Node2D

signal cluster_depleted(cluster: AsteroidCluster)

const ASTEROID_SCENE: PackedScene = preload("res://asteroid.tscn")

@export_group("Mineable Asteroids")
@export var min_asteroids: int = 2
@export var max_asteroids: int = 4
@export var cluster_radius: float = 750.0
@export var min_asteroid_spacing: float = 250.0

@export_group("Background Shader Asteroids")
@export var bg_asteroid_count: int = 9
@export var bg_radius_multiplier: float = 1.35
@export var bg_tint: Color = Color(0.55, 0.58, 0.62, 0.42)
@export var bg_z_index: int = -1 # Above planets (-3) & moons (-2), below ship & mineable asteroids (0+)

var cluster_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_streamed: bool = false
var is_depleted: bool = false

var _bg_container: Node2D
var _mineable_container: Node2D
var _bg_asteroids: Array[Dictionary] = []


# Call BEFORE add_child() when streamed by space_world.gd
func configure(p_seed: int, p_star_world_pos: Vector2, p_radius: float = 750.0) -> void:
	cluster_seed = p_seed
	star_world_pos = p_star_world_pos
	cluster_radius = p_radius
	is_streamed = true


func _ready() -> void:
	if not is_streamed:
		add_to_group("manual_minimap_clusters")
		if cluster_seed == 0:
			cluster_seed = randi()

	# Plain Node2D avoids CanvasGroup backbuffer bugs in GL Compatibility
	var existing_bg := get_node_or_null("BackgroundChunks")
	if existing_bg is CanvasGroup:
		existing_bg.name = "OldBackgroundChunks"
		existing_bg.queue_free()
		_bg_container = null
	elif existing_bg is Node2D:
		_bg_container = existing_bg as Node2D

	if _bg_container == null:
		_bg_container = Node2D.new()
		_bg_container.name = "BackgroundChunks"
		add_child(_bg_container)

	_bg_container.z_index = bg_z_index
	_bg_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg_container.modulate = bg_tint

	_mineable_container = get_node_or_null("MineableAsteroids") as Node2D
	if _mineable_container == null:
		_mineable_container = get_node_or_null("MineableAsteroid") as Node2D
	if _mineable_container == null:
		_mineable_container = Node2D.new()
		_mineable_container.name = "MineableAsteroids"
		add_child(_mineable_container)

	_mineable_container.z_index = 0
	_mineable_container.child_exiting_tree.connect(_on_mineable_child_exiting)

	var rng := RandomNumberGenerator.new()
	rng.seed = cluster_seed

	_spawn_background_asteroids(rng)
	_spawn_mineable_asteroids(rng)


func _process(delta: float) -> void:
	var max_bg_dist := cluster_radius * bg_radius_multiplier
	for data in _bg_asteroids:
		var node := data["node"] as Node2D
		if not is_instance_valid(node):
			continue
		node.rotation += float(data["rot_speed"]) * delta
		node.position += (data["velocity"] as Vector2) * delta
		if node.position.length() > max_bg_dist:
			node.position = -node.position.normalized() * (max_bg_dist * 0.94)


func _spawn_mineable_asteroids(rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(min_asteroids, max_asteroids)
	var placed_positions: Array[Vector2] = []

	for _i in range(count):
		var spawn_pos := _find_valid_position(rng, placed_positions, cluster_radius * 0.85, min_asteroid_spacing)
		placed_positions.append(spawn_pos)

		var asteroid := ASTEROID_SCENE.instantiate() as Asteroid
		if asteroid == null:
			continue

		if rng.randf() < 0.45:
			asteroid.size_tier = Asteroid.SizeTier.LARGE
			asteroid.health = 96.0
		else:
			asteroid.size_tier = Asteroid.SizeTier.MEDIUM
			asteroid.health = 40.0

		asteroid.asteroid_seed = rng.randi()
		asteroid.star_world_pos = star_world_pos
		asteroid.position = spawn_pos

		_mineable_container.add_child(asteroid)
		if asteroid.has_method(&"reset_physics_interpolation"):
			asteroid.reset_physics_interpolation()
		asteroid.update_star_light(star_world_pos)

		var drift := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
		asteroid.linear_velocity = drift * rng.randf_range(4.0, 14.0)


func _spawn_background_asteroids(rng: RandomNumberGenerator) -> void:
	var max_r := cluster_radius * bg_radius_multiplier
	var placed_positions: Array[Vector2] = []

	for _i in range(bg_asteroid_count):
		var asteroid := ASTEROID_SCENE.instantiate() as Asteroid
		if asteroid == null:
			continue

		asteroid.is_background_decor = true

		# Mix small, medium, and large shader-rendered rocks for depth
		var roll := rng.randf()
		if roll < 0.50:
			asteroid.size_tier = Asteroid.SizeTier.SMALL
		elif roll < 0.85:
			asteroid.size_tier = Asteroid.SizeTier.MEDIUM
		else:
			asteroid.size_tier = Asteroid.SizeTier.LARGE

		var spawn_pos := _find_valid_position(rng, placed_positions, max_r, 170.0)
		placed_positions.append(spawn_pos)

		asteroid.asteroid_seed = rng.randi()
		asteroid.star_world_pos = star_world_pos
		asteroid.position = spawn_pos
		asteroid.rotation = rng.randf() * TAU

		_bg_container.add_child(asteroid)
		asteroid.update_star_light(star_world_pos)

		_bg_asteroids.append({
			"node": asteroid,
			"rot_speed": rng.randf_range(-0.14, 0.14),
			"velocity": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 10.0),
		})


func _find_valid_position(
	rng: RandomNumberGenerator,
	existing: Array[Vector2],
	max_radius: float,
	min_spacing: float
) -> Vector2:
	for _attempt in range(25):
		var angle := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * max_radius
		var candidate := Vector2(cos(angle), sin(angle)) * dist

		var valid := true
		for pos in existing:
			if candidate.distance_to(pos) < min_spacing:
				valid = false
				break
		if valid:
			return candidate

	return Vector2.from_angle(rng.randf() * TAU) * (max_radius * 0.75)


func _on_mineable_child_exiting(_node: Node) -> void:
	if not is_depleted and not is_queued_for_deletion() and is_inside_tree():
		call_deferred(&"_check_depleted")


func _check_depleted() -> void:
	if is_depleted or is_queued_for_deletion() or not is_inside_tree():
		return
	for child in _mineable_container.get_children():
		if child is Asteroid and not child.is_queued_for_deletion():
			return
	is_depleted = true
	remove_from_group("manual_minimap_clusters")
	cluster_depleted.emit(self)
