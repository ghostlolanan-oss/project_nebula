extends Control
class_name GamePDA

## Project Nebula PDA UI (scripts/pda_ui.gd)
## Architecture: Free-floating zero-G HUD bays attached to the boundaries of the centered
##               2.5D top-down sliced holo ship via dynamic Line2D elastic tethers.
##               Bays can be grabbed & stretched; releasing snaps them back with damped
##               elastic spring physics while Line2D tethers lighten under tension.
## Aesthetic: Muted resting slate-lavender palette + preserved solar-yellow (#f7d154)
##            hover/active highlights + unified minimal 2 px borders everywhere + crisp pixel text.
##
## Controls:
##   I (open_inventory)  -> Open/Close PDA (Ship & Cargo / Planet PDA)
##   M (open_galaxy_map) -> Open/Close PDA on Galaxy Map tab
##   RMB / ESC           -> Cancel card pickup or close PDA

signal tab_changed(tab_id: StringName)

# ==============================================================================
# UNIFIED MINIMAL 2 PX BORDER + MUTED RESTING PALETTE + UNTOUCHED HIGHLIGHTS
# ==============================================================================
const UI_BORDER_W: float       = 2.0

const COL_VOID: Color          = Color("#080712eb")
const COL_PANEL: Color         = Color("#0d0a1ce8")
const COL_PANEL_DEEP: Color    = Color("#080712f2")
const COL_DOT: Color           = Color("#1b162cd8")

# Muted resting tones (calm dusky lavender / slate-purple)
const COL_PURPLE_DIM: Color    = Color("#332b4ae8")
const COL_PURPLE: Color        = Color("#4e426ee8")
const COL_PURPLE_MUTED: Color  = Color("#6c5d94f0")
const COL_PURPLE_GLINT: Color  = Color("#a899cc2c")
const COL_TEXT_NORMAL: Color   = Color("#a89ec2ff")
const COL_TEXT_DIM: Color      = Color("#70668aff")
const COL_TEXT_MUTED: Color    = Color("#4d4563ff")

# Preserved highlight & hover colors (untouched)
const COL_PURPLE_HI: Color     = Color("#b98effff")
const COL_YELLOW: Color        = Color("#f7d154ff")
const COL_YELLOW_HI: Color     = Color("#fff0a8ff")
const COL_WHITE: Color         = Color("#f2ecffff")

const PANEL_SHADER_PATH := "res://shaders/hud_curved_panel.gdshader"
const HOLO_SPHERE_SHADER_PATH := "res://shaders/holo_grid_sphere.gdshader"
const RESOURCE_CHUNK_SHADER_PATH := "res://shaders/resource_chunk.gdshader"

const AMMO_ICON_PATHS: Dictionary = {
	&"plasma": "res://assets/pda/icon_proj_plasma.png",
	&"nuke": "res://assets/pda/icon_proj_nuke.png",
	&"slugs": "res://assets/pda/icon_proj_slugs.png",
	&"ion_cells": "res://assets/pda/icon_proj_ion_cells.png",
	&"photonic": "res://assets/pda/icon_proj_photonic.png",
}

const WEAPON_CARD_META: Dictionary = {
	&"plasma_cannon": {"name": "PLASMA CANNON", "ammo_type": &"plasma",    "ammo_label": "PLASMA",   "max_ammo": 40, "tex": "res://assets/weapons/plasma_cannon.png"},
	&"railgun":       {"name": "RAILGUN",       "ammo_type": &"slugs",     "ammo_label": "SLUGS",    "max_ammo": 60, "tex": "res://assets/weapons/railgun.png"},
	&"photon_pulse":  {"name": "PHOTON PULSE",  "ammo_type": &"photonic",  "ammo_label": "PHOTONIC", "max_ammo": 40, "tex": "res://assets/weapons/photon_pulse.png"},
	&"mag_pulse":     {"name": "MAG PULSE",     "ammo_type": &"ion_cells", "ammo_label": "ION",      "max_ammo": 12, "tex": "res://assets/weapons/mag_pulse.png"},
}

const ICON_HEALTH_PATH := "res://assets/pda/icon_health.png"
const ICON_FUEL_PATH := "res://assets/pda/icon_fuel.png"

# Crisp 3x5 pixel bitmap font (matching minimap.gd & on_screen_hud.gd)
const GLYPHS_3X5: Dictionary = {
	"0": [7, 5, 5, 5, 7], "1": [2, 6, 2, 2, 7], "2": [7, 1, 7, 4, 7], "3": [7, 1, 7, 1, 7],
	"4": [5, 5, 7, 1, 1], "5": [7, 4, 7, 1, 7], "6": [7, 4, 7, 5, 7], "7": [7, 1, 1, 2, 2],
	"8": [7, 5, 7, 5, 7], "9": [7, 5, 7, 1, 7],
	"A": [2, 5, 7, 5, 5], "B": [6, 5, 6, 5, 6], "C": [7, 4, 4, 4, 7], "D": [6, 5, 5, 5, 6],
	"E": [7, 4, 6, 4, 7], "F": [7, 4, 6, 4, 4], "G": [7, 4, 5, 5, 7], "H": [5, 5, 7, 5, 5],
	"I": [7, 2, 2, 2, 7], "J": [1, 1, 1, 5, 7], "K": [5, 5, 6, 5, 5], "L": [4, 4, 4, 4, 7],
	"M": [5, 7, 7, 5, 5], "N": [5, 7, 7, 7, 5], "O": [7, 5, 5, 5, 7], "P": [7, 5, 7, 4, 4],
	"Q": [7, 5, 5, 7, 3], "R": [7, 5, 6, 5, 5], "S": [7, 4, 7, 1, 7], "T": [7, 2, 2, 2, 2],
	"U": [5, 5, 5, 5, 7], "V": [5, 5, 5, 5, 2], "W": [5, 5, 7, 7, 5], "X": [5, 5, 2, 5, 5],
	"Y": [5, 5, 2, 2, 2], "Z": [7, 1, 2, 4, 7], "/": [1, 1, 2, 4, 4], " ": [0, 0, 0, 0, 0],
	"-": [0, 0, 7, 0, 0], ":": [0, 2, 0, 2, 0], "[": [6, 4, 4, 4, 6], "]": [3, 1, 1, 1, 3],
	".": [0, 0, 0, 0, 2], "%": [5, 1, 2, 4, 5], "+": [0, 2, 7, 2, 0], "(": [2, 4, 4, 4, 2],
	")": [2, 1, 1, 1, 2], ",": [0, 0, 0, 2, 4], "'": [2, 2, 0, 0, 0], "!": [2, 2, 2, 0, 2],
}

# Sleek 1px-stroke stylized sci-fi pixel font (4x7 native — uppercase + lowercase a-z)
const GLYPHS_SLEEK_4X7: Dictionary = {
	"0": [6, 9, 9, 9, 9, 9, 6], "1": [2, 6, 2, 2, 2, 2, 7], "2": [6, 9, 1, 2, 4, 8, 15],
	"3": [6, 9, 1, 6, 1, 9, 6], "4": [2, 6, 10, 10, 15, 2, 2], "5": [15, 8, 14, 1, 1, 9, 6],
	"6": [6, 8, 14, 9, 9, 9, 6], "7": [15, 1, 2, 2, 4, 4, 4], "8": [6, 9, 9, 6, 9, 9, 6],
	"9": [6, 9, 9, 7, 1, 1, 6],
	"A": [6, 9, 9, 15, 9, 9, 9], "B": [14, 9, 9, 14, 9, 9, 14], "C": [6, 9, 8, 8, 8, 9, 6],
	"D": [14, 9, 9, 9, 9, 9, 14], "E": [15, 8, 8, 14, 8, 8, 15], "F": [15, 8, 8, 14, 8, 8, 8],
	"G": [6, 9, 8, 11, 9, 9, 6], "H": [9, 9, 9, 15, 9, 9, 9], "I": [7, 2, 2, 2, 2, 2, 7],
	"J": [3, 1, 1, 1, 9, 9, 6], "K": [9, 9, 10, 12, 10, 9, 9], "L": [8, 8, 8, 8, 8, 8, 15],
	"M": [9, 15, 15, 9, 9, 9, 9], "N": [9, 13, 13, 11, 11, 9, 9], "O": [6, 9, 9, 9, 9, 9, 6],
	"P": [14, 9, 9, 14, 8, 8, 8], "Q": [6, 9, 9, 9, 11, 9, 7], "R": [14, 9, 9, 14, 10, 9, 9],
	"S": [7, 8, 8, 6, 1, 1, 14], "T": [15, 4, 4, 4, 4, 4, 4], "U": [9, 9, 9, 9, 9, 9, 6],
	"V": [9, 9, 9, 9, 9, 6, 6], "W": [9, 9, 9, 9, 15, 15, 9], "X": [9, 9, 6, 6, 6, 9, 9],
	"Y": [9, 9, 6, 2, 2, 2, 2], "Z": [15, 1, 2, 4, 8, 8, 15], " ": [0, 0, 0, 0, 0, 0, 0],
	"a": [0, 0, 6, 1, 7, 9, 7], "b": [8, 8, 14, 9, 9, 9, 14], "c": [0, 0, 6, 8, 8, 8, 6],
	"d": [1, 1, 7, 9, 9, 9, 7], "e": [0, 0, 6, 9, 15, 8, 7], "f": [3, 4, 14, 4, 4, 4, 4],
	"g": [0, 0, 7, 9, 7, 1, 6], "h": [8, 8, 14, 9, 9, 9, 9], "i": [2, 0, 6, 2, 2, 2, 7],
	"j": [1, 0, 3, 1, 1, 9, 6], "k": [8, 8, 9, 10, 12, 10, 9], "l": [6, 2, 2, 2, 2, 2, 7],
	"m": [0, 0, 9, 15, 15, 9, 9], "n": [0, 0, 14, 9, 9, 9, 9], "o": [0, 0, 6, 9, 9, 9, 6],
	"p": [0, 0, 14, 9, 14, 8, 8], "q": [0, 0, 7, 9, 7, 1, 1], "r": [0, 0, 11, 12, 8, 8, 8],
	"s": [0, 0, 7, 8, 6, 1, 14], "t": [4, 4, 14, 4, 4, 4, 3], "u": [0, 0, 9, 9, 9, 9, 7],
	"v": [0, 0, 9, 9, 9, 6, 6], "w": [0, 0, 9, 9, 15, 15, 9], "x": [0, 0, 9, 6, 6, 6, 9],
	"y": [0, 0, 9, 9, 7, 1, 6], "z": [0, 0, 15, 1, 6, 8, 15],
}

# Ship & Floating Bay visual scales (0.5x ship holo, 2.0x floating bay text boxes)
const SHIP_HOLO_SCALE: float = 0.5
const FLOATING_BOX_SCALE: float = 2.0

# Base 1x slot dimensions inside the 2.0x-scaled floating bays (116x116 px on screen at 1080p)
const BAY_SLOT_SIZE_PX: float = 58.0
const CARD_VISUAL_SCALE: float = 1.16 # 55 px base card (110 px at 2x) inside 58 px base slot
const PLANET_CARD_SCALE: float = 1.40 # 67 px cards in Planet PDA Native Resources

# 3 High-Quality 240x240 2.5D Top-Down Sliced Holo Ship Silhouettes
# Anchors sit directly on each ship's hull boundaries (normalized 0..1 on the 240x240 sprite)
const SHIP_SCHEMATICS: Dictionary = {
	&"v11": {
		"name": "LIGHT INTERCEPTOR (V-11)",
		"short": "V-11",
		"tex": "res://assets/pda/pda_holo_v11_light_interceptor.png",
		"anchors": {
			"weapon": Vector2(0.45, 0.14), # Top nose weapon prongs
			"hull":   Vector2(0.36, 0.48), # Center left fuselage hull boundary
			"fuel":   Vector2(0.44, 0.85), # Bottom thruster/fuel manifold
			"active": Vector2(0.56, 0.28), # Upper-right shoulder emitter
			"mods":   Vector2(0.64, 0.50), # Middle chassis boundary
			"cargo":  Vector2(0.76, 0.68), # Lower-right wing hold boundary
		},
	},
	&"v13": {
		"name": "STRIKE CRUISER (V-13)",
		"short": "V-13",
		"tex": "res://assets/pda/pda_holo_v13_strike_cruiser.png",
		"anchors": {
			"weapon": Vector2(0.47, 0.13), # Top spearhead nose
			"hull":   Vector2(0.35, 0.48), # Center left armored core boundary
			"fuel":   Vector2(0.44, 0.86), # Bottom thruster chambers
			"active": Vector2(0.58, 0.28), # Upper-right canard/emitter
			"mods":   Vector2(0.66, 0.50), # Middle internal chassis boundary
			"cargo":  Vector2(0.76, 0.67), # Lower-right wing hold boundary
		},
	},
	&"v15": {
		"name": "HEAVY VANGUARD (V-15)",
		"short": "V-15",
		"tex": "res://assets/pda/pda_holo_v15_heavy_vanguard.png",
		"anchors": {
			"weapon": Vector2(0.46, 0.14), # Top bow mandibles
			"hull":   Vector2(0.30, 0.48), # Center left heavy hull boundary
			"fuel":   Vector2(0.42, 0.86), # Bottom triple thruster bank
			"active": Vector2(0.60, 0.28), # Upper-right shield shoulder
			"mods":   Vector2(0.70, 0.50), # Middle reactor deck boundary
			"cargo":  Vector2(0.78, 0.67), # Lower-right heavy wing bay
		},
	},
}

const RESOURCE_SHAPE_INDEX: Dictionary = {
	&"silica": 0, &"ferrum": 1, &"oxa": 2, &"ndymium": 3,
	&"hydro": 4, &"nevun": 5, &"aurum": 6,
}

# Proper chemical notation only (atomic numbers intentionally omitted from cards)
const RESOURCE_CARD_META: Dictionary = {
	&"silica":  {"sym": "Si"},
	&"ferrum":  {"sym": "Fe"},
	&"oxa":     {"sym": "O"},
	&"ndymium": {"sym": "Nd"},
	&"hydro":   {"sym": "H"},
	&"nevun":   {"sym": "Ne"},
	&"aurum":   {"sym": "Au"},
}

const HULL_ACCEPTED: Array[StringName] = [&"ferrum", &"silica", &"ndymium"]
const FUEL_ACCEPTED: Array[StringName] = [&"hydro", &"oxa", &"nevun"]

