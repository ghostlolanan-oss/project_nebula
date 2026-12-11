extends TextureRect

@export_group("Minimap")
@export var compact_size: Vector2i = Vector2i(200, 200)
@export var expanded_minimap_size: Vector2i = Vector2i(400, 300)
@export var range_2x: float = 50000.0 # Local constellation neighborhood + moons
@export var range_4x: float = 100000.0 # Covers roughly one full star system (diameter ~56k)
@export var start_at_4x: bool = true

@export_group("Isometric Galaxy Map")
@export_range(1, 4, 1) var galaxy_pixel_scale: int = 1
@export var galaxy_wide_world_span: float = 445000.0  # Level 1 (WIDE): regional cluster (~4 sectors), never full galaxy
@export var galaxy_close_world_span: float = 145000.0  # Level 2 (CLOSE): zoomed into system + circling grid planets
@export var holo_planet_orbit_speed: float = 0.24     # Gentle holographic circling speed (0.0 = static angles)
@export var holo_orbit_scale: float = 0.86            # Keeps outer system rings neatly inside sector bounds

const HOLO_SPHERE_SHADER_PATH := "res://shaders/holo_grid_sphere.gdshader"

# ---- Tactical Holographic Palette (Obsidian + Burnt Orange + Solar Gold + Holo Emerald) ----
const COL_BG := Color("#07080b")
const COL_BG_PANEL := Color("#0a0c11")
const COL_ISO_GRID := Color("#161a22")
const COL_DOT_GRID := Color("#141d29")
const COL_FRAME := Color("#e86336")
const COL_FRAME_MINT := Color("#42d99b")
const COL_FRAME_DIM := Color("#3a221c")
const COL_FRAME_DIM_MINIMAP := Color("#1a3c3c")

const COL_CONSTELLATION := Color("#2a6f68")
const COL_RING_DOT := Color("#16303c")

# Sector Visibility States (Fog of War)
const VIS_FOG := 0
const VIS_NEIGHBOR := 1
const VIS_DISCOVERED := 2

const COL_FOG_FILL := Color("#0a0b0f")
const COL_FOG_LINE := Color("#181b22")
const COL_FOG_HATCH := Color("#14171e")

const COL_NEIGHBOR_FILL := Color("#14100f")
const COL_NEIGHBOR_LINE := Color("#5e3624")

const COL_DISC_FILL := Color("#0d1c19")
const COL_DISC_LINE := Color("#38c78d")
const COL_ACTIVE_FILL := Color("#122923")
const COL_ACTIVE_LINE := Color("#54f0b0")
const COL_CORE_FILL := Color("#1d100d")
const COL_CORE_LINE := Color("#e86336")

const COL_LANE_DISC := Color("#38c78d")
const COL_LANE_NEIGHBOR := Color("#78432c")

const COL_ORBIT_RING := Color("#b8582c")
const COL_ORBIT_RING_OUTER := Color("#5c301c")
const COL_HOVER_A := Color("#f4b044")
const COL_HOVER_B := Color("#ff6838")
const COL_ROUTE_START := Color("#4ce0a8")
const COL_ROUTE_END := Color("#f4b044")

const COL_TEXT_MAIN := Color("#f0e6d8")
const COL_TEXT_DIM := Color("#7b7f8c")
const COL_TEXT_CYAN := Color("#6de0f2")
const COL_TEXT_MINT := Color("#4ce0a8")
const COL_TEXT_AMBER := Color("#f4b044")
const COL_TEXT_ORANGE := Color("#f06636")

# ---- Wireframe Hologram Color Profiles per Celestial Body Type ----
const HOLO_PALETTES := {
	"yellow_star": {
		"line": Color("#f26b2e"), "glow": Color("#ffe56b"),
		"core": Color(0.14, 0.05, 0.03, 0.90), "ring": Color("#ffb84d"),
		"has_ring": false, "is_bh": false, "lat": 5.0, "lon": 8.0, "spin": 0.45,
	},
	"red_dwarf": {
		"line": Color("#de3d28"), "glow": Color("#ff9860"),
		"core": Color(0.13, 0.03, 0.03, 0.90), "ring": Color("#ff7048"),
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 7.0, "spin": 0.55,
	},
	"neutron_star": {
		"line": Color("#38b8ff"), "glow": Color("#e4fbff"),
		"core": Color(0.03, 0.08, 0.14, 0.90), "ring": Color("#7ce4ff"),
		"has_ring": false, "is_bh": false, "lat": 5.0, "lon": 8.0, "spin": 1.35,
	},
	"black_hole": {
		"line": Color("#f07830"), "glow": Color("#fff0b5"),
		"core": Color(0.02, 0.01, 0.03, 0.98), "ring": Color("#f05a28"),
		"has_ring": true, "is_bh": true, "lat": 4.0, "lon": 6.0, "spin": 0.95,
	},
	"supermassive_black_hole": {
		"line": Color("#ff8a36"), "glow": Color("#fff7c8"),
		"core": Color(0.02, 0.01, 0.03, 0.99), "ring": Color("#f25424"),
		"has_ring": true, "is_bh": true, "lat": 5.0, "lon": 8.0, "spin": 0.75,
	},
	"jump_gate": {
		"line": Color("#3ae6b8"), "glow": Color("#c8fff0"),
		"core": Color(0.04, 0.12, 0.11, 0.85), "ring": Color("#4ce8c8"),
		"has_ring": true, "is_bh": false, "lat": 3.0, "lon": 6.0, "spin": 0.85,
	},
	"earth_like": {
		"line": Color("#3de098"), "glow": Color("#b4ffe0"),
		"core": Color(0.03, 0.11, 0.09, 0.90), "ring": Color("#54e6b0"),
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.60,
	},
	"gas_giant": {
		"line": Color("#eb8d42"), "glow": Color("#ffe08a"),
		"core": Color(0.12, 0.06, 0.04, 0.90), "ring": Color("#f2b655"),
		"has_ring": true, "is_bh": false, "lat": 5.0, "lon": 8.0, "spin": 0.50,
	},
	"lava": {
		"line": Color("#f04e2c"), "glow": Color("#ffc247"),
		"core": Color(0.14, 0.04, 0.03, 0.92), "ring": Color("#ff7838"),
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.65,
	},
	"desert": {
		"line": Color("#e09848"), "glow": Color("#ffe099"),
		"core": Color(0.11, 0.07, 0.03, 0.90), "ring": Color("#f0b868"),
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.52,
	},
	"ice": {
		"line": Color("#64ccf2"), "glow": Color("#e0f8ff"),
		"core": Color(0.04, 0.09, 0.13, 0.90), "ring": Color("#9ce8ff"),
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.48,
	},
	"mercury_like": {
		"line": Color("#9eb2c4"), "glow": Color("#e0ecf5"),
		"core": Color(0.07, 0.08, 0.10, 0.90), "ring": Color("#b8cad9"),
		"has_ring": false, "is_bh": false, "lat": 3.0, "lon": 5.0, "spin": 0.45,
	},
	"moon": {
		"line": Color("#8ca2b5"), "glow": Color("#d0e0ed"),
		"core": Color(0.06, 0.07, 0.09, 0.88), "ring": Color("#a0b4c4"),
		"has_ring": false, "is_bh": false, "lat": 3.0, "lon": 4.0, "spin": 0.70,
	},
}

# ---- Crisp 3x5 Pixel Bitmap Font ----
const GLYPHS_3X5 := {
	"A": [2, 5, 7, 5, 5], "B": [6, 5, 6, 5, 6], "C": [3, 4, 4, 4, 3],
	"D": [6, 5, 5, 5, 6], "E": [7, 4, 6, 4, 7], "F": [7, 4, 6, 4, 4],
	"G": [3, 4, 5, 5, 3], "H": [5, 5, 7, 5, 5], "I": [7, 2, 2, 2, 7],
	"J": [1, 1, 1, 5, 2], "K": [5, 5, 6, 5, 5], "L": [4, 4, 4, 4, 7],
	"M": [5, 7, 5, 5, 5], "N": [5, 7, 7, 5, 5], "O": [2, 5, 5, 5, 2],
	"P": [6, 5, 6, 4, 4], "Q": [2, 5, 5, 6, 3], "R": [6, 5, 6, 5, 5],
	"S": [3, 4, 2, 1, 6], "T": [7, 2, 2, 2, 2], "U": [5, 5, 5, 5, 7],
	"V": [5, 5, 5, 5, 2], "W": [5, 5, 5, 7, 5], "X": [5, 5, 2, 5, 5],
	"Y": [5, 5, 2, 2, 2], "Z": [7, 1, 2, 4, 7],
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [6, 1, 2, 4, 7],
	"3": [6, 1, 2, 1, 6], "4": [5, 5, 7, 1, 1], "5": [7, 4, 6, 1, 6],
	"6": [3, 4, 7, 5, 7], "7": [7, 1, 2, 2, 2], "8": [7, 5, 7, 5, 7],
	"9": [7, 5, 7, 1, 6],
	"-": [0, 0, 7, 0, 0], "/": [1, 1, 2, 4, 4], ".": [0, 0, 0, 0, 2],
	":": [0, 2, 0, 2, 0], "[": [6, 4, 4, 4, 6], "]": [3, 1, 1, 1, 3],
	"+": [0, 2, 7, 2, 0], " ": [0, 0, 0, 0, 0],
}

