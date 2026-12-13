extends Node

# =====================================================================
#  WORLD SCALE  -  the single source of truth. Everything is in WORLD UNITS.
# =====================================================================
const BODY_UNIT: float = 200.0

# Furthest anything inside one star system may be from its center.
const SYSTEM_RADIUS: float = 30000.0

# Minimum distance between neighboring sector centers (> 1.66 * SYSTEM_RADIUS -> zero system overlap).
const SECTOR_MIN_SEP: float = 50000.0

enum GalaxyStructure {
	AUTO,
	SPIRAL_THREE_ARMED,
	TWIN_ARMED,
	BARRED_SPIRAL,
	FOUR_ARMED,
	RING_HALO,
}

const STRUCTURE_NAMES := {
	GalaxyStructure.SPIRAL_THREE_ARMED: "THREE-ARMED SPIRAL",
	GalaxyStructure.TWIN_ARMED: "TWIN-ARMED SPIRAL",
	GalaxyStructure.BARRED_SPIRAL: "BARRED SPIRAL",
	GalaxyStructure.FOUR_ARMED: "FOUR-ARMED PINWHEEL",
	GalaxyStructure.RING_HALO: "RING HALO",
}

const SECTOR_PREFIXES: PackedStringArray = [
	"VELA", "CYGNUS", "LYRA", "KESTREL", "ORION", "DRACO", "AQUILA", "CORVUS",
	"HYDRA", "CARINA", "PYXIS", "FORNAX", "CETUS", "VOLANS", "ARA", "NORMA",
	"SERPENS", "VULPEC", "TUCANA", "PAVO", "INDUS", "MUSCA", "APUS", "CRUX",
]

# =====================================================================
#  GLOBAL, CATEGORY & PER-TYPE RENDER + SCALING CONTROLS
#  NOTE: Shader pixel resolution (resolution_px) is completely
#  independent of world_scale and visual_scale.
# =====================================================================

@export_group("Global Celestial Controls")
@export_range(50.0, 2400.0, 10.0) var body_unit: float = BODY_UNIT
@export_range(0.05, 5.0, 0.05) var global_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var global_visual_scale: float = 1.0
@export_range(0.1, 4.0, 0.05) var global_resolution_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var global_anim_speed: float = 1.0
@export var global_dither_enabled: bool = true

@export_group("Category Controls")
@export_subgroup("Stars")
@export var stars_render: bool = true
@export_range(0.05, 5.0, 0.05) var stars_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var stars_visual_scale: float = 1.0
@export_range(0.1, 4.0, 0.05) var stars_resolution_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var stars_anim_speed: float = 1.0
@export var stars_z_index: int = -4

@export_subgroup("Black Holes")
@export var black_holes_render: bool = true
@export_range(0.05, 5.0, 0.05) var black_holes_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var black_holes_visual_scale: float = 1.0
@export_range(0.1, 4.0, 0.05) var black_holes_resolution_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var black_holes_anim_speed: float = 1.0
@export var black_holes_z_index: int = -5

@export_subgroup("Planets")
@export var planets_render: bool = true
@export_range(0.05, 5.0, 0.05) var planets_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var planets_visual_scale: float = 1.0
@export_range(0.1, 4.0, 0.05) var planets_resolution_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var planets_anim_speed: float = 1.0
@export var planets_z_index: int = -3

@export_subgroup("Moons")
@export var moons_render: bool = true
@export_range(0.05, 5.0, 0.05) var moons_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var moons_visual_scale: float = 1.0
@export_range(0.1, 4.0, 0.05) var moons_resolution_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var moons_anim_speed: float = 1.0
@export var moons_z_index: int = -2

@export_group("Stars (Per Type)")
@export_subgroup("Yellow Star")
@export var yellow_star_render: bool = true
@export_range(0.05, 5.0, 0.05) var yellow_star_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var yellow_star_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var yellow_star_resolution_px: float = 520.0
@export_range(0.1, 3.0, 0.05) var yellow_star_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var yellow_star_anim_speed: float = 1.0
@export var yellow_star_dither: bool = true

@export_subgroup("Red Dwarf")
@export var red_dwarf_render: bool = true
@export_range(0.05, 5.0, 0.05) var red_dwarf_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var red_dwarf_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var red_dwarf_resolution_px: float = 440.0
@export_range(0.1, 3.0, 0.05) var red_dwarf_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var red_dwarf_anim_speed: float = 1.0
@export var red_dwarf_dither: bool = true

@export_subgroup("Neutron Star")
@export var neutron_star_render: bool = true
@export_range(0.05, 5.0, 0.05) var neutron_star_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var neutron_star_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var neutron_star_resolution_px: float = 340.0
@export_range(0.1, 3.0, 0.05) var neutron_star_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var neutron_star_anim_speed: float = 1.0
@export var neutron_star_dither: bool = true

@export_group("Black Holes (Per Type)")
@export_subgroup("Black Hole")
@export var black_hole_render: bool = true
@export_range(0.05, 5.0, 0.05) var black_hole_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var black_hole_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var black_hole_resolution_px: float = 450.0
@export_range(0.1, 3.0, 0.05) var black_hole_disk_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var black_hole_anim_speed: float = 1.0
@export var black_hole_dither: bool = true

@export_subgroup("Supermassive Black Hole (Galactic Core)")
@export var supermassive_black_hole_render: bool = true
@export_range(0.05, 5.0, 0.05) var supermassive_black_hole_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var supermassive_black_hole_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var supermassive_black_hole_resolution_px: float = 2100.0
@export_range(0.1, 3.0, 0.05) var supermassive_black_hole_disk_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var supermassive_black_hole_anim_speed: float = 1.0
@export var supermassive_black_hole_dither: bool = true

@export_group("Planets (Per Type)")
@export_subgroup("Mercury-Like")
@export var mercury_like_render: bool = true
@export_range(0.05, 5.0, 0.05) var mercury_like_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var mercury_like_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var mercury_like_resolution_px: float = 172.0
@export_range(0.0, 5.0, 0.05) var mercury_like_anim_speed: float = 1.0
@export var mercury_like_dither: bool = true

@export_subgroup("Lava")
@export var lava_render: bool = true
@export_range(0.05, 5.0, 0.05) var lava_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var lava_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var lava_resolution_px: float = 346.0
@export_range(0.0, 5.0, 0.05) var lava_anim_speed: float = 1.0
@export var lava_dither: bool = true

@export_subgroup("Desert")
@export var desert_render: bool = true
@export_range(0.05, 5.0, 0.05) var desert_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var desert_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var desert_resolution_px: float = 346.0
@export_range(0.0, 5.0, 0.05) var desert_anim_speed: float = 1.0
@export var desert_dither: bool = true

@export_subgroup("Earth-Like")
@export var earth_like_render: bool = true
@export_range(0.05, 5.0, 0.05) var earth_like_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var earth_like_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var earth_like_resolution_px: float = 346.0
@export_range(0.0, 5.0, 0.05) var earth_like_anim_speed: float = 1.0
@export var earth_like_dither: bool = true

@export_subgroup("Ice")
@export var ice_render: bool = true
@export_range(0.05, 5.0, 0.05) var ice_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var ice_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var ice_resolution_px: float = 346.0
@export_range(0.0, 5.0, 0.05) var ice_anim_speed: float = 1.0
@export var ice_dither: bool = true

@export_subgroup("Gas Giant")
@export var gas_giant_render: bool = true
@export_range(0.05, 5.0, 0.05) var gas_giant_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var gas_giant_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var gas_giant_resolution_px: float = 690.0
@export_range(0.0, 5.0, 0.05) var gas_giant_anim_speed: float = 1.0
@export var gas_giant_dither: bool = true

@export_group("Moons & Structures")
@export_subgroup("Moon")
@export var moon_render: bool = true
@export_range(0.05, 5.0, 0.05) var moon_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var moon_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var moon_resolution_px: float = 172.0
@export_range(0.0, 5.0, 0.05) var moon_anim_speed: float = 1.0
@export var moon_dither: bool = true

