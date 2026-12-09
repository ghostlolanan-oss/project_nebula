extends Area2D

@export var speed: float = 1400.0
@export var damage: float = 15.0
@export var lifetime: float = 2.0

var direction: Vector2 = Vector2.UP
var _has_hit: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	monitoring = true

	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _has_hit:
		return

	var prev_pos := global_position
	var next_pos := prev_pos + direction * speed * delta

	# Swept raycast prevents 1400 px/s tunneling and returns the exact surface hit point
	var query := PhysicsRayQueryParameters2D.create(prev_pos, next_pos, collision_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.hit_from_inside = true

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		_apply_hit(hit["collider"], hit["position"])
		return

	global_position = next_pos

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	_apply_hit(body, global_position)


func _apply_hit(body: Object, hit_pos: Vector2) -> void:
	if _has_hit or body == null:
		return
	_has_hit = true

	if body is Asteroid:
		(body as Asteroid).take_damage(damage, hit_pos)
	elif body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()
