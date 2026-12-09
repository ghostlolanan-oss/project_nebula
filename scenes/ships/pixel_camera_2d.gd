extends Camera2D
class_name PixelCamera2D

@export var target_path: NodePath
@export var follow_speed: float = 0.0
@export var art_pixel_step: float = 2.0

const ZOOM_STEPS: Array[float] = [0.25, 0.5, 1.0, 1.5, 2.0, 2.5, 3.0]

var _target: Node2D
var _exact_pos: Vector2 = Vector2.ZERO
var _shake_strength: float = 0.0
var _zoom_index: int = 2 # Starts at 1.0x


func _ready() -> void:
	top_level = true
	ignore_rotation = true
	position_smoothing_enabled = false
	process_priority = 100
	enabled = true
	make_current()

	if not target_path.is_empty():
		_target = get_node_or_null(target_path) as Node2D
	if _target == null:
		_target = get_parent() as Node2D

	if _target != null:
		_exact_pos = _get_target_pos()
		global_position = snap_to_art_grid(_exact_pos)


func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return

	var target_pos := _get_target_pos()
	if follow_speed <= 0.0:
		_exact_pos = target_pos
	else:
		var weight := 1.0 - exp(-follow_speed * delta)
		_exact_pos = _exact_pos.lerp(target_pos, weight)

	var shake_offset := Vector2.ZERO
	if _shake_strength > 0.01:
		_shake_strength = lerpf(_shake_strength, 0.0, 12.0 * delta)
		shake_offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)
	else:
		_shake_strength = 0.0

	global_position = snap_to_art_grid(_exact_pos)
	offset = snap_to_art_grid(shake_offset)


func step_zoom(delta_steps: int) -> void:
	_zoom_index = clampi(_zoom_index + delta_steps, 0, ZOOM_STEPS.size() - 1)
	var z := ZOOM_STEPS[_zoom_index]
	zoom = Vector2(z, z)


func add_shake(amount: float) -> void:
	_shake_strength = maxf(_shake_strength, amount)


func snap_to_art_grid(pos: Vector2) -> Vector2:
	# Snaps to 1 native screen pixel (2x–6x finer than art_pixel_step, still zero pixel dropout)
	var z := Vector2(maxf(zoom.x, 0.01), maxf(zoom.y, 0.01))
	return (pos * z).round() / z

func _get_target_pos() -> Vector2:
	if _target.has_method(&"get_interpolated_position"):
		return _target.get_interpolated_position()
	return _target.global_position
