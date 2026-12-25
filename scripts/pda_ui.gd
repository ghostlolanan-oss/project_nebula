extends Control
class_name GamePDA

## Project Nebula PDA UI (scripts/pda_ui.gd)
## Architecture: Free-floating zero-G HUD bays attached to the boundaries of the centered
##               2.5D top-down sliced holo ship via dynamic Line2D elastic tethers.
##               Bays can be grabbed & stretched; releasing snaps them back with damped
##               elastic spring physics while Line2D tethers lighten under tension.
## Aesthetic: Abyssal Navy & Arctic-Steel palette harmonized with the dark navy starry nebula
##            gradient + cool ice-silver (#e2eef8) hover/active highlights + arctic-cyan holo
##            & blueprint grids + unified minimal 2 px borders everywhere + crisp pixel text.
##
## Controls:
##   I (open_inventory)  -> Open/Close PDA (Ship & Cargo / Planet PDA)
##   M (open_galaxy_map) -> Open/Close PDA on Galaxy Map tab
##   RMB / ESC           -> Cancel card pickup or close PDA

signal tab_changed(tab_id: StringName)

# ==============================================================================
# UNIFIED MINIMAL 2 PX BORDER + ABYSSAL NAVY & ARCTIC-STEEL PALETTE
# ==============================================================================
const UI_BORDER_W: float       = 2.0

const COL_VOID: Color          = Color("#050811eb")
const COL_PANEL: Color         = Color("#080f1de8")
const COL_PANEL_DEEP: Color    = Color("#060b16f2")
const COL_DOT: Color           = Color("#122238d8")

# Resting structural steel-blue tones (harmonized with the dark navy nebula gradient)
const COL_STEEL_DIM: Color     = Color("#1e324be8")
const COL_STEEL: Color         = Color("#325072e8")
const COL_STEEL_MUTED: Color   = Color("#4a729bf0")
const COL_STEEL_GLINT: Color   = Color("#98c4eb2c")
const COL_TEXT_NORMAL: Color   = Color("#b6cde0ff")
const COL_TEXT_DIM: Color      = Color("#6a89a8ff")
const COL_TEXT_MUTED: Color    = Color("#3d5570ff")

# Neutral icy silver-blue highlight & hover tones
const COL_STEEL_HI: Color      = Color("#6ca9d8ff")
const COL_HIGHLIGHT: Color     = Color("#e2eef8ff")
const COL_HIGHLIGHT_HI: Color  = Color("#f2f8ffff")
const COL_WHITE: Color         = Color("#edf5fcff")

# Dedicated Holographic & Blueprint Grid Palette (Planet 3D Iso, Ship Cargo 2D, Shipyard 2D)
const COL_HOLO_GRID_MAJOR: Color     = Color("#4e9bc2ff")
const COL_HOLO_GRID_MINOR: Color     = Color("#234b68ff")
const COL_HOLO_WALL_MAJOR: Color     = Color("#62b3d9ff")
const COL_HOLO_WALL_MINOR: Color     = Color("#2e6082ff")
const COL_HOLO_SEAM: Color           = Color("#7ecff2ff")
const COL_SHIPYARD_GRID_MAJOR: Color = Color("#4d92baff")
const COL_SHIPYARD_GRID_MINOR: Color = Color("#275170ff")
const COL_CARGO_GRID_MAJOR: Color    = Color("#4e9bc2ff")
const COL_CARGO_GRID_MINOR: Color    = Color("#234b68ff")

const PANEL_SHADER_PATH := "res://shaders/hud_curved_panel.gdshader"
const HOLO_SPHERE_SHADER_PATH := "res://shaders/holo_grid_sphere.gdshader"
const RESOURCE_CHUNK_SHADER_PATH := "res://shaders/resource_chunk.gdshader"


const AMMO_ICON_PATHS: Dictionary = {
	&"plasma": "res://assets/pda/proj_3d_plasma_strip_512x32.png",
	&"slugs": "res://assets/pda/proj_3d_slugs_strip_512x32.png",
	&"ion_cells": "res://assets/pda/proj_3d_ion_cells_strip_512x32.png",
	&"photonic": "res://assets/pda/proj_3d_photonic_strip_512x32.png",
}

const AMMO_ICON_FALLBACK_PATHS: Dictionary = {
	&"plasma": "res://assets/pda/icon_proj_plasma.png",
	&"slugs": "res://assets/pda/icon_proj_slugs.png",
	&"ion_cells": "res://assets/pda/icon_proj_ion_cells.png",
	&"photonic": "res://assets/pda/icon_proj_photonic.png",
}

const AMMO_SIL_1BIT_PATHS: Dictionary = {
	&"plasma": "res://assets/pda/proj_3d_plasma_sil_1bit_32x32.png",
	&"slugs": "res://assets/pda/proj_3d_slugs_sil_1bit_32x32.png",
	&"ion_cells": "res://assets/pda/proj_3d_ion_cells_sil_1bit_32x32.png",
	&"photonic": "res://assets/pda/proj_3d_photonic_sil_1bit_32x32.png",
}

const WEAPON_CARD_META: Dictionary = {
	&"plasma_cannon": {"name": "PLASMA CANNON", "short": "PLASMA",   "cost": 350, "ammo_type": &"plasma",    "ammo_label": "PLASMA",   "max_ammo": 40, "accent": Color("#ff9436"), "tex": "res://assets/weapons/plasma_cannon.png"},
	&"plasma_nuke":   {"name": "PLASMA NUKE",   "short": "P-NUKE",   "cost": 650, "ammo_type": &"plasma",    "ammo_label": "PLASMA",   "max_ammo": 40, "accent": Color("#ff7b24"), "tex": "res://assets/weapons/plasma_nuke.png"},
	&"plasma_laser":  {"name": "PLASMA LASER",  "short": "P-LASER",  "cost": 500, "ammo_type": &"plasma",    "ammo_label": "PLASMA",   "max_ammo": 40, "accent": Color("#d4c9a8"), "tex": "res://assets/weapons/plasma_laser.png"},
	&"mag_pulse":     {"name": "MAG PULSE",     "short": "MAG PLS",  "cost": 400, "ammo_type": &"slugs",     "ammo_label": "SLUGS",    "max_ammo": 60, "accent": Color("#45c4ff"), "tex": "res://assets/weapons/mag_pulse.png"},
	&"mag_nuke":      {"name": "MAG NUKE",      "short": "MAG NUKE", "cost": 700, "ammo_type": &"ion_cells", "ammo_label": "ION",      "max_ammo": 10, "accent": Color("#5cd8ff"), "tex": "res://assets/weapons/mag_nuke.png"},
	&"railgun":       {"name": "RAILGUN",       "short": "RAILGUN",  "cost": 450, "ammo_type": &"slugs",     "ammo_label": "SLUGS",    "max_ammo": 60, "accent": Color("#66e0ff"), "tex": "res://assets/weapons/railgun.png"},
	&"photon_pulse":  {"name": "PHOTON PULSE",  "short": "PHOTON",   "cost": 550, "ammo_type": &"photonic",  "ammo_label": "PHOTONIC", "max_ammo": 40, "accent": Color("#d8a8ff"), "tex": "res://assets/weapons/photon_pulse.png"},
	&"photon_scythe": {"name": "PHOTON SCYTHE", "short": "SCYTHE",   "cost": 600, "ammo_type": &"photonic",  "ammo_label": "PHOTONIC", "max_ammo": 40, "accent": Color("#d8a8ff"), "tex": "res://assets/weapons/photon_scythe.png"},
	&"photon_nuke":   {"name": "PHOTON NUKE",   "short": "PH-NUKE",  "cost": 800, "ammo_type": &"photonic",  "ammo_label": "PHOTONIC", "max_ammo": 40, "accent": Color("#d8d3e8"), "tex": "res://assets/weapons/photon_nuke.png"},
	&"photon_rail":   {"name": "PHOTON RAIL",   "short": "PH-RAIL",  "cost": 650, "ammo_type": &"photonic",  "ammo_label": "PHOTONIC", "max_ammo": 40, "accent": Color("#cfa0ff"), "tex": "res://assets/weapons/photon_rail.png"},
}

# Unified Market/Exchange card size (shared across Resources, Components, Guns & Ammo!)
const MARKET_CARD_SIZE: Vector2 = Vector2(236.0, 146.0)
const MARKET_TWO_ROW_H: float   = 300.0 # 2 x 146 px cards + 8 px vertical gap

# Tiered Ammo Shop Catalog (Tier I unlocked: Plasma, Slugs | Tier II locked: Ion Cells, Photonic)
const AMMO_SHOP_ITEMS: Array[Dictionary] = [
	{"id": &"plasma",    "label": "PLASMA",   "tier": 1, "pack": 10, "max": 40, "cost": 25, "accent": Color("#ff9436"), "base_res": [&"hydro", &"oxa"],                "crafted_at": "SIPHON"},
	{"id": &"slugs",     "label": "SLUGS",    "tier": 1, "pack": 15, "max": 60, "cost": 20, "accent": Color("#66e0ff"), "base_res": [&"ferrum", &"ndymium"],           "crafted_at": "FORGE"},
	{"id": &"ion_cells", "label": "ION",      "tier": 2, "pack": 2,  "max": 10, "cost": 40, "accent": Color("#5cd8ff"), "base_res": [&"hydro", &"ndymium", &"silica"], "crafted_at": "SCIENCE STN"},
	{"id": &"photonic",  "label": "PHOTONIC", "tier": 2, "pack": 10, "max": 40, "cost": 35, "accent": Color("#d8a8ff"), "base_res": [&"nevun", &"aurum", &"silica"],   "crafted_at": "SCIENCE STN"},
]

# Tiered Guns Shop Catalog (Tier I unlocked; Tier II locked until civilization_tier >= 2)
const GUN_SHOP_CATALOG: Array[Dictionary] = [
	{"id": &"plasma_cannon", "display": "PLASMA PULSE", "tier": 1, "cost": 350, "fire_type": "PULSE", "dmg": "24",   "mag": "40/240"},
	{"id": &"mag_pulse",     "display": "MAG PULSE",    "tier": 1, "cost": 400, "fire_type": "PULSE", "dmg": "13X3", "mag": "60/300"},
	{"id": &"plasma_nuke",   "display": "PLASMA NUKE",  "tier": 1, "cost": 650, "fire_type": "AOE",   "dmg": "110",  "mag": "10/60"},
	{"id": &"railgun",       "display": "RAILGUN",      "tier": 2, "cost": 450, "fire_type": "LASER", "dmg": "95",   "mag": "20/120"},
	{"id": &"mag_nuke",      "display": "MAG NUKE",     "tier": 2, "cost": 700, "fire_type": "AOE",   "dmg": "115",  "mag": "10/60"},
	{"id": &"plasma_laser",  "display": "PLASMA LASER", "tier": 2, "cost": 500, "fire_type": "LASER", "dmg": "15/T", "mag": "40/240"},
]

# Closed/folded orbital square region inside each 800x600 (8x6, 100x100/frame) albedo sheet:
# Row 5, Col 7 (x=700..800, y=500..600) has the exact folded 40x40 square at (730, 530, 40, 40)!
const ORBITAL_CLOSED_SRC_RECT: Rect2 = Rect2(730.0, 530.0, 40.0, 40.0)
const ORBITAL_SHOP_ITEMS: Array[Dictionary] = [
	{"id": &"turret",   "name": "TURRET",   "cost": 300, "accent": Color("#5ce6be"), "tex": "res://assets/orbital_turret/orbital_turret_albedo.png"},
	{"id": &"siphon",   "name": "SIPHON",   "cost": 450, "accent": Color("#5cd8ff"), "tex": "res://assets/orbital_siphon/orbital_siphon_albedo.png"},
	{"id": &"research", "name": "RESEARCH", "cost": 600, "accent": Color("#b98eff"), "tex": "res://assets/orbital_research/orbital_research_albedo.png"},
	{"id": &"furnace",  "name": "FURNACE",  "cost": 750, "accent": Color("#ff9436"), "tex": "res://assets/orbital_furnace/orbital_furnace_albedo.png"},
]

# Market Exchange Catalogs (Prices, Demand & Supply vary dynamically per inspected planet!)
const MARKET_RESOURCES: Array[Dictionary] = [
	{"id": &"silica",  "sym": "Si", "name": "SILICA",  "base_price": 22, "accent": Color("#73c4f0")},
	{"id": &"ferrum",  "sym": "Fe", "name": "FERRUM",  "base_price": 26, "accent": Color("#96a2b4")},
	{"id": &"oxa",     "sym": "O",  "name": "OXA",     "base_price": 30, "accent": Color("#389de8")},
	{"id": &"ndymium", "sym": "Nd", "name": "NDYMIUM", "base_price": 44, "accent": Color("#5aa8e6")},
	{"id": &"hydro",   "sym": "H",  "name": "HYDRO",   "base_price": 24, "accent": Color("#4a78c2")},
	{"id": &"nevun",   "sym": "Ne", "name": "NEVUN",   "base_price": 62, "accent": Color("#26cc72")},
	{"id": &"aurum",   "sym": "Au", "name": "AURUM",   "base_price": 78, "accent": Color("#e6c260")},
]

# Component Subsections for Market/Exchange: REFINED, UTILITY, PASSIVE
const COMPONENT_SECTIONS: Array[Dictionary] = [
	{"id": &"refined", "label": "REFINED"},
	{"id": &"utility", "label": "UTILITY"},
	{"id": &"passive", "label": "PASSIVE"},
]

const MARKET_COMPONENTS: Array[Dictionary] = [
	# ---- REFINED (assets/components/) ----
	{"id": &"wafer_hover",          "sym": "SiW",  "name": "SI WAFER",     "category": &"refined", "base_price": 115, "icon": 0, "accent": Color("#70c0ee"), "tex": "res://assets/components/wafer_hover.png",          "base_res": [&"silica", &"aurum"],             "crafted_at": "FORGE"},
	{"id": &"ceramics",             "sym": "CeR",  "name": "CERAMICS",     "category": &"refined", "base_price": 130, "icon": 1, "accent": Color("#e6a324"), "tex": "res://assets/components/ceramics.png",             "base_res": [&"silica", &"oxa"],               "crafted_at": "FORGE"},
	{"id": &"aerogel",              "sym": "AeG",  "name": "AEROGEL",      "category": &"refined", "base_price": 155, "icon": 2, "accent": Color("#64c6f2"), "tex": "res://assets/components/aerogel.png",              "base_res": [&"silica", &"hydro"],             "crafted_at": "SIPHON"},
	{"id": &"crystal_cluster",      "sym": "CrY",  "name": "CRYSTAL",      "category": &"refined", "base_price": 185, "icon": 4, "accent": Color("#b882f2"), "tex": "res://assets/components/crystal_cluster.png",      "base_res": [&"nevun", &"silica"],             "crafted_at": "SCIENCE STN"},
	{"id": &"microprocessor",       "sym": "uPU",  "name": "MICROPROC",    "category": &"refined", "base_price": 240, "icon": 5, "accent": Color("#f7cd4d"), "tex": "res://assets/components/microprocessor.png",       "base_res": [&"silica", &"aurum", &"ferrum"],  "crafted_at": "SCIENCE STN"},
	{"id": &"nanochip",             "sym": "nCh",  "name": "NANOCHIP",     "category": &"refined", "base_price": 310, "icon": 5, "accent": Color("#b98eff"), "tex": "res://assets/components/nanochip.png",             "base_res": [&"silica", &"aurum", &"nevun"],   "crafted_at": "SCIENCE STN"},
	{"id": &"reactor_cell",         "sym": "RxC",  "name": "REACTOR CELL", "category": &"refined", "base_price": 360, "icon": 2, "accent": Color("#5ee68a"), "tex": "res://assets/components/reactor_cell.png",         "base_res": [&"hydro", &"ndymium", &"ferrum"], "crafted_at": "FORGE"},
	{"id": &"quantum_computer",     "sym": "QPU",  "name": "QUANTUM CORE", "category": &"refined", "base_price": 480, "icon": 5, "accent": Color("#f0b842"), "tex": "res://assets/components/quantum_computer.png",     "base_res": [&"nevun", &"ndymium", &"aurum"],  "crafted_at": "SCIENCE STN"},
	{"id": &"positronium_core",     "sym": "PsC",  "name": "POSITRONIUM",  "category": &"refined", "base_price": 620, "icon": 4, "accent": Color("#58f08a"), "tex": "res://assets/components/positronium_core.png",     "base_res": [&"nevun", &"hydro", &"aurum"],    "crafted_at": "SCIENCE STN"},
	# ---- UTILITY (assets/utility_components/) ----
	{"id": &"plate_steel",          "sym": "StP",  "name": "STEEL PLATE",  "category": &"utility", "base_price": 120, "icon": 1, "accent": Color("#9cb6d4"), "tex": "res://assets/utility_components/plate_steel.png",  "base_res": [&"ferrum", &"silica"],            "crafted_at": "FORGE"},
	{"id": &"plate_mint",           "sym": "MtP",  "name": "MINT PLATE",   "category": &"utility", "base_price": 165, "icon": 1, "accent": Color("#4fd6c8"), "tex": "res://assets/utility_components/plate_mint.png",   "base_res": [&"ferrum", &"nevun"],             "crafted_at": "FORGE"},
	{"id": &"plate_violet",         "sym": "VtP",  "name": "VIOLET PLATE", "category": &"utility", "base_price": 215, "icon": 1, "accent": Color("#c89eff"), "tex": "res://assets/utility_components/plate_violet.png", "base_res": [&"ferrum", &"ndymium", &"nevun"], "crafted_at": "FORGE"},
	{"id": &"fuel_cell",            "sym": "FuC",  "name": "FUEL CELL",    "category": &"utility", "base_price": 110, "icon": 2, "accent": Color("#64d6d6"), "tex": "res://assets/utility_components/fuel_cell.png",    "base_res": [&"hydro", &"oxa"],                "crafted_at": "SIPHON"},
	{"id": &"ion_fuel_cell",        "sym": "IoF",  "name": "ION FUEL",     "category": &"utility", "base_price": 195, "icon": 2, "accent": Color("#4ec4ff"), "tex": "res://assets/utility_components/ion_fuel_cell.png","base_res": [&"hydro", &"ndymium"],            "crafted_at": "SIPHON"},
	{"id": &"uranium_cell",         "sym": "U235", "name": "URANIUM CELL", "category": &"utility", "base_price": 280, "icon": 2, "accent": Color("#f7be2e"), "tex": "res://assets/utility_components/uranium_cell.png", "base_res": [&"nevun", &"ferrum"],             "crafted_at": "FORGE"},
	# ---- PASSIVE (assets/utility_components/) ----
	{"id": &"detector",             "sym": "Det",  "name": "DETECTOR",     "category": &"passive", "base_price": 220, "icon": 4, "accent": Color("#48c4ff"), "tex": "res://assets/utility_components/detector.png",             "base_res": [&"silica", &"ndymium"],         "crafted_at": "SCIENCE STN"},
	{"id": &"heatsink",             "sym": "HtS",  "name": "HEATSINK",     "category": &"passive", "base_price": 175, "icon": 3, "accent": Color("#68d0f9"), "tex": "res://assets/utility_components/heatsink.png",             "base_res": [&"ferrum", &"oxa"],             "crafted_at": "FORGE"},
	{"id": &"superconductor",       "sym": "SuC",  "name": "SUPERCOND",    "category": &"passive", "base_price": 295, "icon": 3, "accent": Color("#68d0f9"), "tex": "res://assets/utility_components/superconductor.png",       "base_res": [&"ndymium", &"hydro"],          "crafted_at": "SCIENCE STN"},
	{"id": &"optoelectronic_relay", "sym": "Opt",  "name": "OPTO RELAY",   "category": &"passive", "base_price": 255, "icon": 4, "accent": Color("#48b4ff"), "tex": "res://assets/utility_components/optoelectronic_relay.png", "base_res": [&"silica", &"nevun", &"aurum"], "crafted_at": "SCIENCE STN"},
]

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

# Ship & Floating Bay visual scales (+20% across the board: 0.60x ship holo, 1.44x floating bay boxes)
const SHIP_HOLO_SCALE: float = 0.60
const FLOATING_BOX_SCALE: float = 1.44

# Base 1x slot & card dimensions inside 1.44x floating bays (~84x84 px slots, ~79x79 px cards on screen)
const BAY_SLOT_SIZE_PX: float = 58.0
const CARD_VISUAL_SCALE: float = 1.16 # 55 px card inside 58 px slot
const RESOURCE_CHUNK_SCREEN_RAD: float = 25.3 # Preserves exact v19 on-screen 3D chunk visual size (55 * 0.23 * 2.0)
const PLANET_CARD_SCALE: float = 1.40
const MAX_STORAGE_STACK: int = 20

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
@export var max_stack_size: int = MAX_STORAGE_STACK

# Synced by player_weapon_mount.gd (`"projectile_counts" in pda`)
var projectile_counts: Dictionary = {
	&"plasma": 40,
	&"slugs": 60,
	&"ion_cells": 10,
	&"photonic": 40,
}

# Station/Exchange vendor ammo stock (refreshed per planet, decrements as you buy!)
var _shop_ammo_stock: Dictionary = {
	&"plasma": 30,
	&"slugs": 45,
	&"ion_cells": 6,
	&"photonic": 30,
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
var _ship_star_bg: StarryNebulaBackdrop = null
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
var _planet_stage: PlanetShowcaseStage
var _planet_landscape: PlanetLandscapePlaceholder
var _planet_title_lbl: PixelLabel
var _planet_info_title_lbl: PixelLabel
var _planet_meta_lbl: PixelLabel
var _planet_lore_lbl: PixelLabel
var _native_res_strip: NativeResourcesStrip
var _quest_list_vb: VBoxContainer
var _quest_rows: Array[DonutQuestRow] = []
var _quest_minimap: QuestObjectiveMinimap
var _shipyard_panel: ShipyardPreviewPanel
var _market_scroll: HorizontalWheelScroll = null
var _market_strip: HBoxContainer = null
var _market_mode_btn_res: PixelButton = null
var _market_mode_btn_comp: PixelButton = null
var _market_mode_btn_guns: PixelButton = null
var _market_mode_btn_ammo: PixelButton = null
var _market_header_lbl: PixelLabel = null
var _market_mode: StringName = &"resources"
var _market_quotes: Dictionary = {} # item_id -> Dictionary (buy_price, sell_price, demand, supply, history, ...)
var _market_cards: Dictionary = {}  # item_id -> MarketItemCard
var _tx_terminal: ShopTransactionTerminal = null
var _shop_cargo_bay: HudSlotBay = null
var _component_inventory: Dictionary = {&"wafer_hover": 3, &"plate_steel": 2}
var _ammo_buttons: Dictionary = {}
var _gun_shop_slots: Dictionary = {}
var _owned_weapons: Dictionary = {&"plasma_cannon": true}
var _seeded_starter_cargo: bool = false
var _using_sample_cargo: bool = false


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
	log_message("INCOMING: COMMANDER VANCE", COL_HIGHLIGHT)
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
	_refresh_planet_visuals()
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
	_refresh_planet_visuals()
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
		log_message("ACQUIRED +%d %s (TOT:%d)" % [delta, str(res_type).to_upper(), new_amount], COL_HIGHLIGHT)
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
	if _ship_star_bg != null and current_tab == TabMode.SHIP_AND_CARGO:
		_ship_star_bg.step_animation(_time)
	if current_tab == TabMode.PLANET_PDA:
		if _planet_stage != null:
			_planet_stage.step_animation(_time)
		if _quest_minimap != null:
			_quest_minimap.step_animation(_time)
		if _shipyard_panel != null:
			_shipyard_panel.step_animation(_time)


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

	if mode == TabMode.PLANET_PDA:
		_mirror_cargo_to_shop()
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
	_mirror_cargo_to_shop()


func _cancel_pickup() -> void:
	if _held_item.is_empty():
		return
	var cap: int = maxi(max_stack_size, 1)
	var target_bay: HudSlotBay = _cargo_hold_bay if _held_origin_bay == &"cargo" else (_mod_slots_bay if _held_origin_bay == &"mods" else null)
	if target_bay != null and _held_origin_idx >= 0:
		var orig: Dictionary = target_bay.get_slot_item(_held_origin_idx)
		if orig.is_empty():
			target_bay.set_slot_item(_held_origin_idx, _held_item)
			_clear_held_item()
			return
		elif str(orig.get("kind", "resource")) == "resource" and str(_held_item.get("kind", "resource")) == "resource" and (orig.get("res_id", &"") as StringName) == (_held_item.get("res_id", &"") as StringName):
			var merged_qty: int = int(orig.get("qty", 0)) + int(_held_item.get("qty", 0))
			orig["qty"] = mini(merged_qty, cap)
			target_bay.set_slot_item(_held_origin_idx, orig)
			var rem: int = merged_qty - cap
			if rem > 0 and _cargo_hold_bay != null:
				var rem_item: Dictionary = _held_item.duplicate()
				rem_item["qty"] = rem
				_cargo_hold_bay.place_in_first_empty(rem_item)
			_clear_held_item()
			return
	if _cargo_hold_bay != null:
		_cargo_hold_bay.place_in_first_empty(_held_item)
	_clear_held_item()


func _on_bay_slot_clicked(bay_id: StringName, slot_idx: int) -> void:
	var bay: HudSlotBay = _cargo_hold_bay if bay_id == &"cargo" else _mod_slots_bay
	if bay == null:
		return
	var clicked: Dictionary = bay.get_slot_item(slot_idx)
	var cap: int = maxi(max_stack_size, 1)

	if not _held_item.is_empty() and bay_id == &"mods" and str(_held_item.get("kind", "resource")) == "resource":
		log_message("MOD SLOTS REQUIRE MODULE CARDS", COL_TEXT_DIM)
		return

	if _held_item.is_empty():
		if clicked.is_empty():
			return
		bay.set_slot_item(slot_idx, {})
		_set_held_item(clicked, bay_id, slot_idx)
		var lbl: String = str(clicked.get("res_id", clicked.get("item_id", "ITEM"))).to_upper()
		log_message("PICKED UP %s" % lbl, COL_HIGHLIGHT)
	else:
		# Merge identical resource stacks up to max_stack_size (20)
		var held_is_res: bool = str(_held_item.get("kind", "resource")) == "resource"
		var target_is_res: bool = (not clicked.is_empty()) and str(clicked.get("kind", "resource")) == "resource"
		if held_is_res and target_is_res and (_held_item.get("res_id", &"") as StringName) == (clicked.get("res_id", &"") as StringName):
			var q_slot: int = int(clicked.get("qty", 0))
			var q_held: int = int(_held_item.get("qty", 0))
			if q_slot < cap:
				var transfer: int = mini(q_held, cap - q_slot)
				var merged: Dictionary = clicked.duplicate()
				merged["qty"] = q_slot + transfer
				bay.set_slot_item(slot_idx, merged)
				var rem: int = q_held - transfer
				var res_lbl: String = str(_held_item.get("res_id", &"")).to_upper()
				if rem <= 0:
					log_message("MERGED %s (%d/%d)" % [res_lbl, q_slot + transfer, cap], COL_TEXT_NORMAL)
					_clear_held_item()
				else:
					var left_item: Dictionary = _held_item.duplicate()
					left_item["qty"] = rem
					_set_held_item(left_item, _held_origin_bay, _held_origin_idx)
					log_message("STACK FULL %s (%d/%d)" % [res_lbl, cap, cap], COL_HIGHLIGHT)
				return

		var prev_target: Dictionary = clicked.duplicate()
		var to_place: Dictionary = _held_item.duplicate()
		var overflow: int = 0
		if held_is_res and int(to_place.get("qty", 0)) > cap:
			overflow = int(to_place["qty"]) - cap
			to_place["qty"] = cap

		bay.set_slot_item(slot_idx, to_place)
		var placed_lbl: String = str(to_place.get("res_id", to_place.get("item_id", "ITEM"))).to_upper()
		if prev_target.is_empty():
			var bay_name: String = "CARGO" if bay_id == &"cargo" else "MOD"
			log_message("STORED %s IN %s %02d" % [placed_lbl, bay_name, slot_idx + 1], COL_TEXT_NORMAL)
			_mirror_cargo_to_shop()
			if overflow > 0:
				var rem_item: Dictionary = _held_item.duplicate()
				rem_item["qty"] = overflow
				_set_held_item(rem_item, _held_origin_bay, _held_origin_idx)
			else:
				_clear_held_item()
		else:
			_set_held_item(prev_target, bay_id, slot_idx)
			var swap_lbl: String = str(prev_target.get("res_id", prev_target.get("item_id", "ITEM"))).to_upper()
			log_message("SWAPPED WITH %s" % swap_lbl, COL_HIGHLIGHT)
			_mirror_cargo_to_shop()


func _on_bay_slot_split_clicked(bay_id: StringName, slot_idx: int) -> void:
	if not _held_item.is_empty():
		return
	var bay: HudSlotBay = _cargo_hold_bay if bay_id == &"cargo" else _mod_slots_bay
	if bay == null:
		return
	var clicked: Dictionary = bay.get_slot_item(slot_idx)
	if clicked.is_empty() or str(clicked.get("kind", "resource")) != "resource":
		return
	var qty: int = int(clicked.get("qty", 0))
	if qty < 2:
		return
	var take_qty: int = qty / 2
	var stay_qty: int = qty - take_qty
	var stay_item: Dictionary = clicked.duplicate()
	stay_item["qty"] = stay_qty
	bay.set_slot_item(slot_idx, stay_item)
	var held_split: Dictionary = clicked.duplicate()
	held_split["qty"] = take_qty
	_set_held_item(held_split, bay_id, slot_idx)
	var lbl: String = str(clicked.get("res_id", &"")).to_upper()
	log_message("SPLIT %s x%d" % [lbl, take_qty], COL_HIGHLIGHT)
	_mirror_cargo_to_shop()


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
	_refresh_gun_shop_equipped(new_wid)
	var mount: Node = _get_weapon_mount()
	if mount != null and mount.has_method(&"equip_weapon_by_id"):
		mount.equip_weapon_by_id(new_wid)
	log_message("EQUIPPED %s" % str(new_wid).to_upper(), COL_HIGHLIGHT)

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
	log_message("INSTALLED ABILITY: %s" % str(mod_id).to_upper(), COL_HIGHLIGHT)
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
	log_message("REINFORCED HULL WITH %s (%d/%d)" % [str(rid).to_upper(), hull_hits, hull_max_hits], COL_HIGHLIGHT)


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
	log_message("REFUELED WITH %s (%d%%)" % [str(rid).to_upper(), int(roundf(fuel_ratio * 100.0))], COL_HIGHLIGHT)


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
	dim.color = Color(0.016, 0.025, 0.052, 0.76)
	_root.add_child(dim)

	# Outer Minimal Curved Shell (unified 2.0 px outline, no metal frame)
	_shell = CurvedPanel.new(_panel_shader, 14.0, UI_BORDER_W, COL_STEEL_MUTED, COL_VOID, true, 14)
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

	_galaxy_workspace = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 8)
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

	_btn_tab_ship = PixelButton.new("SHIP & CARGO", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 2)
	_btn_tab_ship.pressed.connect(func() -> void: _switch_tab(TabMode.SHIP_AND_CARGO))
	bar.add_child(_btn_tab_ship)

	_btn_tab_planet = PixelButton.new("PLANET PDA", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 2)
	_btn_tab_planet.pressed.connect(func() -> void: _switch_tab(TabMode.PLANET_PDA))
	bar.add_child(_btn_tab_planet)

	_btn_tab_galaxy = PixelButton.new("GALAXY MAP", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 2)
	_btn_tab_galaxy.pressed.connect(func() -> void: _switch_tab(TabMode.GALAXY_MAP))
	bar.add_child(_btn_tab_galaxy)

	var spacer_r: Control = Control.new()
	spacer_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer_r)

	_lbl_status = PixelLabel.new("", COL_TEXT_DIM, 2)
	bar.add_child(_lbl_status)
	_refresh_status_bar()

	var close_btn: PixelButton = PixelButton.new("X", _panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 2)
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
	var log_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 12.0, UI_BORDER_W, COL_STEEL, COL_PANEL, true, 10)
	log_panel.custom_minimum_size = Vector2(246, 0)
	hbox.add_child(log_panel)

	var log_vb: VBoxContainer = VBoxContainer.new()
	log_vb.add_theme_constant_override("separation", 8)
	log_panel.add_child(log_vb)
	log_vb.add_child(PixelLabel.new("LOG:", COL_TEXT_NORMAL, 2))

	_log_box = PixelLogBox.new(2)
	_log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_vb.add_child(_log_box)

	# MAIN RIGHT PANEL: 2D STARRY NEBULA BACKDROP + FREE-FLOATING ELASTIC SHIP HOLOGRAM STAGE
	var ship_panel: Control = Control.new()
	ship_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ship_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ship_panel.clip_contents = true
	hbox.add_child(ship_panel)

	# Smooth 2D starry gradient + twinkling stars behind the ship holo & floating bays
	_ship_star_bg = StarryNebulaBackdrop.new(_panel_shader, 7331, 0.0, 12.0)
	_ship_star_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ship_panel.add_child(_ship_star_bg)

	var ship_margin: MarginContainer = MarginContainer.new()
	ship_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ship_margin.add_theme_constant_override("margin_left", 10)
	ship_margin.add_theme_constant_override("margin_right", 10)
	ship_margin.add_theme_constant_override("margin_top", 10)
	ship_margin.add_theme_constant_override("margin_bottom", 10)
	ship_panel.add_child(ship_margin)

	var ship_outer_vb: VBoxContainer = VBoxContainer.new()
	ship_outer_vb.add_theme_constant_override("separation", 6)
	ship_margin.add_child(ship_outer_vb)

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
		var sbtn: PixelButton = PixelButton.new(str(sdata["short"]), _panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 2)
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
	_mod_slots_bay.slot_split_clicked.connect(_on_bay_slot_split_clicked)
	_ship_stage.add_floating_bay("mods", "MOD SLOTS", _mod_slots_bay, false, 1, 0.48, 2.95, Vector2(0.66, 0.88), Vector2(3.0, 3.4))

	_cargo_hold_bay = HudSlotBay.new(&"cargo", "CARGO HOLD", 6, 3, _panel_shader)
	_cargo_hold_bay.slot_clicked.connect(_on_bay_slot_clicked)
	_cargo_hold_bay.slot_split_clicked.connect(_on_bay_slot_split_clicked)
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
	if _shipyard_panel != null:
		_shipyard_panel.set_ship_schematic(data)
	for sid: StringName in _ship_switch_btns.keys():
		var b: PixelButton = _ship_switch_btns[sid] as PixelButton
		if b != null:
			b.set_active(sid == key)
	_sync_cargo_from_inventory()


