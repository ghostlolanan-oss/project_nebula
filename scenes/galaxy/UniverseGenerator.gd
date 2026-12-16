extends Node

# =====================================================================
#  STAR SYSTEM ZONES & WORLD SCALE (SINGLE SOURCE OF TRUTH)
# =====================================================================
const BODY_UNIT: float = 200.0

# Star system radial zones (measured from star center Vector2.ZERO)
# Each zone is +1500 px wider (Heat 4500, Goldilocks 4500, Frost 6500, Void +1500 wider).
const ZONE_RADIATION_MIN: float = 1840.0
const ZONE_RADIATION_MAX: float = 4500.0   # Radiation / Heat zone: 0 - 4500 px
const ZONE_GOLDILOCKS_MIN: float = 4500.0
const ZONE_GOLDILOCKS_MAX: float = 9000.0  # Goldilocks zone: 4500 - 9000 px
const ZONE_FROST_MIN: float = 9000.0
const ZONE_FROST_MAX: float = 15500.0      # Frost zone: 9000 - 15500 px
const ZONE_VOID_MIN: float = 15500.0       # Void zone: 15500 px -> sector boundary

# Outer boundary of active planetary orbits (where Void starts)
const SYSTEM_RADIUS: float = 11000.0

# Minimum guaranteed distance from frost boundary (11000 px) to any curved sector border
const SECTOR_BOUNDARY_ALLOWANCE: float = 500.0
const MIN_SECTOR_CLEARANCE: float = ZONE_FROST_MAX + SECTOR_BOUNDARY_ALLOWANCE # 11500 px

# Neighboring sector site separation (guarantees >= 12,500 px natural inscribed radius after rounding)
const SECTOR_MIN_SEP: float = 45000.0

# Curved sector corner fillet settings
const SECTOR_INSET_FACTOR: float = 0.94
const SECTOR_CORNER_RATIO: float = 0.22
const SECTOR_CORNER_MAX_CUT: float = 6500.0
const SECTOR_CORNER_SEGMENTS: int = 4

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
#  GLOBAL, CATEGORY & INDIVIDUAL PER-TYPE CONTROLS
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
@export_subgroup("Red Dwarf")
@export var red_dwarf_render: bool = true
@export_range(0.05, 5.0, 0.05) var red_dwarf_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var red_dwarf_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var red_dwarf_resolution_px: float = 240.0
@export_range(0.1, 3.0, 0.05) var red_dwarf_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var red_dwarf_anim_speed: float = 1.0
@export var red_dwarf_dither: bool = true

@export_subgroup("Brown Dwarf")
@export var brown_dwarf_render: bool = true
@export_range(0.05, 5.0, 0.05) var brown_dwarf_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var brown_dwarf_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var brown_dwarf_resolution_px: float = 240.0
@export_range(0.1, 3.0, 0.05) var brown_dwarf_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var brown_dwarf_anim_speed: float = 1.0
@export var brown_dwarf_dither: bool = true

@export_subgroup("Pulsar")
@export var pulsar_render: bool = true
@export_range(0.05, 5.0, 0.05) var pulsar_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var pulsar_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var pulsar_resolution_px: float = 240.0
@export_range(0.1, 3.0, 0.05) var pulsar_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var pulsar_anim_speed: float = 1.0
@export var pulsar_dither: bool = true

@export_subgroup("Magnetar")
@export var magnetar_render: bool = true
@export_range(0.05, 5.0, 0.05) var magnetar_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var magnetar_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var magnetar_resolution_px: float = 240.0
@export_range(0.1, 3.0, 0.05) var magnetar_effect_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var magnetar_anim_speed: float = 1.0
@export var magnetar_dither: bool = true

@export_group("Black Holes (Per Type)")
@export_subgroup("Black Hole")
@export var black_hole_render: bool = true
@export_range(0.05, 5.0, 0.05) var black_hole_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var black_hole_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var black_hole_resolution_px: float = 300.0
@export_range(0.1, 3.0, 0.05) var black_hole_disk_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var black_hole_anim_speed: float = 1.0
@export var black_hole_dither: bool = true

@export_subgroup("Supermassive Black Hole (Galactic Core)")
@export var supermassive_black_hole_render: bool = true
@export_range(0.05, 5.0, 0.05) var supermassive_black_hole_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var supermassive_black_hole_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var supermassive_black_hole_resolution_px: float = 640.0
@export_range(0.1, 3.0, 0.05) var supermassive_black_hole_disk_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var supermassive_black_hole_anim_speed: float = 1.0
@export var supermassive_black_hole_dither: bool = true

@export_group("Planets (Per Type)")
@export_subgroup("Rocky")
@export var rocky_render: bool = true
@export_range(0.05, 5.0, 0.05) var rocky_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var rocky_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var rocky_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var rocky_anim_speed: float = 1.0
@export var rocky_dither: bool = true

@export_subgroup("Desert")
@export var desert_render: bool = true
@export_range(0.05, 5.0, 0.05) var desert_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var desert_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var desert_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var desert_anim_speed: float = 1.0
@export var desert_dither: bool = true

@export_subgroup("Lava")
@export var lava_render: bool = true
@export_range(0.05, 5.0, 0.05) var lava_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var lava_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var lava_resolution_px: float = 286.0
@export_range(0.0, 5.0, 0.05) var lava_anim_speed: float = 1.0
@export var lava_dither: bool = true

@export_subgroup("Lava Veins")
@export var lava_veins_render: bool = true
@export_range(0.05, 5.0, 0.05) var lava_veins_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var lava_veins_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var lava_veins_resolution_px: float = 286.0
@export_range(0.0, 5.0, 0.05) var lava_veins_anim_speed: float = 1.0
@export var lava_veins_dither: bool = true

@export_subgroup("Uranium")
@export var uranium_render: bool = true
@export_range(0.05, 5.0, 0.05) var uranium_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var uranium_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var uranium_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var uranium_anim_speed: float = 1.0
@export var uranium_dither: bool = true

@export_subgroup("Earth")
@export var earth_render: bool = true
@export_range(0.05, 5.0, 0.05) var earth_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var earth_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var earth_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var earth_anim_speed: float = 1.0
@export var earth_dither: bool = true

@export_subgroup("Purple Earth")
@export var purple_earth_render: bool = true
@export_range(0.05, 5.0, 0.05) var purple_earth_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var purple_earth_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var purple_earth_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var purple_earth_anim_speed: float = 1.0
@export var purple_earth_dither: bool = true

@export_subgroup("Ice")
@export var ice_render: bool = true
@export_range(0.05, 5.0, 0.05) var ice_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var ice_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var ice_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var ice_anim_speed: float = 1.0
@export var ice_dither: bool = true

@export_subgroup("Ice Wind")
@export var ice_wind_render: bool = true
@export_range(0.05, 5.0, 0.05) var ice_wind_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var ice_wind_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var ice_wind_resolution_px: float = 260.0
@export_range(0.0, 5.0, 0.05) var ice_wind_anim_speed: float = 1.0
@export var ice_wind_dither: bool = true

@export_subgroup("Gas Giant")
@export var gas_giant_render: bool = true
@export_range(0.05, 5.0, 0.05) var gas_giant_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var gas_giant_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var gas_giant_resolution_px: float = 340.0
@export_range(0.0, 5.0, 0.05) var gas_giant_anim_speed: float = 1.0
@export var gas_giant_dither: bool = true

@export_subgroup("Gas Giant Vortex")
@export var gas_giant_vortex_render: bool = true
@export_range(0.05, 5.0, 0.05) var gas_giant_vortex_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var gas_giant_vortex_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var gas_giant_vortex_resolution_px: float = 340.0
@export_range(0.0, 5.0, 0.05) var gas_giant_vortex_anim_speed: float = 1.0
@export var gas_giant_vortex_dither: bool = true

@export_group("Moons & Structures")
@export_subgroup("Moon")
@export var moon_render: bool = true
@export_range(0.05, 5.0, 0.05) var moon_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var moon_visual_scale: float = 1.0
@export_range(16.0, 4096.0, 2.0) var moon_resolution_px: float = 180.0
@export_range(0.0, 5.0, 0.05) var moon_anim_speed: float = 1.0
@export var moon_dither: bool = true

@export_subgroup("Jump Gate")
@export var jump_gate_render: bool = true
@export_range(0.05, 5.0, 0.05) var jump_gate_world_scale: float = 1.0
@export_range(0.05, 5.0, 0.05) var jump_gate_visual_scale: float = 1.0

# =====================================================================
#  INDIVIDUAL PER-TYPE DIAMETERS (EXPLICIT LITERALS, NO CROSS-RELATIONS)
#  - Rocky, Desert, Earth, Purple Earth, Ice, Ice Wind, Uranium: 560.0
#  - Lava, Lava Veins (+10%): 616.0
#  - Gas Giant, Gas Giant Vortex: 1020.0
#  - Moon (fixed smallest planetary body): 320.0
# =====================================================================
const FIXED_BODY_DIAMETER: Dictionary = {
	"red_dwarf": 460.0,
	"brown_dwarf": 420.0,
	"pulsar": 360.0,
	"magnetar": 360.0,
	"black_hole": 620.0,
	"supermassive_black_hole": 2800.0,
	"jump_gate": 1000.0,
	"rocky": 560.0,
	"desert": 560.0,
	"lava": 616.0,
	"lava_veins": 616.0,
	"uranium": 560.0,
	"earth": 560.0,
	"purple_earth": 560.0,
	"ice": 560.0,
	"ice_wind": 560.0,
	"gas_giant": 1020.0,
	"gas_giant_vortex": 1020.0,
	"moon": 320.0,
	# Compatibility entries
	"yellow_star": 460.0,
	"neutron_star": 360.0,
	"mercury_like": 560.0,
	"earth_like": 560.0,
}

const BODY_SIZE: Dictionary = {
	"red_dwarf": 2.3,
	"brown_dwarf": 2.1,
	"pulsar": 1.8,
	"magnetar": 1.8,
	"black_hole": 3.1,
	"supermassive_black_hole": 14.0,
	"jump_gate": 5.0,
	"rocky": 2.8,
	"desert": 2.8,
	"lava": 3.08,
	"lava_veins": 3.08,
	"uranium": 2.8,
	"earth": 2.8,
	"purple_earth": 2.8,
	"ice": 2.8,
	"ice_wind": 2.8,
	"gas_giant": 5.1,
	"gas_giant_vortex": 5.1,
	"moon": 1.6,
}

const BODY_MAX_LAYER_SCALE: Dictionary = {
	"red_dwarf": 1.6,
	"brown_dwarf": 1.5,
	"pulsar": 1.75,
	"magnetar": 1.75,
	"neutron_star": 1.75,
	"black_hole": 1.6,
	"supermassive_black_hole": 1.6,
}

# =====================================================================
#  PER-TYPE CONSTELLATION & MOON SPACING (~1000 px CLEAR MOON GAP)
# =====================================================================
const PLANET_SPACING: Dictionary = {
	"rocky": 4400.0,
	"desert": 4400.0,
	"lava": 4560.0,
	"lava_veins": 4560.0,
	"uranium": 4480.0,
	"earth": 4560.0,
	"purple_earth": 4560.0,
	"ice": 4480.0,
	"ice_wind": 4480.0,
	"gas_giant": 5680.0,
	"gas_giant_vortex": 5680.0,
	"moon": 1840.0,
}

# Center-to-center moon orbit distances (+60% wider spacing)
const MOON_PLANET_GAP: Dictionary = {
	"rocky": 2304.0,
	"desert": 2304.0,
	"lava": 2352.0,
	"lava_veins": 2352.0,
	"uranium": 2304.0,
	"earth": 2304.0,
	"purple_earth": 2304.0,
	"ice": 2304.0,
	"ice_wind": 2304.0,
	"gas_giant": 2688.0,
	"gas_giant_vortex": 2688.0,
}
const MOON_BRANCH_SPACING: float = 1840.0
const FIRST_ORBIT_GAP: float = 2000.0

# Planetary orbit asteroid cluster rules
const PLANET_CLUSTER_GAP_MIN: float = 1500.0
const PLANET_CLUSTER_GAP_MAX: float = 2000.0
const PLANET_CLUSTER_RADIUS: float = 780.0
const PLANET_CLUSTER_MIN_SEP: float = 2100.0
const PLANET_CLUSTER_BODY_CLEAR: float = 1500.0
const GOLDILOCKS_ZONE_MAX_CLUSTERS: int = 3

