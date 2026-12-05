extends TextureRect

@export var display_size: Vector2 = Vector2(200, 200)

# World units covered by the full radar width. Press TAB to cycle.
#   12k  : local   - planets + moons + orbit rings
#   40k  : system  - planets + orbit rings
#   160k : sector  - star systems only
#   1.6M : galaxy  - star systems only
@export var radar_ranges: PackedFloat32Array = PackedFloat32Array([12000.0, 40000.0, 160000.0, 1600000.0])
@export var range_index: int = 1

# Below these ranges the radar switches to body-level detail.
const PLANET_MAX_RANGE: float = 80000.0
const MOON_MAX_RANGE: float = 16000.0

const BLIP_RADIUS := {
	"star": 3.5,
	"system": 2.5,
	"gate": 3.0,
	"planet": 2.5,
	"moon": 1.5,
}

var ship_ref: Node2D
var world_ref: Node

var blink_timer: float = 0.0


func _ready() -> void:
	custom_minimum_size = display_size
	size = display_size
	clip_contents = true   # orbit rings can be bigger than the radar

	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	position = Vector2(
		get_viewport_rect().size.x - display_size.x - 16.0,
		16.0
	)

	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


# world must provide get_radar_contacts(center, range, show_bodies, show_moons)
func setup_minimap(player_ship: Node2D, world: Node) -> void:
	ship_ref = player_ship
	world_ref = world


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		range_index = (range_index + 1) % radar_ranges.size()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	blink_timer += delta
	queue_redraw()


func _draw() -> void:
	var radar_color := Color(0.4, 0.7, 1.0)

	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.02, 0.06, 0.45), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(radar_color, 0.5), false, 2.0)

	if ship_ref == null or world_ref == null:
		return

	var center := size / 2.0
	var radar_range: float = radar_ranges[range_index]
	var px_per_unit: float = size.x / radar_range
	var ship_pos := ship_ref.global_position

	var contacts: Array = world_ref.get_radar_contacts(
		ship_pos,
		radar_range,
		radar_range <= PLANET_MAX_RANGE,
		radar_range <= MOON_MAX_RANGE
	)

	# Orbit rings first so blips draw on top of them.
	var reach := size.length() * 0.5
	for c in contacts:
		if not c.has("orbit_radius"):
			continue
		var ring_center: Vector2 = center + (c["orbit_center"] - ship_pos) * px_per_unit
		var ring_radius: float = c["orbit_radius"] * px_per_unit
		# Skip rings that can't touch the radar window.
		if absf(ring_center.distance_to(center) - ring_radius) > reach:
			continue
		if ring_radius < 3.0:
			continue
		draw_arc(ring_center, ring_radius, 0.0, TAU, 96, Color(radar_color, 0.12), 1.0)

	var window := Rect2(Vector2.ZERO, size).grow(4.0)
	for c in contacts:
		var blip: Vector2 = center + (c["pos"] - ship_pos) * px_per_unit
		if window.has_point(blip):
			draw_circle(blip, BLIP_RADIUS.get(c["kind"], 2.0), c["color"])

	# Crosshair
	draw_line(Vector2(center.x - 6, center.y), Vector2(center.x + 6, center.y), Color(radar_color, 0.4))
	draw_line(Vector2(center.x, center.y - 6), Vector2(center.x, center.y + 6), Color(radar_color, 0.4))

	# Player indicator always stays in the centre
	var alpha := 0.5 + 0.5 * sin(blink_timer * 8.0)
	draw_circle(center, 4.0, Color(1.0, 1.0, 1.0, alpha))

	# Range label
	var label := "%dk" % int(radar_range / 1000.0) if radar_range < 1000000.0 else "%.1fM" % (radar_range / 1000000.0)
	draw_string(
		ThemeDB.fallback_font,
		Vector2(6.0, size.y - 6.0),
		label + "  [TAB]",
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		11,
		Color(radar_color, 0.8)
	)
