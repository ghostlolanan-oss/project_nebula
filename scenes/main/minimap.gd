extends TextureRect

@export var display_size: Vector2 = Vector2(220, 220)
@export var radar_ranges: PackedFloat32Array = PackedFloat32Array([12000.0, 40000.0, 160000.0, 1600000.0])
@export var range_index: int = 1

const PLANET_MAX_RANGE: float = 80000.0
const MOON_MAX_RANGE: float = 16000.0

const BLIP_RADIUS := {
	"star": 3.5,
	"system": 2.5,
	"gate": 3.0,
	"planet": 2.5,
	"moon": 1.5,
}

# ---- Cohesive Astronomical Palette (Obsidian Navy + Bottle-Teal + Ice-Cyan + Solar Gold) ----
const COL_BG_RADAR := Color("#060b13d9")
const COL_BG_MAP := Color("#060b13f2")
const COL_GRID := Color("#13223466")
const COL_FRAME := Color("#3eb890cc")
const COL_FRAME_DIM := Color("#1e4a47aa")

const COL_SEC_UNDISC_FILL := Color("#0b131ed9")
const COL_SEC_UNDISC_LINE := Color("#23384d")
const COL_SEC_DISC_FILL := Color("#0f2428e0")
const COL_SEC_DISC_LINE := Color("#32786c")
const COL_SEC_ACTIVE_FILL := Color("#13332ee8")
const COL_SEC_ACTIVE_LINE := Color("#4ed8a8")
const COL_SEC_CORE_FILL := Color("#1b131be6")
const COL_SEC_CORE_LINE := Color("#8c5638")

const COL_LANE := Color("#2a4a5e44")
const COL_LANE_DISC := Color("#3eb89066")
const COL_TEXT_MAIN := Color("#cde4e0")
const COL_TEXT_DIM := Color("#6c8a99")
const COL_TEXT_AMBER := Color("#f2bc52")
const COL_TEXT_CYAN := Color("#74dff2")
const COL_ROUTE_DOT := Color("#f2bc52")
const COL_ROUTE_GLOW := Color("#3eb890")

# Harmonic stops for the shifting hover gradient outline
const HOVER_GRADIENT_STOPS: Array[Color] = [
	Color("#3eb890"), # Bottle emerald
	Color("#6ce0f2"), # Ice cyan
	Color("#f4be58"), # Solar gold
	Color("#e8834a"), # Warm amber
]

const SHADER_DIR := "res://shaders/"

var ship_ref: Node2D
var world_ref: Node

var _galaxy_data: Dictionary = {}
var _sectors: Array = []
var _galaxy_bounds: Rect2 = Rect2(-100000, -100000, 200000, 200000)

# Expand / collapse animation state
var _expanded: bool = false
var _expand_blend: float = 0.0 # 0.0 = radar, 1.0 = full galaxy map
var _expand_tween: Tween

# Interactive galaxy map camera (pan + zoom)
var _map_zoom: float = 1.0
var _map_pan: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _drag_last: Vector2 = Vector2.ZERO
var _hover_sector_idx: int = -1
var _time: float = 0.0

# Child render layers so star sprites sit ABOVE polygon fills and BELOW dotted routes & tooltips
var _star_layer: Control
var _overlay_layer: Control
var _star_widgets: Array[Dictionary] = []
var _star_anim_mats: Array = [] # [ShaderMaterial, speed_mult]

static var _white_tex: ImageTexture
static var _shader_cache: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = display_size
	size = display_size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = _collapsed_rect().position

	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	_star_layer = Control.new()
	_star_layer.name = "StarIconLayer"
	_star_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_star_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star_layer.visible = false
	add_child(_star_layer)

	_overlay_layer = Control.new()
	_overlay_layer.name = "MapOverlayLayer"
	_overlay_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.draw.connect(_draw_overlay)
	add_child(_overlay_layer)

	get_viewport().size_changed.connect(_on_viewport_resized)


func is_expanded() -> bool:
	return _expanded