func _sync_cargo_from_inventory() -> void:
	if _cargo_hold_bay == null:
		return
	var cap: int = maxi(max_stack_size, 1)

	# Seed starter Plasma Cannon card once (don't duplicate if player already moved/equipped it)
	var starter_items: Array[Dictionary] = []
	if not _seeded_starter_cargo:
		starter_items.append({
			"kind": &"weapon",
			"item_id": &"plasma_cannon",
			"tex": "res://assets/weapons/plasma_cannon.png",
		})

	var inv_totals: Dictionary = {}
	var has_inv_res: bool = false
	if Inventory != null:
		for r_key: StringName in Inventory.items.keys():
			var amt: int = int(Inventory.items[r_key])
			if amt > 0:
				inv_totals[r_key] = amt
				has_inv_res = true

	if has_inv_res:
		_using_sample_cargo = false
		_seeded_starter_cargo = true
		_cargo_hold_bay.sync_resource_totals(inv_totals, cap, starter_items, _held_item)
	elif not _seeded_starter_cargo:
		# First-boot sample cargo (Hydro: 34 splits into 20 + 14 to showcase max stack = 20!)
		_seeded_starter_cargo = true
		_using_sample_cargo = true
		var sample_totals: Dictionary = {
			&"ferrum": 18,
			&"hydro": 34,
			&"aurum": 9,
		}
		_cargo_hold_bay.sync_resource_totals(sample_totals, cap, starter_items, _held_item)
	_mirror_cargo_to_shop()


# ==============================================================================
# TAB 2: PLANET PDA WORKSPACE
# - Left Half (50%): Vertical Planet Window (3D iso grid + starry sky + Galaxy Map
#                    holo planet + embedded bottom "NATIVE:" floating resource chunks
#                    window with zero item text) stacked above Tooltip (Landscape + Info)
# - Right Half (50%):
#     Top (~20% taller): Collapsible QUESTS window (Left scrollable quest list +
#                        Right fixed QuestObjectiveMinimap showing objective location)
#     Bottom: Greater "SHOP" window (vertically scrollable) housing:
#       1. Left column: WEAPONS window -> minimizable GUNS (Tier I + locked Tier II)
#          stacked above minimizable AMMO (horizontal cards, vertically scrollable)
#       2. Right column: STATIONS window (matched full length of WEAPONS, Tier I cubes
#          + Tier II locked header for future stations, vertically scrollable)
#       3. Below them inside SHOP: SHIPYARD (4:3 horizontal aspect ratio, greyed-out
#          active ship over starry nebula gradient + 2D blueprint grid lines)
# ==============================================================================
func _build_planet_workspace() -> Control:
	var main_hb: HBoxContainer = HBoxContainer.new()
	main_hb.add_theme_constant_override("separation", 12)

	# ---- LEFT HALF (50%): VERTICAL PLANET WINDOW + TOOLTIP (LANDSCAPE & INFO) ----
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.0
	left_col.add_theme_constant_override("separation", 10)
	main_hb.add_child(left_col)

	_planet_stage = PlanetShowcaseStage.new(_panel_shader)
	_planet_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planet_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planet_stage.size_flags_stretch_ratio = 2.15
	left_col.add_child(_planet_stage)
	_planet_title_lbl = _planet_stage.get_title_label()
	_native_res_strip = _planet_stage.get_native_strip()

	# Ship-Cargo-styled Tooltip Textbox directly below the planet (landscape placeholder + planet info)
	var tooltip_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 10)
	tooltip_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tooltip_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_panel.size_flags_stretch_ratio = 0.85
	tooltip_panel.custom_minimum_size = Vector2(0.0, 168.0)
	left_col.add_child(tooltip_panel)

	var tip_hb: HBoxContainer = HBoxContainer.new()
	tip_hb.add_theme_constant_override("separation", 12)
	tooltip_panel.add_child(tip_hb)

	_planet_landscape = PlanetLandscapePlaceholder.new(_panel_shader)
	_planet_landscape.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_planet_landscape.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_planet_landscape.size_flags_stretch_ratio = 0.72
	_planet_landscape.custom_minimum_size = Vector2(180.0, 124.0)
	tip_hb.add_child(_planet_landscape)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_vb.size_flags_stretch_ratio = 1.28
	info_vb.add_theme_constant_override("separation", 6)
	tip_hb.add_child(info_vb)

	_planet_info_title_lbl = PixelLabel.new("SECTOR 04 // PURPLE EARTH", COL_TEXT_NORMAL, 2)
	info_vb.add_child(_planet_info_title_lbl)

	_planet_meta_lbl = PixelLabel.new("ZONE: GOLDILOCKS // ATMO: EXOTIC", COL_TEXT_DIM, 1)
	info_vb.add_child(_planet_meta_lbl)

	var tip_div: ColorRect = ColorRect.new()
	tip_div.custom_minimum_size = Vector2(0.0, 1.0)
	tip_div.color = COL_STEEL_DIM
	info_vb.add_child(tip_div)

	_planet_lore_lbl = PixelLabel.new("", COL_TEXT_NORMAL, 1, true)
	_planet_lore_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_vb.add_child(_planet_lore_lbl)

	# ---- RIGHT HALF (50%): TALLER QUEST WINDOW (WITH FIXED MINIMAP) + SCROLLABLE SHOP ----
	var right_col: VBoxContainer = VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 10)
	main_hb.add_child(right_col)

	# 1. QUESTS WINDOW (~20% bigger downwards: left scrollable quests + right fixed objective minimap)
	var quest_body_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 9)
	quest_body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var quest_split: HBoxContainer = HBoxContainer.new()
	quest_split.add_theme_constant_override("separation", 10)
	quest_body_panel.add_child(quest_split)

	var quest_scroll: ScrollContainer = ScrollContainer.new()
	quest_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	quest_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_apply_sleek_scroll_theme(quest_scroll)
	quest_split.add_child(quest_scroll)

	_quest_list_vb = VBoxContainer.new()
	_quest_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quest_list_vb.add_theme_constant_override("separation", 6)
	quest_scroll.add_child(_quest_list_vb)

	# Fixed Objective Minimap on the right side of the quest window (never scrolls!)
	_quest_minimap = QuestObjectiveMinimap.new(_panel_shader)
	_quest_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_split.add_child(_quest_minimap)

	var quest_sec: CollapsiblePdaSection = CollapsiblePdaSection.new("QUESTS", quest_body_panel, _panel_shader, true)
	quest_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_sec.size_flags_vertical = Control.SIZE_EXPAND_FILL
	quest_sec.size_flags_stretch_ratio = 0.64
	quest_sec.custom_minimum_size = Vector2(0.0, 186.0)
	right_col.add_child(quest_sec)

	# 2. GREATER "SHOP" WINDOW BELOW QUESTS
	#    Full-width spacious vertically scrollable window housing:
	#      - MARKET // EXCHANGE (4 tabs: RESOURCES w/ stock graphs, COMPONENTS, GUNS, AMMO)
	#      - TRANSACTION (3-slot purchase/sale staging bay + right live Ship Cargo Hold slots)
	#      - STATIONS (minimizable, big horizontally scrollable folded orbital cube cards)
	#      - SHIPYARD (edge-to-edge 4:3 horizontal hangar preview)
	var shop_outer: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 8)
	shop_outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_outer.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var shop_scroll: ScrollContainer = ScrollContainer.new()
	shop_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_apply_sleek_scroll_theme(shop_scroll)
	shop_outer.add_child(shop_scroll)

	var shop_vb: VBoxContainer = VBoxContainer.new()
	shop_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_vb.add_theme_constant_override("separation", 12)
	shop_scroll.add_child(shop_vb)

	# A. MARKET // EXCHANGE Window (Resources + Components + Guns + Ammo tabs)
	shop_vb.add_child(_build_market_window())

	# B. TRANSACTION Window (left 3-slot purchase/sale terminal + right live Ship Cargo slots)
	shop_vb.add_child(_build_transaction_window())

	# C. STATIONS Window (big horizontal folded-cube cards, horizontally scrollable)
	shop_vb.add_child(_build_orbitals_shop())

	# D. SHIPYARD Window (below, edge-to-edge 4:3 horizontal aspect ratio)
	shop_vb.add_child(_build_shipyard_window())

	var shop_sec: CollapsiblePdaSection = CollapsiblePdaSection.new("SHOP", shop_outer, _panel_shader, true)
	shop_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_sec.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_sec.size_flags_stretch_ratio = 1.36
	right_col.add_child(shop_sec)

	_refresh_planet_visuals()
	_refresh_quests()
	return main_hb


static func _apply_sleek_scroll_theme(sc: ScrollContainer) -> void:
	var th: Theme = Theme.new()
	var grab: StyleBoxFlat = StyleBoxFlat.new()
	grab.bg_color = COL_STEEL
	grab.set_corner_radius_all(3)
	var grab_hi: StyleBoxFlat = StyleBoxFlat.new()
	grab_hi.bg_color = COL_HIGHLIGHT
	grab_hi.set_corner_radius_all(3)
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(0.035, 0.060, 0.105, 0.58)
	track.set_corner_radius_all(3)
	var empty: StyleBoxEmpty = StyleBoxEmpty.new()

	for sb_type: String in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("grabber", sb_type, grab)
		th.set_stylebox("grabber_highlight", sb_type, grab_hi)
		th.set_stylebox("grabber_pressed", sb_type, grab_hi)
		th.set_stylebox("scroll", sb_type, track)
		th.set_stylebox("scroll_focus", sb_type, track)
		th.set_icon("increment", sb_type, ImageTexture.new())
		th.set_icon("decrement", sb_type, ImageTexture.new())
		th.set_stylebox("increment_highlight", sb_type, empty)
		th.set_stylebox("decrement_highlight", sb_type, empty)
	sc.theme = th


func _refresh_planet_visuals() -> void:
	var p_type: String = str(_inspected_planet.get("type", "purple_earth"))
	var sec_name: String = str(_inspected_planet.get("sector_name", "SECTOR 04")).to_upper()
	var zone_name: String = str(_inspected_planet.get("zone", "GOLDILOCKS")).to_upper()
	var profile: Dictionary = PLANET_HOLO_PROFILES.get(p_type, PLANET_HOLO_PROFILES["rocky"])
	var p_label: String = p_type.to_upper().replace("_", " ")

	if _planet_title_lbl != null:
		_planet_title_lbl.set_text("PLANET // %s (%s)" % [sec_name, p_label])
	if _planet_info_title_lbl != null:
		_planet_info_title_lbl.set_text("%s // %s" % [sec_name, p_label])
	if _planet_meta_lbl != null:
		var ring_tag: String = "RINGED" if bool(_inspected_planet.get("has_ring", bool(profile["has_ring"]))) else "STANDARD"
		_planet_meta_lbl.set_text("ZONE: %s // CLASS: %s // %s" % [zone_name, p_label, ring_tag])
	if _planet_lore_lbl != null:
		_planet_lore_lbl.set_text(str(profile["lore"]))

	if _planet_landscape != null:
		_planet_landscape.set_planet_biome(p_type, int(_inspected_planet.get("seed", 4123)), profile)

	# Reuse Galaxy Map's exact holo grid planet sphere
	if _planet_stage != null:
		_planet_stage.apply_galaxy_map_holo_planet(_inspected_planet, profile, minimap_ref)

	# Populate embedded "NATIVE:" floating resource chunks window inside the planet display (zero item text!)
	if _native_res_strip != null:
		var res_list: Array = profile["res"]
		var typed_res: Array[StringName] = []
		for rv: Variant in res_list:
			typed_res.append(rv as StringName)
		_native_res_strip.set_resources(typed_res)

	if _quest_minimap != null:
		_quest_minimap.set_sector_seed(int(_inspected_planet.get("seed", 4123)), sec_name)
	_refresh_market_for_planet(profile, sec_name)


func _refresh_quests() -> void:
	if _quest_list_vb == null:
		return
	for child: Node in _quest_list_vb.get_children():
		child.queue_free()
	_quest_rows.clear()

	var q_entries: Array[Dictionary] = []
	if QuestManager != null and not QuestManager.active_quests.is_empty():
		var qi: int = 0
		for qid: StringName in QuestManager.active_quests.keys():
			var q: QuestData = QuestManager.active_quests[qid] as QuestData
			if q != null:
				var ready_tag: String = " [READY]" if QuestManager.can_complete(qid) else ""
				var ang: float = float(qi) * 1.45 + 0.55
				q_entries.append({
					"title": q.title.to_upper() + ready_tag,
					"reward": "ACTIVE",
					"obj_pos": Vector2(0.5 + cos(ang) * 0.28, 0.5 + sin(ang) * 0.28),
					"obj_tag": "OBJ: LIVE",
				})
				qi += 1

	q_entries.append({"title": "RECON OUTER ASTEROID BELT",    "reward": "100C", "obj_pos": Vector2(0.74, 0.28), "obj_tag": "SEC 04-A"})
	q_entries.append({"title": "SALVAGE SICKLE WRECKAGE",      "reward": "200C", "obj_pos": Vector2(0.28, 0.72), "obj_tag": "DEBRIS-7"})
	q_entries.append({"title": "RECOVER ORBITAL DATA CORE",    "reward": "350C", "obj_pos": Vector2(0.76, 0.70), "obj_tag": "BEACON-3"})
	q_entries.append({"title": "ESCORT SIPHON FREIGHTER",      "reward": "280C", "obj_pos": Vector2(0.32, 0.30), "obj_tag": "LANE-02"})
	q_entries.append({"title": "SCAN GRAVITATIONAL ANOMALY",   "reward": "420C", "obj_pos": Vector2(0.64, 0.56), "obj_tag": "RIFT-09"})
	q_entries.append({"title": "CLEAR RAIDER FORWARD OUTPOST", "reward": "550C", "obj_pos": Vector2(0.22, 0.48), "obj_tag": "OUTPOST"})

	for idx: int in range(q_entries.size()):
		var qe: Dictionary = q_entries[idx]
		var row: DonutQuestRow = DonutQuestRow.new(
			str(qe["title"]),
			str(qe["reward"]),
			qe["obj_pos"] as Vector2,
			str(qe["obj_tag"])
		)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.selected.connect(func(r: DonutQuestRow) -> void: _select_quest_row(r))
		_quest_list_vb.add_child(row)
		_quest_rows.append(row)

	if not _quest_rows.is_empty():
		_select_quest_row(_quest_rows[0])


func _select_quest_row(target: DonutQuestRow) -> void:
	for r: DonutQuestRow in _quest_rows:
		r.set_selected(r == target)
	if _quest_minimap != null and target != null:
		_quest_minimap.set_objective(target.objective_pos, target.objective_tag)


func _mirror_cargo_to_shop() -> void:
	if _shop_cargo_bay == null or _cargo_hold_bay == null:
		return
	var count: int = mini(_shop_cargo_bay.get_slot_count(), _cargo_hold_bay.get_slot_count())
	for i: int in range(count):
		_shop_cargo_bay.set_slot_item(i, _cargo_hold_bay.get_slot_item(i))
	if _tx_terminal != null:
		_tx_terminal.refresh_owned_counts(Callable(self, &"_get_owned_trade_qty"))


func _get_owned_trade_qty(item_id: StringName, item_kind: StringName) -> int:
	if item_id == &"":
		return 0
	if item_kind == &"component":
		return int(_component_inventory.get(item_id, 0))
	if item_kind == &"weapon":
		return 1 if _owned_weapons.has(item_id) else 0
	if item_kind == &"ammo":
		return int(projectile_counts.get(item_id, 0))
	if Inventory != null and not _using_sample_cargo:
		return Inventory.get_amount(item_id)
	var tot: int = 0
	if _cargo_hold_bay != null:
		for i: int in range(_cargo_hold_bay.get_slot_count()):
			var d: Dictionary = _cargo_hold_bay.get_slot_item(i)
			if not d.is_empty() and str(d.get("kind", "resource")) == "resource":
				if (d.get("res_id", &"") as StringName) == item_id:
					tot += int(d.get("qty", 0))
	return tot