# Void zone asteroid cluster rules (independent of planetary orbit clusters)
const VOID_CLUSTER_MIN_COUNT: int = 17
const VOID_CLUSTER_MAX_COUNT: int = 23
const VOID_CLUSTER_MIN_SEP: float = 5250.0            # +50% (was 3500.0)
const VOID_CLUSTER_MAX_SEP: float = 6750.0            # +50% (was 4500.0)
const VOID_CLUSTER_PLANET_CLUSTER_SEP: float = 3900.0 # +50% (was 2600.0)
const VOID_CLUSTER_RADIUS: float = 820.0
const VOID_CLUSTER_WALL_MARGIN: float = 550.0
const VOID_INNER_OUTER_SPLIT: float = 0.50            # 0.0..0.5 = inner_void, 0.5..1.0 = outer_void

func is_exotic_star_type(star_type: String) -> bool:
	return (
		star_type == "black_hole"
		or star_type == "supermassive_black_hole"
		or star_type == "neutron_star"
		or star_type == "pulsar"
		or star_type == "magnetar"
	)

# ---- Harmonized astronomical palette for blips / minimap ----
const COLOR_VOID := Color("#05090f")
const COLOR_RED_DWARF := Color("#e86343")
const COLOR_BROWN_DWARF := Color("#c45534")
const COLOR_NEUTRON_STAR := Color("#78d8ff")
const COLOR_PULSAR := Color("#6de0ff")
const COLOR_MAGNETAR := Color("#8fa4ff")
const COLOR_YELLOW_STAR := Color("#f5c754")
const COLOR_BLACK_HOLE := Color("#f2b644")
const COLOR_SUPERMASSIVE_BLACK_HOLE := Color("#dce8f8")
const COLOR_JUMP_GATE := Color("#4ee8c8")
const COLOR_EARTH := Color("#48b896")
const COLOR_PURPLE_EARTH := Color("#b67ae8")
const COLOR_ROCKY := Color("#d89864")
const COLOR_MOON := Color("#9aa4b2")
const COLOR_LAVA := Color("#cc4b2e")
const COLOR_LAVA_VEINS := Color("#e05e2e")
const COLOR_URANIUM := Color("#54e678")
const COLOR_DESERT := Color("#e09e58")
const COLOR_ICE := Color("#88d4ee")
const COLOR_ICE_WIND := Color("#9ec8f0")
const COLOR_GAS_GIANT := Color("#b866c4")
const COLOR_GAS_GIANT_VORTEX := Color("#9e5cd8")
const COLOR_ASTEROID_CLUSTER := Color("#f4b044")

const BODY_COLOR: Dictionary = {
	"red_dwarf": COLOR_RED_DWARF,
	"brown_dwarf": COLOR_BROWN_DWARF,
	"pulsar": COLOR_PULSAR,
	"magnetar": COLOR_MAGNETAR,
	"neutron_star": COLOR_NEUTRON_STAR,
	"yellow_star": COLOR_YELLOW_STAR,
	"black_hole": COLOR_BLACK_HOLE,
	"supermassive_black_hole": COLOR_SUPERMASSIVE_BLACK_HOLE,
	"jump_gate": COLOR_JUMP_GATE,
	"rocky": COLOR_ROCKY,
	"desert": COLOR_DESERT,
	"lava": COLOR_LAVA,
	"lava_veins": COLOR_LAVA_VEINS,
	"uranium": COLOR_URANIUM,
	"earth": COLOR_EARTH,
	"purple_earth": COLOR_PURPLE_EARTH,
	"ice": COLOR_ICE,
	"ice_wind": COLOR_ICE_WIND,
	"gas_giant": COLOR_GAS_GIANT,
	"gas_giant_vortex": COLOR_GAS_GIANT_VORTEX,
	"moon": COLOR_MOON,
	# Legacy aliases
	"mercury_like": COLOR_ROCKY,
	"earth_like": COLOR_EARTH,
}

const PLANET_FAMILY_VARIANTS: Dictionary = {
	"lava": ["lava", "lava_veins"],
	"gas_giant": ["gas_giant", "gas_giant_vortex"],
	"ice": ["ice", "ice_wind"],
	"earth": ["earth", "purple_earth"],
}

var master_seed: int = 0
var _runtime_overrides: Dictionary = {}
var _diameter_cache: Dictionary = {}
var _render_config_cache: Dictionary = {}
var _visual_extent_cache: Dictionary = {}


func set_universe_seed(new_seed: int) -> void:
	master_seed = new_seed


func get_galaxy_seed(galaxy_index: int) -> int:
	return hash([master_seed, "galaxy", galaxy_index])


func get_orbit_body_seed(system_seed: int, body_index: int) -> int:
	return hash([system_seed, "orbit_body", body_index])


static func resolve_neutron_star_subtype(system_seed: int) -> String:
	return "pulsar" if (absi(hash([system_seed, "neutron_subtype"])) % 2 == 0) else "magnetar"


func get_planet_spacing(body_type: String) -> float:
	return float(PLANET_SPACING.get(body_type, 1800.0))


func get_pair_planet_spacing(type_a: String, type_b: String) -> float:
	return (get_planet_spacing(type_a) + get_planet_spacing(type_b)) * 0.5


func get_moon_spacing(parent_type: String) -> float:
	return float(MOON_PLANET_GAP.get(parent_type, 1440.0))


# --------------------------------------------------
# CELESTIAL RENDER & SCALING CONFIG API (CACHED)
# --------------------------------------------------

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
	var fixed_px: float = float(FIXED_BODY_DIAMETER.get(body_type, 560.0))
	# Moons remain strictly fixed at the smallest planetary size (never inflated by accidental planet scale)
	if body_type == "moon":
		var m_result: float = maxf(fixed_px * maxf(global_world_scale, 0.05), 32.0)
		_diameter_cache[body_type] = m_result
		return m_result
	var cat: Dictionary = _get_category_controls(body_type)
	var per: Dictionary = _get_type_controls(body_type)
	var world_scale: float = (
		maxf(global_world_scale, 0.05)
		* maxf(float(cat["world_scale"]), 0.05)
		* maxf(float(per["world_scale"]), 0.05)
	)
	var result: float = maxf(fixed_px * world_scale, 32.0)
	_diameter_cache[body_type] = result
	return result