const PLANET_HOLO_PROFILES: Dictionary = {
	"earth":            {"line": Color("#48c98e"), "glow": Color("#d8fff0"), "ring": Color("#5ce6be"), "core_a": Color("#286da8"), "core_b": Color("#58d67a"), "style": 0, "has_ring": false, "res": [&"ferrum", &"hydro", &"silica", &"oxa"],     "lore": "TEMPERATE BIOSPHERE WITH SILICATE CONTINENTS AND LIQUID HYDROGEN OCEANS. HIGH ORBITAL TRAFFIC REPORTED."},
	"earth_like":       {"line": Color("#48c98e"), "glow": Color("#d8fff0"), "ring": Color("#5ce6be"), "core_a": Color("#286da8"), "core_b": Color("#58d67a"), "style": 0, "has_ring": false, "res": [&"ferrum", &"hydro", &"silica", &"oxa"],     "lore": "HABITABLE TERRESTRIAL WORLD. SURVEY DRONES CONFIRM STABLE ATMOSPHERE AND SURFACE MINERAL VEINS."},
	"purple_earth":     {"line": Color("#be86f7"), "glow": Color("#f7d154"), "ring": Color("#d8b8ff"), "core_a": Color("#3e2b7a"), "core_b": Color("#c884ff"), "style": 0, "has_ring": false, "res": [&"nevun", &"ferrum", &"silica", &"aurum"],   "lore": "EXOTIC VIOLET FLORA WORLD. UNKNOWN FREQUENCY DETECTED BENEATH CRUST. RECENT SICKLE RAIDER TRACES IN ORBIT."},
	"gas_giant":        {"line": Color("#c686f2"), "glow": Color("#f7d154"), "ring": Color("#f7d154"), "core_a": Color("#7c48ba"), "core_b": Color("#f7d154"), "style": 1, "has_ring": true,  "res": [&"hydro", &"oxa", &"nevun", &"ndymium"],     "lore": "HIGH-PRESSURE GAS COLOSSUS IDEAL FOR ORBITAL SIPHON HARVESTING. UPPER ATMOSPHERE STORMS INTERFERE WITH SENSORS."},
	"gas_giant_vortex": {"line": Color("#9472f7"), "glow": Color("#74d8f7"), "ring": Color("#d2a8ff"), "core_a": Color("#5a3ec4"), "core_b": Color("#74d8f7"), "style": 1, "has_ring": true,  "res": [&"hydro", &"nevun", &"oxa", &"ndymium"],     "lore": "HYPER-CYCLONIC GAS GIANT WITH MAGNETIC SHEAR RINGS. RICH IN HIGH-GRADE REACTOR GASES."},
	"lava":             {"line": Color("#ed5c3b"), "glow": Color("#f7d154"), "ring": Color("#ff9848"), "core_a": Color("#542024"), "core_b": Color("#ff7c2e"), "style": 2, "has_ring": false, "res": [&"ferrum", &"aurum", &"ndymium", &"silica"], "lore": "TECTONICALLY UNSTABLE MAGMA WORLD. EXTREME THERMAL OUTPUT MAKES IT PRIME FOR ORBITAL FURNACE DEPLOYMENT."},
	"lava_veins":       {"line": Color("#f57442"), "glow": Color("#ffe57a"), "ring": Color("#ffb054"), "core_a": Color("#481d26"), "core_b": Color("#ffa638"), "style": 2, "has_ring": false, "res": [&"ferrum", &"aurum", &"ndymium", &"silica"], "lore": "FRACTURED BASALT CRUST LACED WITH MOLTEN METALLIC FISSURES. HEAVY ORE DEPOSITS DETECTED."},
	"ice":              {"line": Color("#7cdcf5"), "glow": Color("#eafaff"), "ring": Color("#b2f0ff"), "core_a": Color("#3476ab"), "core_b": Color("#c8f6ff"), "style": 3, "has_ring": false, "res": [&"hydro", &"oxa", &"silica", &"ndymium"],    "lore": "CRYOGENIC GLACIAL SHELL COVERING SUB-SURFACE RESERVOIRS. CLEAN HYDROGEN EXTRACTION ZONE."},
	"ice_wind":         {"line": Color("#a4e6ff"), "glow": Color("#ffffff"), "ring": Color("#c8f4ff"), "core_a": Color("#4488ba"), "core_b": Color("#edfaff"), "style": 3, "has_ring": false, "res": [&"hydro", &"oxa", &"silica", &"nevun"],      "lore": "SUPERSONIC CRYO-STORMS SCOUR THE SURFACE. ANCIENT RESEARCH BEACON PINGING FROM NORTHERN POLE."},
	"uranium":          {"line": Color("#76e85c"), "glow": Color("#f7f27e"), "ring": Color("#a2ff78"), "core_a": Color("#2d5e3a"), "core_b": Color("#98ff52"), "style": 4, "has_ring": false, "res": [&"nevun", &"ndymium", &"ferrum", &"aurum"],  "lore": "RADIOLOGICALLY ACTIVE WORLD RICH IN ISOTOPIC CORES. HEAVY SHIELDING ADVISED FOR LOW ORBIT."},
	"desert":           {"line": Color("#ebc060"), "glow": Color("#fff0b5"), "ring": Color("#f7d154"), "core_a": Color("#9c5f2c"), "core_b": Color("#f5d273"), "style": 4, "has_ring": false, "res": [&"silica", &"ferrum", &"aurum", &"oxa"],     "lore": "ARID SILICATE DUNES AND ANCIENT DRY SEA BEDS. ABANDONED MINING OUTPOSTS SCATTERED ALONG EQUATOR."},
	"rocky":            {"line": Color("#d99a62"), "glow": Color("#ffe4b8"), "ring": Color("#e8b884"), "core_a": Color("#734538"), "core_b": Color("#e3ae78"), "style": 4, "has_ring": false, "res": [&"ferrum", &"silica", &"ndymium", &"aurum"], "lore": "AIRLESS MINERAL-DENSE PLANETOID. RICH IN RAW FERRUM AND STRUCTURAL ALLOYS."},
	"mercury_like":     {"line": Color("#d99a62"), "glow": Color("#ffe4b8"), "ring": Color("#e8b884"), "core_a": Color("#734538"), "core_b": Color("#e3ae78"), "style": 4, "has_ring": false, "res": [&"ferrum", &"ndymium", &"aurum", &"silica"], "lore": "SUN-SCORCHED METALLIC CORE WORLD. DENSE FERRUM AND AURUM DEPOSITS NEAR TERMINATOR LINE."},
	"moon":             {"line": Color("#a2a8c2"), "glow": Color("#ebefff"), "ring": Color("#b98eff"), "core_a": Color("#555c7a"), "core_b": Color("#d4daf2"), "style": 4, "has_ring": false, "res": [&"silica", &"ferrum", &"oxa", &"hydro"],     "lore": "TIDALLY LOCKED NATURAL SATELLITE. LOW GRAVITY WELL IDEAL FOR STAGING ORBITAL TURRETS."},
}

enum TabMode { SHIP_AND_CARGO, PLANET_PDA, GALAXY_MAP }

@export var hud_toggle_action: StringName = &"open_inventory"
@export var map_toggle_action: StringName = &"open_galaxy_map"
@export_enum("v11", "v13", "v15") var active_ship_id: String = "v13"
@export var credits: int = 2450
@export var civilization_tier: int = 1 # Shipyard unlocks at Tier >= 2

# Synced by player_weapon_mount.gd (`"projectile_counts" in pda`)
var projectile_counts: Dictionary = {
	&"plasma": 40,
	&"ion_cells": 10,
	&"slugs": 60,
	&"photonic": 40,
	&"nuke": 10,
}

var hull_hits: int = 4
var hull_max_hits: int = 5
var fuel_ratio: float = 0.84

var world_ref: Node = null
var ship_ref: Node2D = null
var minimap_ref: Control = null

var current_tab: TabMode = TabMode.SHIP_AND_CARGO
var _is_open: bool = false
var _time: float = 0.0
var _panel_shader: Shader = null

var _inspected_planet: Dictionary = {
	"type": "purple_earth",
	"seed": 4123,
	"sector_name": "SECTOR 04-GAMMA",
	"zone": "goldilocks",
	"has_ring": false,
}

# Shared cursor pickup state across all floating bays
var _held_item: Dictionary = {}
var _held_origin_bay: StringName = &""
var _held_origin_idx: int = -1
var _cargo_cursor: CargoCursorFollower = null

# UI References
var _root: Control
var _shell: CurvedPanel
var _btn_tab_ship: PixelButton
var _btn_tab_planet: PixelButton
var _btn_tab_galaxy: PixelButton
var _lbl_status: PixelLabel
var _ship_workspace: Control
var _planet_workspace: Control
var _galaxy_workspace: CurvedPanel
var _log_box: PixelLogBox
var _ship_stage: HoloShipStage
var _ship_header_lbl: PixelLabel
var _ship_switch_btns: Dictionary = {}

# Floating Ship Bays (6 separated free-floating bays tethered to the ship boundaries)
var _weapon_bay: WeaponHudInletBox = null
var _hull_bay: MeterInletBox = null
var _fuel_bay: MeterInletBox = null
var _ability_bay: AbilityHudInletBox = null
var _mod_slots_bay: HudSlotBay = null
var _cargo_hold_bay: HudSlotBay = null

# Planet PDA dynamic widgets
var _planet_title_lbl: PixelLabel
var _planet_info_title_lbl: PixelLabel
var _planet_lore_lbl: PixelLabel
var _planet_holo_mat: ShaderMaterial
var _chem_grid: GridContainer
var _quest_list_vb: VBoxContainer
var _ammo_buttons: Dictionary = {}


# ==============================================================================
# LIFECYCLE & PUBLIC API
# ==============================================================================
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(PANEL_SHADER_PATH):
		_panel_shader = load(PANEL_SHADER_PATH) as Shader

	_build_ui()
	_sync_fullscreen_rect()
	_sync_cargo_from_inventory()
	_set_pda_open(false)

	log_message("SYSTEM ONLINE // ALL SYSTEMS GO", COL_TEXT_NORMAL)
	log_message("INCOMING: COMMANDER VANCE", COL_YELLOW)
	log_message("'PROCEED TO SECTOR 7 FOR RECON'", COL_TEXT_NORMAL)
	log_message("DRAG BAY HEADERS TO FLEX TETHERS", COL_TEXT_DIM)
	log_message("FUEL: 84% // HULL: 80%", COL_TEXT_NORMAL)

	if Inventory != null and Inventory.has_signal(&"inventory_changed"):
		Inventory.inventory_changed.connect(_on_inventory_changed)
	if QuestManager != null:
		var q_cb := func(_qid: StringName) -> void: _refresh_quests()
		if QuestManager.has_signal(&"quest_started"):
			QuestManager.quest_started.connect(q_cb)
		if QuestManager.has_signal(&"quest_updated"):
			QuestManager.quest_updated.connect(q_cb)
		if QuestManager.has_signal(&"quest_completed"):
			QuestManager.quest_completed.connect(q_cb)

	get_viewport().size_changed.connect(_on_viewport_resized)
	call_deferred(&"_auto_wire_siblings")


func setup_pda(p_ship: Node2D, p_world: Node, p_minimap: Control = null) -> void:
	ship_ref = p_ship
	world_ref = p_world
	if p_minimap != null:
		minimap_ref = p_minimap
	_connect_external_signals()
	_sync_inspected_planet_from_world()
	_refresh_ammo_shop_labels()
	_refresh_quests()


func is_pda_open() -> bool:
	return _is_open


func set_active_ship(ship_id: StringName) -> void:
	if not SHIP_SCHEMATICS.has(ship_id):
		return
	active_ship_id = str(ship_id)
	_apply_active_ship()


func toggle_pda(target_tab: TabMode = TabMode.SHIP_AND_CARGO) -> void:
	if _is_open and current_tab == target_tab:
		_set_pda_open(false)
	else:
		_set_pda_open(true)
		_switch_tab(target_tab)


func inspect_planet(body_data: Dictionary, sector_name: String = "") -> void:
	var p_type: String = str(body_data.get("type", "purple_earth"))
	_inspected_planet = {
		"type": p_type,
		"seed": int(body_data.get("seed", 4123)),
		"sector_name": sector_name if sector_name != "" else str(_inspected_planet.get("sector_name", "SECTOR 04-GAMMA")),
		"zone": str(body_data.get("zone", "goldilocks")),
		"has_ring": bool(body_data.get("has_ring", p_type == "gas_giant" or p_type == "gas_giant_vortex")),
	}
	_refresh_planet_visuals()
	_refresh_status_bar()


func log_message(msg: String, col: Color = COL_TEXT_NORMAL) -> void:
	if _log_box == null:
		return
	var t: Dictionary = Time.get_time_dict_from_system()
	var stamp: String = "[%02d:%02d]" % [int(t["hour"]), int(t["minute"])]
	_log_box.add_entry("%s %s" % [stamp, msg], col)


func _auto_wire_siblings() -> void:
	if minimap_ref == null and get_parent() != null:
		minimap_ref = get_parent().get_node_or_null("MinimapDisplay") as Control
	if world_ref == null:
		world_ref = get_tree().current_scene
	if ship_ref == null and world_ref != null and "player_ship" in world_ref:
		ship_ref = world_ref.player_ship as Node2D
	_connect_external_signals()
	_sync_inspected_planet_from_world()
	_refresh_ammo_shop_labels()
	_refresh_quests()


func _connect_external_signals() -> void:
	if minimap_ref != null and minimap_ref.has_signal(&"planet_selected"):
		if not minimap_ref.planet_selected.is_connected(_on_map_planet_selected):
			minimap_ref.planet_selected.connect(_on_map_planet_selected)
	var mount: Node = _get_weapon_mount()
	if mount != null and mount.has_signal(&"ammo_changed"):
		if not mount.ammo_changed.is_connected(_on_weapon_ammo_changed):
			mount.ammo_changed.connect(_on_weapon_ammo_changed)
		if "ammo_counts" in mount:
			var m_counts: Dictionary = mount.ammo_counts
			for k: StringName in m_counts.keys():
				projectile_counts[k] = int(m_counts[k])
		if _weapon_bay != null:
			_weapon_bay.sync_ammo(projectile_counts)


func _get_weapon_mount() -> Node:
	if ship_ref != null and is_instance_valid(ship_ref):
		return ship_ref.get_node_or_null("WeaponMount")
	return null


func _on_map_planet_selected(body_data: Dictionary, sector_record: Dictionary) -> void:
	inspect_planet(body_data, str(sector_record.get("name", "SECTOR")))
	_set_pda_open(true)
	_switch_tab(TabMode.PLANET_PDA)


func _on_inventory_changed(res_type: StringName, new_amount: int, delta: int) -> void:
	if delta > 0:
		log_message("ACQUIRED +%d %s (TOT:%d)" % [delta, str(res_type).to_upper(), new_amount], COL_YELLOW)
	_sync_cargo_from_inventory()
	_refresh_quests()


func _on_weapon_ammo_changed(ammo_type: StringName, current: int, _max_amount: int) -> void:
	projectile_counts[ammo_type] = current
	_refresh_ammo_shop_labels()
	if _weapon_bay != null:
		_weapon_bay.sync_ammo(projectile_counts)


# ==============================================================================
# INPUT (I -> SHIP/CARGO, M -> GALAXY MAP, ESC -> CLOSE, RMB -> CANCEL PICKUP)
# ==============================================================================
func _input(event: InputEvent) -> void:
	var pressed_hud: bool = false
	var pressed_map: bool = false

	if InputMap.has_action(hud_toggle_action) and event.is_action_pressed(hud_toggle_action):
		pressed_hud = true
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_I:
		pressed_hud = true

	if InputMap.has_action(map_toggle_action) and event.is_action_pressed(map_toggle_action):
		pressed_map = true
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_M:
		pressed_map = true

	if pressed_hud:
		if _is_open and current_tab != TabMode.GALAXY_MAP:
			_set_pda_open(false)
		else:
			_set_pda_open(true)
			_switch_tab(TabMode.SHIP_AND_CARGO)
		get_viewport().set_input_as_handled()
		return

	if pressed_map:
		if _is_open and current_tab == TabMode.GALAXY_MAP:
			_set_pda_open(false)
		else:
			_set_pda_open(true)
			_switch_tab(TabMode.GALAXY_MAP)
		get_viewport().set_input_as_handled()
		return

	if _is_open and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not _held_item.is_empty():
			_cancel_pickup()
			get_viewport().set_input_as_handled()
			return

	if _is_open and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		if not _held_item.is_empty():
			_cancel_pickup()
		else:
			_set_pda_open(false)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _is_open:
		return
	_time += delta
	if _planet_holo_mat != null and current_tab == TabMode.PLANET_PDA:
		_planet_holo_mat.set_shader_parameter(&"time_val", _time)


func _set_pda_open(open: bool) -> void:
	_is_open = open
	visible = open
	if _root != null:
		_root.visible = open
	mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE

	if open:
		_sync_fullscreen_rect()
		_sync_inspected_planet_from_world()
		_sync_cargo_from_inventory()
		_refresh_ammo_shop_labels()
		_refresh_quests()
		_switch_tab(current_tab)
		if _ship_stage != null:
			_ship_stage.call_deferred(&"refresh_rest_layout")
	else:
		_cancel_pickup()
		if _ship_stage != null:
			_ship_stage.release_all_drags()
		if minimap_ref != null and minimap_ref.has_method(&"set_pda_embedded"):
			minimap_ref.set_pda_embedded(false)
			minimap_ref.visible = true


func _switch_tab(mode: TabMode) -> void:
	current_tab = mode
	_ship_workspace.visible = (mode == TabMode.SHIP_AND_CARGO)
	_planet_workspace.visible = (mode == TabMode.PLANET_PDA)
	_galaxy_workspace.visible = (mode == TabMode.GALAXY_MAP)

	_btn_tab_ship.set_active(mode == TabMode.SHIP_AND_CARGO)
	_btn_tab_planet.set_active(mode == TabMode.PLANET_PDA)
	_btn_tab_galaxy.set_active(mode == TabMode.GALAXY_MAP)

	if mode != TabMode.SHIP_AND_CARGO:
		_cancel_pickup()
		if _ship_stage != null:
			_ship_stage.release_all_drags()
	elif _ship_stage != null:
		_ship_stage.call_deferred(&"refresh_rest_layout")

	if minimap_ref != null and minimap_ref.has_method(&"set_pda_embedded"):
		if _is_open and mode == TabMode.GALAXY_MAP:
			minimap_ref.visible = true
			call_deferred(&"_sync_embedded_galaxy_rect")
		else:
			minimap_ref.set_pda_embedded(false)
			minimap_ref.visible = not _is_open

	var tab_name: StringName = &"ship" if mode == TabMode.SHIP_AND_CARGO else (&"planet" if mode == TabMode.PLANET_PDA else &"galaxy_map")
	tab_changed.emit(tab_name)


func _sync_embedded_galaxy_rect() -> void:
	if not _is_open or current_tab != TabMode.GALAXY_MAP or minimap_ref == null:
		return
	var r: Rect2 = _galaxy_workspace.get_global_rect().grow(-8.0)
	if r.size.x > 64.0 and r.size.y > 64.0:
		minimap_ref.set_pda_embedded(true, r)
		if minimap_ref.get_parent() == get_parent():
			minimap_ref.move_to_front()


func _on_viewport_resized() -> void:
	_sync_fullscreen_rect()
	if _ship_stage != null:
		_ship_stage.call_deferred(&"refresh_rest_layout")
	if _is_open and current_tab == TabMode.GALAXY_MAP:
		call_deferred(&"_sync_embedded_galaxy_rect")


func _sync_fullscreen_rect() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = vp
	if _root != null:
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_root.position = Vector2.ZERO
		_root.size = vp


# ==============================================================================
# SHARED CURSOR PICKUP / DROP / SWAP CONTROLLER ACROSS ALL FLOATING BAYS
# ==============================================================================
func _set_held_item(item: Dictionary, origin_bay: StringName, origin_idx: int) -> void:
	_held_item = item.duplicate()
	_held_origin_bay = origin_bay
	_held_origin_idx = origin_idx
	if _cargo_cursor != null:
		if _held_item.is_empty():
			_cargo_cursor.clear_held()
		else:
			_cargo_cursor.set_held(_held_item)


func _clear_held_item() -> void:
	_held_item = {}
	_held_origin_bay = &""
	_held_origin_idx = -1
	if _cargo_cursor != null:
		_cargo_cursor.clear_held()