const INV_SQRT2 := 0.70710678

var ship_ref: Node2D
var world_ref: Node

var _galaxy_data: Dictionary = {}
var _sectors: Array = []
var _hyperlanes: Array = []
var _galaxy_bounds: Rect2 = Rect2(-100000, -100000, 200000, 200000)
var _sector_vis: PackedByteArray = PackedByteArray()
var _local_sys_cache: Dictionary = {}

# Minimap state (200x200 <-> 400x300 via TAB, 2X <-> 4X via V or click)
var _minimap_large: bool = false
var _mag_is_4x: bool = true

# Isometric Galaxy Map state (M)
var _galaxy_open: bool = false
var _galaxy_zoom_close: bool = false # false = WIDE (regional + FoW), true = CLOSE (system + circling grid planets)
var _iso_cam_world: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _drag_last_buf: Vector2 = Vector2.ZERO
var _hover_sector_idx: int = -1
var _time: float = 0.0

# Dedicated GPU pixel-art SubViewport + 3 layered nodes
var _viewport: SubViewport
var _base_canvas: Node2D
var _holo_layer: Node2D
var _hud_canvas: Node2D
var _buf_size: Vector2i = Vector2i(200, 200)

# Pooled ShaderMaterial Sprite2D nodes for grid spheres (stars, planets, black holes, moons)
var _holo_shader: Shader
var _white_tex: ImageTexture
var _holo_pool: Array[Dictionary] = []


func _ready() -> void:
	_mag_is_4x = start_at_4x
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	scale = Vector2.ONE
	pivot_offset = Vector2.ZERO

	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0

	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)

	if ResourceLoader.exists(HOLO_SPHERE_SHADER_PATH):
		_holo_shader = load(HOLO_SPHERE_SHADER_PATH) as Shader
	else:
		push_error("Minimap: missing shader " + HOLO_SPHERE_SHADER_PATH)

	_viewport = SubViewport.new()
	_viewport.name = "PixelMapViewport"
	_viewport.size = compact_size
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_2d = Viewport.MSAA_DISABLED
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.snap_2d_transforms_to_pixel = true
	_viewport.snap_2d_vertices_to_pixel = false
	add_child(_viewport)

	_base_canvas = Node2D.new()
	_base_canvas.name = "BaseCanvas"
	_base_canvas.z_index = 0
	_base_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_canvas.draw.connect(_on_base_draw)
	_viewport.add_child(_base_canvas)

	_holo_layer = Node2D.new()
	_holo_layer.name = "HoloSpheresLayer"
	_holo_layer.z_index = 100
	_holo_layer.visible = false
	_viewport.add_child(_holo_layer)

	_hud_canvas = Node2D.new()
	_hud_canvas.name = "HudOverlayCanvas"
	_hud_canvas.z_index = 2500
	_hud_canvas.visible = false
	_hud_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hud_canvas.draw.connect(_on_hud_draw)
	_viewport.add_child(_hud_canvas)

	texture = _viewport.get_texture()

	_apply_layout_rect()
	get_viewport().size_changed.connect(_apply_layout_rect)


func is_expanded() -> bool:
	return _galaxy_open


func setup_minimap(player_ship: Node2D, world: Node) -> void:
	ship_ref = player_ship
	world_ref = world
	_local_sys_cache.clear()
	if world_ref != null and world_ref.has_method(&"get_galaxy_map_data"):
		_galaxy_data = world_ref.get_galaxy_map_data()
		_sectors = _galaxy_data.get("sectors", [])
		_hyperlanes = _galaxy_data.get("hyperlanes", [])
		_galaxy_bounds = _galaxy_data.get("bounds", _galaxy_bounds)
		_refresh_fog_of_war()
	if ship_ref != null:
		_iso_cam_world = ship_ref.global_position


# --------------------------------------------------
# LAYOUT & EXACT INTEGER PIXEL-BUFFER RESOLUTION
# --------------------------------------------------

func _minimap_layout() -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	var buf: Vector2i = expanded_minimap_size if _minimap_large else compact_size
	var rect_sz := Vector2(float(buf.x), float(buf.y))
	var pos := Vector2(floorf(vp.x - rect_sz.x - 18.0), 18.0)
	return {"rect": Rect2(pos, rect_sz), "buf": buf}


func _galaxy_layout() -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	var scale_div := maxi(galaxy_pixel_scale, 1)
	var margin_x := maxf(vp.x * 0.06, 48.0)
	var margin_y := maxf(vp.y * 0.06, 36.0)
	var avail_w := maxf(vp.x - margin_x * 2.0, 128.0)
	var avail_h := maxf(vp.y - margin_y * 2.0, 128.0)

	var buf := Vector2i(
		maxi(int(floorf(avail_w / float(scale_div))), 64),
		maxi(int(floorf(avail_h / float(scale_div))), 64)
	)
	var rect_sz := Vector2(float(buf.x * scale_div), float(buf.y * scale_div))
	var pos := ((vp - rect_sz) * 0.5).floor()
	return {"rect": Rect2(pos, rect_sz), "buf": buf}


func _apply_layout_rect() -> void:
	var layout: Dictionary = _galaxy_layout() if _galaxy_open else _minimap_layout()
	var target: Rect2 = layout["rect"]
	var next_buf: Vector2i = layout["buf"]

	# Clear custom_minimum_size BEFORE resizing so shrinking never clamps or offsets the minimap
	custom_minimum_size = Vector2.ZERO
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 0.0
	anchor_bottom = 0.0
	offset_left = target.position.x
	offset_top = target.position.y
	offset_right = target.end.x
	offset_bottom = target.end.y
	position = target.position
	size = target.size

	_buf_size = next_buf
	if _viewport != null and _viewport.size != _buf_size:
		_viewport.size = _buf_size

	if _holo_layer != null:
		_holo_layer.visible = _galaxy_open
	if _hud_canvas != null:
		_hud_canvas.visible = _galaxy_open

	if _base_canvas != null:
		_base_canvas.queue_redraw()
	if _hud_canvas != null:
		_hud_canvas.queue_redraw()


# --------------------------------------------------
# INPUT
#  Minimap:
#    - TAB       : Expand/collapse minimap resolution (200x200 <-> 400x300)
#    - V / Click : Toggle minimap magnification (2X <-> 4X)
#  Galaxy Map (M):
#    - Wheel / V : Toggle 2 galaxy magnification levels (WIDE <-> CLOSE)
#    - Drag      : Pan isometric tactical camera
#    - Dbl-Click : Focus discovered sector & zoom CLOSE
#    - R         : Recenter camera on player ship
# --------------------------------------------------

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"open_galaxy_map"):
		set_galaxy_open(not _galaxy_open)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M and not InputMap.has_action(&"open_galaxy_map"):
			set_galaxy_open(not _galaxy_open)
			get_viewport().set_input_as_handled()
			return
		elif _galaxy_open and event.keycode == KEY_ESCAPE:
			set_galaxy_open(false)
			get_viewport().set_input_as_handled()
			return
		elif _galaxy_open and event.keycode == KEY_R:
			if ship_ref != null:
				_iso_cam_world = ship_ref.global_position
			get_viewport().set_input_as_handled()
			return
		elif _galaxy_open and event.keycode == KEY_V:
			_galaxy_zoom_close = not _galaxy_zoom_close
			get_viewport().set_input_as_handled()
			return
		elif not _galaxy_open and event.keycode == KEY_TAB:
			_minimap_large = not _minimap_large
			_apply_layout_rect()
			get_viewport().set_input_as_handled()
			return
		elif not _galaxy_open and event.keycode == KEY_V:
			_mag_is_4x = not _mag_is_4x
			get_viewport().set_input_as_handled()
			return