func get_body_render_config(body_type: String) -> Dictionary:
	if _render_config_cache.has(body_type):
		return (_render_config_cache[body_type] as Dictionary).duplicate()
	var cat: Dictionary = _get_category_controls(body_type)
	var per: Dictionary = _get_type_controls(body_type)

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
	if body_type == "moon":
		visual_scale = maxf(global_visual_scale, 0.05)
	var anim_speed: float = (
		maxf(global_anim_speed, 0.0)
		* maxf(float(cat["anim_speed"]), 0.0)
		* maxf(float(per["anim_speed"]), 0.0)
	)

	var cfg: Dictionary = {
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
	var cfg: Dictionary = get_body_render_config(body_type)
	var base_r: float = get_body_world_diameter(body_type) * 0.5
	var vis_scale: float = maxf(float(cfg["visual_scale"]), 0.05)
	var max_layer: float = float(BODY_MAX_LAYER_SCALE.get(body_type, 1.0))
	if max_layer > 1.0:
		max_layer *= maxf(float(cfg["effect_layer_scale"]), 0.1)
	var result: float = base_r * vis_scale * maxf(1.0, max_layer)
	_visual_extent_cache[body_type] = result
	return result


func get_settings_fingerprint() -> int:
	return hash([
		body_unit, global_world_scale, global_visual_scale, global_resolution_scale, global_anim_speed, global_dither_enabled,
		stars_render, stars_world_scale, stars_visual_scale, stars_resolution_scale, stars_anim_speed, stars_z_index,
		black_holes_render, black_holes_world_scale, black_holes_visual_scale, black_holes_resolution_scale, black_holes_anim_speed, black_holes_z_index,
		planets_render, planets_world_scale, planets_visual_scale, planets_resolution_scale, planets_anim_speed, planets_z_index,
		moons_render, moons_world_scale, moons_visual_scale, moons_resolution_scale, moons_anim_speed, moons_z_index,
		red_dwarf_render, red_dwarf_world_scale, red_dwarf_visual_scale, red_dwarf_resolution_px, red_dwarf_effect_scale, red_dwarf_anim_speed, red_dwarf_dither,
		brown_dwarf_render, brown_dwarf_world_scale, brown_dwarf_visual_scale, brown_dwarf_resolution_px, brown_dwarf_effect_scale, brown_dwarf_anim_speed, brown_dwarf_dither,
		pulsar_render, pulsar_world_scale, pulsar_visual_scale, pulsar_resolution_px, pulsar_effect_scale, pulsar_anim_speed, pulsar_dither,
		magnetar_render, magnetar_world_scale, magnetar_visual_scale, magnetar_resolution_px, magnetar_effect_scale, magnetar_anim_speed, magnetar_dither,
		black_hole_render, black_hole_world_scale, black_hole_visual_scale, black_hole_resolution_px, black_hole_disk_scale, black_hole_anim_speed, black_hole_dither,
		supermassive_black_hole_render, supermassive_black_hole_world_scale, supermassive_black_hole_visual_scale, supermassive_black_hole_resolution_px, supermassive_black_hole_disk_scale, supermassive_black_hole_anim_speed, supermassive_black_hole_dither,
		rocky_render, rocky_world_scale, rocky_visual_scale, rocky_resolution_px, rocky_anim_speed, rocky_dither,
		desert_render, desert_world_scale, desert_visual_scale, desert_resolution_px, desert_anim_speed, desert_dither,
		lava_render, lava_world_scale, lava_visual_scale, lava_resolution_px, lava_anim_speed, lava_dither,
		lava_veins_render, lava_veins_world_scale, lava_veins_visual_scale, lava_veins_resolution_px, lava_veins_anim_speed, lava_veins_dither,
		uranium_render, uranium_world_scale, uranium_visual_scale, uranium_resolution_px, uranium_anim_speed, uranium_dither,
		earth_render, earth_world_scale, earth_visual_scale, earth_resolution_px, earth_anim_speed, earth_dither,
		purple_earth_render, purple_earth_world_scale, purple_earth_visual_scale, purple_earth_resolution_px, purple_earth_anim_speed, purple_earth_dither,
		ice_render, ice_world_scale, ice_visual_scale, ice_resolution_px, ice_anim_speed, ice_dither,
		ice_wind_render, ice_wind_world_scale, ice_wind_visual_scale, ice_wind_resolution_px, ice_wind_anim_speed, ice_wind_dither,
		gas_giant_render, gas_giant_world_scale, gas_giant_visual_scale, gas_giant_resolution_px, gas_giant_anim_speed, gas_giant_dither,
		gas_giant_vortex_render, gas_giant_vortex_world_scale, gas_giant_vortex_visual_scale, gas_giant_vortex_resolution_px, gas_giant_vortex_anim_speed, gas_giant_vortex_dither,
		moon_render, moon_world_scale, moon_visual_scale, moon_resolution_px, moon_anim_speed, moon_dither,
		jump_gate_render, jump_gate_world_scale, jump_gate_visual_scale,
		_runtime_overrides,
	])


func _get_category_controls(body_type: String) -> Dictionary:
	match body_type:
		"red_dwarf", "brown_dwarf", "pulsar", "magnetar", "yellow_star", "neutron_star":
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
		"red_dwarf", "yellow_star":
			return {"render": red_dwarf_render, "world_scale": red_dwarf_world_scale, "visual_scale": red_dwarf_visual_scale, "resolution_px": red_dwarf_resolution_px, "effect_layer_scale": red_dwarf_effect_scale, "anim_speed": red_dwarf_anim_speed, "dither": red_dwarf_dither}
		"brown_dwarf":
			return {"render": brown_dwarf_render, "world_scale": brown_dwarf_world_scale, "visual_scale": brown_dwarf_visual_scale, "resolution_px": brown_dwarf_resolution_px, "effect_layer_scale": brown_dwarf_effect_scale, "anim_speed": brown_dwarf_anim_speed, "dither": brown_dwarf_dither}
		"pulsar", "neutron_star":
			return {"render": pulsar_render, "world_scale": pulsar_world_scale, "visual_scale": pulsar_visual_scale, "resolution_px": pulsar_resolution_px, "effect_layer_scale": pulsar_effect_scale, "anim_speed": pulsar_anim_speed, "dither": pulsar_dither}
		"magnetar":
			return {"render": magnetar_render, "world_scale": magnetar_world_scale, "visual_scale": magnetar_visual_scale, "resolution_px": magnetar_resolution_px, "effect_layer_scale": magnetar_effect_scale, "anim_speed": magnetar_anim_speed, "dither": magnetar_dither}
		"black_hole":
			return {"render": black_hole_render, "world_scale": black_hole_world_scale, "visual_scale": black_hole_visual_scale, "resolution_px": black_hole_resolution_px, "effect_layer_scale": black_hole_disk_scale, "anim_speed": black_hole_anim_speed, "dither": black_hole_dither}
		"supermassive_black_hole":
			return {"render": supermassive_black_hole_render, "world_scale": supermassive_black_hole_world_scale, "visual_scale": supermassive_black_hole_visual_scale, "resolution_px": supermassive_black_hole_resolution_px, "effect_layer_scale": supermassive_black_hole_disk_scale, "anim_speed": supermassive_black_hole_anim_speed, "dither": supermassive_black_hole_dither}
		"rocky", "mercury_like":
			return {"render": rocky_render, "world_scale": rocky_world_scale, "visual_scale": rocky_visual_scale, "resolution_px": rocky_resolution_px, "effect_layer_scale": 1.0, "anim_speed": rocky_anim_speed, "dither": rocky_dither}
		"desert":
			return {"render": desert_render, "world_scale": desert_world_scale, "visual_scale": desert_visual_scale, "resolution_px": desert_resolution_px, "effect_layer_scale": 1.0, "anim_speed": desert_anim_speed, "dither": desert_dither}
		"lava":
			return {"render": lava_render, "world_scale": lava_world_scale, "visual_scale": lava_visual_scale, "resolution_px": lava_resolution_px, "effect_layer_scale": 1.0, "anim_speed": lava_anim_speed, "dither": lava_dither}
		"lava_veins":
			return {"render": lava_veins_render, "world_scale": lava_veins_world_scale, "visual_scale": lava_veins_visual_scale, "resolution_px": lava_veins_resolution_px, "effect_layer_scale": 1.0, "anim_speed": lava_veins_anim_speed, "dither": lava_veins_dither}
		"uranium":
			return {"render": uranium_render, "world_scale": uranium_world_scale, "visual_scale": uranium_visual_scale, "resolution_px": uranium_resolution_px, "effect_layer_scale": 1.0, "anim_speed": uranium_anim_speed, "dither": uranium_dither}
		"earth", "earth_like":
			return {"render": earth_render, "world_scale": earth_world_scale, "visual_scale": earth_visual_scale, "resolution_px": earth_resolution_px, "effect_layer_scale": 1.0, "anim_speed": earth_anim_speed, "dither": earth_dither}
		"purple_earth":
			return {"render": purple_earth_render, "world_scale": purple_earth_world_scale, "visual_scale": purple_earth_visual_scale, "resolution_px": purple_earth_resolution_px, "effect_layer_scale": 1.0, "anim_speed": purple_earth_anim_speed, "dither": purple_earth_dither}
		"ice":
			return {"render": ice_render, "world_scale": ice_world_scale, "visual_scale": ice_visual_scale, "resolution_px": ice_resolution_px, "effect_layer_scale": 1.0, "anim_speed": ice_anim_speed, "dither": ice_dither}
		"ice_wind":
			return {"render": ice_wind_render, "world_scale": ice_wind_world_scale, "visual_scale": ice_wind_visual_scale, "resolution_px": ice_wind_resolution_px, "effect_layer_scale": 1.0, "anim_speed": ice_wind_anim_speed, "dither": ice_wind_dither}
		"gas_giant":
			return {"render": gas_giant_render, "world_scale": gas_giant_world_scale, "visual_scale": gas_giant_visual_scale, "resolution_px": gas_giant_resolution_px, "effect_layer_scale": 1.0, "anim_speed": gas_giant_anim_speed, "dither": gas_giant_dither}
		"gas_giant_vortex":
			return {"render": gas_giant_vortex_render, "world_scale": gas_giant_vortex_world_scale, "visual_scale": gas_giant_vortex_visual_scale, "resolution_px": gas_giant_vortex_resolution_px, "effect_layer_scale": 1.0, "anim_speed": gas_giant_vortex_anim_speed, "dither": gas_giant_vortex_dither}
		"moon":
			return {"render": moon_render, "world_scale": moon_world_scale, "visual_scale": moon_visual_scale, "resolution_px": moon_resolution_px, "effect_layer_scale": 1.0, "anim_speed": moon_anim_speed, "dither": moon_dither}
		"jump_gate":
			return {"render": jump_gate_render, "world_scale": jump_gate_world_scale, "visual_scale": jump_gate_visual_scale, "resolution_px": 256.0, "effect_layer_scale": 1.0, "anim_speed": 1.0, "dither": false}
		_:
			return {"render": true, "world_scale": 1.0, "visual_scale": 1.0, "resolution_px": 260.0, "effect_layer_scale": 1.0, "anim_speed": 1.0, "dither": true}


# --------------------------------------------------
# ZONE-BASED CONSTELLATION STAR SYSTEM GENERATOR
# - Radiation / Heat: 0 .. 3000 px
# - Goldilocks:       3000 .. 6000 px
# - Frost:            6000 .. 11000 px
# - Void:             11000 px .. sector boundary (reserved empty)
# - Black Hole systems: Heat (0 .. 3000 px) + Void (3000 .. boundary) ONLY
# --------------------------------------------------

func generate_system_data(
	system_seed: int,
	system_type: String = "red_dwarf_system",
	local_sector_poly: PackedVector2Array = PackedVector2Array()
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = system_seed

	var bodies: Array[Dictionary] = []
	var constellation_edges: Array[Vector2i] = []
	var asteroid_clusters: Array[Dictionary] = []
	var zones: Dictionary = {
		"radiation_max": ZONE_RADIATION_MAX,
		"goldilocks_max": ZONE_GOLDILOCKS_MAX,
		"frost_max": ZONE_FROST_MAX,
		"void_start": ZONE_VOID_MIN,
		"has_goldilocks": true,
		"has_frost": true,
	}
	var sys_radius: float = SYSTEM_RADIUS
	var star_type: String = "red_dwarf"
	var void_target: int = 0

	match system_type:
		"black_hole_system":
			star_type = "black_hole"
			_build_black_hole_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed)
			zones = {
				"radiation_max": ZONE_RADIATION_MAX,
				"goldilocks_max": ZONE_RADIATION_MAX,
				"frost_max": ZONE_RADIATION_MAX,
				"void_start": ZONE_RADIATION_MAX,
				"has_goldilocks": false,
				"has_frost": false,
			}
			sys_radius = ZONE_RADIATION_MAX
		"jump_gate":
			star_type = "jump_gate"
			_add_body(bodies, "jump_gate", system_seed, -1, Vector2.ZERO)
			sys_radius = ZONE_RADIATION_MAX
		"brown_dwarf_system":
			star_type = "brown_dwarf"
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, star_type, system_type, local_sector_poly)
		"neutron_star_system":
			star_type = resolve_neutron_star_subtype(system_seed)
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, star_type, system_type, local_sector_poly)
		_:
			star_type = "red_dwarf"
			_build_planetary_system(rng, bodies, constellation_edges, asteroid_clusters, system_seed, star_type, system_type, local_sector_poly)

	# Spawn independent Void zone clusters (17..23, spaced 3500..4500 px apart) outside planet orbit zones
	if system_type != "jump_gate":
		void_target = rng.randi_range(VOID_CLUSTER_MIN_COUNT, VOID_CLUSTER_MAX_COUNT)
		_plan_void_asteroid_clusters(
			rng,
			bodies,
			asteroid_clusters,
			system_seed,
			star_type,
			system_type,
			float(zones["void_start"]),
			local_sector_poly,
			void_target
		)

	var positions: PackedVector2Array = get_body_positions(bodies)
	var sector_outer_r: float = _compute_poly_outer_radius(local_sector_poly, maxf(sys_radius, 27500.0))
	return {
		"bodies": bodies,
		"positions": positions,
		"constellation_edges": constellation_edges,
		"asteroid_clusters": asteroid_clusters,
		"system_type": system_type,
		"star_type": star_type,
		"zones": zones,
		"radius": sys_radius,
		"sector_outer_radius": sector_outer_r,
		"void_cluster_target": void_target,
	}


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
	star_type: String,
	system_type: String = "red_dwarf_system",
	local_sector_poly: PackedVector2Array = PackedVector2Array()
) -> void:
	# Index 0 = background parallax host star at Vector2.ZERO
	var star_index: int = _add_body(
		bodies,
		star_type,
		system_seed,
		-1,
		Vector2.ZERO,
		0.0,
		0.0,
		{"is_background_star": true, "zone": "star"}
	)

	var tracker: Dictionary = {
		"used_types": {},
		"family_counts": {},
		"rocky_presets": [],
		"gas_presets": [],
	}

	# 1. Generate a non-intersecting constellation superimposed across the zones
	var placed_planets: Array[Dictionary] = _build_superimposed_constellation(rng, star_type, tracker)
	var chain_segments: Array[Array] = []
	for i in range(1, placed_planets.size()):
		chain_segments.append([placed_planets[i - 1]["pos"], placed_planets[i]["pos"]])

	# 2. Register planets and connect the unbranched constellation spine
	var planet_indices: Array[int] = []
	var occupied_positions: Array[Vector2] = [Vector2.ZERO]
	for i in range(placed_planets.size()):
		var entry: Dictionary = placed_planets[i]
		var p_type: String = str(entry["type"])
		var p_pos: Vector2 = entry["pos"]
		occupied_positions.append(p_pos)
		var p_radius_dist: float = p_pos.length()
		var p_angle: float = p_pos.angle() if p_radius_dist > 1.0 else (rng.randf() * TAU)

		var extra_data: Dictionary = {
			"has_ring": _is_gas_giant(p_type),
			"zone": str(entry["zone"]),
		}
		var forced_preset: int = int(entry.get("palette_preset", -1))
		if forced_preset >= 0:
			extra_data["palette_preset"] = forced_preset

		var planet_index: int = _add_body(
			bodies,
			p_type,
			system_seed,
			star_index,
			p_pos,
			p_radius_dist,
			p_angle,
			extra_data
		)
		planet_indices.append(planet_index)
		if i > 0:
			_add_constellation_edge(bodies, constellation_edges, planet_indices[i - 1], planet_index)

	# 3. Spawn moons strictly AWAY from the main chain; icy moons are terminal & furthest
	var moon_segments: Array[Array] = []
	for i in range(planet_indices.size()):
		var planet_index: int = planet_indices[i]
		var p_type: String = str(placed_planets[i]["type"])
		var p_pos: Vector2 = placed_planets[i]["pos"]
		var p_radius: float = _body_diameter(p_type) * 0.5

		var chain_dirs: Array[Vector2] = []
		if i > 0:
			chain_dirs.append(((placed_planets[i - 1]["pos"] as Vector2) - p_pos).normalized())
		if i < planet_indices.size() - 1:
			chain_dirs.append(((placed_planets[i + 1]["pos"] as Vector2) - p_pos).normalized())

		var outward_dir: Vector2
		if chain_dirs.size() == 2:
			var bis: Vector2 = chain_dirs[0] + chain_dirs[1]
			outward_dir = (-bis).normalized() if bis.length_squared() > 0.04 else p_pos.normalized()
		elif chain_dirs.size() == 1:
			outward_dir = -chain_dirs[0]
		else:
			outward_dir = p_pos.normalized() if p_pos.length_squared() > 1.0 else Vector2.RIGHT
		var outward_angle: float = outward_dir.angle()

		var moon_count: int = _roll_moon_count(rng, p_type)
		var moon_angles: Array[float] = []
		var used_ice_moons: Dictionary = {}
		var prev_moon_idx: int = -1
		var prev_moon_pos: Vector2 = p_pos
		var prev_moon_is_ice: bool = false
		var branch_dir_angle: float = outward_angle

		for _m in range(moon_count):
			# Never chain another moon past an icy moon
			var chain_off_moon: bool = (prev_moon_idx >= 0) and (not prev_moon_is_ice) and (rng.randf() < 0.55)
			var anchor_idx: int = prev_moon_idx if chain_off_moon else planet_index
			var anchor_pos: Vector2 = prev_moon_pos if chain_off_moon else p_pos

			var moon_type: String = _pick_moon_type(rng, p_type, used_ice_moons)
			var is_ice_moon: bool = (moon_type == "ice" or moon_type == "ice_wind")

			var m_dist: float = MOON_BRANCH_SPACING if chain_off_moon else get_moon_spacing(p_type)
			if is_ice_moon and not chain_off_moon:
				# Direct icy moons sit further out than standard moons on the same gas giant
				m_dist += 350.0

			var dirs_for_moon: Array[Vector2] = []
			if not chain_off_moon:
				dirs_for_moon = chain_dirs

			var moon_pick: Dictionary = _pick_outward_moon_pos(
				rng,
				anchor_pos,
				p_pos,
				m_dist,
				branch_dir_angle if chain_off_moon else outward_angle,
				dirs_for_moon,
				chain_segments,
				moon_segments,
				occupied_positions,
				ZONE_FROST_MAX - 160.0,
				chain_off_moon
			)
			if not bool(moon_pick["valid"]):
				continue

			var m_pos: Vector2 = moon_pick["pos"]
			var chosen_ang: float = float(moon_pick["angle"])
			occupied_positions.append(m_pos)
			moon_segments.append([anchor_pos, m_pos])

			if not chain_off_moon:
				moon_angles.append(chosen_ang)
			branch_dir_angle = chosen_ang

			var moon_idx: int = _add_body(
				bodies,
				moon_type,
				system_seed,
				anchor_idx,
				m_pos,
				m_dist,
				chosen_ang,
				{
					"class": "moon",
					"size_px": _body_diameter("moon"),
					"render_config": get_body_render_config("moon"),
					"has_ring": false,
					"is_moon_branch": true,
					"host_planet": planet_index,
					"zone": str(placed_planets[i]["zone"]),
				}
			)
			_add_moon_branch_edge(bodies, constellation_edges, anchor_idx, moon_idx)

			# An icy moon terminates its branch so nothing is ever chained after it
			if is_ice_moon:
				prev_moon_idx = -1
				prev_moon_pos = p_pos
				prev_moon_is_ice = true
			else:
				prev_moon_idx = moon_idx
				prev_moon_pos = m_pos
				prev_moon_is_ice = false

		bodies[planet_index]["moon_angles"] = moon_angles

	# 4. Plan planetary orbit asteroid clusters AFTER all planets & moons exist
	#    (Neutron stars & Black holes spawn mineable asteroids ONLY in Inner/Outer Void;
	#     Heat gets 0; Goldilocks hard-capped at 3 total; Frost gets 2..3, rare 4 per planet)
	if is_exotic_star_type(star_type):
		for planet_index in planet_indices:
			bodies[planet_index]["max_asteroid_clusters"] = 0
		return

	var goldilocks_planets_remaining: int = 0
	for i in range(planet_indices.size()):
		if str(placed_planets[i]["zone"]) == "goldilocks":
			goldilocks_planets_remaining += 1
	var goldilocks_clusters_placed: int = 0

	for i in range(planet_indices.size()):
		var planet_index: int = planet_indices[i]
		var p_type: String = str(placed_planets[i]["type"])
		var p_pos: Vector2 = placed_planets[i]["pos"]
		var p_zone: String = str(placed_planets[i]["zone"])
		var p_radius: float = _body_diameter(p_type) * 0.5
		var p_moon_angles: Array[float] = []
		for a_var in bodies[planet_index].get("moon_angles", []):
			p_moon_angles.append(float(a_var))

		var zone_cap_for_planet: int = -1
		if p_zone == "goldilocks":
			goldilocks_planets_remaining = maxi(goldilocks_planets_remaining - 1, 0)
			var remaining_budget: int = maxi(GOLDILOCKS_ZONE_MAX_CLUSTERS - goldilocks_clusters_placed, 0)
			# Reserve at least 1 cluster slot for any remaining Goldilocks planet in this system
			zone_cap_for_planet = maxi(remaining_budget - goldilocks_planets_remaining, 0) if remaining_budget > 0 else 0

		var before_count: int = asteroid_clusters.size()
		_plan_planet_asteroid_clusters(
			rng,
			bodies,
			bodies[planet_index],
			asteroid_clusters,
			system_seed,
			planet_index,
			p_pos,
			p_radius,
			p_type,
			p_moon_angles,
			star_type,
			system_type,
			local_sector_poly,
			zone_cap_for_planet
		)
		if p_zone == "goldilocks":
			goldilocks_clusters_placed += (asteroid_clusters.size() - before_count)


