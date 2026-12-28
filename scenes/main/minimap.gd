extends TextureRect

signal planet_selected(body_data: Dictionary, sector_record: Dictionary)
signal galaxy_open_changed(is_open: bool)

@export_group("Minimap")
@export var compact_size: Vector2i = Vector2i(300, 300)
@export var expanded_minimap_size: Vector2i = Vector2i(480, 360)
@export var range_2x: float = 12000.0  # Local constellation neighborhood + moon branches
@export var range_4x: float = 34000.0  # Covers roughly one full star system
@export var start_at_4x: bool = true

@export_group("Isometric Galaxy Map")
@export_range(1, 4, 1) var galaxy_pixel_scale: int = 1
@export var galaxy_wide_world_span: float = 520000.0   # Level 1 (WIDE): multi-sector galaxy overview
@export var galaxy_mid_world_span: float = 225000.0    # Level 2 (SECTOR): system view + planets (no moons)
@export var galaxy_close_world_span: float = 115000.0  # Level 3 (CLOSE): zoomed-in 3D planets + moons
@export var holo_planet_orbit_speed: float = 0.036     # Calm slow holographic orbital drift
@export var holo_orbit_scale: float = 0.90             # Spreads orbits comfortably inside sector bounds
@export var enforce_slow_orbit_cap: float = 0.06       # Guards against stale SpaceWorld.tscn overrides

@export_group("Holo 3D Mesh & Resolution")
@export_range(0.5, 4.0, 0.1) var holo_resolution_scale: float = 2.0  # Internal shader resolution multiplier (crispness)
@export_range(1, 4, 1) var holo_render_scale: int = 3                # Shader supersampling AA (1=raw pixel, 3=smooth 3D)
@export_range(0.15, 2.0, 0.05) var holo_wide_size_scale: float = 0.40  # Level 1 scale
@export_range(0.25, 2.5, 0.05) var holo_mid_size_scale: float = 0.85   # Level 2 scale
@export_range(0.25, 3.0, 0.05) var holo_close_size_scale: float = 1.25 # Level 3 scale
@export_range(0.3, 2.5, 0.05) var holo_planet_size_scale: float = 1.0  # Planet diameter multiplier
@export_range(0.3, 2.5, 0.05) var holo_star_size_scale: float = 1.0    # Star & black hole diameter multiplier
@export_range(0.3, 3.0, 0.05) var holo_wire_thickness: float = 1.15    # Outer 3D wireframe stroke thickness
@export_range(0.12, 0.72, 0.02) var holo_core_radius_ratio: float = 0.42 # Inner rotating 3D core sphere size
@export_range(0.0, 0.9, 0.02) var holo_back_wire_alpha: float = 0.36   # Back-hemisphere visibility through hollow center
@export_range(0.0, 4.0, 0.05) var holo_core_spin_mult: float = 1.80    # Inner core rotation speed multiplier
@export var holo_diagonal_struts: bool = false                         # Optional geodesic diagonal struts on outer cage

const HOLO_SPHERE_SHADER_PATH := "res://shaders/holo_grid_sphere.gdshader"

# ============================================================================
# UNIFIED LIGHT PURPLE + SOLAR YELLOW + COMPLEMENTARY PLANET-COHERENT PALETTE
# ============================================================================
const COL_BG := Color("#080712")
const COL_BG_PANEL := Color("#100d20")
const COL_ISO_GRID := Color("#231b3c")
const COL_DOT_GRID := Color("#22193b")

const COL_FRAME := Color("#b98eff")
const COL_FRAME_BRIGHT := Color("#dfd0ff")
const COL_FRAME_YELLOW := Color("#f7d154")
const COL_FRAME_DIM := Color("#3d2d63")
const COL_FRAME_DIM_MINIMAP := Color("#46336e")

const COL_CONSTELLATION := Color("#7458b3")
const COL_CONSTELLATION_MOON := Color("#53437d")
const COL_RING_DOT := Color("#2c214a")

const VIS_FOG := 0
const VIS_NEIGHBOR := 1
const VIS_DISCOVERED := 2

const COL_FOG_FILL := Color("#0a0815")
const COL_FOG_LINE := Color("#211a36")
const COL_FOG_HATCH := Color("#1a142d")

const COL_NEIGHBOR_FILL := Color("#161124")
const COL_NEIGHBOR_LINE := Color("#7d6240")

const COL_DISC_FILL := Color("#140f28")
const COL_DISC_LINE := Color("#9d76f2")
const COL_ACTIVE_FILL := Color("#1c1538")
const COL_ACTIVE_LINE := Color("#f7d154")
const COL_CORE_FILL := Color("#221426")
const COL_CORE_LINE := Color("#ffaa4c")

const COL_LANE_DISC := Color("#b98eff")
const COL_LANE_NEIGHBOR := Color("#8a6d38")

const COL_ORBIT_RING := Color("#6e53a8")
const COL_ORBIT_RING_OUTER := Color("#3f2f66")
const COL_ORBIT_HOVER := Color("#f7d154")
const COL_MOON_BRANCH := Color("#8c73c9")

const COL_HOVER_A := Color("#f7d154")
const COL_HOVER_B := Color("#d8b8ff")
const COL_ROUTE_START := Color("#b98eff")
const COL_ROUTE_END := Color("#f7d154")

const COL_TEXT_MAIN := Color("#f2ecff")
const COL_TEXT_DIM := Color("#8d7fb0")
const COL_TEXT_PURPLE := Color("#c6a2ff")
const COL_TEXT_YELLOW := Color("#f7d154")
const COL_TEXT_MINT := Color("#5ce6be")
const COL_TEXT_CYAN := Color("#74d8f7")

# ---- Single-Color Celestial Body Palette (Coherent with Planet Shaders) ----
const PLANET_SINGLE_COLORS := {
	"earth": Color("#48c98e"),
	"earth_like": Color("#48c98e"),
	"purple_earth": Color("#be86f7"),
	"rocky": Color("#d99a62"),
	"mercury_like": Color("#d99a62"),
	"desert": Color("#ebc060"),
	"lava": Color("#ed5c3b"),
	"lava_veins": Color("#f57442"),
	"uranium": Color("#76e85c"),
	"ice": Color("#7cdcf5"),
	"ice_wind": Color("#a4e6ff"),
	"gas_giant": Color("#c686f2"),
	"gas_giant_vortex": Color("#8f6ef5"),
	"moon": Color("#a2a8c2"),
}

const PLANET_DISPLAY_NAMES := {
	"earth": "EARTH",
	"earth_like": "EARTH",
	"purple_earth": "PURPLE EARTH",
	"rocky": "ROCKY",
	"mercury_like": "ROCKY",
	"desert": "DESERT",
	"lava": "LAVA",
	"lava_veins": "LAVA VEINS",
	"uranium": "URANIUM",
	"ice": "ICE",
	"ice_wind": "ICE WIND",
	"gas_giant": "GAS GIANT",
	"gas_giant_vortex": "VORTEX GIANT",
	"moon": "MOON",
}

# ---- Base Holo Diameters (Scaled cleanly by holo_wide_size_scale / mid / close!) ----
const HOLO_STAR_DIAMETER_BASE := {
	"supermassive_black_hole": 62.0,
	"yellow_star": 46.0,
	"red_dwarf": 40.0,
	"brown_dwarf": 38.0,
	"neutron_star": 42.0,
	"pulsar": 42.0,
	"magnetar": 42.0,
	"black_hole": 46.0,
	"jump_gate": 38.0,
}

const HOLO_PLANET_DIAMETER_BASE := {
	"gas_giant": 34.0,
	"gas_giant_vortex": 34.0,
	"earth": 28.0,
	"earth_like": 28.0,
	"purple_earth": 28.0,
	"lava": 28.0,
	"lava_veins": 28.0,
	"uranium": 26.0,
	"desert": 26.0,
	"ice": 26.0,
	"ice_wind": 26.0,
	"rocky": 24.0,
	"mercury_like": 24.0,
}

const HOLO_MOON_DIAMETER_BASE: float = 14.0