func _cancel_pickup() -> void:
	if _held_item.is_empty():
		return
	var target_bay: HudSlotBay = _cargo_hold_bay if _held_origin_bay == &"cargo" else (_mod_slots_bay if _held_origin_bay == &"mods" else null)
	if target_bay != null and _held_origin_idx >= 0 and target_bay.get_slot_item(_held_origin_idx).is_empty():
		target_bay.set_slot_item(_held_origin_idx, _held_item)
	elif _cargo_hold_bay != null:
		_cargo_hold_bay.place_in_first_empty(_held_item)
	_clear_held_item()


func _on_bay_slot_clicked(bay_id: StringName, slot_idx: int) -> void:
	var bay: HudSlotBay = _cargo_hold_bay if bay_id == &"cargo" else _mod_slots_bay
	if bay == null:
		return
	var clicked: Dictionary = bay.get_slot_item(slot_idx)

	if not _held_item.is_empty() and bay_id == &"mods" and str(_held_item.get("kind", "resource")) == "resource":
		log_message("MOD SLOTS REQUIRE MODULE CARDS", COL_TEXT_DIM)
		return

	if _held_item.is_empty():
		if clicked.is_empty():
			return
		bay.set_slot_item(slot_idx, {})
		_set_held_item(clicked, bay_id, slot_idx)
		var lbl: String = str(clicked.get("res_id", clicked.get("item_id", "ITEM"))).to_upper()
		log_message("PICKED UP %s" % lbl, COL_YELLOW)
	else:
		var prev_target: Dictionary = clicked.duplicate()
		bay.set_slot_item(slot_idx, _held_item)
		var placed_lbl: String = str(_held_item.get("res_id", _held_item.get("item_id", "ITEM"))).to_upper()
		if prev_target.is_empty():
			var bay_name: String = "CARGO" if bay_id == &"cargo" else "MOD"
			log_message("STORED %s IN %s %02d" % [placed_lbl, bay_name, slot_idx + 1], COL_TEXT_NORMAL)
			_clear_held_item()
		else:
			_set_held_item(prev_target, bay_id, slot_idx)
			var swap_lbl: String = str(prev_target.get("res_id", prev_target.get("item_id", "ITEM"))).to_upper()
			log_message("SWAPPED WITH %s" % swap_lbl, COL_YELLOW)


func _on_weapon_bay_clicked() -> void:
	if _weapon_bay == null:
		return
	if _held_item.is_empty():
		log_message("ACTIVE WEAPON: %s" % _weapon_bay.get_weapon_name(), COL_TEXT_NORMAL)
		return
	if str(_held_item.get("kind", "resource")) != "weapon":
		log_message("WEAPONS BAY ACCEPTS WEAPON CARDS", COL_TEXT_DIM)
		return

	var prev_wid: StringName = _weapon_bay.get_weapon_id()
	var new_wid: StringName = _held_item.get("item_id", &"plasma_cannon") as StringName
	_weapon_bay.set_weapon(new_wid, projectile_counts)
	var mount: Node = _get_weapon_mount()
	if mount != null and mount.has_method(&"equip_weapon_by_id"):
		mount.equip_weapon_by_id(new_wid)
	log_message("EQUIPPED %s" % str(new_wid).to_upper(), COL_YELLOW)

	if prev_wid != new_wid and WEAPON_CARD_META.has(prev_wid):
		var prev_meta: Dictionary = WEAPON_CARD_META[prev_wid]
		_set_held_item({"kind": &"weapon", "item_id": prev_wid, "tex": str(prev_meta["tex"])}, _held_origin_bay, _held_origin_idx)
	else:
		_clear_held_item()


func _on_ability_bay_clicked() -> void:
	if _ability_bay == null:
		return
	if _held_item.is_empty():
		log_message("ACTIVE ABILITY: %s" % _ability_bay.get_ability_name(), COL_TEXT_NORMAL)
		return
	if str(_held_item.get("kind", "resource")) == "resource":
		log_message("ABILITY BAY ACCEPTS ACTIVE MODULES", COL_TEXT_DIM)
		return
	var mod_id: StringName = _held_item.get("item_id", &"module") as StringName
	_ability_bay.set_ability(str(mod_id).to_upper().replace("_", " "), str(_held_item.get("tex", "")))
	log_message("INSTALLED ABILITY: %s" % str(mod_id).to_upper(), COL_YELLOW)
	_clear_held_item()


func _on_hull_inlet_clicked() -> void:
	if _held_item.is_empty():
		log_message("HULL %d/%d // DROP FE, SI OR ND" % [hull_hits, hull_max_hits], COL_TEXT_DIM)
		return
	if str(_held_item.get("kind", "resource")) != "resource":
		log_message("HULL INLET REQUIRES ORE RESOURCES", COL_TEXT_DIM)
		return
	var rid: StringName = _held_item.get("res_id", &"") as StringName
	if not HULL_ACCEPTED.has(rid):
		log_message("%s CANNOT REINFORCE HULL" % str(rid).to_upper(), COL_TEXT_DIM)
		return
	if hull_hits >= hull_max_hits:
		log_message("HULL INTEGRITY ALREADY AT 100%", COL_TEXT_NORMAL)
		return
	_consume_one_held_resource()
	hull_hits = mini(hull_hits + 1, hull_max_hits)
	if _hull_bay != null:
		_hull_bay.set_meter(float(hull_hits) / float(hull_max_hits), "%d/%d" % [hull_hits, hull_max_hits], hull_hits, hull_max_hits)
	log_message("REINFORCED HULL WITH %s (%d/%d)" % [str(rid).to_upper(), hull_hits, hull_max_hits], COL_YELLOW)


func _on_fuel_inlet_clicked() -> void:
	if _held_item.is_empty():
		log_message("FUEL %d%% // DROP H, O OR NE" % int(roundf(fuel_ratio * 100.0)), COL_TEXT_DIM)
		return
	if str(_held_item.get("kind", "resource")) != "resource":
		log_message("FUEL BAY REQUIRES FUEL RESOURCES", COL_TEXT_DIM)
		return
	var rid: StringName = _held_item.get("res_id", &"") as StringName
	if not FUEL_ACCEPTED.has(rid):
		log_message("%s IS NOT VALID REACTOR FUEL" % str(rid).to_upper(), COL_TEXT_DIM)
		return
	if fuel_ratio >= 0.995:
		log_message("FUEL RESERVOIR ALREADY FULL", COL_TEXT_NORMAL)
		return
	_consume_one_held_resource()
	fuel_ratio = minf(fuel_ratio + 0.16, 1.0)
	if _fuel_bay != null:
		var pct: int = int(roundf(fuel_ratio * 100.0))
		_fuel_bay.set_meter(fuel_ratio, "%d%%" % pct, int(roundf(fuel_ratio * 10.0)), 10)
	log_message("REFUELED WITH %s (%d%%)" % [str(rid).to_upper(), int(roundf(fuel_ratio * 100.0))], COL_YELLOW)


func _consume_one_held_resource() -> void:
	var rid: StringName = _held_item.get("res_id", &"") as StringName
	var qty: int = int(_held_item.get("qty", 0)) - 1
	if Inventory != null and rid != &"":
		Inventory.remove_resource(rid, 1)
	if qty > 0:
		_held_item["qty"] = qty
		if _cargo_cursor != null:
			_cargo_cursor.set_held(_held_item)
	else:
		_clear_held_item()


# ==============================================================================
# UI CONSTRUCTION (UNIFIED MINIMAL 2 PX BORDERS + ZERO METAL FRAMES)
# ==============================================================================
func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_root)

	var dim: ColorRect = ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.015, 0.05, 0.74)
	_root.add_child(dim)

	# Outer Minimal Curved Shell (unified 2.0 px outline, no metal frame)
	_shell = CurvedPanel.new(_panel_shader, 14.0, UI_BORDER_W, COL_PURPLE_MUTED, COL_VOID, true, 14)
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shell.offset_left = 40
	_shell.offset_top = 28
	_shell.offset_right = -40
	_shell.offset_bottom = -28
	_root.add_child(_shell)

	var main_vbox: VBoxContainer = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 10)
	_shell.add_child(main_vbox)

	main_vbox.add_child(_build_header_bar())

	var content_holder: Control = Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(content_holder)

	_ship_workspace = _build_ship_workspace()
	_ship_workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content_holder.add_child(_ship_workspace)

	_planet_workspace = _build_planet_workspace()
	_planet_workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content_holder.add_child(_planet_workspace)

	_galaxy_workspace = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE, COL_PANEL_DEEP, true, 8)
	_galaxy_workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content_holder.add_child(_galaxy_workspace)

	_cargo_cursor = CargoCursorFollower.new(_panel_shader)
	_root.add_child(_cargo_cursor)
	if _ship_stage != null:
		_ship_stage.box_scale_changed.connect(func(sc: float) -> void:
			if _cargo_cursor != null:
				_cargo_cursor.set_visual_scale(sc)
		)
		_cargo_cursor.set_visual_scale(_ship_stage.get_box_scale())


func _build_header_bar() -> HBoxContainer:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.custom_minimum_size = Vector2(0, 34)
	bar.add_theme_constant_override("separation", 10)

	var title: PixelLabel = PixelLabel.new("PROJECT NEBULA // PDA", COL_TEXT_NORMAL, 2)
	bar.add_child(title)

	var spacer_l: Control = Control.new()
	spacer_l.custom_minimum_size = Vector2(12, 0)
	bar.add_child(spacer_l)

	_btn_tab_ship = PixelButton.new("SHIP & CARGO", _panel_shader, COL_PURPLE, COL_YELLOW, 2)
	_btn_tab_ship.pressed.connect(func() -> void: _switch_tab(TabMode.SHIP_AND_CARGO))
	bar.add_child(_btn_tab_ship)

	_btn_tab_planet = PixelButton.new("PLANET PDA", _panel_shader, COL_PURPLE, COL_YELLOW, 2)
	_btn_tab_planet.pressed.connect(func() -> void: _switch_tab(TabMode.PLANET_PDA))
	bar.add_child(_btn_tab_planet)

	_btn_tab_galaxy = PixelButton.new("GALAXY MAP", _panel_shader, COL_PURPLE, COL_YELLOW, 2)
	_btn_tab_galaxy.pressed.connect(func() -> void: _switch_tab(TabMode.GALAXY_MAP))
	bar.add_child(_btn_tab_galaxy)

	var spacer_r: Control = Control.new()
	spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer_r)

	_lbl_status = PixelLabel.new("", COL_TEXT_DIM, 2)
	bar.add_child(_lbl_status)
	_refresh_status_bar()

	var close_btn: PixelButton = PixelButton.new("X", _panel_shader, COL_PURPLE_DIM, COL_YELLOW, 2)
	close_btn.custom_minimum_size = Vector2(36, 30)
	close_btn.pressed.connect(func() -> void: _set_pda_open(false))
	bar.add_child(close_btn)

	return bar


func _refresh_status_bar() -> void:
	if _lbl_status == null:
		return
	var sec_name: String = str(_inspected_planet.get("sector_name", "SECTOR 04")).to_upper()
	_lbl_status.set_text("%dC // %s" % [credits, sec_name])


# ==============================================================================
# TAB 1: SHIP & CARGO WORKSPACE
# - Left: Log Terminal
# - Right: Centered 2.5D Holo Ship Stage with 6 Free-Floating Elastic Bays
#          attached directly to the ship's boundaries via dynamic Line2D tethers!
# ==============================================================================
func _build_ship_workspace() -> Control:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)

	# LEFT COLUMN: LOG TERMINAL
	var log_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE, COL_PANEL, true, 10)
	log_panel.custom_minimum_size = Vector2(246, 0)
	hbox.add_child(log_panel)

	var log_vb: VBoxContainer = VBoxContainer.new()
	log_vb.add_theme_constant_override("separation", 8)
	log_panel.add_child(log_vb)
	log_vb.add_child(PixelLabel.new("LOG:", COL_TEXT_NORMAL, 2))

	_log_box = PixelLogBox.new(2)
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_vb.add_child(_log_box)

	# MAIN RIGHT PANEL: FREE-FLOATING ELASTIC SHIP HOLOGRAM STAGE
	var ship_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE_MUTED, COL_PANEL, true, 10)
	ship_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(ship_panel)

	var ship_outer_vb: VBoxContainer = VBoxContainer.new()
	ship_outer_vb.add_theme_constant_override("separation", 6)
	ship_panel.add_child(ship_outer_vb)

	# Top Bar inside Ship Panel: Ship Class Title + [V-11] [V-13] [V-15] Switcher
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 30)
	top_bar.add_theme_constant_override("separation", 6)
	ship_outer_vb.add_child(top_bar)

	_ship_header_lbl = PixelLabel.new("STRIKE CRUISER (V-13)", COL_TEXT_NORMAL, 2)
	top_bar.add_child(_ship_header_lbl)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(sp)

	for sid: StringName in [&"v11", &"v13", &"v15"]:
		var sdata: Dictionary = SHIP_SCHEMATICS[sid]
		var sbtn: PixelButton = PixelButton.new(str(sdata["short"]), _panel_shader, COL_PURPLE_DIM, COL_YELLOW, 2)
		sbtn.pressed.connect(func() -> void: set_active_ship(sid))
		top_bar.add_child(sbtn)
		_ship_switch_btns[sid] = sbtn

	# Dynamic Holo Ship Stage (owns Line2D elastic tethers + 6 zero-G floating bays!)
	_ship_stage = HoloShipStage.new(_panel_shader)
	_ship_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ship_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_stage.clip_contents = true
	ship_outer_vb.add_child(_ship_stage)

	# Build the 6 HUD-styled bay contents and mount them as free-floating elastic nodes
	# hugging the ship's silhouette boundaries (Left: WEAPONS / HULL / FUEL | Right: ABILITY / MODS / CARGO)
	_weapon_bay = WeaponHudInletBox.new(_panel_shader)
	_weapon_bay.set_weapon(&"plasma_cannon", projectile_counts)
	_weapon_bay.gun_box_clicked.connect(_on_weapon_bay_clicked)
	_ship_stage.add_floating_bay("weapon", "WEAPONS", _weapon_bay, true, 0, 0.14, 0.72, Vector2(0.76, 0.98), Vector2(3.0, 3.8))

	_hull_bay = MeterInletBox.new(_panel_shader, "HULL INTEGRITY", "FE / SI / ND", ICON_HEALTH_PATH)
	_hull_bay.set_meter(float(hull_hits) / float(hull_max_hits), "%d/%d" % [hull_hits, hull_max_hits], hull_hits, hull_max_hits)
	_hull_bay.inlet_clicked.connect(_on_hull_inlet_clicked)
	_ship_stage.add_floating_bay("hull", "HULL", _hull_bay, true, 1, 0.50, 2.15, Vector2(0.84, 0.68), Vector2(3.4, 3.2))

	_fuel_bay = MeterInletBox.new(_panel_shader, "FUEL RESERVOIR", "H / O / NE", ICON_FUEL_PATH)
	_fuel_bay.set_meter(fuel_ratio, "%d%%" % int(roundf(fuel_ratio * 100.0)), int(roundf(fuel_ratio * 10.0)), 10)
	_fuel_bay.inlet_clicked.connect(_on_fuel_inlet_clicked)
	_ship_stage.add_floating_bay("fuel", "FUEL BAY", _fuel_bay, true, 2, 0.86, 3.85, Vector2(0.70, 0.92), Vector2(2.8, 3.6))

	_ability_bay = AbilityHudInletBox.new(_panel_shader)
	_ability_bay.set_ability("CRYSTAL SHIELD", "")
	_ability_bay.ability_clicked.connect(_on_ability_bay_clicked)
	_ship_stage.add_floating_bay("active", "ACTIVE ABILITY", _ability_bay, false, 0, 0.16, 1.35, Vector2(0.80, 0.74), Vector2(3.2, 3.5))

	_mod_slots_bay = HudSlotBay.new(&"mods", "MOD SLOTS", 4, 4, _panel_shader)
	_mod_slots_bay.slot_clicked.connect(_on_bay_slot_clicked)
	_ship_stage.add_floating_bay("mods", "MOD SLOTS", _mod_slots_bay, false, 1, 0.48, 2.95, Vector2(0.66, 0.88), Vector2(3.0, 3.4))

	_cargo_hold_bay = HudSlotBay.new(&"cargo", "CARGO HOLD", 6, 3, _panel_shader)
	_cargo_hold_bay.slot_clicked.connect(_on_bay_slot_clicked)
	_ship_stage.add_floating_bay("cargo", "CARGO HOLD", _cargo_hold_bay, false, 2, 0.82, 4.60, Vector2(0.74, 0.82), Vector2(3.2, 3.0))

	_apply_active_ship()
	return hbox


func _apply_active_ship() -> void:
	var key: StringName = StringName(active_ship_id)
	if not SHIP_SCHEMATICS.has(key):
		key = &"v13"
	var data: Dictionary = SHIP_SCHEMATICS[key]
	if _ship_header_lbl != null:
		_ship_header_lbl.set_text(str(data["name"]))
	if _ship_stage != null:
		_ship_stage.load_schematic(data)
	for sid: StringName in _ship_switch_btns.keys():
		var b: PixelButton = _ship_switch_btns[sid] as PixelButton
		if b != null:
			b.set_active(sid == key)
	_sync_cargo_from_inventory()