func _zone_of_pos(pos: Vector2) -> String:
	var r: float = pos.length()
	if r <= ZONE_RADIATION_MAX:
		return "radiation"
	if r <= ZONE_GOLDILOCKS_MAX:
		return "goldilocks"
	if r <= ZONE_FROST_MAX:
		return "frost"
	return "void"


func _build_superimposed_constellation(
	rng: RandomNumberGenerator,
	star_type: String,
	tracker: Dictionary
) -> Array[Dictionary]:
	# 4..6 widely spaced planets forming a chord / S-wave / arc superimposed across the zones
	var target_n: int = rng.randi_range(4, 6)
	var left_n: int = rng.randi_range(1, target_n - 2)
	var right_n: int = target_n - 1 - left_n

	# Anchor sits inside Radiation (1350..2750 px), placing lava/uranium/desert in the middle of the chain
	var anchor_ang: float = rng.randf() * TAU
	var anchor_r: float = rng.randf_range(1950.0, ZONE_RADIATION_MAX - 350.0)
	var anchor: Vector2 = Vector2.from_angle(anchor_ang) * anchor_r

	var chord_ang: float = anchor_ang + PI * 0.5 + rng.randf_range(-0.55, 0.55)
	var is_s_wave: bool = rng.randf() < 0.55
	var curve_sign: float = 1.0 if rng.randf() < 0.5 else -1.0

	var pts: Array[Vector2] = [anchor]
	var segs: Array[Array] = []

	var r_wing: Dictionary = _grow_constellation_wing(
		rng, anchor, chord_ang, right_n, pts, segs, curve_sign, is_s_wave, Vector2.ZERO
	)
	var r_pts: Array[Vector2] = r_wing["pts"]
	var r_segs: Array[Array] = r_wing["segs"]
	pts.append_array(r_pts)
	segs.append_array(r_segs)

	var r_first_dir: Vector2 = (r_pts[0] - anchor).normalized() if not r_pts.is_empty() else Vector2.ZERO
	var l_sign: float = -curve_sign if is_s_wave else curve_sign
	var l_wing: Dictionary = _grow_constellation_wing(
		rng, anchor, chord_ang + PI, left_n, pts, segs, l_sign, is_s_wave, r_first_dir
	)
	var l_pts: Array[Vector2] = l_wing["pts"]

	# Ordered constellation spine: left tip -> ... -> anchor (radiation) -> ... -> right tip
	var chain: Array[Vector2] = []
	for k in range(l_pts.size() - 1, -1, -1):
		chain.append(l_pts[k])
	chain.append(anchor)
	chain.append_array(r_pts)

	# Build zone weight tables (explicit if/else for strict GDScript 4 typed arrays)
	var allow_uranium: bool = (
		star_type == "brown_dwarf"
		or star_type == "pulsar"
		or star_type == "magnetar"
		or star_type == "neutron_star"
	)
	var rad_weights: Array[Dictionary] = []
	if allow_uranium:
		rad_weights = [
			{"family": "uranium", "w": 0.34},
			{"family": "lava", "w": 0.44},
			{"family": "desert", "w": 0.22},
		]
	else:
		rad_weights = [
			{"family": "lava", "w": 0.65},
			{"family": "desert", "w": 0.35},
		]

	var gold_weights: Array[Dictionary] = []
	if star_type == "red_dwarf":
		gold_weights = [
			{"family": "earth", "w": 0.56},
			{"family": "rocky", "w": 0.44},
		]
	else:
		gold_weights = [
			{"family": "earth", "w": 0.45},
			{"family": "rocky", "w": 0.55},
		]

	var gas_only: Array[Dictionary] = [{"family": "gas_giant", "w": 1.0}]
	var frost_tip_weights: Array[Dictionary] = [
		{"family": "ice", "w": 0.68},
		{"family": "gas_giant", "w": 0.32},
	]

	var n: int = chain.size()
	var types: Array[String] = []
	var presets: Array[int] = []
	types.resize(n)
	presets.resize(n)
	for i in range(n):
		types[i] = ""
		presets[i] = -1

	# Pass 1: Assign INTERIOR nodes first (0 < i < n - 1).
	# Interior Frost nodes are strictly Gas Giants (NEVER Ice).
	var max_non_ice_r: float = 0.0
	for i in range(1, n - 1):
		var z: String = _zone_of_pos(chain[i])
		var pick: Dictionary = {}
		if z == "radiation":
			pick = _pick_unique_zone_planet(rng, rad_weights, tracker)
		elif z == "goldilocks":
			pick = _pick_unique_zone_planet(rng, gold_weights, tracker)
		else:
			pick = _pick_unique_zone_planet(rng, gas_only, tracker)
		if not pick.is_empty():
			types[i] = str(pick["type"])
			presets[i] = int(pick["palette_preset"])
			max_non_ice_r = maxf(max_non_ice_r, chain[i].length())

	# Pass 2: Assign TERMINAL endpoints (0 and n - 1), evaluating the furthest endpoint first.
	# Ice planets can ONLY spawn here and ONLY if strictly further from the star than every non-ice planet.
	var ends: Array[int] = [0]
	if n > 1:
		ends.append(n - 1)
	if ends.size() == 2 and chain[ends[1]].length_squared() > chain[ends[0]].length_squared():
		ends.reverse()

	for idx in ends:
		var z: String = _zone_of_pos(chain[idx])
		var r: float = chain[idx].length()
		var pick: Dictionary = {}
		if z == "radiation":
			pick = _pick_unique_zone_planet(rng, rad_weights, tracker)
			if not pick.is_empty():
				max_non_ice_r = maxf(max_non_ice_r, r)
		elif z == "goldilocks":
			pick = _pick_unique_zone_planet(rng, gold_weights, tracker)
			if not pick.is_empty():
				max_non_ice_r = maxf(max_non_ice_r, r)
		else:
			if r > max_non_ice_r + 120.0:
				pick = _pick_unique_zone_planet(rng, frost_tip_weights, tracker)
				if not pick.is_empty() and _is_gas_giant(str(pick["type"])):
					max_non_ice_r = maxf(max_non_ice_r, r)
			else:
				pick = _pick_unique_zone_planet(rng, gas_only, tracker)
				if not pick.is_empty():
					max_non_ice_r = maxf(max_non_ice_r, r)

		if not pick.is_empty():
			types[idx] = str(pick["type"])
			presets[idx] = int(pick["palette_preset"])

	# Assemble final contiguous chain (skipping any unassigned endpoint)
	var placed: Array[Dictionary] = []
	for i in range(n):
		if types[i] == "":
			continue
		placed.append({
			"type": types[i],
			"pos": chain[i],
			"zone": _zone_of_pos(chain[i]),
			"palette_preset": presets[i],
		})
	return placed


