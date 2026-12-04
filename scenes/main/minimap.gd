extends TextureRect

@export var display_size: Vector2 = Vector2(200, 200)

# World units represented by the entire radar width.
@export var radar_range: float = 300000.0

var ship_ref: Node2D
var system_markers: Array[Node2D] = []

var blink_timer: float = 0.0

func _ready() -> void:
	custom_minimum_size = display_size
	size = display_size

	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	position = Vector2(
		get_viewport_rect().size.x - display_size.x - 16.0,
		16.0
	)

	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func setup_minimap(player_ship: Node2D) -> void:
	ship_ref = player_ship


func set_system_markers(markers: Array[Node2D]) -> void:
	system_markers = markers


func _process(delta: float) -> void:
	blink_timer += delta
	queue_redraw()


func _draw() -> void:

	# Radar border
	draw_rect(
		Rect2(Vector2.ZERO, size),
		Color(0.4, 0.7, 1.0, 0.5),
		false,
		2.0
	)

	if ship_ref == null:
		return

	var center := size / 2.0

	# Draw nearby star systems relative to ship
	for marker in system_markers:

		if not is_instance_valid(marker):
			continue

		var relative_position := (
			marker.global_position - ship_ref.global_position
		)

		var radar_position := center + (
			relative_position / radar_range * size.x
		)

		if Rect2(Vector2.ZERO, size).has_point(radar_position):
			draw_circle(
				radar_position,
				2.5,
				Color(1.0, 0.85, 0.2)
			)

	# Draw crosshair
	draw_line(
		Vector2(center.x - 6, center.y),
		Vector2(center.x + 6, center.y),
		Color(0.4, 0.7, 1.0, 0.4)
	)

	draw_line(
		Vector2(center.x, center.y - 6),
		Vector2(center.x, center.y + 6),
		Color(0.4, 0.7, 1.0, 0.4)
	)

	# Player indicator always remains in the centre
	var alpha := 0.5 + 0.5 * sin(blink_timer * 8.0)

	draw_circle(
		center,
		4.0,
		Color(1.0, 1.0, 1.0, alpha)
	)