func _build_market_window() -> Control:
	var body_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 10)
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	body_panel.add_child(vb)

	# Integrated 4-Tab Market Top Bar: [RESOURCES] [COMPONENTS] [GUNS] [AMMO]
	var bar: HBoxContainer = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	vb.add_child(bar)

	_market_mode_btn_res = PixelButton.new("RESOURCES", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
	_market_mode_btn_res.pressed.connect(func() -> void: _set_market_mode(&"resources"))
	bar.add_child(_market_mode_btn_res)

	_market_mode_btn_comp = PixelButton.new("COMPONENTS", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
	_market_mode_btn_comp.pressed.connect(func() -> void: _set_market_mode(&"components"))
	bar.add_child(_market_mode_btn_comp)

	_market_mode_btn_guns = PixelButton.new("GUNS", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
	_market_mode_btn_guns.pressed.connect(func() -> void: _set_market_mode(&"guns"))
	bar.add_child(_market_mode_btn_guns)

	_market_mode_btn_ammo = PixelButton.new("AMMO", _panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
	_market_mode_btn_ammo.pressed.connect(func() -> void: _set_market_mode(&"ammo"))
	bar.add_child(_market_mode_btn_ammo)

	var sp: Control = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)

	_market_header_lbl = PixelLabel.new("SECTOR 04 EXCHANGE", COL_TEXT_DIM, 1)
	bar.add_child(_market_header_lbl)

	# Horizontally scrollable shelf housing whichever of the 4 Market tabs is active
	_market_scroll = HorizontalWheelScroll.new()
	_market_scroll.custom_minimum_size = Vector2(0.0, MARKET_TWO_ROW_H + 18.0)
	_market_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sleek_scroll_theme(_market_scroll)
	vb.add_child(_market_scroll)

	_market_strip = HBoxContainer.new()
	_market_strip.add_theme_constant_override("separation", 10)
	_market_scroll.add_child(_market_strip)

	var sec: CollapsiblePdaSection = CollapsiblePdaSection.new("MARKET // EXCHANGE", body_panel, _panel_shader, true)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sec


func _set_market_mode(mode: StringName) -> void:
	_market_mode = mode
	if _market_mode_btn_res != null:
		_market_mode_btn_res.set_active(_market_mode == &"resources")
	if _market_mode_btn_comp != null:
		_market_mode_btn_comp.set_active(_market_mode == &"components")
	if _market_mode_btn_guns != null:
		_market_mode_btn_guns.set_active(_market_mode == &"guns")
	if _market_mode_btn_ammo != null:
		_market_mode_btn_ammo.set_active(_market_mode == &"ammo")
	if _market_scroll != null:
		_market_scroll.scroll_horizontal = 0
		var target_h: float = MARKET_TWO_ROW_H + 18.0
		_market_scroll.custom_minimum_size = Vector2(0.0, target_h)
	_rebuild_market_cards()


static func _generate_price_history(base_p: int, final_p: int, demand: int, supply: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	# Build a deterministic 12-point stock-market price curve ending at final_p
	var pts: PackedFloat32Array = PackedFloat32Array()
	var n: int = 12
	pts.resize(n)
	var start_p: float = float(base_p) * rng.randf_range(0.88, 1.12)
	var drift_bias: float = float(demand - supply) * 0.015
	var cur: float = start_p
	for i: int in range(n - 1):
		var t: float = float(i) / float(n - 1)
		var target: float = lerpf(start_p, float(final_p), t)
		var jitter: float = rng.randf_range(-0.11, 0.11) * float(base_p)
		cur = maxf(lerpf(cur, target, 0.45) + jitter + float(base_p) * drift_bias, 2.0)
		pts[i] = cur
	pts[n - 1] = float(final_p)
	return pts


func _refresh_market_for_planet(profile: Dictionary, sec_name: String) -> void:
	_market_quotes.clear()
	var p_seed: int = int(_inspected_planet.get("seed", 4123))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = p_seed * 89 + 19

	var native_set: Dictionary = {}
	var res_arr: Array = profile.get("res", [])
	for rv: Variant in res_arr:
		native_set[rv as StringName] = true

	if _market_header_lbl != null:
		_market_header_lbl.set_text("%s // EXCHANGE" % sec_name)

	for r: Dictionary in MARKET_RESOURCES:
		var rid: StringName = r["id"] as StringName
		var base_p: int = int(r["base_price"])
		var is_native: bool = native_set.has(rid)
		var supply: int = rng.randi_range(6, 8) if is_native else rng.randi_range(1, 3)
		var demand: int = rng.randi_range(1, 3) if is_native else rng.randi_range(5, 8)
		var mult: float = 1.0 + float(demand - supply) * 0.085
		var buy_p: int = maxi(int(roundf(float(base_p) * mult)), 6)
		var sell_p: int = maxi(int(roundf(float(buy_p) * 0.85)), 4)
		var hist: PackedFloat32Array = _generate_price_history(base_p, buy_p, demand, supply, rng)
		var pct_delta: int = int(roundf(((hist[hist.size() - 1] - hist[0]) / maxf(hist[0], 1.0)) * 100.0))
		_market_quotes[rid] = {
			"id": rid,
			"kind": &"resource",
			"sym": str(r["sym"]),
			"name": str(r["name"]),
			"accent": r["accent"] as Color,
			"icon": -1,
			"buy_price": buy_p,
			"sell_price": sell_p,
			"demand": demand,
			"supply": supply,
			"native": is_native,
			"history": hist,
			"pct_delta": pct_delta,
		}

	for c: Dictionary in MARKET_COMPONENTS:
		var cid: StringName = c["id"] as StringName
		var base_p: int = int(c["base_price"])
		var supply: int = rng.randi_range(2, 7)
		var demand: int = rng.randi_range(2, 8)
		var mult: float = 1.0 + float(demand - supply) * 0.075
		var buy_p: int = maxi(int(roundf(float(base_p) * mult)), 40)
		var sell_p: int = maxi(int(roundf(float(buy_p) * 0.86)), 30)
		var hist: PackedFloat32Array = _generate_price_history(base_p, buy_p, demand, supply, rng)
		var pct_delta: int = int(roundf(((hist[hist.size() - 1] - hist[0]) / maxf(hist[0], 1.0)) * 100.0))
		_market_quotes[cid] = {
			"id": cid,
			"kind": &"component",
			"category": c.get("category", &"refined") as StringName,
			"sym": str(c["sym"]),
			"name": str(c["name"]),
			"tex": str(c.get("tex", "")),
			"base_res": c.get("base_res", [&"ferrum", &"silica"]),
			"crafted_at": str(c.get("crafted_at", "FORGE")),
			"accent": c["accent"] as Color,
			"icon": int(c["icon"]),
			"buy_price": buy_p,
			"sell_price": sell_p,
			"demand": demand,
			"supply": supply,
			"native": false,
			"history": hist,
			"pct_delta": pct_delta,
		}

	# Seed station vendor ammo stock deterministically per planet so Ammo cards show live stock cells
	for a_cfg: Dictionary in AMMO_SHOP_ITEMS:
		var aid: StringName = a_cfg["id"] as StringName
		var pack_sz: int = int(a_cfg["pack"])
		var max_st: int = int(a_cfg["max"])
		var max_packs: int = maxi(max_st / maxi(pack_sz, 1), 1)
		var avail_packs: int = rng.randi_range(maxi(max_packs - 2, 1), max_packs)
		_shop_ammo_stock[aid] = mini(avail_packs * pack_sz, max_st)

	_set_market_mode(_market_mode)
	if _tx_terminal != null:
		_tx_terminal.sync_market_quotes(_market_quotes, Callable(self, &"_get_owned_trade_qty"))


static func _make_two_row_grid(item_count: int) -> GridContainer:
	var g: GridContainer = GridContainer.new()
	g.columns = maxi(int(ceilf(float(maxi(item_count, 1)) / 2.0)), 1)
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 8)
	return g


func _rebuild_market_cards() -> void:
	if _market_strip == null:
		return
	for child: Node in _market_strip.get_children():
		child.queue_free()
	_market_cards.clear()
	_gun_shop_slots.clear()
	_ammo_buttons.clear()

	var selected_id: StringName = _tx_terminal.get_selected_item_id() if _tx_terminal != null else &""

	if _market_mode == &"resources":
		var grid_r: GridContainer = _make_two_row_grid(MARKET_RESOURCES.size())
		_market_strip.add_child(grid_r)
		for idx: int in range(MARKET_RESOURCES.size()):
			var rid: StringName = MARKET_RESOURCES[idx]["id"] as StringName
			if not _market_quotes.has(rid):
				continue
			var q: Dictionary = _market_quotes[rid] as Dictionary
			var card: MarketItemCard = MarketItemCard.new(q, _panel_shader, float(idx) * 9.3 + 2.1)
			card.set_selected(rid == selected_id)
			card.pressed.connect(func() -> void: _queue_market_item_to_transaction(rid, true))
			grid_r.add_child(card)
			_market_cards[rid] = card
	elif _market_mode == &"components":
		var sec_h: float = MARKET_TWO_ROW_H
		for sec_cfg: Dictionary in COMPONENT_SECTIONS:
			var sec_id: StringName = sec_cfg["id"] as StringName
			var sec_lbl: String = str(sec_cfg["label"])
			var sec_items: Array[Dictionary] = []
			for c_item: Dictionary in MARKET_COMPONENTS:
				if (c_item.get("category", &"refined") as StringName) == sec_id:
					sec_items.append(c_item)
			if sec_items.is_empty():
				continue
			_market_strip.add_child(ShopTierBadge.new(sec_lbl, false, _panel_shader, sec_h))
			var grid_c: GridContainer = _make_two_row_grid(sec_items.size())
			_market_strip.add_child(grid_c)
			for idx: int in range(sec_items.size()):
				var cid: StringName = sec_items[idx]["id"] as StringName
				if not _market_quotes.has(cid):
					continue
				var q: Dictionary = _market_quotes[cid] as Dictionary
				var card: MarketItemCard = MarketItemCard.new(q, _panel_shader, float(idx) * 9.3 + 2.1)
				card.set_selected(cid == selected_id)
				card.pressed.connect(func() -> void: _queue_market_item_to_transaction(cid, true))
				grid_c.add_child(card)
				_market_cards[cid] = card
	elif _market_mode == &"guns":
		var equipped_id: StringName = _weapon_bay.get_weapon_id() if _weapon_bay != null else &"plasma_cannon"
		var tier2_unlocked: bool = civilization_tier >= 2
		var gun_sec_h: float = MARKET_TWO_ROW_H

		var t1_guns: Array[Dictionary] = []
		var t2_guns: Array[Dictionary] = []
		for entry: Dictionary in GUN_SHOP_CATALOG:
			if int(entry["tier"]) == 1:
				t1_guns.append(entry)
			else:
				t2_guns.append(entry)

		_market_strip.add_child(ShopTierBadge.new("TIER I", false, _panel_shader, gun_sec_h))
		var grid_g1: GridContainer = _make_two_row_grid(t1_guns.size())
		_market_strip.add_child(grid_g1)
		for entry: Dictionary in t1_guns:
			_append_gun_shop_card(grid_g1, entry, false, equipped_id)

		_market_strip.add_child(ShopTierBadge.new("TIER II", not tier2_unlocked, _panel_shader, gun_sec_h))
		var grid_g2: GridContainer = _make_two_row_grid(t2_guns.size())
		_market_strip.add_child(grid_g2)
		for entry: Dictionary in t2_guns:
			_append_gun_shop_card(grid_g2, entry, not tier2_unlocked, equipped_id)
	elif _market_mode == &"ammo":
		var tier2_unlocked: bool = civilization_tier >= 2
		var ammo_sec_h: float = MARKET_TWO_ROW_H

		var t1_ammo: Array[Dictionary] = []
		var t2_ammo: Array[Dictionary] = []
		for a: Dictionary in AMMO_SHOP_ITEMS:
			if int(a.get("tier", 1)) == 1:
				t1_ammo.append(a)
			else:
				t2_ammo.append(a)

		_market_strip.add_child(ShopTierBadge.new("TIER I", false, _panel_shader, ammo_sec_h))
		var grid_a1: GridContainer = _make_two_row_grid(t1_ammo.size())
		_market_strip.add_child(grid_a1)
		for a: Dictionary in t1_ammo:
			_append_ammo_shop_card(grid_a1, a, false)

		_market_strip.add_child(ShopTierBadge.new("TIER II", not tier2_unlocked, _panel_shader, ammo_sec_h))
		var grid_a2: GridContainer = _make_two_row_grid(t2_ammo.size())
		_market_strip.add_child(grid_a2)
		for a: Dictionary in t2_ammo:
			_append_ammo_shop_card(grid_a2, a, not tier2_unlocked)
		_refresh_ammo_shop_labels()


func _append_gun_shop_card(strip: Container, entry: Dictionary, is_locked: bool, equipped_id: StringName) -> void:
	var wid: StringName = entry["id"] as StringName
	var meta: Dictionary = WEAPON_CARD_META.get(wid, WEAPON_CARD_META[&"plasma_cannon"])
	var display_name: String = str(entry.get("display", meta.get("short", "GUN")))
	var wcost: int = int(entry.get("cost", meta.get("cost", 400)))
	var tier: int = int(entry.get("tier", 1))

	var fire_type: String = str(entry.get("fire_type", "PULSE"))
	var dmg_str: String = str(entry.get("dmg", "24"))
	var mag_str: String = str(entry.get("mag", "40/240"))
	var slot: WeaponShopSlot = WeaponShopSlot.new(wid, display_name, wcost, tier, is_locked, fire_type, dmg_str, mag_str, meta, _panel_shader)
	slot.set_owned(_owned_weapons.has(wid))
	slot.set_equipped((not is_locked) and (wid == equipped_id))
	slot.pressed.connect(func() -> void:
		if is_locked:
			log_message("LOCKED: %s (CIV TIER II REQ)" % display_name, COL_TEXT_DIM)
			return
		if _owned_weapons.has(wid):
			var mount: Node = _get_weapon_mount()
			if mount != null and mount.has_method(&"equip_weapon_by_id"):
				mount.equip_weapon_by_id(wid)
			if _weapon_bay != null:
				_weapon_bay.set_weapon(wid, projectile_counts)
			_refresh_gun_shop_equipped(wid)
			log_message("EQUIPPED: %s" % display_name, COL_HIGHLIGHT)
			return
		_queue_weapon_to_transaction(wid, display_name, wcost, meta)
	)
	strip.add_child(slot)
	_gun_shop_slots[wid] = slot


func _refresh_gun_shop_equipped(active_wid: StringName) -> void:
	for wid: StringName in _gun_shop_slots.keys():
		var slot: WeaponShopSlot = _gun_shop_slots[wid] as WeaponShopSlot
		if slot != null:
			slot.set_owned(_owned_weapons.has(wid))
			slot.set_equipped(wid == active_wid)


func _append_ammo_shop_card(strip: Container, a: Dictionary, is_locked: bool) -> void:
	var aid: StringName = a["id"] as StringName
	var aname: String = str(a["label"])
	var pack_sz: int = int(a["pack"])
	var max_stock: int = int(a["max"])
	var cost: int = int(a["cost"])
	var acc_col: Color = a["accent"] as Color

	var base_res_arr: Array = a.get("base_res", [&"ferrum", &"hydro"])
	var crafted_str: String = str(a.get("crafted_at", "FORGE"))
	var slot: AmmoShopSlot = AmmoShopSlot.new(aid, aname, pack_sz, max_stock, cost, acc_col, base_res_arr, crafted_str, is_locked, _panel_shader)
	slot.pressed.connect(func() -> void:
		if is_locked:
			log_message("LOCKED: %s AMMO (CIV TIER II REQ)" % aname, COL_TEXT_DIM)
			return
		_queue_ammo_to_transaction(a)
	)
	strip.add_child(slot)
	_ammo_buttons[aid] = slot


func _refresh_ammo_shop_labels() -> void:
	for aid: StringName in _ammo_buttons.keys():
		var slot: AmmoShopSlot = _ammo_buttons[aid] as AmmoShopSlot
		if slot == null:
			continue
		var vendor_cnt: int = int(_shop_ammo_stock.get(aid, 0))
		slot.set_stock(vendor_cnt)


func _queue_market_item_to_transaction(item_id: StringName, is_buy: bool) -> void:
	if not _market_quotes.has(item_id) or _tx_terminal == null:
		return
	var q: Dictionary = _market_quotes[item_id] as Dictionary
	for k: Variant in _market_cards.keys():
		var mc: MarketItemCard = _market_cards[k] as MarketItemCard
		if mc != null:
			mc.set_selected((k as StringName) == item_id)
	var mode: StringName = &"buy" if is_buy else &"sell"
	var owned_amt: int = _get_owned_trade_qty(item_id, q["kind"] as StringName)
	var ok: bool = _tx_terminal.add_or_increment_item(q, mode, owned_amt)
	if not ok:
		log_message("ALL 3 TRANSACTION SLOTS FULL // CLEAR A SLOT", COL_TEXT_DIM)


func _queue_weapon_to_transaction(wid: StringName, disp_name: String, wcost: int, meta: Dictionary) -> void:
	if _tx_terminal == null:
		return
	var entry: Dictionary = {
		"id": wid,
		"kind": &"weapon",
		"sym": str(meta.get("short", "GUN")),
		"name": disp_name,
		"buy_price": wcost,
		"sell_price": int(roundf(float(wcost) * 0.65)),
		"tex": str(meta.get("tex", "")),
		"accent": meta.get("accent", COL_HIGHLIGHT) as Color,
		"max_qty": 1,
	}
	var ok: bool = _tx_terminal.add_or_increment_item(entry, &"buy", 0)
	if ok:
		log_message("STAGED %s IN TRANSACTION (%dC)" % [disp_name, wcost], COL_HIGHLIGHT)
	else:
		log_message("ALL 3 TRANSACTION SLOTS FULL // CLEAR A SLOT", COL_TEXT_DIM)


func _queue_ammo_to_transaction(ammo_cfg: Dictionary) -> void:
	if _tx_terminal == null:
		return
	var aid: StringName = ammo_cfg["id"] as StringName
	var aname: String = str(ammo_cfg["label"])
	var pack_sz: int = int(ammo_cfg["pack"])
	var max_stock: int = int(ammo_cfg["max"])
	var cost: int = int(ammo_cfg["cost"])
	var vendor_stock: int = int(_shop_ammo_stock.get(aid, max_stock))
	if vendor_stock <= 0:
		log_message("%s OUT OF STOCK AT THIS EXCHANGE" % aname, COL_TEXT_DIM)
		return
	var owned_amt: int = int(projectile_counts.get(aid, 0))
	var max_packs: int = maxi(int(ceilf(float(vendor_stock) / float(maxi(pack_sz, 1)))), 1)
	var tex_path: String = str(AMMO_ICON_PATHS.get(aid, ""))
	if tex_path == "" or not ResourceLoader.exists(tex_path):
		tex_path = str(AMMO_ICON_FALLBACK_PATHS.get(aid, ""))
	var entry: Dictionary = {
		"id": aid,
		"kind": &"ammo",
		"sym": aname,
		"name": "%s +%d" % [aname, pack_sz],
		"buy_price": cost,
		"sell_price": 0,
		"pack_size": pack_sz,
		"max_stock": max_stock,
		"tex": tex_path,
		"accent": ammo_cfg["accent"] as Color,
		"max_qty": max_packs,
	}
	var ok: bool = _tx_terminal.add_or_increment_item(entry, &"buy", owned_amt)
	if ok:
		log_message("STAGED %s PACK IN TRANSACTION (%dC)" % [aname, cost], COL_HIGHLIGHT)
	else:
		log_message("ALL 3 TRANSACTION SLOTS FULL // CLEAR A SLOT", COL_TEXT_DIM)


func _build_transaction_window() -> Control:
	var body_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 10)
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var split: HBoxContainer = HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	body_panel.add_child(split)

	# Left Side: 3-Slot Interactive Buy/Sell Transaction Terminal
	_tx_terminal = ShopTransactionTerminal.new(_panel_shader)
	_tx_terminal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tx_terminal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tx_terminal.batch_confirmed.connect(_on_transaction_batch_confirmed)
	split.add_child(_tx_terminal)

	# Right Side: Live Ship Cargo Slots (6 slots in 3x2 grid, mirrored 1:1 with Ship & Cargo!)
	var cargo_wrap: CenterContainer = CenterContainer.new()
	cargo_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_child(cargo_wrap)

	_shop_cargo_bay = HudSlotBay.new(&"shop_cargo", "SHIP CARGO", 6, 3, _panel_shader, 70.0, 1.24)
	_shop_cargo_bay.slot_clicked.connect(_on_shop_cargo_slot_clicked)
	cargo_wrap.add_child(_shop_cargo_bay)
	_mirror_cargo_to_shop()

	var sec: CollapsiblePdaSection = CollapsiblePdaSection.new("TRANSACTION", body_panel, _panel_shader, true)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sec


func _on_shop_cargo_slot_clicked(_bay_id: StringName, slot_idx: int) -> void:
	if _shop_cargo_bay == null:
		return
	var item: Dictionary = _shop_cargo_bay.get_slot_item(slot_idx)
	if item.is_empty():
		log_message("EMPTY CARGO SLOT // SELECT MARKET ITEM TO BUY", COL_TEXT_DIM)
		return
	var kind_str: String = str(item.get("kind", "resource"))
	if kind_str == "resource":
		var rid: StringName = item.get("res_id", &"") as StringName
		if _market_quotes.has(rid):
			if _market_mode != &"resources":
				_set_market_mode(&"resources")
			_queue_market_item_to_transaction(rid, false)
			log_message("STAGED %s FOR SALE" % str(rid).to_upper(), COL_HIGHLIGHT)
	elif kind_str == "component":
		var cid: StringName = item.get("item_id", &"") as StringName
		if _market_quotes.has(cid):
			if _market_mode != &"components":
				_set_market_mode(&"components")
			_queue_market_item_to_transaction(cid, false)
			log_message("STAGED %s FOR SALE" % str(cid).to_upper(), COL_HIGHLIGHT)
	else:
		log_message("WEAPON MODULE IN CARGO // EQUIP FROM SHIP TAB", COL_TEXT_DIM)


func _on_transaction_batch_confirmed(mode: StringName, entries: Array[Dictionary]) -> void:
	if entries.is_empty():
		log_message("TRANSACTION SLOTS EMPTY", COL_TEXT_DIM)
		return
	var cap: int = maxi(max_stack_size, 1)

	if mode == &"buy":
		var grand_total: int = 0
		for e: Dictionary in entries:
			grand_total += int(e.get("buy_price", 0)) * int(e.get("qty", 0))
		if credits < grand_total:
			log_message("LOW CREDITS: NEED %dC (HAVE %dC)" % [grand_total, credits], COL_TEXT_DIM)
			return
		credits -= grand_total

		var mount: Node = _get_weapon_mount()
		for e: Dictionary in entries:
			var iid: StringName = e["id"] as StringName
			var ikind: StringName = e["kind"] as StringName
			var qty: int = int(e["qty"])
			var iname: String = str(e.get("name", str(iid).to_upper()))
			if qty <= 0:
				continue

			if ikind == &"resource":
				if Inventory != null and not _using_sample_cargo:
					Inventory.add_resource(iid, qty)
				elif _cargo_hold_bay != null:
					var cur_tot: int = _get_owned_trade_qty(iid, &"resource")
					var upd_totals: Dictionary = _collect_bay_resource_totals()
					upd_totals[iid] = cur_tot + qty
					_cargo_hold_bay.sync_resource_totals(upd_totals, cap, [], _held_item)
			elif ikind == &"component":
				_component_inventory[iid] = int(_component_inventory.get(iid, 0)) + qty
			elif ikind == &"weapon":
				_owned_weapons[iid] = true
				if mount != null and mount.has_method(&"equip_weapon_by_id"):
					mount.equip_weapon_by_id(iid)
				if _weapon_bay != null:
					_weapon_bay.set_weapon(iid, projectile_counts)
				_refresh_gun_shop_equipped(iid)
			elif ikind == &"ammo":
				var pack_sz: int = int(e.get("pack_size", 10))
				var total_rounds: int = pack_sz * qty
				_shop_ammo_stock[iid] = maxi(int(_shop_ammo_stock.get(iid, 0)) - total_rounds, 0)
				if mount != null and mount.has_method(&"add_ammo"):
					mount.add_ammo(iid, total_rounds)
					if "ammo_counts" in mount:
						projectile_counts[iid] = int((mount.ammo_counts as Dictionary).get(iid, int(projectile_counts.get(iid, 0)) + total_rounds))
				else:
					projectile_counts[iid] = int(projectile_counts.get(iid, 0)) + total_rounds
				_refresh_ammo_shop_labels()
				if _weapon_bay != null:
					_weapon_bay.sync_ammo(projectile_counts)
			log_message("BOUGHT %s x%d" % [iname, qty], COL_HIGHLIGHT)

		_refresh_status_bar()
		_mirror_cargo_to_shop()
		if _tx_terminal != null:
			_tx_terminal.clear_all_slots()
		log_message("TRANSACTION COMPLETE (-%dC)" % grand_total, COL_HIGHLIGHT)
	else:
		var total_gain: int = 0
		for e: Dictionary in entries:
			var iid: StringName = e["id"] as StringName
			var ikind: StringName = e["kind"] as StringName
			var req_qty: int = int(e["qty"])
			var owned: int = _get_owned_trade_qty(iid, ikind)
			var sell_qty: int = mini(req_qty, owned)
			if sell_qty <= 0:
				continue
			var gain: int = int(e.get("sell_price", 0)) * sell_qty
			total_gain += gain
			if ikind == &"resource":
				if Inventory != null and not _using_sample_cargo:
					Inventory.remove_resource(iid, sell_qty)
				elif _cargo_hold_bay != null:
					var upd_totals: Dictionary = _collect_bay_resource_totals()
					upd_totals[iid] = maxi(owned - sell_qty, 0)
					_cargo_hold_bay.sync_resource_totals(upd_totals, cap, [], _held_item)
			elif ikind == &"component":
				_component_inventory[iid] = maxi(owned - sell_qty, 0)
			log_message("SOLD %s x%d (+%dC)" % [str(e.get("name", iid)), sell_qty, gain], COL_HIGHLIGHT)

		if total_gain > 0:
			credits += total_gain
			_refresh_status_bar()
			_mirror_cargo_to_shop()
			if _tx_terminal != null:
				_tx_terminal.clear_all_slots()
			log_message("SALE COMPLETE (+%dC)" % total_gain, COL_HIGHLIGHT)
		else:
			log_message("NO VALID ITEMS IN HOLD TO SELL", COL_TEXT_DIM)


func _collect_bay_resource_totals() -> Dictionary:
	var totals: Dictionary = {}
	if _cargo_hold_bay == null:
		return totals
	for i: int in range(_cargo_hold_bay.get_slot_count()):
		var d: Dictionary = _cargo_hold_bay.get_slot_item(i)
		if not d.is_empty() and str(d.get("kind", "resource")) == "resource":
			var rid: StringName = d.get("res_id", &"") as StringName
			totals[rid] = int(totals.get(rid, 0)) + int(d.get("qty", 0))
	return totals


func _build_orbitals_shop() -> Control:
	var body_panel: CurvedPanel = CurvedPanel.new(_panel_shader, 10.0, UI_BORDER_W, COL_STEEL, COL_PANEL_DEEP, true, 10)
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var hscroll: HorizontalWheelScroll = HorizontalWheelScroll.new()
	hscroll.custom_minimum_size = Vector2(0.0, 130.0)
	hscroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_apply_sleek_scroll_theme(hscroll)
	body_panel.add_child(hscroll)

	var strip: HBoxContainer = HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	hscroll.add_child(strip)

	var tier2_unlocked: bool = civilization_tier >= 2
	strip.add_child(ShopTierBadge.new("TIER I", false, _panel_shader))

	for c: Dictionary in ORBITAL_SHOP_ITEMS:
		var cname: String = str(c["name"])
		var ccost: int = int(c["cost"])
		var slot: OrbitalShopSlot = OrbitalShopSlot.new(c, _panel_shader)
		slot.pressed.connect(func() -> void:
			if credits < ccost:
				log_message("LOW CREDITS: %s" % cname, COL_TEXT_DIM)
				return
			credits -= ccost
			_refresh_status_bar()
			log_message("STATION DEPLOY QUEUED: %s (-%dC)" % [cname, ccost], COL_HIGHLIGHT)
		)
		strip.add_child(slot)

	strip.add_child(ShopTierBadge.new("TIER II", not tier2_unlocked, _panel_shader))

	var sec: CollapsiblePdaSection = CollapsiblePdaSection.new("STATIONS", body_panel, _panel_shader, true)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sec


func _build_shipyard_window() -> Control:
	# Stretches edge-to-edge across the full SHIPYARD window width while maintaining a 4:3 horizontal aspect ratio
	_shipyard_panel = ShipyardPreviewPanel.new(_panel_shader, civilization_tier < 2)
	_shipyard_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var key: StringName = StringName(active_ship_id)
	if not SHIP_SCHEMATICS.has(key):
		key = &"v13"
	_shipyard_panel.set_ship_schematic(SHIP_SCHEMATICS[key])

	var sec: CollapsiblePdaSection = CollapsiblePdaSection.new("SHIPYARD", _shipyard_panel, _panel_shader, true)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sec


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


static func draw_pixel_lock(canvas: CanvasItem, center: Vector2, col: Color, u: float = 2.0) -> void:
	# Crisp 7x8 pixel-art padlock icon centered at `center` (shackle + body + keyhole)
	var ox: float = floorf(center.x - 3.5 * u)
	var oy: float = floorf(center.y - 4.0 * u)
	# Shackle arch
	canvas.draw_rect(Rect2(ox + 2.0 * u, oy, 3.0 * u, u), col, true)
	canvas.draw_rect(Rect2(ox + u, oy + u, u, 2.0 * u), col, true)
	canvas.draw_rect(Rect2(ox + 5.0 * u, oy + u, u, 2.0 * u), col, true)
	# Solid lock body
	canvas.draw_rect(Rect2(ox, oy + 3.0 * u, 7.0 * u, 5.0 * u), col, true)
	# Recessed dark keyhole
	canvas.draw_rect(Rect2(ox + 3.0 * u, oy + 4.5 * u, u, 2.0 * u), COL_PANEL_DEEP, true)


static func draw_dotted_leader(canvas: CanvasItem, x0: float, x1: float, y: float, col: Color, step: float = 4.0) -> void:
	var x: float = floorf(x0)
	var limit: float = floorf(x1)
	var py: float = floorf(y)
	while x < limit:
		canvas.draw_rect(Rect2(x, py, 1.0, 1.0), col, true)
		x += step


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
		border_col: Color = COL_STEEL,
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
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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

	func _init(txt: String, shader: Shader, border_idle: Color = COL_STEEL, border_active: Color = COL_HIGHLIGHT, px_scale: int = 2) -> void:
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
			_mat.set_shader_parameter(&"fill_color", Color("#0a1324f0"))
			_mat.set_shader_parameter(&"border_color", _border_idle)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			var fcol: Color = Color("#132640f5") if (_active or _hovered) else Color("#0a1324f0")
			_mat.set_shader_parameter(&"border_color", bcol)
			_mat.set_shader_parameter(&"fill_color", fcol)
		queue_redraw()

	func _draw() -> void:
		var tw: float = GamePDA.measure_px_text(_text, _scale)
		var th: float = float(5 * _scale)
		var px: float = floorf((size.x - tw) * 0.5)
		var py: float = floorf((size.y - th) * 0.5)
		var tcol: Color = COL_HIGHLIGHT if (_active or _hovered) else COL_TEXT_NORMAL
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
			_mat.set_shader_parameter(&"fill_color", Color("#0a1324f0"))
			_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if hi else COL_STEEL)
			_mat.set_shader_parameter(&"fill_color", Color("#132640f5") if hi else Color("#0a1324f0"))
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
		var tcol: Color = COL_HIGHLIGHT if hi else COL_TEXT_NORMAL
		var py: float = floorf((size.y - 10.0) * 0.5)
		GamePDA.draw_px_text(self, Vector2(10.0, py), _text, tcol, 2)

		# Subtle 3x2 drag grip dots on the right end of the header bar
		var dot_col: Color = COL_HIGHLIGHT if hi else COL_TEXT_MUTED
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
		# Keep screen border thickness crisp at unified 2.0 px at any scale
		var local_bw: float = maxf(GamePDA.UI_BORDER_W / maxf(sc, 0.5), 1.0)
		if _header != null:
			_header.set_local_border_width(local_bw)
		if _content != null and _content.has_method(&"set_local_border_width"):
			_content.call(&"set_local_border_width", local_bw)
		if _content != null and _content.has_method(&"set_parent_visual_scale"):
			_content.call(&"set_parent_visual_scale", sc)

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
		glow_line.default_color = Color(COL_STEEL_MUTED.r, COL_STEEL_MUTED.g, COL_STEEL_MUTED.b, 0.14)
		_tether_layer.add_child(glow_line)

		var core_line: Line2D = Line2D.new()
		core_line.width = 2.0
		core_line.antialiased = true
		core_line.joint_mode = Line2D.LINE_JOINT_ROUND
		core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
		core_line.default_color = COL_STEEL_MUTED
		_tether_layer.add_child(core_line)

		_tethers[bay_id] = {
			"line": core_line,
			"glow": glow_line,
			"color": COL_STEEL_MUTED,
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
		# 0.60x scale of the centered 2.5D holo ship (~246x246 at 1920x1080)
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
		var gap_from_hull: float = clampf(sw * 0.24, 26.0, 60.0)

		# 1.44x visual scale (+20% over v21's 1.2x); gracefully clamps only on smaller windows
		var fit_w: float = (size.x - sw - 84.0) / 520.0
		var fit_h: float = (size.y - 48.0) / 404.0
		var next_scale: float = clampf(minf(GamePDA.FLOATING_BOX_SCALE, minf(fit_w, fit_h)), 0.65, GamePDA.FLOATING_BOX_SCALE)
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

			var base_col: Color = COL_HIGHLIGHT if bay.is_hovered else COL_STEEL_MUTED
			var peak_col: Color = Color("#f2f8ffff") if bay.is_hovered else Color("#d4eaffff")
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
		# 1. Centered 2D Holographic Blueprint Grid inside the Ship & Cargo Window
		var w: float = size.x
		var h: float = size.y
		if w >= 64.0 and h >= 64.0:
			var step: float = 28.0
			var cx: float = floorf(w * 0.5)
			var cy: float = floorf(h * 0.5)
			var cols_half: int = int(ceilf(w / step))
			var rows_half: int = int(ceilf(h / step))
			var maj_c: Color = GamePDA.COL_CARGO_GRID_MAJOR
			var min_c: Color = GamePDA.COL_CARGO_GRID_MINOR

			for gx: int in range(-cols_half, cols_half + 1):
				var px: float = cx + float(gx) * step
				if px <= 4.0 or px >= w - 4.0:
					continue
				var edge_x: float = StarryNebulaBackdrop._smoothstep(4.0, 48.0, minf(px, w - px))
				var maj: bool = (gx % 4 == 0)
				var col: Color = Color(maj_c.r, maj_c.g, maj_c.b, 0.28 * edge_x) if maj else Color(min_c.r, min_c.g, min_c.b, 0.24 * edge_x)
				draw_line(Vector2(px, 6.0), Vector2(px, h - 6.0), col, 1.0, false)

			for gy: int in range(-rows_half, rows_half + 1):
				var py: float = cy + float(gy) * step
				if py <= 4.0 or py >= h - 4.0:
					continue
				var edge_y: float = StarryNebulaBackdrop._smoothstep(4.0, 44.0, minf(py, h - py))
				var maj: bool = (gy % 4 == 0)
				var col: Color = Color(maj_c.r, maj_c.g, maj_c.b, 0.28 * edge_y) if maj else Color(min_c.r, min_c.g, min_c.b, 0.24 * edge_y)
				draw_line(Vector2(6.0, py), Vector2(w - 6.0, py), col, 1.0, false)

			# Subtle center crosshair axes framing the 2.5D holo ship
			var axis_c: Color = Color(GamePDA.COL_HOLO_SEAM.r, GamePDA.COL_HOLO_SEAM.g, GamePDA.COL_HOLO_SEAM.b, 0.18)
			draw_line(Vector2(18.0, cy), Vector2(w - 18.0, cy), axis_c, 1.0, false)
			draw_line(Vector2(cx, 14.0), Vector2(cx, h - 14.0), axis_c, 1.0, false)

		var ship_rect: Rect2 = _get_ship_rect()
		if _tex != null:
			draw_texture_rect(_tex, ship_rect, false, Color(0.72, 0.86, 0.98, 0.72))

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
	signal slot_split_clicked(bay_id: StringName, slot_idx: int)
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

	func get_slot_count() -> int:
		return _slot_data.size()

	func _init(
		p_id: StringName,
		p_title: String,
		p_count: int,
		p_cols: int,
		panel_shader: Shader,
		p_slot_px: float = GamePDA.BAY_SLOT_SIZE_PX,
		p_parent_scale: float = GamePDA.FLOATING_BOX_SCALE
	) -> void:
		bay_id = p_id
		_title = p_title
		_slot_count = p_count
		_columns = maxi(p_cols, 1)
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		var rows: int = int(ceilf(float(_slot_count) / float(_columns)))
		var slot_sz: float = p_slot_px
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
			_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		for i: int in range(_slot_count):
			var c: int = i % _columns
			var r: int = i / _columns
			var slot: CargoModuleSlot = CargoModuleSlot.new(i, panel_shader, slot_sz, p_parent_scale)
			slot.position = Vector2(
				PAD_X + float(c) * (slot_sz + SLOT_GAP),
				HEADER_H + float(r) * (slot_sz + SLOT_GAP)
			)
			slot.slot_clicked.connect(func(idx: int) -> void: slot_clicked.emit(bay_id, idx))
			slot.slot_split_clicked.connect(func(idx: int) -> void: slot_split_clicked.emit(bay_id, idx))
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

	func set_parent_visual_scale(sc: float) -> void:
		for sn: CargoModuleSlot in _slot_nodes:
			sn.set_parent_visual_scale(sc)

	func _refresh_bay_hover(entering: bool) -> void:
		var next_hover: bool = entering or get_global_rect().has_point(get_global_mouse_position())
		if _hovered == next_hover:
			return
		_hovered = next_hover
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL)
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

	func sync_resource_totals(res_totals: Dictionary, max_stack: int, non_res_items: Array[Dictionary], held_item: Dictionary = {}) -> void:
		var cap: int = maxi(max_stack, 1)

		# 1. Place any newly seeded non-resource items (weapons/modules) if not already present
		var existing_non_res: Dictionary = {}
		for i: int in range(_slot_data.size()):
			if not _slot_data[i].is_empty() and str(_slot_data[i].get("kind", "resource")) != "resource":
				existing_non_res[_entry_key(_slot_data[i])] = i
		for nr: Dictionary in non_res_items:
			var k: String = _entry_key(nr)
			if not existing_non_res.has(k):
				place_in_first_empty(nr)
				existing_non_res[k] = 0

		# 2. Account for any resource currently held on cursor so syncing never duplicates it
		var held_res_id: StringName = &""
		var held_qty: int = 0
		if not held_item.is_empty() and str(held_item.get("kind", "resource")) == "resource":
			held_res_id = held_item.get("res_id", &"") as StringName
			held_qty = int(held_item.get("qty", 0))

		# 3. Collect all resource IDs present in either res_totals or existing bay slots
		var all_res_ids: Dictionary = {}
		for rk: Variant in res_totals.keys():
			all_res_ids[rk as StringName] = true
		for i: int in range(_slot_data.size()):
			if not _slot_data[i].is_empty() and str(_slot_data[i].get("kind", "resource")) == "resource":
				all_res_ids[_slot_data[i].get("res_id", &"") as StringName] = true

		# 4. Reconcile each resource total into stacks of at most max_stack (20), preserving player slot positions
		for rid_v: Variant in all_res_ids.keys():
			var rid: StringName = rid_v as StringName
			var target_total: int = int(res_totals.get(rid, 0))
			if rid == held_res_id:
				target_total = maxi(target_total - held_qty, 0)

			var slot_indices: Array[int] = []
			var cur_total: int = 0
			for i: int in range(_slot_data.size()):
				if not _slot_data[i].is_empty() and str(_slot_data[i].get("kind", "resource")) == "resource":
					if (_slot_data[i].get("res_id", &"") as StringName) == rid:
						# Clamp any over-cap slot down to max_stack immediately
						var q: int = mini(int(_slot_data[i].get("qty", 0)), cap)
						if q != int(_slot_data[i].get("qty", 0)):
							var clamped: Dictionary = _slot_data[i].duplicate()
							clamped["qty"] = q
							set_slot_item(i, clamped)
						slot_indices.append(i)
						cur_total += q

			if cur_total > target_total:
				var excess: int = cur_total - target_total
				for j: int in range(slot_indices.size() - 1, -1, -1):
					if excess <= 0:
						break
					var sidx: int = slot_indices[j]
					var sq: int = int(_slot_data[sidx].get("qty", 0))
					var cut: int = mini(sq, excess)
					var next_q: int = sq - cut
					excess -= cut
					if next_q <= 0:
						set_slot_item(sidx, {})
					else:
						var upd: Dictionary = _slot_data[sidx].duplicate()
						upd["qty"] = next_q
						set_slot_item(sidx, upd)
			elif cur_total < target_total:
				var need: int = target_total - cur_total
				# First top up existing partial stacks up to cap (20)
				for sidx: int in slot_indices:
					if need <= 0:
						break
					var sq: int = int(_slot_data[sidx].get("qty", 0))
					if sq < cap:
						var add_amt: int = mini(need, cap - sq)
						var upd: Dictionary = _slot_data[sidx].duplicate()
						upd["qty"] = sq + add_amt
						set_slot_item(sidx, upd)
						need -= add_amt
				# Spill remaining chunks of up to cap (20) into open empty slots
				while need > 0:
					var chunk: int = mini(need, cap)
					var ok: bool = place_in_first_empty({"kind": &"resource", "res_id": rid, "qty": chunk})
					if not ok:
						break
					need -= chunk

		queue_redraw()

	func _draw() -> void:
		var used: int = 0
		for d: Dictionary in _slot_data:
			if not d.is_empty():
				used += 1
		var title_col: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL
		var cnt_col: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_DIM

		GamePDA.draw_px_text(self, Vector2(PAD_X, 7.0), _title, title_col, 1)
		var cnt_str: String = "%d/%d" % [used, _slot_count]
		var cw: float = GamePDA.measure_px_text(cnt_str, 1)
		GamePDA.draw_px_text(self, Vector2(size.x - PAD_X - cw, 7.0), cnt_str, cnt_col, 1)
		draw_line(Vector2(PAD_X, 17.0), Vector2(size.x - PAD_X, 17.0), COL_STEEL_DIM, 1.0)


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
			_inlet_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_inlet_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_meter_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_meter_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_inlet_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED)
		if _meter_mat != null:
			_meter_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				inlet_clicked.emit()
				accept_event()

	func _draw() -> void:
		var ic_col: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL
		if _icon_tex != null:
			draw_texture_rect(_icon_tex, Rect2(14.0, 14.0, 28.0, 28.0), false, ic_col)
		else:
			GamePDA.draw_px_text(self, Vector2(18.0, 23.0), "IN", ic_col, 2)

		var mx: float = INLET_SZ + BOX_GAP + 10.0
		var mr: float = INLET_SZ + BOX_GAP + METER_W - 10.0
		GamePDA.draw_px_text(self, Vector2(mx, 8.0), _title, COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL, 1)
		var vw: float = GamePDA.measure_px_text(_val_text, 1)
		GamePDA.draw_px_text(self, Vector2(mr - vw, 8.0), _val_text, COL_HIGHLIGHT if _hovered else COL_TEXT_DIM, 1)
		draw_line(Vector2(mx, 17.0), Vector2(mr, 17.0), COL_STEEL_DIM, 1.0)

		var bar_w: float = mr - mx
		var gap: float = 4.0
		var pip_w: float = floorf((bar_w - gap * float(_total_pips - 1)) / float(_total_pips))
		for i: int in range(_total_pips):
			var px: float = mx + float(i) * (pip_w + gap)
			var filled: bool = i < _filled_pips
			var pcol: Color = (COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED) if filled else COL_STEEL_DIM
			draw_rect(Rect2(px, 23.0, pip_w, 12.0), pcol, filled)
			if not filled:
				draw_rect(Rect2(px, 23.0, pip_w, 12.0), COL_STEEL_DIM, false, 1.0)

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
			_slot_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_slot_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_info_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_info_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_slot_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED)
		if _info_mat != null:
			_info_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				ability_clicked.emit()
				accept_event()

	func _draw() -> void:
		var em_col: Color = COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED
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
		GamePDA.draw_px_text(self, Vector2(ix, 8.0), _ability_name, COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL, 1)
		var st_str: String = "READY"
		var sw: float = GamePDA.measure_px_text(st_str, 1)
		GamePDA.draw_px_text(self, Vector2(ir - sw, 8.0), st_str, COL_HIGHLIGHT if _hovered else COL_TEXT_DIM, 1)
		draw_line(Vector2(ix, 17.0), Vector2(ir, 17.0), COL_STEEL_DIM, 1.0)
		GamePDA.draw_px_text(self, Vector2(ix, 25.0), "SLOT: ACTIVE UTILITY", COL_TEXT_DIM, 1)
		GamePDA.draw_px_text(self, Vector2(ix, 38.0), "DROP MODULE TO SWAP", COL_TEXT_MUTED, 1)