func _grow_constellation_wing(
	rng: RandomNumberGenerator,
	start_pt: Vector2,
	start_heading: float,
	count: int,
	existing_pts: Array[Vector2],
	existing_segs: Array[Array],
	wing_sign: float,
	is_s_wave: bool,
	opposite_first_dir: Vector2
) -> Dictionary:
	var wing_pts: Array[Vector2] = []
	var wing_segs: Array[Array] = []
	var cur: Vector2 = start_pt
	var hdg: float = start_heading
	var frost_in_wing: int = 0

	for step_i in range(count):
		var best_found: bool = false
		var best_pos: Vector2 = Vector2.ZERO
		var best_hdg: float = hdg
		var best_score: float = -INF

		for att in range(48):
			# +60% planet-to-planet spacing
			var step_len: float = rng.randf_range(4720.0, 5920.0)
			var turn: float
			if step_i == 0:
				turn = rng.randf_range(deg_to_rad(-26.0), deg_to_rad(26.0))
			else:
				var s_dir: float = wing_sign if (not is_s_wave or step_i % 2 == 0) else -wing_sign
				if att >= 28:
					s_dir = -s_dir
				turn = s_dir * rng.randf_range(deg_to_rad(14.0), deg_to_rad(52.0))

			var cand_hdg: float = hdg + turn
			var cand: Vector2 = cur + Vector2.from_angle(cand_hdg) * step_len
			var r: float = cand.length()
			if r < ZONE_RADIATION_MIN or r > ZONE_FROST_MAX - 600.0:
				continue

			# Keep bend across the central anchor smooth (<= 58 deg deflection)
			if step_i == 0 and opposite_first_dir != Vector2.ZERO:
				var d_here: Vector2 = (cand - start_pt).normalized()
				var prev_chain_dir: Vector2 = -opposite_first_dir
				var anchor_turn: float = rad_to_deg(acos(clampf(prev_chain_dir.dot(d_here), -1.0, 1.0)))
				if anchor_turn > 58.0:
					continue

			# Keep bend between consecutive segments smooth (<= 60 deg deflection)
			if step_i >= 1:
				var prev_pt: Vector2 = start_pt if step_i == 1 else wing_pts[step_i - 2]
				var d_prev: Vector2 = (cur - prev_pt).normalized()
				var d_curr: Vector2 = (cand - cur).normalized()
				var bend_deg: float = rad_to_deg(acos(clampf(d_prev.dot(d_curr), -1.0, 1.0)))
				if bend_deg > 60.0:
					continue

			# Minimum +60% spacing from every existing planet
			var min_d: float = INF
			for p in existing_pts:
				min_d = minf(min_d, cand.distance_to(p))
			for p in wing_pts:
				min_d = minf(min_d, cand.distance_to(p))
			if min_d < 4560.0:
				continue

			# Strictly zero segment crossings or near-crossings
			var crosses: bool = false
			for seg in existing_segs:
				if _segments_intersect_or_near(cur, cand, seg[0] as Vector2, seg[1] as Vector2, 640.0):
					crosses = true
					break
			if not crosses:
				for seg in wing_segs:
					if _segments_intersect_or_near(cur, cand, seg[0] as Vector2, seg[1] as Vector2, 640.0):
						crosses = true
						break
			if crosses:
				continue

			# Keep planets well clear of non-adjacent edges
			var seg_clear: float = INF
			for seg in existing_segs:
				seg_clear = minf(seg_clear, _point_segment_distance(cand, seg[0] as Vector2, seg[1] as Vector2))
			for s_i in range(wing_segs.size() - 1):
				var seg: Array = wing_segs[s_i]
				seg_clear = minf(seg_clear, _point_segment_distance(cand, seg[0] as Vector2, seg[1] as Vector2))
			if seg_clear < 2400.0:
				continue

			# Keep constellation line clear of host star center
			if _point_segment_distance(Vector2.ZERO, cur, cand) < 1440.0:
				continue

			# Max 2 Frost nodes per wing (1 interior Gas Giant + 1 terminal Ice/Gas tip)
			var cand_in_frost: bool = r > ZONE_GOLDILOCKS_MAX
			if frost_in_wing >= 2 and cand_in_frost:
				continue
			if frost_in_wing == 1 and cand_in_frost and r <= cur.length() + 560.0:
				continue

			var outward_prog: float = r - cur.length()
			var score: float = outward_prog * 0.40 + minf(min_d, 6720.0)
			if score > best_score:
				best_score = score
				best_pos = cand
				best_hdg = cand_hdg
				best_found = true

		if not best_found:
			break

		wing_segs.append([cur, best_pos])
		wing_pts.append(best_pos)
		if best_pos.length() > ZONE_GOLDILOCKS_MAX:
			frost_in_wing += 1
		cur = best_pos
		hdg = best_hdg

		# Stop wing once 2nd (outermost) Frost node is placed so it stays a terminal tip
		if frost_in_wing >= 2:
			break

	return {"pts": wing_pts, "segs": wing_segs}


func _build_black_hole_system(
	rng: RandomNumberGenerator,
	bodies: Array[Dictionary],
	constellation_edges: Array[Vector2i],
	asteroid_clusters: Array[Dictionary],
	system_seed: int
) -> void:
	# Black hole sectors have ONLY 2 zones: Heat (0 .. 4500 px) and Void (4500 .. sector boundary).
	var hole_index: int = _add_body(
		bodies,
		"black_hole",
		system_seed,
		-1,
		Vector2.ZERO,
		0.0,
		0.0,
		{"zone": "star"}
	)

	var tracker: Dictionary = {
		"used_types": {},
		"family_counts": {},
		"rocky_presets": [],
		"gas_presets": [],
	}
	var heat_weights: Array[Dictionary] = [
		{"family": "lava", "w": 0.65},
		{"family": "desert", "w": 0.35},
	]

	var heat_count: int = rng.randi_range(1, 2)
	var base_ang: float = rng.randf() * TAU
	var planet_indices: Array[int] = []

	for k in range(heat_count):
		var pick: Dictionary = _pick_unique_zone_planet(rng, heat_weights, tracker)
		if pick.is_empty():
			continue
		var p_type: String = str(pick["type"])
		var r: float = rng.randf_range(2400.0, ZONE_RADIATION_MAX - 250.0)
		var ang: float = base_ang + float(k) * PI + rng.randf_range(-0.45, 0.45)
		var p_pos: Vector2 = Vector2.from_angle(ang) * r
		var p_idx: int = _add_body(
			bodies,
			p_type,
			system_seed,
			hole_index,
			p_pos,
			r,
			ang,
			{"has_ring": false, "zone": "radiation"}
		)
		planet_indices.append(p_idx)
		if k > 0:
			_add_constellation_edge(bodies, constellation_edges, planet_indices[k - 1], p_idx)

		bodies[p_idx]["moon_angles"] = []
		bodies[p_idx]["max_asteroid_clusters"] = 0


func _pick_unique_zone_planet(
	rng: RandomNumberGenerator,
	zone_weights: Array[Dictionary],
	tracker: Dictionary
) -> Dictionary:
	var used_types: Dictionary = tracker["used_types"]
	var family_counts: Dictionary = tracker["family_counts"]
	var rocky_presets: Array = tracker["rocky_presets"]
	var gas_presets: Array = tracker["gas_presets"]

	# Filter families under their per-system cap:
	# - Multi-variant families (lava, gas_giant, ice, earth) & rocky (Bronze + Red Mars): max 2
	# - Single-skin families (desert, uranium): max 1
	var avail: Array[Dictionary] = []
	for item in zone_weights:
		var fam: String = str(item["family"])
		var cnt: int = int(family_counts.get(fam, 0))
		var max_allowed: int = 2 if (PLANET_FAMILY_VARIANTS.has(fam) or fam == "rocky") else 1
		if cnt < max_allowed:
			avail.append(item)

	if avail.is_empty():
		return {}

	var total_w: float = 0.0
	for item in avail:
		total_w += float(item["w"])
	var roll: float = rng.randf_range(0.0, maxf(total_w, 0.0001))
	var acc: float = 0.0
	var chosen_fam: String = str(avail[avail.size() - 1]["family"])
	for item in avail:
		acc += float(item["w"])
		if roll <= acc:
			chosen_fam = str(item["family"])
			break

	family_counts[chosen_fam] = int(family_counts.get(chosen_fam, 0)) + 1

	# Multi-variant families: pick an unused variant so pairs are ALWAYS distinct skins
	if PLANET_FAMILY_VARIANTS.has(chosen_fam):
		var variants: Array = PLANET_FAMILY_VARIANTS[chosen_fam]
		var remaining: Array[String] = []
		for v in variants:
			var vs: String = str(v)
			if not bool(used_types.get(vs, false)):
				remaining.append(vs)
		var chosen_type: String
		if remaining.size() == 1:
			chosen_type = remaining[0]
		elif chosen_fam == "earth":
			# Slight preference for classic earth when only 1 spawns; 2nd is guaranteed purple_earth
			chosen_type = "earth" if rng.randf() < 0.65 else "purple_earth"
		else:
			chosen_type = remaining[rng.randi() % remaining.size()]
		used_types[chosen_type] = true

		# If both gas_giant & gas_giant_vortex spawn, keep their color presets distinct too
		var preset_out: int = -1
		if chosen_fam == "gas_giant":
			var allowed_p: Array[int] = [0, 1]
			if chosen_type != "gas_giant_vortex":
				allowed_p = [0, 1, 2]
			var unused_p: Array[int] = []
			for p in allowed_p:
				if not (p in gas_presets):
					unused_p.append(p)
			var pool_p: Array[int] = allowed_p
			if not unused_p.is_empty():
				pool_p = unused_p
			preset_out = pool_p[rng.randi() % pool_p.size()]
			gas_presets.append(preset_out)

		return {"type": chosen_type, "palette_preset": preset_out}

	# Rocky: 2nd spawn is guaranteed to pick the other preset (0 = Bronze, 1 = Red Mars)
	if chosen_fam == "rocky":
		var rem_rocky: Array[int] = []
		for p in [0, 1]:
			if not (p in rocky_presets):
				rem_rocky.append(p)
		var chosen_p: int = rem_rocky[rng.randi() % rem_rocky.size()] if not rem_rocky.is_empty() else rng.randi_range(0, 1)
		rocky_presets.append(chosen_p)
		used_types["rocky"] = true
		return {"type": "rocky", "palette_preset": chosen_p}

	used_types[chosen_fam] = true
	return {"type": chosen_fam, "palette_preset": -1}

func _pick_moon_type(rng: RandomNumberGenerator, host_planet_type: String, used_ice_moons: Dictionary) -> String:
	# Icy variants can spawn as moons of gas giants (varying ice vs ice_wind); ice planets NEVER get ice moons.
	if _is_gas_giant(host_planet_type) and rng.randf() < 0.45:
		var rem_ice: Array[String] = []
		for t in ["ice", "ice_wind"]:
			if not bool(used_ice_moons.get(t, false)):
				rem_ice.append(t)
		if not rem_ice.is_empty():
			var chosen: String = rem_ice[rng.randi() % rem_ice.size()]
			used_ice_moons[chosen] = true
			return chosen
	return "moon"


func _pick_outward_moon_pos(
	rng: RandomNumberGenerator,
	anchor_pos: Vector2,
	host_planet_pos: Vector2,
	step_dist: float,
	preferred_angle: float,
	parent_chain_dirs: Array[Vector2],
	chain_segments: Array[Array],
	moon_segments: Array[Array],
	occupied: Array[Vector2],
	max_system_r: float,
	is_chained_moon: bool
) -> Dictionary:
	var best_valid: bool = false
	var best_pos: Vector2 = Vector2.ZERO
	var best_ang: float = preferred_angle
	var best_score: float = -INF
	var max_chain_dot: float = cos(deg_to_rad(58.0))
	var anchor_host_dist: float = anchor_pos.distance_to(host_planet_pos)

	for attempt in range(44):
		var cand_ang: float
		if attempt < 30:
			cand_ang = preferred_angle + rng.randf_range(-1.05, 1.05)
		else:
			cand_ang = rng.randf() * TAU

		var cand_pos: Vector2 = anchor_pos + Vector2.from_angle(cand_ang) * step_dist
		if cand_pos.length() > max_system_r:
			continue

		# Chained moons always step strictly further outward from the host planet
		if is_chained_moon and cand_pos.distance_to(host_planet_pos) < anchor_host_dist + 560.0:
			continue

		# 1. Never spawn between planets along the parent's main constellation links
		var cand_dir: Vector2 = (cand_pos - anchor_pos).normalized()
		var blocked_by_chain_dir: bool = false
		for cdir in parent_chain_dirs:
			if cand_dir.dot(cdir) > max_chain_dot:
				blocked_by_chain_dir = true
				break
		if blocked_by_chain_dir:
			continue

		# 2. Moon branch must never intersect any main-chain edge or other moon branch
		var crosses: bool = false
		for seg in chain_segments:
			if _segments_intersect_or_near(anchor_pos, cand_pos, seg[0] as Vector2, seg[1] as Vector2, 290.0):
				crosses = true
				break
		if not crosses:
			for seg in moon_segments:
				if _segments_intersect_or_near(anchor_pos, cand_pos, seg[0] as Vector2, seg[1] as Vector2, 290.0):
					crosses = true
					break
		if crosses:
			continue

		# 3. Moon body must stay well away (>= 1520 px) from EVERY main constellation segment
		var min_seg_d: float = INF
		for seg in chain_segments:
			min_seg_d = minf(min_seg_d, _point_segment_distance(cand_pos, seg[0] as Vector2, seg[1] as Vector2))
		if min_seg_d < 1520.0:
			continue

		# 4. Keep clear of all existing planets, star, and other moons
		var min_occ: float = INF
		for occ in occupied:
			min_occ = minf(min_occ, cand_pos.distance_to(occ))
		if min_occ < 1520.0:
			continue

		var align_bonus: float = cand_dir.dot(Vector2.from_angle(preferred_angle)) * 220.0
		var score: float = minf(min_seg_d, 3200.0) + minf(min_occ, 3200.0) + align_bonus
		if score > best_score:
			best_score = score
			best_pos = cand_pos
			best_ang = cand_ang
			best_valid = true

	return {"valid": best_valid, "pos": best_pos, "angle": best_ang}