func _sync_cargo_from_inventory() -> void:
	if _cargo_hold_bay == null:
		return
	var stacks: Array[Dictionary] = []
	stacks.append({
		"kind": &"weapon",
		"item_id": &"plasma_cannon",
		"tex": "res://assets/weapons/plasma_cannon.png",
	})
	var has_inv_res: bool = false
	if Inventory != null:
		for r_key: StringName in Inventory.items.keys():
			var amt: int = int(Inventory.items[r_key])
			if amt > 0:
				stacks.append({"kind": &"resource", "res_id": r_key, "qty": amt})
				has_inv_res = true
	if not has_inv_res:
		stacks.append({"kind": &"resource", "res_id": &"ferrum", "qty": 18})
		stacks.append({"kind": &"resource", "res_id": &"hydro", "qty": 42})
		stacks.append({"kind": &"resource", "res_id": &"aurum", "qty": 9})
	_cargo_hold_bay.sync_items(stacks)


# ==============================================================================
# TAB 2: PLANET PDA WORKSPACE
# ==============================================================================
func _build_planet_workspace() -> Control:
	var main_vb: VBoxContainer = VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 10)

	var top_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE_MUTED, COL_PANEL, true, 12)
	top_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_panel.size_flags_stretch_ratio = 1.15
	main_vb.add_child(top_panel)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	top_panel.add_child(top_hb)

	var planet_box: VBoxContainer = VBoxContainer.new()
	planet_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(planet_box)

	_planet_title_lbl = PixelLabel.new("PLANET VISUAL // SECTOR 04", COL_TEXT_NORMAL, 2)
	planet_box.add_child(_planet_title_lbl)

	var planet_center: CenterContainer = CenterContainer.new()
	planet_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	planet_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	planet_box.add_child(planet_center)

	var planet_view: ColorRect = ColorRect.new()
	planet_view.custom_minimum_size = Vector2(200, 200)
	planet_view.color = Color(0.03, 0.025, 0.07, 1.0)
	if ResourceLoader.exists(HOLO_SPHERE_SHADER_PATH):
		_planet_holo_mat = ShaderMaterial.new()
		_planet_holo_mat.shader = load(HOLO_SPHERE_SHADER_PATH) as Shader
		planet_view.material = _planet_holo_mat
	planet_center.add_child(planet_view)

	var res_vb: VBoxContainer = VBoxContainer.new()
	res_vb.custom_minimum_size = Vector2(360, 0)
	res_vb.add_theme_constant_override("separation", 6)
	top_hb.add_child(res_vb)
	res_vb.add_child(PixelLabel.new("NATIVE RESOURCES:", COL_TEXT_NORMAL, 2))

	_chem_grid = GridContainer.new()
	_chem_grid.columns = 4
	_chem_grid.add_theme_constant_override("h_separation", 8)
	_chem_grid.add_theme_constant_override("v_separation", 8)
	_chem_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	res_vb.add_child(_chem_grid)

	var info_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE, COL_PANEL, true, 10)
	main_vb.add_child(info_panel)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 6)
	info_panel.add_child(info_vb)
	_planet_info_title_lbl = PixelLabel.new("PLANET INFO // SECTOR 04", COL_TEXT_NORMAL, 2)
	info_vb.add_child(_planet_info_title_lbl)
	_planet_lore_lbl = PixelLabel.new("", COL_TEXT_DIM, 2, true)
	info_vb.add_child(_planet_lore_lbl)

	var bottom_hb: HBoxContainer = HBoxContainer.new()
	bottom_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_hb.size_flags_stretch_ratio = 1.18
	bottom_hb.add_theme_constant_override("separation", 10)
	main_vb.add_child(bottom_hb)

	var quest_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_PURPLE_MUTED, COL_PANEL, true, 10)
	quest_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_panel.size_flags_stretch_ratio = 1.15
	bottom_hb.add_child(quest_panel)

	var quest_outer_vb: VBoxContainer = VBoxContainer.new()
	quest_outer_vb.add_theme_constant_override("separation", 8)
	quest_panel.add_child(quest_outer_vb)
	quest_outer_vb.add_child(PixelLabel.new("QUESTS:", COL_TEXT_NORMAL, 2))

	_quest_list_vb = VBoxContainer.new()
	_quest_list_vb.add_theme_constant_override("separation", 8)
	_quest_list_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_outer_vb.add_child(_quest_list_vb)

	var shop_grid: GridContainer = GridContainer.new()
	shop_grid.columns = 2
	shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_grid.size_flags_stretch_ratio = 1.15
	shop_grid.add_theme_constant_override("h_separation", 8)
	shop_grid.add_theme_constant_override("v_separation", 8)
	bottom_hb.add_child(shop_grid)

	shop_grid.add_child(_build_guns_shop())
	shop_grid.add_child(_build_ammo_shop())
	shop_grid.add_child(_build_orbitals_shop())
	shop_grid.add_child(_build_shipyard_window())

	_refresh_planet_visuals()
	_refresh_quests()
	return main_vb


func _refresh_planet_visuals() -> void:
	var p_type: String = str(_inspected_planet.get("type", "purple_earth"))
	var sec_name: String = str(_inspected_planet.get("sector_name", "SECTOR 04")).to_upper()
	var profile: Dictionary = PLANET_HOLO_PROFILES.get(p_type, PLANET_HOLO_PROFILES["rocky"])

	if _planet_title_lbl != null:
		_planet_title_lbl.set_text("PLANET // %s (%s)" % [sec_name, p_type.to_upper().replace("_", " ")])
	if _planet_info_title_lbl != null:
		_planet_info_title_lbl.set_text("INFO: %s // ZONE: %s" % [sec_name, str(_inspected_planet.get("zone", "GOLDILOCKS")).to_upper()])
	if _planet_lore_lbl != null:
		_planet_lore_lbl.set_text(str(profile["lore"]))

	if _planet_holo_mat != null:
		var has_ring: bool = bool(_inspected_planet.get("has_ring", bool(profile["has_ring"])))
		var seed_f: float = float(int(_inspected_planet.get("seed", 4123)) % 1000) * 0.097 + 1.0
		_planet_holo_mat.set_shader_parameter(&"pixels", 128.0)
		_planet_holo_mat.set_shader_parameter(&"render_scale", 2)
		_planet_holo_mat.set_shader_parameter(&"line_color", profile["line"])
		_planet_holo_mat.set_shader_parameter(&"glow_color", profile["glow"])
		_planet_holo_mat.set_shader_parameter(&"ring_color", profile["ring"])
		_planet_holo_mat.set_shader_parameter(&"core_color_primary", profile["core_a"])
		_planet_holo_mat.set_shader_parameter(&"core_color_secondary", profile["core_b"])
		_planet_holo_mat.set_shader_parameter(&"planet_style", int(profile["style"]))
		_planet_holo_mat.set_shader_parameter(&"seed", seed_f)
		_planet_holo_mat.set_shader_parameter(&"spin_speed", 0.05)
		_planet_holo_mat.set_shader_parameter(&"has_ring", has_ring)
		_planet_holo_mat.set_shader_parameter(&"sphere_radius", 0.28 if has_ring else 0.43)
		_planet_holo_mat.set_shader_parameter(&"alpha_mult", 1.0)

	if _chem_grid != null:
		for child: Node in _chem_grid.get_children():
			child.queue_free()
		var res_list: Array = profile["res"]
		for i: int in range(res_list.size()):
			var r_id: StringName = res_list[i] as StringName
			_chem_grid.add_child(_make_chemistry_card(r_id, COL_TEXT_DIM, float(i) * 13.7 + 2.5))


func _make_chemistry_card(res_id: StringName, col: Color, seed_val: float) -> Control:
	var wrapper: VBoxContainer = VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 4)
	wrapper.alignment = BoxContainer.ALIGNMENT_CENTER

	var display_name: String = str(res_id).to_upper()
	if Inventory != null and Inventory.RESOURCE_DATA.has(res_id):
		var rdata: Dictionary = Inventory.RESOURCE_DATA[res_id]
		display_name = str(rdata.get("name", display_name)).to_upper()
	var owned: int = Inventory.get_amount(res_id) if Inventory != null else 0

	var card_center: CenterContainer = CenterContainer.new()
	wrapper.add_child(card_center)

	var card: ResourceCard = ResourceCard.new(_panel_shader, PLANET_CARD_SCALE)
	card.set_resource(res_id, owned, seed_val)
	card_center.add_child(card)

	wrapper.add_child(PixelLabel.new(display_name, col, 1, false, true))
	return wrapper


func _refresh_quests() -> void:
	if _quest_list_vb == null:
		return
	for child: Node in _quest_list_vb.get_children():
		child.queue_free()

	if QuestManager != null and not QuestManager.active_quests.is_empty():
		for qid: StringName in QuestManager.active_quests.keys():
			var q: QuestData = QuestManager.active_quests[qid] as QuestData
			if q != null:
				var ready_tag: String = " [READY]" if QuestManager.can_complete(qid) else ""
				_quest_list_vb.add_child(DonutQuestRow.new(q.title.to_upper() + ready_tag, "ACTIVE"))

	_quest_list_vb.add_child(DonutQuestRow.new("MOCK QUEST 1: RECON SECTOR 4", "100C"))
	_quest_list_vb.add_child(DonutQuestRow.new("MOCK QUEST 2: SALVAGE SICKLE WRECKAGE", "200C"))
	_quest_list_vb.add_child(DonutQuestRow.new("MOCK QUEST 3: RECOVER DATA CORE", "350C"))


func _build_guns_shop() -> CurvedPanel:
	var panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_PURPLE, COL_PANEL, true, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	vb.add_child(PixelLabel.new("GUNS", COL_TEXT_NORMAL, 2))

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	var guns: Array[Dictionary] = [
		{"id": &"plasma_cannon", "name": "PLASMA"},
		{"id": &"railgun",       "name": "RAILGUN"},
		{"id": &"photon_pulse",  "name": "PHOTON"},
		{"id": &"mag_pulse",     "name": "MAG PULSE"},
	]
	for g: Dictionary in guns:
		var wid: StringName = g["id"] as StringName
		var wname: String = str(g["name"])
		var slot_btn: PixelButton = PixelButton.new(wname, _panel_shader, COL_PURPLE_DIM, COL_YELLOW, 2)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_btn.pressed.connect(func() -> void:
			var mount: Node = _get_weapon_mount()
			if mount != null and mount.has_method(&"equip_weapon_by_id"):
				mount.equip_weapon_by_id(wid)
			if _weapon_bay != null:
				_weapon_bay.set_weapon(wid, projectile_counts)
			log_message("EQUIPPED: %s" % wname, COL_YELLOW)
		)
		grid.add_child(slot_btn)

	return panel


func _build_ammo_shop() -> CurvedPanel:
	var panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_PURPLE, COL_PANEL, true, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)
	vb.add_child(PixelLabel.new("AMMO", COL_TEXT_NORMAL, 2))

	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)

	var ammos: Array[Dictionary] = [
		{"id": &"plasma",    "name": "PLASMA",   "pack": 10, "cost": 25},
		{"id": &"ion_cells", "name": "ION",      "pack": 2,  "cost": 40},
		{"id": &"slugs",     "name": "SLUGS",    "pack": 15, "cost": 20},
		{"id": &"photonic",  "name": "PHOTONIC", "pack": 10, "cost": 35},
	]
	for a: Dictionary in ammos:
		var aid: StringName = a["id"] as StringName
		var aname: String = str(a["name"])
		var pack_sz: int = int(a["pack"])
		var cost: int = int(a["cost"])

		var slot_btn: PixelButton = PixelButton.new(aname, _panel_shader, COL_PURPLE_DIM, COL_YELLOW, 1)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot_btn.set_meta(&"ammo_name", aname)
		slot_btn.set_meta(&"ammo_cost", cost)
		slot_btn.pressed.connect(func() -> void:
			if credits < cost:
				log_message("LOW CREDITS: %s" % aname, COL_TEXT_DIM)
				return
			credits -= cost
			_refresh_status_bar()
			var mount: Node = _get_weapon_mount()
			if mount != null and mount.has_method(&"add_ammo"):
				mount.add_ammo(aid, pack_sz)
			else:
				projectile_counts[aid] = int(projectile_counts.get(aid, 0)) + pack_sz
				_refresh_ammo_shop_labels()
				if _weapon_bay != null:
					_weapon_bay.sync_ammo(projectile_counts)
			log_message("+%d %s (-%dC)" % [pack_sz, aname, cost], COL_YELLOW)
		)
		grid.add_child(slot_btn)
		_ammo_buttons[aid] = slot_btn

	_refresh_ammo_shop_labels()
	return panel


func _refresh_ammo_shop_labels() -> void:
	for aid: StringName in _ammo_buttons.keys():
		var btn: PixelButton = _ammo_buttons[aid] as PixelButton
		if btn == null:
			continue
		var aname: String = str(btn.get_meta(&"ammo_name", str(aid).to_upper()))
		var cost: int = int(btn.get_meta(&"ammo_cost", 20))
		var cnt: int = int(projectile_counts.get(aid, 0))
		btn.set_text("%s [%d] %dC" % [aname, cnt, cost])


func _build_orbitals_shop() -> CurvedPanel:
	var panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_PURPLE, COL_PANEL, true, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	panel.add_child(vb)
	vb.add_child(PixelLabel.new("ORBITALS", COL_TEXT_NORMAL, 2))

	var cubes: Array[Dictionary] = [
		{"name": "TURRET CUBE",   "cost": 300},
		{"name": "SIPHON CUBE",   "cost": 450},
		{"name": "RESEARCH CUBE", "cost": 600},
		{"name": "FURNACE CUBE",  "cost": 750},
	]
	for c: Dictionary in cubes:
		var cname: String = str(c["name"])
		var ccost: int = int(c["cost"])
		var btn: PixelButton = PixelButton.new("%s %dC" % [cname, ccost], _panel_shader, COL_PURPLE_DIM, COL_YELLOW, 1)
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			if credits < ccost:
				log_message("LOW CREDITS: %s" % cname, COL_TEXT_DIM)
				return
			credits -= ccost
			_refresh_status_bar()
			log_message("QUEUED: %s (-%dC)" % [cname, ccost], COL_YELLOW)
		)
		vb.add_child(btn)

	return panel


func _build_shipyard_window() -> CurvedPanel:
	var panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_PURPLE_DIM, COL_PANEL, true, 8)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	vb.add_child(PixelLabel.new("SHIPYARD", COL_TEXT_NORMAL, 2, false, true))
	var status_txt: String = "[ LOCKED ]\nCIV TIER II REQ" if civilization_tier < 2 else "[ ONLINE ]\nSELECT HULL"
	vb.add_child(PixelLabel.new(status_txt, COL_TEXT_DIM if civilization_tier < 2 else COL_TEXT_NORMAL, 2, false, true))

	return panel


func _sync_inspected_planet_from_world() -> void:
	if world_ref == null or ship_ref == null or not ("system_records" in world_ref):
		return
	var ship_pos: Vector2 = ship_ref.global_position
	var best_dist_sq: float = INF
	var best_body: Dictionary = {}
	var best_sector_name: String = "SECTOR 04"

	var records: Array = world_ref.system_records
	for rec_var: Variant in records:
		var record: Dictionary = rec_var as Dictionary
		var sys_pos: Vector2 = record["world_pos"] as Vector2
		if ship_pos.distance_squared_to(sys_pos) > 35000.0 * 35000.0:
			continue
		var sys_data: Dictionary = world_ref.get_system_map_data(record)
		var bodies: Array = sys_data.get("bodies", [])
		for b_idx: int in range(1, bodies.size()):
			var b: Dictionary = bodies[b_idx] as Dictionary
			if str(b.get("class", "")) != "planet":
				continue
			var b_world: Vector2 = sys_pos + (b.get("pos", Vector2.ZERO) as Vector2)
			var d_sq: float = ship_pos.distance_squared_to(b_world)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_body = b
				best_sector_name = str(record.get("name", "SECTOR"))

	if not best_body.is_empty():
		inspect_planet(best_body, best_sector_name)


# ==============================================================================
# SHARED PIXEL BITMAP TEXT RENDERERS
# ==============================================================================
static func draw_px_text(canvas: CanvasItem, pos: Vector2, text: String, col: Color, px_scale: int = 2) -> void:
	var upper: String = text.to_upper()
	var cx: float = floorf(pos.x)
	var cy: float = floorf(pos.y)
	var s: float = float(px_scale)
	for i: int in range(upper.length()):
		var ch: String = upper.substr(i, 1)
		var rows: Array = GLYPHS_3X5.get(ch, GLYPHS_3X5[" "])
		for r: int in range(5):
			var bits: int = int(rows[r])
			if (bits & 4) != 0:
				canvas.draw_rect(Rect2(cx, cy + float(r) * s, s, s), col, true)
			if (bits & 2) != 0:
				canvas.draw_rect(Rect2(cx + s, cy + float(r) * s, s, s), col, true)
			if (bits & 1) != 0:
				canvas.draw_rect(Rect2(cx + s * 2.0, cy + float(r) * s, s, s), col, true)
		cx += s * 4.0


static func measure_px_text(text: String, px_scale: int = 2, char_gap: int = -1) -> float:
	if text.is_empty():
		return 0.0
	var gap: int = px_scale if char_gap < 0 else char_gap
	return float(text.length() * (3 * px_scale) + (text.length() - 1) * gap)


static func draw_px_text_tight(canvas: CanvasItem, pos: Vector2, text: String, col: Color, px_scale: int = 2, char_gap: int = 1) -> void:
	var upper: String = text.to_upper()
	var cx: float = floorf(pos.x)
	var cy: float = floorf(pos.y)
	var s: float = float(px_scale)
	var step: float = s * 3.0 + float(char_gap)
	for i: int in range(upper.length()):
		var ch: String = upper.substr(i, 1)
		var rows: Array = GLYPHS_3X5.get(ch, GLYPHS_3X5[" "])
		for r: int in range(5):
			var bits: int = int(rows[r])
			if (bits & 4) != 0:
				canvas.draw_rect(Rect2(cx, cy + float(r) * s, s, s), col, true)
			if (bits & 2) != 0:
				canvas.draw_rect(Rect2(cx + s, cy + float(r) * s, s, s), col, true)
			if (bits & 1) != 0:
				canvas.draw_rect(Rect2(cx + s * 2.0, cy + float(r) * s, s, s), col, true)
		cx += step