# ==============================================================================
# MINIMAL 2 PX CURVED-OUTLINE RESOURCE CARD (NO ATOMIC NUMBER — SYMBOL + QTY ONLY)
# ==============================================================================
class ResourceCard extends Control:
	const CARD_BG_IDLE: Color = Color("#060b16c8")
	const CARD_BG_HOVER: Color = Color("#0f1f36d8")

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
			_bg_mat.set_shader_parameter(&"corner_radius", 6.5)
			_bg_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_bg_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_IDLE)
			_bg_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_bg_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _bg_mat
		else:
			_bg.color = CARD_BG_IDLE
		add_child(_bg)

		_chunk_poly = Polygon2D.new()
		_chunk_poly.antialiased = false
		_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_chunk_poly.color = Color.WHITE
		_chunk_poly.position = size * 0.5
		_chunk_poly.scale = Vector2(0.5, 0.5)
		# Drawn after _bg and before ResourceCard._draw() so symbol & stack count stay crisp on top
		_chunk_poly.show_behind_parent = true
		if _shared_chunk_shader != null:
			_chunk_mat = ShaderMaterial.new()
			_chunk_mat.shader = _shared_chunk_shader
			_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
			_chunk_mat.set_shader_parameter(&"spin_speed", 0.40)
			_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
			_chunk_mat.set_shader_parameter(&"is_targeted", false)
			_chunk_poly.material = _chunk_mat
		add_child(_chunk_poly)
		set_parent_visual_scale(GamePDA.FLOATING_BOX_SCALE)

	func set_parent_visual_scale(parent_sc: float) -> void:
		if _chunk_poly == null:
			return
		# Maintain exact on-screen 3D chunk size (RESOURCE_CHUNK_SCREEN_RAD = 25.3 px) independent of bay scale!
		var vis_rad: float = minf(GamePDA.RESOURCE_CHUNK_SCREEN_RAD / maxf(parent_sc, 0.5), size.x * 0.48)
		var render_rad: float = vis_rad * 2.0
		# Quad stays cleanly inside the 2 px curved border while giving zero clipping to all 7 rotating shapes
		var half: float = minf(render_rad * 0.92 + 4.0, size.x - 4.0)
		_chunk_poly.position = size * 0.5
		_chunk_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _chunk_mat != null:
			_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)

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
			_bg_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _highlighted else COL_STEEL_MUTED)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_HOVER if _highlighted else CARD_BG_IDLE)
		queue_redraw()

	func _draw() -> void:
		var meta: Dictionary = GamePDA.RESOURCE_CARD_META.get(_res_id, GamePDA.RESOURCE_CARD_META[&"ferrum"])
		var sym: String = str(meta["sym"])
		var qty_str: String = "x%d" % _qty
		var sym_col: Color = COL_HIGHLIGHT if _highlighted else COL_TEXT_NORMAL
		var num_col: Color = COL_TEXT_NORMAL if _highlighted else COL_TEXT_DIM

		# Symmetric padding cleanly clear of the 2 px border and concentric 6.5 px curved corners
		var pad: float = maxf(floorf(size.x * 0.128), 7.0)

		# Top-Left: Proper-case chemical symbol in GLYPHS_SLEEK_4X7 (#a89ec2 -> #dedbe6 on hover)
		GamePDA.draw_sleek_px_text(self, Vector2(pad, pad), sym, sym_col, 1, 1)

		# Bottom-Right: Greyed-out stack count in compact GLYPHS_3X5 (#70668a -> #a89ec2 on hover)
		var qw: float = GamePDA.measure_px_text(qty_str, 1)
		GamePDA.draw_px_text(self, Vector2(size.x - pad - qw, size.y - pad - 5.0), qty_str, num_col, 1)


# ==============================================================================
# MINIMAL 2 PX CURVED-OUTLINE WEAPON / MODULE CARD
# ==============================================================================
class ModuleCard extends Control:
	const CARD_BG_IDLE: Color = Color("#060b16c8")
	const CARD_BG_HOVER: Color = Color("#0f1f36d8")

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
			_bg_mat.set_shader_parameter(&"corner_radius", 6.5)
			_bg_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_bg_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_bg_mat.set_shader_parameter(&"fill_color", CARD_BG_IDLE)
			_bg_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_bg_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_bg_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _highlighted else COL_STEEL_MUTED)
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
	var _accent: Color = COL_HIGHLIGHT
	var _gun_tex: Texture2D = null
	var _ammo_tex: Texture2D = null
	var _ammo_sil_tex: Texture2D = null
	var _gun_frames: int = 1
	var _gun_fw: float = 40.0
	var _gun_fh: float = 40.0
	var _ammo_frames: int = 1
	var _ammo_fw: float = 32.0
	var _ammo_fh: float = 32.0
	var _anim_t: float = 0.0
	var _proj_anim_t: float = 0.0
	var _hovered: bool = false

	var _gun_bg: ColorRect = null
	var _gun_mat: ShaderMaterial = null
	var _ammo_bg: ColorRect = null
	var _ammo_mat: ShaderMaterial = null

	const GUN_SZ: float = 64.0
	const BOX_GAP: float = 6.0
	const AMMO_W: float = 196.0
	const AMMO_H: float = 58.0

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
			_gun_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_gun_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
			_ammo_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_ammo_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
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
		_accent = meta.get("accent", COL_HIGHLIGHT) as Color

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
		if apath == "" or not ResourceLoader.exists(apath):
			apath = str(GamePDA.AMMO_ICON_FALLBACK_PATHS.get(_ammo_type, ""))
		_ammo_tex = (load(apath) as Texture2D) if (apath != "" and ResourceLoader.exists(apath)) else null
		_ammo_frames = 1
		if _ammo_tex != null:
			var aw: float = float(_ammo_tex.get_width())
			var ah: float = float(_ammo_tex.get_height())
			if ah > 0.0 and aw >= ah * 2.0 and is_zero_approx(fmod(aw, ah)):
				_ammo_frames = int(roundf(aw / ah))
				_ammo_fw = ah
				_ammo_fh = ah
			else:
				_ammo_fw = aw
				_ammo_fh = ah

		var spath: String = str(GamePDA.AMMO_SIL_1BIT_PATHS.get(_ammo_type, ""))
		_ammo_sil_tex = (load(spath) as Texture2D) if (spath != "" and ResourceLoader.exists(spath)) else null
		sync_ammo(counts)

	func sync_ammo(counts: Dictionary) -> void:
		_ammo_cur = int(counts.get(_ammo_type, _ammo_max))
		queue_redraw()

	func _refresh_borders() -> void:
		if _gun_mat != null:
			_gun_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED)
		if _ammo_mat != null:
			_ammo_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				gun_box_clicked.emit()
				accept_event()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var need_redraw: bool = false
		if _gun_tex != null and _gun_frames > 1:
			_anim_t += delta * 8.5
			need_redraw = true
		if _ammo_tex != null and _ammo_frames > 1:
			_proj_anim_t += delta * (14.0 if _hovered else 11.0)
			need_redraw = true
		if need_redraw:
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
		GamePDA.draw_px_text(self, Vector2(ax, ay), _weapon_name, COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL, 1)

		var cnt_str: String = "%d/%d" % [_ammo_cur, _ammo_max]
		var cw: float = GamePDA.measure_px_text(cnt_str, 1)
		GamePDA.draw_px_text(self, Vector2(GUN_SZ + BOX_GAP + AMMO_W - 10.0 - cw, ay), cnt_str, COL_HIGHLIGHT if _hovered else COL_TEXT_DIM, 1)

		draw_line(Vector2(ax, ay + 10.0), Vector2(GUN_SZ + BOX_GAP + AMMO_W - 10.0, ay + 10.0), COL_STEEL_DIM, 1.0)

		# Left: Smoothly rotating 16-frame 32x32 3D projectile render (drawn crisp at 26x26)
		var bar_y: float = ay + 15.0
		if _ammo_tex != null:
			var p_fi: int = int(floorf(_proj_anim_t)) % maxi(_ammo_frames, 1)
			var p_src: Rect2 = Rect2(float(p_fi) * _ammo_fw, 0.0, _ammo_fw, _ammo_fh)
			draw_texture_rect_region(_ammo_tex, Rect2(ax - 2.0, bar_y, 26.0, 26.0), p_src)

		# Right: 8 crisp 1-bit projectile silhouettes depicting total stock (lit vs dimmed!)
		var slots_x: float = ax + 30.0
		var slot_cnt: int = 8
		var ratio: float = clampf(float(_ammo_cur) / float(maxi(_ammo_max, 1)), 0.0, 1.0)
		var filled: int = clampi(int(ceilf(ratio * float(slot_cnt) - 0.0001)), 1, slot_cnt) if _ammo_cur > 0 else 0
		var lit_col: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL
		var dim_col: Color = Color(COL_STEEL.r, COL_STEEL.g, COL_STEEL.b, 0.45)

		for i: int in range(slot_cnt):
			var sx: float = slots_x + float(i) * 18.0
			var is_f: bool = i < filled
			if _ammo_sil_tex != null:
				draw_texture_rect(_ammo_sil_tex, Rect2(sx, bar_y + 3.0, 16.0, 16.0), false, lit_col if is_f else dim_col)
			else:
				draw_rect(Rect2(sx + 3.0, bar_y + 5.0, 9.0, 12.0), lit_col if is_f else COL_STEEL_DIM, is_f)
			var pip_col: Color = (COL_HIGHLIGHT if _hovered else _accent) if is_f else COL_STEEL_DIM
			draw_rect(Rect2(sx + 7.0, bar_y + 21.0, 2.0, 2.0), pip_col, true)


# ==============================================================================
# INTERACTIVE CURVED BAY SLOT (UNIFIED 2.0 PX BORDER)
# ==============================================================================
class CargoModuleSlot extends Control:
	signal slot_clicked(slot_idx: int)
	signal slot_split_clicked(slot_idx: int)

	var slot_idx: int = 0
	var _cargo: Dictionary = {}
	var _hovered: bool = false
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _res_card: ResourceCard = null
	var _mod_card: ModuleCard = null

	func _init(
		p_idx: int,
		panel_shader: Shader,
		p_slot_px: float = GamePDA.BAY_SLOT_SIZE_PX,
		p_parent_scale: float = GamePDA.FLOATING_BOX_SCALE
	) -> void:
		slot_idx = p_idx
		custom_minimum_size = Vector2(p_slot_px, p_slot_px)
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
			_mat.set_shader_parameter(&"fill_color", Color("#060c18d8"))
			_mat.set_shader_parameter(&"border_color", COL_STEEL_DIM)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		var card_sc: float = (p_slot_px - 3.0) / 48.0
		_res_card = ResourceCard.new(panel_shader, card_sc)
		_res_card.set_parent_visual_scale(p_parent_scale)
		_res_card.position = ((size - _res_card.size) * 0.5).floor()
		_res_card.visible = false
		add_child(_res_card)

		_mod_card = ModuleCard.new(panel_shader, card_sc)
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

	func set_parent_visual_scale(sc: float) -> void:
		if _res_card != null:
			_res_card.set_parent_visual_scale(sc)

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
			var bcol: Color = COL_HIGHLIGHT if _hovered else (COL_STEEL if not _cargo.is_empty() else COL_STEEL_DIM)
			var fcol: Color = Color("#11223be8") if _hovered else Color("#060c18d8")
			_mat.set_shader_parameter(&"border_color", bcol)
			_mat.set_shader_parameter(&"fill_color", fcol)
		if _res_card != null and _res_card.visible:
			_res_card.set_highlighted(_hovered)
		if _mod_card != null and _mod_card.visible:
			_mod_card.set_highlighted(_hovered)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					slot_clicked.emit(slot_idx)
					accept_event()
				elif mb.button_index == MOUSE_BUTTON_RIGHT:
					slot_split_clicked.emit(slot_idx)
					accept_event()

	func _draw() -> void:
		if _cargo.is_empty():
			GamePDA.draw_px_text(self, Vector2(8.0, 8.0), "%02d" % (slot_idx + 1), COL_TEXT_MUTED, 1)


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
			_res_card.set_parent_visual_scale(sc)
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
# CUSTOM CONTROL 7: SELECTABLE QUEST ROW (3x3 PIXEL DONUT POINTER + DOTS)
# ==============================================================================
class DonutQuestRow extends Control:
	signal selected(row: DonutQuestRow)

	var quest_text: String
	var reward_text: String
	var objective_pos: Vector2 = Vector2(0.7, 0.3)
	var objective_tag: String = "SEC 04"
	var _hovered: bool = false
	var _selected: bool = false

	func _init(q_txt: String, r_txt: String, obj_p: Vector2 = Vector2(0.7, 0.3), obj_t: String = "SEC 04") -> void:
		quest_text = q_txt
		reward_text = r_txt
		objective_pos = obj_p
		objective_tag = obj_t
		custom_minimum_size = Vector2(0.0, 22.0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
		mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

	func set_selected(sel: bool) -> void:
		_selected = sel
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				selected.emit(self)
				accept_event()

	func _draw() -> void:
		var hi: bool = _hovered or _selected
		if hi:
			draw_rect(Rect2(0.0, 1.0, size.x, size.y - 2.0), Color(0.09, 0.17, 0.28, 0.54 if _selected else 0.32), true)

		var cy: float = floorf(size.y * 0.5)
		var px: float = 4.0
		var py: float = floorf(cy - 3.0)
		var u: float = 2.0
		var p_col: Color = COL_HIGHLIGHT if hi else COL_STEEL_MUTED
		draw_rect(Rect2(px, py, u * 3.0, u), p_col, true)
		draw_rect(Rect2(px, py + u * 2.0, u * 3.0, u), p_col, true)
		draw_rect(Rect2(px, py + u, u, u), p_col, true)
		draw_rect(Rect2(px + u * 2.0, py + u, u, u), p_col, true)

		var text_x: float = 16.0
		var text_y: float = floorf(cy - 2.5)
		var t_col: Color = COL_HIGHLIGHT if hi else COL_TEXT_NORMAL
		var r_col: Color = COL_HIGHLIGHT if hi else COL_TEXT_DIM

		var r_w: float = GamePDA.measure_px_text(reward_text, 1)
		var reward_x: float = floorf(size.x - r_w - 6.0)
		var max_q_w: float = maxf(reward_x - text_x - 14.0, 40.0)
		var disp_q: String = quest_text
		while disp_q.length() > 6 and GamePDA.measure_px_text(disp_q, 1) > max_q_w:
			disp_q = disp_q.substr(0, disp_q.length() - 1)
		GamePDA.draw_px_text(self, Vector2(text_x, text_y), disp_q, t_col, 1)

		var q_w: float = GamePDA.measure_px_text(disp_q, 1)
		var x: float = text_x + q_w + 6.0
		var dot_end: float = reward_x - 6.0
		while x < dot_end:
			draw_rect(Rect2(x, cy, 1.0, 1.0), COL_STEEL_DIM, true)
			x += 5.0

		GamePDA.draw_px_text(self, Vector2(reward_x, text_y), reward_text, r_col, 1)


# ==============================================================================
# COLLAPSIBLE SHIP-CARGO-STYLE SECTION HEADER + BODY (UNIFIED 2 PX CURVED STYLE)
# ==============================================================================
class CollapsiblePdaSection extends VBoxContainer:
	var _title: String = ""
	var _header: SectionTabHeader = null
	var _body: Control = null

	func _init(p_title: String, p_body: Control, panel_shader: Shader, start_open: bool = true) -> void:
		_title = p_title
		_body = p_body
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_theme_constant_override("separation", 4)

		_header = SectionTabHeader.new(_title + (" [-]" if start_open else " [+]"), panel_shader)
		_header.toggled.connect(_on_toggle)
		add_child(_header)

		if _body != null:
			_body.visible = start_open
			add_child(_body)

	func _on_toggle() -> void:
		if _body == null:
			return
		_body.visible = not _body.visible
		_header.set_text(_title + (" [-]" if _body.visible else " [+]"))


class SectionTabHeader extends Control:
	signal toggled()

	var _text: String = ""
	var _hovered: bool = false
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null

	func _init(txt: String, shader: Shader) -> void:
		_text = txt
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
			_mat.set_shader_parameter(&"fill_color", Color("#0a1324f0"))
			_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_visual())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_visual())
		resized.connect(_sync_bg)
		set_text(txt)

	func set_text(txt: String) -> void:
		_text = txt
		call_deferred(&"_sync_bg")
		queue_redraw()

	func _sync_bg() -> void:
		if _bg == null:
			return
		_bg.position = Vector2.ZERO
		_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)

	func _refresh_visual() -> void:
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL)
			_mat.set_shader_parameter(&"fill_color", Color("#132640f5") if _hovered else Color("#0a1324f0"))
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				toggled.emit()
				accept_event()

	func _draw() -> void:
		var tcol: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL
		var py: float = floorf((size.y - 10.0) * 0.5)
		GamePDA.draw_px_text(self, Vector2(10.0, py), _text, tcol, 2)

		var dot_col: Color = COL_HIGHLIGHT if _hovered else COL_TEXT_MUTED
		var gx: float = size.x - 16.0
		var gy: float = floorf(size.y * 0.5) - 3.0
		for row: int in range(2):
			for col_i: int in range(3):
				draw_rect(Rect2(gx + float(col_i) * 4.0, gy + float(row) * 4.0, 2.0, 2.0), dot_col, true)


# ==============================================================================
# HORIZONTAL WHEEL SCROLL CONTAINER (EDGE PASS-THROUGH TO OUTER SHOP SCROLL)
# Scrolls cards smoothly left/right with the mouse wheel, and once at the far
# left or right edge automatically passes wheel input to the outer vertical SHOP!
# ==============================================================================
class HorizontalWheelScroll extends ScrollContainer:
	func _init() -> void:
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				var hbar: HScrollBar = get_h_scroll_bar()
				if hbar != null and hbar.max_value > hbar.page:
					var max_h: int = int(ceilf(hbar.max_value - hbar.page))
					if mb.button_index == MOUSE_BUTTON_WHEEL_UP and scroll_horizontal > 0:
						scroll_horizontal = maxi(scroll_horizontal - 68, 0)
						accept_event()
					elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and scroll_horizontal < max_h:
						scroll_horizontal = mini(scroll_horizontal + 68, max_h)
						accept_event()


# ==============================================================================
# FIXED QUEST OBJECTIVE MINIMAP (RIGHT SIDE OF QUEST WINDOW)
# Displays sector radar rings, local celestial blips, player marker, and a
# pulsing objective location reticle for the currently selected quest!
# ==============================================================================
class QuestObjectiveMinimap extends Control:
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _sector_seed: int = 4123
	var _sector_name: String = "SECTOR 04"
	var _obj_pos: Vector2 = Vector2(0.74, 0.28)
	var _obj_tag: String = "SEC 04-A"
	var _player_pos: Vector2 = Vector2(0.48, 0.54)
	var _blips: Array[Dictionary] = []
	var _anim_t: float = 0.0

	func _init(panel_shader: Shader = null) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(148.0, 128.0)
		clip_contents = true

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 8.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", Color("#050a14f6"))
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		else:
			_bg.color = Color("#050a14f6")
		add_child(_bg)

		_rebuild_blips()
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_sector_seed(s: int, s_name: String) -> void:
		_sector_seed = s
		_sector_name = s_name
		_rebuild_blips()
		queue_redraw()

	func set_objective(norm_pos: Vector2, tag: String) -> void:
		_obj_pos = Vector2(clampf(norm_pos.x, 0.16, 0.84), clampf(norm_pos.y, 0.20, 0.80))
		_obj_tag = tag
		queue_redraw()

	func step_animation(t: float) -> void:
		_anim_t = t
		queue_redraw()

	func _rebuild_blips() -> void:
		_blips.clear()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = _sector_seed * 47 + 13
		for _i: int in range(6):
			_blips.append({
				"p": Vector2(rng.randf_range(0.18, 0.82), rng.randf_range(0.22, 0.78)),
				"r": rng.randf_range(2.0, 4.0),
			})

	func _sync_bg() -> void:
		var sq: float = clampf(size.y, 128.0, 210.0)
		custom_minimum_size = Vector2(sq, 128.0)
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 40.0 or h < 40.0:
			return

		var pad_top: float = 16.0
		var pad_bot: float = 16.0
		var c: Vector2 = Vector2(floorf(w * 0.5), floorf(pad_top + (h - pad_top - pad_bot) * 0.5))
		var rad: float = maxf(minf(w - 22.0, h - pad_top - pad_bot - 14.0) * 0.5, 18.0)

		# 1. Radar rings & crosshairs
		draw_arc(c, rad, 0.0, TAU, 36, COL_STEEL_DIM, 1.0, false)
		draw_arc(c, rad * 0.55, 0.0, TAU, 28, Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.55), 1.0, false)
		draw_line(Vector2(c.x - rad - 4.0, c.y), Vector2(c.x + rad + 4.0, c.y), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.45), 1.0, false)
		draw_line(Vector2(c.x, c.y - rad - 4.0), Vector2(c.x, c.y + rad + 4.0), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.45), 1.0, false)

		# 2. Local orbital body blips
		for b: Dictionary in _blips:
			var bp_n: Vector2 = b["p"] as Vector2
			var bp: Vector2 = Vector2(10.0 + bp_n.x * (w - 20.0), pad_top + bp_n.y * (h - pad_top - pad_bot))
			draw_circle(bp, float(b["r"]), Color(COL_STEEL_MUTED.r, COL_STEEL_MUTED.g, COL_STEEL_MUTED.b, 0.42))

		# 3. Dashed vector line from player ship -> objective location
		var p_ship: Vector2 = Vector2(10.0 + _player_pos.x * (w - 20.0), pad_top + _player_pos.y * (h - pad_top - pad_bot))
		var p_obj: Vector2 = Vector2(10.0 + _obj_pos.x * (w - 20.0), pad_top + _obj_pos.y * (h - pad_top - pad_bot))
		for k: int in range(0, 10, 2):
			var a: Vector2 = p_ship.lerp(p_obj, float(k) / 10.0)
			var b: Vector2 = p_ship.lerp(p_obj, float(k + 1) / 10.0)
			draw_line(a, b, Color(COL_TEXT_NORMAL.r, COL_TEXT_NORMAL.g, COL_TEXT_NORMAL.b, 0.42), 1.0, false)

		# 4. Player ship chevron
		draw_colored_polygon(PackedVector2Array([
			p_ship + Vector2(0.0, -4.0),
			p_ship + Vector2(3.5, 3.5),
			p_ship + Vector2(-3.5, 3.5),
		]), COL_TEXT_NORMAL)

		# 5. Pulsing Objective Location Beacon (diamond reticle + expanding ping ring)
		var pulse: float = fmod(_anim_t * 0.85, 1.0)
		var ping_r: float = 4.0 + pulse * 13.0
		var ping_a: float = (1.0 - pulse) * 0.72
		draw_arc(p_obj, ping_r, 0.0, TAU, 20, Color(COL_HIGHLIGHT.r, COL_HIGHLIGHT.g, COL_HIGHLIGHT.b, ping_a), 1.0, false)
		draw_polyline(PackedVector2Array([
			p_obj + Vector2(0.0, -5.0),
			p_obj + Vector2(5.0, 0.0),
			p_obj + Vector2(0.0, 5.0),
			p_obj + Vector2(-5.0, 0.0),
			p_obj + Vector2(0.0, -5.0),
		]), COL_HIGHLIGHT, 1.5, false)
		draw_rect(Rect2(p_obj - Vector2(1.0, 1.0), Vector2(2.0, 2.0)), COL_HIGHLIGHT, true)

		# 6. Top & bottom compact pixel labels
		GamePDA.draw_px_text(self, Vector2(8.0, 6.0), "OBJ MAP", COL_TEXT_DIM, 1)
		var tag_w: float = GamePDA.measure_px_text(_obj_tag, 1)
		GamePDA.draw_px_text(self, Vector2(floorf((w - tag_w) * 0.5), h - 11.0), _obj_tag, COL_HIGHLIGHT, 1)