@export_subgroup("Jump Gate")
@export var jump_gate_render: bool = true
@export_range(0.05, 5.0, 0.05) var jump_gate_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var jump_gate_visual_scale: float = 1.0

# =====================================================================
#  FIXED PER-TYPE PLANET & MOON CONSTELLATION SPACING (WORLD UNITS)
#  Planets are spaced relative to one another by body type, not host star.
# =====================================================================
const PLANET_SPACING := {
	"mercury_like": 3600.0,
	"lava": 4400.0,
	"desert": 4400.0,
	"earth_like": 4800.0,
	"ice": 4600.0,
	"gas_giant": 6400.0,
	"moon": 2200.0,
}

const MOON_PLANET_GAP := {
	"mercury_like": 2100.0,
	"lava": 2200.0,
	"desert": 2200.0,
	"earth_like": 2400.0,
	"ice": 2300.0,
	"gas_giant": 2900.0,
}
const MOON_BRANCH_SPACING: float = 1900.0

# Galaxy map concentric display ring spacing (used by isometric galaxy map only)
const FIRST_ORBIT_GAP: float = 3400.0

# ---- Harmonized astronomical palette for blips / minimap ----
const COLOR_VOID := Color("#05090f")
const COLOR_RED_DWARF := Color("#e86343")
const COLOR_NEUTRON_STAR := Color("#78d8ff")
const COLOR_YELLOW_STAR := Color("#f5c754")
const COLOR_BLACK_HOLE := Color("#e88c48")
const COLOR_SUPERMASSIVE_BLACK_HOLE := Color("#f29c4b")
const COLOR_JUMP_GATE := Color("#4ee8c8")
const COLOR_EARTH_LIKE := Color("#48b896")
const COLOR_MERCURY_LIKE := Color("#c4b68c")
const COLOR_MOON := Color("#9aa4b2")
const COLOR_LAVA := Color("#b8422e")
const COLOR_DESERT := Color("#d89a56")
const COLOR_ICE := Color("#88d4ee")
const COLOR_GAS_GIANT := Color("#8e5cb8")
const COLOR_ASTEROID_CLUSTER := Color("#f4b044")

# ---- Fixed render diameter (world units) per celestial body type ----
# Planets and moons are +15% larger than the original BODY_SIZE * 200 values.
# Background host stars are sized near/around Earth-like planets (460 px).
const FIXED_BODY_DIAMETER := {
	"yellow_star": 520.0,             # Slightly larger than earth_like (460)
	"red_dwarf": 440.0,               # Close to / slightly smaller than earth_like
	"neutron_star": 340.0,            # Smaller than earth_like
	"black_hole": 600.0,
	"supermassive_black_hole": 2800.0,
	"jump_gate": 1000.0,
	"mercury_like": 230.0,            # 200 * 1.15
	"lava": 460.0,                    # 400 * 1.15
	"desert": 460.0,                  # 400 * 1.15
	"earth_like": 460.0,              # 400 * 1.15
	"ice": 460.0,                     # 400 * 1.15
	"gas_giant": 920.0,               # 800 * 1.15
	"moon": 230.0,                    # 200 * 1.15
}

# Kept for backwards compatibility with any external script referencing BODY_SIZE
const BODY_SIZE := {
	"yellow_star": 2.6,
	"red_dwarf": 2.2,
	"neutron_star": 1.7,
	"black_hole": 3.0,
	"supermassive_black_hole": 14.0,
	"jump_gate": 5.0,
	"lava": 2.3,
	"mercury_like": 1.15,
	"desert": 2.3,
	"earth_like": 2.3,
	"ice": 2.3,
	"gas_giant": 4.6,
	"moon": 1.15,
}

# Max outer shader layer multiplier per body type (used for pop-free streaming bounds)
const BODY_MAX_LAYER_SCALE := {
	"yellow_star": 2.0,
	"red_dwarf": 2.0,
	"neutron_star": 2.0,
	"black_hole": 3.0,
	"supermassive_black_hole": 3.0,
}

const BODY_COLOR := {
	"yellow_star": COLOR_YELLOW_STAR,
	"red_dwarf": COLOR_RED_DWARF,
	"neutron_star": COLOR_NEUTRON_STAR,
	"black_hole": COLOR_BLACK_HOLE,
	"supermassive_black_hole": COLOR_SUPERMASSIVE_BLACK_HOLE,
	"jump_gate": COLOR_JUMP_GATE,
	"lava": COLOR_LAVA,
	"mercury_like": COLOR_MERCURY_LIKE,
	"desert": COLOR_DESERT,
	"earth_like": COLOR_EARTH_LIKE,
	"ice": COLOR_ICE,
	"gas_giant": COLOR_GAS_GIANT,
	"moon": COLOR_MOON,
}

const COLD_ZONE_WIDTH: float = 0.24
const STAR_PROFILES := {
	"red_dwarf":    {"lava_max": 0.224, "hab_min": 0.269, "hab_max": 0.483},
	"yellow_star":  {"lava_max": 0.259, "hab_min": 0.345, "hab_max": 0.603},
	"neutron_star": {"lava_max": 0.320, "hab_min": 0.420, "hab_max": 0.560},
}

var master_seed: int = 0
var _runtime_overrides: Dictionary = {}


func set_universe_seed(new_seed: int) -> void:
	master_seed = new_seed


func get_galaxy_seed(galaxy_index: int) -> int:
	return hash([master_seed, "galaxy", galaxy_index])


func get_orbit_body_seed(system_seed: int, body_index: int) -> int:
	return hash([system_seed, "orbit_body", body_index])


func get_planet_spacing(body_type: String) -> float:
	return float(PLANET_SPACING.get(body_type, 4400.0))


func get_pair_planet_spacing(type_a: String, type_b: String) -> float:
	return (get_planet_spacing(type_a) + get_planet_spacing(type_b)) * 0.5


func get_moon_spacing(parent_type: String) -> float:
	return float(MOON_PLANET_GAP.get(parent_type, 2200.0))


# --------------------------------------------------
# CELESTIAL RENDER & SCALING CONFIG API (CACHED)
# --------------------------------------------------

var _diameter_cache: Dictionary = {}
var _render_config_cache: Dictionary = {}
var _visual_extent_cache: Dictionary = {}


func invalidate_body_config_cache() -> void:
	_diameter_cache.clear()
	_render_config_cache.clear()
	_visual_extent_cache.clear()


func set_body_override(body_type: String, overrides: Dictionary) -> void:
	if not _runtime_overrides.has(body_type):
		_runtime_overrides[body_type] = {}
	(_runtime_overrides[body_type] as Dictionary).merge(overrides, true)
	invalidate_body_config_cache()


func clear_body_overrides(body_type: String = "") -> void:
	if body_type == "":
		_runtime_overrides.clear()
	else:
		_runtime_overrides.erase(body_type)
	invalidate_body_config_cache()


func get_body_world_diameter(body_type: String) -> float:
	if _diameter_cache.has(body_type):
		return float(_diameter_cache[body_type])
	var fixed_px: float = float(FIXED_BODY_DIAMETER.get(body_type, 460.0))
	var cat := _get_category_controls(body_type)
	var per := _get_type_controls(body_type)
	var world_scale: float = (
		maxf(global_world_scale, 0.05)
		* maxf(float(cat["world_scale"]), 0.05)
		* maxf(float(per["world_scale"]), 0.05)
	)
	var result := maxf(fixed_px * world_scale, 32.0)
	_diameter_cache[body_type] = result
	return result