func _roll_moon_count(rng: RandomNumberGenerator, planet_type: String) -> int:
	match planet_type:
		"gas_giant", "gas_giant_vortex":
			return rng.randi_range(1, 3)
		"earth", "purple_earth":
			return rng.randi_range(0, 2)
		"rocky", "desert", "ice", "ice_wind":
			return rng.randi_range(0, 1)
	return 0


func _is_gas_giant(body_type: String) -> bool:
	return body_type == "gas_giant" or body_type == "gas_giant_vortex"


func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var lsq: float = ab.length_squared()
	if lsq < 0.001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / lsq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _segments_intersect_or_near(a: Vector2, b: Vector2, c: Vector2, d: Vector2, pad: float = 200.0) -> bool:
	# Allow exact shared endpoints (adjacent chain edges or moon starting from its parent)
	if a.distance_squared_to(c) < 4.0 or a.distance_squared_to(d) < 4.0 or b.distance_squared_to(c) < 4.0 or b.distance_squared_to(d) < 4.0:
		return false
	var o1: float = (b - a).cross(c - a)
	var o2: float = (b - a).cross(d - a)
	var o3: float = (d - c).cross(a - c)
	var o4: float = (d - c).cross(b - c)
	if ((o1 > 0.0 and o2 < 0.0) or (o1 < 0.0 and o2 > 0.0)) and ((o3 > 0.0 and o4 < 0.0) or (o3 < 0.0 and o4 > 0.0)):
		return true
	if pad > 0.0:
		if _point_segment_distance(a, c, d) < pad or _point_segment_distance(b, c, d) < pad:
			return true
		if _point_segment_distance(c, a, b) < pad or _point_segment_distance(d, a, b) < pad:
			return true
	return false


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
		"red_dwarf", "brown_dwarf", "pulsar", "magnetar", "black_hole", "supermassive_black_hole", "yellow_star", "neutron_star":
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
	var index: int = bodies.size()
	var is_moon_body: bool = (str(extra.get("class", "")) == "moon") or (body_type == "moon")
	var size_key: String = "moon" if is_moon_body else body_type
	var body: Dictionary = {
		"index": index,
		"type": body_type,
		"class": "moon" if is_moon_body else _body_class(body_type),
		"parent": parent,
		"seed": get_orbit_body_seed(system_seed, index),
		"size_px": _body_diameter(size_key),
		"render_config": get_body_render_config(size_key),
		"pos": local_pos,
		"orbit_radius": orbit_radius,
		"orbit_phase": orbit_phase,
		"orbit_speed": 0.0,
		"has_ring": (not is_moon_body) and _is_gas_giant(body_type),
		"connections": PackedInt32Array(),
	}
	body.merge(extra, true)
	bodies.append(body)
	return index


func _get_cluster_gap_range(_planet_type: String) -> Vector2:
	return Vector2(PLANET_CLUSTER_GAP_MIN, PLANET_CLUSTER_GAP_MAX)


func _roll_planet_cluster_count(rng: RandomNumberGenerator) -> int:
	# Max 2..3 normally, rare 4 in one planetary orbit zone
	var roll: float = rng.randf()
	if roll >= 0.90:
		return 4
	if roll >= 0.55:
		return 3
	return 2


func _compute_poly_outer_radius(poly: PackedVector2Array, fallback_r: float) -> float:
	if poly.size() < 3:
		return fallback_r
	var max_r_sq: float = 0.0
	for v in poly:
		max_r_sq = maxf(max_r_sq, v.length_squared())
	return maxf(sqrt(max_r_sq), fallback_r)


func _is_inside_sector_with_margin(pos: Vector2, local_sector_poly: PackedVector2Array, margin: float) -> bool:
	if local_sector_poly.size() < 3:
		return pos.length() <= 27500.0 - margin
	if not Geometry2D.is_point_in_polygon(pos, local_sector_poly):
		return false
	return _inscribed_radius(local_sector_poly, pos) >= margin


func _is_valid_planet_cluster_pos(
	cand: Vector2,
	host_index: int,
	bodies: Array,
	existing_clusters: Array,
	local_sector_poly: PackedVector2Array
) -> bool:
	# Keep planetary clusters out of the Heat zone
	if cand.length() < ZONE_RADIATION_MAX + 220.0:
		return false

	# Keep inside sector boundary (planetary clusters MAY spill past ZONE_FROST_MAX into Void!)
	if local_sector_poly.size() >= 3 and not _is_inside_sector_with_margin(cand, local_sector_poly, 320.0):
		return false

	# Ample distance from every other planet and moon in the system
	for b_var in bodies:
		var b: Dictionary = b_var
		var b_idx: int = int(b.get("index", -1))
		if b_idx == host_index:
			continue
		var b_class: String = str(b.get("class", ""))
		if b_class == "star":
			continue
		var b_pos: Vector2 = b.get("pos", Vector2.ZERO)
		var b_rad: float = float(b.get("size_px", 560.0)) * 0.5
		var min_d: float = (b_rad + PLANET_CLUSTER_BODY_CLEAR) if b_class == "planet" else (b_rad + 950.0)
		if cand.distance_to(b_pos) < min_d:
			return false

	# Ample distance from every other asteroid cluster
	for c_var in existing_clusters:
		var c: Dictionary = c_var
		var c_pos: Vector2 = c["pos"]
		if cand.distance_to(c_pos) < PLANET_CLUSTER_MIN_SEP:
			return false

	return true


func _plan_planet_asteroid_clusters(
	rng: RandomNumberGenerator,
	bodies: Array,
	planet_body: Dictionary,
	asteroid_clusters: Array[Dictionary],
	system_seed: int,
	planet_index: int,
	planet_pos: Vector2,
	planet_radius: float,
	planet_type: String,
	moon_angles: Array[float],
	star_type: String,
	system_type: String,
	local_sector_poly: PackedVector2Array,
	max_override: int = -1
) -> void:
	match planet_type:
		"rocky", "desert", "lava", "lava_veins", "uranium", "earth", "purple_earth", "ice", "ice_wind", "gas_giant", "gas_giant_vortex":
			pass
		_:
			planet_body["max_asteroid_clusters"] = 0
			return

	var planet_zone: String = str(planet_body.get("zone", _zone_of_pos(planet_pos)))
	# Heat zone: no asteroids spawn here
	if planet_zone == "radiation":
		planet_body["max_asteroid_clusters"] = 0
		return

	var cluster_count: int = _roll_planet_cluster_count(rng)
	if max_override >= 0:
		cluster_count = mini(cluster_count, max_override)

	# Hard cap total Goldilocks clusters across the entire zone
	if planet_zone == "goldilocks":
		var existing_goldilocks: int = 0
		for c_var in asteroid_clusters:
			var c: Dictionary = c_var
			if not bool(c.get("is_void_cluster", false)) and str(c.get("zone", "")) == "goldilocks":
				existing_goldilocks += 1
		cluster_count = mini(cluster_count, maxi(GOLDILOCKS_ZONE_MAX_CLUSTERS - existing_goldilocks, 0))

	planet_body["max_asteroid_clusters"] = cluster_count
	if cluster_count <= 0:
		return

	var gap_range: Vector2 = _get_cluster_gap_range(planet_type)
	var used_angles: Array[float] = moon_angles.duplicate()
	var min_ang_gap: float = deg_to_rad(78.0)

	for _i in range(cluster_count):
		var placed: bool = false
		var chosen_pos: Vector2 = Vector2.ZERO
		var chosen_ang: float = 0.0

		for _attempt in range(44):
			var cand_ang: float = _pick_clear_angle_rng(rng, used_angles, min_ang_gap)
			var dist: float = planet_radius + rng.randf_range(gap_range.x, gap_range.y)
			var cand_pos: Vector2 = planet_pos + Vector2.from_angle(cand_ang) * dist
			if _is_valid_planet_cluster_pos(cand_pos, planet_index, bodies, asteroid_clusters, local_sector_poly):
				chosen_pos = cand_pos
				chosen_ang = cand_ang
				placed = true
				break

		if not placed:
			continue

		used_angles.append(chosen_ang)
		var c_index: int = asteroid_clusters.size()
		asteroid_clusters.append({
			"id": c_index,
			"index": c_index,
			"seed": hash([system_seed, "asteroid_cluster", c_index]),
			"parent_body": planet_index,
			"planet_type": planet_type,
			"zone": planet_zone, # Preserves planet zone even when overlapping Void
			"star_type": star_type,
			"system_type": system_type,
			"is_void_cluster": false,
			"pos": chosen_pos,
			"radius": PLANET_CLUSTER_RADIUS,
		})


func _ray_polygon_distance(dir: Vector2, local_sector_poly: PackedVector2Array, fallback_r: float = 27500.0) -> float:
	var n: int = local_sector_poly.size()
	if n < 3 or dir.length_squared() < 0.0001:
		return fallback_r

	var best_t: float = INF
	for i in range(n):
		var a: Vector2 = local_sector_poly[i]
		var b: Vector2 = local_sector_poly[(i + 1) % n]
		var e: Vector2 = b - a
		var denom: float = dir.cross(e)
		if absf(denom) < 0.00001:
			continue
		var t: float = a.cross(e) / denom
		var u: float = a.cross(dir) / denom
		if t > 0.0 and u >= -0.0001 and u <= 1.0001 and t < best_t:
			best_t = t

	return best_t if best_t < INF else fallback_r


func _classify_void_zone(pos: Vector2, void_start: float, local_sector_poly: PackedVector2Array) -> String:
	var r: float = pos.length()
	if r <= 0.001:
		return "inner_void"
	var wall_r: float = _ray_polygon_distance(pos / r, local_sector_poly, 27500.0)
	var inner_edge: float = void_start + 400.0
	var outer_edge: float = maxf(wall_r - VOID_CLUSTER_WALL_MARGIN, inner_edge + 1.0)
	var split_r: float = lerpf(inner_edge, outer_edge, VOID_INNER_OUTER_SPLIT)
	return "inner_void" if r < split_r else "outer_void"


func _is_valid_void_cluster_pos(
	cand: Vector2,
	void_start: float,
	bodies: Array,
	existing_clusters: Array,
	local_sector_poly: PackedVector2Array
) -> bool:
	# Must lie cleanly inside the Void zone
	if cand.length() < void_start + 400.0:
		return false

	if not _is_inside_sector_with_margin(cand, local_sector_poly, VOID_CLUSTER_WALL_MARGIN):
		return false

	# Never overlap any planet's 1500..2000 px orbital asteroid zone (even if that planet zone spills into Void)
	for b_var in bodies:
		var b: Dictionary = b_var
		var b_class: String = str(b.get("class", ""))
		if b_class == "star":
			continue
		var b_pos: Vector2 = b.get("pos", Vector2.ZERO)
		var b_rad: float = float(b.get("size_px", 560.0)) * 0.5
		if b_class == "planet":
			var excl_r: float = b_rad + PLANET_CLUSTER_GAP_MAX + PLANET_CLUSTER_RADIUS
			if cand.distance_to(b_pos) < excl_r:
				return false
		else:
			if cand.distance_to(b_pos) < b_rad + 1650.0:
				return false

	# Enlarged (+50%) spacing from other Void clusters and planetary clusters
	for c_var in existing_clusters:
		var c: Dictionary = c_var
		var c_pos: Vector2 = c["pos"]
		var is_void: bool = bool(c.get("is_void_cluster", false))
		var min_sep: float = VOID_CLUSTER_MIN_SEP if is_void else VOID_CLUSTER_PLANET_CLUSTER_SEP
		if cand.distance_to(c_pos) < min_sep:
			return false

	return true