# ---- 3D Mesh Hologram & Inner Rotating Core Profiles per Body Type ----
# planet_style: 0=Earth, 1=Gas Bands, 2=Lava, 3=Ice, 4=Rocky/Desert/Uranium/Moon, 5=Star, 6=Black Hole (WHITE core!)
const HOLO_PALETTES := {
	"yellow_star": {
		"line": Color("#f7c84d"), "glow": Color("#fff2a6"), "ring": Color("#f7d154"),
		"core_a": Color("#f5a638"), "core_b": Color("#fff5b8"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.05,
	},
	"red_dwarf": {
		"line": Color("#f06c48"), "glow": Color("#ffd07a"), "ring": Color("#ff985c"),
		"core_a": Color("#e04a2b"), "core_b": Color("#ffbe5c"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.055,
	},
	"brown_dwarf": {
		"line": Color("#d47348"), "glow": Color("#f7cb7c"), "ring": Color("#e0985c"),
		"core_a": Color("#8f3f26"), "core_b": Color("#eb9b52"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.05,
	},
	"neutron_star": {
		"line": Color("#74d8f7"), "glow": Color("#eefbff"), "ring": Color("#b98eff"),
		"core_a": Color("#38a8ff"), "core_b": Color("#f0fcff"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.095,
	},
	"pulsar": {
		"line": Color("#74d8f7"), "glow": Color("#eefbff"), "ring": Color("#b98eff"),
		"core_a": Color("#38a8ff"), "core_b": Color("#f0fcff"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.10,
	},
	"magnetar": {
		"line": Color("#a894ff"), "glow": Color("#f0e6ff"), "ring": Color("#74d8f7"),
		"core_a": Color("#7864f5"), "core_b": Color("#f0e6ff"), "style": 5,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.09,
	},
	"black_hole": {
		"line": Color("#c882ff"), "glow": Color("#fff5cc"), "ring": Color("#f7b849"),
		"core_a": Color("#ffffff"), "core_b": Color("#f0ebff"), "style": 6,
		"has_ring": true, "is_bh": true, "lat": 4.0, "lon": 6.0, "spin": 0.09,
	},
	"supermassive_black_hole": {
		"line": Color("#d494ff"), "glow": Color("#fff8d6"), "ring": Color("#f7c854"),
		"core_a": Color("#ffffff"), "core_b": Color("#f4f0ff"), "style": 6,
		"has_ring": true, "is_bh": true, "lat": 4.0, "lon": 6.0, "spin": 0.08,
	},
	"jump_gate": {
		"line": Color("#5ce6be"), "glow": Color("#f7d154"), "ring": Color("#b98eff"),
		"core_a": Color("#38c9a8"), "core_b": Color("#f7d154"), "style": 5,
		"has_ring": true, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.07,
	},
	"earth": {
		"line": Color("#48c98e"), "glow": Color("#d8fff0"), "ring": Color("#5ce6be"),
		"core_a": Color("#286da8"), "core_b": Color("#58d67a"), "style": 0,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.048,
	},
	"earth_like": {
		"line": Color("#48c98e"), "glow": Color("#d8fff0"), "ring": Color("#5ce6be"),
		"core_a": Color("#286da8"), "core_b": Color("#58d67a"), "style": 0,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.048,
	},
	"purple_earth": {
		"line": Color("#be86f7"), "glow": Color("#f7d154"), "ring": Color("#d8b8ff"),
		"core_a": Color("#3e2b7a"), "core_b": Color("#c884ff"), "style": 0,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.048,
	},
	"gas_giant": {
		"line": Color("#c686f2"), "glow": Color("#f7d154"), "ring": Color("#f7d154"),
		"core_a": Color("#7c48ba"), "core_b": Color("#f7d154"), "style": 1,
		"has_ring": true, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.045,
	},
	"gas_giant_vortex": {
		"line": Color("#9472f7"), "glow": Color("#74d8f7"), "ring": Color("#d2a8ff"),
		"core_a": Color("#5a3ec4"), "core_b": Color("#74d8f7"), "style": 1,
		"has_ring": true, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.05,
	},
	"lava": {
		"line": Color("#ed5c3b"), "glow": Color("#f7d154"), "ring": Color("#ff9848"),
		"core_a": Color("#542024"), "core_b": Color("#ff7c2e"), "style": 2,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.052,
	},
	"lava_veins": {
		"line": Color("#f57442"), "glow": Color("#ffe57a"), "ring": Color("#ffb054"),
		"core_a": Color("#481d26"), "core_b": Color("#ffa638"), "style": 2,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.052,
	},
	"uranium": {
		"line": Color("#76e85c"), "glow": Color("#f7f27e"), "ring": Color("#a2ff78"),
		"core_a": Color("#2d5e3a"), "core_b": Color("#98ff52"), "style": 4,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.055,
	},
	"desert": {
		"line": Color("#ebc060"), "glow": Color("#fff0b5"), "ring": Color("#f7d154"),
		"core_a": Color("#9c5f2c"), "core_b": Color("#f5d273"), "style": 4,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.048,
	},
	"ice": {
		"line": Color("#7cdcf5"), "glow": Color("#eafaff"), "ring": Color("#b2f0ff"),
		"core_a": Color("#3476ab"), "core_b": Color("#c8f6ff"), "style": 3,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.042,
	},
	"ice_wind": {
		"line": Color("#a4e6ff"), "glow": Color("#ffffff"), "ring": Color("#c8f4ff"),
		"core_a": Color("#4488ba"), "core_b": Color("#edfaff"), "style": 3,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.048,
	},
	"rocky": {
		"line": Color("#d99a62"), "glow": Color("#ffe4b8"), "ring": Color("#e8b884"),
		"core_a": Color("#734538"), "core_b": Color("#e3ae78"), "style": 4,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.045,
	},
	"mercury_like": {
		"line": Color("#d99a62"), "glow": Color("#ffe4b8"), "ring": Color("#e8b884"),
		"core_a": Color("#734538"), "core_b": Color("#e3ae78"), "style": 4,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.045,
	},
	"moon": {
		"line": Color("#a2a8c2"), "glow": Color("#ebefff"), "ring": Color("#b98eff"),
		"core_a": Color("#555c7a"), "core_b": Color("#d4daf2"), "style": 4,
		"has_ring": false, "is_bh": false, "lat": 4.0, "lon": 6.0, "spin": 0.060,
	},
}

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

# Minimap state (compact <-> expanded via TAB, 2X <-> 4X via V or click)
var _minimap_large: bool = false
var _mag_is_4x: bool = true

# Isometric Galaxy Map state (3 clean zoom levels: 0=WIDE, 1=SECTOR, 2=CLOSE)
var _galaxy_open: bool = false
var _galaxy_zoom_level: int = 0
var _pda_embedded: bool = false
var _pda_embed_rect: Rect2 = Rect2()
var _iso_cam_world: Vector2 = Vector2.ZERO
var _is_dragging: bool = false
var _drag_last_buf: Vector2 = Vector2.ZERO
var _hover_sector_idx: int = -1
var _time: float = 0.0

# Per-planet orbital angle & hover-raise state
var _planet_angles: Dictionary = {}      # "sysSeed_bodyIdx" -> float radians
var _planet_hover_lifts: Dictionary = {} # "sysSeed_bodyIdx" -> float 0..1
var _hovered_planet_key: String = ""
var _hovered_planet_info: Dictionary = {}
var _last_visible_planets: Array[Dictionary] = []

# Dedicated GPU pixel-art SubViewport + 3 layered nodes
var _viewport: SubViewport
var _base_canvas: Node2D
var _holo_layer: Node2D
var _hud_canvas: Node2D
var _buf_size: Vector2i = Vector2i(300, 300)

# Pooled ShaderMaterial Sprite2D nodes (1x1 white texture, centered = false -> ZERO offset shift!)
var _holo_shader: Shader
var _white_tex: ImageTexture
var _holo_pool: Array[Dictionary] = []

var _minimap_marker_cache: Dictionary = {}


func _ready() -> void:
	_mag_is_4x = start_at_4x
	if enforce_slow_orbit_cap > 0.0:
		holo_planet_orbit_speed = minf(holo_planet_orbit_speed, enforce_slow_orbit_cap)
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_SCALE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)

	if ResourceLoader.exists(HOLO_SPHERE_SHADER_PATH):
		_holo_shader = load(HOLO_SPHERE_SHADER_PATH) as Shader
	else:
		push_warning("minimap.gd: Missing shader at " + HOLO_SPHERE_SHADER_PATH)

	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)

	_bake_minimap_markers()

	_viewport = SubViewport.new()
	_viewport.name = "PixelMapViewport"
	_viewport.size = compact_size
	_viewport.transparent_bg = false
	_viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_viewport.snap_2d_transforms_to_pixel = true
	_viewport.snap_2d_vertices_to_pixel = true
	add_child(_viewport)

	_base_canvas = Node2D.new()
	_base_canvas.name = "BaseLayer"
	_base_canvas.z_index = 0
	_base_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_canvas.draw.connect(_on_base_draw)
	_viewport.add_child(_base_canvas)

	_holo_layer = Node2D.new()
	_holo_layer.name = "HoloSpheresLayer"
	_holo_layer.z_index = 1
	_holo_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_viewport.add_child(_holo_layer)

	_hud_canvas = Node2D.new()
	_hud_canvas.name = "HudLayer"
	_hud_canvas.z_index = 2
	_hud_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hud_canvas.draw.connect(_on_hud_draw)
	_viewport.add_child(_hud_canvas)

	texture = _viewport.get_texture()

	get_viewport().size_changed.connect(_apply_layout_rect)
	call_deferred(&"_apply_layout_rect")


func is_expanded() -> bool:
	return _galaxy_open


func set_pda_embedded(embedded: bool, embed_rect: Rect2 = Rect2()) -> void:
	_pda_embedded = embedded
	_pda_embed_rect = embed_rect
	if embedded:
		if not _galaxy_open:
			set_galaxy_open(true)
		else:
			_apply_layout_rect()
	else:
		if _galaxy_open:
			set_galaxy_open(false)
		else:
			_apply_layout_rect()


func setup_minimap(player_ship: Node2D, world: Node) -> void:
	ship_ref = player_ship
	world_ref = world
	if world_ref != null and "galaxy_data" in world_ref:
		_galaxy_data = world_ref.galaxy_data
		_sectors = _galaxy_data.get("sectors", [])
		_hyperlanes = _galaxy_data.get("hyperlanes", [])
		_galaxy_bounds = _galaxy_data.get("bounds", Rect2(-100000, -100000, 200000, 200000))
		_sector_vis.resize(_sectors.size())
		_sector_vis.fill(VIS_FOG)
		_refresh_fog_of_war()
	if ship_ref != null:
		_iso_cam_world = ship_ref.global_position
	_apply_layout_rect()


# --------------------------------------------------
# SINGLE-COLOR PIXEL-ART MINIMAP MARKERS
# --------------------------------------------------

func _bake_minimap_markers() -> void:
	_minimap_marker_cache.clear()
	var non_ring_border := Color("#120d22")

	for b_type in PLANET_SINGLE_COLORS.keys():
		var col: Color = PLANET_SINGLE_COLORS[b_type]
		var is_ringed: bool = (b_type == "gas_giant" or b_type == "gas_giant_vortex")
		var diam: int = 12
		if b_type == "moon":
			diam = 8
		elif is_ringed:
			diam = 14
		elif b_type == "rocky" or b_type == "mercury_like":
			diam = 10

		var border_col: Color = non_ring_border.lerp(col, 0.18) if not is_ringed else Color(0, 0, 0, 0)
		_minimap_marker_cache[b_type] = _make_single_color_marker_tex(diam, col, border_col, is_ringed)

	_minimap_marker_cache["ringed_default"] = _make_single_color_marker_tex(
		14, PLANET_SINGLE_COLORS["gas_giant"], Color(0, 0, 0, 0), true
	)
	_minimap_marker_cache["pirate_outpost"] = _make_red_skull_marker_tex()


func _make_single_color_marker_tex(
	diameter: int,
	fill_col: Color,
	border_col: Color,
	with_donut_ring: bool
) -> ImageTexture:
	var ring_extra := 10 if with_donut_ring else 2
	var tex_size := diameter + ring_extra
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var c := (float(tex_size) - 1.0) * 0.5
	var r_body := float(diameter) * 0.5
	var r_border := r_body + 1.0
	var ring_in := r_body + 1.6
	var ring_out := r_body + 3.8
	var ring_col := fill_col.lerp(COL_FRAME_YELLOW, 0.35)

	for y in range(tex_size):
		for x in range(tex_size):
			var dx := float(x) - c
			var dy := float(y) - c
			var dist := sqrt(dx * dx + dy * dy)

			if dist <= r_body:
				img.set_pixel(x, y, fill_col)
			elif not with_donut_ring and dist <= r_border:
				img.set_pixel(x, y, border_col)
			elif with_donut_ring and dist >= ring_in and dist <= ring_out:
				img.set_pixel(x, y, ring_col)

	return ImageTexture.create_from_image(img)


func _make_red_skull_marker_tex() -> ImageTexture:
	const ROWS: PackedStringArray = [
		"....OOOOO....",
		"..OOHHHHHOO..",
		".OHHRRRRRRDO.",
		".OHRRRRRRRDO.",
		".ORREEREERDO.",
		".ORREEREERDO.",
		".ORRRRERRRDO.",
		"..ORRRRRRDO..",
		"..OODDDDDOO..",
		"...ORERERO...",
		"...ODEDEDO...",
		"...OOOOOOO...",
		".............",
	]
	var h: int = ROWS.size()
	var w: int = ROWS[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var col_outline := Color("#18050b")
	var col_hi := Color("#ff8086")
	var col_red := Color("#ff2a3c")
	var col_dark := Color("#b81426")
	var col_eye := Color("#10040a")

	for y: int in range(h):
		var row: String = ROWS[y]
		for x: int in range(w):
			var ch: String = row.substr(x, 1)
			match ch:
				"O":
					img.set_pixel(x, y, col_outline)
				"H":
					img.set_pixel(x, y, col_hi)
				"R":
					img.set_pixel(x, y, col_red)
				"D":
					img.set_pixel(x, y, col_dark)
				"E":
					img.set_pixel(x, y, col_eye)

	return ImageTexture.create_from_image(img)


# --------------------------------------------------
# LAYOUT & STRICT 1:1 INTEGER PIXEL-BUFFER RESOLUTION
# --------------------------------------------------

func _minimap_layout() -> Dictionary:
	var vp := get_viewport().get_visible_rect().size
	var buf: Vector2i = expanded_minimap_size if _minimap_large else compact_size
	var rect_sz := Vector2(float(buf.x), float(buf.y))
	var pos := Vector2(floorf(vp.x - rect_sz.x - 18.0), 18.0)
	return {"rect": Rect2(pos, rect_sz), "buf": buf}


func _galaxy_layout() -> Dictionary:
	var scale_div := maxi(galaxy_pixel_scale, 1)
	if _pda_embedded and _pda_embed_rect.size.x > 64.0 and _pda_embed_rect.size.y > 64.0:
		var buf_e := Vector2i(
			maxi(int(floorf(_pda_embed_rect.size.x / float(scale_div))), 64),
			maxi(int(floorf(_pda_embed_rect.size.y / float(scale_div))), 64)
		)
		var rect_e := Vector2(float(buf_e.x * scale_div), float(buf_e.y * scale_div))
		var pos_e := (_pda_embed_rect.position + (_pda_embed_rect.size - rect_e) * 0.5).floor()
		return {"rect": Rect2(pos_e, rect_e), "buf": buf_e}

	var vp := get_viewport().get_visible_rect().size
	var margin_x := maxf(vp.x * 0.05, 42.0)
	var margin_y := maxf(vp.y * 0.05, 34.0)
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

	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = target.position.floor()
	size = target.size.floor()

	if _viewport != null and _viewport.size != next_buf:
		_viewport.size = next_buf
		_buf_size = next_buf
		texture = _viewport.get_texture()
	else:
		_buf_size = next_buf

	if _base_canvas != null:
		_base_canvas.queue_redraw()
	if _hud_canvas != null:
		_hud_canvas.queue_redraw()


# --------------------------------------------------
# INPUT HANDLING (3 CLEAN GALAXY MAGNIFICATION LEVELS: 0=WIDE, 1=SECTOR, 2=CLOSE)
# --------------------------------------------------

func _set_galaxy_zoom_level(next_level: int, anchor_buf: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var clamped := clampi(next_level, 0, 2)
	if clamped == _galaxy_zoom_level:
		return
	var anchor_world := _buf_to_world(anchor_buf) if anchor_buf.x >= 0.0 else _iso_cam_world
	var zooming_in := clamped > _galaxy_zoom_level
	_galaxy_zoom_level = clamped
	if zooming_in and anchor_buf.x >= 0.0:
		_iso_cam_world = _iso_cam_world.lerp(anchor_world, 0.45)
	_hovered_planet_key = ""
	_hovered_planet_info = {}
	_last_visible_planets.clear()
	_clamp_iso_camera()


func _input(event: InputEvent) -> void:
	if not _pda_embedded:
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

	if event is InputEventKey and event.pressed and not event.echo:
		if _galaxy_open and event.keycode == KEY_R:
			if ship_ref != null:
				_iso_cam_world = ship_ref.global_position
			get_viewport().set_input_as_handled()
			return
		elif _galaxy_open and event.keycode == KEY_V:
			_set_galaxy_zoom_level((_galaxy_zoom_level + 1) % 3)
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
			if _galaxy_zoom_level < 2:
				_set_galaxy_zoom_level(_galaxy_zoom_level + 1, buf_pos)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if _galaxy_zoom_level > 0:
				_set_galaxy_zoom_level(_galaxy_zoom_level - 1)
			accept_event()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_update_hover(buf_pos)
				if _galaxy_zoom_level >= 1 and not _hovered_planet_info.is_empty():
					planet_selected.emit(_hovered_planet_info["body"], _hovered_planet_info["sector"])
					accept_event()
					return
			if mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
				_update_hover(buf_pos)
				if _hover_sector_idx >= 0 and _sector_vis[_hover_sector_idx] == VIS_DISCOVERED:
					_iso_cam_world = _sectors[_hover_sector_idx]["world_pos"]
					_set_galaxy_zoom_level(mini(_galaxy_zoom_level + 1, 2))
				elif ship_ref != null:
					_iso_cam_world = ship_ref.global_position
					_set_galaxy_zoom_level((_galaxy_zoom_level + 1) % 3)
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
		_apply_layout_rect()
		return
	_galaxy_open = open
	_is_dragging = false
	_hover_sector_idx = -1
	_hovered_planet_key = ""
	_hovered_planet_info = {}
	_last_visible_planets.clear()
	if _galaxy_open:
		_galaxy_zoom_level = 0
		if ship_ref != null:
			_iso_cam_world = ship_ref.global_position
		_refresh_fog_of_war()
	else:
		_hide_all_holo_sprites()
	_apply_layout_rect()
	galaxy_open_changed.emit(_galaxy_open)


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
	if _sectors.is_empty():
		return
	_sector_vis.fill(VIS_FOG)
	var disc_dict: Dictionary = {}
	if world_ref != null and "discovered_systems" in world_ref:
		disc_dict = world_ref.discovered_systems

	for i in range(_sectors.size()):
		var sec: Dictionary = _sectors[i]
		var seed_val: int = int(sec["system_seed"])
		if disc_dict.has(seed_val):
			_sector_vis[i] = VIS_DISCOVERED

	for i in range(_sectors.size()):
		if _sector_vis[i] != VIS_DISCOVERED:
			continue
		var nbs: PackedInt32Array = _sectors[i]["neighbors"]
		for nb_idx in nbs:
			if nb_idx >= 0 and nb_idx < _sector_vis.size() and _sector_vis[nb_idx] == VIS_FOG:
				_sector_vis[nb_idx] = VIS_NEIGHBOR


func _get_active_seed() -> int:
	if world_ref != null and "_active_system_seed" in world_ref:
		return int(world_ref._active_system_seed)
	return 0


func _get_system_data_for_sector(sec: Dictionary) -> Dictionary:
	if world_ref != null and world_ref.has_method(&"get_system_map_data"):
		return world_ref.get_system_map_data(sec)
	var seed_val: int = int(sec["system_seed"])
	if not _local_sys_cache.has(seed_val):
		_local_sys_cache[seed_val] = UniverseGenerator.generate_system_data(seed_val, str(sec["type"]))
	return _local_sys_cache[seed_val]


# --------------------------------------------------
# 2:1 ISOMETRIC PROJECTION (WORLD <-> BUFFER)
# --------------------------------------------------

func _iso_scale() -> float:
	var span: float = galaxy_wide_world_span
	if _galaxy_zoom_level == 1:
		span = galaxy_mid_world_span
	elif _galaxy_zoom_level >= 2:
		span = galaxy_close_world_span
	var min_dim := minf(float(_buf_size.x), float(_buf_size.y))
	return min_dim / maxf(span, 1.0)


func _current_level_size_scale() -> float:
	if _galaxy_zoom_level == 0:
		return holo_wide_size_scale
	elif _galaxy_zoom_level == 1:
		return holo_mid_size_scale
	return holo_close_size_scale


func _iso_center() -> Vector2:
	return Vector2(floorf(float(_buf_size.x) * 0.5), floorf(float(_buf_size.y) * 0.54))


func _world_to_buf(world_pos: Vector2) -> Vector2:
	var rel := world_pos - _iso_cam_world
	var s := _iso_scale()
	var ix := (rel.x - rel.y) * INV_SQRT2 * s
	var iy := (rel.x + rel.y) * INV_SQRT2 * 0.5 * s
	return _iso_center() + Vector2(ix, iy)


func _buf_to_world(buf_pos: Vector2) -> Vector2:
	var d := buf_pos - _iso_center()
	var s := maxf(_iso_scale(), 0.000001)
	var u := d.x / (INV_SQRT2 * s)
	var v := d.y / (INV_SQRT2 * 0.5 * s)
	return _iso_cam_world + Vector2((u + v) * 0.5, (v - u) * 0.5)


func _get_star_holo_metrics(sec: Dictionary) -> Dictionary:
	var floor_pos := _world_to_buf(sec["world_pos"]).round()
	var star_scale_mult: float = _current_level_size_scale() * holo_star_size_scale
	var star_type: String = str(sec["star_type"])
	var diam: float = clampf(
		float(HOLO_STAR_DIAMETER_BASE.get(star_type, 40.0)) * star_scale_mult,
		12.0,
		160.0
	)
	var lift: float = roundf(diam * 0.52) + (4.0 if _galaxy_zoom_level >= 1 else 2.0)
	var center := floor_pos + Vector2(0.0, -lift)
	var top := center + Vector2(0.0, -roundf(diam * 0.46))
	return {"floor": floor_pos, "center": center, "top": top, "diam": diam}


func _update_hover(buf_mouse: Vector2) -> void:
	_hovered_planet_key = ""
	_hovered_planet_info = {}

	# 1. In Level 2 (SECTOR) & Level 3 (CLOSE), test planet hover first
	if _galaxy_zoom_level >= 1 and not _last_visible_planets.is_empty():
		var best_dist_sq := INF
		var best_entry: Dictionary = {}
		for pe in _last_visible_planets:
			if not pe.has("draw_pos") or not pe.has("floor_buf"):
				continue
			var center_p: Vector2 = pe["draw_pos"]
			var floor_p: Vector2 = pe["floor_buf"]
			var hit_r: float = maxf(float(pe.get("diam", 24.0)) * 0.62, 14.0)
			var d_sq := minf(buf_mouse.distance_squared_to(center_p), buf_mouse.distance_squared_to(floor_p))
			if d_sq <= hit_r * hit_r and d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_entry = pe
		if not best_entry.is_empty():
			_hovered_planet_key = str(best_entry["key"])
			_hovered_planet_info = best_entry.duplicate()

	# 2. Floating star hover (checked before sector polygons so lifted stars always hit cleanly)
	_hover_sector_idx = -1
	var best_star_dist_sq := INF
	for i in range(_sectors.size()):
		if _sector_vis[i] == VIS_FOG:
			continue
		var m := _get_star_holo_metrics(_sectors[i])
		var star_c: Vector2 = m["center"]
		var hit_r: float = maxf(float(m["diam"]) * 0.55, 10.0)
		var d_sq := buf_mouse.distance_squared_to(star_c)
		if d_sq <= hit_r * hit_r and d_sq < best_star_dist_sq:
			best_star_dist_sq = d_sq
			_hover_sector_idx = i
	if _hover_sector_idx >= 0:
		return

	# 3. Sector polygon hover
	var world_mouse := _buf_to_world(buf_mouse)
	for i in range(_sectors.size()):
		if _sector_vis[i] == VIS_FOG:
			continue
		var poly: PackedVector2Array = _sectors[i].get("sector_polygon", _sectors[i]["curved_polygon"])
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(world_mouse, poly):
			_hover_sector_idx = i
			return


# --------------------------------------------------
# FRAME UPDATE (PER-PLANET ORBIT FREEZE + SMOOTH RAISE ANIMATION)
# --------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if _galaxy_open:
		_refresh_fog_of_war()
		_step_holo_planet_orbits_and_lifts(delta)
		if not _is_dragging:
			_update_hover(_local_to_buf(get_local_mouse_position()))
		_update_holo_sprites()
		if _hud_canvas != null:
			_hud_canvas.queue_redraw()
	if _base_canvas != null:
		_base_canvas.queue_redraw()


func _step_holo_planet_orbits_and_lifts(delta: float) -> void:
	if _galaxy_zoom_level < 1:
		return

	var eff_speed: float = minf(holo_planet_orbit_speed, enforce_slow_orbit_cap) if enforce_slow_orbit_cap > 0.0 else holo_planet_orbit_speed

	for key in _planet_hover_lifts.keys():
		var target_lift: float = 1.0 if str(key) == _hovered_planet_key else 0.0
		var cur: float = float(_planet_hover_lifts[key])
		_planet_hover_lifts[key] = lerpf(cur, target_lift, 1.0 - exp(-11.0 * delta))

	for pe in _last_visible_planets:
		if not pe.has("key"):
			continue
		var pkey: String = str(pe["key"])
		if pkey == _hovered_planet_key:
			continue
		var norm_r: float = float(pe.get("norm_r", 0.5))
		var speed_factor: float = 0.42 / sqrt(maxf(norm_r, 0.16))
		_planet_angles[pkey] = float(_planet_angles.get(pkey, float(pe.get("base_ang", 0.0)))) + delta * eff_speed * speed_factor


# --------------------------------------------------
# POOLED 3D MESH HOLO SPRITES (EXACT CENTER ALIGNMENT, ZERO OFFSET SHIFT)
# --------------------------------------------------

func _acquire_holo_slot(slot_idx: int) -> Dictionary:
	while _holo_pool.size() <= slot_idx:
		var mat := ShaderMaterial.new()
		mat.shader = _holo_shader

		var sp := Sprite2D.new()
		sp.texture = _white_tex
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# CRITICAL: centered = false with 1x1 texture avoids Godot's (-0.5).floor() = -1.0
		# offset snap under snap_2d_transforms_to_pixel, guaranteeing 0.0px sideways offset!
		sp.centered = false
		sp.offset = Vector2.ZERO
		sp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		sp.material = mat
		sp.visible = false
		_holo_layer.add_child(sp)
		_holo_pool.append({"sprite": sp, "mat": mat})
	return _holo_pool[slot_idx]


func _hide_all_holo_sprites() -> void:
	for item in _holo_pool:
		(item["sprite"] as Sprite2D).visible = false


# Computes evenly spaced holographic planet orbits AND (in Level 3) their attached moon branches!
func _compute_holo_system_layout(sec: Dictionary, include_moons: bool) -> Dictionary:
	var planets_out: Array[Dictionary] = []
	var moons_out: Array[Dictionary] = []
	var star_world: Vector2 = sec["world_pos"]
	var sys_seed: int = int(sec["system_seed"])
	var sys_data := _get_system_data_for_sector(sec)
	var bodies: Array = sys_data.get("bodies", [])

	var planet_indices: Array[int] = []
	for b_idx in range(1, bodies.size()):
		var body: Dictionary = bodies[b_idx]
		if str(body.get("class", "")) == "planet":
			planet_indices.append(b_idx)

	if planet_indices.is_empty():
		return {"planets": planets_out, "moons": moons_out}

	planet_indices.sort_custom(func(a: int, b: int) -> bool:
		return float(bodies[a].get("orbit_radius", 0.0)) < float(bodies[b].get("orbit_radius", 0.0))
	)

	var max_r: float = UniverseGenerator.SYSTEM_RADIUS * holo_orbit_scale
	var min_r: float = max_r * 0.28
	var p_count: int = planet_indices.size()
	# 2nd zoom (_galaxy_zoom_level == 1) planets are 15% less big (* 0.85)
	var zoom_planet_mult: float = 0.85 if _galaxy_zoom_level == 1 else 1.0
	var lvl_scale: float = _current_level_size_scale() * holo_planet_size_scale * zoom_planet_mult

	var body_world_map: Dictionary = {0: star_world}
	var body_floor_map: Dictionary = {}
	var body_delta_ang_map: Dictionary = {}
	var body_frozen_map: Dictionary = {}

	for rank in range(p_count):
		var b_idx: int = planet_indices[rank]
		var body: Dictionary = bodies[b_idx]
		var b_type: String = str(body["type"])
		var b_seed: int = int(body["seed"])
		var base_ang: float = float(body.get("orbit_phase", float(rank) * 1.45))

		var t: float = float(rank + 1) / float(p_count) if p_count == 1 else float(rank) / float(p_count - 1)
		var orbit_r: float = lerpf(min_r, max_r * 0.96, t)
		if p_count == 1:
			orbit_r = max_r * 0.56
		var norm_r: float = clampf(orbit_r / maxf(max_r, 1.0), 0.16, 1.0)

		var pkey := "%d_%d" % [sys_seed, b_idx]
		if not _planet_angles.has(pkey):
			_planet_angles[pkey] = base_ang
		if not _planet_hover_lifts.has(pkey):
			_planet_hover_lifts[pkey] = 0.0

		var ang: float = float(_planet_angles[pkey])
		var world_p: Vector2 = star_world + Vector2(cos(ang), sin(ang)) * orbit_r
		var floor_buf: Vector2 = _world_to_buf(world_p).round()

		body_world_map[b_idx] = world_p
		body_floor_map[b_idx] = floor_buf
		body_delta_ang_map[b_idx] = ang - base_ang
		body_frozen_map[b_idx] = (pkey == _hovered_planet_key)

		var diam: float = clampf(float(HOLO_PLANET_DIAMETER_BASE.get(b_type, 26.0)) * lvl_scale, 10.0, 128.0)
		var lift_t: float = float(_planet_hover_lifts[pkey])
		var base_lift: float = roundf(diam * 0.55) + 4.0
		var hover_extra_lift: float = roundf(diam * 0.65) + 10.0
		var lift_px: float = roundf(base_lift + lift_t * hover_extra_lift)

		planets_out.append({
			"key": pkey,
			"body_idx": b_idx,
			"body": body,
			"sector": sec,
			"type": b_type,
			"label": str(PLANET_DISPLAY_NAMES.get(b_type, b_type.to_upper().replace("_", " "))),
			"seed": b_seed,
			"orbit_r": orbit_r,
			"norm_r": norm_r,
			"base_ang": base_ang,
			"world_pos": world_p,
			"floor_buf": floor_buf,
			"draw_pos": floor_buf + Vector2(0.0, -lift_px),
			"lift_px": lift_px,
			"lift_t": lift_t,
			"diam": diam,
		})

	# Level 3 (CLOSE): Attach moons to their respective planets (including chained moon branches!)
	if include_moons:
		var moon_scale: float = _current_level_size_scale() * holo_planet_size_scale
		var moon_diam: float = clampf(roundf(HOLO_MOON_DIAMETER_BASE * moon_scale), 8.0, 56.0)
		var moon_lift: float = roundf(moon_diam * 0.55) + 3.0

		for b_idx in range(1, bodies.size()):
			var body: Dictionary = bodies[b_idx]
			if str(body.get("class", "")) != "moon":
				continue
			var parent_idx: int = int(body.get("parent", -1))
			if not body_world_map.has(parent_idx):
				continue

			var parent_world: Vector2 = body_world_map[parent_idx]
			var parent_floor: Vector2 = body_floor_map.get(parent_idx, _world_to_buf(parent_world).round())
			var delta_ang: float = float(body_delta_ang_map.get(parent_idx, 0.0))
			var is_frozen: bool = bool(body_frozen_map.get(parent_idx, false))

			var m_base_ang: float = float(body.get("orbit_phase", 0.0))
			var m_raw_r: float = float(body.get("orbit_radius", 2300.0))
			var m_dist: float = clampf(m_raw_r * 0.72, 1550.0, 2400.0)
			var m_ang: float = m_base_ang + delta_ang
			var m_world: Vector2 = parent_world + Vector2(cos(m_ang), sin(m_ang)) * m_dist
			var m_floor: Vector2 = _world_to_buf(m_world).round()

			body_world_map[b_idx] = m_world
			body_floor_map[b_idx] = m_floor
			body_delta_ang_map[b_idx] = delta_ang
			body_frozen_map[b_idx] = is_frozen

			var m_type: String = str(body.get("type", "moon"))
			if not HOLO_PALETTES.has(m_type):
				m_type = "moon"

			moons_out.append({
				"key": "%d_m_%d" % [sys_seed, b_idx],
				"body_idx": b_idx,
				"parent_idx": parent_idx,
				"type": m_type,
				"seed": int(body.get("seed", b_idx)),
				"world_pos": m_world,
				"floor_buf": m_floor,
				"parent_floor_buf": parent_floor,
				"draw_pos": m_floor + Vector2(0.0, -moon_lift),
				"lift_px": moon_lift,
				"diam": moon_diam,
				"freeze_spin": is_frozen,
			})

	return {"planets": planets_out, "moons": moons_out}


func _update_holo_sprites() -> void:
	if _holo_shader == null:
		return

	var w := float(_buf_size.x)
	var h := float(_buf_size.y)
	var view_pad := 80.0
	var active_entries: Array[Dictionary] = []
	_last_visible_planets.clear()

	var star_scale_mult: float = _current_level_size_scale() * holo_star_size_scale
	var show_moons: bool = (_galaxy_zoom_level >= 2)

	for i in range(_sectors.size()):
		var vis: int = _sector_vis[i]
		if vis == VIS_FOG:
			continue

		var sec: Dictionary = _sectors[i]
		var star_world: Vector2 = sec["world_pos"]
		var star_buf: Vector2 = _world_to_buf(star_world).round()

		var star_in_view := (
			star_buf.x >= -view_pad and star_buf.x <= w + view_pad
			and star_buf.y >= 10.0 - view_pad and star_buf.y <= h + view_pad
		)

		var star_type: String = str(sec["star_type"])
		var star_seed_id: int = int(sec["star_seed"])

		if star_in_view:
			var base_diam: float = clampf(
				float(HOLO_STAR_DIAMETER_BASE.get(star_type, 40.0)) * star_scale_mult,
				12.0,
				160.0
			)
			var star_lift: float = roundf(base_diam * 0.52) + (4.0 if _galaxy_zoom_level >= 1 else 2.0)

			active_entries.append({
				"pos": star_buf + Vector2(0.0, -star_lift),
				"sort_y": star_buf.y,
				"tie_id": star_seed_id,
				"type": star_type,
				"diameter": base_diam,
				"alpha": 1.0 if vis == VIS_DISCOVERED else 0.58,
				"seed_phase": float(absi(star_seed_id) % 997) * 0.037,
				"seed_val": float(absi(star_seed_id) % 97) + 1.5,
				"hover_t": 0.0,
				"freeze_spin": false,
			})

		# Level 2 (SECTOR): Planets only | Level 3 (CLOSE): Planets + Moons
		if _galaxy_zoom_level >= 1 and vis == VIS_DISCOVERED and star_type != "jump_gate":
			var sys_px_r := UniverseGenerator.SYSTEM_RADIUS * _iso_scale() + 80.0
			if (
				star_buf.x < -sys_px_r or star_buf.x > w + sys_px_r
				or star_buf.y < 14.0 - sys_px_r or star_buf.y > h + sys_px_r
			):
				continue

			var sys_layout := _compute_holo_system_layout(sec, show_moons)
			var planets: Array = sys_layout["planets"]
			for pe in planets:
				var f_buf: Vector2 = pe["floor_buf"]
				if f_buf.x < -64.0 or f_buf.x > w + 64.0 or f_buf.y < 12.0 or f_buf.y > h + 64.0:
					continue

				_last_visible_planets.append(pe)
				var is_hov: bool = (str(pe["key"]) == _hovered_planet_key)
				if is_hov:
					_hovered_planet_info = pe.duplicate()

				var b_seed: int = int(pe["seed"])
				active_entries.append({
					"pos": pe["draw_pos"],
					"sort_y": f_buf.y + (2000.0 if is_hov else 0.0),
					"tie_id": b_seed,
					"type": str(pe["type"]),
					"diameter": float(pe["diam"]),
					"alpha": 1.0,
					"seed_phase": float(absi(b_seed) % 997) * 0.051,
					"seed_val": float(absi(b_seed) % 97) + 1.5,
					"hover_t": float(pe["lift_t"]),
					"freeze_spin": is_hov,
				})

			if show_moons:
				var moons: Array = sys_layout["moons"]
				for me in moons:
					var mf_buf: Vector2 = me["floor_buf"]
					if mf_buf.x < -48.0 or mf_buf.x > w + 48.0 or mf_buf.y < 12.0 or mf_buf.y > h + 48.0:
						continue
					var m_seed: int = int(me["seed"])
					active_entries.append({
						"pos": me["draw_pos"],
						"sort_y": mf_buf.y,
						"tie_id": m_seed,
						"type": str(me["type"]),
						"diameter": float(me["diam"]),
						"alpha": 0.96,
						"seed_phase": float(absi(m_seed) % 997) * 0.063,
						"seed_val": float(absi(m_seed) % 97) + 1.5,
						"hover_t": 0.0,
						"freeze_spin": bool(me["freeze_spin"]),
					})

	active_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: float = float(a["sort_y"])
		var by: float = float(b["sort_y"])
		if is_equal_approx(ay, by):
			return int(a["tie_id"]) < int(b["tie_id"])
		return ay < by
	)

	for idx in range(active_entries.size()):
		var e: Dictionary = active_entries[idx]
		var slot := _acquire_holo_slot(idx)
		var sp := slot["sprite"] as Sprite2D
		var mat := slot["mat"] as ShaderMaterial

		var b_type: String = str(e["type"])
		var pal: Dictionary = HOLO_PALETTES.get(b_type, HOLO_PALETTES["rocky"])
		var has_ring: bool = bool(pal["has_ring"])
		var is_bh: bool = bool(pal["is_bh"])

		var core_diam: float = float(e["diameter"])
		var raw_quad: float = core_diam * (1.72 if has_ring else 1.0)
		var half_q: float = maxf(roundf(raw_quad * 0.5), 6.0)
		var quad_px: float = half_q * 2.0

		# Exact integer top-left placement with centered=false & 1x1 texture -> dead-center on axis!
		sp.position = (e["pos"] as Vector2).round() - Vector2(half_q, half_q)
		sp.scale = Vector2(quad_px, quad_px)
		sp.z_index = idx
		sp.visible = true

		var shader_px: float = clampf(roundf(quad_px * holo_resolution_scale), 16.0, 512.0)
		mat.set_shader_parameter(&"pixels", shader_px)
		mat.set_shader_parameter(&"render_scale", holo_render_scale)
		mat.set_shader_parameter(&"grid_density_mult", 1.0)
		mat.set_shader_parameter(&"line_thinness", holo_wire_thickness)
		mat.set_shader_parameter(&"diagonal_struts", holo_diagonal_struts)

		mat.set_shader_parameter(&"line_color", pal["line"])
		mat.set_shader_parameter(&"glow_color", pal["glow"])
		mat.set_shader_parameter(&"ring_color", pal["ring"])
		mat.set_shader_parameter(&"back_wire_alpha", holo_back_wire_alpha)

		mat.set_shader_parameter(&"core_radius_ratio", holo_core_radius_ratio)
		mat.set_shader_parameter(&"core_spin_mult", holo_core_spin_mult)
		mat.set_shader_parameter(&"core_color_primary", pal["core_a"])
		mat.set_shader_parameter(&"core_color_secondary", pal["core_b"])
		mat.set_shader_parameter(&"planet_style", int(pal["style"]))
		mat.set_shader_parameter(&"seed", float(e["seed_val"]))

		mat.set_shader_parameter(&"time_val", float(e["seed_phase"]) if bool(e["freeze_spin"]) else (_time + float(e["seed_phase"])))
		mat.set_shader_parameter(&"spin_speed", 0.0 if bool(e["freeze_spin"]) else float(pal["spin"]))
		mat.set_shader_parameter(&"lat_lines", float(pal["lat"]))
		mat.set_shader_parameter(&"lon_lines", float(pal["lon"]))
		mat.set_shader_parameter(&"sphere_radius", 0.27 if has_ring else 0.44)
		mat.set_shader_parameter(&"line_width", 0.068)
		mat.set_shader_parameter(&"has_ring", has_ring)
		mat.set_shader_parameter(&"is_black_hole", is_bh)
		mat.set_shader_parameter(&"ring_inner", 0.31 if not is_bh else 0.30)
		mat.set_shader_parameter(&"ring_outer", 0.48)
		mat.set_shader_parameter(&"ring_tilt_z", 0.16 if not is_bh else 0.22)
		mat.set_shader_parameter(&"alpha_mult", float(e["alpha"]))
		mat.set_shader_parameter(&"hover_highlight", float(e["hover_t"]))

	for idx in range(active_entries.size(), _holo_pool.size()):
		(_holo_pool[idx]["sprite"] as Sprite2D).visible = false


# --------------------------------------------------
# BASE LAYER DRAW (MINIMAP OR ISOMETRIC GALAXY FLOOR)
# --------------------------------------------------

func _on_base_draw() -> void:
	if _galaxy_open:
		_draw_isometric_galaxy_base()
	else:
		_draw_pixel_minimap()


# --------------------------------------------------
# 1. MINIMAP (COHERENT LIGHT PURPLE + YELLOW PALETTE, SINGLE-COLOR BORDERED PLANETS)
# --------------------------------------------------

func _draw_pixel_minimap() -> void:
	var w := _buf_size.x
	var h := _buf_size.y
	var footer_h := 13
	var footer_y := h - footer_h
	var radar_rect := Rect2(2.0, 2.0, float(w - 4), float(footer_y - 2))
	var clip_rect := Rect2(3.0, 3.0, float(w - 6), float(footer_y - 4))
	var center := Vector2(
		floorf(radar_rect.position.x + radar_rect.size.x * 0.5),
		floorf(radar_rect.position.y + radar_rect.size.y * 0.5)
	)

	_base_canvas.draw_rect(Rect2(0, 0, w, h), COL_BG, true)

	var grid_step := 22
	for gx in range(grid_step, w - 2, grid_step):
		for gy in range(grid_step, footer_y - 2, grid_step):
			_base_canvas.draw_rect(Rect2(gx, gy, 1, 1), COL_DOT_GRID, true)

	var ring_r := floorf(minf(radar_rect.size.x, radar_rect.size.y) * 0.44)
	_draw_pixel_dotted_circle(_base_canvas, center, ring_r, 48, COL_RING_DOT)
	_draw_pixel_dotted_circle(_base_canvas, center, floorf(ring_r * 0.5), 28, COL_RING_DOT)

	if ship_ref != null and world_ref != null:
		var radar_range: float = range_4x if _mag_is_4x else range_2x
		var px_per_unit: float = minf(radar_rect.size.x, radar_rect.size.y) / maxf(radar_range, 1.0)
		var ship_pos := ship_ref.global_position
		var show_moons: bool = true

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
			var p0: Vector2 = (center + (seg["a"] - ship_pos) * px_per_unit).round()
			var p1: Vector2 = (center + (seg["b"] - ship_pos) * px_per_unit).round()
			var is_moon_branch: bool = bool(seg.get("is_moon_branch", false))
			var line_col := COL_CONSTELLATION_MOON if is_moon_branch else COL_CONSTELLATION
			_draw_pixel_dashed_line_clipped(_base_canvas, p0, p1, clip_rect, line_col, 2 if is_moon_branch else 3, 2, 1)

		var contacts: Array = radar_data.get("contacts", [])
		var planet_contacts: Array = []
		var moon_contacts: Array = []
		var outpost_contacts: Array = []

		for c in contacts:
			var kind: String = str(c.get("kind", "planet"))
			if kind == "star":
				continue
			elif kind == "planet":
				planet_contacts.append(c)
			elif kind == "moon":
				moon_contacts.append(c)
			elif kind == "pirate_outpost":
				outpost_contacts.append(c)
			else:
				var bp: Vector2 = (center + (c["pos"] - ship_pos) * px_per_unit).round()
				if not clip_rect.grow(-2.0).has_point(bp):
					continue
				if kind == "gate":
					_draw_pixel_diamond(_base_canvas, bp, 3, COL_TEXT_MINT)
				elif kind == "asteroid_cluster":
					_base_canvas.draw_rect(Rect2(bp.x, bp.y - 2, 2, 2), COL_FRAME_YELLOW, true)
					_base_canvas.draw_rect(Rect2(bp.x - 2, bp.y + 1, 2, 2), COL_FRAME_YELLOW, true)
					_base_canvas.draw_rect(Rect2(bp.x + 2, bp.y + 1, 2, 2), COL_FRAME_YELLOW, true)

		for c in moon_contacts:
			var bp: Vector2 = (center + (c["pos"] - ship_pos) * px_per_unit).round()
			var m_type: String = str(c.get("type", "moon"))
			var tex: Texture2D = _get_minimap_planet_texture(m_type, false)
			_draw_centered_texture_clipped(_base_canvas, tex, bp, clip_rect)

		for c in planet_contacts:
			var bp: Vector2 = (center + (c["pos"] - ship_pos) * px_per_unit).round()
			var b_type: String = str(c.get("type", "rocky"))
			var has_ring: bool = bool(c.get("has_ring", b_type == "gas_giant" or b_type == "gas_giant_vortex"))
			var tex: Texture2D = _get_minimap_planet_texture(b_type, has_ring)
			_draw_centered_texture_clipped(_base_canvas, tex, bp, clip_rect)

		var skull_tex: Texture2D = _minimap_marker_cache.get("pirate_outpost", null) as Texture2D
		for c_var: Variant in outpost_contacts:
			var c: Dictionary = c_var as Dictionary
			var bp: Vector2 = (center + ((c["pos"] as Vector2) - ship_pos) * px_per_unit).round()
			if clip_rect.grow(-2.0).has_point(bp):
				_draw_centered_texture_clipped(_base_canvas, skull_tex, bp, clip_rect)
			elif int(c.get("system_seed", -1)) == _get_active_seed():
				var edge_rect: Rect2 = clip_rect.grow(-6.0)
				var delta_v: Vector2 = bp - center
				if delta_v.length_squared() > 1.0:
					var scale_x: float = (edge_rect.size.x * 0.5) / maxf(absf(delta_v.x), 0.001)
					var scale_y: float = (edge_rect.size.y * 0.5) / maxf(absf(delta_v.y), 0.001)
					var edge_pt: Vector2 = (center + delta_v * minf(scale_x, scale_y)).round()
					var pulse_col := Color("#ff2a3c") if (int(floorf(_time * 3.0)) % 2 == 0) else Color("#ff7a82")
					_draw_pixel_diamond(_base_canvas, edge_pt, 3, pulse_col)
					_base_canvas.draw_rect(Rect2(edge_pt.x, edge_pt.y, 1, 1), Color("#18050b"), true)

		for cluster in get_tree().get_nodes_in_group("manual_minimap_clusters"):
			if not (cluster is Node2D):
				continue
			var cp: Vector2 = (center + (cluster.global_position - ship_pos) * px_per_unit).round()
			if not clip_rect.grow(-2.0).has_point(cp):
				continue
			_base_canvas.draw_rect(Rect2(cp.x, cp.y - 2, 2, 2), COL_FRAME_YELLOW, true)
			_base_canvas.draw_rect(Rect2(cp.x - 2, cp.y + 1, 2, 2), COL_FRAME_YELLOW, true)
			_base_canvas.draw_rect(Rect2(cp.x + 2, cp.y + 1, 2, 2), COL_FRAME_YELLOW, true)

		var fwd := Vector2.UP.rotated(ship_ref.rotation)
		var side := Vector2.RIGHT.rotated(ship_ref.rotation)
		var tip := (center + fwd * 5.0).round()
		var left_pt := (center - fwd * 3.0 - side * 3.0).round()
		var right_pt := (center - fwd * 3.0 + side * 3.0).round()
		_draw_bresenham_line(_base_canvas, tip, left_pt, COL_FRAME_YELLOW, 1)
		_draw_bresenham_line(_base_canvas, tip, right_pt, COL_FRAME_YELLOW, 1)
		_draw_bresenham_line(_base_canvas, left_pt, right_pt, COL_FRAME, 1)
		_base_canvas.draw_rect(Rect2(center.x, center.y, 1, 1), Color.WHITE, true)

	_base_canvas.draw_rect(Rect2(2, footer_y, w - 4, footer_h - 2), COL_BG_PANEL, true)
	_base_canvas.draw_rect(Rect2(2, footer_y, w - 4, 2), COL_FRAME_DIM_MINIMAP, true)
	_draw_pixel_rect_outline(_base_canvas, Rect2(0, 0, w, h), COL_FRAME_DIM_MINIMAP, 2)
	_draw_pixel_corner_brackets(_base_canvas, Rect2(0, 0, w, h), 8, COL_FRAME, 2)
	_draw_pixel_corner_brackets(_base_canvas, Rect2(2, 2, w - 4, h - 4), 4, COL_FRAME_YELLOW, 1)

	var text_y := float(footer_y + 4)
	var mag_label := "4X" if _mag_is_4x else "2X"
	_draw_pixel_text(_base_canvas, Vector2(6, text_y), mag_label, COL_FRAME_YELLOW)
	var right_label := "[I] [M]"
	var right_w := _measure_pixel_text(right_label)
	_draw_pixel_text(_base_canvas, Vector2(float(w) - right_w - 6.0, text_y), right_label, COL_TEXT_PURPLE)


func _get_minimap_planet_texture(body_type: String, has_ring: bool) -> Texture2D:
	if _minimap_marker_cache.has(body_type):
		return _minimap_marker_cache[body_type]
	if has_ring:
		return _minimap_marker_cache["ringed_default"]
	return _minimap_marker_cache["rocky"]


func _draw_centered_texture_clipped(canvas: CanvasItem, tex: Texture2D, center_pt: Vector2, clip_rect: Rect2) -> void:
	if tex == null:
		return
	var sz := tex.get_size()
	var dst := Rect2((center_pt - sz * 0.5).floor(), sz)
	var inter := dst.intersection(clip_rect)
	if inter.size.x <= 0.0 or inter.size.y <= 0.0:
		return
	var src := Rect2(inter.position - dst.position, inter.size)
	canvas.draw_texture_rect_region(tex, inter, src)


# --------------------------------------------------
# 2. ISOMETRIC HOLOGRAPHIC GALAXY MAP - FLOOR LAYER
# --------------------------------------------------

func _draw_isometric_galaxy_base() -> void:
	var w := _buf_size.x
	var h := _buf_size.y
	var header_h := 16
	var map_clip := Rect2(3.0, float(header_h + 2), float(w - 6), float(h - header_h - 5))

	_base_canvas.draw_rect(Rect2(0, 0, w, h), COL_BG, true)
	_draw_isometric_floor_grid(map_clip)

	var active_seed := _get_active_seed()

	# 1. Isometric Sector Polygons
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
			_draw_safe_polygon(_base_canvas, buf_poly, COL_FOG_FILL)
			_draw_pixel_polygon_outline_clipped(_base_canvas, buf_poly, map_clip, COL_FOG_LINE, 2)
			var c_buf := _world_to_buf(sec["centroid"]).floor()
			if map_clip.grow(-8.0).has_point(c_buf):
				_draw_bresenham_line(_base_canvas, c_buf + Vector2(-4, -2), c_buf + Vector2(4, 2), COL_FOG_HATCH, 1)
				_draw_bresenham_line(_base_canvas, c_buf + Vector2(-4, 2), c_buf + Vector2(4, -2), COL_FOG_HATCH, 1)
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
			fill_col = fill_col.lerp(Color("#2a1e44"), 0.50)

		_draw_safe_polygon(_base_canvas, buf_poly, fill_col)
		if not is_hovered:
			_draw_pixel_polygon_outline_clipped(_base_canvas, buf_poly, map_clip, line_col, 2)

	# 2. Hyperlanes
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
			_draw_pixel_dashed_line_clipped(_base_canvas, pa, pb, map_clip, COL_LANE_DISC, 4, 3, 2)
		else:
			_draw_pixel_dashed_line_clipped(_base_canvas, pa, pb, map_clip, COL_LANE_NEIGHBOR, 2, 4, 2)

	# 3. Concentric Isometric System Rings, Star Anchor Stalks, Planet Orbits & Level-3 Moon Branches
	var star_scale_mult: float = _current_level_size_scale() * holo_star_size_scale
	var show_moons: bool = (_galaxy_zoom_level >= 2)

	for i in range(_sectors.size()):
		var vis: int = _sector_vis[i]
		if vis == VIS_FOG:
			continue

		var sec: Dictionary = _sectors[i]
		var star_world: Vector2 = sec["world_pos"]
		var star_buf := _world_to_buf(star_world).round()
		var max_r_px := UniverseGenerator.SYSTEM_RADIUS * _iso_scale() + 44.0
		if (
			star_buf.x < -max_r_px or star_buf.x > float(w) + max_r_px
			or star_buf.y < 14.0 - max_r_px or star_buf.y > float(h) + max_r_px
		):
			continue

		# 2px symmetric vertical axis stalk anchoring each floating 3D star dead-center on its floor point
		if map_clip.has_point(star_buf):
			var s_diam: float = clampf(
				float(HOLO_STAR_DIAMETER_BASE.get(str(sec["star_type"]), 40.0)) * star_scale_mult,
				12.0,
				160.0
			)
			var s_lift: float = roundf(s_diam * 0.52) + (4.0 if _galaxy_zoom_level >= 1 else 2.0)
			var stalk_col := Color(COL_FRAME_YELLOW, 0.55) if vis == VIS_DISCOVERED else Color(COL_NEIGHBOR_LINE, 0.45)
			_base_canvas.draw_rect(Rect2(star_buf.x - 1.0, star_buf.y - s_lift, 2.0, s_lift + 1.0), stalk_col, true)
			_base_canvas.draw_rect(Rect2(star_buf.x - 2.0, star_buf.y - 1.0, 4.0, 2.0), stalk_col, true)

		if vis == VIS_NEIGHBOR:
			_draw_iso_world_circle(_base_canvas, star_world, 10500.0, 28, map_clip, COL_NEIGHBOR_LINE, true, 2)
			continue

		if _galaxy_zoom_level == 0:
			_draw_iso_world_circle(_base_canvas, star_world, UniverseGenerator.SYSTEM_RADIUS * 0.68, 36, map_clip, COL_ORBIT_RING, false, 2)
			_draw_iso_world_circle(_base_canvas, star_world, UniverseGenerator.SYSTEM_RADIUS * 1.12, 44, map_clip, COL_ORBIT_RING_OUTER, true, 2)
		else:
			_draw_iso_world_circle(
				_base_canvas, star_world, UniverseGenerator.SYSTEM_RADIUS * holo_orbit_scale,
				56, map_clip, COL_ORBIT_RING_OUTER, true, 2
			)

			var sys_layout := _compute_holo_system_layout(sec, show_moons)
			var planets: Array = sys_layout["planets"]
			for pe in planets:
				var pkey: String = str(pe["key"])
				var is_hov: bool = (pkey == _hovered_planet_key)
				var orbit_r: float = float(pe["orbit_r"])
				var f_buf: Vector2 = pe["floor_buf"]
				var lift_px: float = float(pe["lift_px"])

				var ring_col := COL_ORBIT_HOVER if is_hov else COL_ORBIT_RING
				_draw_iso_world_circle(_base_canvas, star_world, orbit_r, 52, map_clip, ring_col, false, 2 if is_hov else 1)

				# 2px symmetric vertical axis stalk anchoring raised 3D planet dead-center on its orbit track
				if map_clip.has_point(f_buf):
					var axis_col := COL_ORBIT_HOVER if is_hov else Color(COL_TEXT_PURPLE, 0.72)
					var top_y := f_buf.y - lift_px
					_base_canvas.draw_rect(Rect2(f_buf.x - 1.0, top_y, 2.0, lift_px + 1.0), axis_col, true)
					if is_hov:
						_base_canvas.draw_rect(Rect2(f_buf.x - 2.0, f_buf.y - 1.0, 4.0, 3.0), COL_ORBIT_HOVER, true)
					else:
						_base_canvas.draw_rect(Rect2(f_buf.x - 2.0, f_buf.y - 1.0, 4.0, 2.0), COL_FRAME, true)

			# Level 3 (CLOSE): Dotted moon branch lines + vertical moon axis stalks
			if show_moons:
				var moons: Array = sys_layout["moons"]
				for me in moons:
					var mf_buf: Vector2 = me["floor_buf"]
					var pf_buf: Vector2 = me["parent_floor_buf"]
					var m_lift: float = float(me["lift_px"])
					_draw_pixel_dashed_line_clipped(_base_canvas, pf_buf, mf_buf, map_clip, COL_MOON_BRANCH, 2, 2, 1)
					if map_clip.has_point(mf_buf):
						var m_axis_col := Color(COL_TEXT_CYAN, 0.75)
						_base_canvas.draw_rect(Rect2(mf_buf.x - 1.0, mf_buf.y - m_lift, 2.0, m_lift + 1.0), m_axis_col, true)
						_base_canvas.draw_rect(Rect2(mf_buf.x - 1.0, mf_buf.y - 1.0, 3.0, 2.0), m_axis_col, true)

			if world_ref != null and world_ref.has_method(&"get_system_pirate_outposts"):
				var sec_outposts: Array = world_ref.call(&"get_system_pirate_outposts", int(sec["system_seed"])) as Array
				var iso_skull_tex: Texture2D = _minimap_marker_cache.get("pirate_outpost", null) as Texture2D
				for op_var: Variant in sec_outposts:
					var op: Dictionary = op_var as Dictionary
					var op_world: Vector2 = star_world + (op["pos"] as Vector2)
					var op_buf: Vector2 = _world_to_buf(op_world).round()
					if map_clip.grow(-2.0).has_point(op_buf):
						_draw_centered_texture_clipped(_base_canvas, iso_skull_tex, op_buf, map_clip)

	# 4. Hovered Sector Glowing Thick Outline (2px)
	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size():
		var h_sec: Dictionary = _sectors[_hover_sector_idx]
		var h_poly := _project_polygon_iso(h_sec.get("sector_polygon", h_sec["curved_polygon"]))
		var pulse := 0.5 + 0.5 * sin(_time * 4.2)
		var h_col := COL_HOVER_A.lerp(COL_HOVER_B, pulse)
		_draw_pixel_polygon_outline_clipped(_base_canvas, h_poly, map_clip, h_col, 2)


func _draw_isometric_floor_grid(clip_rect: Rect2) -> void:
	var step: float = 54000.0
	if _galaxy_zoom_level == 1:
		step = 28000.0
	elif _galaxy_zoom_level >= 2:
		step = 16000.0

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
	while gx <= max_x and count_x < 36:
		var a := _world_to_buf(Vector2(gx, min_y))
		var b := _world_to_buf(Vector2(gx, max_y))
		_draw_pixel_line_clipped(_base_canvas, a, b, clip_rect, COL_ISO_GRID, 2)
		gx += step
		count_x += 1

	var gy := min_y
	var count_y := 0
	while gy <= max_y and count_y < 36:
		var a := _world_to_buf(Vector2(min_x, gy))
		var b := _world_to_buf(Vector2(max_x, gy))
		_draw_pixel_line_clipped(_base_canvas, a, b, clip_rect, COL_ISO_GRID, 2)
		gy += step
		count_y += 1


# --------------------------------------------------
# 3. ISOMETRIC GALAXY MAP - TOP HUD, PINS, PLANET HOVER BADGE & TELEMETRY
# --------------------------------------------------

func _on_hud_draw() -> void:
	if not _galaxy_open:
		return

	var w := _buf_size.x
	var h := _buf_size.y
	var header_h := 16
	var map_clip := Rect2(3.0, float(header_h + 2), float(w - 6), float(h - header_h - 5))
	var active_seed := _get_active_seed()

	if _hover_sector_idx >= 0 and _hover_sector_idx < _sectors.size() and _hovered_planet_key == "":
		var target_sec: Dictionary = _sectors[_hover_sector_idx]
		var vis: int = _sector_vis[_hover_sector_idx]
		if vis != VIS_FOG:
			var m := _get_star_holo_metrics(target_sec)
			var tp: Vector2 = m["floor"]
			var star_c: Vector2 = m["center"]
			var star_top: Vector2 = m["top"]
			var s_diam: float = float(m["diam"])
			var is_active: bool = (int(target_sec["system_seed"]) == active_seed)

			if map_clip.has_point(star_c):
				var reticle_r: float = roundf(s_diam * 0.55) + 4.0 + roundf(sin(_time * 4.5))
				var reticle_col := COL_ACTIVE_LINE if vis == VIS_DISCOVERED else COL_FRAME
				_draw_pixel_corner_brackets(
					_hud_canvas,
					Rect2(star_c.x - reticle_r, star_c.y - reticle_r, reticle_r * 2.0, reticle_r * 2.0),
					4,
					reticle_col,
					2
				)

			if map_clip.grow(-4.0).has_point(star_top):
				var pin_col := COL_ACTIVE_LINE if is_active else COL_TEXT_YELLOW
				var stem_h := 16 if _galaxy_zoom_level >= 1 else 12
				_draw_holo_flag_pin(_hud_canvas, star_top, stem_h, str(target_sec["name"]), pin_col, vis == VIS_DISCOVERED, map_clip)

			if vis == VIS_NEIGHBOR and ship_ref != null:
				var sp := _world_to_buf(ship_ref.global_position).round()
				_draw_marching_pixel_route(_hud_canvas, sp, tp, map_clip)


	if _galaxy_zoom_level >= 1 and _hovered_planet_info.has("draw_pos"):
		var dp: Vector2 = _hovered_planet_info["draw_pos"]
		var diam: float = float(_hovered_planet_info.get("diam", 26.0))
		var label: String = str(_hovered_planet_info.get("label", "PLANET"))
		var br: float = roundf(diam * 0.58) + 4.0
		_draw_pixel_corner_brackets(
			_hud_canvas,
			Rect2(dp.x - br, dp.y - br, br * 2.0, br * 2.0),
			4,
			COL_FRAME_YELLOW,
			2
		)
		var text_w := _measure_pixel_text(label)
		var badge_w := text_w + 10.0
		var badge_h := 11.0
		var bx := clampf(roundf(dp.x - badge_w * 0.5), map_clip.position.x + 4.0, map_clip.end.x - badge_w - 4.0)
		var by := clampf(roundf(dp.y - br - badge_h - 4.0), map_clip.position.y + 4.0, map_clip.end.y - badge_h - 4.0)
		var badge_rect := Rect2(bx, by, badge_w, badge_h)
		_hud_canvas.draw_rect(badge_rect, Color(COL_BG_PANEL, 0.94), true)
		_draw_pixel_rect_outline(_hud_canvas, badge_rect, COL_FRAME_YELLOW, 1)
		_draw_pixel_text(_hud_canvas, Vector2(bx + 5.0, by + 3.0), label, COL_TEXT_MAIN)

	if ship_ref != null:
		var p := _world_to_buf(ship_ref.global_position).round()
		if map_clip.has_point(p):
			_draw_pixel_diamond(_hud_canvas, p, 4, COL_FRAME_YELLOW)
			_hud_canvas.draw_rect(Rect2(p.x, p.y, 1, 1), Color.WHITE, true)
			if int(floorf(_time * 2.5)) % 2 == 0:
				_draw_pixel_diamond(_hud_canvas, p, 7, Color(COL_FRAME, 0.65))

	_hud_canvas.draw_rect(Rect2(2, 2, w - 4, header_h - 2), COL_BG_PANEL, true)
	_hud_canvas.draw_rect(Rect2(2, header_h, w - 4, 2), COL_FRAME_DIM, true)
	_draw_pixel_rect_outline(_hud_canvas, Rect2(0, 0, w, h), COL_FRAME_DIM, 2)
	_draw_pixel_corner_brackets(_hud_canvas, Rect2(0, 0, w, h), 12, COL_FRAME, 2)
	_draw_pixel_corner_brackets(_hud_canvas, Rect2(2, 2, w - 4, h - 4), 5, COL_FRAME_YELLOW, 1)

	var mode_tag := "L1 WIDE // GALAXY"
	if _galaxy_zoom_level == 1:
		mode_tag = "L2 SECTOR // PLANETS"
	elif _galaxy_zoom_level >= 2:
		mode_tag = "L3 CLOSE // PLANETS + MOONS"
	var left_hud := "GALAXY MAP // " + mode_tag
	_draw_pixel_text(_hud_canvas, Vector2(8, 6), left_hud, COL_TEXT_MAIN)

	var disc_count := 0
	var adj_count := 0
	for v in _sector_vis:
		if v == VIS_DISCOVERED:
			disc_count += 1
		elif v == VIS_NEIGHBOR:
			adj_count += 1

	var right_hud := "OK:%d ADJ:%d [V/WHEEL] ZOOM [R] CENTER" % [disc_count, adj_count]
	var left_end := 8.0 + _measure_pixel_text(left_hud) + 10.0
	if float(w) - _measure_pixel_text(right_hud) - 8.0 < left_end:
		right_hud = "OK:%d [V] ZOOM" % disc_count
	_draw_pixel_text(_hud_canvas, Vector2(float(w) - _measure_pixel_text(right_hud) - 8.0, 6), right_hud, COL_TEXT_DIM)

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
	var top_pt := base_pt + Vector2(0.0, -float(stem_h))
	var tag_text := label if is_discovered else "???"
	var text_w := _measure_pixel_text(tag_text)
	var box_w := text_w + 8.0
	var box_h := 9.0

	var box_pos := Vector2(roundf(top_pt.x - box_w * 0.5), roundf(top_pt.y - box_h))
	box_pos.x = clampf(box_pos.x, clip_rect.position.x + 2.0, clip_rect.end.x - box_w - 2.0)
	box_pos.y = clampf(box_pos.y, clip_rect.position.y + 2.0, clip_rect.end.y - box_h - 2.0)

	var stem_top_y := box_pos.y + box_h
	if base_pt.y > stem_top_y:
		canvas.draw_rect(Rect2(base_pt.x, stem_top_y, 2, base_pt.y - stem_top_y), Color(col, 0.78), true)
	canvas.draw_rect(Rect2(base_pt.x - 1, base_pt.y - 1, 3, 3), col, true)

	var box_rect := Rect2(box_pos, Vector2(box_w, box_h))
	canvas.draw_rect(box_rect, Color(COL_BG_PANEL, 0.92), true)
	_draw_pixel_rect_outline(canvas, box_rect, col, 1)
	_draw_pixel_text(canvas, box_pos + Vector2(4, 2), tag_text, COL_TEXT_MAIN if is_discovered else COL_TEXT_YELLOW)


func _draw_marching_pixel_route(canvas: CanvasItem, from_pt: Vector2, to_pt: Vector2, clip_rect: Rect2) -> void:
	var clipped := _clip_segment_to_rect(from_pt, to_pt, clip_rect)
	if clipped.is_empty():
		return
	var a: Vector2 = clipped[0]
	var b: Vector2 = clipped[1]
	var delta := b - a
	var steps := int(maxf(absf(delta.x), absf(delta.y)))
	if steps <= 0:
		return

	var march := int(floorf(_time * 16.0))
	for s in range(steps + 1):
		if ((s - march) % 7 + 7) % 7 >= 4:
			continue
		var t := float(s) / float(steps)
		var pt := a.lerp(b, t).round()
		var col := COL_ROUTE_START.lerp(COL_ROUTE_END, t)
		canvas.draw_rect(Rect2(pt.x, pt.y, 2, 2), col, true)


func _draw_pixel_hover_card(canvas: CanvasItem, sec: Dictionary, vis: int, buf_h: float) -> void:
	var card_w := 142.0
	var card_h := 46.0 if vis == VIS_DISCOVERED else 36.0
	var pos := Vector2(8.0, floorf(buf_h - card_h - 8.0))
	var rect := Rect2(pos, Vector2(card_w, card_h))

	var border_col := COL_FRAME_YELLOW if vis == VIS_DISCOVERED else COL_NEIGHBOR_LINE
	canvas.draw_rect(rect, Color(COL_BG_PANEL, 0.94), true)
	_draw_pixel_rect_outline(canvas, rect, COL_FRAME_DIM, 2)
	_draw_pixel_corner_brackets(canvas, rect, 6, border_col, 2)

	var line_y := pos.y + 5.0
	if vis == VIS_DISCOVERED:
		_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), str(sec["name"]), COL_TEXT_MAIN)
		line_y += 9.0
		var st_label := str(sec["star_type"]).to_upper().replace("_", " ")
		_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), st_label, COL_FRAME_YELLOW)
		line_y += 9.0

		var sys_data := _get_system_data_for_sector(sec)
		var bodies: Array = sys_data.get("bodies", [])
		var planet_count := 0
		for b in bodies:
			if str(b["class"]) == "planet":
				planet_count += 1
		var stats_line := "PLANETS:%d  [CLICK PLANET]" % planet_count
		_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), stats_line, COL_TEXT_PURPLE)
		line_y += 9.0
		if ship_ref != null:
			var d_km := int(roundf(ship_ref.global_position.distance_to(sec["world_pos"]) / 100.0))
			_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), "DIST: %d KU" % d_km, COL_TEXT_DIM)
	else:
		_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), "UNCHARTED SECTOR", COL_FRAME_YELLOW)
		line_y += 9.0
		_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), "STATUS: SENSOR EDGE", COL_TEXT_DIM)
		line_y += 9.0
		if ship_ref != null:
			var d_km := int(roundf(ship_ref.global_position.distance_to(sec["world_pos"]) / 100.0))
			_draw_pixel_text(canvas, Vector2(pos.x + 6, line_y), "DIST: %d KU" % d_km, COL_TEXT_PURPLE)