# ==============================================================================
# CUSTOM CONTROL 8: REUSABLE 2D STARRY NEBULA BACKDROP (ZERO NEW SHADERS)
# - Smooth TEXTURE_FILTER_LINEAR gradient bake with sub-LSB triangular-PDF micro-dither
#   (eliminates 8-bit dark banding & nearest-neighbor checkerboard artifacts!)
# - Crisp pixel-art stars, warm 4-point cross sparkles & cosmic crescents drawn on top
# - Unified 2.0 px curved border via existing hud_curved_panel.gdshader
# ==============================================================================
class StarryNebulaBackdrop extends Control:
	var _nebula_rect: TextureRect = null
	var _border_rect: ColorRect = null
	var _border_mat: ShaderMaterial = null

	var _nebula_tex: ImageTexture = null
	var _nebula_tex_size: Vector2i = Vector2i.ZERO
	var _seed_int: int = 4123
	var _right_dim_strength: float = 0.0
	var _corner_radius: float = 12.0
	var _anim_time: float = 0.0

	var _stars_small: Array[Dictionary] = []
	var _stars_cross: Array[Dictionary] = []
	var _crescents: Array[Dictionary] = []

	func _init(
		panel_shader: Shader = null,
		p_seed: int = 4123,
		p_right_dim: float = 0.0,
		p_corner_r: float = 12.0
	) -> void:
		_seed_int = p_seed
		_right_dim_strength = p_right_dim
		_corner_radius = p_corner_r
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true

		# 1. Smooth bilinear-filtered nebula watercolor gradient (zero banding / zero chunky blocks!)
		_nebula_rect = TextureRect.new()
		_nebula_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_nebula_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_nebula_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_nebula_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_nebula_rect.show_behind_parent = true
		add_child(_nebula_rect)

		# 2. Unified 2.0 px curved panel outline (reuses existing hud_curved_panel.gdshader with transparent interior)
		_border_rect = ColorRect.new()
		_border_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_border_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_border_rect.z_index = 4
		if panel_shader != null:
			_border_mat = ShaderMaterial.new()
			_border_mat.shader = panel_shader
			_border_mat.set_shader_parameter(&"corner_radius", _corner_radius)
			_border_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_border_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_border_mat.set_shader_parameter(&"fill_color", Color(0.0, 0.0, 0.0, 0.0))
			_border_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_border_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_border_rect.material = _border_mat
		else:
			_border_rect.color = Color(0.0, 0.0, 0.0, 0.0)
		add_child(_border_rect)

		_generate_star_elements(_seed_int)
		resized.connect(_sync_rects)
		call_deferred(&"_sync_rects")

	func set_backdrop_seed(new_seed: int) -> void:
		if new_seed == _seed_int:
			return
		_seed_int = new_seed
		_generate_star_elements(_seed_int)
		_nebula_tex_size = Vector2i.ZERO
		_ensure_nebula_texture()
		queue_redraw()

	func step_animation(t: float) -> void:
		_anim_time = t
		queue_redraw()

	func _sync_rects() -> void:
		if _nebula_rect != null:
			# Inset 1 px inside the 2 px curved border so corners stay razor clean
			_nebula_rect.position = Vector2(1.0, 1.0)
			_nebula_rect.size = Vector2(maxf(size.x - 2.0, 1.0), maxf(size.y - 2.0, 1.0))
		if _border_rect != null:
			_border_rect.position = Vector2.ZERO
			_border_rect.size = size
		if _border_mat != null:
			_border_mat.set_shader_parameter(&"panel_size", size)
		_ensure_nebula_texture()
		queue_redraw()

	func _generate_star_elements(seed_val: int) -> void:
		_stars_small.clear()
		_stars_cross.clear()
		_crescents.clear()
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = seed_val * 31 + 17

		for _i: int in range(96):
			_stars_small.append({
				"u": rng.randf_range(0.02, 0.98),
				"v": rng.randf_range(0.04, 0.96),
				"bright": rng.randf_range(0.30, 0.80),
				"warm": rng.randf() > 0.35,
				"phase": rng.randf_range(0.0, TAU),
				"spd": rng.randf_range(1.1, 2.4),
			})

		for _i: int in range(20):
			var arm_h: int = rng.randi_range(3, 5)
			_stars_cross.append({
				"u": rng.randf_range(0.04, 0.96),
				"v": rng.randf_range(0.06, 0.94),
				"arm_h": arm_h,
				"arm_v": arm_h + rng.randi_range(1, 3),
				"phase": rng.randf_range(0.0, TAU),
				"spd": rng.randf_range(0.8, 1.7),
			})

		for _i: int in range(12):
			_crescents.append({
				"u": rng.randf_range(0.04, 0.94),
				"v": rng.randf_range(0.06, 0.94),
				"rad": float(rng.randi_range(2, 3)),
				"ang": rng.randf_range(0.0, TAU),
			})

	static func _smoothstep(e0: float, e1: float, x: float) -> float:
		var t: float = clampf((x - e0) / maxf(e1 - e0, 0.0001), 0.0, 1.0)
		return t * t * (3.0 - 2.0 * t)

	func _ensure_nebula_texture() -> void:
		if size.x < 48.0 or size.y < 48.0:
			return
		# Smooth intermediate bake (36% of screen size) + hardware TEXTURE_FILTER_LINEAR upscale
		var target_w: int = clampi(int(roundf(size.x * 0.34)), 96, 360)
		var target_h: int = clampi(int(roundf(size.y * 0.34)), 64, 220)
		var target_sz: Vector2i = Vector2i(target_w, target_h)
		if _nebula_tex != null and _nebula_tex_size == target_sz:
			return
		_nebula_tex_size = target_sz

		var img: Image = Image.create(target_w, target_h, false, Image.FORMAT_RGBA8)
		var seed_f: float = float(_seed_int % 997) * 0.037 + 1.0
		var inv_w: float = 1.0 / float(target_w)
		var inv_h: float = 1.0 / float(target_h)
		var sx: float = float(target_w) / maxf(size.x, 1.0)
		var sy: float = float(target_h) / maxf(size.y, 1.0)
		var r_eff: float = maxf(minf(_corner_radius * sx, _corner_radius * sy), 1.5)
		var half_w: float = float(target_w) * 0.5
		var half_h: float = float(target_h) * 0.5

		# Deterministic LCG state for sub-LSB triangular-PDF micro-dither (eliminates 8-bit dark banding invisibly!)
		var d_rng: int = (_seed_int * 1664525 + 1013904223) & 0x7fffffff

		for py: int in range(target_h):
			var v: float = (float(py) + 0.5) * inv_h
			var dy: float = absf((float(py) + 0.5) - half_h) - (half_h - r_eff)
			for px: int in range(target_w):
				var dx: float = absf((float(px) + 0.5) - half_w) - (half_w - r_eff)
				var sdf: float = Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length() + minf(maxf(dx, dy), 0.0) - r_eff
				if sdf > 1.0:
					img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
					continue
				var edge_a: float = 1.0 - _smoothstep(-0.6, 0.9, sdf)

				var u: float = (float(px) + 0.5) * inv_w
				var right_dim: float = 1.0 - _right_dim_strength * clampf((u - 0.50) / 0.48, 0.0, 1.0)
				var vig: float = 1.0 - 0.28 * clampf((u - 0.48) * (u - 0.48) * 1.35 + (v - 0.50) * (v - 0.50) * 1.55, 0.0, 1.0)
				var fade: float = right_dim * vig

				# Soft painterly dark-navy / oceanic-teal / midnight-sapphire nebula clouds
				var n1: float = 0.5 + 0.5 * sin(u * 4.4 + seed_f + cos(v * 3.8 - seed_f * 0.5)) * cos(v * 3.2 + sin(u * 2.6))
				var n2: float = 0.5 + 0.5 * sin(u * 6.8 - v * 4.3 + seed_f * 1.3) * cos(u * 3.6 + v * 5.2)
				var n3: float = 0.5 + 0.5 * cos(u * 2.9 + v * 2.7 + seed_f * 0.7 + sin(u * 5.1 - v * 3.6) * 0.55)

				var m_navy: float = _smoothstep(0.18, 0.88, n1 * 0.65 + n3 * 0.35) * fade * 0.76
				var m_teal: float = _smoothstep(0.32, 0.92, n2 * 0.68 + n1 * 0.32) * fade * 0.58
				var m_saph: float = _smoothstep(0.26, 0.90, n3) * fade * 0.46

				# Fast triangular-PDF micro-dither (±0.75 / 255.0) — completely removes 8-bit dark contour steps
				d_rng = (d_rng * 1664525 + 1013904223) & 0x7fffffff
				var h1: float = float(d_rng & 0xffff) / 65535.0
				d_rng = (d_rng * 1664525 + 1013904223) & 0x7fffffff
				var h2: float = float(d_rng & 0xffff) / 65535.0
				var tri_dither: float = (h1 - h2) * (0.75 / 255.0)

				var r_c: float = clampf(0.022 + m_navy * 0.036 + m_teal * 0.032 + m_saph * 0.022 + tri_dither, 0.0, 1.0)
				var g_c: float = clampf(0.035 + m_navy * 0.072 + m_teal * 0.115 + m_saph * 0.056 + tri_dither, 0.0, 1.0)
				var b_c: float = clampf(0.072 + m_navy * 0.165 + m_teal * 0.172 + m_saph * 0.145 + tri_dither, 0.0, 1.0)
				img.set_pixel(px, py, Color(r_c, g_c, b_c, 0.94 * edge_a))

		_nebula_tex = ImageTexture.create_from_image(img)
		if _nebula_rect != null:
			_nebula_rect.texture = _nebula_tex

	func _draw() -> void:
		if size.x < 64.0 or size.y < 64.0:
			return
		var w: float = size.x
		var h: float = size.y
		var r_dim: float = _right_dim_strength * 1.15

		# Pinprick stars
		for s: Dictionary in _stars_small:
			var sx: float = floorf(float(s["u"]) * (w - 24.0) + 12.0)
			var sy: float = floorf(float(s["v"]) * (h - 24.0) + 12.0)
			var fade_r: float = 1.0 - r_dim * clampf((sx / w - 0.52) / 0.48, 0.0, 1.0)
			var tw: float = 0.74 + 0.26 * sin(_anim_time * float(s["spd"]) + float(s["phase"]))
			var a: float = float(s["bright"]) * tw * fade_r * 0.70
			var col: Color = Color(0.88, 0.94, 1.00, a) if bool(s["warm"]) else Color(0.74, 0.87, 0.98, a)
			draw_rect(Rect2(sx, sy, 2.0, 2.0), col, true)

		# Warm cream-gold 4-point cross sparkles (matching reference sky!)
		for sc: Dictionary in _stars_cross:
			var sx: float = floorf(float(sc["u"]) * (w - 32.0) + 16.0)
			var sy: float = floorf(float(sc["v"]) * (h - 32.0) + 16.0)
			var fade_r: float = 1.0 - r_dim * clampf((sx / w - 0.50) / 0.50, 0.0, 1.0)
			var tw: float = 0.78 + 0.22 * sin(_anim_time * float(sc["spd"]) + float(sc["phase"]))
			var ah: float = float(sc["arm_h"])
			var av: float = float(sc["arm_v"])
			var g_col: Color = Color(0.68, 0.85, 0.98, 0.28 * tw * fade_r)
			var c_col: Color = Color(0.86, 0.94, 1.00, 0.72 * tw * fade_r)
			draw_line(Vector2(sx - ah, sy), Vector2(sx + ah, sy), g_col, 1.0, false)
			draw_line(Vector2(sx, sy - av), Vector2(sx, sy + av), g_col, 1.0, false)
			draw_line(Vector2(sx - ah * 0.5, sy), Vector2(sx + ah * 0.5, sy), c_col, 1.0, false)
			draw_line(Vector2(sx, sy - av * 0.5), Vector2(sx, sy + av * 0.5), c_col, 1.0, false)
			draw_rect(Rect2(sx - 0.5, sy - 0.5, 2.0, 2.0), Color(0.94, 0.98, 1.00, 0.82 * tw * fade_r), true)

		# Tiny cosmic crescents
		for cr: Dictionary in _crescents:
			var cx: float = floorf(float(cr["u"]) * (w - 36.0) + 18.0)
			var cy: float = floorf(float(cr["v"]) * (h - 36.0) + 18.0)
			var fade_r: float = 1.0 - r_dim * clampf((cx / w - 0.50) / 0.50, 0.0, 1.0)
			var a0: float = float(cr["ang"])
			draw_arc(Vector2(cx, cy), float(cr["rad"]), a0, a0 + PI * 1.35, 10, Color(0.72, 0.86, 0.98, 0.36 * fade_r), 1.0, false)


# ==============================================================================
# CUSTOM CONTROL 9: VERTICAL PLANET SHOWCASE STAGE (LEFT HALF OF PLANET PDA)
# - Reuses StarryNebulaBackdrop (smooth artifact-free faded starry sky)
# - Reuses Galaxy Map's exact holo_grid_sphere.gdshader Sprite2D & live settings
# - Centered 3D 2:1 isometric floor grid with rising back-edge walls
# - Houses the embedded "NATIVE:" thin horizontal floating resource chunks window
#   (zero text next to chunks!) along the bottom of the planet display window
# ==============================================================================
class PlanetShowcaseStage extends Control:
	var _star_bg: StarryNebulaBackdrop = null
	var _planet_sprite: Sprite2D = null
	var _planet_mat: ShaderMaterial = null
	var _white_tex: ImageTexture = null
	var _title_lbl: PixelLabel = null
	var _native_holder: VBoxContainer = null
	var _native_strip: NativeResourcesStrip = null

	var _accent_col: Color = COL_STEEL_HI
	var _planet_has_ring: bool = false
	var _planet_seed_phase: float = 0.0
	var _holo_res_scale: float = 2.0
	var _planet_screen_center: Vector2 = Vector2.ZERO
	var _planet_core_radius: float = 96.0
	var _anim_time: float = 0.0

	const U_MIN: int        = -5
	const U_MAX: int        =  5
	const V_MIN: int        = -5
	const V_MAX: int        =  5
	const Z_FLOOR: float    = -2.25
	const Z_WALL_TOP: float =  3.35

	func _init(panel_shader: Shader = null) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		custom_minimum_size = Vector2(360.0, 280.0)

		var wimg: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		wimg.set_pixel(0, 0, Color.WHITE)
		_white_tex = ImageTexture.create_from_image(wimg)

		_star_bg = StarryNebulaBackdrop.new(panel_shader, 4123, 0.0, 12.0)
		_star_bg.show_behind_parent = true
		add_child(_star_bg)

		_planet_sprite = Sprite2D.new()
		_planet_sprite.texture = _white_tex
		_planet_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_planet_sprite.centered = false
		_planet_sprite.offset = Vector2.ZERO
		_planet_sprite.z_index = 2
		if ResourceLoader.exists(HOLO_SPHERE_SHADER_PATH):
			_planet_mat = ShaderMaterial.new()
			_planet_mat.shader = load(HOLO_SPHERE_SHADER_PATH) as Shader
			_planet_sprite.material = _planet_mat
		add_child(_planet_sprite)

		_title_lbl = PixelLabel.new("PLANET // SECTOR 04", COL_TEXT_NORMAL, 2)
		_title_lbl.position = Vector2(14.0, 10.0)
		_title_lbl.z_index = 5
		add_child(_title_lbl)

		# Embedded Native Resources thin horizontal window inside the planet display (with "NATIVE:" on top, zero chunk text!)
		_native_holder = VBoxContainer.new()
		_native_holder.z_index = 5
		_native_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_native_holder.add_theme_constant_override("separation", 3)
		add_child(_native_holder)

		_native_holder.add_child(PixelLabel.new("NATIVE:", COL_TEXT_NORMAL, 1))
		_native_strip = NativeResourcesStrip.new(panel_shader)
		_native_holder.add_child(_native_strip)

		resized.connect(_sync_layout)
		call_deferred(&"_sync_layout")

	func get_title_label() -> PixelLabel:
		return _title_lbl

	func get_native_strip() -> NativeResourcesStrip:
		return _native_strip

	func apply_galaxy_map_holo_planet(planet_data: Dictionary, fallback_profile: Dictionary, minimap_node: Control) -> void:
		var p_type: String = str(planet_data.get("type", "purple_earth"))
		var raw_seed: int = int(planet_data.get("seed", 4123))

		var pal: Dictionary = {}
		var res_scale: float = 2.0
		var render_sc: int = 3
		var wire_thick: float = 1.15
		var core_ratio: float = 0.42
		var back_alpha: float = 0.36
		var core_spin: float = 1.80
		var diag_struts: bool = false

		if minimap_node != null:
			if "_holo_shader" in minimap_node and minimap_node._holo_shader != null:
				if _planet_mat == null:
					_planet_mat = ShaderMaterial.new()
					_planet_sprite.material = _planet_mat
				_planet_mat.shader = minimap_node._holo_shader as Shader
			if "HOLO_PALETTES" in minimap_node:
				var gm_pals: Dictionary = minimap_node.HOLO_PALETTES
				if gm_pals.has(p_type):
					pal = gm_pals[p_type] as Dictionary
			if "holo_resolution_scale" in minimap_node:
				res_scale = float(minimap_node.holo_resolution_scale)
			if "holo_render_scale" in minimap_node:
				render_sc = int(minimap_node.holo_render_scale)
			if "holo_wire_thickness" in minimap_node:
				wire_thick = float(minimap_node.holo_wire_thickness)
			if "holo_core_radius_ratio" in minimap_node:
				core_ratio = float(minimap_node.holo_core_radius_ratio)
			if "holo_back_wire_alpha" in minimap_node:
				back_alpha = float(minimap_node.holo_back_wire_alpha)
			if "holo_core_spin_mult" in minimap_node:
				core_spin = float(minimap_node.holo_core_spin_mult)
			if "holo_diagonal_struts" in minimap_node:
				diag_struts = bool(minimap_node.holo_diagonal_struts)

		if pal.is_empty():
			pal = {
				"line": fallback_profile["line"],
				"glow": fallback_profile["glow"],
				"ring": fallback_profile["ring"],
				"core_a": fallback_profile["core_a"],
				"core_b": fallback_profile["core_b"],
				"style": int(fallback_profile["style"]),
				"has_ring": bool(fallback_profile["has_ring"]),
				"is_bh": false,
				"lat": 4.0,
				"lon": 6.0,
				"spin": 0.048,
			}

		var has_ring: bool = bool(planet_data.get("has_ring", bool(pal.get("has_ring", false))))
		var is_bh: bool = bool(pal.get("is_bh", false))
		var seed_val: float = fmod(absf(float(raw_seed) * 0.0713), 97.0) + 1.5
		_planet_seed_phase = fmod(absf(float(raw_seed) * 0.137), TAU)
		_planet_has_ring = has_ring
		_holo_res_scale = res_scale
		_accent_col = pal["line"] as Color

		if _planet_mat != null:
			_planet_mat.set_shader_parameter(&"render_scale", render_sc)
			_planet_mat.set_shader_parameter(&"grid_density_mult", 1.0)
			_planet_mat.set_shader_parameter(&"line_thinness", wire_thick)
			_planet_mat.set_shader_parameter(&"diagonal_struts", diag_struts)

			_planet_mat.set_shader_parameter(&"line_color", pal["line"])
			_planet_mat.set_shader_parameter(&"glow_color", pal["glow"])
			_planet_mat.set_shader_parameter(&"ring_color", pal["ring"])
			_planet_mat.set_shader_parameter(&"back_wire_alpha", back_alpha)

			_planet_mat.set_shader_parameter(&"core_radius_ratio", core_ratio)
			_planet_mat.set_shader_parameter(&"core_spin_mult", core_spin)
			_planet_mat.set_shader_parameter(&"core_color_primary", pal["core_a"])
			_planet_mat.set_shader_parameter(&"core_color_secondary", pal["core_b"])
			_planet_mat.set_shader_parameter(&"planet_style", int(pal["style"]))
			_planet_mat.set_shader_parameter(&"seed", seed_val)

			_planet_mat.set_shader_parameter(&"time_val", _anim_time + _planet_seed_phase)
			_planet_mat.set_shader_parameter(&"spin_speed", float(pal.get("spin", 0.048)))
			_planet_mat.set_shader_parameter(&"lat_lines", float(pal.get("lat", 4.0)))
			_planet_mat.set_shader_parameter(&"lon_lines", float(pal.get("lon", 6.0)))
			_planet_mat.set_shader_parameter(&"sphere_radius", 0.27 if has_ring else 0.44)
			_planet_mat.set_shader_parameter(&"line_width", 0.068)
			_planet_mat.set_shader_parameter(&"has_ring", has_ring)
			_planet_mat.set_shader_parameter(&"is_black_hole", is_bh)
			_planet_mat.set_shader_parameter(&"ring_inner", 0.31 if not is_bh else 0.30)
			_planet_mat.set_shader_parameter(&"ring_outer", 0.48)
			_planet_mat.set_shader_parameter(&"ring_tilt_z", 0.16 if not is_bh else 0.22)
			_planet_mat.set_shader_parameter(&"alpha_mult", 1.0)
			_planet_mat.set_shader_parameter(&"hover_highlight", 0.0)

		if _star_bg != null:
			_star_bg.set_backdrop_seed(raw_seed)

		_sync_layout()

	func step_animation(t: float) -> void:
		_anim_time = t
		if _planet_mat != null:
			_planet_mat.set_shader_parameter(&"time_val", _anim_time + _planet_seed_phase)
		if _star_bg != null:
			_star_bg.step_animation(t)

	func get_iso_metrics() -> Dictionary:
		var w: float = maxf(size.x, 320.0)
		var h: float = maxf(size.y, 240.0)
		# Shift planet stage gently upward to give clean room for the embedded "NATIVE:" bar at the bottom
		var origin: Vector2 = Vector2(floorf(w * 0.50), floorf(h * 0.53))
		var cell_px: float = clampf(minf(w * 0.054, h * 0.068), 18.0, 42.0)
		return {"origin": origin, "cell": cell_px}

	func iso_proj(u: float, v: float, z: float = 0.0) -> Vector2:
		var m: Dictionary = get_iso_metrics()
		var o: Vector2 = m["origin"] as Vector2
		var c: float = float(m["cell"])
		return Vector2(
			o.x + (u - v) * c,
			o.y + (u + v) * (c * 0.5) - z * c
		)

	func _sync_layout() -> void:
		if _star_bg != null:
			_star_bg.position = Vector2.ZERO
			_star_bg.size = size

		var m: Dictionary = get_iso_metrics()
		var c: float = float(m["cell"])
		_planet_screen_center = iso_proj(0.0, 0.0, 0.36)
		var core_diam: float = clampf(floorf(c * 4.7), 112.0, minf(minf(size.x, size.y) * 0.48, 224.0))
		_planet_core_radius = core_diam * 0.5
		var raw_quad: float = core_diam * (1.72 if _planet_has_ring else 1.0)
		var half_q: float = maxf(roundf(raw_quad * 0.5), 28.0)
		var quad_px: float = half_q * 2.0

		if _planet_sprite != null:
			_planet_sprite.position = _planet_screen_center.round() - Vector2(half_q, half_q)
			_planet_sprite.scale = Vector2(quad_px, quad_px)
		if _planet_mat != null:
			var shader_px: float = clampf(roundf(quad_px * _holo_res_scale), 48.0, 512.0)
			_planet_mat.set_shader_parameter(&"pixels", shader_px)

		# Position the embedded "NATIVE:" thin floating resource strip cleanly along bottom-left inside the planet window
		if _native_holder != null:
			var nw: float = clampf(size.x * 0.44, 210.0, 276.0)
			var nh: float = 56.0
			_native_holder.size = Vector2(nw, nh)
			_native_holder.position = Vector2(14.0, floorf(size.y - nh - 12.0))

		queue_redraw()

	func _stage_fade(pt: Vector2) -> float:
		var w: float = maxf(size.x, 1.0)
		var h: float = maxf(size.y, 1.0)
		var t_l: float = StarryNebulaBackdrop._smoothstep(10.0, 58.0, pt.x)
		var t_r: float = StarryNebulaBackdrop._smoothstep(10.0, 58.0, w - pt.x)
		var t_t: float = StarryNebulaBackdrop._smoothstep(24.0, 74.0, pt.y)
		var t_b: float = StarryNebulaBackdrop._smoothstep(14.0, 58.0, h - pt.y)
		return t_l * t_r * t_t * t_b

	func _draw_iso_seg(
		p0: Vector2,
		p1: Vector2,
		base_col: Color,
		base_alpha: float,
		z0: float = Z_FLOOR,
		z1: float = Z_FLOOR,
		is_wall: bool = false,
		steps: int = 18,
		width: float = 1.0
	) -> void:
		for k: int in range(steps):
			var t0: float = float(k) / float(steps)
			var t1: float = float(k + 1) / float(steps)
			var a_pt: Vector2 = p0.lerp(p1, t0)
			var b_pt: Vector2 = p0.lerp(p1, t1)
			var mid: Vector2 = (a_pt + b_pt) * 0.5
			var fa: float = _stage_fade(mid)
			if is_wall:
				var zm: float = lerpf(z0, z1, (t0 + t1) * 0.5)
				var z_norm: float = clampf((zm - Z_FLOOR) / (Z_WALL_TOP - Z_FLOOR), 0.0, 1.0)
				var up_fade: float = pow(1.0 - z_norm, 1.50)
				var d_pl: float = mid.distance_to(_planet_screen_center)
				var pl_clear: float = 0.14 + 0.86 * StarryNebulaBackdrop._smoothstep(_planet_core_radius * 0.58, _planet_core_radius * 1.55, d_pl)
				fa *= up_fade * pl_clear
			var eff_a: float = base_alpha * fa
			if eff_a > 0.015:
				draw_line(a_pt, b_pt, Color(base_col.r, base_col.g, base_col.b, eff_a), width, false)

	func _draw() -> void:
		if size.x < 64.0 or size.y < 64.0:
			return

		var major_col: Color = GamePDA.COL_HOLO_GRID_MAJOR
		var minor_col: Color = GamePDA.COL_HOLO_GRID_MINOR
		for u_i: int in range(U_MIN, U_MAX + 1):
			var maj: bool = (u_i % 2 == 0)
			_draw_iso_seg(
				iso_proj(float(u_i), float(V_MIN), Z_FLOOR),
				iso_proj(float(u_i), float(V_MAX), Z_FLOOR),
				major_col if maj else minor_col,
				0.58 if maj else 0.34,
				Z_FLOOR, Z_FLOOR, false, 18, 1.0
			)
		for v_i: int in range(V_MIN, V_MAX + 1):
			var maj: bool = (v_i % 2 == 0)
			_draw_iso_seg(
				iso_proj(float(U_MIN), float(v_i), Z_FLOOR),
				iso_proj(float(U_MAX), float(v_i), Z_FLOOR),
				major_col if maj else minor_col,
				0.58 if maj else 0.34,
				Z_FLOOR, Z_FLOOR, false, 18, 1.0
			)

		var wall_maj: Color = GamePDA.COL_HOLO_WALL_MAJOR
		var wall_min: Color = GamePDA.COL_HOLO_WALL_MINOR

		for v_i: int in range(V_MIN, V_MAX + 1):
			var maj: bool = (v_i % 2 == 0)
			_draw_iso_seg(
				iso_proj(float(U_MIN), float(v_i), Z_FLOOR),
				iso_proj(float(U_MIN), float(v_i), Z_WALL_TOP),
				wall_maj if maj else wall_min,
				0.58 if maj else 0.34,
				Z_FLOOR, Z_WALL_TOP, true, 16, 1.0
			)

		for u_i: int in range(U_MIN + 1, U_MAX + 1):
			var maj: bool = (u_i % 2 == 0)
			_draw_iso_seg(
				iso_proj(float(u_i), float(V_MIN), Z_FLOOR),
				iso_proj(float(u_i), float(V_MIN), Z_WALL_TOP),
				wall_maj if maj else wall_min,
				0.58 if maj else 0.34,
				Z_FLOOR, Z_WALL_TOP, true, 16, 1.0
			)

		for z_step: int in range(1, 6):
			var z_lv: float = Z_FLOOR + float(z_step) * 0.95
			if z_lv > Z_WALL_TOP:
				break
			var maj: bool = (z_step % 2 == 0)
			var wcol: Color = wall_maj if maj else wall_min
			var walpha: float = 0.50 if maj else 0.32
			_draw_iso_seg(
				iso_proj(float(U_MIN), float(V_MIN), z_lv),
				iso_proj(float(U_MIN), float(V_MAX), z_lv),
				wcol, walpha, z_lv, z_lv, true, 18, 1.0
			)
			_draw_iso_seg(
				iso_proj(float(U_MIN), float(V_MIN), z_lv),
				iso_proj(float(U_MAX), float(V_MIN), z_lv),
				wcol, walpha, z_lv, z_lv, true, 18, 1.0
			)

		var seam_col: Color = GamePDA.COL_HOLO_SEAM
		_draw_iso_seg(iso_proj(float(U_MIN), float(V_MIN), Z_FLOOR), iso_proj(float(U_MIN), float(V_MAX), Z_FLOOR), seam_col, 0.52, Z_FLOOR, Z_FLOOR, false, 18, 1.0)
		_draw_iso_seg(iso_proj(float(U_MIN), float(V_MIN), Z_FLOOR), iso_proj(float(U_MAX), float(V_MIN), Z_FLOOR), seam_col, 0.52, Z_FLOOR, Z_FLOOR, false, 18, 1.0)

		var ring_outer: PackedVector2Array = PackedVector2Array()
		var ring_inner: PackedVector2Array = PackedVector2Array()
		var segs: int = 36
		for s_i: int in range(segs + 1):
			var ang: float = (float(s_i) / float(segs)) * TAU
			ring_outer.append(iso_proj(cos(ang) * 1.90, sin(ang) * 1.90, Z_FLOOR))
			ring_inner.append(iso_proj(cos(ang) * 1.12, sin(ang) * 1.12, Z_FLOOR))

		var ring_col: Color = GamePDA.COL_HOLO_GRID_MAJOR.lerp(_accent_col, 0.40)
		draw_polyline(ring_outer, Color(ring_col.r, ring_col.g, ring_col.b, 0.50), 1.5, false)
		draw_polyline(ring_inner, Color(GamePDA.COL_HOLO_SEAM.r, GamePDA.COL_HOLO_SEAM.g, GamePDA.COL_HOLO_SEAM.b, 0.34), 1.0, false)