func setup_minimap(player_ship: Node2D, world: Node) -> void:
	ship_ref = player_ship
	world_ref = world
	if world_ref != null and world_ref.has_method(&"get_galaxy_map_data"):
		_galaxy_data = world_ref.get_galaxy_map_data()
		_sectors = _galaxy_data.get("sectors", [])
		_galaxy_bounds = _galaxy_data.get("bounds", _galaxy_bounds)
		_build_mini_star_renders()


func _on_viewport_resized() -> void:
	var target := _expanded_rect() if _expanded else _collapsed_rect()
	position = target.position
	size = target.size


func _collapsed_rect() -> Rect2:
	var vp := get_viewport_rect().size
	return Rect2(Vector2(vp.x - display_size.x - 18.0, 18.0), display_size)


func _expanded_rect() -> Rect2:
	var vp := get_viewport_rect().size
	var margin := Vector2(maxf(vp.x * 0.06, 48.0), maxf(vp.y * 0.06, 36.0))
	return Rect2(margin, vp - margin * 2.0)


# --------------------------------------------------
# INPUT (M TO EXPAND, DRAG/WHEEL IN GALAXY VIEW, TAB IN RADAR)
# --------------------------------------------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_galaxy_map"):
		set_expanded(not _expanded)
		get_viewport().set_input_as_handled()
		return
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M and not InputMap.has_action(&"open_galaxy_map"):
			set_expanded(not _expanded)
			get_viewport().set_input_as_handled()
			return
		elif _expanded and event.keycode == KEY_ESCAPE:
			set_expanded(false)
			get_viewport().set_input_as_handled()
			return
		elif _expanded and event.keycode == KEY_R:
			_map_zoom = 1.0
			_map_pan = Vector2.ZERO
			get_viewport().set_input_as_handled()
			return
		elif not _expanded and event.keycode == KEY_TAB:
			range_index = (range_index + 1) % radar_ranges.size()
			get_viewport().set_input_as_handled()
			return


func _gui_input(event: InputEvent) -> void:
	if not _expanded:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at_point(mb.position, 1.18)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at_point(mb.position, 1.0 / 1.18)
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
				_map_zoom = 1.0
				_map_pan = Vector2.ZERO
			_is_dragging = mb.pressed
			_drag_last = mb.position
			accept_event()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_dragging:
			_map_pan += mm.position - _drag_last
			_drag_last = mm.position
			accept_event()
		_update_hover(mm.position)


func _zoom_at_point(local_mouse: Vector2, factor: float) -> void:
	var before_world := _screen_to_world(local_mouse)
	_map_zoom = clampf(_map_zoom * factor, 0.65, 4.2)
	var after_screen := _world_to_screen(before_world)
	_map_pan += (local_mouse - after_screen)


func set_expanded(open: bool) -> void:
	if _expanded == open:
		return
	_expanded = open
	_is_dragging = false
	_hover_sector_idx = -1
	mouse_filter = Control.MOUSE_FILTER_STOP if _expanded else Control.MOUSE_FILTER_IGNORE

	if _expanded:
		_map_zoom = 1.0
		_map_pan = Vector2.ZERO

	if _expand_tween != null and _expand_tween.is_running():
		_expand_tween.kill()

	var target := _expanded_rect() if _expanded else _collapsed_rect()
	_expand_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_expand_tween.tween_property(self, "position", target.position, 0.24)
	_expand_tween.tween_property(self, "size", target.size, 0.24)
	_expand_tween.tween_property(self, "_expand_blend", 1.0 if _expanded else 0.0, 0.24)


# --------------------------------------------------
# MINIATURE LIVE STAR RENDERS (REUSING CELESTIALBODY SHADERS)
# --------------------------------------------------

