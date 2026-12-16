extends Control
class_name OnScreenHUD

# Minimal On-Screen HUD: Horizontal Single-Hit Health Pips + Horizontal Fuel Bar
# Palette coherent with Unified PDA & Galaxy Map (Light Purple + Solar Yellow + Mint/Cyan)

const COL_BG := Color("#0a0816d8")
const COL_FRAME := Color("#b98eff")
const COL_FRAME_DIM := Color("#3d2d63")
const COL_YELLOW := Color("#f7d154")
const COL_YELLOW_HI := Color("#fff0a8")
const COL_MINT := Color("#5ce6be")
const COL_MINT_HI := Color("#c4ffee")
const COL_CRIT := Color("#f26659")
const COL_EMPTY := Color("#171229")

@export var max_hits: int = 5
@export var current_hits: int = 5
@export_range(0.0, 1.0, 0.01) var fuel_ratio: float = 0.82
@export var margin_bottom_left: Vector2 = Vector2(22.0, 22.0)

var _hit_flash: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	custom_minimum_size = Vector2(276, 68)
	size = custom_minimum_size
	_update_corner_position()
	get_viewport().size_changed.connect(_update_corner_position)


func _update_corner_position() -> void:
	var vp := get_viewport().get_visible_rect().size
	position = Vector2(floorf(margin_bottom_left.x), floorf(vp.y - size.y - margin_bottom_left.y))


func set_hits(hits: int, p_max_hits: int = -1) -> void:
	if p_max_hits > 0:
		max_hits = p_max_hits
	var clamped := clampi(hits, 0, max_hits)
	if clamped < current_hits:
		_hit_flash = 1.0
	current_hits = clamped
	queue_redraw()


func take_hit(amount: int = 1) -> void:
	set_hits(current_hits - maxi(amount, 1))


func heal_hit(amount: int = 1) -> void:
	set_hits(current_hits + maxi(amount, 1))


func set_fuel_ratio(ratio: float) -> void:
	fuel_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var needs_redraw := false
	if _hit_flash > 0.001:
		_hit_flash = maxf(_hit_flash - delta * 4.5, 0.0)
		needs_redraw = true
	if fuel_ratio <= 0.22 or current_hits <= 1:
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	var w := floorf(size.x)
	var h := floorf(size.y)

	# 1. Sleek beveled sci-fi hub + twin horizontal rails (inspired by on screen hud.aseprite)
	var hub_c := Vector2(20.0, floorf(h * 0.5))
	var hull_poly := PackedVector2Array([
		Vector2(20, 6),
		Vector2(w - 14, 6),
		Vector2(w - 2, 18),
		Vector2(w - 2, h - 10),
		Vector2(w - 12, h - 2),
		Vector2(20, h - 2),
		Vector2(4, h - 18),
		Vector2(4, 22),
	])
	draw_colored_polygon(hull_poly, COL_BG)
	for i in range(hull_poly.size()):
		draw_line(hull_poly[i], hull_poly[(i + 1) % hull_poly.size()], COL_FRAME_DIM, 2.0, false)

	# Crisp corner accent bracket on left circular node
	var hub_col := COL_CRIT if (current_hits <= 1 and sin(_time * 8.0) > 0.0) else COL_FRAME
	draw_circle(hub_c, 13.0, Color("#140f28"))
	draw_arc(hub_c, 13.0, 0.0, TAU, 24, hub_col, 2.0, false)
	draw_circle(hub_c, 5.0, COL_YELLOW if fuel_ratio > 0.2 else COL_CRIT)

	# 2. TOP HORIZONTAL BAR: Single-Hit Health Pips (discrete slanted blocks)
	var bar_x := 42.0
	var bar_w := w - 58.0
	var hp_y := 13.0
	var hp_h := 16.0
	var gap := 5.0
	var count := maxi(max_hits, 1)
	var pip_w := floorf((bar_w - gap * float(count - 1)) / float(count))

	for i in range(count):
		var px := floorf(bar_x + float(i) * (pip_w + gap))
		var slant := 4.0
		var poly := PackedVector2Array([
			Vector2(px + slant, hp_y),
			Vector2(px + pip_w + slant, hp_y),
			Vector2(px + pip_w, hp_y + hp_h),
			Vector2(px, hp_y + hp_h),
		])
		var filled := i < current_hits
		var fill_col := COL_MINT if current_hits > 1 else COL_CRIT
		if _hit_flash > 0.01 and filled:
			fill_col = fill_col.lerp(Color.WHITE, _hit_flash * 0.75)
		draw_colored_polygon(poly, fill_col if filled else COL_EMPTY)
		if filled:
			# Crisp top bevel glint
			draw_line(poly[0] + Vector2(1, 1), poly[1] + Vector2(-1, 1), COL_MINT_HI, 2.0, false)
		var border := COL_FRAME if filled else COL_FRAME_DIM
		for k in range(4):
			draw_line(poly[k], poly[(k + 1) % 4], border, 1.5, false)

	# 3. BOTTOM HORIZONTAL BAR: Fuel Gauge (sleek angled horizontal bar with ticks)
	var fuel_y := 38.0
	var fuel_h := 14.0
	var fuel_rect := Rect2(bar_x, fuel_y, bar_w, fuel_h)
	draw_rect(fuel_rect, COL_EMPTY, true)

	var fill_w := floorf((bar_w - 4.0) * clampf(fuel_ratio, 0.0, 1.0))
	var fuel_col := COL_YELLOW if fuel_ratio > 0.22 else (COL_CRIT if sin(_time * 8.0) > 0.0 else COL_YELLOW)
	if fill_w > 0.0:
		draw_rect(Rect2(bar_x + 2.0, fuel_y + 2.0, fill_w, fuel_h - 4.0), fuel_col, true)
		draw_rect(Rect2(bar_x + 2.0, fuel_y + 2.0, fill_w, 2.0), COL_YELLOW_HI, true)

	# Subtle fuel quarter ticks (strictly integer coordinates)
	for t_i in range(1, 8):
		var tx := floorf(bar_x + bar_w * (float(t_i) / 8.0))
		draw_rect(Rect2(tx, fuel_y + 2.0, 1.0, fuel_h - 4.0), Color(COL_BG, 0.55), true)

	# Clean 2px purple frame around horizontal fuel bar
	draw_rect(Rect2(bar_x, fuel_y, bar_w, 2.0), COL_FRAME, true)
	draw_rect(Rect2(bar_x, fuel_y + fuel_h - 2.0, bar_w, 2.0), COL_FRAME, true)
	draw_rect(Rect2(bar_x, fuel_y, 2.0, fuel_h), COL_FRAME, true)
	draw_rect(Rect2(bar_x + bar_w - 2.0, fuel_y, 2.0, fuel_h), COL_FRAME, true)