func get_body_render_config(body_type: String) -> Dictionary:
	if _render_config_cache.has(body_type):
		return (_render_config_cache[body_type] as Dictionary).duplicate()
	var cat := _get_category_controls(body_type)
	var per := _get_type_controls(body_type)

	# Resolution is strictly independent of world_scale and visual_scale.
	var resolution_px: float = maxf(
		float(per["resolution_px"])
		* maxf(float(cat["resolution_scale"]), 0.05)
		* maxf(global_resolution_scale, 0.05),
		16.0
	)
	var visual_scale: float = (
		maxf(global_visual_scale, 0.05)
		* maxf(float(cat["visual_scale"]), 0.05)
		* maxf(float(per["visual_scale"]), 0.05)
	)
	var anim_speed: float = (
		maxf(global_anim_speed, 0.0)
		* maxf(float(cat["anim_speed"]), 0.0)
		* maxf(float(per["anim_speed"]), 0.0)
	)

	var cfg := {
		"render_enabled": bool(cat["render"]) and bool(per["render"]),
		"resolution_px": resolution_px,
		"visual_scale": visual_scale,
		"anim_speed": anim_speed,
		"dither_enabled": global_dither_enabled and bool(per["dither"]),
		"effect_layer_scale": maxf(float(per["effect_layer_scale"]), 0.1),
		"z_index": int(cat["z_index"]),
	}

	if _runtime_overrides.has(body_type):
		cfg.merge(_runtime_overrides[body_type], true)

	_render_config_cache[body_type] = cfg
	return cfg.duplicate()


func get_body_visual_extent_radius(body_type: String) -> float:
	if _visual_extent_cache.has(body_type):
		return float(_visual_extent_cache[body_type])
	var cfg := get_body_render_config(body_type)
	var base_r: float = get_body_world_diameter(body_type) * 0.5
	var vis_scale: float = maxf(float(cfg["visual_scale"]), 0.05)
	var max_layer: float = float(BODY_MAX_LAYER_SCALE.get(body_type, 1.0))
	if max_layer > 1.0:
		max_layer *= maxf(float(cfg["effect_layer_scale"]), 0.1)
	var result := base_r * vis_scale * maxf(1.0, max_layer)
	_visual_extent_cache[body_type] = result
	return result


func get_settings_fingerprint() -> int:
	return hash([
		body_unit, global_world_scale, global_visual_scale, global_resolution_scale, global_anim_speed, global_dither_enabled,
		stars_render, stars_world_scale, stars_visual_scale, stars_resolution_scale, stars_anim_speed, stars_z_index,
		black_holes_render, black_holes_world_scale, black_holes_visual_scale, black_holes_resolution_scale, black_holes_anim_speed, black_holes_z_index,
		planets_render, planets_world_scale, planets_visual_scale, planets_resolution_scale, planets_anim_speed, planets_z_index,
		moons_render, moons_world_scale, moons_visual_scale, moons_resolution_scale, moons_anim_speed, moons_z_index,
		yellow_star_render, yellow_star_world_scale, yellow_star_visual_scale, yellow_star_resolution_px, yellow_star_effect_scale, yellow_star_anim_speed, yellow_star_dither,
		red_dwarf_render, red_dwarf_world_scale, red_dwarf_visual_scale, red_dwarf_resolution_px, red_dwarf_effect_scale, red_dwarf_anim_speed, red_dwarf_dither,
		neutron_star_render, neutron_star_world_scale, neutron_star_visual_scale, neutron_star_resolution_px, neutron_star_effect_scale, neutron_star_anim_speed, neutron_star_dither,
		black_hole_render, black_hole_world_scale, black_hole_visual_scale, black_hole_resolution_px, black_hole_disk_scale, black_hole_anim_speed, black_hole_dither,
		supermassive_black_hole_render, supermassive_black_hole_world_scale, supermassive_black_hole_visual_scale, supermassive_black_hole_resolution_px, supermassive_black_hole_disk_scale, supermassive_black_hole_anim_speed, supermassive_black_hole_dither,
		mercury_like_render, mercury_like_world_scale, mercury_like_visual_scale, mercury_like_resolution_px, mercury_like_anim_speed, mercury_like_dither,
		lava_render, lava_world_scale, lava_visual_scale, lava_resolution_px, lava_anim_speed, lava_dither,
		desert_render, desert_world_scale, desert_visual_scale, desert_resolution_px, desert_anim_speed, desert_dither,
		earth_like_render, earth_like_world_scale, earth_like_visual_scale, earth_like_resolution_px, earth_like_anim_speed, earth_like_dither,
		ice_render, ice_world_scale, ice_visual_scale, ice_resolution_px, ice_anim_speed, ice_dither,
		gas_giant_render, gas_giant_world_scale, gas_giant_visual_scale, gas_giant_resolution_px, gas_giant_anim_speed, gas_giant_dither,
		moon_render, moon_world_scale, moon_visual_scale, moon_resolution_px, moon_anim_speed, moon_dither,
		jump_gate_render, jump_gate_world_scale, jump_gate_visual_scale,
		_runtime_overrides,
	])


func _get_category_controls(body_type: String) -> Dictionary:
	match body_type:
		"yellow_star", "red_dwarf", "neutron_star":
			return {
				"render": stars_render,
				"world_scale": stars_world_scale,
				"visual_scale": stars_visual_scale,
				"resolution_scale": stars_resolution_scale,
				"anim_speed": stars_anim_speed,
				"z_index": stars_z_index,
			}
		"black_hole", "supermassive_black_hole":
			return {
				"render": black_holes_render,
				"world_scale": black_holes_world_scale,
				"visual_scale": black_holes_visual_scale,
				"resolution_scale": black_holes_resolution_scale,
				"anim_speed": black_holes_anim_speed,
				"z_index": black_holes_z_index,
			}
		"moon":
			return {
				"render": moons_render,
				"world_scale": moons_world_scale,
				"visual_scale": moons_visual_scale,
				"resolution_scale": moons_resolution_scale,
				"anim_speed": moons_anim_speed,
				"z_index": moons_z_index,
			}
		"jump_gate":
			return {
				"render": true,
				"world_scale": 1.0,
				"visual_scale": 1.0,
				"resolution_scale": 1.0,
				"anim_speed": 1.0,
				"z_index": -6,
			}
		_:
			return {
				"render": planets_render,
				"world_scale": planets_world_scale,
				"visual_scale": planets_visual_scale,
				"resolution_scale": planets_resolution_scale,
				"anim_speed": planets_anim_speed,
				"z_index": planets_z_index,
			}