# ==============================================================================
# CUSTOM CONTROL 10: PLANET LANDSCAPE PICTURE PLACEHOLDER (INSIDE LEFT TOOLTIP)
# ==============================================================================
class PlanetLandscapePlaceholder extends Control:
	var _border_rect: ColorRect = null
	var _border_mat: ShaderMaterial = null
	var _custom_tex: Texture2D = null

	var _planet_type: String = "purple_earth"
	var _seed_int: int = 4123
	var _sky_top: Color = Color("#070d1a")
	var _sky_bot: Color = Color("#112238")
	var _ridge_far: Color = Color("#1e3954")
	var _ridge_mid: Color = Color("#142840")
	var _ridge_near: Color = Color("#0c1829")
	var _accent_col: Color = COL_STEEL_HI

	func _init(panel_shader: Shader = null) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

		_border_rect = ColorRect.new()
		_border_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_border_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_border_rect.z_index = 2
		if panel_shader != null:
			_border_mat = ShaderMaterial.new()
			_border_mat.shader = panel_shader
			_border_mat.set_shader_parameter(&"corner_radius", 8.0)
			_border_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_border_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_border_mat.set_shader_parameter(&"fill_color", Color(0.0, 0.0, 0.0, 0.0))
			_border_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_border_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_border_rect.material = _border_mat
		add_child(_border_rect)

		resized.connect(_sync_border)
		call_deferred(&"_sync_border")

	func set_custom_texture(tex: Texture2D) -> void:
		_custom_tex = tex
		queue_redraw()

	func set_planet_biome(p_type: String, p_seed: int, profile: Dictionary) -> void:
		_planet_type = p_type
		_seed_int = p_seed
		var line_c: Color = profile.get("line", COL_STEEL_HI) as Color
		var core_a: Color = profile.get("core_a", Color("#182f4a")) as Color
		var core_b: Color = profile.get("core_b", Color("#44749c")) as Color
		_accent_col = line_c
		_sky_top = Color("#060b16").lerp(core_a, 0.28)
		_sky_bot = Color("#0d1c30").lerp(line_c, 0.24)
		_ridge_far = Color("#102238").lerp(core_b, 0.26)
		_ridge_mid = Color("#0b1728").lerp(core_a, 0.34)
		_ridge_near = Color("#07101e").lerp(core_a, 0.16)
		queue_redraw()

	func _sync_border() -> void:
		if _border_rect != null:
			_border_rect.position = Vector2.ZERO
			_border_rect.size = size
		if _border_mat != null:
			_border_mat.set_shader_parameter(&"panel_size", size)
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 24.0 or h < 24.0:
			return

		if _custom_tex != null:
			draw_texture_rect(_custom_tex, Rect2(2.0, 2.0, w - 4.0, h - 4.0), false)
			return

		var bands: int = 8
		for b: int in range(bands):
			var t: float = float(b) / float(bands - 1)
			var y0: float = 2.0 + floorf((h - 4.0) * (float(b) / float(bands)))
			var y1: float = 2.0 + floorf((h - 4.0) * (float(b + 1) / float(bands)))
			draw_rect(Rect2(2.0, y0, w - 4.0, maxf(y1 - y0, 1.0)), _sky_top.lerp(_sky_bot, t), true)

		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = _seed_int * 19 + 7
		for _i: int in range(18):
			var sx: float = floorf(rng.randf_range(8.0, w - 8.0))
			var sy: float = floorf(rng.randf_range(8.0, h * 0.52))
			draw_rect(Rect2(sx, sy, 2.0, 2.0), Color(0.82, 0.91, 0.99, rng.randf_range(0.20, 0.55)), true)

		var moon_pos: Vector2 = Vector2(floorf(w * rng.randf_range(0.62, 0.80)), floorf(h * rng.randf_range(0.24, 0.34)))
		var moon_r: float = clampf(minf(w, h) * 0.11, 8.0, 18.0)
		draw_circle(moon_pos, moon_r, Color(_accent_col.r, _accent_col.g, _accent_col.b, 0.30))
		draw_arc(moon_pos, moon_r, 0.0, TAU, 24, Color(_accent_col.r, _accent_col.g, _accent_col.b, 0.55), 1.0, false)

		var layers: Array[Dictionary] = [
			{"base_y": 0.56, "amp": 0.14, "col": _ridge_far,  "freq": 3.4},
			{"base_y": 0.70, "amp": 0.11, "col": _ridge_mid,  "freq": 4.8},
			{"base_y": 0.84, "amp": 0.07, "col": _ridge_near, "freq": 6.2},
		]
		var seed_ph: float = float(_seed_int % 500) * 0.11
		for li: int in range(layers.size()):
			var ld: Dictionary = layers[li]
			var poly: PackedVector2Array = PackedVector2Array()
			poly.append(Vector2(2.0, h - 2.0))
			var segs: int = 16
			for si: int in range(segs + 1):
				var u: float = float(si) / float(segs)
				var px: float = 2.0 + u * (w - 4.0)
				var wave: float = sin(u * float(ld["freq"]) + seed_ph + float(li) * 2.1) * 0.55 + cos(u * float(ld["freq"]) * 1.9 - seed_ph) * 0.45
				var py: float = floorf(h * (float(ld["base_y"]) + wave * float(ld["amp"])))
				poly.append(Vector2(px, clampf(py, h * 0.36, h - 6.0)))
			poly.append(Vector2(w - 2.0, h - 2.0))
			draw_colored_polygon(poly, ld["col"] as Color)

		for sy_i: int in range(4, int(h) - 4, 4):
			draw_line(Vector2(2.0, float(sy_i)), Vector2(w - 2.0, float(sy_i)), Color(0.02, 0.04, 0.08, 0.22), 1.0, false)

		GamePDA.draw_px_text(self, Vector2(8.0, 7.0), "SURFACE SCAN", COL_TEXT_DIM, 1)
		GamePDA.draw_px_text(self, Vector2(8.0, h - 13.0), "[PLACEHOLDER]", COL_TEXT_MUTED, 1)


# ==============================================================================
# CUSTOM CONTROL 11: EMBEDDED THIN HORIZONTAL NATIVE RESOURCES STRIP
# Sits inside PlanetShowcaseStage with "NATIVE:" written on top — ZERO text on
# the items, just live rotating 3D resource chunks floating side-by-side!
# ==============================================================================
class NativeResourcesStrip extends Control:
	var _bg_rect: ColorRect = null
	var _bg_mat: ShaderMaterial = null
	var _row: HBoxContainer = null

	func _init(panel_shader: Shader = null) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(204.0, 44.0)

		_bg_rect = ColorRect.new()
		_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg_rect.show_behind_parent = true
		if panel_shader != null:
			_bg_mat = ShaderMaterial.new()
			_bg_mat.shader = panel_shader
			_bg_mat.set_shader_parameter(&"corner_radius", 8.0)
			_bg_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_bg_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_bg_mat.set_shader_parameter(&"fill_color", Color("#060b16cc"))
			_bg_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_bg_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg_rect.material = _bg_mat
		else:
			_bg_rect.color = Color("#060b16cc")
		add_child(_bg_rect)

		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", 3)
		margin.add_theme_constant_override("margin_bottom", 3)
		add_child(margin)

		_row = HBoxContainer.new()
		_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_theme_constant_override("separation", 6)
		margin.add_child(_row)

		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_resources(res_ids: Array[StringName]) -> void:
		for child: Node in _row.get_children():
			child.queue_free()
		for i: int in range(res_ids.size()):
			var rid: StringName = res_ids[i]
			var item: NativeResourceStripItem = NativeResourceStripItem.new(rid, float(i) * 13.7 + 2.5)
			item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			item.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_row.add_child(item)

	func _sync_bg() -> void:
		if _bg_rect != null:
			_bg_rect.position = Vector2.ZERO
			_bg_rect.size = size
		if _bg_mat != null:
			_bg_mat.set_shader_parameter(&"panel_size", size)


class NativeResourceStripItem extends Control:
	static var _shared_chunk_shader: Shader = null

	var res_id: StringName = &"ferrum"
	var _chunk_poly: Polygon2D = null
	var _chunk_mat: ShaderMaterial = null
	var _base_phase: float = 0.0

	func _init(p_res_id: StringName, seed_val: float) -> void:
		res_id = p_res_id
		_base_phase = seed_val
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(40.0, 36.0)

		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader

		# Pure floating rotating 3D chunk specimen (NO text!), 2x supersampled -> 0.5x
		var vis_rad: float = 15.0
		var render_rad: float = vis_rad * 2.0
		var half: float = render_rad + 4.0
		_chunk_poly = Polygon2D.new()
		_chunk_poly.antialiased = false
		_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_chunk_poly.color = Color.WHITE
		_chunk_poly.scale = Vector2(0.5, 0.5)
		_chunk_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _shared_chunk_shader != null:
			_chunk_mat = ShaderMaterial.new()
			_chunk_mat.shader = _shared_chunk_shader
			_chunk_mat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(res_id, 1)))
			_chunk_mat.set_shader_parameter(&"seed", seed_val)
			_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)
			_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
			_chunk_mat.set_shader_parameter(&"spin_speed", 0.45)
			_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
			_chunk_mat.set_shader_parameter(&"is_targeted", false)
			_chunk_poly.material = _chunk_mat
		add_child(_chunk_poly)

		resized.connect(_sync_poly_pos)
		call_deferred(&"_sync_poly_pos")

	func _sync_poly_pos() -> void:
		if _chunk_poly != null:
			_chunk_poly.position = Vector2(floorf(size.x * 0.5), floorf(size.y * 0.5))


# ==============================================================================
# PROCEDURAL PIXEL ICON HELPER FOR MARKET COMPONENTS
# ==============================================================================
static func draw_component_pixel_icon(canvas: CanvasItem, center: Vector2, icon_kind: int, col: Color, hi_col: Color) -> void:
	var c: Vector2 = center.floor()
	match icon_kind:
		0: # SiO2 Wafer (layered crystal die)
			canvas.draw_rect(Rect2(c.x - 11.0, c.y - 11.0, 22.0, 22.0), Color(col.r, col.g, col.b, 0.22), true)
			canvas.draw_rect(Rect2(c.x - 11.0, c.y - 11.0, 22.0, 22.0), col, false, 2.0)
			canvas.draw_line(Vector2(c.x - 11.0, c.y), Vector2(c.x + 11.0, c.y), col, 1.0)
			canvas.draw_line(Vector2(c.x, c.y - 11.0), Vector2(c.x, c.y + 11.0), col, 1.0)
			canvas.draw_rect(Rect2(c.x - 4.0, c.y - 4.0, 8.0, 8.0), hi_col, true)
		1: # Alloy Plate (riveted hull slab)
			canvas.draw_rect(Rect2(c.x - 12.0, c.y - 9.0, 24.0, 18.0), Color(col.r, col.g, col.b, 0.24), true)
			canvas.draw_rect(Rect2(c.x - 12.0, c.y - 9.0, 24.0, 18.0), col, false, 2.0)
			for rx: float in [-8.0, 6.0]:
				for ry: float in [-5.0, 3.0]:
					canvas.draw_rect(Rect2(c.x + rx, c.y + ry, 2.0, 2.0), hi_col, true)
			canvas.draw_line(Vector2(c.x - 6.0, c.y), Vector2(c.x + 6.0, c.y), col, 2.0)
		2: # Cryo Cell (pressurized canister)
			canvas.draw_rect(Rect2(c.x - 7.0, c.y - 12.0, 14.0, 24.0), Color(col.r, col.g, col.b, 0.20), true)
			canvas.draw_rect(Rect2(c.x - 7.0, c.y - 12.0, 14.0, 24.0), col, false, 2.0)
			canvas.draw_rect(Rect2(c.x - 4.0, c.y - 7.0, 8.0, 14.0), Color(hi_col.r, hi_col.g, hi_col.b, 0.45), true)
			canvas.draw_line(Vector2(c.x - 7.0, c.y), Vector2(c.x + 7.0, c.y), hi_col, 2.0)
		3: # Flux Coil (magnetic solenoid rings)
			canvas.draw_rect(Rect2(c.x - 5.0, c.y - 12.0, 10.0, 24.0), Color(col.r, col.g, col.b, 0.22), true)
			for wy: float in [-9.0, -3.0, 3.0, 9.0]:
				canvas.draw_rect(Rect2(c.x - 11.0, c.y + wy - 1.5, 22.0, 3.0), col, true)
			canvas.draw_rect(Rect2(c.x - 2.0, c.y - 12.0, 4.0, 24.0), hi_col, true)
		4: # Optic Lens (concentric photonic prism)
			canvas.draw_circle(c, 11.0, Color(col.r, col.g, col.b, 0.18))
			canvas.draw_arc(c, 11.0, 0.0, TAU, 24, col, 2.0, false)
			canvas.draw_arc(c, 6.0, 0.0, TAU, 18, hi_col, 1.5, false)
			canvas.draw_rect(Rect2(c.x - 2.0, c.y - 2.0, 4.0, 4.0), hi_col, true)
		_: # Microchip (IC package with golden pins)
			canvas.draw_rect(Rect2(c.x - 8.0, c.y - 8.0, 16.0, 16.0), Color(col.r, col.g, col.b, 0.26), true)
			canvas.draw_rect(Rect2(c.x - 8.0, c.y - 8.0, 16.0, 16.0), col, false, 2.0)
			for po: float in [-5.0, 0.0, 5.0]:
				canvas.draw_rect(Rect2(c.x - 12.0, c.y + po - 1.0, 4.0, 2.0), hi_col, true)
				canvas.draw_rect(Rect2(c.x + 8.0, c.y + po - 1.0, 4.0, 2.0), hi_col, true)
				canvas.draw_rect(Rect2(c.x + po - 1.0, c.y - 12.0, 2.0, 4.0), hi_col, true)
				canvas.draw_rect(Rect2(c.x + po - 1.0, c.y + 8.0, 2.0, 4.0), hi_col, true)
			canvas.draw_rect(Rect2(c.x - 3.0, c.y - 3.0, 6.0, 6.0), hi_col, true)


# ==============================================================================
# BIG SPACIOUS MARKET ITEM CARD WITH STOCK-MARKET SPARKLINE GRAPH LINES
# (Supply & Demand writing removed below graph for all card types!)
# ==============================================================================
class MarketItemCard extends Control:
	signal pressed()

	static var _shared_chunk_shader: Shader = null

	const COL_BULL: Color = Color("#6ec9a4ff")
	const COL_BEAR: Color = Color("#d67a7aff")
	const COL_FLAT: Color = Color("#6ca9d8ff")

	var _quote: Dictionary = {}
	var _hovered: bool = false
	var _selected: bool = false
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _chunk_poly: Polygon2D = null
	var _chunk_mat: ShaderMaterial = null
	var _comp_tex: Texture2D = null
	var _comp_frames: int = 1
	var _comp_fw: float = 40.0
	var _comp_fh: float = 40.0
	var _anim_t: float = 0.0
	var _hover_t: float = 0.0
	var _recipe_polys: Array[Polygon2D] = []
	var _recipe_base_pos: Array[Vector2] = []

	func _init(quote_data: Dictionary, panel_shader: Shader = null, seed_val: float = 3.5) -> void:
		_quote = quote_data.duplicate()
		var is_comp: bool = (_quote.get("kind", &"resource") as StringName) == &"component"
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = GamePDA.MARKET_CARD_SIZE

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader

		if is_comp:
			var tpath: String = str(_quote.get("tex", ""))
			if tpath != "" and ResourceLoader.exists(tpath):
				_comp_tex = load(tpath) as Texture2D
				if _comp_tex != null:
					var tw: float = float(_comp_tex.get_width())
					var th: float = float(_comp_tex.get_height())
					if th > 0.0 and tw >= th * 2.0 and is_zero_approx(fmod(tw, th)):
						_comp_frames = int(roundf(tw / th))
						_comp_fw = th
						_comp_fh = th
					else:
						_comp_fw = tw
						_comp_fh = th
			_anim_t = fmod(seed_val, 8.0)

			# Spawn live hovering rotating 3D resource chunks for the BASE MAT row!
			var base_res_v: Variant = _quote.get("base_res", [])
			var base_res: Array = base_res_v as Array if base_res_v is Array else []
			var mini_rad: float = 9.0
			var render_rad: float = mini_rad * 2.0
			var half: float = render_rad + 3.0
			for ri: int in range(mini(base_res.size(), 3)):
				var rid: StringName = base_res[ri] as StringName
				var poly: Polygon2D = Polygon2D.new()
				poly.antialiased = false
				poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				poly.color = Color.WHITE
				poly.scale = Vector2(0.5, 0.5)
				poly.polygon = PackedVector2Array([
					Vector2(-half, -half), Vector2(half, -half),
					Vector2(half, half), Vector2(-half, half),
				])
				if _shared_chunk_shader != null:
					var cmat: ShaderMaterial = ShaderMaterial.new()
					cmat.shader = _shared_chunk_shader
					cmat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(rid, 1)))
					cmat.set_shader_parameter(&"seed", seed_val + float(ri) * 7.3)
					cmat.set_shader_parameter(&"chunk_radius", render_rad)
					cmat.set_shader_parameter(&"art_pixel_world", 1.0)
					cmat.set_shader_parameter(&"spin_speed", 0.55)
					cmat.set_shader_parameter(&"sheen_speed", 0.95)
					cmat.set_shader_parameter(&"is_targeted", false)
					poly.material = cmat
				add_child(poly)
				_recipe_polys.append(poly)
				_recipe_base_pos.append(Vector2.ZERO)
		else:
			var vis_rad: float = 15.0
			var render_rad: float = vis_rad * 2.0
			var half: float = render_rad + 4.0
			_chunk_poly = Polygon2D.new()
			_chunk_poly.antialiased = false
			_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			_chunk_poly.color = Color.WHITE
			_chunk_poly.position = Vector2(30.0, 30.0)
			_chunk_poly.scale = Vector2(0.5, 0.5)
			_chunk_poly.polygon = PackedVector2Array([
				Vector2(-half, -half), Vector2(half, -half),
				Vector2(half, half), Vector2(-half, half),
			])
			if _shared_chunk_shader != null:
				_chunk_mat = ShaderMaterial.new()
				_chunk_mat.shader = _shared_chunk_shader
				var rid: StringName = _quote.get("id", &"ferrum") as StringName
				_chunk_mat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(rid, 1)))
				_chunk_mat.set_shader_parameter(&"seed", seed_val)
				_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)
				_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
				_chunk_mat.set_shader_parameter(&"spin_speed", 0.42)
				_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
				_chunk_mat.set_shader_parameter(&"is_targeted", false)
				_chunk_poly.material = _chunk_mat
			add_child(_chunk_poly)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_selected(sel: bool) -> void:
		_selected = sel
		_refresh_border()

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		var n: int = _recipe_polys.size()
		if n > 0:
			var right_edge: float = size.x - 24.0
			var step_x: float = 22.0
			var row_y: float = 79.0
			for i: int in range(n):
				var px: float = right_edge - float(n - 1 - i) * step_x
				var bp: Vector2 = Vector2(px, row_y)
				_recipe_base_pos[i] = bp
				_recipe_polys[i].position = bp
		queue_redraw()

	func _refresh_border() -> void:
		var hi: bool = _hovered or _selected
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if hi else COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"fill_color", Color("#102038f2") if _selected else COL_PANEL_DEEP)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not _recipe_polys.is_empty():
			_hover_t += delta
			for i: int in range(_recipe_polys.size()):
				var bp: Vector2 = _recipe_base_pos[i]
				_recipe_polys[i].position = Vector2(bp.x, bp.y + sin(_hover_t * 2.6 + float(i) * 1.55) * 1.6)
		if _comp_tex != null and _comp_frames > 1:
			_anim_t += delta * (10.0 if (_hovered or _selected) else 4.5)
			queue_redraw()

	func _draw() -> void:
		var hi: bool = _hovered or _selected
		var kind: StringName = _quote.get("kind", &"resource") as StringName
		var sym: String = str(_quote.get("sym", "Fe"))
		var nm: String = str(_quote.get("name", "ITEM"))
		var buy_p: int = int(_quote.get("buy_price", 20))
		var acc: Color = _quote.get("accent", COL_STEEL_HI) as Color

		# ---- SHARED TOP SKELETAL HEADER (y = 0..56) ----
		var tx: float = 58.0
		var avail_nw: float = size.x - tx - 10.0

		if kind == &"component":
			# Top-left 40x40 animated component sprite centered at (30, 30)
			if _comp_tex != null:
				var dst_sz: float = 40.0
				var dst_p: Vector2 = Vector2(10.0, 10.0)
				if _comp_frames > 1:
					var fi: int = int(floorf(_anim_t)) % maxi(_comp_frames, 1)
					draw_texture_rect_region(_comp_tex, Rect2(dst_p, Vector2(dst_sz, dst_sz)), Rect2(float(fi) * _comp_fw, 0.0, _comp_fw, _comp_fh))
				else:
					draw_texture_rect(_comp_tex, Rect2(dst_p, Vector2(dst_sz, dst_sz)), false)
			else:
				GamePDA.draw_component_pixel_icon(self, Vector2(30.0, 30.0), int(_quote.get("icon", 0)), acc, COL_HIGHLIGHT)

			GamePDA.draw_sleek_px_text(self, Vector2(tx, 9.0), sym, COL_HIGHLIGHT if hi else COL_TEXT_NORMAL, 1, 1)

			var cat_id: StringName = _quote.get("category", &"refined") as StringName
			var cat_s: String = "PASSIVE" if cat_id == &"passive" else ("UTILITY" if cat_id == &"utility" else "REFINED")
			var cw: float = GamePDA.measure_px_text(cat_s, 1)
			GamePDA.draw_px_text(self, Vector2(size.x - 10.0 - cw, 11.0), cat_s, COL_TEXT_DIM, 1)

			var disp_c: String = nm
			while disp_c.length() > 4 and GamePDA.measure_px_text(disp_c, 1) > avail_nw:
				disp_c = disp_c.substr(0, disp_c.length() - 1)
			GamePDA.draw_px_text(self, Vector2(tx, 22.0), disp_c, COL_TEXT_DIM if not hi else COL_TEXT_NORMAL, 1)

			GamePDA.draw_px_text(self, Vector2(tx, 34.0), "%dC" % buy_p, COL_HIGHLIGHT if hi else COL_TEXT_NORMAL, 2)
			draw_rect(Rect2(size.x - 14.0, 37.0, 4.0, 4.0), COL_HIGHLIGHT if hi else acc, true)
		else:
			var pct_delta: int = int(_quote.get("pct_delta", 0))
			var line_col: Color = COL_BULL if pct_delta > 1 else (COL_BEAR if pct_delta < -1 else COL_FLAT)

			GamePDA.draw_sleek_px_text(self, Vector2(tx, 9.0), sym, COL_HIGHLIGHT if hi else COL_TEXT_NORMAL, 1, 1)

			var delta_str: String = ("+%d%%" % pct_delta) if pct_delta > 0 else ("%d%%" % pct_delta)
			var dw: float = GamePDA.measure_px_text(delta_str, 1)
			GamePDA.draw_px_text(self, Vector2(size.x - 10.0 - dw, 11.0), delta_str, line_col, 1)

			var disp_r: String = nm
			while disp_r.length() > 4 and GamePDA.measure_px_text(disp_r, 1) > avail_nw:
				disp_r = disp_r.substr(0, disp_r.length() - 1)
			GamePDA.draw_px_text(self, Vector2(tx, 22.0), disp_r, COL_TEXT_DIM if not hi else COL_TEXT_NORMAL, 1)

			GamePDA.draw_px_text(self, Vector2(tx, 34.0), "%dC" % buy_p, COL_HIGHLIGHT if hi else COL_TEXT_NORMAL, 2)

		# ---- SHARED BOTTOM RECESSED BOX (x = 10..W-10, y = 58..H-10 -> 216x78) ----
		var gx: float = 10.0
		var gy: float = 58.0
		var gw: float = size.x - 20.0
		var gh: float = maxf(size.y - gy - 10.0, 48.0)
		draw_rect(Rect2(gx, gy, gw, gh), Color(0.020, 0.036, 0.068, 0.90), true)
		draw_rect(Rect2(gx, gy, gw, gh), COL_STEEL_DIM, false, 1.0)

		if kind == &"component":
			var lx: float = gx + 8.0
			var rx: float = gx + gw - 8.0

			# Row 1: BASE MAT ....... [hovering 3D resource chunks on right]
			var r1_y: float = gy + 18.0
			var bm_lbl: String = "BASE MAT"
			GamePDA.draw_px_text(self, Vector2(lx, r1_y), bm_lbl, COL_TEXT_DIM, 1)
			var bm_w: float = GamePDA.measure_px_text(bm_lbl, 1)
			var chunks_span: float = float(_recipe_polys.size()) * 22.0 + 4.0
			GamePDA.draw_dotted_leader(self, lx + bm_w + 5.0, rx - chunks_span, r1_y + 4.0, COL_TEXT_MUTED)

			# Subtle row divider
			var mid_y: float = gy + 41.0
			draw_line(Vector2(gx + 6.0, mid_y), Vector2(gx + gw - 6.0, mid_y), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.55), 1.0, false)

			# Row 2: CRAFTED AT ....... FORGE / SIPHON / SCIENCE STN
			var r2_y: float = gy + 54.0
			var ca_lbl: String = "CRAFTED AT"
			var station_str: String = str(_quote.get("crafted_at", "FORGE"))
			GamePDA.draw_px_text(self, Vector2(lx, r2_y), ca_lbl, COL_TEXT_DIM, 1)
			var ca_w: float = GamePDA.measure_px_text(ca_lbl, 1)
			var st_w: float = GamePDA.measure_px_text(station_str, 1)
			GamePDA.draw_dotted_leader(self, lx + ca_w + 5.0, rx - st_w - 5.0, r2_y + 4.0, COL_TEXT_MUTED)
			GamePDA.draw_px_text(self, Vector2(rx - st_w, r2_y), station_str, COL_HIGHLIGHT if hi else COL_TEXT_NORMAL, 1)
			return

		# Resource sparkline graph inside the shared recessed box
		var pct_d: int = int(_quote.get("pct_delta", 0))
		var g_line_col: Color = COL_BULL if pct_d > 1 else (COL_BEAR if pct_d < -1 else COL_FLAT)

		for h_i: int in range(1, 3):
			var ly: float = gy + floorf(gh * (float(h_i) / 3.0))
			draw_line(Vector2(gx + 1.0, ly), Vector2(gx + gw - 1.0, ly), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.35), 1.0, false)
		for v_i: int in range(1, 4):
			var vx: float = gx + floorf(gw * (float(v_i) / 4.0))
			draw_line(Vector2(vx, gy + 1.0), Vector2(vx, gy + gh - 1.0), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.25), 1.0, false)

		var hist_v: Variant = _quote.get("history", PackedFloat32Array())
		var hist: PackedFloat32Array = hist_v as PackedFloat32Array if hist_v is PackedFloat32Array else PackedFloat32Array()
		if hist.size() >= 2:
			var lo_v: float = hist[0]
			var hi_v: float = hist[0]
			for val: float in hist:
				lo_v = minf(lo_v, val)
				hi_v = maxf(hi_v, val)
			var span: float = maxf(hi_v - lo_v, 1.0)
			var pad_t: float = 9.0
			var pad_b: float = 9.0
			var plot_h: float = gh - pad_t - pad_b

			var open_y: float = gy + pad_t + plot_h * (1.0 - (hist[0] - lo_v) / span)
			var dx_ref: float = gx + 3.0
			while dx_ref < gx + gw - 4.0:
				draw_line(Vector2(dx_ref, open_y), Vector2(minf(dx_ref + 3.0, gx + gw - 3.0), open_y), Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.45), 1.0, false)
				dx_ref += 6.0

			var graph_pts: PackedVector2Array = PackedVector2Array()
			var fill_pts: PackedVector2Array = PackedVector2Array()
			var count: int = hist.size()
			var inner_x0: float = gx + 4.0
			var inner_w: float = gw - 8.0
			fill_pts.append(Vector2(inner_x0, gy + gh - 2.0))
			for idx: int in range(count):
				var u: float = float(idx) / float(count - 1)
				var px: float = inner_x0 + u * inner_w
				var norm_y: float = (hist[idx] - lo_v) / span
				var py: float = gy + pad_t + plot_h * (1.0 - norm_y)
				var pt: Vector2 = Vector2(px, py)
				graph_pts.append(pt)
				fill_pts.append(pt)
			fill_pts.append(Vector2(inner_x0 + inner_w, gy + gh - 2.0))

			var draw_col: Color = g_line_col.lerp(COL_HIGHLIGHT, 0.25) if hi else g_line_col
			draw_colored_polygon(fill_pts, Color(draw_col.r, draw_col.g, draw_col.b, 0.14 if not hi else 0.22))
			draw_polyline(graph_pts, draw_col, 2.0, true)

			var last_pt: Vector2 = graph_pts[graph_pts.size() - 1]
			draw_rect(Rect2(last_pt - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), COL_HIGHLIGHT, true)


