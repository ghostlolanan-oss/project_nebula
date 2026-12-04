extends RigidBody2D
class_name Asteroid

@export var asteroid_radius: float = 90.0
@export var health: float = 30.0
@export var vertex_count: int = 11
@export var split_threshold: float = 35.0

@onready var polygon: Polygon2D = $Polygon2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var asteroid_seed: int = 0
var is_destroying: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0

	generate_asteroid()


func generate_asteroid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = asteroid_seed if asteroid_seed != 0 else randi()

	var points := PackedVector2Array()

	for i in range(vertex_count):
		var angle := TAU * float(i) / vertex_count
		var variation := rng.randf_range(0.75, 1.2)
		var radius := asteroid_radius * variation

		points.append(Vector2(
			cos(angle) * radius,
			sin(angle) * radius
		))

	polygon.polygon = points
	polygon.color = Color(
		rng.randf_range(0.35, 0.55),
		rng.randf_range(0.35, 0.45),
		rng.randf_range(0.30, 0.40)
	)

	var convex_shape := ConvexPolygonShape2D.new()
	convex_shape.points = Geometry2D.convex_hull(points)
	collision_shape.shape = convex_shape


func take_damage(amount: float) -> void:
	if is_destroying:
		return

	health -= amount

	print("Asteroid health: ", health)

	if health <= 0:
		is_destroying = true
		call_deferred("destroy_asteroid")


func destroy_asteroid() -> void:
	if asteroid_radius > split_threshold:
		split_asteroid()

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

		get_tree().current_scene.add_child(piece)

		piece.global_position = global_position

		var direction := Vector2.RIGHT.rotated(
			rng.randf_range(0.0, TAU)
		)

		piece.apply_central_impulse(
			direction * rng.randf_range(100.0, 250.0)
		)