func _build_mini_star_renders() -> void:
	for child in _star_layer.get_children():
		child.queue_free()
	_star_widgets.clear()
	_star_anim_mats.clear()

	var tex := _get_white_tex()

	for i in range(_sectors.size()):
		var sec: Dictionary = _sectors[i]
		var star_type: String = sec["star_type"]
		var is_core: bool = sec["is_core"]

		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_star_layer.add_child(holder)

		var base_px := 128.0 if is_core else (64.0 if star_type == "yellow_star" else 64.0)

		if CelestialBody.RECIPES.has(star_type):
			var recipe: Dictionary = CelestialBody.RECIPES[star_type]
			var layout: Dictionary = recipe
			if recipe.has("inherit"):
				layout = CelestialBody.RECIPES[recipe["inherit"]]

			var palettes: Dictionary = recipe.get("palettes", layout.get("palettes", {}))
			var layers: Array = layout["layers"]

			var rng := RandomNumberGenerator.new()
			rng.seed = int(sec["star_seed"])
			var base_seed := rng.randf_range(1.0, 10.0)

			for l_i in range(layers.size()):
				var def: Dictionary = layers[l_i]
				var shader_name: String = def["shader"]
				# Skip oversized StarBlobs in map icons to keep star clusters crisp & readable
				if shader_name == "StarBlobs":
					continue

				var sh := _get_shader(shader_name)
				if sh == null:
					continue

				var layer_scale: float = float(def.get("scale", 1.0))
				# Keep flares/accretion disk tidy at icon scale
				var visual_scale := minf(layer_scale, 2.2)

				var mat := ShaderMaterial.new()
				mat.shader = sh

				var params: Dictionary = {}
				params["pixels"] = clampf(roundf(base_px * visual_scale), 16.0, 48.0)
				params["time"] = 0.0
				params["seed"] = 1.0 + fposmod(base_seed + float(def.get("seed_offset", float(l_i) * 2.3)), 9.0)
				params.merge(def.get("params", {}), true)
				params["colors"] = _hex_palette(palettes[def["pal"]])

				for k in params:
					mat.set_shader_parameter(k, params[k])

				var rect := TextureRect.new()
				rect.texture = tex
				rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				rect.stretch_mode = TextureRect.STRETCH_SCALE
				rect.material = mat
				rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

				var icon_sz := base_px * visual_scale
				rect.size = Vector2(icon_sz, icon_sz)
				rect.position = -rect.size * 0.5
				holder.add_child(rect)

				if def.get("animate", true):
					var ts: float = float(params.get("time_speed", 0.0))
					var mult: float = 0.0
					if def.has("time_mult"):
						mult = float(def["time_mult"])
					elif ts != 0.0:
						mult = roundf(float(params.get("size", 1.0))) * 2.0 / ts * float(def.get("time_k", 0.02))
					_star_anim_mats.append([mat, mult])

		_star_widgets.append({
			"holder": holder,
			"sector_idx": i,
			"base_px": base_px,
		})


# --------------------------------------------------
# UPDATE LOOP
# --------------------------------------------------

func _process(delta: float) -> void:
	_time += delta

	var show_galaxy := _expand_blend > 0.12
	_star_layer.visible = show_galaxy

	if show_galaxy:
		# Animate the miniature star shaders
		for entry in _star_anim_mats:
			(entry[0] as ShaderMaterial).set_shader_parameter(&"time", _time * float(entry[1]))

		# Update miniature star positions, zoom scale, and discovery dimming
		var icon_scale := clampf(pow(_map_zoom, 0.55), 0.75, 2.0) * _expand_blend
		for w in _star_widgets:
			var idx: int = w["sector_idx"]
			var sec: Dictionary = _sectors[idx]
			var holder: Control = w["holder"]
			holder.position = _world_to_screen(sec["world_pos"])
			var hover_boost := 1.25 if idx == _hover_sector_idx else 1.0
			holder.scale = Vector2.ONE * (icon_scale * hover_boost)

			var disc := _is_sector_discovered(sec)
			if disc or sec["is_core"]:
				holder.modulate = Color(1.0, 1.0, 1.0, _expand_blend)
			else:
				# Muted misted tint on undiscovered stars so they stay recognizable yet distinct
				holder.modulate = Color(0.58, 0.68, 0.78, 0.72 * _expand_blend)

		if _expanded and not _is_dragging:
			_update_hover(get_local_mouse_position())

	queue_redraw()
	_overlay_layer.queue_redraw()