# ==============================================================================
# TRANSACTION SELECTED ITEM VISUAL + TEXT PREVIEW (LEFT SIDE OF TERMINAL)
# Restores the clean v27 visual & text display for the currently selected slot!
# ==============================================================================
class TransactionItemPreview extends Control:
	static var _shared_chunk_shader: Shader = null

	var _entry: Dictionary = {}
	var _mode: StringName = &"buy"
	var _chunk_poly: Polygon2D = null
	var _chunk_mat: ShaderMaterial = null
	var _item_tex: Texture2D = null
	var _tex_frames: int = 1
	var _tex_fw: float = 40.0
	var _tex_fh: float = 40.0
	var _anim_t: float = 0.0

	func _init() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(180.0, 96.0)
		clip_contents = true

		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader
		var vis_rad: float = 20.0
		var render_rad: float = vis_rad * 2.0
		var half: float = render_rad + 4.0
		_chunk_poly = Polygon2D.new()
		_chunk_poly.antialiased = false
		_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_chunk_poly.color = Color.WHITE
		_chunk_poly.scale = Vector2(0.5, 0.5)
		_chunk_poly.visible = false
		_chunk_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _shared_chunk_shader != null:
			_chunk_mat = ShaderMaterial.new()
			_chunk_mat.shader = _shared_chunk_shader
			_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)
			_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
			_chunk_mat.set_shader_parameter(&"spin_speed", 0.45)
			_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
			_chunk_mat.set_shader_parameter(&"is_targeted", false)
			_chunk_poly.material = _chunk_mat
		add_child(_chunk_poly)

		resized.connect(_sync_pos)
		call_deferred(&"_sync_pos")

	func set_entry(data: Dictionary, mode: StringName) -> void:
		_entry = data.duplicate()
		_mode = mode
		_item_tex = null
		_tex_frames = 1
		if _chunk_poly != null:
			_chunk_poly.visible = false

		if not _entry.is_empty():
			var kind: StringName = _entry.get("kind", &"resource") as StringName
			if kind == &"resource":
				if _chunk_poly != null and _chunk_mat != null:
					var rid: StringName = _entry.get("id", &"ferrum") as StringName
					_chunk_mat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(rid, 1)))
					_chunk_mat.set_shader_parameter(&"seed", float(rid.hash() % 97) * 0.37 + 1.5)
					_chunk_poly.visible = true
			elif kind == &"weapon" or kind == &"ammo" or kind == &"component":
				var tpath: String = str(_entry.get("tex", ""))
				if tpath != "" and ResourceLoader.exists(tpath):
					_item_tex = load(tpath) as Texture2D
					if _item_tex != null:
						var tw: float = float(_item_tex.get_width())
						var th: float = float(_item_tex.get_height())
						if th > 0.0 and tw >= th * 2.0 and is_zero_approx(fmod(tw, th)):
							_tex_frames = int(roundf(tw / th))
							_tex_fw = th
							_tex_fh = th
						else:
							_tex_fw = tw
							_tex_fh = th
		_sync_pos()
		queue_redraw()

	func _sync_pos() -> void:
		if _chunk_poly != null:
			_chunk_poly.position = Vector2(34.0, floorf(size.y * 0.5))
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or _item_tex == null or _tex_frames <= 1:
			return
		_anim_t += delta * 6.5
		queue_redraw()

	func _draw() -> void:
		var cy: float = floorf(size.y * 0.5)
		if _entry.is_empty():
			GamePDA.draw_px_text(self, Vector2(6.0, cy - 9.0), "NO ITEM STAGED", COL_TEXT_NORMAL, 1)
			GamePDA.draw_px_text(self, Vector2(6.0, cy + 4.0), "CLICK MARKET OR CARGO", COL_TEXT_DIM, 1)
			return

		var kind: StringName = _entry.get("kind", &"resource") as StringName
		var nm: String = str(_entry.get("name", "ITEM"))
		var sym: String = str(_entry.get("sym", ""))
		var qty: int = int(_entry.get("qty", 1))
		var owned_amt: int = int(_entry.get("owned", 0))
		var unit_p: int = int(_entry.get("buy_price", 0)) if _mode == &"buy" else int(_entry.get("sell_price", 0))
		var acc: Color = _entry.get("accent", COL_STEEL_HI) as Color

		# Left visual specimen (3D chunk renders via Polygon2D for resources)
		var icon_c: Vector2 = Vector2(34.0, cy)
		if _item_tex != null:
			var fi: int = int(floorf(_anim_t)) % maxi(_tex_frames, 1)
			var dst_sz: float = 56.0 if (kind == &"weapon" or kind == &"component") else (48.0 if _tex_frames > 1 else 32.0)
			if _tex_frames > 1:
				draw_texture_rect_region(_item_tex, Rect2(icon_c - Vector2(dst_sz * 0.5, dst_sz * 0.5), Vector2(dst_sz, dst_sz)), Rect2(float(fi) * _tex_fw, 0.0, _tex_fw, _tex_fh))
			else:
				draw_texture_rect(_item_tex, Rect2(icon_c - Vector2(dst_sz * 0.5, dst_sz * 0.5), Vector2(dst_sz, dst_sz)), false)
		elif kind == &"component":
			GamePDA.draw_component_pixel_icon(self, icon_c, int(_entry.get("icon", 0)), acc, COL_HIGHLIGHT)

		# Right text block (matching v27's crisp preview typography!)
		var tx: float = 70.0
		var avail_w: float = maxf(size.x - tx - 4.0, 48.0)
		var title_s: String = ("%s (%s)" % [nm, sym.to_upper()]) if (sym != "" and sym.to_upper() != nm) else nm
		var title_sc: int = 2 if GamePDA.measure_px_text(title_s, 2) <= avail_w else 1
		while title_s.length() > 4 and GamePDA.measure_px_text(title_s, title_sc) > avail_w:
			title_s = title_s.substr(0, title_s.length() - 1)
		var ty0: float = floorf(cy - 22.0)
		GamePDA.draw_px_text(self, Vector2(tx, ty0), title_s, COL_HIGHLIGHT, title_sc)

		var cat_lbl: String = "RESOURCE" if kind == &"resource" else ("COMPONENT" if kind == &"component" else ("WEAPON" if kind == &"weapon" else "AMMO PACK"))
		GamePDA.draw_px_text(self, Vector2(tx, ty0 + 18.0), "%s // UNIT: %dC" % [cat_lbl, unit_p], COL_TEXT_NORMAL, 1)
		GamePDA.draw_px_text(self, Vector2(tx, ty0 + 30.0), "IN HOLD: %d // SUB: %dC" % [owned_amt, unit_p * qty], COL_TEXT_DIM, 1)


# ==============================================================================
# SQUARE CARGO-STYLE TRANSACTION SLOT (68x68 EXACT SQUARE ABOVE QTY BUTTONS)
# Matches CargoModuleSlot & ResourceCard geometry, 8.0 corner radius, 2px border!
# ==============================================================================
class TransactionCartSlot extends Control:
	signal slot_selected(idx: int)
	signal slot_removed(idx: int)

	static var _shared_chunk_shader: Shader = null

	const SLOT_DIM: float = 68.0

	var slot_idx: int = 0
	var _entry: Dictionary = {}
	var _mode: StringName = &"buy"
	var _selected: bool = false
	var _hovered: bool = false

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _chunk_poly: Polygon2D = null
	var _chunk_mat: ShaderMaterial = null
	var _item_tex: Texture2D = null
	var _tex_frames: int = 1
	var _tex_fw: float = 40.0
	var _tex_fh: float = 40.0
	var _anim_t: float = 0.0

	func _init(p_idx: int, panel_shader: Shader = null) -> void:
		slot_idx = p_idx
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(SLOT_DIM, SLOT_DIM)
		size = custom_minimum_size
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clip_contents = true

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		_bg.size = size
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"panel_size", size)
			_mat.set_shader_parameter(&"corner_radius", 8.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_mat.set_shader_parameter(&"fill_color", Color("#060c18d8"))
			_mat.set_shader_parameter(&"border_color", COL_STEEL_DIM)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader
		var vis_rad: float = 15.0
		var render_rad: float = vis_rad * 2.0
		var half: float = render_rad + 4.0
		_chunk_poly = Polygon2D.new()
		_chunk_poly.antialiased = false
		_chunk_poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_chunk_poly.color = Color.WHITE
		_chunk_poly.position = size * 0.5
		_chunk_poly.scale = Vector2(0.5, 0.5)
		_chunk_poly.show_behind_parent = true
		_chunk_poly.visible = false
		_chunk_poly.polygon = PackedVector2Array([
			Vector2(-half, -half), Vector2(half, -half),
			Vector2(half, half), Vector2(-half, half),
		])
		if _shared_chunk_shader != null:
			_chunk_mat = ShaderMaterial.new()
			_chunk_mat.shader = _shared_chunk_shader
			_chunk_mat.set_shader_parameter(&"chunk_radius", render_rad)
			_chunk_mat.set_shader_parameter(&"art_pixel_world", 1.0)
			_chunk_mat.set_shader_parameter(&"spin_speed", 0.42)
			_chunk_mat.set_shader_parameter(&"sheen_speed", 0.90)
			_chunk_mat.set_shader_parameter(&"is_targeted", false)
			_chunk_poly.material = _chunk_mat
		add_child(_chunk_poly)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())
		resized.connect(_sync_layout)
		call_deferred(&"_sync_layout")

	func set_entry(data: Dictionary, mode: StringName) -> void:
		_entry = data.duplicate()
		_mode = mode
		_item_tex = null
		_tex_frames = 1
		if _chunk_poly != null:
			_chunk_poly.visible = false

		if not _entry.is_empty():
			var kind: StringName = _entry.get("kind", &"resource") as StringName
			if kind == &"resource":
				if _chunk_poly != null and _chunk_mat != null:
					var rid: StringName = _entry.get("id", &"ferrum") as StringName
					_chunk_mat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(rid, 1)))
					_chunk_mat.set_shader_parameter(&"seed", float(slot_idx) * 11.7 + 3.1)
					_chunk_poly.visible = true
			elif kind == &"weapon" or kind == &"ammo" or kind == &"component":
				var tpath: String = str(_entry.get("tex", ""))
				if tpath != "" and ResourceLoader.exists(tpath):
					_item_tex = load(tpath) as Texture2D
					if _item_tex != null:
						var tw: float = float(_item_tex.get_width())
						var th: float = float(_item_tex.get_height())
						if th > 0.0 and tw >= th * 2.0 and is_zero_approx(fmod(tw, th)):
							_tex_frames = int(roundf(tw / th))
							_tex_fw = th
							_tex_fh = th
						else:
							_tex_fw = tw
							_tex_fh = th
		_sync_layout()
		_refresh_border()

	func set_selected(sel: bool) -> void:
		_selected = sel
		_refresh_border()

	func _sync_layout() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		if _chunk_poly != null:
			_chunk_poly.position = size * 0.5
		queue_redraw()

	func _refresh_border() -> void:
		if _mat != null:
			var bcol: Color = COL_HIGHLIGHT if (_selected or _hovered) else (COL_STEEL_MUTED if not _entry.is_empty() else COL_STEEL_DIM)
			var fcol: Color = Color("#11223be8") if (_selected or _hovered) else Color("#060c18d8")
			_mat.set_shader_parameter(&"border_color", bcol)
			_mat.set_shader_parameter(&"fill_color", fcol)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_LEFT:
					slot_selected.emit(slot_idx)
					accept_event()
				elif mb.button_index == MOUSE_BUTTON_RIGHT and not _entry.is_empty():
					slot_removed.emit(slot_idx)
					accept_event()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or _item_tex == null or _tex_frames <= 1:
			return
		_anim_t += delta * (9.0 if (_selected or _hovered) else 4.5)
		queue_redraw()

	func _draw() -> void:
		var pad: float = 8.0
		if _entry.is_empty():
			GamePDA.draw_px_text(self, Vector2(pad, pad), "%02d" % (slot_idx + 1), COL_TEXT_MUTED, 1)
			return

		var hi: bool = _selected or _hovered
		var kind: StringName = _entry.get("kind", &"resource") as StringName
		var sym: String = str(_entry.get("sym", str(_entry.get("id", "ITM")))).substr(0, 5)
		var qty: int = int(_entry.get("qty", 1))
		var acc: Color = _entry.get("accent", COL_STEEL_HI) as Color

		# Center specimen (identical visual language to CargoModuleSlot & ResourceCard)
		var center: Vector2 = size * 0.5
		if _item_tex != null:
			var fi: int = int(floorf(_anim_t)) % maxi(_tex_frames, 1)
			var dst_sz: float = 40.0 if (kind == &"weapon" or kind == &"component") else 34.0
			if _tex_frames > 1:
				draw_texture_rect_region(_item_tex, Rect2(center - Vector2(dst_sz * 0.5, dst_sz * 0.5), Vector2(dst_sz, dst_sz)), Rect2(float(fi) * _tex_fw, 0.0, _tex_fw, _tex_fh))
			else:
				draw_texture_rect(_item_tex, Rect2(center - Vector2(dst_sz * 0.5, dst_sz * 0.5), Vector2(dst_sz, dst_sz)), false)
		elif kind == &"component":
			GamePDA.draw_component_pixel_icon(self, center, int(_entry.get("icon", 0)), acc, COL_HIGHLIGHT)

		# Top-Left: Symbol/Tag cleanly padded from border (exact ResourceCard style!)
		var sym_col: Color = COL_HIGHLIGHT if hi else COL_TEXT_NORMAL
		if kind == &"resource":
			GamePDA.draw_sleek_px_text(self, Vector2(pad, pad), sym, sym_col, 1, 1)
		else:
			GamePDA.draw_px_text(self, Vector2(pad, pad), sym, sym_col, 1)

		# Bottom-Right: Greyed-out quantity count (exact ResourceCard style!)
		var qty_s: String = "x%d" % qty
		var qw: float = GamePDA.measure_px_text(qty_s, 1)
		GamePDA.draw_px_text(self, Vector2(size.x - pad - qw, size.y - pad - 5.0), qty_s, COL_TEXT_NORMAL if hi else COL_TEXT_DIM, 1)