# --------------------------------------------------
# SAFE POLYGON PROJECTION & THICK PIXEL PRIMITIVES
# --------------------------------------------------

func _project_polygon_iso(world_poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(world_poly.size()):
		var pt := _world_to_buf(world_poly[i]).floor()
		if out.is_empty() or out[out.size() - 1].distance_squared_to(pt) >= 1.5:
			out.append(pt)
	while out.size() >= 2 and out[0].distance_squared_to(out[out.size() - 1]) < 1.5:
		out.remove_at(out.size() - 1)
	return out


func _draw_safe_polygon(canvas: CanvasItem, poly: PackedVector2Array, col: Color) -> void:
	if poly.size() < 3:
		return
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.size() < 3:
		return
	canvas.draw_colored_polygon(poly, col)


func _polygon_intersects_rect(poly: PackedVector2Array, r: Rect2) -> bool:
	var p_min := Vector2(INF, INF)
	var p_max := Vector2(-INF, -INF)
	for p in poly:
		p_min = p_min.min(p)
		p_max = p_max.max(p)
	var bbox := Rect2(p_min, p_max - p_min)
	return bbox.intersects(r)


func _draw_iso_world_circle(
	canvas: CanvasItem,
	world_center: Vector2,
	world_radius: float,
	segments: int,
	clip_rect: Rect2,
	col: Color,
	dashed: bool,
	thickness: int = 1
) -> void:
	var pts: Array[Vector2] = []
	pts.resize(segments)
	for k in range(segments):
		var a := TAU * float(k) / float(segments)
		pts[k] = _world_to_buf(world_center + Vector2(cos(a), sin(a)) * world_radius).round()
	for k in range(segments):
		if dashed and (k % 2 == 1):
			continue
		_draw_pixel_line_clipped(canvas, pts[k], pts[(k + 1) % segments], clip_rect, col, thickness)


func _clip_segment_to_rect(a: Vector2, b: Vector2, r: Rect2) -> Array:
	var x0 := a.x
	var y0 := a.y
	var x1 := b.x
	var y1 := b.y
	var dx := x1 - x0
	var dy := y1 - y0
	var t0 := 0.0
	var t1 := 1.0

	var p_arr := [-dx, dx, -dy, dy]
	var q_arr := [x0 - r.position.x, r.end.x - x0, y0 - r.position.y, r.end.y - y0]

	for i in range(4):
		var p: float = p_arr[i]
		var q: float = q_arr[i]
		if absf(p) < 0.00001:
			if q < 0.0:
				return []
		else:
			var t := q / p
			if p < 0.0:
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


func _draw_pixel_line_clipped(canvas: CanvasItem, a: Vector2, b: Vector2, clip_rect: Rect2, col: Color, thickness: int = 1) -> void:
	var clipped := _clip_segment_to_rect(a, b, clip_rect)
	if clipped.is_empty():
		return
	_draw_bresenham_line(canvas, clipped[0], clipped[1], col, thickness)


func _draw_pixel_polygon_outline_clipped(
	canvas: CanvasItem,
	poly: PackedVector2Array,
	clip_rect: Rect2,
	col: Color,
	thickness: int = 2
) -> void:
	var n := poly.size()
	for i in range(n):
		_draw_pixel_line_clipped(canvas, poly[i], poly[(i + 1) % n], clip_rect, col, thickness)


func _draw_bresenham_line(canvas: CanvasItem, a: Vector2, b: Vector2, col: Color, thickness: int = 1) -> void:
	var x0 := int(roundf(a.x))
	var y0 := int(roundf(a.y))
	var x1 := int(roundf(b.x))
	var y1 := int(roundf(b.y))
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var t := maxi(thickness, 1)

	while true:
		canvas.draw_rect(Rect2(x0, y0, t, t), col, true)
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
	dash_len: int,
	gap_len: int,
	thickness: int = 1
) -> void:
	var clipped := _clip_segment_to_rect(a, b, clip_rect)
	if clipped.is_empty():
		return
	var p0: Vector2 = clipped[0]
	var p1: Vector2 = clipped[1]
	var x0 := int(roundf(p0.x))
	var y0 := int(roundf(p0.y))
	var x1 := int(roundf(p1.x))
	var y1 := int(roundf(p1.y))
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	var period := maxi(dash_len + gap_len, 1)
	var step := 0
	var t := maxi(thickness, 1)

	while true:
		if (step % period) < dash_len:
			canvas.draw_rect(Rect2(x0, y0, t, t), col, true)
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