# --------------------------------------------------
# COORDINATE TRANSFORMS & HOVER HIT-TESTING
# --------------------------------------------------

func _map_fit_scale() -> float:
	var pad := Vector2(72.0, 96.0)
	var usable := (size - pad).max(Vector2(64.0, 64.0))
	var bw := maxf(_galaxy_bounds.size.x, 1.0)
	var bh := maxf(_galaxy_bounds.size.y, 1.0)
	return minf(usable.x / bw, usable.y / bh) * _map_zoom


func _world_to_screen(world_pos: Vector2) -> Vector2:
	var map_center := size * 0.5 + Vector2(0.0, 6.0) + _map_pan
	var gal_center := _galaxy_bounds.get_center()
	return map_center + (world_pos - gal_center) * _map_fit_scale()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var map_center := size * 0.5 + Vector2(0.0, 6.0) + _map_pan
	var gal_center := _galaxy_bounds.get_center()
	return gal_center + (screen_pos - map_center) / maxf(_map_fit_scale(), 0.000001)


func _update_hover(local_mouse: Vector2) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(local_mouse):
		_hover_sector_idx = -1
		return
	var world_mouse := _screen_to_world(local_mouse)
	_hover_sector_idx = -1
	for i in range(_sectors.size()):
		var poly: PackedVector2Array = _sectors[i]["curved_polygon"]
		if Geometry2D.is_point_in_polygon(world_mouse, poly):
			_hover_sector_idx = i
			return


func _is_sector_discovered(sec: Dictionary) -> bool:
	if sec.get("is_core", false):
		return true
	if world_ref != null and world_ref.has_method(&"is_system_discovered"):
		return world_ref.is_system_discovered(int(sec["system_seed"]))
	return false


func _get_active_seed() -> int:
	if world_ref != null and world_ref.has_method(&"get_active_system_seed"):
		return world_ref.get_active_system_seed()
	return 0


# --------------------------------------------------
# LAYER 1 DRAW: RADAR OR CURVED POLYGON GALAXY MESH
# --------------------------------------------------

func _draw() -> void:
	if _expand_blend < 0.15:
		_draw_compact_radar()
	else:
		_draw_galaxy_mesh_base()


func _draw_compact_radar() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COL_BG_RADAR, true)
	draw_rect(Rect2(Vector2.ZERO, size), COL_FRAME_DIM, false, 1.5)
	_draw_corner_brackets(Rect2(Vector2.ZERO, size), 10.0, COL_FRAME, 2.0)

	if ship_ref == null or world_ref == null:
		return

	var center := size * 0.5
	var radar_range: float = radar_ranges[range_index]
	var px_per_unit: float = size.x / radar_range
	var ship_pos := ship_ref.global_position

	# Subtle radar range rings
	draw_arc(center, size.x * 0.25, 0.0, TAU, 48, COL_GRID, 1.0)
	draw_arc(center, size.x * 0.44, 0.0, TAU, 64, COL_GRID, 1.0)

	var contacts: Array = world_ref.get_radar_contacts(
		ship_pos,
		radar_range,
		radar_range <= PLANET_MAX_RANGE,
		radar_range <= MOON_MAX_RANGE
	)

	var reach := size.length() * 0.5
	for c in contacts:
		if not c.has("orbit_radius"):
			continue
		var ring_center: Vector2 = center + (c["orbit_center"] - ship_pos) * px_per_unit
		var ring_radius: float = c["orbit_radius"] * px_per_unit
		if absf(ring_center.distance_to(center) - ring_radius) > reach or ring_radius < 3.0:
			continue
		draw_arc(ring_center, ring_radius, 0.0, TAU, 72, Color(COL_TEXT_CYAN, 0.14), 1.0)

	var window := Rect2(Vector2.ZERO, size).grow(4.0)
	for c in contacts:
		var blip: Vector2 = center + (c["pos"] - ship_pos) * px_per_unit
		if window.has_point(blip):
			draw_circle(blip, BLIP_RADIUS.get(c["kind"], 2.0), c["color"])

	draw_line(Vector2(center.x - 6, center.y), Vector2(center.x + 6, center.y), Color(COL_FRAME, 0.45), 1.0)
	draw_line(Vector2(center.x, center.y - 6), Vector2(center.x, center.y + 6), Color(COL_FRAME, 0.45), 1.0)

	var pulse := 0.55 + 0.45 * sin(_time * 6.5)
	draw_circle(center, 3.5, Color(COL_TEXT_MAIN, pulse))

	var label := "%dk" % int(radar_range / 1000.0) if radar_range < 1000000.0 else "%.1fM" % (radar_range / 1000000.0)
	draw_string(ThemeDB.fallback_font, Vector2(8.0, size.y - 7.0), label + " [TAB]", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_DIM)
	draw_string(ThemeDB.fallback_font, Vector2(size.x - 66.0, size.y - 7.0), "[M] MAP", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_FRAME)