func _plan_void_asteroid_clusters(
	rng: RandomNumberGenerator,
	bodies: Array,
	asteroid_clusters: Array[Dictionary],
	system_seed: int,
	star_type: String,
	system_type: String,
	void_start: float,
	local_sector_poly: PackedVector2Array,
	target_count: int
) -> void:
	if target_count <= 0:
		return

	var min_x: float = -27000.0
	var max_x: float = 27000.0
	var min_y: float = -27000.0
	var max_y: float = 27000.0
	if local_sector_poly.size() >= 3:
		min_x = INF
		max_x = -INF
		min_y = INF
		max_y = -INF
		for v in local_sector_poly:
			min_x = minf(min_x, v.x)
			max_x = maxf(max_x, v.x)
			min_y = minf(min_y, v.y)
			max_y = maxf(max_y, v.y)

	var void_positions: Array[Vector2] = []

	# Phase 1: Seed initial Void cluster and grow active frontier at 5250..6750 px neighbor steps
	for _seed_try in range(220):
		var cand := Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_y, max_y))
		if _is_valid_void_cluster_pos(cand, void_start, bodies, asteroid_clusters, local_sector_poly):
			void_positions.append(cand)
			var v_zone: String = _classify_void_zone(cand, void_start, local_sector_poly)
			_append_void_cluster(asteroid_clusters, system_seed, star_type, system_type, cand, v_zone)
			break

	var active: Array[int] = []
	if not void_positions.is_empty():
		active.append(0)

	while not active.is_empty() and void_positions.size() < target_count:
		var ai: int = rng.randi() % active.size()
		var base_pos: Vector2 = void_positions[active[ai]]
		var placed: bool = false

		for _step_try in range(32):
			var ang: float = rng.randf() * TAU
			var step_dist: float = rng.randf_range(VOID_CLUSTER_MIN_SEP, VOID_CLUSTER_MAX_SEP)
			var cand: Vector2 = base_pos + Vector2.from_angle(ang) * step_dist
			if _is_valid_void_cluster_pos(cand, void_start, bodies, asteroid_clusters, local_sector_poly):
				void_positions.append(cand)
				active.append(void_positions.size() - 1)
				var v_zone: String = _classify_void_zone(cand, void_start, local_sector_poly)
				_append_void_cluster(asteroid_clusters, system_seed, star_type, system_type, cand, v_zone)
				placed = true
				break

		if not placed:
			active.remove_at(ai)

	# Phase 2: Global dart-throwing across remaining pockets of the Void polygon
	for _fill_try in range(900):
		if void_positions.size() >= target_count:
			break
		var cand := Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_y, max_y))
		if _is_valid_void_cluster_pos(cand, void_start, bodies, asteroid_clusters, local_sector_poly):
			void_positions.append(cand)
			var v_zone: String = _classify_void_zone(cand, void_start, local_sector_poly)
			_append_void_cluster(asteroid_clusters, system_seed, star_type, system_type, cand, v_zone)


func _append_void_cluster(
	asteroid_clusters: Array[Dictionary],
	system_seed: int,
	star_type: String,
	system_type: String,
	pos: Vector2,
	void_zone: String = "inner_void"
) -> void:
	var c_index: int = asteroid_clusters.size()
	asteroid_clusters.append({
		"id": c_index,
		"index": c_index,
		"seed": hash([system_seed, "void_asteroid_cluster", c_index]),
		"parent_body": -1,
		"planet_type": "",
		"zone": void_zone, # "inner_void" or "outer_void"
		"star_type": star_type,
		"system_type": system_type,
		"is_void_cluster": true,
		"pos": pos,
		"radius": VOID_CLUSTER_RADIUS,
	})


func create_random_planet_cluster(
	system_seed: int,
	planet_body: Dictionary,
	existing_clusters: Array,
	new_id: int,
	bodies: Array = [],
	star_type: String = "red_dwarf",
	system_type: String = "red_dwarf_system",
	local_sector_poly: PackedVector2Array = PackedVector2Array()
) -> Dictionary:
	# Neutron stars & black holes never spawn planetary clusters
	if is_exotic_star_type(star_type) or system_type == "neutron_star_system" or system_type == "black_hole_system":
		return {}

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var planet_index: int = int(planet_body["index"])
	var planet_pos: Vector2 = planet_body["pos"]
	var planet_type: String = str(planet_body["type"])
	var planet_zone: String = str(planet_body.get("zone", _zone_of_pos(planet_pos)))
	if planet_zone == "radiation":
		return {}

	var planet_radius: float = _body_diameter(planet_type) * 0.5
	var gap_range: Vector2 = _get_cluster_gap_range(planet_type)

	var used_angles: Array[float] = []
	for a in planet_body.get("moon_angles", []):
		used_angles.append(float(a))
	for c in existing_clusters:
		if int(c.get("parent_body", -1)) == planet_index:
			var offset: Vector2 = (c["pos"] as Vector2) - planet_pos
			if offset.length_squared() > 1.0:
				used_angles.append(offset.angle())

	var min_ang_gap: float = deg_to_rad(78.0)
	for _attempt in range(44):
		var chosen_angle: float = _pick_clear_angle_rng(rng, used_angles, min_ang_gap)
		var dist: float = planet_radius + rng.randf_range(gap_range.x, gap_range.y)
		var c_pos: Vector2 = planet_pos + Vector2.from_angle(chosen_angle) * dist
		if _is_valid_planet_cluster_pos(c_pos, planet_index, bodies, existing_clusters, local_sector_poly):
			return {
				"id": new_id,
				"index": new_id,
				"seed": hash([system_seed, "asteroid_cluster_respawn", planet_index, new_id, rng.randi()]),
				"parent_body": planet_index,
				"planet_type": planet_type,
				"zone": planet_zone,
				"star_type": star_type,
				"system_type": system_type,
				"is_void_cluster": false,
				"pos": c_pos,
				"radius": PLANET_CLUSTER_RADIUS,
			}

	return {}