func _get_type_controls(body_type: String) -> Dictionary:
	match body_type:
		"yellow_star":
			return {
				"render": yellow_star_render,
				"world_scale": yellow_star_world_scale,
				"visual_scale": yellow_star_visual_scale,
				"resolution_px": yellow_star_resolution_px,
				"effect_layer_scale": yellow_star_effect_scale,
				"anim_speed": yellow_star_anim_speed,
				"dither": yellow_star_dither,
			}
		"red_dwarf":
			return {
				"render": red_dwarf_render,
				"world_scale": red_dwarf_world_scale,
				"visual_scale": red_dwarf_visual_scale,
				"resolution_px": red_dwarf_resolution_px,
				"effect_layer_scale": red_dwarf_effect_scale,
				"anim_speed": red_dwarf_anim_speed,
				"dither": red_dwarf_dither,
			}
		"neutron_star":
			return {
				"render": neutron_star_render,
				"world_scale": neutron_star_world_scale,
				"visual_scale": neutron_star_visual_scale,
				"resolution_px": neutron_star_resolution_px,
				"effect_layer_scale": neutron_star_effect_scale,
				"anim_speed": neutron_star_anim_speed,
				"dither": neutron_star_dither,
			}
		"black_hole":
			return {
				"render": black_hole_render,
				"world_scale": black_hole_world_scale,
				"visual_scale": black_hole_visual_scale,
				"resolution_px": black_hole_resolution_px,
				"effect_layer_scale": black_hole_disk_scale,
				"anim_speed": black_hole_anim_speed,
				"dither": black_hole_dither,
			}
		"supermassive_black_hole":
			return {
				"render": supermassive_black_hole_render,
				"world_scale": supermassive_black_hole_world_scale,
				"visual_scale": supermassive_black_hole_visual_scale,
				"resolution_px": supermassive_black_hole_resolution_px,
				"effect_layer_scale": supermassive_black_hole_disk_scale,
				"anim_speed": supermassive_black_hole_anim_speed,
				"dither": supermassive_black_hole_dither,
			}
		"mercury_like":
			return {
				"render": mercury_like_render,
				"world_scale": mercury_like_world_scale,
				"visual_scale": mercury_like_visual_scale,
				"resolution_px": mercury_like_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": mercury_like_anim_speed,
				"dither": mercury_like_dither,
			}
		"lava":
			return {
				"render": lava_render,
				"world_scale": lava_world_scale,
				"visual_scale": lava_visual_scale,
				"resolution_px": lava_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": lava_anim_speed,
				"dither": lava_dither,
			}
		"desert":
			return {
				"render": desert_render,
				"world_scale": desert_world_scale,
				"visual_scale": desert_visual_scale,
				"resolution_px": desert_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": desert_anim_speed,
				"dither": desert_dither,
			}
		"earth_like":
			return {
				"render": earth_like_render,
				"world_scale": earth_like_world_scale,
				"visual_scale": earth_like_visual_scale,
				"resolution_px": earth_like_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": earth_like_anim_speed,
				"dither": earth_like_dither,
			}
		"ice":
			return {
				"render": ice_render,
				"world_scale": ice_world_scale,
				"visual_scale": ice_visual_scale,
				"resolution_px": ice_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": ice_anim_speed,
				"dither": ice_dither,
			}
		"gas_giant":
			return {
				"render": gas_giant_render,
				"world_scale": gas_giant_world_scale,
				"visual_scale": gas_giant_visual_scale,
				"resolution_px": gas_giant_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": gas_giant_anim_speed,
				"dither": gas_giant_dither,
			}
		"moon":
			return {
				"render": moon_render,
				"world_scale": moon_world_scale,
				"visual_scale": moon_visual_scale,
				"resolution_px": moon_resolution_px,
				"effect_layer_scale": 1.0,
				"anim_speed": moon_anim_speed,
				"dither": moon_dither,
			}
		"jump_gate":
			return {
				"render": jump_gate_render,
				"world_scale": jump_gate_world_scale,
				"visual_scale": jump_gate_visual_scale,
				"resolution_px": 256.0,
				"effect_layer_scale": 1.0,
				"anim_speed": 1.0,
				"dither": false,
			}
		_:
			return {
				"render": true,
				"world_scale": 1.0,
				"visual_scale": 1.0,
				"resolution_px": 300.0,
				"effect_layer_scale": 1.0,
				"anim_speed": 1.0,
				"dither": true,
			}


# --------------------------------------------------
# STATIC CONSTELLATION STAR SYSTEM GENERATOR
# - Host star sits in the background at Vector2.ZERO (excluded from planet chain).
# - Planets form one unbranched chain spaced by fixed per-type orbital spacing,
#   re-centered around Vector2.ZERO.
# - Moons are static nodes attached directly to their parent planet or chained
#   in moon-only branches (no planet is ever inside a branch).
# --------------------------------------------------

func generate_system_data(system_seed: int, system_type: String = "yellow_star_system") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = system_seed

	var bodies: Array[Dictionary] = []
	var constellation_edges: Array[Vector2i] = []
	var asteroid_clusters: Array[Dictionary] = []

	match system_type:
		"black_hole_system":
			_build_black_hole_system(rng, bodies, constellation_edges, system_seed)
		"jump_gate":
			_add_body(bodies, "jump_gate", system_seed, -1, Vector2.ZERO)
		"red_dwarf_system":
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, "red_dwarf")
		"neutron_star_system":
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, "neutron_star")
		_:
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, "yellow_star")

	var positions := get_body_positions(bodies)
	return {
		"bodies": bodies,
		"positions": positions,
		"constellation_edges": constellation_edges,
		"asteroid_clusters": asteroid_clusters,
		"system_type": system_type,
		"radius": SYSTEM_RADIUS,
	}