func _draw_pixel_rect_outline(canvas: CanvasItem, r: Rect2, col: Color, thickness: int = 1) -> void:
	var x := floorf(r.position.x)
	var y := floorf(r.position.y)
	var w := floorf(r.size.x)
	var h := floorf(r.size.y)
	var t := float(maxi(thickness, 1))
	canvas.draw_rect(Rect2(x, y, w, t), col, true)
	canvas.draw_rect(Rect2(x, y + h - t, w, t), col, true)
	canvas.draw_rect(Rect2(x, y, t, h), col, true)
	canvas.draw_rect(Rect2(x + w - t, y, t, h), col, true)


func _draw_pixel_corner_brackets(canvas: CanvasItem, r: Rect2, arm: int, col: Color, thickness: int = 1) -> void:
	var x0 := floorf(r.position.x)
	var y0 := floorf(r.position.y)
	var x1 := floorf(r.position.x + r.size.x - 1.0)
	var y1 := floorf(r.position.y + r.size.y - 1.0)
	var a := float(arm)
	var t := float(maxi(thickness, 1))
	canvas.draw_rect(Rect2(x0, y0, a, t), col, true)
	canvas.draw_rect(Rect2(x0, y0, t, a), col, true)
	canvas.draw_rect(Rect2(x1 - a + 1.0, y0, a, t), col, true)
	canvas.draw_rect(Rect2(x1 - t + 1.0, y0, t, a), col, true)
	canvas.draw_rect(Rect2(x0, y1 - t + 1.0, a, t), col, true)
	canvas.draw_rect(Rect2(x0, y1 - a + 1.0, t, a), col, true)
	canvas.draw_rect(Rect2(x1 - a + 1.0, y1 - t + 1.0, a, t), col, true)
	canvas.draw_rect(Rect2(x1 - t + 1.0, y1 - a + 1.0, t, a), col, true)