func _gui_input(event: InputEvent) -> void:
	if not _galaxy_open:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_mag_is_4x = not _mag_is_4x
				accept_event()
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var buf_pos := _local_to_buf(mb.position)
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if not _galaxy_zoom_close:
				var anchor_world := _buf_to_world(buf_pos)
				_galaxy_zoom_close = true
				_iso_cam_world = _iso_cam_world.lerp(anchor_world, 0.55)
				_clamp_iso_camera()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _galaxy_zoom_close:
				_galaxy_zoom_close = false
				_clamp_iso_camera()
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
				_update_hover(buf_pos)
				if _hover_sector_idx >= 0 and _sector_vis[_hover_sector_idx] == VIS_DISCOVERED:
					_iso_cam_world = _sectors[_hover_sector_idx]["world_pos"]
					_galaxy_zoom_close = true
				elif ship_ref != null:
					_iso_cam_world = ship_ref.global_position
					_galaxy_zoom_close = not _galaxy_zoom_close
				_clamp_iso_camera()
			_is_dragging = mb.pressed
			_drag_last_buf = buf_pos
			accept_event()

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var buf_pos := _local_to_buf(mm.position)
		if _is_dragging:
			var prev_world := _buf_to_world(_drag_last_buf)
			var curr_world := _buf_to_world(buf_pos)
			_iso_cam_world -= (curr_world - prev_world)
			_clamp_iso_camera()
			_drag_last_buf = buf_pos
			accept_event()
		_update_hover(buf_pos)


func set_galaxy_open(open: bool) -> void:
	if _galaxy_open == open:
		return
	_galaxy_open = open
	_is_dragging = false
	_hover_sector_idx = -1
	if _galaxy_open:
		_galaxy_zoom_close = false
		if ship_ref != null:
			_iso_cam_world = ship_ref.global_position
		_refresh_fog_of_war()
	else:
		_hide_all_holo_sprites()
	_apply_layout_rect()


func set_expanded(open: bool) -> void:
	set_galaxy_open(open)


func _local_to_buf(local_pt: Vector2) -> Vector2:
	var safe_sz := size.max(Vector2.ONE)
	return Vector2(
		local_pt.x * float(_buf_size.x) / safe_sz.x,
		local_pt.y * float(_buf_size.y) / safe_sz.y
	)


func _clamp_iso_camera() -> void:
	var pad := UniverseGenerator.SECTOR_MIN_SEP * 0.5
	_iso_cam_world.x = clampf(_iso_cam_world.x, _galaxy_bounds.position.x - pad, _galaxy_bounds.end.x + pad)
	_iso_cam_world.y = clampf(_iso_cam_world.y, _galaxy_bounds.position.y - pad, _galaxy_bounds.end.y + pad)


# --------------------------------------------------
# FOG OF WAR & SYSTEM DATA ACCESS
# --------------------------------------------------

func _refresh_fog_of_war() -> void:
	var n := _sectors.size()
	if _sector_vis.size() != n:
		_sector_vis.resize(n)
	for i in range(n):
		_sector_vis[i] = VIS_FOG

	# Pass 1: mark discovered sectors
	for i in range(n):
		if _is_sector_discovered(_sectors[i]):
			_sector_vis[i] = VIS_DISCOVERED

	# Pass 2: mark immediate Voronoi neighbors of discovered sectors as visible sensor-edge
	for i in range(n):
		if _sector_vis[i] != VIS_DISCOVERED:
			continue
		var nbs: PackedInt32Array = _sectors[i]["neighbors"]
		for nb in nbs:
			if nb >= 0 and nb < n and _sector_vis[nb] == VIS_FOG:
				_sector_vis[nb] = VIS_NEIGHBOR


func _is_sector_discovered(sec: Dictionary) -> bool:
	if world_ref != null and world_ref.has_method(&"is_system_discovered"):
		return world_ref.is_system_discovered(int(sec["system_seed"]))
	return false


func _get_active_seed() -> int:
	if world_ref != null and world_ref.has_method(&"get_active_system_seed"):
		return world_ref.get_active_system_seed()
	return 0


func _get_system_data_for_sector(sec: Dictionary) -> Dictionary:
	if world_ref != null and world_ref.has_method(&"get_system_map_data"):
		return world_ref.get_system_map_data(sec)
	var sys_seed: int = int(sec["system_seed"])
	if not _local_sys_cache.has(sys_seed):
		_local_sys_cache[sys_seed] = UniverseGenerator.generate_system_data(sys_seed, str(sec["type"]))
	return _local_sys_cache[sys_seed]


# --------------------------------------------------
# ISOMETRIC 2:1 PROJECTION & EXACT INVERSE PICKING
# --------------------------------------------------

func _iso_scale() -> float:
	var span: float = galaxy_close_world_span if _galaxy_zoom_close else galaxy_wide_world_span
	var usable_w := maxf(float(_buf_size.x) - 24.0, 64.0)
	var usable_h := maxf(float(_buf_size.y) - 32.0, 64.0)
	return minf(usable_w, usable_h * 1.85) / maxf(span, 1000.0)


func _iso_center() -> Vector2:
	return Vector2(floorf(float(_buf_size.x) * 0.5), floorf(float(_buf_size.y) * 0.52) + 4.0)


func _world_to_buf(world_pos: Vector2) -> Vector2:
	var rel := (world_pos - _iso_cam_world) * _iso_scale()
	var iso_x := (rel.x - rel.y) * INV_SQRT2
	var iso_y := (rel.x + rel.y) * (INV_SQRT2 * 0.5)
	return _iso_center() + Vector2(iso_x, iso_y)


func _buf_to_world(buf_pos: Vector2) -> Vector2:
	var d := buf_pos - _iso_center()
	var inv_s := 1.0 / maxf(_iso_scale(), 0.0000001)
	var wx := (d.x + 2.0 * d.y) * INV_SQRT2 * inv_s
	var wy := (2.0 * d.y - d.x) * INV_SQRT2 * inv_s
	return _iso_cam_world + Vector2(wx, wy)


func _update_hover(buf_mouse: Vector2) -> void:
	if not Rect2(0.0, 14.0, float(_buf_size.x), float(_buf_size.y) - 14.0).has_point(buf_mouse):
		_hover_sector_idx = -1
		return
	var world_mouse := _buf_to_world(buf_mouse)
	_hover_sector_idx = -1
	for i in range(_sectors.size()):
		# Fogged sectors cannot be probed or hovered
		if _sector_vis[i] == VIS_FOG:
			continue
		var poly: PackedVector2Array = _sectors[i].get("sector_polygon", _sectors[i]["curved_polygon"])
		if Geometry2D.is_point_in_polygon(world_mouse, poly):
			_hover_sector_idx = i
			return


# --------------------------------------------------
# UPDATE LOOP
# --------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if _galaxy_open:
		_refresh_fog_of_war()
		if not _is_dragging:
			_update_hover(_local_to_buf(get_local_mouse_position()))
		_update_holo_sprites()
		if _hud_canvas != null:
			_hud_canvas.queue_redraw()
	if _base_canvas != null:
		_base_canvas.queue_redraw()


# --------------------------------------------------
# POOLED SHADER SPRITES FOR ISOMETRIC WIREFRAME GRID PLANETS & STARS
# --------------------------------------------------

func _acquire_holo_slot(slot_idx: int) -> Dictionary:
	while _holo_pool.size() <= slot_idx:
		var mat := ShaderMaterial.new()
		mat.shader = _holo_shader

		var sp := Sprite2D.new()
		sp.texture = _white_tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.centered = false
		sp.material = mat
		sp.visible = false
		_holo_layer.add_child(sp)
		_holo_pool.append({"sprite": sp, "mat": mat})
	return _holo_pool[slot_idx]


func _hide_all_holo_sprites() -> void:
	for item in _holo_pool:
		(item["sprite"] as Sprite2D).visible = false