static func measure_sleek_px_text(text: String, px_scale: int = 1, char_gap: int = 1) -> float:
	if text.is_empty():
		return 0.0
	return float(text.length() * (4 * px_scale) + (text.length() - 1) * char_gap)


static func draw_sleek_px_text(canvas: CanvasItem, pos: Vector2, text: String, col: Color, px_scale: int = 1, char_gap: int = 1) -> void:
	var cx: float = floorf(pos.x)
	var cy: float = floorf(pos.y)
	var s: float = float(px_scale)
	var step: float = s * 4.0 + float(char_gap)
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var rows: Array = GLYPHS_SLEEK_4X7.get(ch, GLYPHS_SLEEK_4X7[" "])
		for r: int in range(7):
			var bits: int = int(rows[r])
			if (bits & 8) != 0:
				canvas.draw_rect(Rect2(cx, cy + float(r) * s, s, s), col, true)
			if (bits & 4) != 0:
				canvas.draw_rect(Rect2(cx + s, cy + float(r) * s, s, s), col, true)
			if (bits & 2) != 0:
				canvas.draw_rect(Rect2(cx + s * 2.0, cy + float(r) * s, s, s), col, true)
			if (bits & 1) != 0:
				canvas.draw_rect(Rect2(cx + s * 3.0, cy + float(r) * s, s, s), col, true)
		cx += step


# ==============================================================================
# CUSTOM CONTROL 1: UNIFIED MINIMAL 2 PX CURVED PANEL
# ==============================================================================
class CurvedPanel extends MarginContainer:
	var _bg_rect: ColorRect
	var _mat: ShaderMaterial
	var _corner_radius: float
	var _border_w: float
	var _border_col: Color
	var _fill_col: Color
	var _dot_grid: bool

	func _init(
		shader: Shader,
		radius: float = 12.0,
		border_width: float = GamePDA.UI_BORDER_W,
		border_col: Color = COL_PURPLE,
		fill_col: Color = COL_PANEL,
		dot_grid: bool = true,
		pad: int = 10
	) -> void:
		_corner_radius = radius
		_border_w = border_width
		_border_col = border_col
		_fill_col = fill_col
		_dot_grid = dot_grid
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_theme_constant_override("margin_left", pad)
		add_theme_constant_override("margin_right", pad)
		add_theme_constant_override("margin_top", pad)
		add_theme_constant_override("margin_bottom", pad)

		_bg_rect = ColorRect.new()
		_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg_rect.show_behind_parent = true
		if shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = shader
			_mat.set_shader_parameter(&"corner_radius", _corner_radius)
			_mat.set_shader_parameter(&"border_width", _border_w)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0 if _dot_grid else 0.0)
			_mat.set_shader_parameter(&"fill_color", _fill_col)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", _border_col)
			_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg_rect.material = _mat
		else:
			_bg_rect.color = _fill_col
		add_child(_bg_rect)
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_border_color(col: Color) -> void:
		_border_col = col
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", col)

	func _sync_bg() -> void:
		if _bg_rect == null:
			return
		_bg_rect.position = Vector2.ZERO
		_bg_rect.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)


# ==============================================================================
# CUSTOM CONTROL 2: PIXEL BITMAP LABEL
# ==============================================================================
class PixelLabel extends Control:
	var _text: String = ""
	var _color: Color = COL_TEXT_NORMAL
	var _scale: int = 2
	var _wrap: bool = false
	var _center: bool = false
	var _lines: PackedStringArray = PackedStringArray()

	func _init(txt: String, col: Color = COL_TEXT_NORMAL, px_scale: int = 2, wrap: bool = false, center: bool = false) -> void:
		_text = txt
		_color = col
		_scale = px_scale
		_wrap = wrap
		_center = center
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_rebuild_lines()
		resized.connect(_rebuild_lines)

	func set_text(txt: String) -> void:
		_text = txt
		_rebuild_lines()

	func _rebuild_lines() -> void:
		_lines.clear()
		var line_h: float = float(5 * _scale + 4)
		if not _wrap:
			var raw_lines: PackedStringArray = _text.split("\n")
			var max_w: float = 0.0
			for rl: String in raw_lines:
				_lines.append(rl)
				max_w = maxf(max_w, GamePDA.measure_px_text(rl, _scale))
			custom_minimum_size = Vector2(max_w + 4.0, float(maxi(_lines.size(), 1)) * line_h)
		else:
			var avail_w: float = maxf(size.x, 140.0)
			var max_chars: int = maxi(int(floorf(avail_w / float(4 * _scale))), 8)
			for para: String in _text.split("\n"):
				var words: PackedStringArray = para.split(" ")
				var cur: String = ""
				for w: String in words:
					if cur.is_empty():
						cur = w
					elif cur.length() + 1 + w.length() <= max_chars:
						cur += " " + w
					else:
						_lines.append(cur)
						cur = w
				if not cur.is_empty():
					_lines.append(cur)
			custom_minimum_size = Vector2(0.0, float(maxi(_lines.size(), 1)) * line_h)
		queue_redraw()

	func _draw() -> void:
		var line_h: float = float(5 * _scale + 4)
		var y: float = 2.0
		for ln: String in _lines:
			var x: float = 0.0
			if _center:
				x = floorf((size.x - GamePDA.measure_px_text(ln, _scale)) * 0.5)
			GamePDA.draw_px_text(self, Vector2(maxf(x, 0.0), y), ln, _color, _scale)
			y += line_h


# ==============================================================================
# CUSTOM CONTROL 3: UNIFIED 2 PX CURVED PIXEL-TEXT BUTTON
# ==============================================================================
class PixelButton extends Control:
	signal pressed()

	var _text: String = ""
	var _scale: int = 2
	var _border_idle: Color
	var _border_active: Color
	var _hovered: bool = false
	var _active: bool = false
	var _bg: ColorRect
	var _mat: ShaderMaterial

	func _init(txt: String, shader: Shader, border_idle: Color = COL_PURPLE, border_active: Color = COL_YELLOW, px_scale: int = 2) -> void:
		_text = txt
		_scale = px_scale
		_border_idle = border_idle
		_border_active = border_active
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		if shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = shader
			_mat.set_shader_parameter(&"corner_radius", 8.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_mat.set_shader_parameter(&"fill_color", Color("#0f0c1ef0"))
			_mat.set_shader_parameter(&"border_color", _border_idle)
			_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _mat
		add_child(_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_visual())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_visual())
		resized.connect(_sync_bg)
		set_text(txt)

	func set_text(txt: String) -> void:
		_text = txt
		var w: float = GamePDA.measure_px_text(_text, _scale) + 20.0
		var h: float = float(5 * _scale) + 14.0
		custom_minimum_size = Vector2(maxf(w, 42.0), maxf(h, 24.0))
		call_deferred(&"_sync_bg")
		queue_redraw()

	func set_active(act: bool) -> void:
		_active = act
		_refresh_visual()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _sync_bg() -> void:
		if _bg == null:
			return
		_bg.position = Vector2.ZERO
		_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)

	func _refresh_visual() -> void:
		if _mat != null:
			var bcol: Color = _border_active if (_active or _hovered) else _border_idle
			var fcol: Color = Color("#1d1638f5") if (_active or _hovered) else Color("#0f0c1ef0")
			_mat.set_shader_parameter(&"border_color", bcol)
			_mat.set_shader_parameter(&"fill_color", fcol)
		queue_redraw()

	func _draw() -> void:
		var tw: float = GamePDA.measure_px_text(_text, _scale)
		var th: float = float(5 * _scale)
		var px: float = floorf((size.x - tw) * 0.5)
		var py: float = floorf((size.y - th) * 0.5)
		var tcol: Color = COL_YELLOW if (_active or _hovered) else COL_TEXT_NORMAL
		GamePDA.draw_px_text(self, Vector2(px, py), _text, tcol, _scale)


# ==============================================================================
# DRAGGABLE BAY HEADER BAR (CLICK TO COLLAPSE/EXPAND, DRAG TO STRETCH ELASTICALLY!)
# ==============================================================================
class DraggableBayHeader extends Control:
	signal toggled()
	signal drag_started(global_mouse: Vector2)
	signal drag_moved(global_mouse: Vector2)
	signal drag_ended(release_vel: Vector2)

	var _text: String = ""
	var _hovered: bool = false
	var _pressing: bool = false
	var _dragging: bool = false
	var _press_global: Vector2 = Vector2.ZERO
	var _last_global: Vector2 = Vector2.ZERO
	var _smooth_vel: Vector2 = Vector2.ZERO
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null

	func _init(txt: String, shader: Shader) -> void:
		_text = txt
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		custom_minimum_size = Vector2(120.0, 24.0)

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		if shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = shader
			_mat.set_shader_parameter(&"corner_radius", 7.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_mat.set_shader_parameter(&"fill_color", Color("#0f0c1ef0"))
			_mat.set_shader_parameter(&"border_color", COL_PURPLE)
			_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _mat
		add_child(_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_visual())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_visual())
		resized.connect(_sync_bg)
		set_text(txt)

	func set_text(txt: String) -> void:
		_text = txt
		var w: float = GamePDA.measure_px_text(_text, 2) + 34.0
		custom_minimum_size = Vector2(maxf(w, 120.0), 24.0)
		call_deferred(&"_sync_bg")
		queue_redraw()

	func force_release() -> void:
		if _dragging:
			_dragging = false
			drag_ended.emit(Vector2.ZERO)
		_pressing = false
		_refresh_visual()

	func set_local_border_width(bw: float) -> void:
		if _mat != null:
			_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func _sync_bg() -> void:
		if _bg == null:
			return
		_bg.position = Vector2.ZERO
		_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)

	func _refresh_visual() -> void:
		if _mat != null:
			var hi: bool = _hovered or _dragging
			_mat.set_shader_parameter(&"border_color", COL_YELLOW if hi else COL_PURPLE)
			_mat.set_shader_parameter(&"fill_color", Color("#1d1638f5") if hi else Color("#0f0c1ef0"))
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_pressing = true
					_dragging = false
					_press_global = get_global_mouse_position()
					_last_global = _press_global
					_smooth_vel = Vector2.ZERO
					accept_event()
				elif _pressing:
					var was_drag: bool = _dragging
					_pressing = false
					_dragging = false
					_refresh_visual()
					if was_drag:
						drag_ended.emit(_smooth_vel)
					else:
						toggled.emit()
					accept_event()
		elif event is InputEventMouseMotion and _pressing:
			var cur_g: Vector2 = get_global_mouse_position()
			var dt: float = maxf(get_process_delta_time(), 0.004)
			var inst_v: Vector2 = (cur_g - _last_global) / dt
			_smooth_vel = _smooth_vel.lerp(inst_v, 0.35)
			_last_global = cur_g
			if not _dragging and cur_g.distance_to(_press_global) >= 5.0:
				_dragging = true
				_refresh_visual()
				drag_started.emit(_press_global)
			if _dragging:
				drag_moved.emit(cur_g)
			accept_event()

	func _draw() -> void:
		var hi: bool = _hovered or _dragging
		var tcol: Color = COL_YELLOW if hi else COL_TEXT_NORMAL
		var py: float = floorf((size.y - 10.0) * 0.5)
		GamePDA.draw_px_text(self, Vector2(10.0, py), _text, tcol, 2)

		# Subtle 3x2 drag grip dots on the right end of the header bar
		var dot_col: Color = COL_YELLOW if hi else COL_TEXT_MUTED
		var gx: float = size.x - 16.0
		var gy: float = floorf(size.y * 0.5) - 3.0
		for row: int in range(2):
			for col_i: int in range(3):
				draw_rect(Rect2(gx + float(col_i) * 4.0, gy + float(row) * 4.0, 2.0, 2.0), dot_col, true)


# ==============================================================================
# CUSTOM CONTROL 4: PIXEL LOG TERMINAL
# ==============================================================================
class PixelLogBox extends Control:
	var _entries: Array[Dictionary] = []
	var _scale: int = 2

	func _init(px_scale: int = 2) -> void:
		_scale = px_scale
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func add_entry(txt: String, col: Color) -> void:
		_entries.append({"text": txt, "col": col})
		if _entries.size() > 28:
			_entries.remove_at(0)
		queue_redraw()

	func _draw() -> void:
		var max_chars: int = maxi(int(floorf(maxf(size.x - 4.0, 80.0) / float(4 * _scale))), 10)
		var line_h: float = float(5 * _scale + 5)
		var wrapped: Array[Dictionary] = []
		for e: Dictionary in _entries:
			var words: PackedStringArray = str(e["text"]).split(" ")
			var col: Color = e["col"] as Color
			var cur: String = ""
			for w: String in words:
				if cur.is_empty():
					cur = w
				elif cur.length() + 1 + w.length() <= max_chars:
					cur += " " + w
				else:
					wrapped.append({"text": cur, "col": col})
					cur = w
			if not cur.is_empty():
				wrapped.append({"text": cur, "col": col})

		var max_visible: int = maxi(int(floorf(size.y / line_h)), 1)
		var start_i: int = maxi(wrapped.size() - max_visible, 0)
		var y: float = 2.0
		for i: int in range(start_i, wrapped.size()):
			var row: Dictionary = wrapped[i]
			GamePDA.draw_px_text(self, Vector2(2.0, y), str(row["text"]), row["col"] as Color, _scale)
			y += line_h


# ==============================================================================
# FREE-FLOATING ELASTIC BAY NODE (ZERO-G SPACE DRIFT + DAMPED SPRING RETURN)
# ==============================================================================
class FloatingElasticBay extends VBoxContainer:
	signal hover_state_changed(bay_id: String, hovered: bool)
	signal layout_changed()

	var bay_id: String = ""
	var is_left_side: bool = true
	var tier_index: int = 0
	var ship_y_ratio: float = 0.5

	# Zero-G floating & elastic spring physics state
	var rest_pos: Vector2 = Vector2.ZERO
	var elastic_offset: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var is_dragging: bool = false
	var is_hovered: bool = false

	var _float_phase: float = 0.0
	var _float_freq: Vector2 = Vector2(0.8, 0.9)
	var _float_amp: Vector2 = Vector2(3.0, 3.5)
	var _float_blend: float = 1.0
	var _drag_start_mouse: Vector2 = Vector2.ZERO
	var _drag_start_offset: Vector2 = Vector2.ZERO

	var _title: String = ""
	var _header: DraggableBayHeader = null
	var _content: Control = null

	# Tuned elastic band spring constants (lively overshoot & silky settle!)
	const SPRING_STIFFNESS: float = 240.0
	const SPRING_DAMPING: float = 13.0
	const MAX_STRETCH_PX: float = 220.0

	func _init(
		p_id: String,
		p_title: String,
		p_content: Control,
		panel_shader: Shader,
		p_left: bool,
		p_tier: int,
		p_y_ratio: float,
		p_phase: float,
		p_freq: Vector2,
		p_amp: Vector2
	) -> void:
		bay_id = p_id
		_title = p_title
		_content = p_content
		is_left_side = p_left
		tier_index = p_tier
		ship_y_ratio = p_y_ratio
		_float_phase = p_phase
		_float_freq = p_freq
		_float_amp = p_amp

		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_theme_constant_override("separation", 4)

		_header = DraggableBayHeader.new(_title + " [-]", panel_shader)
		_header.toggled.connect(_on_header_toggled)
		_header.drag_started.connect(_on_drag_started)
		_header.drag_moved.connect(_on_drag_moved)
		_header.drag_ended.connect(_on_drag_ended)
		_header.mouse_entered.connect(func() -> void: _set_hover(true))
		_header.mouse_exited.connect(func() -> void: _set_hover(false))
		add_child(_header)

		if _content != null:
			add_child(_content)
			if _content.has_signal(&"bay_hover_changed"):
				_content.connect(&"bay_hover_changed", func(h: bool) -> void: _set_hover(h))
			else:
				_content.mouse_entered.connect(func() -> void: _set_hover(true))
				_content.mouse_exited.connect(func() -> void: _set_hover(false))

		size = get_combined_minimum_size()
		set_visual_scale(GamePDA.FLOATING_BOX_SCALE)

	func set_visual_scale(sc: float) -> void:
		scale = Vector2(sc, sc)
		# Keep screen border thickness crisp at unified 2.0 px even when box is scaled 2.0x!
		var local_bw: float = maxf(GamePDA.UI_BORDER_W / maxf(sc, 0.5), 1.0)
		if _header != null:
			_header.set_local_border_width(local_bw)
		if _content != null and _content.has_method(&"set_local_border_width"):
			_content.call(&"set_local_border_width", local_bw)

	func get_visual_size() -> Vector2:
		return Vector2(size.x * scale.x, size.y * scale.y)

	func _set_hover(entering: bool) -> void:
		var next_h: bool = is_dragging or entering or get_global_rect().has_point(get_global_mouse_position())
		if is_hovered == next_h:
			return
		is_hovered = next_h
		hover_state_changed.emit(bay_id, is_hovered)

	func _on_header_toggled() -> void:
		if _content == null:
			return
		_content.visible = not _content.visible
		_header.set_text(_title + (" [-]" if _content.visible else " [+]"))
		size = get_combined_minimum_size()
		velocity += Vector2(-42.0 if is_left_side else 42.0, -20.0)
		layout_changed.emit()

	func _on_drag_started(g_mouse: Vector2) -> void:
		is_dragging = true
		_drag_start_mouse = g_mouse
		_drag_start_offset = elastic_offset
		velocity = Vector2.ZERO
		move_to_front()
		_set_hover(true)

	func _on_drag_moved(g_mouse: Vector2) -> void:
		var raw_delta: Vector2 = _drag_start_offset + (g_mouse - _drag_start_mouse)
		var raw_len: float = raw_delta.length()
		if raw_len > 0.001:
			var eff_len: float = MAX_STRETCH_PX * tanh(raw_len / MAX_STRETCH_PX)
			elastic_offset = raw_delta * (eff_len / raw_len)
		else:
			elastic_offset = Vector2.ZERO

	func _on_drag_ended(release_vel: Vector2) -> void:
		is_dragging = false
		velocity = release_vel.limit_length(460.0) * 0.28
		_set_hover(false)

	func force_release_drag() -> void:
		if _header != null:
			_header.force_release()
		is_dragging = false

	func step_physics(delta: float, time_sec: float) -> void:
		var dt: float = minf(delta, 0.05)
		if is_dragging:
			_float_blend = lerpf(_float_blend, 0.0, 1.0 - exp(-14.0 * dt))
		else:
			_float_blend = lerpf(_float_blend, 1.0, 1.0 - exp(-4.5 * dt))
			var substeps: int = 2
			var sub_dt: float = dt / float(substeps)
			for _s: int in range(substeps):
				var acc: Vector2 = -SPRING_STIFFNESS * elastic_offset - SPRING_DAMPING * velocity
				velocity += acc * sub_dt
				elastic_offset += velocity * sub_dt
			if elastic_offset.length_squared() < 0.01 and velocity.length_squared() < 0.04:
				elastic_offset = Vector2.ZERO
				velocity = Vector2.ZERO

		var drift: Vector2 = Vector2(
			sin(time_sec * _float_freq.x + _float_phase) * _float_amp.x,
			cos(time_sec * _float_freq.y + _float_phase * 1.37) * _float_amp.y
		) * _float_blend

		position = rest_pos + elastic_offset + drift

	func get_tether_attach_local() -> Vector2:
		var h_y: float = position.y + 12.0 * scale.y
		var h_x: float = (position.x + size.x * scale.x + 2.0) if is_left_side else (position.x - 2.0)
		return Vector2(h_x, h_y)

	func get_rest_tether_attach_local() -> Vector2:
		var h_y: float = rest_pos.y + 12.0 * scale.y
		var h_x: float = (rest_pos.x + size.x * scale.x + 2.0) if is_left_side else (rest_pos.x - 2.0)
		return Vector2(h_x, h_y)


