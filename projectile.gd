
extends Area2D

@export var speed: float = 1400.0
@export var damage: float = 15.0
@export var lifetime: float = 2.0

var direction: Vector2 = Vector2.UP


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2

	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta

	lifetime -= delta

	if lifetime <= 0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("take_damage"):
		body.take_damage(damage)

	queue_free()