func _update_holo_sprites() -> void:
	if _holo_shader == null:
		return

	var w := float(_buf_size.x)
	var h := float(_buf_size.y)
	var view_pad := 28.0
	var active_entries: Array[Dictionary] = []

	for i in range(_sectors.size()):
		var vis: int = _sector_vis[i]
		if vis == VIS_FOG:
			continue

		var sec: Dictionary = _sectors[i]
		var star_world: Vector2 = sec["world_pos"]
		var star_buf: Vector2 = _world_to_buf(star_world)

		var star_in_view := (
			star_buf.x >= -view_pad and star_buf.x <= w + view_pad
			and star_buf.y >= 10.0 - view_pad and star_buf.y <= h + view_pad
		)

		var star_type: String = str(sec["star_type"])
		var is_core: bool = bool(sec["is_core"])

		if star_in_view:
			var base_diam: float
			if _galaxy_zoom_close:
				base_diam = 50.0 if is_core else (32.0 if star_type == "yellow_star" else 28.0)
			else:
				base_diam = 80.0 if is_core else (64.0 if star_type == "yellow_star" else 48.0)
			if i == _hover_sector_idx:
				base_diam += 2.0

			active_entries.append({
				"pos": star_buf.floor() + Vector2(0.0, -roundf(base_diam * 0.45)),
				"sort_y": star_buf.y,
				"type": star_type,
				"diameter": base_diam,
				"alpha": 1.0 if vis == VIS_DISCOVERED else 0.52,
				"seed_phase": float(int(sec["star_seed"]) % 997) * 0.037,
			})

		# In CLOSE magnification, show circling grid-wireframe planets for discovered systems
		if _galaxy_zoom_close and vis == VIS_DISCOVERED and star_type != "jump_gate":
			# Quick reject if whole sector is off-screen
			var sys_px_r := UniverseGenerator.SYSTEM_RADIUS * _iso_scale() + 24.0
			if (
				star_buf.x < -sys_px_r or star_buf.x > w + sys_px_r
				or star_buf.y < 14.0 - sys_px_r or star_buf.y > h + sys_px_r
			):
				continue

			var sys_data := _get_system_data_for_sector(sec)
			var bodies: Array = sys_data.get("bodies", [])
			var body_world_pos: Array[Vector2] = _compute_holo_system_positions(star_world, bodies)

			for b_idx in range(1, bodies.size()):
				var body: Dictionary = bodies[b_idx]
				var b_type: String = str(body["type"])
				var b_class: String = str(body["class"])
				var b_buf := _world_to_buf(body_world_pos[b_idx])

				if b_buf.x < -18.0 or b_buf.x > w + 18.0 or b_buf.y < 12.0 or b_buf.y > h + 18.0:
					continue

				var diam := 13.0
				if b_class == "moon":
					diam = 8.0
				elif b_type == "gas_giant":
					diam = 17.0
				elif b_class == "star":
					diam = 18.0
				elif b_type == "mercury_like":
					diam = 11.0

				var float_lift := -8.0 if b_class != "moon" else -5.0
				active_entries.append({
					"pos": b_buf.floor() + Vector2(0.0, float_lift),
					"sort_y": b_buf.y,
					"type": b_type,
					"diameter": diam,
					"alpha": 0.96,
					"seed_phase": float(int(body["seed"]) % 997) * 0.051,
				})

	# Depth-sort front-to-back by isometric Y
	active_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["sort_y"]) < float(b["sort_y"]))

	for idx in range(active_entries.size()):
		var e: Dictionary = active_entries[idx]
		var slot := _acquire_holo_slot(idx)
		var sp := slot["sprite"] as Sprite2D
		var mat := slot["mat"] as ShaderMaterial

		var b_type: String = str(e["type"])
		var pal: Dictionary = HOLO_PALETTES.get(b_type, HOLO_PALETTES["mercury_like"])
		var has_ring: bool = bool(pal["has_ring"])
		var is_bh: bool = bool(pal["is_bh"])

		var core_diam: float = float(e["diameter"])
		# Give ringed bodies extra sprite canvas room so their rings never clip the sprite quad
		var quad_px: float = roundf(core_diam * (1.75 if has_ring else 1.0))
		quad_px = maxf(quad_px, 8.0)

		sp.position = (e["pos"] - Vector2(quad_px * 0.5, quad_px * 0.5)).floor()
		sp.scale = Vector2(quad_px, quad_px)
		sp.z_index = idx
		sp.visible = true

		mat.set_shader_parameter(&"pixels", quad_px)
		mat.set_shader_parameter(&"line_color", pal["line"])
		mat.set_shader_parameter(&"glow_color", pal["glow"])
		mat.set_shader_parameter(&"core_color", pal["core"])
		mat.set_shader_parameter(&"ring_color", pal["ring"])
		mat.set_shader_parameter(&"time_val", _time + float(e["seed_phase"]))
		mat.set_shader_parameter(&"spin_speed", float(pal["spin"]))
		mat.set_shader_parameter(&"lat_lines", float(pal["lat"]))
		mat.set_shader_parameter(&"lon_lines", float(pal["lon"]))
		mat.set_shader_parameter(&"sphere_radius", 0.24 if has_ring else 0.43)
		mat.set_shader_parameter(&"line_width", 0.14 if quad_px <= 14.0 else 0.105)
		mat.set_shader_parameter(&"has_ring", has_ring)
		mat.set_shader_parameter(&"is_black_hole", is_bh)
		mat.set_shader_parameter(&"ring_inner", 0.30 if not is_bh else 0.27)
		mat.set_shader_parameter(&"ring_outer", 0.47)
		mat.set_shader_parameter(&"ring_tilt_z", 0.18 if not is_bh else 0.24)
		mat.set_shader_parameter(&"alpha_mult", float(e["alpha"]))

	for idx in range(active_entries.size(), _holo_pool.size()):
		(_holo_pool[idx]["sprite"] as Sprite2D).visible = false