# ==============================================================================
# SHOP TRANSACTION TERMINAL (LEFT SIDE OF TRANSACTION WINDOW)
# - Left half: Selected item visual + text preview (restored from v27!)
# - Right half: 3 square cargo-style staging slots (68x68) directly above the
#   quantity stepper buttons ([-5] [-1] QTY [+1] [+5] [RMV])!
# ==============================================================================
class ShopTransactionTerminal extends Control:
	signal batch_confirmed(mode: StringName, entries: Array[Dictionary])

	const MAX_SLOTS: int = 3

	var _mode: StringName = &"buy"
	var _slots: Array[Dictionary] = [{}, {}, {}]
	var _selected_idx: int = 0

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _preview: TransactionItemPreview = null
	var _slot_nodes: Array[TransactionCartSlot] = []
	var _btn_buy: PixelButton = null
	var _btn_sell: PixelButton = null
	var _btn_clear: PixelButton = null
	var _btn_m5: PixelButton = null
	var _btn_m1: PixelButton = null
	var _btn_p1: PixelButton = null
	var _btn_p5: PixelButton = null
	var _btn_rmv: PixelButton = null
	var _btn_confirm: PixelButton = null
	var _lbl_qty: PixelLabel = null
	var _lbl_total: PixelLabel = null

	func _init(panel_shader: Shader = null) -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		custom_minimum_size = Vector2(360.0, 198.0)

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", Color("#070d1ae8"))
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		var margin: MarginContainer = MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_bottom", 10)
		add_child(margin)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		margin.add_child(vb)

		# 1. Top Bar: [BUY] [SELL] + spacer + [CLR]
		var top_hb: HBoxContainer = HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 6)
		vb.add_child(top_hb)

		_btn_buy = PixelButton.new("BUY", panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
		_btn_buy.pressed.connect(func() -> void: set_trade_mode(&"buy"))
		top_hb.add_child(_btn_buy)

		_btn_sell = PixelButton.new("SELL", panel_shader, COL_STEEL, COL_HIGHLIGHT, 1)
		_btn_sell.pressed.connect(func() -> void: set_trade_mode(&"sell"))
		top_hb.add_child(_btn_sell)

		var top_sp: Control = Control.new()
		top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_hb.add_child(top_sp)

		_btn_clear = PixelButton.new("CLR", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_clear.pressed.connect(clear_all_slots)
		top_hb.add_child(_btn_clear)

		# 2. Middle Split:
		#    LEFT  = Visual & Text preview of the selected staged item (v27 style!)
		#    RIGHT = 3 square cargo-style slots (68x68) directly above quantity buttons!
		var mid_hb: HBoxContainer = HBoxContainer.new()
		mid_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		mid_hb.add_theme_constant_override("separation", 10)
		vb.add_child(mid_hb)

		_preview = TransactionItemPreview.new()
		_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		mid_hb.add_child(_preview)

		var vdiv: ColorRect = ColorRect.new()
		vdiv.custom_minimum_size = Vector2(1.0, 0.0)
		vdiv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vdiv.color = COL_STEEL_DIM
		mid_hb.add_child(vdiv)

		var right_vb: VBoxContainer = VBoxContainer.new()
		right_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		right_vb.add_theme_constant_override("separation", 8)
		mid_hb.add_child(right_vb)

		# 3 exact square slots like cargo slots (68x68 each, 6px gap -> 216px wide)
		var slots_hb: HBoxContainer = HBoxContainer.new()
		slots_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		slots_hb.add_theme_constant_override("separation", 6)
		right_vb.add_child(slots_hb)

		for i: int in range(MAX_SLOTS):
			var cs: TransactionCartSlot = TransactionCartSlot.new(i, panel_shader)
			cs.slot_selected.connect(_on_slot_selected)
			cs.slot_removed.connect(_on_slot_removed)
			slots_hb.add_child(cs)
			_slot_nodes.append(cs)

		# Quantity stepper row directly underneath the 3 square slots (216px wide!)
		var qty_hb: HBoxContainer = HBoxContainer.new()
		qty_hb.custom_minimum_size = Vector2(216.0, 24.0)
		qty_hb.add_theme_constant_override("separation", 4)
		right_vb.add_child(qty_hb)

		_btn_m5 = PixelButton.new("-5", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_m5.custom_minimum_size = Vector2(30.0, 24.0)
		_btn_m5.pressed.connect(func() -> void: _adjust_selected_qty(-5))
		qty_hb.add_child(_btn_m5)

		_btn_m1 = PixelButton.new("-1", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_m1.custom_minimum_size = Vector2(30.0, 24.0)
		_btn_m1.pressed.connect(func() -> void: _adjust_selected_qty(-1))
		qty_hb.add_child(_btn_m1)

		_lbl_qty = PixelLabel.new("--", COL_HIGHLIGHT, 1, false, true)
		_lbl_qty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qty_hb.add_child(_lbl_qty)

		_btn_p1 = PixelButton.new("+1", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_p1.custom_minimum_size = Vector2(30.0, 24.0)
		_btn_p1.pressed.connect(func() -> void: _adjust_selected_qty(1))
		qty_hb.add_child(_btn_p1)

		_btn_p5 = PixelButton.new("+5", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_p5.custom_minimum_size = Vector2(30.0, 24.0)
		_btn_p5.pressed.connect(func() -> void: _adjust_selected_qty(5))
		qty_hb.add_child(_btn_p5)

		_btn_rmv = PixelButton.new("RMV", panel_shader, COL_STEEL_DIM, COL_HIGHLIGHT, 1)
		_btn_rmv.custom_minimum_size = Vector2(34.0, 24.0)
		_btn_rmv.pressed.connect(func() -> void: _on_slot_removed(_selected_idx))
		qty_hb.add_child(_btn_rmv)

		# 3. Bottom Checkout Bar (Combined Total across all 3 slots + Confirm!)
		var bot_hb: HBoxContainer = HBoxContainer.new()
		bot_hb.add_theme_constant_override("separation", 8)
		vb.add_child(bot_hb)

		_lbl_total = PixelLabel.new("TOTAL: 0C", COL_HIGHLIGHT, 2)
		_lbl_total.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bot_hb.add_child(_lbl_total)

		_btn_confirm = PixelButton.new("CONFIRM BUY", panel_shader, COL_STEEL_MUTED, COL_HIGHLIGHT, 1)
		_btn_confirm.pressed.connect(_on_confirm_pressed)
		bot_hb.add_child(_btn_confirm)

		set_trade_mode(&"buy")
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func get_selected_item_id() -> StringName:
		if _selected_idx >= 0 and _selected_idx < _slots.size() and not _slots[_selected_idx].is_empty():
			return _slots[_selected_idx].get("id", &"") as StringName
		return &""

	func set_trade_mode(m: StringName) -> void:
		if _mode != m:
			_mode = m
			_slots = [{}, {}, {}]
			_selected_idx = 0
		if _btn_buy != null:
			_btn_buy.set_active(_mode == &"buy")
		if _btn_sell != null:
			_btn_sell.set_active(_mode == &"sell")
		if _btn_confirm != null:
			_btn_confirm.set_text("CONFIRM BUY" if _mode == &"buy" else "CONFIRM SELL")
		_refresh_all()

	func add_or_increment_item(item_data: Dictionary, mode: StringName, owned_amt: int) -> bool:
		if _mode != mode:
			set_trade_mode(mode)
		var iid: StringName = item_data.get("id", &"") as StringName
		var ikind: StringName = item_data.get("kind", &"resource") as StringName
		var max_q: int = _compute_slot_cap(item_data, mode, owned_amt)
		if mode == &"sell" and owned_amt <= 0:
			return false

		for i: int in range(MAX_SLOTS):
			if not _slots[i].is_empty() and (_slots[i].get("id", &"") as StringName) == iid and (_slots[i].get("kind", &"") as StringName) == ikind:
				_slots[i]["owned"] = owned_amt
				_slots[i]["max_qty"] = max_q
				_slots[i]["qty"] = clampi(int(_slots[i].get("qty", 1)) + 1, 1, max_q)
				_selected_idx = i
				_refresh_all()
				return true

		for i: int in range(MAX_SLOTS):
			if _slots[i].is_empty():
				var entry: Dictionary = item_data.duplicate()
				entry["qty"] = 1
				entry["owned"] = owned_amt
				entry["max_qty"] = max_q
				_slots[i] = entry
				_selected_idx = i
				_refresh_all()
				return true

		return false

	func sync_market_quotes(quotes: Dictionary, owned_getter: Callable) -> void:
		for i: int in range(MAX_SLOTS):
			if _slots[i].is_empty():
				continue
			var iid: StringName = _slots[i].get("id", &"") as StringName
			var ikind: StringName = _slots[i].get("kind", &"resource") as StringName
			if quotes.has(iid):
				var q: Dictionary = quotes[iid] as Dictionary
				_slots[i]["buy_price"] = int(q.get("buy_price", _slots[i].get("buy_price", 0)))
				_slots[i]["sell_price"] = int(q.get("sell_price", _slots[i].get("sell_price", 0)))
			var owned: int = int(owned_getter.call(iid, ikind))
			_slots[i]["owned"] = owned
			_slots[i]["max_qty"] = _compute_slot_cap(_slots[i], _mode, owned)
			if _mode == &"sell" and owned <= 0:
				_slots[i] = {}
			elif not _slots[i].is_empty():
				_slots[i]["qty"] = clampi(int(_slots[i].get("qty", 1)), 1, maxi(int(_slots[i]["max_qty"]), 1))
		_refresh_all()

	func refresh_owned_counts(owned_getter: Callable) -> void:
		for i: int in range(MAX_SLOTS):
			if _slots[i].is_empty():
				continue
			var iid: StringName = _slots[i].get("id", &"") as StringName
			var ikind: StringName = _slots[i].get("kind", &"resource") as StringName
			var owned: int = int(owned_getter.call(iid, ikind))
			_slots[i]["owned"] = owned
			_slots[i]["max_qty"] = _compute_slot_cap(_slots[i], _mode, owned)
			if _mode == &"sell" and owned <= 0:
				_slots[i] = {}
			elif not _slots[i].is_empty():
				_slots[i]["qty"] = clampi(int(_slots[i].get("qty", 1)), 1, maxi(int(_slots[i]["max_qty"]), 1))
		_refresh_all()

	func clear_all_slots() -> void:
		_slots = [{}, {}, {}]
		_selected_idx = 0
		_refresh_all()

	func _compute_slot_cap(data: Dictionary, mode: StringName, owned_amt: int) -> int:
		if mode == &"sell":
			return maxi(owned_amt, 1)
		var kind: StringName = data.get("kind", &"resource") as StringName
		if kind == &"weapon":
			return 1
		if data.has("max_qty"):
			return maxi(int(data["max_qty"]), 1)
		return 20

	func _on_slot_selected(idx: int) -> void:
		_selected_idx = clampi(idx, 0, MAX_SLOTS - 1)
		_refresh_all()

	func _on_slot_removed(idx: int) -> void:
		if idx < 0 or idx >= MAX_SLOTS:
			return
		_slots[idx] = {}
		for i: int in range(MAX_SLOTS):
			if not _slots[i].is_empty():
				_selected_idx = i
				break
		_refresh_all()

	func _adjust_selected_qty(delta: int) -> void:
		if _selected_idx < 0 or _selected_idx >= MAX_SLOTS or _slots[_selected_idx].is_empty():
			return
		var hi_cap: int = maxi(int(_slots[_selected_idx].get("max_qty", 20)), 1)
		var next_q: int = int(_slots[_selected_idx].get("qty", 1)) + delta
		if next_q <= 0:
			_on_slot_removed(_selected_idx)
			return
		_slots[_selected_idx]["qty"] = clampi(next_q, 1, hi_cap)
		_refresh_all()

	func _on_confirm_pressed() -> void:
		var batch: Array[Dictionary] = []
		for s: Dictionary in _slots:
			if not s.is_empty():
				batch.append(s.duplicate())
		batch_confirmed.emit(_mode, batch)

	func _refresh_all() -> void:
		var total_c: int = 0
		for i: int in range(MAX_SLOTS):
			if i < _slot_nodes.size():
				_slot_nodes[i].set_entry(_slots[i], _mode)
				_slot_nodes[i].set_selected(i == _selected_idx)
			if not _slots[i].is_empty():
				var up: int = int(_slots[i].get("buy_price", 0)) if _mode == &"buy" else int(_slots[i].get("sell_price", 0))
				total_c += up * int(_slots[i].get("qty", 1))

		var sel: Dictionary = _slots[_selected_idx] if (_selected_idx >= 0 and _selected_idx < MAX_SLOTS) else {}
		if _preview != null:
			_preview.set_entry(sel, _mode)

		if _lbl_qty != null:
			if sel.is_empty():
				_lbl_qty.set_text("--")
			else:
				_lbl_qty.set_text("x%d" % int(sel.get("qty", 1)))

		if _lbl_total != null:
			var sign_s: String = "-" if _mode == &"buy" else "+"
			_lbl_total.set_text("TOTAL: %s%dC" % [sign_s, total_c] if total_c > 0 else "TOTAL: 0C")

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)


# ==============================================================================
# VERTICAL TIER SEPARATOR BADGE INSIDE HORIZONTAL GUNS & STATIONS SHELVES
# ==============================================================================
class ShopTierBadge extends Control:
	var _label: String = "TIER I"
	var _locked: bool = false
	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null

	func _init(lbl: String, is_locked: bool, panel_shader: Shader = null, min_height: float = 116.0) -> void:
		_label = lbl
		_locked = is_locked
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(62.0, min_height)

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 9.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 0.0)
			_mat.set_shader_parameter(&"fill_color", Color("#081020e0"))
			_mat.set_shader_parameter(&"border_color", COL_STEEL_DIM if _locked else COL_STEEL)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		queue_redraw()

	func _draw() -> void:
		var parts: PackedStringArray = _label.split(" ")
		var t_col: Color = COL_TEXT_MUTED if _locked else COL_TEXT_NORMAL

		# Pick scale=2 if every line fits cleanly inside badge width (e.g. TIER I / TIER II), else scale=1 (REFINED / UTILITY / PASSIVE)
		var px_sc: int = 2
		for p: String in parts:
			if GamePDA.measure_px_text(p, 2) > size.x - 10.0:
				px_sc = 1
				break

		var line_h: float = float(5 * px_sc)
		var line_gap: float = 6.0 if px_sc == 2 else 4.0
		var block_h: float = float(parts.size()) * line_h + float(maxi(parts.size() - 1, 0)) * line_gap
		var total_h: float = block_h + (28.0 if _locked else 0.0)
		var y0: float = floorf((size.y - total_h) * 0.5)

		# Subtle framing hairlines above & below label inside tall 2-row badges
		if size.y >= 150.0:
			var tick_c: Color = Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.70)
			draw_line(Vector2(14.0, 14.0), Vector2(size.x - 14.0, 14.0), tick_c, 1.0, false)
			draw_line(Vector2(14.0, size.y - 14.0), Vector2(size.x - 14.0, size.y - 14.0), tick_c, 1.0, false)

		for i: int in range(parts.size()):
			var p: String = parts[i]
			var pw: float = GamePDA.measure_px_text(p, px_sc)
			GamePDA.draw_px_text(self, Vector2(floorf((size.x - pw) * 0.5), y0 + float(i) * (line_h + line_gap)), p, t_col, px_sc)

		if _locked:
			GamePDA.draw_pixel_lock(self, Vector2(floorf(size.x * 0.5), y0 + block_h + 16.0), COL_TEXT_DIM, 2.5)


# ==============================================================================
# CUSTOM CONTROL 12: UNIFIED SKELETAL WEAPON CARD (236x146 — SAME AS RESOURCES!)
# - Top Header: 40x40 animated weapon sprite + Tier/EQ + Name + Price
# - Bottom Recessed Box: TYPE / PROJECTILE (live 3D projectile asset) / DMG / MAG
# ==============================================================================
class WeaponShopSlot extends Control:
	signal pressed()

	var _weapon_id: StringName = &"plasma_cannon"
	var _display_name: String = "PLASMA PULSE"
	var _cost: int = 350
	var _tier: int = 1
	var _locked: bool = false
	var _fire_type: String = "PULSE"
	var _dmg_str: String = "24"
	var _mag_str: String = "40/240"
	var _accent: Color = COL_HIGHLIGHT

	var _gun_tex: Texture2D = null
	var _gun_frames: int = 1
	var _gun_fw: float = 40.0
	var _gun_fh: float = 40.0

	var _proj_tex: Texture2D = null
	var _proj_frames: int = 1
	var _proj_fw: float = 32.0
	var _proj_fh: float = 32.0

	var _anim_t: float = 0.0
	var _proj_t: float = 0.0
	var _hovered: bool = false
	var _equipped: bool = false
	var _owned: bool = false

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null

	func _init(
		wid: StringName,
		disp_name: String,
		cost_c: int,
		tier_num: int,
		is_locked: bool,
		fire_type: String,
		dmg_s: String,
		mag_s: String,
		meta: Dictionary,
		panel_shader: Shader = null
	) -> void:
		_weapon_id = wid
		_display_name = disp_name
		_cost = cost_c
		_tier = tier_num
		_locked = is_locked
		_fire_type = fire_type
		_dmg_str = dmg_s
		_mag_str = mag_s
		_accent = meta.get("accent", COL_HIGHLIGHT) as Color
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_ARROW if _locked else Control.CURSOR_POINTING_HAND
		custom_minimum_size = GamePDA.MARKET_CARD_SIZE

		var tpath: String = str(meta.get("tex", ""))
		if ResourceLoader.exists(tpath):
			_gun_tex = load(tpath) as Texture2D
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

		# Load live 3D projectile asset picture for the PROJECTILE row!
		var ammo_type: StringName = meta.get("ammo_type", &"plasma") as StringName
		var ppath: String = str(GamePDA.AMMO_ICON_PATHS.get(ammo_type, ""))
		if ppath == "" or not ResourceLoader.exists(ppath):
			ppath = str(GamePDA.AMMO_ICON_FALLBACK_PATHS.get(ammo_type, ""))
		if ppath != "" and ResourceLoader.exists(ppath):
			_proj_tex = load(ppath) as Texture2D
			if _proj_tex != null:
				var pw: float = float(_proj_tex.get_width())
				var ph: float = float(_proj_tex.get_height())
				if ph > 0.0 and pw >= ph * 2.0 and is_zero_approx(fmod(pw, ph)):
					_proj_frames = int(roundf(pw / ph))
					_proj_fw = ph
					_proj_fh = ph
				else:
					_proj_fw = pw
					_proj_fh = ph

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", Color("#050a14e8") if _locked else COL_PANEL_DEEP)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL_DIM if _locked else COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_owned(is_own: bool) -> void:
		_owned = is_own
		queue_redraw()

	func set_equipped(eq: bool) -> void:
		_equipped = eq
		_refresh_border()

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		queue_redraw()

	func _refresh_border() -> void:
		if _mat == null:
			return
		if _locked:
			_mat.set_shader_parameter(&"border_color", COL_STEEL if _hovered else COL_STEEL_DIM)
		else:
			var hi: bool = _hovered or _equipped
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if hi else COL_STEEL_MUTED)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _process(delta: float) -> void:
		if _locked or not is_visible_in_tree():
			return
		var dirty: bool = false
		if _gun_tex != null and _gun_frames > 1:
			_anim_t += delta * (10.0 if (_hovered or _equipped) else 4.5)
			dirty = true
		if _proj_tex != null and _proj_frames > 1:
			_proj_t += delta * 11.0
			dirty = true
		if dirty:
			queue_redraw()

	func _draw() -> void:
		var hi: bool = (not _locked) and (_hovered or _equipped)

		# ---- TOP SKELETAL HEADER (matches ResourceCard exactly!) ----
		if _gun_tex != null:
			var fi: int = 0 if _locked else (int(floorf(_anim_t)) % maxi(_gun_frames, 1))
			var src_r: Rect2 = Rect2(float(fi) * _gun_fw, 0.0, _gun_fw, _gun_fh)
			var mod_col: Color = Color(0.48, 0.58, 0.68, 0.28) if _locked else Color.WHITE
			draw_texture_rect_region(_gun_tex, Rect2(10.0, 10.0, 40.0, 40.0), src_r, mod_col)

		if _locked:
			GamePDA.draw_pixel_lock(self, Vector2(30.0, 30.0), COL_TEXT_DIM, 2.0)

		var tx: float = 58.0
		var tier_s: String = "TIER II" if _tier == 2 else "TIER I"
		GamePDA.draw_px_text(self, Vector2(tx, 10.0), tier_s, COL_TEXT_MUTED if _locked else COL_TEXT_DIM, 1)

		if _equipped and not _locked:
			var eq_w: float = GamePDA.measure_px_text("EQ", 1)
			GamePDA.draw_px_text(self, Vector2(size.x - 10.0 - eq_w, 10.0), "EQ", COL_HIGHLIGHT, 1)
		elif _locked:
			var lk_w: float = GamePDA.measure_px_text("LOCKED", 1)
			GamePDA.draw_px_text(self, Vector2(size.x - 10.0 - lk_w, 10.0), "LOCKED", COL_TEXT_MUTED, 1)

		var avail_nw: float = size.x - tx - 10.0
		var disp_nm: String = _display_name
		while disp_nm.length() > 4 and GamePDA.measure_px_text(disp_nm, 1) > avail_nw:
			disp_nm = disp_nm.substr(0, disp_nm.length() - 1)
		var name_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		GamePDA.draw_px_text(self, Vector2(tx, 22.0), disp_nm, name_col, 1)

		var price_str: String = "LOCKED" if _locked else ("OWNED" if _owned else ("%dC" % _cost))
		var p_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		GamePDA.draw_px_text(self, Vector2(tx, 34.0), price_str, p_col, 2)
		if not _locked:
			draw_rect(Rect2(size.x - 14.0, 37.0, 4.0, 4.0), COL_HIGHLIGHT if hi else _accent, true)

		# ---- BOTTOM RECESSED INFO BOX (x = 10..W-10, y = 58..H-10 -> 216x78) ----
		var gx: float = 10.0
		var gy: float = 58.0
		var gw: float = size.x - 20.0
		var gh: float = maxf(size.y - gy - 10.0, 48.0)
		draw_rect(Rect2(gx, gy, gw, gh), Color(0.020, 0.036, 0.068, 0.90), true)
		draw_rect(Rect2(gx, gy, gw, gh), COL_STEEL_DIM, false, 1.0)

		var lx: float = gx + 8.0
		var rx: float = gx + gw - 8.0
		var lbl_col: Color = COL_TEXT_MUTED if _locked else COL_TEXT_DIM
		var val_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		var dot_col: Color = Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.45 if _locked else 0.85)

		# Row 1: TYPE ....... PULSE / LASER / AOE
		var y1: float = gy + 8.0
		GamePDA.draw_px_text(self, Vector2(lx, y1), "TYPE", lbl_col, 1)
		var w_type_l: float = GamePDA.measure_px_text("TYPE", 1)
		var w_type_v: float = GamePDA.measure_px_text(_fire_type, 1)
		GamePDA.draw_dotted_leader(self, lx + w_type_l + 5.0, rx - w_type_v - 5.0, y1 + 4.0, dot_col)
		GamePDA.draw_px_text(self, Vector2(rx - w_type_v, y1), _fire_type, val_col, 1)

		# Row 2: PROJECTILE ....... [live 3D projectile asset picture]
		var y2: float = gy + 26.0
		GamePDA.draw_px_text(self, Vector2(lx, y2), "PROJECTILE", lbl_col, 1)
		var w_proj_l: float = GamePDA.measure_px_text("PROJECTILE", 1)
		var icon_sz: float = 18.0
		GamePDA.draw_dotted_leader(self, lx + w_proj_l + 5.0, rx - icon_sz - 5.0, y2 + 4.0, dot_col)
		if _proj_tex != null:
			var p_mod: Color = Color(0.55, 0.64, 0.74, 0.35) if _locked else Color.WHITE
			var p_dst: Rect2 = Rect2(rx - icon_sz, y2 - 6.0, icon_sz, icon_sz)
			if _proj_frames > 1:
				var pfi: int = 0 if _locked else (int(floorf(_proj_t)) % maxi(_proj_frames, 1))
				draw_texture_rect_region(_proj_tex, p_dst, Rect2(float(pfi) * _proj_fw, 0.0, _proj_fw, _proj_fh), p_mod)
			else:
				draw_texture_rect(_proj_tex, p_dst, false, p_mod)

		# Row 3: DMG ....... 24 / 13X3 / 110 / 95 / 115 / 15/T
		var y3: float = gy + 45.0
		GamePDA.draw_px_text(self, Vector2(lx, y3), "DMG", lbl_col, 1)
		var w_dmg_l: float = GamePDA.measure_px_text("DMG", 1)
		var w_dmg_v: float = GamePDA.measure_px_text(_dmg_str, 1)
		GamePDA.draw_dotted_leader(self, lx + w_dmg_l + 5.0, rx - w_dmg_v - 5.0, y3 + 4.0, dot_col)
		GamePDA.draw_px_text(self, Vector2(rx - w_dmg_v, y3), _dmg_str, val_col, 1)

		# Row 4: MAG ....... 40/240 / 60/300 / 10/60
		var y4: float = gy + 63.0
		GamePDA.draw_px_text(self, Vector2(lx, y4), "MAG", lbl_col, 1)
		var w_mag_l: float = GamePDA.measure_px_text("MAG", 1)
		var w_mag_v: float = GamePDA.measure_px_text(_mag_str, 1)
		GamePDA.draw_dotted_leader(self, lx + w_mag_l + 5.0, rx - w_mag_v - 5.0, y4 + 4.0, dot_col)
		GamePDA.draw_px_text(self, Vector2(rx - w_mag_v, y4), _mag_str, val_col, 1)


# ==============================================================================
# CUSTOM CONTROL 13: UNIFIED SKELETAL AMMO CARD (236x146 — SAME AS RESOURCES!)
# - Top Header: 32x32 rotating 3D projectile + Tier/Stock + Name + Price
# - Bottom Recessed Box: BASE RES (floating 3D chunks!) / CRAFTED AT (station)
# ==============================================================================
class AmmoShopSlot extends Control:
	signal pressed()

	static var _shared_chunk_shader: Shader = null

	const COL_CRIT: Color = Color("#f26659ff")

	var _ammo_id: StringName = &"plasma"
	var _label: String = "PLASMA"
	var _pack_size: int = 10
	var _max_stock: int = 40
	var _cur_stock: int = 40
	var _cost: int = 25
	var _accent: Color = COL_HIGHLIGHT
	var _crafted_at: String = "FORGE"
	var _locked: bool = false

	var _ammo_tex: Texture2D = null
	var _ammo_frames: int = 1
	var _ammo_fw: float = 32.0
	var _ammo_fh: float = 32.0
	var _anim_t: float = 0.0
	var _hover_t: float = 0.0
	var _hovered: bool = false

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null
	var _recipe_polys: Array[Polygon2D] = []
	var _recipe_base_pos: Array[Vector2] = []

	func _init(
		aid: StringName,
		lbl: String,
		pack_sz: int,
		max_amt: int,
		cost_c: int,
		acc_col: Color,
		base_res_arr: Array,
		crafted_str: String,
		is_locked: bool = false,
		panel_shader: Shader = null
	) -> void:
		_ammo_id = aid
		_label = lbl
		_pack_size = pack_sz
		_max_stock = maxi(max_amt, 1)
		_cost = cost_c
		_accent = acc_col
		_crafted_at = crafted_str
		_locked = is_locked
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_ARROW if _locked else Control.CURSOR_POINTING_HAND
		custom_minimum_size = GamePDA.MARKET_CARD_SIZE

		var apath: String = str(GamePDA.AMMO_ICON_PATHS.get(aid, ""))
		if apath == "" or not ResourceLoader.exists(apath):
			apath = str(GamePDA.AMMO_ICON_FALLBACK_PATHS.get(aid, ""))
		if apath != "" and ResourceLoader.exists(apath):
			_ammo_tex = load(apath) as Texture2D
			if _ammo_tex != null:
				var aw: float = float(_ammo_tex.get_width())
				var ah: float = float(_ammo_tex.get_height())
				if ah > 0.0 and aw >= ah * 2.0 and is_zero_approx(fmod(aw, ah)):
					_ammo_frames = int(roundf(aw / ah))
					_ammo_fw = ah
					_ammo_fh = ah
				else:
					_ammo_fw = aw
					_ammo_fh = ah

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", Color("#050a14e8") if _locked else COL_PANEL_DEEP)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL_DIM if _locked else COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		# Spawn live floating 3D resource chunks for the BASE RES row!
		if _shared_chunk_shader == null and ResourceLoader.exists(RESOURCE_CHUNK_SHADER_PATH):
			_shared_chunk_shader = load(RESOURCE_CHUNK_SHADER_PATH) as Shader
		var mini_rad: float = 9.0
		var render_rad: float = mini_rad * 2.0
		var half: float = render_rad + 3.0
		for ri: int in range(mini(base_res_arr.size(), 3)):
			var rid: StringName = base_res_arr[ri] as StringName
			var poly: Polygon2D = Polygon2D.new()
			poly.antialiased = false
			poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			poly.color = Color(0.55, 0.64, 0.74, 0.34) if _locked else Color.WHITE
			poly.scale = Vector2(0.5, 0.5)
			poly.polygon = PackedVector2Array([
				Vector2(-half, -half), Vector2(half, -half),
				Vector2(half, half), Vector2(-half, half),
			])
			if _shared_chunk_shader != null:
				var cmat: ShaderMaterial = ShaderMaterial.new()
				cmat.shader = _shared_chunk_shader
				cmat.set_shader_parameter(&"shape_type", int(GamePDA.RESOURCE_SHAPE_INDEX.get(rid, 1)))
				cmat.set_shader_parameter(&"seed", float(aid.hash() % 89) * 0.43 + float(ri) * 7.3)
				cmat.set_shader_parameter(&"chunk_radius", render_rad)
				cmat.set_shader_parameter(&"art_pixel_world", 1.0)
				cmat.set_shader_parameter(&"spin_speed", 0.0 if _locked else 0.55)
				cmat.set_shader_parameter(&"sheen_speed", 0.0 if _locked else 0.95)
				cmat.set_shader_parameter(&"is_targeted", false)
				poly.material = cmat
			add_child(poly)
			_recipe_polys.append(poly)
			_recipe_base_pos.append(Vector2.ZERO)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_stock(cur_amt: int) -> void:
		_cur_stock = clampi(cur_amt, 0, _max_stock)
		queue_redraw()

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		var n: int = _recipe_polys.size()
		if n > 0:
			var right_edge: float = size.x - 24.0
			var step_x: float = 22.0
			var row_y: float = 79.0
			for i: int in range(n):
				var px: float = right_edge - float(n - 1 - i) * step_x
				var bp: Vector2 = Vector2(px, row_y)
				_recipe_base_pos[i] = bp
				_recipe_polys[i].position = bp
		queue_redraw()

	func _refresh_border() -> void:
		if _mat == null:
			return
		if _locked:
			_mat.set_shader_parameter(&"border_color", COL_STEEL if _hovered else COL_STEEL_DIM)
		else:
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _process(delta: float) -> void:
		if _locked or not is_visible_in_tree():
			return
		if not _recipe_polys.is_empty():
			_hover_t += delta
			for i: int in range(_recipe_polys.size()):
				var bp: Vector2 = _recipe_base_pos[i]
				_recipe_polys[i].position = Vector2(bp.x, bp.y + sin(_hover_t * 2.6 + float(i) * 1.55) * 1.6)
		if _ammo_tex != null and _ammo_frames > 1:
			_anim_t += delta * (14.5 if _hovered else 11.5)
			queue_redraw()

	func _draw() -> void:
		var hi: bool = (not _locked) and _hovered

		# ---- TOP SKELETAL HEADER (matches ResourceCard exactly!) ----
		if _ammo_tex != null:
			var dst_sz: float = 32.0
			var sp_p: Vector2 = Vector2(14.0, 14.0)
			var mod_col: Color = Color(0.48, 0.56, 0.66, 0.26) if _locked else Color.WHITE
			if _ammo_frames > 1:
				var fi: int = 0 if _locked else (int(floorf(_anim_t)) % maxi(_ammo_frames, 1))
				draw_texture_rect_region(_ammo_tex, Rect2(sp_p, Vector2(dst_sz, dst_sz)), Rect2(float(fi) * _ammo_fw, 0.0, _ammo_fw, _ammo_fh), mod_col)
			else:
				draw_texture_rect(_ammo_tex, Rect2(sp_p, Vector2(dst_sz, dst_sz)), false, mod_col)

		if _locked:
			GamePDA.draw_pixel_lock(self, Vector2(30.0, 30.0), COL_TEXT_DIM, 2.0)

		var tx: float = 58.0
		var tier_s: String = "TIER II" if _locked else "TIER I"
		GamePDA.draw_px_text(self, Vector2(tx, 10.0), tier_s, COL_TEXT_MUTED if _locked else COL_TEXT_DIM, 1)

		var right_hdr: String = "LOCKED" if _locked else ("%d/%d" % [_cur_stock, _max_stock])
		var sw: float = GamePDA.measure_px_text(right_hdr, 1)
		var s_col: Color = COL_TEXT_MUTED if _locked else (COL_CRIT if _cur_stock <= 0 else (COL_HIGHLIGHT if hi else COL_TEXT_DIM))
		GamePDA.draw_px_text(self, Vector2(size.x - 10.0 - sw, 10.0), right_hdr, s_col, 1)

		var name_str: String = "%s +%d" % [_label, _pack_size]
		var name_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		GamePDA.draw_px_text(self, Vector2(tx, 22.0), name_str, name_col, 1)

		var price_str: String = "LOCKED" if _locked else ("%dC" % _cost)
		var p_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		GamePDA.draw_px_text(self, Vector2(tx, 34.0), price_str, p_col, 2)
		if not _locked:
			draw_rect(Rect2(size.x - 14.0, 37.0, 4.0, 4.0), COL_HIGHLIGHT if hi else _accent, true)

		# ---- BOTTOM RECESSED INFO BOX (x = 10..W-10, y = 58..H-10 -> 216x78) ----
		var gx: float = 10.0
		var gy: float = 58.0
		var gw: float = size.x - 20.0
		var gh: float = maxf(size.y - gy - 10.0, 48.0)
		draw_rect(Rect2(gx, gy, gw, gh), Color(0.020, 0.036, 0.068, 0.90), true)
		draw_rect(Rect2(gx, gy, gw, gh), COL_STEEL_DIM, false, 1.0)

		var lx: float = gx + 8.0
		var rx: float = gx + gw - 8.0
		var lbl_col: Color = COL_TEXT_MUTED if _locked else COL_TEXT_DIM
		var val_col: Color = COL_TEXT_MUTED if _locked else (COL_HIGHLIGHT if hi else COL_TEXT_NORMAL)
		var dot_col: Color = Color(COL_TEXT_MUTED.r, COL_TEXT_MUTED.g, COL_TEXT_MUTED.b, 0.45 if _locked else 0.85)

		# Row 1: BASE RES ....... [floating 3D resource chunks on right]
		var r1_y: float = gy + 18.0
		var br_lbl: String = "BASE RES"
		GamePDA.draw_px_text(self, Vector2(lx, r1_y), br_lbl, lbl_col, 1)
		var br_w: float = GamePDA.measure_px_text(br_lbl, 1)
		var chunks_span: float = float(_recipe_polys.size()) * 22.0 + 4.0
		GamePDA.draw_dotted_leader(self, lx + br_w + 5.0, rx - chunks_span, r1_y + 4.0, dot_col)

		# Subtle row divider
		var mid_y: float = gy + 41.0
		draw_line(Vector2(gx + 6.0, mid_y), Vector2(gx + gw - 6.0, mid_y), Color(COL_STEEL_DIM.r, COL_STEEL_DIM.g, COL_STEEL_DIM.b, 0.55), 1.0, false)

		# Row 2: CRAFTED AT ....... FORGE / SIPHON / SCIENCE STN
		var r2_y: float = gy + 54.0
		var ca_lbl: String = "CRAFTED AT"
		GamePDA.draw_px_text(self, Vector2(lx, r2_y), ca_lbl, lbl_col, 1)
		var ca_w: float = GamePDA.measure_px_text(ca_lbl, 1)
		var st_w: float = GamePDA.measure_px_text(_crafted_at, 1)
		GamePDA.draw_dotted_leader(self, lx + ca_w + 5.0, rx - st_w - 5.0, r2_y + 4.0, dot_col)
		GamePDA.draw_px_text(self, Vector2(rx - st_w, r2_y), _crafted_at, val_col, 1)


# ==============================================================================
# CUSTOM CONTROL 14: BIG SPACIOUS HORIZONTAL ORBITAL STATION CARD (236x116)
# ==============================================================================
class OrbitalShopSlot extends Control:
	signal pressed()

	var _name: String = "TURRET"
	var _cost: int = 300
	var _accent: Color = COL_STEEL_HI
	var _sheet_tex: Texture2D = null
	var _hovered: bool = false

	var _bg: ColorRect = null
	var _mat: ShaderMaterial = null

	func _init(data: Dictionary, panel_shader: Shader = null) -> void:
		_name = str(data.get("name", "ORBITAL"))
		_cost = int(data.get("cost", 300))
		_accent = data.get("accent", COL_STEEL_HI) as Color
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		custom_minimum_size = Vector2(236.0, 116.0)

		var tpath: String = str(data.get("tex", ""))
		if tpath != "" and ResourceLoader.exists(tpath):
			_sheet_tex = load(tpath) as Texture2D

		_bg = ColorRect.new()
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_bg.show_behind_parent = true
		if panel_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = panel_shader
			_mat.set_shader_parameter(&"corner_radius", 10.0)
			_mat.set_shader_parameter(&"border_width", GamePDA.UI_BORDER_W)
			_mat.set_shader_parameter(&"enable_dot_grid", 1.0)
			_mat.set_shader_parameter(&"fill_color", COL_PANEL_DEEP)
			_mat.set_shader_parameter(&"dot_color", COL_DOT)
			_mat.set_shader_parameter(&"border_color", COL_STEEL_MUTED)
			_mat.set_shader_parameter(&"inner_glint_color", COL_STEEL_GLINT)
			_bg.material = _mat
		add_child(_bg)

		mouse_entered.connect(func() -> void: _hovered = true; _refresh_border())
		mouse_exited.connect(func() -> void: _hovered = false; _refresh_border())
		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func _sync_bg() -> void:
		if _bg != null:
			_bg.position = Vector2.ZERO
			_bg.size = size
		if _mat != null:
			_mat.set_shader_parameter(&"panel_size", size)
		queue_redraw()

	func _refresh_border() -> void:
		if _mat != null:
			_mat.set_shader_parameter(&"border_color", COL_HIGHLIGHT if _hovered else COL_STEEL_MUTED)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				pressed.emit()
				accept_event()

	func _draw() -> void:
		var art_w: float = 96.0

		# 1. Left Art Bay: Exact 2x integer 80x80 folded closed orbital cube sprite!
		if _sheet_tex != null:
			var dst_sz: float = 80.0
			var dst_p: Vector2 = Vector2(floorf((art_w - dst_sz) * 0.5) + 4.0, floorf((size.y - dst_sz) * 0.5))
			draw_texture_rect_region(_sheet_tex, Rect2(dst_p, Vector2(dst_sz, dst_sz)), GamePDA.ORBITAL_CLOSED_SRC_RECT)

		# 2. Vertical Hairline Divider
		var div_x: float = art_w + 6.0
		draw_rect(Rect2(div_x, 12.0, 1.0, size.y - 24.0), COL_STEEL_DIM, true)

		# 3. Spacious Right Info Column (scale=2 name & price)
		var tx: float = div_x + 12.0
		var avail_w: float = maxf(size.x - tx - 12.0, 48.0)
		GamePDA.draw_px_text(self, Vector2(tx, 18.0), _name, COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL, 2)

		draw_rect(Rect2(tx, 36.0, avail_w, 1.0), COL_STEEL_DIM, true)
		GamePDA.draw_px_text(self, Vector2(tx, 46.0), "ORBITAL CUBE", COL_TEXT_DIM, 1)

		var cost_str: String = "%dC" % _cost
		GamePDA.draw_px_text(self, Vector2(tx, 76.0), cost_str, COL_HIGHLIGHT if _hovered else COL_TEXT_NORMAL, 2)
		draw_rect(Rect2(size.x - 16.0, 79.0, 4.0, 4.0), COL_HIGHLIGHT if _hovered else _accent, true)


# ==============================================================================
# CUSTOM CONTROL 15: LOCKED SHIPYARD PREVIEW PANEL
# Displays a greyed-out silhouette of the active ship shown in Ship & Cargo,
# over the exact same StarryNebulaBackdrop + 2D blueprint grid lines + lock!
# ==============================================================================
class ShipyardPreviewPanel extends Control:
	var _star_bg: StarryNebulaBackdrop = null
	var _ship_tex: Texture2D = null
	var _ship_name: String = "STRIKE CRUISER (V-13)"
	var _locked: bool = true

	func _init(panel_shader: Shader = null, is_locked: bool = true) -> void:
		_locked = is_locked
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		clip_contents = true
		custom_minimum_size = Vector2(0.0, 240.0)

		# Exact same smooth nebula gradient + twinkling stars as the Ship Cargo display!
		_star_bg = StarryNebulaBackdrop.new(panel_shader, 7331, 0.0, 10.0)
		_star_bg.show_behind_parent = true
		add_child(_star_bg)

		resized.connect(_sync_bg)
		call_deferred(&"_sync_bg")

	func set_ship_schematic(data: Dictionary) -> void:
		_ship_name = str(data.get("name", "STRIKE CRUISER (V-13)"))
		var tpath: String = str(data.get("tex", ""))
		_ship_tex = (load(tpath) as Texture2D) if ResourceLoader.exists(tpath) else null
		queue_redraw()

	func step_animation(t: float) -> void:
		if _star_bg != null:
			_star_bg.step_animation(t)

	func _sync_bg() -> void:
		# Lock exact 4:3 horizontal aspect ratio stretched edge-to-edge across the full window width
		if size.x > 64.0:
			var target_h: float = maxf(floorf(size.x * 0.75), 180.0)
			if absf(custom_minimum_size.y - target_h) >= 2.0:
				custom_minimum_size = Vector2(0.0, target_h)
		if _star_bg != null:
			_star_bg.position = Vector2.ZERO
			_star_bg.size = size
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 64.0 or h < 64.0:
			return

		# 1. Crisp 2D Blueprint Grid Lines Across the Shipyard Window
		var step: float = 24.0
		var cx: float = floorf(w * 0.5)
		var cy: float = floorf(h * 0.5)
		var cols_half: int = int(ceilf(w / step))
		var rows_half: int = int(ceilf(h / step))

		var sy_maj: Color = GamePDA.COL_SHIPYARD_GRID_MAJOR
		var sy_min: Color = GamePDA.COL_SHIPYARD_GRID_MINOR
		for gx: int in range(-cols_half, cols_half + 1):
			var px: float = cx + float(gx) * step
			if px <= 4.0 or px >= w - 4.0:
				continue
			var maj: bool = (gx % 4 == 0)
			var col: Color = Color(sy_maj.r, sy_maj.g, sy_maj.b, 0.28) if maj else Color(sy_min.r, sy_min.g, sy_min.b, 0.22)
			draw_line(Vector2(px, 4.0), Vector2(px, h - 4.0), col, 1.0, false)

		for gy: int in range(-rows_half, rows_half + 1):
			var py: float = cy + float(gy) * step
			if py <= 4.0 or py >= h - 4.0:
				continue
			var maj: bool = (gy % 4 == 0)
			var col: Color = Color(sy_maj.r, sy_maj.g, sy_maj.b, 0.28) if maj else Color(sy_min.r, sy_min.g, sy_min.b, 0.22)
			draw_line(Vector2(4.0, py), Vector2(w - 4.0, py), col, 1.0, false)

		# Subtle center CAD crosshair axes
		var sy_axis: Color = Color(GamePDA.COL_HOLO_SEAM.r, GamePDA.COL_HOLO_SEAM.g, GamePDA.COL_HOLO_SEAM.b, 0.20)
		draw_line(Vector2(8.0, cy), Vector2(w - 8.0, cy), sy_axis, 1.0, false)
		draw_line(Vector2(cx, 8.0), Vector2(cx, h - 8.0), sy_axis, 1.0, false)

		# 2. Greyed-Out Active Ship Holo Silhouette (synced live with Ship & Cargo!)
		if _ship_tex != null:
			var ship_sz: float = clampf(floorf(minf(w * 0.50, h * 0.66)), 120.0, 340.0)
			var ship_pos: Vector2 = Vector2(floorf(cx - ship_sz * 0.5), floorf(cy - ship_sz * 0.5))
			var grey_tint: Color = Color(0.45, 0.54, 0.64, 0.44) if _locked else Color(0.68, 0.84, 0.96, 0.74)
			draw_texture_rect(_ship_tex, Rect2(ship_pos, Vector2(ship_sz, ship_sz)), false, grey_tint)

		# 3. Top-left Hull Tag & Center Locked Overlay
		GamePDA.draw_px_text(self, Vector2(12.0, 10.0), "ACTIVE HULL: " + _ship_name, COL_TEXT_DIM, 1)

		if _locked:
			# Subtle frosted dark strip across center + crisp pixel padlock + lock notice
			var badge_w: float = 216.0
			var badge_h: float = 48.0
			var bx: float = floorf(cx - badge_w * 0.5)
			var by: float = floorf(cy - badge_h * 0.5)
			draw_rect(Rect2(bx, by, badge_w, badge_h), Color(0.024, 0.043, 0.086, 0.86), true)
			draw_rect(Rect2(bx, by, badge_w, badge_h), COL_STEEL, false, GamePDA.UI_BORDER_W)

			GamePDA.draw_pixel_lock(self, Vector2(bx + 22.0, cy), COL_TEXT_NORMAL, 2.0)
			GamePDA.draw_px_text(self, Vector2(bx + 42.0, by + 11.0), "SHIPYARD LOCKED", COL_HIGHLIGHT, 2)
			GamePDA.draw_px_text(self, Vector2(bx + 42.0, by + 30.0), "CIV TIER II REQUIRED", COL_TEXT_DIM, 1)
		else:
			GamePDA.draw_px_text(self, Vector2(12.0, h - 16.0), "[ ONLINE // SELECT HULL UPGRADE ]", COL_TEXT_NORMAL, 1)
