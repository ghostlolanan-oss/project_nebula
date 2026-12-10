class_name EnemyProjectile
extends Area2D

@export var speed: float = 520.0
@export var damage: float = 12.0
@export var max_lifetime: float = 3.5
@export var impact_vfx_scene: PackedScene

@export_group("Travel Light")
@export var light_color: Color = Color(1.0, 0.68, 0.18, 1.0)
@export var light_base_energy: float = 1.4
@export var light_pulse_amp: float = 0.45
@export var light_pulse_speed: float = 11.0
@export var light_scale: float = 1.15

var direction: Vector2 = Vector2.UP
var shooter: Node2D = null

var _age: float = 0.0
var _live_light: PointLight2D = null
var _hit_triggered: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

	# Live PointLight2D so the bolt illuminates nearby ships & objects in flight
	_live_light = PointLight2D.new()
	_live_light.texture = ProjectileImpactVFX._get_radial_light_texture()
	_live_light.color = light_color
	_live_light.energy = light_base_energy
	_live_light.texture_scale = light_scale
	_live_light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(_live_light)


func launch(spawn_pos: Vector2, launch_dir: Vector2, owner_ship: Node2D) -> void:
	global_position = spawn_pos
	direction = launch_dir.normalized()
	shooter = owner_ship
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= max_lifetime:
		queue_free()
		return

	global_position += direction * speed * delta

	if _live_light:
		var pulse := sin(_age * light_pulse_speed) * 0.5 + 0.5
		_live_light.energy = light_base_energy + pulse * light_pulse_amp


func _is_from_shooter(node: Node) -> bool:
	if shooter == null or node == null:
		return false
	return node == shooter or shooter.is_ancestor_of(node)


func _on_body_entered(body: Node2D) -> void:
	if _hit_triggered or _is_from_shooter(body):
		return
	_handle_hit(body)


func _on_area_entered(area: Area2D) -> void:
	if _hit_triggered or _is_from_shooter(area):
		return
	if area is EnemyProjectile:
		return
	_handle_hit(area)

func _handle_hit(target: Node) -> void:
	_hit_triggered = true

	var surface_normal := _sample_impact_normal()

	# Standard damage hook (works with ships, asteroids, etc.)
	if target.has_method("take_damage"):
		target.take_damage(damage)

	# Optional custom-shader flash hook (useful for unshaded asteroid shaders)
	if target.has_method("flash_impact_light"):
		target.flash_impact_light(global_position, light_color)

	_spawn_impact_vfx(surface_normal)
	queue_free()


func _sample_impact_normal() -> Vector2:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsRayQueryParameters2D.create(
		global_position - direction * 18.0,
		global_position + direction * 18.0,
		collision_mask
	)

	var excluded_rids: Array[RID] = []
	if shooter is CollisionObject2D:
		excluded_rids.append(shooter.get_rid())
	if shooter != null:
		for child in shooter.find_children("*", "CollisionObject2D", true, false):
			excluded_rids.append((child as CollisionObject2D).get_rid())
	query.exclude = excluded_rids

	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		return hit["normal"]
	return -direction


func _spawn_impact_vfx(surface_normal: Vector2) -> void:
	var vfx: ProjectileImpactVFX
	if impact_vfx_scene:
		vfx = impact_vfx_scene.instantiate() as ProjectileImpactVFX
	else:
		vfx = ProjectileImpactVFX.new()

	get_tree().current_scene.add_child(vfx)
	vfx.global_position = global_position
	vfx.setup(direction, surface_normal)