# ==============================================================================
# CUSTOM CONTROL 5: CENTERED 2.5D HOLO SHIP STAGE + DYNAMIC ELASTIC Line2D TETHERS
# ==============================================================================
class HoloShipStage extends Control:
	signal box_scale_changed(new_scale: float)

	var _panel_shader: Shader = null
	var _tex: Texture2D = null
	var _anchors: Dictionary = {}
	var _tether_layer: Node2D = null
	var _bays: Array[FloatingElasticBay] = []
	var _tethers: Dictionary = {} # bay_id -> {"line": Line2D, "glow": Line2D, "color": Color, "anchor_pt": Vector2}
	var _time: float = 0.0
	var _box_scale: float = GamePDA.FLOATING_BOX_SCALE

	const TETHER_SEGMENTS: int = 14
	const STRETCH_MAX_LIGHT_PX: float = 135.0

	func _init(p_shader: Shader = null) -> void:
		_panel_shader = p_shader
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_tether_layer = Node2D.new()
		_tether_layer.name = "ElasticTethersLayer"
		_tether_layer.z_index = 1
		add_child(_tether_layer)
		resized.connect(refresh_rest_layout)

	func get_box_scale() -> float:
		return _box_scale

	func add_floating_bay(
		bay_id: String,
		title: String,
		content_ctrl: Control,
		is_left: bool,
		tier_idx: int,
		y_ratio: float,
		phase: float,
		freq: Vector2,
		amp: Vector2
	) -> FloatingElasticBay:
		var bay: FloatingElasticBay = FloatingElasticBay.new(
			bay_id, title, content_ctrl, _panel_shader, is_left, tier_idx, y_ratio, phase, freq, amp
		)
		bay.z_index = 2
		bay.layout_changed.connect(refresh_rest_layout)
		add_child(bay)
		_bays.append(bay)

		var glow_line: Line2D = Line2D.new()
		glow_line.width = 5.0
		glow_line.antialiased = true
		glow_line.joint_mode = Line2D.LINE_JOINT_ROUND
		glow_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		glow_line.end_cap_mode = Line2D.LINE_CAP_ROUND
		glow_line.default_color = Color(COL_PURPLE_MUTED.r, COL_PURPLE_MUTED.g, COL_PURPLE_MUTED.b, 0.14)
		_tether_layer.add_child(glow_line)

		var core_line: Line2D = Line2D.new()
		core_line.width = 2.0
		core_line.antialiased = true
		core_line.joint_mode = Line2D.LINE_JOINT_ROUND
		core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
		core_line.default_color = COL_PURPLE_MUTED
		_tether_layer.add_child(core_line)

		_tethers[bay_id] = {
			"line": core_line,
			"glow": glow_line,
			"color": COL_PURPLE_MUTED,
			"anchor_pt": Vector2.ZERO,
		}
		call_deferred(&"refresh_rest_layout")
		return bay

	func load_schematic(data: Dictionary) -> void:
		var tpath: String = str(data.get("tex", ""))
		_tex = (load(tpath) as Texture2D) if ResourceLoader.exists(tpath) else null
		_anchors = data.get("anchors", {})
		refresh_rest_layout()

	func release_all_drags() -> void:
		for bay: FloatingElasticBay in _bays:
			bay.force_release_drag()

	func _get_ship_rect() -> Rect2:
		# 0.5x scale of the centered 2.5D holo ship (~205x205 at 1920x1080)
		var avail_w: float = maxf(size.x - 530.0, 180.0)
		var avail_h: float = maxf(size.y - 34.0, 200.0)
		var base_sz: float = clampf(floorf(minf(avail_w, avail_h * 0.90)), 190.0, 410.0)
		var draw_sz: float = maxf(floorf(base_sz * GamePDA.SHIP_HOLO_SCALE), 100.0)
		var origin: Vector2 = Vector2(floorf((size.x - draw_sz) * 0.5), floorf((size.y - draw_sz) * 0.5))
		return Rect2(origin, Vector2(draw_sz, draw_sz))

	func refresh_rest_layout() -> void:
		if size.x < 64.0 or size.y < 64.0:
			return
		var ship_rect: Rect2 = _get_ship_rect()
		var sw: float = ship_rect.size.x
		var margin: float = 14.0
		var gap_from_hull: float = clampf(sw * 0.24, 26.0, 54.0)

		# 2.0x visual scale at 1920x1080; gracefully clamps only if resized into a smaller window
		var fit_w: float = (size.x - sw - 84.0) / 520.0
		var fit_h: float = (size.y - 48.0) / 404.0
		var next_scale: float = clampf(minf(GamePDA.FLOATING_BOX_SCALE, minf(fit_w, fit_h)), 1.0, GamePDA.FLOATING_BOX_SCALE)
		if not is_equal_approx(next_scale, _box_scale):
			_box_scale = next_scale
			box_scale_changed.emit(_box_scale)

		var left_bays: Array[FloatingElasticBay] = []
		var right_bays: Array[FloatingElasticBay] = []

		for bay: FloatingElasticBay in _bays:
			bay.size = bay.get_combined_minimum_size()
			bay.set_visual_scale(_box_scale)
			var vis_sz: Vector2 = bay.get_visual_size()
			var bw: float = vis_sz.x

			# Hug the 0.5x ship silhouette's actual tapered contour boundaries!
			var rx: float
			if bay.is_left_side:
				var boundary_norm_x: float = 0.34 if bay.tier_index == 0 else (0.06 if bay.tier_index == 1 else 0.24)
				var target_right_x: float = ship_rect.position.x + sw * boundary_norm_x - gap_from_hull
				rx = clampf(target_right_x - bw, margin, maxf(margin, size.x - bw - margin))
				left_bays.append(bay)
			else:
				var boundary_norm_x: float = 0.66 if bay.tier_index == 0 else (0.94 if bay.tier_index == 1 else 0.84)
				var target_left_x: float = ship_rect.position.x + sw * boundary_norm_x + gap_from_hull
				rx = clampf(target_left_x, margin, maxf(margin, size.x - bw - margin))
				right_bays.append(bay)

			bay.rest_pos.x = floorf(rx)

		_distribute_vertical_column(left_bays, margin, 14.0)
		_distribute_vertical_column(right_bays, margin, 14.0)
		_update_tethers(0.0)
		queue_redraw()

	func _distribute_vertical_column(group: Array[FloatingElasticBay], margin: float, min_gap: float) -> void:
		if group.is_empty():
			return
		group.sort_custom(func(a: FloatingElasticBay, b: FloatingElasticBay) -> bool: return a.tier_index < b.tier_index)
		var total_h: float = 0.0
		for bay: FloatingElasticBay in group:
			total_h += bay.get_visual_size().y
		var n: int = group.size()
		var span_h: float = maxf(total_h + min_gap * float(n - 1), minf(size.y - 2.0 * margin, total_h + 64.0))
		var gap_y: float = (span_h - total_h) / float(maxi(n - 1, 1)) if n > 1 else 0.0
		var cur_y: float = maxf(margin, (size.y - span_h) * 0.5)
		for bay: FloatingElasticBay in group:
			bay.rest_pos.y = floorf(cur_y)
			cur_y += bay.get_visual_size().y + gap_y

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_time += delta
		_update_tethers(delta)
		queue_redraw()

	func _update_tethers(delta: float) -> void:
		var ship_rect: Rect2 = _get_ship_rect()
		var sw: float = ship_rect.size.x
		var sh: float = ship_rect.size.y

		for bay: FloatingElasticBay in _bays:
			bay.step_physics(delta, _time)
			var norm_anchor: Vector2 = _anchors.get(bay.bay_id, Vector2(0.5, bay.ship_y_ratio)) as Vector2
			var p_anchor: Vector2 = ship_rect.position + Vector2(norm_anchor.x * sw, norm_anchor.y * sh)
			var p_box: Vector2 = bay.get_tether_attach_local()
			var p_box_rest: Vector2 = bay.get_rest_tether_attach_local()

			var rest_len: float = p_anchor.distance_to(p_box_rest)
			var cur_len: float = p_anchor.distance_to(p_box)
			var stretch_px: float = maxf(cur_len - rest_len, bay.elastic_offset.length() * 0.65)
			var stretch_t: float = clampf(stretch_px / STRETCH_MAX_LIGHT_PX, 0.0, 1.0)
			var light_t: float = pow(stretch_t, 0.80)

			var base_col: Color = COL_YELLOW if bay.is_hovered else COL_PURPLE_MUTED
			var peak_col: Color = Color("#fffde6ff") if bay.is_hovered else Color("#f4eeffff")
			var final_col: Color = base_col.lerp(peak_col, light_t)

			var horiz_dir: float = 1.0 if bay.is_left_side else -1.0
			var slack: float = lerpf(0.46, 0.08, stretch_t)
			var dx: float = absf(p_anchor.x - p_box.x)
			var ctrl_span: float = maxf(dx * slack, 14.0 * (1.0 - stretch_t * 0.75))
			var whip: Vector2 = Vector2(0.0, clampf(bay.velocity.y * 0.015, -14.0, 14.0)) * (1.0 - stretch_t * 0.5)

			var c1: Vector2 = p_box + Vector2(horiz_dir * ctrl_span, 0.0) + whip
			var c2: Vector2 = p_anchor - Vector2(horiz_dir * ctrl_span, 0.0) + whip * 0.5

			var pts: PackedVector2Array = PackedVector2Array()
			pts.resize(TETHER_SEGMENTS + 1)
			for i: int in range(TETHER_SEGMENTS + 1):
				var t: float = float(i) / float(TETHER_SEGMENTS)
				var omt: float = 1.0 - t
				var pt: Vector2 = (
					(omt * omt * omt) * p_box
					+ (3.0 * omt * omt * t) * c1
					+ (3.0 * omt * t * t) * c2
					+ (t * t * t) * p_anchor
				)
				pts[i] = pt

			var t_rec: Dictionary = _tethers[bay.bay_id]
			var core_line: Line2D = t_rec["line"] as Line2D
			var glow_line: Line2D = t_rec["glow"] as Line2D
			core_line.points = pts
			core_line.default_color = final_col
			core_line.width = lerpf(2.0 if not bay.is_hovered else 2.2, 1.4, stretch_t * 0.55)

			glow_line.points = pts
			glow_line.default_color = Color(final_col.r, final_col.g, final_col.b, lerpf(0.10 if not bay.is_hovered else 0.22, 0.52, light_t))
			glow_line.width = lerpf(4.5, 7.5, light_t)

			t_rec["color"] = final_col
			t_rec["anchor_pt"] = p_anchor

	func _draw() -> void:
		var ship_rect: Rect2 = _get_ship_rect()
		if _tex != null:
			draw_texture_rect(_tex, ship_rect, false, Color(0.76, 0.72, 0.92, 0.68))

		for tid: Variant in _tethers.keys():
			var t_rec: Dictionary = _tethers[tid]
			var pt: Vector2 = t_rec["anchor_pt"] as Vector2
			var col: Color = t_rec["color"] as Color
			draw_rect(Rect2(pt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COL_PANEL_DEEP, true)
			draw_rect(Rect2(pt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), col, false, UI_BORDER_W)


# ==============================================================================
# SEPARATED HUD-STYLE MULTI-SLOT BAY (MOD SLOTS [4] & CARGO HOLD [6])
# Unified 2.0 px curved border matching WeaponHudInletBox
# ==============================================================================
class HudSlotBay extends Control:
	signal slot_clicked(bay_id: StringName, slot_idx: int)
	signal bay_hover_changed(hovered: bool)

	var bay_id: StringName = &"cargo"
	var _title: String = "CARGO HOLD"
	var _slot_count: int = 6
	var _columns: int = 3
	var _hovered: bool = false

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _slot_nodes: Array[CargoModuleSlot] = []
	var _slot_data: Array[Dictionary] = []

	const PAD_X: float = 9.0
	const PAD_BOT: float = 9.0
	const HEADER_H: float = 24.0
	const SLOT_GAP: float = 6.0

	func _init(p_id: StringName, p_title: String, p_count: int, p_cols: int, panel_shader: Shader) -> void:
		bay_id = p_id
		_title = p_title
		_slot_count = p_count
		_columns = maxi(p_cols, 1)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		var rows: int = int(ceilf(float(_slot_count) / float(_columns)))
		var slot_sz: float = GamePDA.BAY_SLOT_SIZE_PX
		var w: float = PAD_X * 2.0 + float(_columns) * slot_sz + float(_columns - 1) * SLOT_GAP
		var h: float = HEADER_H + float(rows) * slot_sz + float(rows - 1) * SLOT_GAP + PAD_BOT
		custom_minimum_size = Vector2(w, h)
		size = custom_minimum_size

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		_bg.size = size
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"panel_size", size)
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_PURPLE)
			_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _mat
		add_child(_bg)

		for i: int in range(_slot_count):
			var c: int = i % _columns
			var r: int = i / _columns
			var slot: CargoModuleSlot = CargoModuleSlot.new(i, panel_shader)
			slot.position = Vector2(
				PAD_X + float(c) * (slot_sz + SLOT_GAP),
				HEADER_H + float(r) * (slot_sz + SLOT_GAP)
			)
			slot.slot_clicked.connect(func(idx: int) -> void: slot_clicked.emit(bay_id, idx))
			slot.mouse_entered.connect(func() -> void: _refresh_bay_hover(true))
			slot.mouse_exited.connect(func() -> void: _refresh_bay_hover(false))
			add_child(slot)
			_slot_nodes.append(slot)
			_slot_data.append({})

		mouse_entered.connect(func() -> void: _refresh_bay_hover(true))
		mouse_exited.connect(func() -> void: _refresh_bay_hover(false))

	func set_local_border_width(bw: float) -> void:
		if _mat != null:
			_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))
		for sn: CargoModuleSlot in _slot_nodes:
			sn.set_local_border_width(bw)

	func _refresh_bay_hover(entering: bool) -> void:
		var next_hover: bool = entering or get_global_rect().has_point(get_global_mouse_position())
		if _hovered == next_hover:
			return
		_hovered = next_hover
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE)
		bay_hover_changed.emit(_hovered)
		queue_redraw()

	func get_slot_item(idx: int) -> Dictionary:
		if idx < 0 or idx >= _slot_data.size():
			return {}
		return _slot_data[idx].duplicate()

	func set_slot_item(idx: int, item: Dictionary) -> void:
		if idx < 0 or idx >= _slot_data.size():
			return
		_slot_data[idx] = item.duplicate()
		_slot_nodes[idx].set_cargo(_slot_data[idx])
		queue_redraw()

	func place_in_first_empty(item: Dictionary) -> bool:
		for i: int in range(_slot_data.size()):
			if _slot_data[i].is_empty():
				set_slot_item(i, item)
				return true
		return false

	func _entry_key(d: Dictionary) -> String:
		if str(d.get("kind", "resource")) == "resource":
			return "res:" + str(d.get("res_id", &""))
		return str(d.get("kind", "module")) + ":" + str(d.get("item_id", &""))

	func sync_items(stacks: Array[Dictionary]) -> void:
		var placed: Dictionary = {}
		for i: int in range(_slot_data.size()):
			if not _slot_data[i].is_empty():
				placed[_entry_key(_slot_data[i])] = i

		for st: Dictionary in stacks:
			var key: String = _entry_key(st)
			if placed.has(key):
				var idx: int = int(placed[key])
				set_slot_item(idx, st)
			else:
				for i: int in range(_slot_data.size()):
					if _slot_data[i].is_empty():
						set_slot_item(i, st)
						placed[key] = i
						break
		queue_redraw()

	func _draw() -> void:
		var used: int = 0
		for d: Dictionary in _slot_data:
			if not d.is_empty():
				used += 1
		var title_col: Color = COL_YELLOW if _hovered else COL_TEXT_NORMAL
		var cnt_col: Color = COL_YELLOW if _hovered else COL_TEXT_DIM

		GamePDA.draw_px_text(self, Vector2(PAD_X, 7.0), _title, title_col, 1)
		var cnt_str: String = "%d/%d" % [used, _slot_count]
		var cw: float = GamePDA.measure_px_text(cnt_str, 1)
		GamePDA.draw_px_text(self, Vector2(size.x - PAD_X - cw, 7.0), cnt_str, cnt_col, 1)
		draw_line(Vector2(PAD_X, 17.0), Vector2(size.x - PAD_X, 17.0), COL_PURPLE_DIM, 1.0)