# Static positions: planets and moons do not orbit (t is ignored for compatibility).
func get_body_positions(bodies: Array, _t: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(bodies.size())
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		if b.has("pos"):
			out[i] = b["pos"]
			continue
		var parent: int = int(b["parent"])
		if parent < 0:
			out[i] = Vector2.ZERO
		else:
			var angle: float = float(b["orbit_phase"])
			out[i] = out[parent] + Vector2(cos(angle), sin(angle)) * float(b["orbit_radius"])
	return out


func _build_planetary_system(
	rng: RandomNumberGenerator,
	bodies: Array[Dictionary],
	constellation_edges: Array[Vector2i],
	asteroid_clusters: Array[Dictionary],
	system_seed: int,
	star_type: String
) -> void:
	# Index 0 is the background parallax host star at the constellation center (Vector2.ZERO).
	# It is intentionally NOT part of constellation_edges or foreground planet collisions.
	var star_index := _add_body(
		bodies,
		star_type,
		system_seed,
		-1,
		Vector2.ZERO,
		0.0,
		0.0,
		{"is_background_star": true}
	)

	var profile: Dictionary = STAR_PROFILES.get(star_type, STAR_PROFILES["yellow_star"])
	var life_left := 0
	if star_type == "red_dwarf" and rng.randf() < 0.7:
		life_left = rng.randi_range(1, 2)

	var planet_count := rng.randi_range(5, 9)

	# 1. Pick planet types along the chain (middle of chain = hotter/closer to center star)
	var planned_types: Array[String] = []
	var mid_idx := float(planet_count - 1) * 0.5
	var max_span := maxf(mid_idx, 1.0)
	for i in range(planet_count):
		var dist_frac: float = clampf(absf(float(i) - mid_idx) / max_span, 0.05, 0.98)
		var p_type := _pick_planet_type(rng, dist_frac, profile, life_left, star_type)
		if p_type == "earth_like":
			life_left -= 1
		planned_types.append(p_type)

	# 2. Build a single unbranched planet chain using fixed per-type spacing between neighbors
	var raw_positions: Array[Vector2] = []
	var cursor := Vector2.ZERO
	var heading := rng.randf() * TAU
	var turn_sign := 1.0 if rng.randf() < 0.5 else -1.0

	for i in range(planned_types.size()):
		if i == 0:
			raw_positions.append(cursor)
			continue

		var prev_type := planned_types[i - 1]
		var curr_type := planned_types[i]
		var step_dist := get_pair_planet_spacing(prev_type, curr_type)

		var best_pos := cursor + Vector2.from_angle(heading) * step_dist
		var best_heading := heading
		var best_clearance := -1.0

		for attempt in range(16):
			var spread: float = rng.randf_range(0.28, 0.92)
			if attempt == 0 and rng.randf() < 0.35:
				turn_sign = -turn_sign
			var cand_heading: float = heading + (turn_sign if attempt % 2 == 0 else -turn_sign) * spread
			var cand_pos: Vector2 = cursor + Vector2.from_angle(cand_heading) * step_dist

			var min_clear := INF
			for j in range(raw_positions.size() - 1):
				var req := get_pair_planet_spacing(planned_types[j], curr_type) * 0.88
				min_clear = minf(min_clear, cand_pos.distance_to(raw_positions[j]) - req)

			if min_clear >= 0.0:
				best_pos = cand_pos
				best_heading = cand_heading
				best_clearance = min_clear
				break
			elif min_clear > best_clearance:
				best_clearance = min_clear
				best_pos = cand_pos
				best_heading = cand_heading

		cursor = best_pos
		heading = best_heading
		raw_positions.append(cursor)

	if raw_positions.is_empty():
		return

	# 3. Re-center the planet constellation so its center sits at Vector2.ZERO (background star center)
	var min_pt := raw_positions[0]
	var max_pt := raw_positions[0]
	for p in raw_positions:
		min_pt = min_pt.min(p)
		max_pt = max_pt.max(p)
	var const_center := (min_pt + max_pt) * 0.5

	var planet_positions: Array[Vector2] = []
	for p in raw_positions:
		planet_positions.append(p - const_center)

	# Compute clean, distinct concentric radii for the isometric galaxy map view
	var order: Array[int] = []
	for i in range(planet_positions.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return planet_positions[a].length_squared() < planet_positions[b].length_squared()
	)
	var galaxy_orbit_radii: Array[float] = []
	galaxy_orbit_radii.resize(planet_positions.size())
	var ring_step: float = minf(
		(SYSTEM_RADIUS * 0.90 - FIRST_ORBIT_GAP) / maxf(float(planet_positions.size()), 1.0),
		3400.0
	)
	for rank in range(order.size()):
		galaxy_orbit_radii[order[rank]] = FIRST_ORBIT_GAP + float(rank) * ring_step

	# 4. Register planets and connect the unbranched planet-to-planet constellation chain
	var planet_indices: Array[int] = []
	var all_occupied_positions: Array[Vector2] = planet_positions.duplicate()

	for i in range(planned_types.size()):
		var p_type := planned_types[i]
		var p_pos := planet_positions[i]
		var p_angle := p_pos.angle() if p_pos.length_squared() > 1.0 else (rng.randf() * TAU)
		var has_ring := (p_type == "gas_giant")

		var planet_index := _add_body(
			bodies,
			p_type,
			system_seed,
			star_index,
			p_pos,
			galaxy_orbit_radii[i],
			p_angle,
			{"has_ring": has_ring}
		)
		planet_indices.append(planet_index)

		if i > 0:
			_add_constellation_edge(bodies, constellation_edges, planet_indices[i - 1], planet_index)

	# 5. Add static moons as direct nodes or moon-only branches (never planets in a branch)
	for i in range(planet_indices.size()):
		var planet_index := planet_indices[i]
		var p_type := planned_types[i]
		var p_pos := planet_positions[i]
		var p_radius := _body_diameter(p_type) * 0.5

		var moon_count := 0
		match p_type:
			"gas_giant": moon_count = rng.randi_range(1, 3)
			"earth_like": moon_count = rng.randi_range(0, 2)
			"ice", "desert": moon_count = rng.randi_range(0, 1)

		var moon_angles: Array[float] = []
		var prev_moon_idx := -1
		var prev_moon_pos := p_pos
		var branch_dir_angle := rng.randf() * TAU

		for m in range(moon_count):
			# First moon always connects to the planet; additional moons either branch off
			# the previous moon (moon-only branch chain) or attach directly to the planet.
			var chain_off_moon: bool = (prev_moon_idx >= 0) and (rng.randf() < 0.65)
			var anchor_idx: int = prev_moon_idx if chain_off_moon else planet_index
			var anchor_pos: Vector2 = prev_moon_pos if chain_off_moon else p_pos
			var m_dist: float = MOON_BRANCH_SPACING if chain_off_moon else get_moon_spacing(p_type)

			var chosen_ang := _pick_clear_moon_angle(
				rng,
				anchor_pos,
				m_dist,
				branch_dir_angle if chain_off_moon else rng.randf() * TAU,
				chain_off_moon,
				all_occupied_positions
			)
			var m_pos := anchor_pos + Vector2.from_angle(chosen_ang) * m_dist
			all_occupied_positions.append(m_pos)

			if not chain_off_moon:
				moon_angles.append(chosen_ang)
			branch_dir_angle = chosen_ang

			var moon_idx := _add_body(
				bodies,
				"moon",
				system_seed,
				anchor_idx,
				m_pos,
				m_dist,
				chosen_ang,
				{
					"has_ring": false,
					"is_moon_branch": true,
					"host_planet": planet_index,
				}
			)
			_add_moon_branch_edge(bodies, constellation_edges, anchor_idx, moon_idx)
			prev_moon_idx = moon_idx
			prev_moon_pos = m_pos

		bodies[planet_index]["moon_angles"] = moon_angles

		# 6. Generate 2-4 asteroid cluster placements around planets
		_plan_planet_asteroid_clusters(
			rng,
			bodies[planet_index],
			asteroid_clusters,
			system_seed,
			planet_index,
			p_pos,
			p_radius,
			p_type,
			moon_angles
		)


func _pick_clear_moon_angle(
	rng: RandomNumberGenerator,
	anchor_pos: Vector2,
	step_dist: float,
	preferred_angle: float,
	bias_forward: bool,
	occupied: Array[Vector2]
) -> float:
	var best_ang := preferred_angle
	var best_score := -INF
	for attempt in range(20):
		var cand_ang: float
		if bias_forward and attempt < 10:
			cand_ang = preferred_angle + rng.randf_range(-0.85, 0.85)
		else:
			cand_ang = rng.randf() * TAU
		var cand_pos := anchor_pos + Vector2.from_angle(cand_ang) * step_dist
		var min_d := INF
		for occ in occupied:
			min_d = minf(min_d, cand_pos.distance_to(occ))
		if min_d >= 1650.0:
			return cand_ang
		if min_d > best_score:
			best_score = min_d
			best_ang = cand_ang
	return best_ang


func _pick_planet_type(
	rng: RandomNumberGenerator,
	f: float,
	profile: Dictionary,
	life_left: int,
	star_type: String
) -> String:
	var lava_max: float = profile["lava_max"]
	var hab_min: float = profile["hab_min"]
	var hab_max: float = profile["hab_max"]
	var roll := rng.randf()

	if f <= lava_max:
		return "lava" if roll < 0.7 else "mercury_like"
	if f < hab_min:
		return "mercury_like" if roll < 0.6 else "desert"
	if f <= hab_max:
		if star_type == "red_dwarf" and life_left > 0 and roll < 0.75:
			return "earth_like"
		return "desert" if roll < 0.6 else "mercury_like"
	if f < hab_max + COLD_ZONE_WIDTH:
		if roll < 0.60: return "gas_giant"
		if roll < 0.85: return "ice"
		return "mercury_like"
	if roll < 0.55: return "ice"
	if roll < 0.90: return "gas_giant"
	return "mercury_like"


func _build_black_hole_system(
	rng: RandomNumberGenerator,
	bodies: Array[Dictionary],
	constellation_edges: Array[Vector2i],
	system_seed: int
) -> void:
	# Black holes and their doomed stars are displayed on the galaxy map, not on the minimap constellation.
	var hole_index := _add_body(bodies, "black_hole", system_seed, -1, Vector2.ZERO)
	var doomed_pool := ["red_dwarf", "yellow_star", "neutron_star"]
	var doomed_count := rng.randi_range(0, 2)
	var radius := maxf(5000.0, _body_diameter("black_hole") * 0.5 + FIRST_ORBIT_GAP)
	var base_angle := rng.randf() * TAU

	for i in range(doomed_count):
		radius += rng.randf_range(5000.0, 9000.0)
		var s_type: String = doomed_pool[rng.randi_range(0, doomed_pool.size() - 1)]
		var angle := base_angle + float(i) * PI + rng.randf_range(-0.45, 0.45)
		var pos := Vector2(cos(angle), sin(angle)) * radius
		_add_body(
			bodies,
			s_type,
			system_seed,
			hole_index,
			pos,
			radius,
			angle,
			{"doomed": true}
		)


# Planet-to-planet constellation chain edge (strictly unbranched: max 2 planet connections per planet).
func _add_constellation_edge(
	bodies: Array[Dictionary],
	constellation_edges: Array[Vector2i],
	a: int,
	b: int
) -> void:
	if a == b or a < 0 or b < 0 or a >= bodies.size() or b >= bodies.size():
		return
	var conns_a: PackedInt32Array = bodies[a]["connections"]
	var conns_b: PackedInt32Array = bodies[b]["connections"]
	if conns_a.size() >= 2 or conns_b.size() >= 2:
		return
	if b in conns_a:
		return
	conns_a.append(b)
	conns_b.append(a)
	bodies[a]["connections"] = conns_a
	bodies[b]["connections"] = conns_b
	constellation_edges.append(Vector2i(a, b))


# Moon-only branch edge: allows planets to sprout moon branches and moons to chain to other moons,
# while guaranteeing no non-moon planet is ever added into a branch.
func _add_moon_branch_edge(
	bodies: Array[Dictionary],
	constellation_edges: Array[Vector2i],
	parent_idx: int,
	moon_idx: int
) -> void:
	if parent_idx == moon_idx or parent_idx < 0 or moon_idx < 0:
		return
	if parent_idx >= bodies.size() or moon_idx >= bodies.size():
		return
	if str(bodies[moon_idx]["class"]) != "moon":
		return
	var conns_p: PackedInt32Array = bodies[parent_idx]["connections"]
	var conns_m: PackedInt32Array = bodies[moon_idx]["connections"]
	if moon_idx in conns_p:
		return
	conns_p.append(moon_idx)
	conns_m.append(parent_idx)
	bodies[parent_idx]["connections"] = conns_p
	bodies[moon_idx]["connections"] = conns_m
	constellation_edges.append(Vector2i(parent_idx, moon_idx))


func _body_diameter(body_type: String) -> float:
	return get_body_world_diameter(body_type)


func _body_class(body_type: String) -> String:
	match body_type:
		"yellow_star", "red_dwarf", "neutron_star", "black_hole", "supermassive_black_hole":
			return "star"
		"jump_gate":
			return "gate"
		"moon":
			return "moon"
	return "planet"


func _add_body(
	bodies: Array[Dictionary],
	body_type: String,
	system_seed: int,
	parent: int,
	local_pos: Vector2,
	orbit_radius: float = 0.0,
	orbit_phase: float = 0.0,
	extra: Dictionary = {}
) -> int:
	var index := bodies.size()
	var body := {
		"index": index,
		"type": body_type,
		"class": _body_class(body_type),
		"parent": parent,
		"seed": get_orbit_body_seed(system_seed, index),
		"size_px": _body_diameter(body_type),
		"render_config": get_body_render_config(body_type),
		"pos": local_pos,
		"orbit_radius": orbit_radius,
		"orbit_phase": orbit_phase,
		"orbit_speed": 0.0,
		"has_ring": body_type == "gas_giant",
		"connections": PackedInt32Array(),
	}
	body.merge(extra, true)
	bodies.append(body)
	return index


func _get_cluster_gap_range(planet_type: String) -> Vector2:
	if planet_type == "gas_giant":
		return Vector2(1500.0, 2500.0)
	return Vector2(1300.0, 2200.0)


func _plan_planet_asteroid_clusters(
	rng: RandomNumberGenerator,
	planet_body: Dictionary,
	asteroid_clusters: Array[Dictionary],
	system_seed: int,
	planet_index: int,
	planet_pos: Vector2,
	planet_radius: float,
	planet_type: String,
	moon_angles: Array[float]
) -> void:
	match planet_type:
		"gas_giant", "mercury_like", "lava", "desert", "ice", "earth_like":
			pass
		_:
			planet_body["max_asteroid_clusters"] = 0
			return

	var cluster_count := rng.randi_range(2, 4)
	planet_body["max_asteroid_clusters"] = cluster_count
	var gap_range := _get_cluster_gap_range(planet_type)

	var used_angles: Array[float] = moon_angles.duplicate()
	var min_gap := deg_to_rad(70.0)

	for _i in range(cluster_count):
		var chosen_angle := _pick_clear_angle_rng(rng, used_angles, min_gap)
		used_angles.append(chosen_angle)

		var dist := planet_radius + rng.randf_range(gap_range.x, gap_range.y)
		var c_pos := planet_pos + Vector2.from_angle(chosen_angle) * dist
		var c_index := asteroid_clusters.size()

		asteroid_clusters.append({
			"id": c_index,
			"index": c_index,
			"seed": hash([system_seed, "asteroid_cluster", c_index]),
			"parent_body": planet_index,
			"planet_type": planet_type,
			"pos": c_pos,
			"radius": 750.0,
		})


func create_random_planet_cluster(
	system_seed: int,
	planet_body: Dictionary,
	existing_clusters: Array,
	new_id: int
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var planet_index: int = int(planet_body["index"])
	var planet_pos: Vector2 = planet_body["pos"]
	var planet_type: String = str(planet_body["type"])
	var planet_radius: float = _body_diameter(planet_type) * 0.5
	var gap_range := _get_cluster_gap_range(planet_type)

	var used_angles: Array[float] = []
	for a in planet_body.get("moon_angles", []):
		used_angles.append(float(a))
	for c in existing_clusters:
		if int(c.get("parent_body", -1)) == planet_index:
			var offset: Vector2 = (c["pos"] as Vector2) - planet_pos
			if offset.length_squared() > 1.0:
				used_angles.append(offset.angle())

	var chosen_angle := _pick_clear_angle_rng(rng, used_angles, deg_to_rad(70.0))
	var dist := planet_radius + rng.randf_range(gap_range.x, gap_range.y)
	var c_pos := planet_pos + Vector2.from_angle(chosen_angle) * dist

	return {
		"id": new_id,
		"index": new_id,
		"seed": hash([system_seed, "asteroid_cluster_respawn", planet_index, new_id, rng.randi()]),
		"parent_body": planet_index,
		"planet_type": planet_type,
		"pos": c_pos,
		"radius": 750.0,
	}


func _pick_clear_angle_rng(rng: RandomNumberGenerator, used_angles: Array[float], min_gap: float) -> float:
	for _attempt in range(28):
		var candidate := rng.randf() * TAU
		var clear := true
		for a in used_angles:
			if absf(angle_difference(candidate, a)) < min_gap:
				clear = false
				break
		if clear:
			return candidate
	return rng.randf() * TAU


# --------------------------------------------------
# MINIMALIST PIXEL-ART GALAXY GENERATOR
# Clean 5-7 vertex convex faceted cells + sparse MST hyperlanes
# --------------------------------------------------

func generate_galaxy_data(
	galaxy_index: int,
	system_count: int = 80,
	structure: GalaxyStructure = GalaxyStructure.AUTO
) -> Dictionary:
	var gal_seed := get_galaxy_seed(galaxy_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = gal_seed

	var resolved_structure: GalaxyStructure = structure
	if resolved_structure == GalaxyStructure.AUTO:
		var pool: Array[GalaxyStructure] = [
			GalaxyStructure.SPIRAL_THREE_ARMED,
			GalaxyStructure.TWIN_ARMED,
			GalaxyStructure.BARRED_SPIRAL,
			GalaxyStructure.FOUR_ARMED,
			GalaxyStructure.RING_HALO,
		]
		resolved_structure = pool[rng.randi_range(0, pool.size() - 1)]

	# 1. Sample organic sector sites along the selected galaxy morphology
	#    Index 0 is always the Galactic Core at Vector2.ZERO.
	var sites: PackedVector2Array = _sample_galaxy_sites(rng, resolved_structure, system_count)
	var active_count := sites.size()

	# 2. Surround outer arm edges with ghost clipping sites so Voronoi cells stay compact
	var ghosts := _build_ghost_boundary_sites(rng, sites)
	var all_clip_sites := PackedVector2Array()
	all_clip_sites.append_array(sites)
	all_clip_sites.append_array(ghosts)

	# 3. Compute clipped convex 5-7 vertex Voronoi polygons + neighbor adjacency graph
	var raw_polys: Array[PackedVector2Array] = []
	var neighbors_list: Array[PackedInt32Array] = []
	raw_polys.resize(active_count)
	neighbors_list.resize(active_count)

	var max_clip_dist_sq := (SECTOR_MIN_SEP * 3.1) * (SECTOR_MIN_SEP * 3.1)
	var box_half := SECTOR_MIN_SEP * 2.1

	for i in range(active_count):
		var s := sites[i]
		var poly := PackedVector2Array([
			Vector2(s.x - box_half, s.y - box_half),
			Vector2(s.x + box_half, s.y - box_half),
			Vector2(s.x + box_half, s.y + box_half),
			Vector2(s.x - box_half, s.y + box_half),
		])

		var nearby: Array[Dictionary] = []
		for j in range(all_clip_sites.size()):
			if j == i:
				continue
			var d_sq := s.distance_squared_to(all_clip_sites[j])
			if d_sq <= max_clip_dist_sq:
				nearby.append({"idx": j, "d_sq": d_sq})
		nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d_sq"] < b["d_sq"])

		var nbs := PackedInt32Array()
		for entry in nearby:
			var j: int = entry["idx"]
			var o := all_clip_sites[j]
			var mid := (s + o) * 0.5
			var normal := o - s
			var clipped_res := _clip_polygon_halfplane(poly, mid, normal)
			poly = clipped_res["poly"]
			if clipped_res["touched"] and j < active_count:
				nbs.append(j)
			if poly.size() < 3:
				break

		poly = _enforce_5_to_7_convex(poly, s, SECTOR_MIN_SEP * 0.45)
		raw_polys[i] = poly
		neighbors_list[i] = nbs

	# 4. Build crisp angular pixel-ready sector facets (no blurry Bezier curves)
	var sectors: Array[Dictionary] = []
	var systems: Array[Dictionary] = []

	var gate_idx := -1
	var max_dist_sq := -1.0
	for i in range(1, active_count):
		var d_sq := sites[i].length_squared()
		if d_sq > max_dist_sq:
			max_dist_sq = d_sq
			gate_idx = i

	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	var core_record: Dictionary = {}

	for i in range(active_count):
		var raw_poly: PackedVector2Array = raw_polys[i]
		var centroid := _polygon_centroid(raw_poly)
		# Crisp inset faceted polygon for clean pixel-art borders
		var faceted_poly := _inset_polygon(raw_poly, centroid, 0.94)

		for v in faceted_poly:
			min_pt = min_pt.min(v)
			max_pt = max_pt.max(v)

		var is_core := (i == 0)
		var inscribed_r := _inscribed_radius(raw_poly, centroid)
		var star_world_pos := Vector2.ZERO
		if not is_core:
			var jitter_r := minf(inscribed_r * 0.20, SECTOR_MIN_SEP * 0.08)
			var jitter_a := rng.randf() * TAU
			star_world_pos = centroid + Vector2(cos(jitter_a), sin(jitter_a)) * rng.randf_range(0.0, jitter_r)

		var sys_seed := hash([gal_seed, "sector_system", i])
		var sys_type := "yellow_star_system"
		var star_type := "yellow_star"

		if is_core:
			sys_type = "black_hole_system"
			star_type = "supermassive_black_hole"
		elif i == gate_idx:
			sys_type = "jump_gate"
			star_type = "jump_gate"
		else:
			var roll := rng.randf()
			if roll < 0.11:
				sys_type = "black_hole_system"
				star_type = "black_hole"
			elif roll < 0.25:
				sys_type = "neutron_star_system"
				star_type = "neutron_star"
			elif roll < 0.56:
				sys_type = "red_dwarf_system"
				star_type = "red_dwarf"
			else:
				sys_type = "yellow_star_system"
				star_type = "yellow_star"

		var sector_name := "SAGITTARIUS CORE" if is_core else (
			"%s-%02d" % [SECTOR_PREFIXES[i % SECTOR_PREFIXES.size()], rng.randi_range(1, 99)]
		)
		var star_seed := get_orbit_body_seed(sys_seed, 0)

		var sector := {
			"id": i,
			"name": sector_name,
			"is_core": is_core,
			"type": sys_type,
			"star_type": star_type,
			"system_seed": sys_seed,
			"star_seed": star_seed,
			"world_pos": star_world_pos,
			"centroid": centroid,
			"raw_polygon": raw_poly,
			"sector_polygon": faceted_poly,
			"curved_polygon": faceted_poly, # Compatibility alias
			"vertex_count": raw_poly.size(),
			"neighbors": neighbors_list[i],
			"size_px": _body_diameter(star_type),
		}
		sectors.append(sector)

		if is_core:
			core_record = {
				"index": 0,
				"type": "supermassive_black_hole",
				"class": "star",
				"world_pos": Vector2.ZERO,
				"size_px": _body_diameter("supermassive_black_hole"),
				"render_config": get_body_render_config("supermassive_black_hole"),
				"seed": star_seed,
				"system_seed": sys_seed,
				"sector_id": 0,
			}
		else:
			systems.append(sector)

	# 5. Build clean minimalist hyperlane backbone (Prim MST + sparse short loops)
	var hyperlanes: Array[Vector2i] = _build_minimal_hyperlanes(sectors, rng)

	var bounds := Rect2(min_pt, max_pt - min_pt).grow(SECTOR_MIN_SEP * 0.4)

	return {
		"galaxy_index": galaxy_index,
		"galaxy_seed": gal_seed,
		"structure": resolved_structure,
		"structure_name": STRUCTURE_NAMES.get(resolved_structure, "SPIRAL"),
		"sectors": sectors,
		"systems": systems,
		"hyperlanes": hyperlanes,
		"core": core_record,
		"bounds": bounds,
	}


func _build_minimal_hyperlanes(sectors: Array[Dictionary], rng: RandomNumberGenerator) -> Array[Vector2i]:
	var n := sectors.size()
	var edges: Array[Vector2i] = []
	if n < 2:
		return edges

	var in_tree := PackedByteArray()
	in_tree.resize(n)
	in_tree[0] = 1

	var min_dist_sq := PackedFloat32Array()
	var parent_node := PackedInt32Array()
	min_dist_sq.resize(n)
	parent_node.resize(n)
	var p0: Vector2 = sectors[0]["world_pos"]
	for i in range(n):
		min_dist_sq[i] = p0.distance_squared_to(sectors[i]["world_pos"])
		parent_node[i] = 0

	var edge_set: Dictionary = {}

	for _step in range(n - 1):
		var best_v := -1
		var best_d_sq := INF
		for v in range(1, n):
			if in_tree[v] == 0 and min_dist_sq[v] < best_d_sq:
				best_d_sq = min_dist_sq[v]
				best_v = v

		if best_v < 0:
			break
		var best_u: int = parent_node[best_v]
		in_tree[best_v] = 1
		var key := Vector2i(mini(best_u, best_v), maxi(best_u, best_v))
		edge_set[key] = true
		edges.append(key)

		var pv: Vector2 = sectors[best_v]["world_pos"]
		for w in range(1, n):
			if in_tree[w] == 0:
				var d_sq := pv.distance_squared_to(sectors[w]["world_pos"])
				if d_sq < min_dist_sq[w]:
					min_dist_sq[w] = d_sq
					parent_node[w] = best_v

	var max_loop_sq := (SECTOR_MIN_SEP * 1.45) * (SECTOR_MIN_SEP * 1.45)
	for u in range(n):
		var pu: Vector2 = sectors[u]["world_pos"]
		var nbs: PackedInt32Array = sectors[u]["neighbors"]
		for v in nbs:
			if v <= u:
				continue
			var key := Vector2i(u, v)
			if edge_set.has(key):
				continue
			if pu.distance_squared_to(sectors[v]["world_pos"]) <= max_loop_sq and rng.randf() < 0.14:
				edge_set[key] = true
				edges.append(key)

	return edges


# --------------------------------------------------
# MORPHOLOGY SITE SAMPLERS
# --------------------------------------------------

func _sample_galaxy_sites(
	rng: RandomNumberGenerator,
	structure: GalaxyStructure,
	target_count: int
) -> PackedVector2Array:
	var sites := PackedVector2Array([Vector2.ZERO])
	var max_r := SECTOR_MIN_SEP * 5.6
	var global_rot := rng.randf() * TAU

	var core_n := 6 if structure in [
		GalaxyStructure.SPIRAL_THREE_ARMED,
		GalaxyStructure.TWIN_ARMED,
		GalaxyStructure.RING_HALO,
	] else 5
	for k in range(core_n):
		var ang := global_rot + (TAU * float(k) / float(core_n)) + rng.randf_range(-0.16, 0.16)
		var r := SECTOR_MIN_SEP * rng.randf_range(1.04, 1.18)
		_try_append_site(sites, Vector2(cos(ang), sin(ang)) * r, SECTOR_MIN_SEP * 0.94)

	var attempts := 0
	while sites.size() < target_count + 1 and attempts < 5500:
		attempts += 1
		var p := Vector2.ZERO

		match structure:
			GalaxyStructure.SPIRAL_THREE_ARMED:
				var arm := rng.randi_range(0, 2)
				var t := pow(rng.randf_range(0.16, 1.0), 0.85)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (TAU * float(arm) / 3.0) + t * 2.95 + rng.randf_range(-0.34, 0.34)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.TWIN_ARMED:
				var arm := rng.randi_range(0, 1)
				var t := pow(rng.randf_range(0.14, 1.0), 0.86)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (PI * float(arm)) + t * 3.85 + rng.randf_range(-0.38, 0.38)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.BARRED_SPIRAL:
				if rng.randf() < 0.30:
					var local_bar := Vector2(
						rng.randf_range(-max_r * 0.48, max_r * 0.48),
						rng.randf_range(-SECTOR_MIN_SEP * 0.72, SECTOR_MIN_SEP * 0.72)
					)
					p = local_bar.rotated(global_rot)
				else:
					var arm := rng.randi_range(0, 1)
					var t := rng.randf()
					var ang_start := 0.0 if arm == 0 else PI
					var r := max_r * (0.42 + t * 0.58)
					var ang := global_rot + ang_start + t * 2.65 + rng.randf_range(-0.30, 0.30)
					p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.FOUR_ARMED:
				var arm := rng.randi_range(0, 3)
				var t := pow(rng.randf_range(0.16, 1.0), 0.85)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (PI * 0.5 * float(arm)) + t * 2.35 + rng.randf_range(-0.27, 0.27)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.RING_HALO:
				if rng.randf() < 0.78:
					var ang := rng.randf() * TAU
					var r := max_r * rng.randf_range(0.66, 0.98)
					p = Vector2(cos(ang), sin(ang)) * r
				else:
					var spoke := rng.randi_range(0, 2)
					var ang := global_rot + (TAU * float(spoke) / 3.0) + rng.randf_range(-0.18, 0.18)
					var r := max_r * rng.randf_range(0.26, 0.66)
					p = Vector2(cos(ang), sin(ang)) * r

		_try_append_site(sites, p, SECTOR_MIN_SEP)

	return sites


func _try_append_site(sites: PackedVector2Array, candidate: Vector2, min_sep: float) -> bool:
	var min_sq := min_sep * min_sep
	for existing in sites:
		if existing.distance_squared_to(candidate) < min_sq:
			return false
	sites.append(candidate)
	return true


func _build_ghost_boundary_sites(rng: RandomNumberGenerator, sites: PackedVector2Array) -> PackedVector2Array:
	var ghosts := PackedVector2Array()
	var active_clear_sq := (SECTOR_MIN_SEP * 0.96) * (SECTOR_MIN_SEP * 0.96)
	var ghost_clear_sq := (SECTOR_MIN_SEP * 0.72) * (SECTOR_MIN_SEP * 0.72)

	for s in sites:
		var base_a := rng.randf() * TAU
		for k in range(6):
			var a := base_a + float(k) * (TAU / 6.0)
			var g := s + Vector2(cos(a), sin(a)) * (SECTOR_MIN_SEP * 1.16)

			var ok := true
			for o in sites:
				if g.distance_squared_to(o) < active_clear_sq:
					ok = false
					break
			if not ok:
				continue
			for og in ghosts:
				if g.distance_squared_to(og) < ghost_clear_sq:
					ok = false
					break
			if ok:
				ghosts.append(g)

	return ghosts


# --------------------------------------------------
# CONVEX POLYGON CLIPPING & 5-7 VERTEX ENFORCEMENT
# --------------------------------------------------

func _clip_polygon_halfplane(poly: PackedVector2Array, origin: Vector2, normal: Vector2) -> Dictionary:
	var n := poly.size()
	if n < 3:
		return {"poly": PackedVector2Array(), "touched": false}

	var out := PackedVector2Array()
	var touched := false

	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var da := (a - origin).dot(normal)
		var db := (b - origin).dot(normal)
		var in_a := da <= 0.001
		var in_b := db <= 0.001

		if in_a and in_b:
			out.append(b)
		elif in_a and not in_b:
			touched = true
			var t := da / (da - db)
			out.append(a.lerp(b, t))
		elif not in_a and in_b:
			touched = true
			var t := da / (da - db)
			out.append(a.lerp(b, t))
			out.append(b)

	var cleaned := PackedVector2Array()
	for p in out:
		if cleaned.is_empty() or cleaned[-1].distance_squared_to(p) > 4.0:
			cleaned.append(p)
	if cleaned.size() >= 2 and cleaned[0].distance_squared_to(cleaned[-1]) <= 4.0:
		cleaned.remove_at(cleaned.size() - 1)

	return {"poly": cleaned, "touched": touched}


func _enforce_5_to_7_convex(poly: PackedVector2Array, fallback_center: Vector2, fallback_r: float) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	for p in poly:
		pts.append(p)

	if pts.size() < 3:
		for k in range(6):
			var a := TAU * float(k) / 6.0
			pts.append(fallback_center + Vector2(cos(a), sin(a)) * fallback_r)

	if _signed_area_array(pts) < 0.0:
		pts.reverse()

	var i := 0
	while i < pts.size() and pts.size() > 5:
		var n := pts.size()
		var a := pts[(i - 1 + n) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var cross := (b - a).cross(c - b)
		if cross <= 1.0:
			pts.remove_at(i)
		else:
			i += 1

	while pts.size() > 7:
		var best_i := 0
		var best_area := INF
		var n := pts.size()
		for idx in range(n):
			var a := pts[(idx - 1 + n) % n]
			var b := pts[idx]
			var c := pts[(idx + 1) % n]
			var area := absf((b - a).cross(c - a))
			if area < best_area:
				best_area = area
				best_i = idx
		pts.remove_at(best_i)

	while pts.size() < 5:
		var n := pts.size()
		var best_i := 0
		var best_span := -1.0
		for idx in range(n):
			var a := pts[(idx - 1 + n) % n]
			var b := pts[idx]
			var c := pts[(idx + 1) % n]
			var span := a.distance_to(b) + b.distance_to(c)
			if span > best_span:
				best_span = span
				best_i = idx
		var a := pts[(best_i - 1 + n) % n]
		var b := pts[best_i]
		var c := pts[(best_i + 1) % n]
		var p1 := b.lerp(a, 0.16)
		var p2 := b.lerp(c, 0.16)
		pts[best_i] = p1
		pts.insert(best_i + 1, p2)

	return PackedVector2Array(pts)


func _inset_polygon(poly: PackedVector2Array, centroid: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in range(poly.size()):
		out[i] = centroid.lerp(poly[i], factor)
	return out


func _signed_area_array(pts: Array[Vector2]) -> float:
	var area := 0.0
	var n := pts.size()
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


func _polygon_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(poly.size())


func _inscribed_radius(poly: PackedVector2Array, center: Vector2) -> float:
	var min_d := INF
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var ab := b - a
		var len_sq := ab.length_squared()
		if len_sq < 0.001:
			continue
		var t := clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		min_d = minf(min_d, center.distance_to(closest))
	return min_d if min_d < INF else SECTOR_MIN_SEP * 0.3