func create_random_void_cluster(
	system_seed: int,
	void_start: float,
	bodies: Array,
	existing_clusters: Array,
	new_id: int,
	star_type: String = "red_dwarf",
	system_type: String = "red_dwarf_system",
	local_sector_poly: PackedVector2Array = PackedVector2Array()
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var min_x: float = -27000.0
	var max_x: float = 27000.0
	var min_y: float = -27000.0
	var max_y: float = 27000.0
	if local_sector_poly.size() >= 3:
		min_x = INF
		max_x = -INF
		min_y = INF
		max_y = -INF
		for v in local_sector_poly:
			min_x = minf(min_x, v.x)
			max_x = maxf(max_x, v.x)
			min_y = minf(min_y, v.y)
			max_y = maxf(max_y, v.y)

	# Prefer stepping 5250..6750 px off an existing Void cluster first
	var existing_void_pts: Array[Vector2] = []
	for c_var in existing_clusters:
		var c: Dictionary = c_var
		if bool(c.get("is_void_cluster", false)):
			existing_void_pts.append(c["pos"] as Vector2)

	for attempt in range(180):
		var cand: Vector2
		if attempt < 60 and not existing_void_pts.is_empty():
			var base_pos: Vector2 = existing_void_pts[rng.randi() % existing_void_pts.size()]
			cand = base_pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(VOID_CLUSTER_MIN_SEP, VOID_CLUSTER_MAX_SEP)
		else:
			cand = Vector2(rng.randf_range(min_x, max_x), rng.randf_range(min_y, max_y))

		if _is_valid_void_cluster_pos(cand, void_start, bodies, existing_clusters, local_sector_poly):
			var v_zone: String = _classify_void_zone(cand, void_start, local_sector_poly)
			return {
				"id": new_id,
				"index": new_id,
				"seed": hash([system_seed, "void_cluster_respawn", new_id, rng.randi()]),
				"parent_body": -1,
				"planet_type": "",
				"zone": v_zone,
				"star_type": star_type,
				"system_type": system_type,
				"is_void_cluster": true,
				"pos": cand,
				"radius": VOID_CLUSTER_RADIUS,
			}

	return {}


func _pick_clear_angle_rng(rng: RandomNumberGenerator, used_angles: Array[float], min_gap: float) -> float:
	for _attempt in range(28):
		var candidate: float = rng.randf() * TAU
		var clear: bool = true
		for a in used_angles:
			if absf(angle_difference(candidate, a)) < min_gap:
				clear = false
				break
		if clear:
			return candidate
	return rng.randf() * TAU


# --------------------------------------------------
# GALAXY GENERATOR (ROUNDED VORONOI SECTORS + >=500 px VOID ALLOWANCE)
# --------------------------------------------------

func generate_galaxy_data(
	galaxy_index: int,
	system_count: int = 80,
	structure: GalaxyStructure = GalaxyStructure.AUTO
) -> Dictionary:
	var gal_seed: int = get_galaxy_seed(galaxy_index)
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

	var sites: PackedVector2Array = _sample_galaxy_sites(rng, resolved_structure, system_count)
	var active_count: int = sites.size()

	var ghosts: PackedVector2Array = _build_ghost_boundary_sites(rng, sites)
	var all_clip_sites := PackedVector2Array()
	all_clip_sites.append_array(sites)
	all_clip_sites.append_array(ghosts)

	var raw_polys: Array[PackedVector2Array] = []
	var neighbors_list: Array[PackedInt32Array] = []
	raw_polys.resize(active_count)
	neighbors_list.resize(active_count)

	var max_clip_dist_sq: float = (SECTOR_MIN_SEP * 3.1) * (SECTOR_MIN_SEP * 3.1)
	var box_half: float = SECTOR_MIN_SEP * 2.1

	for i in range(active_count):
		var s: Vector2 = sites[i]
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
			var d_sq: float = s.distance_squared_to(all_clip_sites[j])
			if d_sq <= max_clip_dist_sq:
				nearby.append({"idx": j, "d_sq": d_sq})
		nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d_sq"]) < float(b["d_sq"]))

		var nbs := PackedInt32Array()
		for entry in nearby:
			var j: int = int(entry["idx"])
			var o: Vector2 = all_clip_sites[j]
			var mid: Vector2 = (s + o) * 0.5
			var normal: Vector2 = o - s
			var clipped_res: Dictionary = _clip_polygon_halfplane(poly, mid, normal)
			poly = clipped_res["poly"]
			if bool(clipped_res["touched"]) and j < active_count:
				nbs.append(j)
			if poly.size() < 3:
				break

		poly = _enforce_5_to_7_convex(poly, s, SECTOR_MIN_SEP * 0.48)
		raw_polys[i] = poly
		neighbors_list[i] = nbs

	var sectors: Array[Dictionary] = []
	var systems: Array[Dictionary] = []

	var gate_idx: int = -1
	var max_dist_sq: float = -1.0
	for i in range(1, active_count):
		var d_sq: float = sites[i].length_squared()
		if d_sq > max_dist_sq:
			max_dist_sq = d_sq
			gate_idx = i

	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	var core_record: Dictionary = {}

	for i in range(active_count):
		var raw_poly: PackedVector2Array = raw_polys[i]
		var centroid: Vector2 = _polygon_centroid(raw_poly)
		var inset_poly: PackedVector2Array = _inset_polygon(raw_poly, centroid, SECTOR_INSET_FACTOR)
		var curved_poly: PackedVector2Array = _round_polygon_corners(
			inset_poly,
			SECTOR_CORNER_RATIO,
			SECTOR_CORNER_MAX_CUT,
			SECTOR_CORNER_SEGMENTS
		)

		var is_core: bool = (i == 0)
		var r_centroid: float = _inscribed_radius(curved_poly, centroid)
		var r_site: float = _inscribed_radius(curved_poly, sites[i])
		var anchor: Vector2 = Vector2.ZERO if is_core else (centroid if r_centroid >= r_site else sites[i])
		var anchor_r: float = _inscribed_radius(curved_poly, anchor)

		# Guarantee star sits inside curved_poly with >= 11500 px clearance (11000 frost + 500 allowance)
		var star_world_pos: Vector2 = anchor
		if not is_core:
			var safe_jitter_max: float = maxf(0.0, anchor_r - MIN_SECTOR_CLEARANCE)
			var jitter_r: float = minf(safe_jitter_max * 0.85, anchor_r * 0.16)
			if jitter_r > 25.0:
				for _j_try in range(8):
					var ja: float = rng.randf() * TAU
					var cand: Vector2 = anchor + Vector2(cos(ja), sin(ja)) * rng.randf_range(0.0, jitter_r)
					if _inscribed_radius(curved_poly, cand) >= MIN_SECTOR_CLEARANCE:
						star_world_pos = cand
						break

		var final_clearance: float = _inscribed_radius(curved_poly, star_world_pos)
		if final_clearance < MIN_SECTOR_CLEARANCE and final_clearance > 1.0:
			var expand: float = (MIN_SECTOR_CLEARANCE + 40.0) / final_clearance
			curved_poly = _inset_polygon(curved_poly, star_world_pos, expand)
			final_clearance = _inscribed_radius(curved_poly, star_world_pos)

		for v in curved_poly:
			min_pt = min_pt.min(v)
			max_pt = max_pt.max(v)

		var sys_seed: int = hash([gal_seed, "sector_system", i])
		var sys_type: String = "red_dwarf_system"
		var star_type: String = "red_dwarf"

		if is_core:
			sys_type = "black_hole_system"
			star_type = "supermassive_black_hole"
		elif i == gate_idx:
			sys_type = "jump_gate"
			star_type = "jump_gate"
		else:
			# Star distribution: 40% red dwarf, 20% brown dwarf, 30% neutron star, 10% black hole
			var roll: float = rng.randf()
			if roll < 0.40:
				sys_type = "red_dwarf_system"
				star_type = "red_dwarf"
			elif roll < 0.60:
				sys_type = "brown_dwarf_system"
				star_type = "brown_dwarf"
			elif roll < 0.90:
				sys_type = "neutron_star_system"
				star_type = resolve_neutron_star_subtype(sys_seed)
			else:
				sys_type = "black_hole_system"
				star_type = "black_hole"

		var sector_name: String = "SAGITTARIUS CORE" if is_core else (
			"%s-%02d" % [SECTOR_PREFIXES[i % SECTOR_PREFIXES.size()], rng.randi_range(1, 99)]
		)
		var star_seed: int = get_orbit_body_seed(sys_seed, 0)

		var sector: Dictionary = {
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
			"sector_polygon": curved_poly,
			"curved_polygon": curved_poly,
			"inscribed_radius": final_clearance,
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
	var n: int = sectors.size()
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
		min_dist_sq[i] = p0.distance_squared_to(sectors[i]["world_pos"] as Vector2)
		parent_node[i] = 0

	var edge_set: Dictionary = {}

	for _step in range(n - 1):
		var best_v: int = -1
		var best_d_sq: float = INF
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
				var d_sq: float = pv.distance_squared_to(sectors[w]["world_pos"] as Vector2)
				if d_sq < min_dist_sq[w]:
					min_dist_sq[w] = d_sq
					parent_node[w] = best_v

	var max_loop_sq: float = (SECTOR_MIN_SEP * 1.45) * (SECTOR_MIN_SEP * 1.45)
	for u in range(n):
		var pu: Vector2 = sectors[u]["world_pos"]
		var nbs: PackedInt32Array = sectors[u]["neighbors"]
		for v in nbs:
			if v <= u:
				continue
			var key := Vector2i(u, v)
			if edge_set.has(key):
				continue
			if pu.distance_squared_to(sectors[v]["world_pos"] as Vector2) <= max_loop_sq and rng.randf() < 0.14:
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
	var max_r: float = SECTOR_MIN_SEP * 5.6
	var global_rot: float = rng.randf() * TAU

	var core_n: int = 6 if structure in [
		GalaxyStructure.SPIRAL_THREE_ARMED,
		GalaxyStructure.TWIN_ARMED,
		GalaxyStructure.RING_HALO,
	] else 5
	for k in range(core_n):
		var ang: float = global_rot + (TAU * float(k) / float(core_n)) + rng.randf_range(-0.14, 0.14)
		var r: float = SECTOR_MIN_SEP * rng.randf_range(1.06, 1.18)
		_try_append_site(sites, Vector2(cos(ang), sin(ang)) * r, SECTOR_MIN_SEP * 0.98)

	var attempts: int = 0
	while sites.size() < target_count + 1 and attempts < 5500:
		attempts += 1
		var p := Vector2.ZERO

		match structure:
			GalaxyStructure.SPIRAL_THREE_ARMED:
				var arm: int = rng.randi_range(0, 2)
				var t: float = pow(rng.randf_range(0.16, 1.0), 0.85)
				var r: float = SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang: float = global_rot + (TAU * float(arm) / 3.0) + t * 2.95 + rng.randf_range(-0.34, 0.34)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.TWIN_ARMED:
				var arm: int = rng.randi_range(0, 1)
				var t: float = pow(rng.randf_range(0.14, 1.0), 0.86)
				var r: float = SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang: float = global_rot + (PI * float(arm)) + t * 3.85 + rng.randf_range(-0.38, 0.38)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.BARRED_SPIRAL:
				if rng.randf() < 0.30:
					var local_bar := Vector2(
						rng.randf_range(-max_r * 0.48, max_r * 0.48),
						rng.randf_range(-SECTOR_MIN_SEP * 0.72, SECTOR_MIN_SEP * 0.72)
					)
					p = local_bar.rotated(global_rot)
				else:
					var arm: int = rng.randi_range(0, 1)
					var t: float = rng.randf()
					var ang_start: float = 0.0 if arm == 0 else PI
					var r: float = max_r * (0.42 + t * 0.58)
					var ang: float = global_rot + ang_start + t * 2.65 + rng.randf_range(-0.30, 0.30)
					p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.FOUR_ARMED:
				var arm: int = rng.randi_range(0, 3)
				var t: float = pow(rng.randf_range(0.16, 1.0), 0.85)
				var r: float = SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang: float = global_rot + (PI * 0.5 * float(arm)) + t * 2.35 + rng.randf_range(-0.27, 0.27)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.RING_HALO:
				if rng.randf() < 0.78:
					var ang: float = rng.randf() * TAU
					var r: float = max_r * rng.randf_range(0.66, 0.98)
					p = Vector2(cos(ang), sin(ang)) * r
				else:
					var spoke: int = rng.randi_range(0, 2)
					var ang: float = global_rot + (TAU * float(spoke) / 3.0) + rng.randf_range(-0.18, 0.18)
					var r: float = max_r * rng.randf_range(0.26, 0.66)
					p = Vector2(cos(ang), sin(ang)) * r

		_try_append_site(sites, p, SECTOR_MIN_SEP)

	return sites


func _try_append_site(sites: PackedVector2Array, candidate: Vector2, min_sep: float) -> bool:
	var min_sq: float = min_sep * min_sep
	for existing in sites:
		if existing.distance_squared_to(candidate) < min_sq:
			return false
	sites.append(candidate)
	return true


func _build_ghost_boundary_sites(rng: RandomNumberGenerator, sites: PackedVector2Array) -> PackedVector2Array:
	var ghosts := PackedVector2Array()
	var active_clear_sq: float = (SECTOR_MIN_SEP * 0.98) * (SECTOR_MIN_SEP * 0.98)
	var ghost_clear_sq: float = (SECTOR_MIN_SEP * 0.72) * (SECTOR_MIN_SEP * 0.72)

	for s in sites:
		var base_a: float = rng.randf() * TAU
		for k in range(6):
			var a: float = base_a + float(k) * (TAU / 6.0)
			var g: Vector2 = s + Vector2(cos(a), sin(a)) * (SECTOR_MIN_SEP * 1.18)

			var ok: bool = true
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
# CONVEX POLYGON CLIPPING & QUADRATIC BEZIER CORNER ROUNDING
# --------------------------------------------------

func _clip_polygon_halfplane(poly: PackedVector2Array, origin: Vector2, normal: Vector2) -> Dictionary:
	var n: int = poly.size()
	if n < 3:
		return {"poly": PackedVector2Array(), "touched": false}

	var out := PackedVector2Array()
	var touched: bool = false

	for i in range(n):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		var da: float = (a - origin).dot(normal)
		var db: float = (b - origin).dot(normal)
		var in_a: bool = da <= 0.001
		var in_b: bool = db <= 0.001

		if in_a and in_b:
			out.append(b)
		elif in_a and not in_b:
			touched = true
			var t: float = da / (da - db)
			out.append(a.lerp(b, t))
		elif not in_a and in_b:
			touched = true
			var t: float = da / (da - db)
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
			var a: float = TAU * float(k) / 6.0
			pts.append(fallback_center + Vector2(cos(a), sin(a)) * fallback_r)

	if _signed_area_array(pts) < 0.0:
		pts.reverse()

	var i: int = 0
	while i < pts.size() and pts.size() > 5:
		var n: int = pts.size()
		var a: Vector2 = pts[(i - 1 + n) % n]
		var b: Vector2 = pts[i]
		var c: Vector2 = pts[(i + 1) % n]
		var cross: float = (b - a).cross(c - b)
		if cross <= 1.0:
			pts.remove_at(i)
		else:
			i += 1

	while pts.size() > 7:
		var best_i: int = 0
		var best_area: float = INF
		var n: int = pts.size()
		for idx in range(n):
			var a: Vector2 = pts[(idx - 1 + n) % n]
			var b: Vector2 = pts[idx]
			var c: Vector2 = pts[(idx + 1) % n]
			var area: float = absf((b - a).cross(c - a))
			if area < best_area:
				best_area = area
				best_i = idx
		pts.remove_at(best_i)

	while pts.size() < 5:
		var n: int = pts.size()
		var best_i: int = 0
		var best_span: float = -1.0
		for idx in range(n):
			var a: Vector2 = pts[(idx - 1 + n) % n]
			var b: Vector2 = pts[idx]
			var c: Vector2 = pts[(idx + 1) % n]
			var span: float = a.distance_to(b) + b.distance_to(c)
			if span > best_span:
				best_span = span
				best_i = idx
		var a: Vector2 = pts[(best_i - 1 + n) % n]
		var b: Vector2 = pts[best_i]
		var c: Vector2 = pts[(best_i + 1) % n]
		var p1: Vector2 = b.lerp(a, 0.16)
		var p2: Vector2 = b.lerp(c, 0.16)
		pts[best_i] = p1
		pts.insert(best_i + 1, p2)

	return PackedVector2Array(pts)


func _round_polygon_corners(
	poly: PackedVector2Array,
	corner_ratio: float = 0.22,
	max_cut: float = 5000.0,
	segments: int = 4
) -> PackedVector2Array:
	var n: int = poly.size()
	if n < 3:
		return poly

	var out := PackedVector2Array()
	var steps: int = maxi(segments, 2)

	for i in range(n):
		var a: Vector2 = poly[(i - 1 + n) % n]
		var b: Vector2 = poly[i]
		var c: Vector2 = poly[(i + 1) % n]

		var v_ba: Vector2 = a - b
		var v_bc: Vector2 = c - b
		var len_a: float = v_ba.length()
		var len_c: float = v_bc.length()
		if len_a < 1.0 or len_c < 1.0:
			out.append(b)
			continue

		var cut: float = minf(minf(len_a, len_c) * corner_ratio, max_cut)
		var p0: Vector2 = b + (v_ba / len_a) * cut
		var p2: Vector2 = b + (v_bc / len_c) * cut

		for s in range(steps + 1):
			var t: float = float(s) / float(steps)
			var mt: float = 1.0 - t
			var q: Vector2 = (mt * mt) * p0 + (2.0 * mt * t) * b + (t * t) * p2
			if out.is_empty() or out[-1].distance_squared_to(q) > 9.0:
				out.append(q)

	if out.size() >= 2 and out[0].distance_squared_to(out[-1]) <= 9.0:
		out.remove_at(out.size() - 1)
	return out


func _inset_polygon(poly: PackedVector2Array, centroid: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in range(poly.size()):
		out[i] = centroid.lerp(poly[i], factor)
	return out


func _signed_area_array(pts: Array[Vector2]) -> float:
	var area: float = 0.0
	var n: int = pts.size()
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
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
	var min_d: float = INF
	var n: int = poly.size()
	for i in range(n):
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % n]
		var ab: Vector2 = b - a
		var len_sq: float = ab.length_squared()
		if len_sq < 0.001:
			continue
		var t: float = clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		min_d = minf(min_d, center.distance_to(closest))
	return min_d if min_d < INF else SECTOR_MIN_SEP * 0.3