# Computes holographic planet positions circling their system center on concentric rings
func _compute_holo_system_positions(star_world: Vector2, bodies: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	out.resize(bodies.size())
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		var parent: int = int(b["parent"])
		if parent < 0:
			out[i] = star_world
			continue

		var base_r: float = float(b["orbit_radius"]) * holo_orbit_scale
		var base_ang: float = float(b["orbit_phase"])
		var speed_factor: float
		if str(b["class"]) == "moon":
			speed_factor = 2.6
			base_r = maxf(base_r * 1.45, 2100.0)
		else:
			var norm_r := clampf(base_r / maxf(UniverseGenerator.SYSTEM_RADIUS, 1.0), 0.12, 1.0)
			speed_factor = 0.55 / sqrt(norm_r)

		var ang := base_ang + _time * holo_planet_orbit_speed * speed_factor
		out[i] = out[parent] + Vector2(cos(ang), sin(ang)) * base_r
	return out


# --------------------------------------------------
# BASE LAYER DRAW (MINIMAP OR ISOMETRIC GALAXY FLOOR)
# --------------------------------------------------

func _on_base_draw() -> void:
	if _galaxy_open:
		_draw_isometric_galaxy_base()
	else:
		_draw_pixel_minimap()


# --------------------------------------------------
# 1. MINIMAP (200x200 / 400x300, UNIFORM 2X & 4X SCALE)
# --------------------------------------------------

func _draw_pixel_minimap() -> void:
	var w := _buf_size.x
	var h := _buf_size.y
	var footer_h := 11
	var footer_y := h - footer_h
	var radar_rect := Rect2(1.0, 1.0, float(w - 2), float(footer_y - 1))
	var clip_rect := Rect2(2.0, 2.0, float(w - 5), float(footer_y - 4))
	var center := Vector2(
		floorf(radar_rect.position.x + radar_rect.size.x * 0.5),
		floorf(radar_rect.position.y + radar_rect.size.y * 0.5)
	)

	_base_canvas.draw_rect(Rect2(0, 0, w, h), COL_BG, true)

	var grid_step := 20
	for gx in range(grid_step, w - 1, grid_step):
		for gy in range(grid_step, footer_y - 1, grid_step):
			_base_canvas.draw_rect(Rect2(gx, gy, 1, 1), COL_DOT_GRID, true)

	var ring_r := floorf(minf(radar_rect.size.x, radar_rect.size.y) * 0.44)
	_draw_pixel_dotted_circle(_base_canvas, center, ring_r, 48, COL_RING_DOT)
	_draw_pixel_dotted_circle(_base_canvas, center, floorf(ring_r * 0.5), 28, COL_RING_DOT)

	if ship_ref != null and world_ref != null:
		var radar_range: float = range_4x if _mag_is_4x else range_2x
		var px_per_unit: float = minf(radar_rect.size.x, radar_rect.size.y) / maxf(radar_range, 1.0)
		var ship_pos := ship_ref.global_position
		var show_moons: bool = not _mag_is_4x

		var radar_data: Dictionary
		if world_ref.has_method(&"get_radar_data"):
			radar_data = world_ref.get_radar_data(ship_pos, radar_range, true, show_moons)
		else:
			radar_data = {
				"contacts": world_ref.get_radar_contacts(ship_pos, radar_range, true, show_moons),
				"constellation_lines": [],
			}

		var lines: Array = radar_data.get("constellation_lines", [])
		for seg in lines:
			var p0: Vector2 = (center + (seg["a"] - ship_pos) * px_per_unit).floor()
			var p1: Vector2 = (center + (seg["b"] - ship_pos) * px_per_unit).floor()
			_draw_pixel_dashed_line_clipped(_base_canvas, p0, p1, clip_rect, COL_CONSTELLATION, 3, 2)

		var blip_bounds := Rect2(4.0, 4.0, float(w - 8), float(footer_y - 8))
		var contacts: Array = radar_data.get("contacts", [])
		for c in contacts:
			var bp: Vector2 = (center + (c["pos"] - ship_pos) * px_per_unit).floor()
			if not blip_bounds.has_point(bp):
				continue
			var col: Color = c["color"]
			var kind: String = str(c.get("kind", "planet"))
			match kind:
				"star":
					_draw_pixel_plus(_base_canvas, bp, 2, col)
					_base_canvas.draw_rect(Rect2(bp.x, bp.y, 1, 1), Color.WHITE, true)
				"gate":
					_draw_pixel_diamond(_base_canvas, bp, 2, col)
				"planet":
					_base_canvas.draw_rect(Rect2(bp.x - 1, bp.y - 1, 3, 3), col, true)
				"moon":
					_base_canvas.draw_rect(Rect2(bp.x, bp.y, 1, 1), col, true)
				"asteroid_cluster":
					_base_canvas.draw_rect(Rect2(bp.x, bp.y - 2, 1, 1), col, true)
					_base_canvas.draw_rect(Rect2(bp.x - 2, bp.y + 1, 1, 1), col, true)
					_base_canvas.draw_rect(Rect2(bp.x + 2, bp.y + 1, 1, 1), col, true)
				_:
					_base_canvas.draw_rect(Rect2(bp.x - 1, bp.y - 1, 2, 2), col, true)

		# Also draw any handcrafted (non-streamed) clusters placed manually in setpiece scenes
		for cluster in get_tree().get_nodes_in_group("manual_minimap_clusters"):
			if not (cluster is Node2D):
				continue
			var cp: Vector2 = (center + (cluster.global_position - ship_pos) * px_per_unit).floor()
			if not blip_bounds.has_point(cp):
				continue
			_base_canvas.draw_rect(Rect2(cp.x, cp.y - 2, 1, 1), COL_TEXT_AMBER, true)
			_base_canvas.draw_rect(Rect2(cp.x - 2, cp.y + 1, 1, 1), COL_TEXT_AMBER, true)
			_base_canvas.draw_rect(Rect2(cp.x + 2, cp.y + 1, 1, 1), COL_TEXT_AMBER, true)

		var fwd := Vector2.UP.rotated(ship_ref.rotation)
		var side := Vector2.RIGHT.rotated(ship_ref.rotation)
		var tip := (center + fwd * 4.0).round()
		var left_pt := (center - fwd * 2.5 - side * 2.5).round()
		var right_pt := (center - fwd * 2.5 + side * 2.5).round()
		_draw_bresenham_line(_base_canvas, tip, left_pt, COL_TEXT_MAIN)
		_draw_bresenham_line(_base_canvas, tip, right_pt, COL_TEXT_MAIN)
		_draw_bresenham_line(_base_canvas, left_pt, right_pt, COL_FRAME_MINT)
		_base_canvas.draw_rect(Rect2(center.x, center.y, 1, 1), Color.WHITE, true)

	_base_canvas.draw_rect(Rect2(1, footer_y, w - 2, footer_h - 1), COL_BG_PANEL, true)
	_base_canvas.draw_rect(Rect2(1, footer_y, w - 2, 1), COL_FRAME_DIM_MINIMAP, true)
	_draw_pixel_rect_outline(_base_canvas, Rect2(0, 0, w, h), COL_FRAME_DIM_MINIMAP)
	_draw_pixel_corner_brackets(_base_canvas, Rect2(0, 0, w, h), 6, COL_FRAME_MINT)

	var text_y := float(footer_y + 3)
	var mag_label := ("4X" if _mag_is_4x else "2X") + " [V]"
	_draw_pixel_text(_base_canvas, Vector2(5, text_y), mag_label, COL_TEXT_CYAN)

	if _minimap_large:
		var res_label := "400X300"
		var res_w := _measure_pixel_text(res_label)
		_draw_pixel_text(_base_canvas, Vector2(floorf((float(w) - res_w) * 0.5), text_y), res_label, COL_TEXT_DIM)

	var right_label := "[TAB] [M]"
	var right_w := _measure_pixel_text(right_label)
	_draw_pixel_text(_base_canvas, Vector2(float(w) - right_w - 5.0, text_y), right_label, COL_FRAME_MINT)


# --------------------------------------------------
# 2. ISOMETRIC HOLOGRAPHIC GALAXY MAP - FLOOR LAYER
# --------------------------------------------------

func _draw_isometric_galaxy_base() -> void:
	var w := _buf_size.x
	var h := _buf_size.y
	var header_h := 13
	var map_clip := Rect2(2.0, float(header_h + 2), float(w - 5), float(h - header_h - 4))

	_base_canvas.draw_rect(Rect2(0, 0, w, h), COL_BG, true)

	# 1. Isometric wireframe floor grid (2:1 diamond lattice anchored in world space)
	_draw_isometric_floor_grid(map_clip)

	var active_seed := _get_active_seed()

	# 2. Isometric sector polygons (Discovered, Neighbor Sensor-Edge, and Fog of War)
	for i in range(_sectors.size()):
		var sec: Dictionary = _sectors[i]
		var vis: int = _sector_vis[i]
		var world_poly: PackedVector2Array = sec.get("sector_polygon", sec["curved_polygon"])
		var buf_poly := _project_polygon_iso(world_poly)
		if buf_poly.size() < 3 or not _polygon_intersects_rect(buf_poly, map_clip):
			continue

		var is_core: bool = bool(sec["is_core"])
		var is_active: bool = (int(sec["system_seed"]) == active_seed)
		var is_hovered: bool = (i == _hover_sector_idx)

		if vis == VIS_FOG:
			_base_canvas.draw_colored_polygon(buf_poly, COL_FOG_FILL)
			_draw_pixel_polygon_outline_clipped(_base_canvas, buf_poly, map_clip, COL_FOG_LINE)
			# Tactical diagonal scan-hatch marks inside fog-of-war cells
			var c_buf := _world_to_buf(sec["centroid"]).floor()
			if map_clip.grow(-8.0).has_point(c_buf):
				_draw_bresenham_line(_base_canvas, c_buf + Vector2(-4, -2), c_buf + Vector2(4, 2), COL_FOG_HATCH)
				_draw_bresenham_line(_base_canvas, c_buf + Vector2(-4, 2), c_buf + Vector2(4, -2), COL_FOG_HATCH)
			continue

		var fill_col := COL_NEIGHBOR_FILL
		var line_col := COL_NEIGHBOR_LINE

		if vis == VIS_DISCOVERED:
			if is_core:
				fill_col = COL_CORE_FILL
				line_col = COL_CORE_LINE
			elif is_active:
				fill_col = COL_ACTIVE_FILL
				line_col = COL_ACTIVE_LINE
			else:
				fill_col = COL_DISC_FILL
				line_col = COL_DISC_LINE

		if is_hovered:
			fill_col = fill_col.lerp(Color("#2a1e16"), 0.55)

		_base_canvas.draw_colored_polygon(buf_poly, fill_col)
		if not is_hovered:
			_draw_pixel_polygon_outline_clipped(_base_canvas, buf_poly, map_clip, line_col)

	# 3. Hyperlanes (ONLY drawn when at least one endpoint is DISCOVERED and neither is FOG)
	for edge in _hyperlanes:
		var e: Vector2i = edge
		var va: int = _sector_vis[e.x]
		var vb: int = _sector_vis[e.y]
		if va == VIS_FOG or vb == VIS_FOG:
			continue
		if va != VIS_DISCOVERED and vb != VIS_DISCOVERED:
			continue

		var pa := _world_to_buf(_sectors[e.x]["world_pos"]).floor()
		var pb := _world_to_buf(_sectors[e.y]["world_pos"]).floor()
		if va == VIS_DISCOVERED and vb == VIS_DISCOVERED:
			_draw_pixel_dashed_line_clipped(_base_canvas, pa, pb, map_clip, COL_LANE_DISC, 3, 2)
		else:
			_draw_pixel_dashed_line_clipped(_base_canvas, pa, pb, map_clip, COL_LANE_NEIGHBOR, 1, 3)

	# 4. Concentric Isometric System Rings & Planet Orbital Tracks
	for i in range(_sectors.size()):
		var vis: int = _sector_vis[i]
		if vis == VIS_FOG:
			continue

		var sec: Dictionary = _sectors[i]
		var star_world: Vector2 = sec["world_pos"]
		var star_buf := _world_to_buf(star_world)
		var max_r_px := UniverseGenerator.SYSTEM_RADIUS * _iso_scale() + 18.0
		if (
			star_buf.x < -max_r_px or star_buf.x > float(w) + max_r_px
			or star_buf.y < 14.0 - max_r_px or star_buf.y > float(h) + max_r_px
		):
			continue

		if vis == VIS_NEIGHBOR:
			# Single dim sensor ping ring around neighboring uncharted system
			_draw_iso_world_circle(_base_canvas, star_world, 8500.0, 28, map_clip, Color("#5e3624"), true)
			continue

		# Discovered system: iconic glowing concentric orange/amber rings around system core
		if not _galaxy_zoom_close:
			_draw_iso_world_circle(_base_canvas, star_world, 10500.0, 32, map_clip, COL_ORBIT_RING, false)
			_draw_iso_world_circle(_base_canvas, star_world, 19500.0, 40, map_clip, COL_ORBIT_RING_OUTER, true)
		else:
			var sys_data := _get_system_data_for_sector(sec)
			var bodies: Array = sys_data.get("bodies", [])
			var body_world_pos: Array[Vector2] = _compute_holo_system_positions(star_world, bodies)

			# Outer system boundary ring
			_draw_iso_world_circle(
				_base_canvas, star_world, UniverseGenerator.SYSTEM_RADIUS * holo_orbit_scale,
				56, map_clip, COL_ORBIT_RING_OUTER, true
			)

			# Individual planet concentric orbital tracks + vertical holographic drop stalks
			for b_idx in range(1, bodies.size()):
				var body: Dictionary = bodies[b_idx]
				var b_class: String = str(body["class"])
				var orbit_r: float = float(body["orbit_radius"]) * holo_orbit_scale

				if b_class != "moon":
					_draw_iso_world_circle(_base_canvas, star_world, orbit_r, 48, map_clip, COL_ORBIT_RING, false)
				else:
					var p_idx: int = int(body["parent"])
					if p_idx >= 0 and p_idx < body_world_pos.size():
						var moon_r := maxf(orbit_r * 1.45, 2100.0)
						_draw_iso_world_circle(_base_canvas, body_world_pos[p_idx], moon_r, 20, map_clip, Color("#3a4e5c"), true)

				# Tiny glowing vertical stalk anchoring floating planet down onto its ring
				var b_buf := _world_to_buf(body_world_pos[b_idx]).floor()
				if map_clip.has_point(b_buf):
					var stalk_h := 8 if b_class != "moon" else 5 
					_base_canvas.draw_rect(Rect2(b_buf.x, b_buf.y - stalk_h, 1, stalk_h + 1), Color(COL_TEXT_AMBER, 0.55), true)

	# 5. Hovered Sector Glowing Animated Isometric Outline
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size():
		var h_sec: Dictionary = _sectors[_hover_sector_idx]
		var h_poly := _project_polygon_iso(h_sec.get("sector_polygon", h_sec["curved_polygon"]))
		var pulse := 0.5 + 0.5 * sin(_time * 4.5)
		var h_col := COL_HOVER_A.lerp(COL_HOVER_B, pulse)
		_draw_pixel_polygon_outline_clipped(_base_canvas, h_poly, map_clip, h_col)


func _draw_isometric_floor_grid(clip_rect: Rect2) -> void:
	var step: float = 22000.0 if _galaxy_zoom_close else 44000.0
	var c0 := _buf_to_world(clip_rect.position)
	var c1 := _buf_to_world(Vector2(clip_rect.end.x, clip_rect.position.y))
	var c2 := _buf_to_world(clip_rect.end)
	var c3 := _buf_to_world(Vector2(clip_rect.position.x, clip_rect.end.y))

	var min_x := floorf(minf(minf(c0.x, c1.x), minf(c2.x, c3.x)) / step) * step - step
	var max_x := ceilf(maxf(maxf(c0.x, c1.x), maxf(c2.x, c3.x)) / step) * step + step
	var min_y := floorf(minf(minf(c0.y, c1.y), minf(c2.y, c3.y)) / step) * step - step
	var max_y := ceilf(maxf(maxf(c0.y, c1.y), maxf(c2.y, c3.y)) / step) * step + step

	var gx := min_x
	var count_x := 0
	while gx <= max_x and count_x < 40:
		var a := _world_to_buf(Vector2(gx, min_y))
		var b := _world_to_buf(Vector2(gx, max_y))
		_draw_pixel_line_clipped(_base_canvas, a, b, clip_rect, COL_ISO_GRID)
		gx += step
		count_x += 1

	var gy := min_y
	var count_y := 0
	while gy <= max_y and count_y < 40:
		var a := _world_to_buf(Vector2(min_x, gy))
		var b := _world_to_buf(Vector2(max_x, gy))
		_draw_pixel_line_clipped(_base_canvas, a, b, clip_rect, COL_ISO_GRID)
		gy += step
		count_y += 1


# --------------------------------------------------
# 3. ISOMETRIC GALAXY MAP - TOP HUD, PINS & TELEMETRY
# --------------------------------------------------

func _on_hud_draw() -> void:
	if not _galaxy_open:
		return

	var w := _buf_size.x
	var h := _buf_size.y
	var header_h := 13
	var map_clip := Rect2(2.0, float(header_h + 2), float(w - 5), float(h - header_h - 4))
	var active_seed := _get_active_seed()

	# 1. Vertical Holographic Pin Flags (matches floating segmented flags in reference)
	for i in range(_sectors.size()):
		var vis: int = _sector_vis[i]
		if vis == VIS_FOG:
			continue
		var sec: Dictionary = _sectors[i]
		var is_active: bool = (int(sec["system_seed"]) == active_seed)
		var is_hovered: bool = (i == _hover_sector_idx)
		var is_special: bool = bool(sec["is_core"]) or str(sec["star_type"]) == "jump_gate"

		if not (is_active or is_hovered or (is_special and vis == VIS_DISCOVERED)):
			continue

		var sp := _world_to_buf(sec["world_pos"]).floor()
		if not map_clip.grow(-6.0).has_point(sp):
			continue

		var pin_col := COL_ACTIVE_LINE if is_active else (COL_TEXT_AMBER if is_hovered else COL_TEXT_ORANGE)
		var stem_h := 20 if _galaxy_zoom_close else 15
		_draw_holo_flag_pin(_hud_canvas, sp, stem_h, str(sec["name"]), pin_col, vis == VIS_DISCOVERED, map_clip)

	# 2. Marching-Pixel Route to Hovered Uncharted Neighbor + Target Reticle
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size() and ship_ref != null:
		var target_sec: Dictionary = _sectors[_hover_sector_idx]
		var vis: int = _sector_vis[_hover_sector_idx]
		var tp := _world_to_buf(target_sec["world_pos"]).floor()
		var sp := _world_to_buf(ship_ref.global_position).floor()

		if map_clip.has_point(tp):
			var reticle_r := (12 if _galaxy_zoom_close else 8) + int(roundf(sin(_time * 5.0)))
			var reticle_col := COL_ACTIVE_LINE if vis == VIS_DISCOVERED else COL_TEXT_AMBER
			_draw_pixel_corner_brackets(
				_hud_canvas,
				Rect2(tp.x - reticle_r, tp.y - reticle_r, reticle_r * 2 + 1, reticle_r * 2 + 1),
				3,
				reticle_col
			)

		if vis == VIS_NEIGHBOR:
			_draw_marching_pixel_route(_hud_canvas, sp, tp, map_clip)

	# 3. Player Ship Marker
	if ship_ref != null:
		var p := _world_to_buf(ship_ref.global_position).floor()
		if map_clip.has_point(p):
			_draw_pixel_diamond(_hud_canvas, p, 3, COL_ACTIVE_LINE)
			_hud_canvas.draw_rect(Rect2(p.x, p.y, 1, 1), Color.WHITE, true)
			if int(floorf(_time * 3.0)) % 2 == 0:
				_draw_pixel_diamond(_hud_canvas, p, 6, Color(COL_ACTIVE_LINE, 0.55))

	# 4. Double-Rail Futuristic Frame & Top Header Bar
	_hud_canvas.draw_rect(Rect2(1, 1, w - 2, header_h - 1), COL_BG_PANEL, true)
	_hud_canvas.draw_rect(Rect2(1, header_h, w - 2, 1), COL_FRAME_DIM, true)
	_draw_pixel_rect_outline(_hud_canvas, Rect2(0, 0, w, h), COL_FRAME_DIM)
	_draw_pixel_corner_brackets(_hud_canvas, Rect2(0, 0, w, h), 10, COL_FRAME)
	# Inner secondary circuit corner ticks
	_draw_pixel_corner_brackets(_hud_canvas, Rect2(2, 2, w - 4, h - 4), 4, Color(COL_TEXT_AMBER, 0.7))

	var mode_tag := "CLOSE // SYSTEM" if _galaxy_zoom_close else "WIDE // SECTOR"
	var left_hud := "ISO-MAP // " + mode_tag
	_draw_pixel_text(_hud_canvas, Vector2(6, 4), left_hud, COL_TEXT_MAIN)

	var disc_count := 0
	var adj_count := 0
	for v in _sector_vis:
		if v == VIS_DISCOVERED:
			disc_count += 1
		elif v == VIS_NEIGHBOR:
			adj_count += 1

	var right_hud := "OK:%d ADJ:%d [V/WHEEL] ZOOM [R] CENTER [M]" % [disc_count, adj_count]
	var left_end := 6.0 + _measure_pixel_text(left_hud) + 8.0
	if float(w) - _measure_pixel_text(right_hud) - 6.0 < left_end:
		right_hud = "OK:%d [V] ZOOM [M]" % disc_count
	_draw_pixel_text(_hud_canvas, Vector2(float(w) - _measure_pixel_text(right_hud) - 6.0, 4), right_hud, COL_TEXT_DIM)

	# 5. Hover Telemetry Card (bottom-left)
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size():
		_draw_pixel_hover_card(_hud_canvas, _sectors[_hover_sector_idx], _sector_vis[_hover_sector_idx], float(h))


func _draw_holo_flag_pin(
	canvas: CanvasItem,
	base_pt: Vector2,
	stem_h: int,
	label: String,
	col: Color,
	is_discovered: bool,
	clip_rect: Rect2
) -> void:
	var x := floorf(base_pt.x)
	var top_y := maxf(floorf(base_pt.y) - float(stem_h), clip_rect.position.y + 10.0)
	var base_y := floorf(base_pt.y) - 3.0
	if base_y <= top_y:
		return

	# Vertical glowing pole
	canvas.draw_rect(Rect2(x, top_y, 1.0, base_y - top_y), col, true)

	# Translucent rectangular holo-flag with 4 segmented signal pips (just like reference image)
	var short_lbl := label.to_upper()
	if short_lbl.length() > 10:
		short_lbl = short_lbl.substr(0, 10)
	var flag_w := maxf(_measure_pixel_text(short_lbl) + 6.0, 26.0)
	var flag_h := 11.0
	var fx := x
	if fx + flag_w > clip_rect.end.x - 2.0:
		fx = x - flag_w + 1.0
	var fy := top_y - flag_h + 1.0
	var flag_rect := Rect2(fx, fy, flag_w, flag_h)

	canvas.draw_rect(flag_rect, Color(col.r * 0.22, col.g * 0.16, col.b * 0.14, 0.88), true)
	_draw_pixel_rect_outline(canvas, flag_rect, col)
	_draw_pixel_text(canvas, Vector2(fx + 3.0, fy + 2.0), short_lbl, COL_TEXT_MAIN if is_discovered else COL_TEXT_AMBER)

	# Tiny 4-block segmented telemetry bar along bottom of flag
	var bar_y := fy + 8.0
	var lit_bars := 4 if is_discovered else 2
	for b in range(4):
		var bc := col if b < lit_bars else Color(col, 0.25)
		canvas.draw_rect(Rect2(fx + 3.0 + float(b * 4), bar_y, 3.0, 1.0), bc, true)


func _draw_marching_pixel_route(canvas: CanvasItem, from_pt: Vector2, to_pt: Vector2, clip_rect: Rect2) -> void:
	var clipped := _clip_segment_to_rect(from_pt, to_pt, clip_rect)
	if clipped.is_empty():
		return
	var c0: Vector2 = clipped[0]
	var c1: Vector2 = clipped[1]

	var total_dist := from_pt.distance_to(to_pt)
	if total_dist < 6.0:
		return
	var dir := (to_pt - from_pt) / total_dist
	var start_d := from_pt.distance_to(c0)
	var end_d := minf(from_pt.distance_to(c1), total_dist - 4.0)

	var spacing := 5.0
	var offset := fposmod(_time * 14.0, spacing)
	var first_k := ceilf((start_d - offset) / spacing)
	var d := offset + first_k * spacing

	while d < end_d:
		var frac := clampf(d / total_dist, 0.0, 1.0)
		var pt := (from_pt + dir * d).floor()
		var col := COL_ROUTE_START.lerp(COL_ROUTE_END, frac)
		canvas.draw_rect(Rect2(pt.x, pt.y, 1, 1), col, true)
		d += spacing

	if ship_ref != null:
		var world_dist_k := ship_ref.global_position.distance_to(_buf_to_world(to_pt)) / 1000.0
		var tag := "%.1f KU" % world_dist_k
		var tw := _measure_pixel_text(tag) + 4.0
		var mid := ((c0 + c1) * 0.5 + Vector2(4.0, -6.0)).floor()
		mid.x = clampf(mid.x, clip_rect.position.x + 3.0, clip_rect.end.x - tw - 2.0)
		mid.y = clampf(mid.y, clip_rect.position.y + 3.0, clip_rect.end.y - 10.0)
		var box := Rect2(mid.x - 2.0, mid.y - 2.0, tw, 9.0)
		canvas.draw_rect(box, COL_BG_PANEL, true)
		_draw_pixel_rect_outline(canvas, box, Color(COL_ROUTE_END, 0.8))
		_draw_pixel_text(canvas, mid, tag, COL_TEXT_AMBER)


func _draw_pixel_hover_card(canvas: CanvasItem, sec: Dictionary, vis: int, buf_h: float) -> void:
	var card_w := 132.0
	var card_h := 36.0
	var card := Rect2(6.0, buf_h - card_h - 6.0, card_w, card_h)
	var is_disc := (vis == VIS_DISCOVERED)
	var accent := COL_ACTIVE_LINE if is_disc else COL_TEXT_AMBER

	canvas.draw_rect(card, COL_BG_PANEL, true)
	_draw_pixel_rect_outline(canvas, card, accent)
	canvas.draw_rect(Rect2(card.position.x + 1.0, card.position.y + 11.0, card.size.x - 2.0, 1.0), COL_FRAME_DIM, true)

	var sec_name: String = str(sec["name"]).to_upper()
	if sec_name.length() > 20:
		sec_name = sec_name.substr(0, 20)
	var status := "CHARTED" if is_disc else "ADJACENT"

	var line2: String
	if is_disc:
		var sys_data := _get_system_data_for_sector(sec)
		var bodies: Array = sys_data.get("bodies", [])
		var planet_n := 0
		for b in bodies:
			if str(b["class"]) == "planet":
				planet_n += 1
		var star_lbl: String = str(sec["star_type"]).replace("_", " ").to_upper()
		if star_lbl.length() > 16:
			star_lbl = star_lbl.substr(0, 16)
		line2 = "%s // %dP" % [star_lbl, planet_n]
	else:
		line2 = "UNSCANNED // SENSOR EDGE"

	var dist_str := "---"
	if ship_ref != null:
		dist_str = "%.1f KU" % (ship_ref.global_position.distance_to(sec["world_pos"]) / 1000.0)

	_draw_pixel_text(canvas, card.position + Vector2(4, 4), sec_name, COL_TEXT_MAIN)
	_draw_pixel_text(
		canvas,
		Vector2(card.end.x - _measure_pixel_text(status) - 4.0, card.position.y + 4.0),
		status,
		accent
	)
	_draw_pixel_text(canvas, card.position + Vector2(4, 15), line2, COL_TEXT_CYAN if is_disc else COL_TEXT_ORANGE)
	_draw_pixel_text(canvas, card.position + Vector2(4, 25), "DIST " + dist_str, COL_TEXT_DIM)


# --------------------------------------------------
# CRISP PIXEL-ART & ISOMETRIC PRIMITIVES
# --------------------------------------------------

func _project_polygon_iso(world_poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(world_poly.size())
	for i in range(world_poly.size()):
		out[i] = _world_to_buf(world_poly[i]).floor()
	return out


func _polygon_intersects_rect(poly: PackedVector2Array, r: Rect2) -> bool:
	if poly.is_empty():
		return false
	var min_v := poly[0]
	var max_v := poly[0]
	for p in poly:
		min_v = min_v.min(p)
		max_v = max_v.max(p)
	return Rect2(min_v, max_v - min_v).intersects(r)


func _draw_iso_world_circle(
	canvas: CanvasItem,
	center_world: Vector2,
	radius_world: float,
	segments: int,
	clip_rect: Rect2,
	col: Color,
	dotted: bool
) -> void:
	if radius_world <= 10.0:
		return
	var prev := _world_to_buf(center_world + Vector2(radius_world, 0.0)).floor()
	for s in range(1, segments + 1):
		var a := TAU * float(s) / float(segments)
		var curr := _world_to_buf(center_world + Vector2(cos(a), sin(a)) * radius_world).floor()
		if dotted:
			if (s % 2) == 1:
				_draw_pixel_line_clipped(canvas, prev, curr, clip_rect, col)
		else:
			_draw_pixel_line_clipped(canvas, prev, curr, clip_rect, col)
		prev = curr


func _clip_segment_to_rect(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var x0 := a.x
	var y0 := a.y
	var dx := b.x - a.x
	var dy := b.y - a.y
	var t0 := 0.0
	var t1 := 1.0

	var p := [-dx, dx, -dy, dy]
	var q := [x0 - r.position.x, r.end.x - x0, y0 - r.position.y, r.end.y - y0]

	for i in range(4):
		var pi: float = p[i]
		var qi: float = q[i]
		if is_zero_approx(pi):
			if qi < 0.0:
				return []
		else:
			var t := qi / pi
			if pi < 0.0:
				if t > t1:
					return []
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return []
				if t < t1:
					t1 = t

	return [Vector2(x0 + t0 * dx, y0 + t0 * dy), Vector2(x0 + t1 * dx, y0 + t1 * dy)]


func _draw_pixel_line_clipped(canvas: CanvasItem, a: Vector2, b: Vector2, clip_rect: Rect2, col: Color) -> void:
	var clipped := _clip_segment_to_rect(a, b, clip_rect)
	if clipped.is_empty():
		return
	var c0: Vector2 = clipped[0]
	var c1: Vector2 = clipped[1]
	canvas.draw_line(c0.floor() + Vector2(0.5, 0.5), c1.floor() + Vector2(0.5, 0.5), col, 1.0, false)


func _draw_pixel_polygon_outline_clipped(
	canvas: CanvasItem,
	poly: PackedVector2Array,
	clip_rect: Rect2,
	col: Color
) -> void:
	var n := poly.size()
	if n < 2:
		return
	for i in range(n):
		_draw_pixel_line_clipped(canvas, poly[i], poly[(i + 1) % n], clip_rect, col)


func _draw_bresenham_line(canvas: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	var x0 := int(floorf(a.x))
	var y0 := int(floorf(a.y))
	var x1 := int(floorf(b.x))
	var y1 := int(floorf(b.y))

	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy

	while true:
		canvas.draw_rect(Rect2(x0, y0, 1, 1), col, true)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


func _draw_pixel_dashed_line_clipped(
	canvas: CanvasItem,
	a: Vector2,
	b: Vector2,
	clip_rect: Rect2,
	col: Color,
	dash_px: int,
	gap_px: int
) -> void:
	var clipped := _clip_segment_to_rect(a, b, clip_rect)
	if clipped.is_empty():
		return
	var c0: Vector2 = clipped[0]
	var c1: Vector2 = clipped[1]

	var x0 := int(floorf(c0.x))
	var y0 := int(floorf(c0.y))
	var x1 := int(floorf(c1.x))
	var y1 := int(floorf(c1.y))

	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy

	var period := maxi(dash_px + gap_px, 1)
	var step := int(roundf(a.distance_to(c0)))

	while true:
		if (step % period) < dash_px:
			canvas.draw_rect(Rect2(x0, y0, 1, 1), col, true)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
		step += 1


func _draw_pixel_rect_outline(canvas: CanvasItem, r: Rect2, col: Color) -> void:
	var x := floorf(r.position.x)
	var y := floorf(r.position.y)
	var w := floorf(r.size.x)
	var h := floorf(r.size.y)
	if w < 1.0 or h < 1.0:
		return
	canvas.draw_rect(Rect2(x, y, w, 1.0), col, true)
	canvas.draw_rect(Rect2(x, y + h - 1.0, w, 1.0), col, true)
	canvas.draw_rect(Rect2(x, y, 1.0, h), col, true)
	canvas.draw_rect(Rect2(x + w - 1.0, y, 1.0, h), col, true)


func _draw_pixel_corner_brackets(canvas: CanvasItem, r: Rect2, arm: int, col: Color) -> void:
	var x := floorf(r.position.x)
	var y := floorf(r.position.y)
	var w := floorf(r.size.x)
	var h := floorf(r.size.y)
	var a := minf(float(arm), minf(w, h))
	if a < 1.0:
		return
	canvas.draw_rect(Rect2(x, y, a, 1.0), col, true)
	canvas.draw_rect(Rect2(x, y, 1.0, a), col, true)
	canvas.draw_rect(Rect2(x + w - a, y, a, 1.0), col, true)
	canvas.draw_rect(Rect2(x + w - 1.0, y, 1.0, a), col, true)
	canvas.draw_rect(Rect2(x, y + h - 1.0, a, 1.0), col, true)
	canvas.draw_rect(Rect2(x, y + h - a, 1.0, a), col, true)
	canvas.draw_rect(Rect2(x + w - a, y + h - 1.0, a, 1.0), col, true)
	canvas.draw_rect(Rect2(x + w - 1.0, y + h - a, 1.0, a), col, true)


func _draw_pixel_dotted_circle(canvas: CanvasItem, center: Vector2, radius: float, dots: int, col: Color) -> void:
	if radius < 2.0:
		return
	for i in range(dots):
		var a := TAU * float(i) / float(dots)
		var pt := (center + Vector2(cos(a), sin(a)) * radius).floor()
		canvas.draw_rect(Rect2(pt.x, pt.y, 1, 1), col, true)


func _draw_pixel_plus(canvas: CanvasItem, center: Vector2, arm: int, col: Color) -> void:
	var cx := floorf(center.x)
	var cy := floorf(center.y)
	canvas.draw_rect(Rect2(cx - arm, cy, arm * 2 + 1, 1), col, true)
	canvas.draw_rect(Rect2(cx, cy - arm, 1, arm * 2 + 1), col, true)


func _draw_pixel_diamond(canvas: CanvasItem, center: Vector2, r: int, col: Color) -> void:
	var cx := floorf(center.x)
	var cy := floorf(center.y)
	for d in range(r + 1):
		var inv := r - d
		canvas.draw_rect(Rect2(cx + d, cy - inv, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx - d, cy - inv, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx + d, cy + inv, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx - d, cy + inv, 1, 1), col, true)


func _measure_pixel_text(text: String) -> float:
	if text.is_empty():
		return 0.0
	return float(text.length() * 4 - 1)


func _draw_pixel_text(canvas: CanvasItem, pos: Vector2, text: String, col: Color) -> void:
	var upper := text.to_upper()
	var x := floorf(pos.x)
	var y := floorf(pos.y)
	for idx in range(upper.length()):
		var ch := upper.substr(idx, 1)
		var rows: Array = GLYPHS_3X5.get(ch, GLYPHS_3X5[" "])
		for ry in range(5):
			var mask: int = int(rows[ry])
			if mask == 0:
				continue
			if (mask & 4) != 0:
				canvas.draw_rect(Rect2(x, y + ry, 1, 1), col, true)
			if (mask & 2) != 0:
				canvas.draw_rect(Rect2(x + 1, y + ry, 1, 1), col, true)
			if (mask & 1) != 0:
				canvas.draw_rect(Rect2(x + 2, y + ry, 1, 1), col, true)
		x += 4.0