func _draw_pixel_dotted_circle(canvas: CanvasItem, center: Vector2, radius: float, dots: int, col: Color) -> void:
	for i in range(dots):
		var a := TAU * float(i) / float(dots)
		var pt := (center + Vector2(cos(a), sin(a)) * radius).round()
		canvas.draw_rect(Rect2(pt.x, pt.y, 1, 1), col, true)


func _draw_pixel_diamond(canvas: CanvasItem, center: Vector2, r: int, col: Color) -> void:
	var cx := int(roundf(center.x))
	var cy := int(roundf(center.y))
	for i in range(r + 1):
		canvas.draw_rect(Rect2(cx + i, cy - r + i, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx - i, cy - r + i, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx + i, cy + r - i, 1, 1), col, true)
		canvas.draw_rect(Rect2(cx - i, cy + r - i, 1, 1), col, true)


func _measure_pixel_text(text: String) -> float:
	if text.is_empty():
		return 0.0
	return float(text.length() * 4 - 1)


func _draw_pixel_text(canvas: CanvasItem, pos: Vector2, text: String, col: Color) -> void:
	var upper := text.to_upper()
	var cx := int(roundf(pos.x))
	var cy := int(roundf(pos.y))
	for i in range(upper.length()):
		var ch := upper.substr(i, 1)
		var rows: Array = GLYPHS_3X5.get(ch, GLYPHS_3X5[" "])
		for r in range(5):
			var bits: int = int(rows[r])
			if bits & 4:
				canvas.draw_rect(Rect2(cx, cy + r, 1, 1), col, true)
			if bits & 2:
				canvas.draw_rect(Rect2(cx + 1, cy + r, 1, 1), col, true)
			if bits & 1:
				canvas.draw_rect(Rect2(cx + 2, cy + r, 1, 1), col, true)
		cx += 4