# ==============================================================================
# HUD-STYLE HULL / FUEL METER INLET BOX (UNIFIED 2.0 PX BORDER)
# ==============================================================================
class MeterInletBox extends Control:
	signal inlet_clicked()

	var _title: String = ""
	var _hint: String = ""
	var _val_text: String = ""
	var _filled_pips: int = 4
	var _total_pips: int = 5
	var _icon_tex: Texture2D = null
	var _hovered: bool = false

	var _inlet_bg: ColorRect = null
	var _inlet_mat: ShaderMaterial = null
	var _meter_bg: ColorRect = null
	var _meter_mat: ShaderMaterial = null

	const INLET_SZ: float = 56.0
	const BOX_GAP: float = 6.0
	const METER_W: float = 186.0
	const METER_H: float = 56.0

	func _init(panel_shader: Shader, title: String, hint: String, icon_path: String) -> void:
		_title = title
		_hint = hint
		if ResourceLoader.exists(icon_path):
			_icon_tex = load(icon_path) as Texture2D
		custom_minimum_size = Vector2(INLET_SZ + BOX_GAP + METER_W, INLET_SZ)
		size = custom_minimum_size
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_inlet_bg = ColorRect.new()
		_inlet_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inlet_bg.show_behind_parent = true
		_inlet_bg.position = Vector2.ZERO
		_inlet_bg.size = Vector2(INLET_SZ, INLET_SZ)
		if panel_shader != null:
			_inlet_mat = ShaderMaterial.new()
			_inlet_mat.shader = panel_shader
			_inlet_mat.set_shader_parameter(&"panel_size", _inlet_bg.size)
			_inlet_mat.set_shader_parameter(&"corner_radius", 10.0)
			_inlet_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_inlet_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_inlet_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_inlet_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_inlet_mat.set_shader_parameter(&"border_color", COL_PURPLE_MUTED)
			_inlet_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_inlet_bg.material = _inlet_mat
		add_child(_inlet_bg)

		_meter_bg = ColorRect.new()
		_meter_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_meter_bg.show_behind_parent = true
		_meter_bg.position = Vector2(INLET_SZ + BOX_GAP, 0.0)
		_meter_bg.size = Vector2(METER_W, METER_H)
		if panel_shader != null:
			_meter_mat = ShaderMaterial.new()
			_meter_mat.shader = panel_shader
			_meter_mat.set_shader_parameter(&"panel_size", _meter_bg.size)
			_meter_mat.set_shader_parameter(&"corner_radius", 10.0)
			_meter_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_meter_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_meter_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_meter_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_meter_mat.set_shader_parameter(&"border_color", COL_PURPLE)
			_meter_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_meter_bg.material = _meter_mat
		add_child(_meter_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_borders())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_borders())

	func set_local_border_width(bw: float) -> void:
		if _inlet_mat != null:
			_inlet_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))
		if _meter_mat != null:
			_meter_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func set_meter(_ratio: float, val_txt: String, filled: int, total: int) -> void:
		_val_text = val_txt
		_filled_pips = clampi(filled, 0, total)
		_total_pips = maxi(total, 1)
		queue_redraw()

	func _refresh_borders() -> void:
		if _inlet_mat != null:
			_inlet_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE_MUTED)
		if _meter_mat != null:
			_meter_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				inlet_clicked.emit()
				accept_event()

	func _draw() -> void:
		var ic_col: Color = COL_YELLOW if _hovered else COL_TEXT_NORMAL
		if _icon_tex != null:
			draw_texture_rect(_icon_tex, Rect2(14.0, 14.0, 28.0, 28.0), false, ic_col)
		else:
			GamePDA.draw_px_text(self, Vector2(18.0, 23.0), "IN", ic_col, 2)

		var mx: float = INLET_SZ + BOX_GAP + 10.0
		var mr: float = INLET_SZ + BOX_GAP + METER_W - 10.0
		GamePDA.draw_px_text(self, Vector2(mx, 8.0), _title, COL_YELLOW if _hovered else COL_TEXT_NORMAL, 1)
		var vw: float = GamePDA.measure_px_text(_val_text, 1)
		GamePDA.draw_px_text(self, Vector2(mr - vw, 8.0), _val_text, COL_YELLOW if _hovered else COL_TEXT_DIM, 1)
		draw_line(Vector2(mx, 17.0), Vector2(mr, 17.0), COL_PURPLE_DIM, 1.0)

		var bar_w: float = mr - mx
		var gap: float = 4.0
		var pip_w: float = floorf((bar_w - gap * float(_total_pips - 1)) / float(_total_pips))
		for i: int in range(_total_pips):
			var px: float = mx + float(i) * (pip_w + gap)
			var filled: bool = i < _filled_pips
			var pcol: Color = (COL_YELLOW if _hovered else COL_PURPLE_MUTED) if filled else COL_PURPLE_DIM
			draw_rect(Rect2(px, 23.0, pip_w, 12.0), pcol, filled)
			if not filled:
				draw_rect(Rect2(px, 23.0, pip_w, 12.0), COL_PURPLE_DIM, false, 1.0)

		GamePDA.draw_px_text(self, Vector2(mx, 42.0), "USE: " + _hint, COL_TEXT_DIM, 1)


# ==============================================================================
# HUD-STYLE ACTIVE ABILITY BAY (UNIFIED 2.0 PX BORDER)
# ==============================================================================
class AbilityHudInletBox extends Control:
	signal ability_clicked()

	var _ability_name: String = "CRYSTAL SHIELD"
	var _asset_tex: Texture2D = null
	var _hovered: bool = false

	var _slot_bg: ColorRect = null
	var _slot_mat: ShaderMaterial = null
	var _info_bg: ColorRect = null
	var _info_mat: ShaderMaterial = null

	const SLOT_SZ: float = 58.0
	const BOX_GAP: float = 6.0
	const INFO_W: float = 198.0
	const INFO_H: float = 58.0

	func _init(panel_shader: Shader = null) -> void:
		custom_minimum_size = Vector2(SLOT_SZ + BOX_GAP + INFO_W, SLOT_SZ)
		size = custom_minimum_size
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_slot_bg = ColorRect.new()
		_slot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_bg.show_behind_parent = true
		_slot_bg.position = Vector2.ZERO
		_slot_bg.size = Vector2(SLOT_SZ, SLOT_SZ)
		if panel_shader != null:
			_slot_mat = ShaderMaterial.new()
			_slot_mat.shader = panel_shader
			_slot_mat.set_shader_parameter(&"panel_size", _slot_bg.size)
			_slot_mat.set_shader_parameter(&"corner_radius", 10.0)
			_slot_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_slot_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_slot_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_slot_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_slot_mat.set_shader_parameter(&"border_color", COL_PURPLE_MUTED)
			_slot_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_slot_bg.material = _slot_mat
		add_child(_slot_bg)

		_info_bg = ColorRect.new()
		_info_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_info_bg.show_behind_parent = true
		_info_bg.position = Vector2(SLOT_SZ + BOX_GAP, 0.0)
		_info_bg.size = Vector2(INFO_W, INFO_H)
		if panel_shader != null:
			_info_mat = ShaderMaterial.new()
			_info_mat.shader = panel_shader
			_info_mat.set_shader_parameter(&"panel_size", _info_bg.size)
			_info_mat.set_shader_parameter(&"corner_radius", 10.0)
			_info_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_info_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_info_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_info_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_info_mat.set_shader_parameter(&"border_color", COL_PURPLE)
			_info_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_info_bg.material = _info_mat
		add_child(_info_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_borders())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_borders())

	func set_local_border_width(bw: float) -> void:
		if _slot_mat != null:
			_slot_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))
		if _info_mat != null:
			_info_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func get_ability_name() -> String:
		return _ability_name

	func set_ability(aname: String, tex_path: String) -> void:
		_ability_name = aname
		_asset_tex = (load(tex_path) as Texture2D) if (tex_path != "" and ResourceLoader.exists(tex_path)) else null
		queue_redraw()

	func _refresh_borders() -> void:
		if _slot_mat != null:
			_slot_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE_MUTED)
		if _info_mat != null:
			_info_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				ability_clicked.emit()
				accept_event()

	func _draw() -> void:
		var em_col: Color = COL_YELLOW if _hovered else COL_PURPLE_MUTED
		if _asset_tex != null:
			var th: float = float(_asset_tex.get_height())
			var src_r: Rect2 = Rect2(0.0, 0.0, th, th) if float(_asset_tex.get_width()) >= th * 2.0 else Rect2(Vector2.ZERO, _asset_tex.get_size())
			draw_texture_rect_region(_asset_tex, Rect2(9.0, 9.0, 40.0, 40.0), src_r)
		else:
			var c: Vector2 = Vector2(SLOT_SZ * 0.5, SLOT_SZ * 0.5)
			var pts: PackedVector2Array = PackedVector2Array([
				c + Vector2(0, -14), c + Vector2(12, -5), c + Vector2(8, 12),
				c + Vector2(0, 16), c + Vector2(-8, 12), c + Vector2(-12, -5), c + Vector2(0, -14),
			])
			draw_polyline(pts, em_col, UI_BORDER_W, false)
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), em_col, true)

		var ix: float = SLOT_SZ + BOX_GAP + 10.0
		var ir: float = SLOT_SZ + BOX_GAP + INFO_W - 10.0
		GamePDA.draw_px_text(self, Vector2(ix, 8.0), _ability_name, COL_YELLOW if _hovered else COL_TEXT_NORMAL, 1)
		var st_str: String = "READY"
		var sw: float = GamePDA.measure_px_text(st_str, 1)
		GamePDA.draw_px_text(self, Vector2(ir - sw, 8.0), st_str, COL_YELLOW if _hovered else COL_TEXT_DIM, 1)
		draw_line(Vector2(ix, 17.0), Vector2(ir, 17.0), COL_PURPLE_DIM, 1.0)
		GamePDA.draw_px_text(self, Vector2(ix, 25.0), "SLOT: ACTIVE UTILITY", COL_TEXT_DIM, 1)
		GamePDA.draw_px_text(self, Vector2(ix, 38.0), "DROP MODULE TO SWAP", COL_TEXT_MUTED, 1)


# ==============================================================================
# MINIMAL 2 PX CURVED-OUTLINE RESOURCE CARD (NO ATOMIC NUMBER — SYMBOL + QTY ONLY)
# ==============================================================================
class ResourceCard extends Control:
	const CARD_BG_IDLE: Color = Color("#080712c8")
	const CARD_BG_HOVER: Color = Color("#141028d8")

	static var _shared_chunk_shader: Shader = null

	var _res_id: StringName = &"ferrum"
	var _qty: int = 0
	var _highlighted: bool = false
	var _bg: ColorRect = null
	var _bg_mat: ShaderMaterial = null
	var _chunk_poly: Polygon2D = null
	var _chunk_mat: ShaderMaterial = null

	func _init(panel_shader: Shader = null, card_scale: float = GamePDA.CARD_VISUAL_SCALE) -> void:
		var dim: float = floorf(48.0 * card_scale)
		custom_minimum_size = Vector2(dim, dim)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		_bg.size = size
		if panel_shader != null:
			_bg_mat = ShaderMaterial.new()
			_bg_mat.shader = panel_shader
			_bg_mat.set_shader_parameter(&"panel_size", size)
			_bg_mat.set_shader_parameter(&"corner_radius", 7.0 * card_scale)
			_bg_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_bg_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_IDLE)
			_bg_mat.set_shader_parameter(&"border_color", COL_PURPLE_MUTED)
			_bg_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _bg_mat
		else:
			_bg.color = CARD_BG_IDLE
		add_child(_bg)

		var vis_rad: float = size.x * 0.23
		var render_rad: float = vis_rad * 2.0
		var half: float = render_rad + 4.0
		_chunk_poly = Polygon2D.new()
		_chunk_poly.antialiased = false
		_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_chunk_poly.color = Color.WHITE
		_chunk_poly.position = size * 0.5
		_chunk_poly.scale = Vector2(0.5, 0.5)
		_chunk_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _shared_chunk_shader != null:
			_chunk_mat = ShaderMaterial.new()
			_chunk_mat.shader = _shared_chunk_shader
			_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)
			_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
			_chunk_mat.set_shader_parameter(&"spin_speed", 0.40)
			_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
			_chunk_mat.set_shader_parameter(&"is_targeted", false)
			_chunk_poly.material = _chunk_mat
		add_child(_chunk_poly)

	func set_local_border_width(bw: float) -> void:
		if _bg_mat != null:
			_bg_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func set_resource(res_id: StringName, qty: int, seed_val: float = 3.5) -> void:
		_res_id = res_id
		_qty = qty
		if _chunk_mat != null:
			_chunk_mat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(res_id, 1)))
			_chunk_mat.set_shader_parameter(&"seed", seed_val)
		queue_redraw()

	func set_highlighted(hl: bool) -> void:
		_highlighted = hl
		if _bg_mat != null:
			_bg_mat.set_shader_parameter(&"border_color", COL_YELLOW if _highlighted else COL_PURPLE_MUTED)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_HOVER if _highlighted else CARD_BG_IDLE)
		queue_redraw()

	func _draw() -> void:
		var meta: Dictionary = GamePDA.RESOURCE_CARD_META.get(_res_id, GamePDA.RESOURCE_CARD_META[&"ferrum"])
		var sym: String = str(meta["sym"])
		var qty_str: String = str(_qty)
		var txt_col: Color = COL_YELLOW if _highlighted else COL_TEXT_NORMAL

		var pad_x: float = floorf(size.x * 0.11)
		var pad_y: float = floorf(size.y * 0.09)
		var sh: float = 7.0

		# Top-Left: Proper-case chemical symbol (Si, Fe, O, Nd, H, Ne, Au)
		GamePDA.draw_sleek_px_text(self, Vector2(pad_x, pad_y), sym, txt_col, 1, 1)

		# Bottom-Right: Stack count only (atomic number removed)
		if qty_str.length() >= 3:
			var qw3: float = GamePDA.measure_px_text(qty_str, 1, 1)
			GamePDA.draw_px_text_tight(self, Vector2(size.x - pad_x - qw3, size.y - pad_y - 5.0), qty_str, txt_col, 1, 1)
		else:
			var qw: float = GamePDA.measure_sleek_px_text(qty_str, 1, 1)
			GamePDA.draw_sleek_px_text(self, Vector2(size.x - pad_x - qw, size.y - pad_y - sh), qty_str, txt_col, 1, 1)


# ==============================================================================
# MINIMAL 2 PX CURVED-OUTLINE WEAPON / MODULE CARD
# ==============================================================================
class ModuleCard extends Control:
	const CARD_BG_IDLE: Color = Color("#080712c8")
	const CARD_BG_HOVER: Color = Color("#141028d8")

	var _bg: ColorRect = null
	var _bg_mat: ShaderMaterial = null
	var _asset_tex: Texture2D = null
	var _frame_count: int = 1
	var _frame_w: float = 40.0
	var _frame_h: float = 40.0
	var _anim_t: float = 0.0
	var _highlighted: bool = false

	func _init(panel_shader: Shader = null, card_scale: float = GamePDA.CARD_VISUAL_SCALE) -> void:
		var dim: float = floorf(48.0 * card_scale)
		custom_minimum_size = Vector2(dim, dim)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		_bg.size = size
		if panel_shader != null:
			_bg_mat = ShaderMaterial.new()
			_bg_mat.shader = panel_shader
			_bg_mat.set_shader_parameter(&"panel_size", size)
			_bg_mat.set_shader_parameter(&"corner_radius", 7.0 * card_scale)
			_bg_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_bg_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_IDLE)
			_bg_mat.set_shader_parameter(&"border_color", COL_PURPLE_MUTED)
			_bg_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _bg_mat
		else:
			_bg.color = CARD_BG_IDLE
		add_child(_bg)

	func set_local_border_width(bw: float) -> void:
		if _bg_mat != null:
			_bg_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func set_asset(tex_path: String) -> void:
		_asset_tex = (load(tex_path) as Texture2D) if ResourceLoader.exists(tex_path) else null
		_frame_count = 1
		if _asset_tex != null:
			var tw: float = float(_asset_tex.get_width())
			var th: float = float(_asset_tex.get_height())
			if th > 0.0 and tw >= th * 2.0 and is_zero_approx(fmod(tw, th)):
				_frame_count = int(roundf(tw / th))
				_frame_w = th
				_frame_h = th
			else:
				_frame_w = tw
				_frame_h = th
		queue_redraw()

	func set_highlighted(hl: bool) -> void:
		_highlighted = hl
		if _bg_mat != null:
			_bg_mat.set_shader_parameter(&"border_color", COL_YELLOW if _highlighted else COL_PURPLE_MUTED)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_HOVER if _highlighted else CARD_BG_IDLE)
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible or _asset_tex == null or _frame_count <= 1:
			return
		var fps: float = 10.0 if _highlighted else 4.5
		_anim_t += delta * fps
		queue_redraw()

	func _draw() -> void:
		if _asset_tex == null:
			return
		var fi: int = int(floorf(_anim_t)) % maxi(_frame_count, 1)
		var src_rect: Rect2 = Rect2(float(fi) * _frame_w, 0.0, _frame_w, _frame_h)
		var target_dim: float = floorf(size.x * 0.68)
		var dst_pos: Vector2 = ((size - Vector2(target_dim, target_dim)) * 0.5).floor()
		draw_texture_rect_region(_asset_tex, Rect2(dst_pos, Vector2(target_dim, target_dim)), src_rect)