func _draw_galaxy_mesh_base() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COL_BG_MAP, true)

	# Subtle astro-cartography coordinate grid
	var grid_step := 48.0
	var gx := fposmod(_map_pan.x, grid_step)
	while gx < size.x:
		draw_line(Vector2(gx, 0.0), Vector2(gx, size.y), COL_GRID, 1.0)
		gx += grid_step
	var gy := fposmod(_map_pan.y, grid_step)
	while gy < size.y:
		draw_line(Vector2(0.0, gy), Vector2(size.x, gy), COL_GRID, 1.0)
		gy += grid_step

	var active_seed := _get_active_seed()

	# 1. Draw subtle sector-to-sector adjacency lanes
	for i in range(_sectors.size()):
		var sec: Dictionary = _sectors[i]
		var p_a := _world_to_screen(sec["world_pos"])
		var disc_a := _is_sector_discovered(sec)
		var nbs: PackedInt32Array = sec["neighbors"]
		for nb_idx in nbs:
			if nb_idx <= i:
				continue
			var nb_sec: Dictionary = _sectors[nb_idx]
			var p_b := _world_to_screen(nb_sec["world_pos"])
			var both_disc := disc_a and _is_sector_discovered(nb_sec)
			draw_line(p_a, p_b, COL_LANE_DISC if both_disc else COL_LANE, 1.2, true)

	# 2. Draw all curved convex 5-7 vertex sector polygons
	for i in range(_sectors.size()):
		var sec: Dictionary = _sectors[i]
		var curved_world: PackedVector2Array = sec["curved_polygon"]
		var screen_poly := _project_polygon(curved_world)
		if screen_poly.size() < 3:
			continue

		var is_core: bool = sec["is_core"]
		var is_active: bool = (int(sec["system_seed"]) == active_seed)
		var is_disc := _is_sector_discovered(sec)
		var is_hovered := (i == _hover_sector_idx)

		var fill_col := COL_SEC_UNDISC_FILL
		var line_col := COL_SEC_UNDISC_LINE
		var line_w := 1.4

		if is_core:
			fill_col = COL_SEC_CORE_FILL
			line_col = COL_SEC_CORE_LINE
			line_w = 1.8
		elif is_active:
			fill_col = COL_SEC_ACTIVE_FILL
			line_col = COL_SEC_ACTIVE_LINE
			line_w = 2.0
		elif is_disc:
			fill_col = COL_SEC_DISC_FILL
			line_col = COL_SEC_DISC_LINE
			line_w = 1.6

		if is_hovered:
			fill_col = fill_col.lerp(Color("#1f4d4b", fill_col.a), 0.45)

		draw_colored_polygon(screen_poly, fill_col)

		if not is_hovered:
			var closed := screen_poly.duplicate()
			closed.append(screen_poly[0])
			draw_polyline(closed, line_col, line_w, true)

		# Subtle jump-gate diamond emblem (since jump_gate has no star shader)
		if sec["star_type"] == "jump_gate":
			var gp := _world_to_screen(sec["world_pos"])
			var gr := clampf(8.0 * _map_zoom, 5.0, 14.0)
			draw_arc(gp, gr, 0.0, TAU, 24, UniverseGenerator.COLOR_JUMP_GATE, 1.8, true)
			draw_circle(gp, gr * 0.35, Color(UniverseGenerator.COLOR_JUMP_GATE, 0.85))

	# 3. Draw the shifting animated gradient outline on the hovered sector (always on top of static borders)
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size():
		var hovered_poly := _project_polygon(_sectors[_hover_sector_idx]["curved_polygon"])
		_draw_shifting_gradient_outline(hovered_poly, _time * 0.42, 2.6)