# ==============================================================================
# ON-SCREEN HUD-STYLE WEAPON BAY (UNIFIED 2.0 PX BORDER)
# ==============================================================================
class WeaponHudInletBox extends Control:
	signal gun_box_clicked()

	var _weapon_id: StringName = &"plasma_cannon"
	var _weapon_name: String = "PLASMA CANNON"
	var _ammo_type: StringName = &"plasma"
	var _ammo_label: String = "PLASMA"
	var _ammo_cur: int = 40
	var _ammo_max: int = 40
	var _gun_tex: Texture2D = null
	var _ammo_tex: Texture2D = null
	var _gun_frames: int = 1
	var _gun_fw: float = 40.0
	var _gun_fh: float = 40.0
	var _anim_t: float = 0.0
	var _hovered: bool = false

	var _gun_bg: ColorRect = null
	var _gun_mat: ShaderMaterial = null
	var _ammo_bg: ColorRect = null
	var _ammo_mat: ShaderMaterial = null

	const GUN_SZ: float = 64.0
	const BOX_GAP: float = 6.0
	const AMMO_W: float = 178.0
	const AMMO_H: float = 54.0

	func _init(panel_shader: Shader = null) -> void:
		custom_minimum_size = Vector2(GUN_SZ + BOX_GAP + AMMO_W, GUN_SZ)
		size = custom_minimum_size
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		_gun_bg = ColorRect.new()
		_gun_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_gun_bg.show_behind_parent = true
		_gun_bg.position = Vector2.ZERO
		_gun_bg.size = Vector2(GUN_SZ, GUN_SZ)
		if panel_shader != null:
			_gun_mat = ShaderMaterial.new()
			_gun_mat.shader = panel_shader
			_gun_mat.set_shader_parameter(&"panel_size", _gun_bg.size)
			_gun_mat.set_shader_parameter(&"corner_radius", 10.0)
			_gun_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_gun_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_gun_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_gun_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_gun_mat.set_shader_parameter(&"border_color", COL_PURPLE_MUTED)
			_gun_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_gun_bg.material = _gun_mat
		add_child(_gun_bg)

		_ammo_bg = ColorRect.new()
		_ammo_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ammo_bg.show_behind_parent = true
		_ammo_bg.position = Vector2(GUN_SZ + BOX_GAP, GUN_SZ - AMMO_H)
		_ammo_bg.size = Vector2(AMMO_W, AMMO_H)
		if panel_shader != null:
			_ammo_mat = ShaderMaterial.new()
			_ammo_mat.shader = panel_shader
			_ammo_mat.set_shader_parameter(&"panel_size", _ammo_bg.size)
			_ammo_mat.set_shader_parameter(&"corner_radius", 10.0)
			_ammo_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_ammo_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_ammo_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_ammo_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_ammo_mat.set_shader_parameter(&"border_color", COL_PURPLE)
			_ammo_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_ammo_bg.material = _ammo_mat
		add_child(_ammo_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_borders())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_borders())

	func set_local_border_width(bw: float) -> void:
		if _gun_mat != null:
			_gun_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))
		if _ammo_mat != null:
			_ammo_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))

	func get_weapon_id() -> StringName:
		return _weapon_id

	func get_weapon_name() -> String:
		return _weapon_name

	func set_weapon(wid: StringName, counts: Dictionary) -> void:
		_weapon_id = wid
		var meta: Dictionary = GamePDA.WEAPON_CARD_META.get(wid, GamePDA.WEAPON_CARD_META[&"plasma_cannon"])
		_weapon_name = str(meta["name"])
		_ammo_type = meta["ammo_type"] as StringName
		_ammo_label = str(meta["ammo_label"])
		_ammo_max = int(meta["max_ammo"])
		var tpath: String = str(meta["tex"])
		_gun_tex = (load(tpath) as Texture2D) if ResourceLoader.exists(tpath) else null
		_gun_frames = 1
		if _gun_tex != null:
			var tw: float = float(_gun_tex.get_width())
			var th: float = float(_gun_tex.get_height())
			if th > 0.0 and tw >= th * 2.0 and is_zero_approx(fmod(tw, th)):
				_gun_frames = int(roundf(tw / th))
				_gun_fw = th
				_gun_fh = th
			else:
				_gun_fw = tw
				_gun_fh = th
		var apath: String = str(GamePDA.AMMO_ICON_PATHS.get(_ammo_type, ""))
		_ammo_tex = (load(apath) as Texture2D) if ResourceLoader.exists(apath) else null
		sync_ammo(counts)

	func sync_ammo(counts: Dictionary) -> void:
		_ammo_cur = int(counts.get(_ammo_type, _ammo_max))
		queue_redraw()

	func _refresh_borders() -> void:
		if _gun_mat != null:
			_gun_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE_MUTED)
		if _ammo_mat != null:
			_ammo_mat.set_shader_parameter(&"border_color", COL_YELLOW if _hovered else COL_PURPLE)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				gun_box_clicked.emit()
				accept_event()

	func _process(delta: float) -> void:
		if visible and _gun_tex != null and _gun_frames > 1:
			_anim_t += delta * 8.5
			queue_redraw()

	func _draw() -> void:
		if _gun_tex != null:
			var fi: int = int(floorf(_anim_t)) % maxi(_gun_frames, 1)
			var s_rect: Rect2 = Rect2(float(fi) * _gun_fw, 0.0, _gun_fw, _gun_fh)
			var dst_sz: float = 46.0
			var dst_p: Vector2 = Vector2(floorf((GUN_SZ - dst_sz) * 0.5), floorf((GUN_SZ - dst_sz) * 0.5))
			draw_texture_rect_region(_gun_tex, Rect2(dst_p, Vector2(dst_sz, dst_sz)), s_rect)

		var ax: float = GUN_SZ + BOX_GAP + 10.0
		var ay: float = (GUN_SZ - AMMO_H) + 8.0
		GamePDA.draw_px_text(self, Vector2(ax, ay), _weapon_name, COL_YELLOW if _hovered else COL_TEXT_NORMAL, 1)

		var cnt_str: String = "%d/%d" % [_ammo_cur, _ammo_max]
		var cw: float = GamePDA.measure_px_text(cnt_str, 1)
		GamePDA.draw_px_text(self, Vector2(GUN_SZ + BOX_GAP + AMMO_W - 10.0 - cw, ay), cnt_str, COL_YELLOW if _hovered else COL_TEXT_DIM, 1)

		draw_line(Vector2(ax, ay + 10.0), Vector2(GUN_SZ + BOX_GAP + AMMO_W - 10.0, ay + 10.0), COL_PURPLE_DIM, 1.0)

		var bar_y: float = ay + 18.0
		if _ammo_tex != null:
			draw_texture_rect(_ammo_tex, Rect2(ax, bar_y, 16.0, 16.0), false, COL_YELLOW if _hovered else COL_TEXT_NORMAL)
		var slots_x: float = ax + 22.0
		var filled: int = clampi(int(roundf((float(_ammo_cur) / float(maxi(_ammo_max, 1))) * 10.0)), 0, 10)
		for i: int in range(10):
			var sx: float = slots_x + float(i) * 13.0
			var scol: Color = (COL_YELLOW if _hovered else COL_TEXT_NORMAL) if i < filled else COL_PURPLE_DIM
			draw_rect(Rect2(sx, bar_y + 2.0, 9.0, 12.0), scol, i < filled)
			if i >= filled:
				draw_rect(Rect2(sx, bar_y + 2.0, 9.0, 12.0), COL_PURPLE_DIM, false, 1.0)


# ==============================================================================
# INTERACTIVE CURVED BAY SLOT (UNIFIED 2.0 PX BORDER)
# ==============================================================================
class CargoModuleSlot extends Control:
	signal slot_clicked(slot_idx: int)

	var slot_idx: int = 0
	var _cargo: Dictionary = {}
	var _hovered: bool = false
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _res_card: ResourceCard = null
	var _mod_card: ModuleCard = null

	func _init(p_idx: int, panel_shader: Shader) -> void:
		slot_idx = p_idx
		custom_minimum_size = Vector2(GamePDA.BAY_SLOT_SIZE_PX, GamePDA.BAY_SLOT_SIZE_PX)
		size = custom_minimum_size
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_contents = true

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		_bg.size = size
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"panel_size", size)
			_mat.set_shader_parameter(&"corner_radius", 8.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_mat.set_shader_parameter(&"fill_color", Color("#090714d8"))
			_mat.set_shader_parameter(&"border_color", COL_PURPLE_DIM)
			_mat.set_shader_parameter(&"inner_glint_color", COL_PURPLE_GLINT)
			_bg.material = _mat
		add_child(_bg)

		_res_card = ResourceCard.new(panel_shader, GamePDA.CARD_VISUAL_SCALE)
		_res_card.position = ((size - _res_card.size) * 0.5).floor()
		_res_card.visible = false
		add_child(_res_card)

		_mod_card = ModuleCard.new(panel_shader, GamePDA.CARD_VISUAL_SCALE)
		_mod_card.position = ((size - _mod_card.size) * 0.5).floor()
		_mod_card.visible = false
		add_child(_mod_card)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())

	func set_local_border_width(bw: float) -> void:
		if _mat != null:
			_mat.set_shader_parameter(&"border_width", maxf(bw, 1.0))
		if _res_card != null:
			_res_card.set_local_border_width(bw)
		if _mod_card != null:
			_mod_card.set_local_border_width(bw)

	func set_cargo(data: Dictionary) -> void:
		_cargo = data.duplicate()
		_res_card.visible = false
		_mod_card.visible = false
		if not _cargo.is_empty():
			var kind: String = str(_cargo.get("kind", "resource"))
			if kind == "resource":
				var qty: int = int(_cargo.get("qty", 0))
				if qty > 0:
					var rid: StringName = _cargo.get("res_id", &"ferrum") as StringName
					_res_card.set_resource(rid, qty, float(slot_idx) * 11.3 + 2.5)
					_res_card.visible = true
			else:
				var tpath: String = str(_cargo.get("tex", ""))
				_mod_card.set_asset(tpath)
				_mod_card.visible = true
		_refresh_border()
		queue_redraw()

	func _refresh_border() -> void:
		if _mat != null:
			var bcol: Color = COL_YELLOW if _hovered else (COL_PURPLE if not _cargo.is_empty() else COL_PURPLE_DIM)
			var fcol: Color = Color("#181230e8") if _hovered else Color("#090714d8")
			_mat.set_shader_parameter(&"border_color", bcol)
			_mat.set_shader_parameter(&"fill_color", fcol)
		if _res_card != null and _res_card.visible:
			_res_card.set_highlighted(_hovered)
		if _mod_card != null and _mod_card.visible:
			_mod_card.set_highlighted(_hovered)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				slot_clicked.emit(slot_idx)
				accept_event()

	func _draw() -> void:
		if _cargo.is_empty():
			GamePDA.draw_px_text(self, Vector2(6.0, 6.0), "%02d" % (slot_idx + 1), COL_TEXT_MUTED, 1)


# ==============================================================================
# FLOATING CURSOR FOLLOWER CARRYING PICKED-UP RESOURCE OR WEAPON/MODULE CARD
# ==============================================================================
class CargoCursorFollower extends Control:
	var _held: Dictionary = {}
	var _res_card: ResourceCard = null
	var _mod_card: ModuleCard = null

	func _init(panel_shader: Shader = null) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		visible = false
		z_index = 100
		_res_card = ResourceCard.new(panel_shader, GamePDA.CARD_VISUAL_SCALE)
		_res_card.set_highlighted(true)
		_res_card.visible = false
		add_child(_res_card)

		_mod_card = ModuleCard.new(panel_shader, GamePDA.CARD_VISUAL_SCALE)
		_mod_card.set_highlighted(true)
		_mod_card.visible = false
		add_child(_mod_card)

		size = _res_card.size

	func set_held(data: Dictionary) -> void:
		_held = data.duplicate()
		_res_card.visible = false
		_mod_card.visible = false
		if str(_held.get("kind", "resource")) == "resource":
			var rid: StringName = _held.get("res_id", &"ferrum") as StringName
			var qty: int = int(_held.get("qty", 0))
			_res_card.set_resource(rid, qty, 7.7)
			_res_card.set_highlighted(true)
			_res_card.visible = true
		else:
			_mod_card.set_asset(str(_held.get("tex", "")))
			_mod_card.set_highlighted(true)
			_mod_card.visible = true
		visible = true

	func clear_held() -> void:
		_held = {}
		visible = false

	func set_visual_scale(sc: float) -> void:
		scale = Vector2(sc, sc)
		var local_bw: float = maxf(GamePDA.UI_BORDER_W / maxf(sc, 0.5), 1.0)
		if _res_card != null:
			_res_card.set_local_border_width(local_bw)
		if _mod_card != null:
			_mod_card.set_local_border_width(local_bw)

	func _process(_delta: float) -> void:
		if visible:
			global_position = get_global_mouse_position() - Vector2(size.x * scale.x, size.y * scale.y) * 0.5


# ==============================================================================
# CUSTOM CONTROL 6: CENTERED 3D RESOURCE CHUNK SHADER PREVIEW
# ==============================================================================
class ResourceChunkPreview extends Control:
	var _shape_type: int = 1
	var _seed_val: float = 1.0
	var _poly: Polygon2D = null
	var _mat: ShaderMaterial = null

	func _init(p_shape: int, p_seed: float) -> void:
		_shape_type = p_shape
		_seed_val = p_seed
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

	func _ready() -> void:
		_poly = Polygon2D.new()
		_poly.antialiased = false
		_poly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_poly.color = Color.WHITE
		if ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_mat = ShaderMaterial.new()
			_mat.shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader
			_mat.set_shader_parameter(&"shape_type", _shape_type)
			_mat.set_shader_parameter(&"seed", _seed_val)
			_mat.set_shader_parameter(&"art_pixel_world", 1.5)
			_mat.set_shader_parameter(&"spin_speed", 0.9)
			_mat.set_shader_parameter(&"is_targeted", false)
			_poly.material = _mat
		add_child(_poly)
		resized.connect(_sync_poly)
		call_deferred(&"_sync_poly")

	func _sync_poly() -> void:
		if _poly == null:
			return
		var rad: float = maxf(minf(size.x, size.y) * 0.40, 10.0)
		var half: float = rad + 4.0
		_poly.position = size * 0.5
		_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _mat != null:
			_mat.set_shader_parameter(&"chunk_radius", rad)


# ==============================================================================
# CUSTOM CONTROL 7: QUEST ROW (3x3 PIXEL DONUT POINTER + PIXEL TEXT + DOTS)
# ==============================================================================
class DonutQuestRow extends Control:
	var quest_text: String
	var reward_text: String

	func _init(q_txt: String, r_txt: String) -> void:
		quest_text = q_txt
		reward_text = r_txt
		custom_minimum_size = Vector2(0, 18)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		var cy: float = floorf(size.y * 0.5)
		var px: float = 2.0
		var py: float = floorf(cy - 3.0)
		var u: float = 2.0
		draw_rect(Rect2(px, py, u * 3.0, u), COL_PURPLE_MUTED, true)
		draw_rect(Rect2(px, py + u * 2.0, u * 3.0, u), COL_PURPLE_MUTED, true)
		draw_rect(Rect2(px, py + u, u, u), COL_PURPLE_MUTED, true)
		draw_rect(Rect2(px + u * 2.0, py + u, u, u), COL_PURPLE_MUTED, true)

		var text_x: float = 16.0
		var text_y: float = floorf(cy - 5.0)
		GamePDA.draw_px_text(self, Vector2(text_x, text_y), quest_text, COL_TEXT_NORMAL, 2)

		var q_w: float = GamePDA.measure_px_text(quest_text, 2)
		var r_w: float = GamePDA.measure_px_text(reward_text, 2)
		var reward_x: float = floorf(size.x - r_w - 4.0)

		var x: float = text_x + q_w + 8.0
		var dot_end: float = reward_x - 8.0
		while x < dot_end:
			draw_rect(Rect2(x, cy + 1.0, 2.0, 2.0), COL_PURPLE_DIM, true)
			x += 6.0

		GamePDA.draw_px_text(self, Vector2(reward_x, text_y), reward_text, COL_YELLOW, 2)