# --------------------------------------------------
# LAYER 3 OVERLAY DRAW: MOVING DOTTED LINE, PLAYER MARKER & TELEMETRY HUD
# --------------------------------------------------

func _draw_overlay() -> void:
	if _expand_blend < 0.15:
		return

	# 1. Animated moving dotted trajectory line when hovering an UNDISCOVERED location
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size() and ship_ref != null:
		var target_sec: Dictionary = _sectors[_hover_sector_idx]
		var target_screen := _world_to_screen(target_sec["world_pos"])
		var ship_screen := _world_to_screen(ship_ref.global_position)

		if not _is_sector_discovered(target_sec):
			_draw_moving_dotted_line(ship_screen, target_screen)

			# Pulsing destination lock ring on the undiscovered star
			var pulse_r := 13.0 + sin(_time * 5.0) * 2.5
			_overlay_layer.draw_arc(target_screen, pulse_r, 0.0, TAU, 32, Color(COL_ROUTE_DOT, 0.85), 1.6, true)
			_overlay_layer.draw_arc(target_screen, pulse_r + 4.5, _time * 1.4, _time * 1.4 + PI * 0.65, 16, Color(COL_TEXT_CYAN, 0.65), 1.3, true)
			_overlay_layer.draw_arc(target_screen, pulse_r + 4.5, _time * 1.4 + PI, _time * 1.4 + PI * 1.65, 16, Color(COL_TEXT_CYAN, 0.65), 1.3, true)

	# 2. Player ship chevron marker
	if ship_ref != null:
		var sp := _world_to_screen(ship_ref.global_position)
		var pulse := 0.65 + 0.35 * sin(_time * 6.0)
		_overlay_layer.draw_arc(sp, 9.5 + sin(_time * 4.0) * 1.5, 0.0, TAU, 24, Color(COL_SEC_ACTIVE_LINE, 0.55 * pulse), 1.5, true)
		var fwd := Vector2.UP.rotated(ship_ref.rotation)
		var right := Vector2.RIGHT.rotated(ship_ref.rotation)
		var tri := PackedVector2Array([
			sp + fwd * 7.5,
			sp - fwd * 5.0 + right * 5.0,
			sp - fwd * 2.5,
			sp - fwd * 5.0 - right * 5.0,
		])
		_overlay_layer.draw_colored_polygon(tri, Color("#e8fff7"))

	# 3. Sleek frame border & corner brackets
	_overlay_layer.draw_rect(Rect2(Vector2.ZERO, size), COL_FRAME_DIM, false, 1.5)
	_draw_corner_brackets_on(_overlay_layer, Rect2(Vector2.ZERO, size), 18.0, COL_FRAME, 2.2)

	# 4. Header telemetry bar
	var header_h := 34.0
	_overlay_layer.draw_rect(Rect2(Vector2(1.0, 1.0), Vector2(size.x - 2.0, header_h)), Color("#08111cd9"), true)
	_overlay_layer.draw_line(Vector2(0.0, header_h), Vector2(size.x, header_h), COL_FRAME_DIM, 1.0)

	var struct_title: String = _galaxy_data.get("structure_name", "GALAXY")
	var disc_count := 0
	for s in _sectors:
		if _is_sector_discovered(s):
			disc_count += 1

	_overlay_layer.draw_string(
		ThemeDB.fallback_font,
		Vector2(16.0, 22.0),
		"ASTROMETRICS // %s" % struct_title,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, COL_TEXT_MAIN
	)
	_overlay_layer.draw_string(
		ThemeDB.fallback_font,
		Vector2(size.x - 290.0, 22.0),
		"CHARTED: %d / %d   [DRAG] PAN  [WHEEL] ZOOM  [M] CLOSE" % [disc_count, _sectors.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_DIM
	)

	# 5. Hovered Sector Telemetry Card (bottom-left inside map)
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size():
		_draw_hover_card(_sectors[_hover_sector_idx])


func _draw_shifting_gradient_outline(poly: PackedVector2Array, phase: float, width: float) -> void:
	var n := poly.size()
	if n < 3:
		return

	# Compute cumulative arc length so the gradient flows at constant speed around the curved perimeter
	var total_len := 0.0
	var seg_lens := PackedFloat32Array()
	seg_lens.resize(n)
	for i in range(n):
		var d := poly[i].distance_to(poly[(i + 1) % n])
		seg_lens[i] = d
		total_len += d
	if total_len < 1.0:
		return

	var acc := 0.0
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var u := (acc + seg_lens[i] * 0.5) / total_len
		var col := _sample_harmonic_gradient(u - phase)
		# Soft outer glow pass + crisp inner core stroke
		draw_line(a, b, Color(col.r, col.g, col.b, 0.28), width + 4.5, true)
		draw_line(a, b, col, width, true)
		acc += seg_lens[i]


func _sample_harmonic_gradient(t: float) -> Color:
	var count := HOVER_GRADIENT_STOPS.size()
	var wrapped: float = fposmod(t, 1.0) * float(count)
	var i0 := int(floorf(wrapped)) % count
	var i1 := (i0 + 1) % count
	var frac: float = wrapped - floorf(wrapped)
	return HOVER_GRADIENT_STOPS[i0].lerp(HOVER_GRADIENT_STOPS[i1], frac)

func _draw_moving_dotted_line(from_pt: Vector2, to_pt: Vector2) -> void:
	var delta := to_pt - from_pt
	var total_dist := delta.length()
	if total_dist < 8.0:
		return

	var dir := delta / total_dist
	var spacing := 11.0
	var speed := 34.0 # Pixels per second marching toward the undiscovered destination
	var offset := fposmod(_time * speed, spacing)

	# Faint continuous trajectory guide underneath the moving dots
	_overlay_layer.draw_line(from_pt, to_pt, Color(COL_ROUTE_GLOW, 0.16), 1.2, true)

	var d := offset
	while d < total_dist - 6.0:
		var frac := d / total_dist
		# Soft fade near start and destination
		var edge_fade := clampf(minf(frac * 8.0, (1.0 - frac) * 8.0), 0.15, 1.0)
		var pt := from_pt + dir * d
		var dot_col := COL_ROUTE_GLOW.lerp(COL_ROUTE_DOT, frac)

		_overlay_layer.draw_circle(pt, 3.2, Color(dot_col.r, dot_col.g, dot_col.b, 0.22 * edge_fade))
		_overlay_layer.draw_circle(pt, 1.8, Color(dot_col.r, dot_col.g, dot_col.b, 0.95 * edge_fade))
		d += spacing

	# Midpoint distance tag along the trajectory line
	if ship_ref != null:
		var world_dist_k := ship_ref.global_position.distance_to(_screen_to_world(to_pt)) / 1000.0
		var mid := (from_pt + to_pt) * 0.5 + Vector2(-dir.y, dir.x) * 14.0
		var tag := "%.1f kU  //  UNCHARTED" % world_dist_k
		var box := Rect2(mid - Vector2(6.0, 12.0), Vector2(142.0, 18.0))
		_overlay_layer.draw_rect(box, Color("#060b13e0"), true)
		_overlay_layer.draw_rect(box, Color(COL_ROUTE_DOT, 0.55), false, 1.0)
		_overlay_layer.draw_string(ThemeDB.fallback_font, mid + Vector2(0.0, 1.0), tag, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_AMBER)


func _draw_hover_card(sec: Dictionary) -> void:
	var card := Rect2(Vector2(16.0, size.y - 98.0), Vector2(262.0, 82.0))
	var is_disc := _is_sector_discovered(sec)
	var border_col := COL_SEC_ACTIVE_LINE if is_disc else COL_TEXT_AMBER

	_overlay_layer.draw_rect(card, Color("#070e18eb"), true)
	_overlay_layer.draw_rect(card, Color(border_col, 0.7), false, 1.5)
	_overlay_layer.draw_line(
		card.position + Vector2(0.0, 22.0),
		card.position + Vector2(card.size.x, 22.0),
		Color(border_col, 0.35), 1.0
	)

	var status := "CHARTED" if is_disc else "UNDISCOVERED"
	var star_label: String = str(sec["star_type"]).replace("_", " ").to_upper()
	var dist_str := "---"
	if ship_ref != null:
		dist_str = "%.1f kU" % (ship_ref.global_position.distance_to(sec["world_pos"]) / 1000.0)

	_overlay_layer.draw_string(ThemeDB.fallback_font, card.position + Vector2(10.0, 16.0), sec["name"], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, COL_TEXT_MAIN)
	_overlay_layer.draw_string(ThemeDB.fallback_font, card.position + Vector2(158.0, 16.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, border_col)
	_overlay_layer.draw_string(ThemeDB.fallback_font, card.position + Vector2(10.0, 40.0), "STAR CLASS : %s" % star_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_CYAN)
	_overlay_layer.draw_string(ThemeDB.fallback_font, card.position + Vector2(10.0, 56.0), "SECTOR MESH: %d-SIDED CONVEX" % int(sec["vertex_count"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_DIM)
	_overlay_layer.draw_string(ThemeDB.fallback_font, card.position + Vector2(10.0, 72.0), "DISTANCE   : %s" % dist_str, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, COL_TEXT_MAIN)


# --------------------------------------------------
# HELPERS
# --------------------------------------------------

func _project_polygon(world_poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(world_poly.size())
	for i in range(world_poly.size()):
		out[i] = _world_to_screen(world_poly[i])
	return out


func _draw_corner_brackets(r: Rect2, arm: float, col: Color, w: float) -> void:
	_draw_corner_brackets_on(self, r, arm, col, w)


func _draw_corner_brackets_on(canvas: CanvasItem, r: Rect2, arm: float, col: Color, w: float) -> void:
	var tl := r.position
	var tr := Vector2(r.end.x, r.position.y)
	var bl := Vector2(r.position.x, r.end.y)
	var br := r.end
	canvas.draw_line(tl, tl + Vector2(arm, 0.0), col, w)
	canvas.draw_line(tl, tl + Vector2(0.0, arm), col, w)
	canvas.draw_line(tr, tr + Vector2(-arm, 0.0), col, w)
	canvas.draw_line(tr, tr + Vector2(0.0, arm), col, w)
	canvas.draw_line(bl, bl + Vector2(arm, 0.0), col, w)
	canvas.draw_line(bl, bl + Vector2(0.0, -arm), col, w)
	canvas.draw_line(br, br + Vector2(-arm, 0.0), col, w)
	canvas.draw_line(br, br + Vector2(0.0, -arm), col, w)


func _hex_palette(hexes: Array) -> PackedColorArray:
	var out := PackedColorArray()
	for hex in hexes:
		out.append(Color.html(str(hex)))
	return out


static func _get_shader(shader_name: String) -> Shader:
	if not _shader_cache.has(shader_name):
		var path: String = SHADER_DIR + shader_name + ".gdshader"
		if not ResourceLoader.exists(path):
			return null
		_shader_cache[shader_name] = load(path)
	return _shader_cache[shader_name]


static func _get_white_tex() -> ImageTexture:
	if _white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex
