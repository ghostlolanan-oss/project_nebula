extends Control
class_name GamePDA

signal tab_changed(tab_id: StringName)

const TOPO_SHADER_PATH := "res://shaders/holo_topo_planet.gdshader"

# ---- Unified Light Purple + Solar Yellow + Complementary Palette ----
const COL_BG := Color("#080712f2")
const COL_PANEL := Color("#100d20f2")
const COL_PANEL_DEEP := Color("#0b0918fa")
const COL_PURPLE := Color("#b98eff")
const COL_PURPLE_BRIGHT := Color("#e0d0ff")
const COL_PURPLE_DIM := Color("#3d2d63")
const COL_YELLOW := Color("#f7d154")
const COL_YELLOW_DIM := Color("#7a6428")
const COL_MINT := Color("#5ce6be")
const COL_CYAN := Color("#74d8f7")
const COL_TEXT := Color("#f2ecff")
const COL_TEXT_DIM := Color("#8d7fb0")

# Top-level PDA panels (expandable array for future tabs)
const PDA_TABS: Array[Dictionary] = [
	{"id": &"hud", "label": "HUD"},
	{"id": &"galaxy_map", "label": "GALAXY MAP"},
]

# Ship Cargo Silhouette Blueprint Definitions (matching assets/pda/pda_ship_*.png, 180x156 native)
const SHIP_LAYOUTS := {
	&"vanguard": {
		"tex": "res://assets/pda/pda_ship_vanguard_hull.png",
		"accent": Color("#5caeff"),
		"slot_px": 18,
		"slots": [
			Vector2(90, 26), Vector2(90, 48), Vector2(90, 70),
			Vector2(67, 92), Vector2(90, 92), Vector2(113, 92),
			Vector2(27, 114), Vector2(48, 114), Vector2(69, 114), Vector2(90, 114),
			Vector2(111, 114), Vector2(132, 114), Vector2(153, 114),
		],
	},
	&"crescent": {
		"tex": "res://assets/pda/pda_ship_crescent_hull.png",
		"accent": Color("#56e090"),
		"slot_px": 18,
		"slots": [
			Vector2(90, 26), Vector2(90, 48), Vector2(90, 70), Vector2(90, 92), Vector2(90, 114),
			Vector2(62, 110), Vector2(118, 110),
			Vector2(34, 114), Vector2(146, 114),
			Vector2(18, 84), Vector2(162, 84),
			Vector2(21, 56), Vector2(159, 56),
			Vector2(34, 31), Vector2(146, 31),
		],
	},
}

const PROJECTILE_IDS: Array[StringName] = [&"plasma", &"nuke", &"slugs", &"ion_cells", &"photonic"]

@export_enum("vanguard", "crescent") var active_ship_id: String = "vanguard"
@export var max_stack_size: int = 99
@export var hud_toggle_action: StringName = &"open_inventory"
@export var map_toggle_action: StringName = &"open_galaxy_map"

@export_group("Planet Topo Map")
@export_range(32.0, 256.0, 2.0) var topo_pixels: float = 96.0
@export_range(3, 10, 1) var topo_contour_shells: int = 6
@export_range(0.01, 0.14, 0.002) var topo_relief_height: float = 0.074
@export_range(0.5, 2.0, 0.05) var topo_line_thickness: float = 1.0
@export_range(0.0, 1.0, 0.02) var topo_circle_rim_alpha: float = 0.40

# Cosmetic projectile & meter values (ready to wire into weapons/fuel/health later)
var projectile_counts: Dictionary = {
	&"plasma": 24,
	&"nuke": 2,
	&"slugs": 60,
	&"ion_cells": 12,
	&"photonic": 8,
}
var fuel_ratio: float = 0.72
var health_hits: int = 4
var health_max_hits: int = 5

# Runtime references (wired by space_world.gd or auto-resolved from HUD sibling)
var world_ref: Node = null
var ship_ref: Node2D = null
var minimap_ref: Control = null

var _is_open: bool = false
var _active_tab: StringName = &"hud"
var _time: float = 0.0

# Inspected planet state (auto-tracks nearest planet or planet clicked on Galaxy Map)
var _inspected_planet: Dictionary = {
	"type": "earth",
	"seed": 4123,
	"sector_name": "VELA-01",
	"zone": "goldilocks",
	"has_ring": false,
}

# UI nodes
var _backdrop: ColorRect
var _shell: Control
var _tab_buttons: Dictionary = {}
var _hud_root: Control
var _map_host: Control

# Pannable sub-panel states: panel_key -> {"viewport": Control, "content": Control, "pan": Vector2, "max_pan": Vector2, "dragging": bool, "last": Vector2}
var _pan_panels: Dictionary = {}

# Planet Inspector floating dialog boxes + leader lines
var _planet_lines_layer: Control
var _topo_globe_rect: ColorRect
var _topo_mat: ShaderMaterial
var _floating_boxes: Array[Dictionary] = []
var _quest_list_box: VBoxContainer
var _quest_info_label: Label
var _sell_feedback_label: Label

# Ship Cargo View
var _ship_hull_tex: TextureRect
var _ship_slots_layer: Control
var _ship_slot_nodes: Array[Dictionary] = []
var _selected_slot_idx: int = -1

# Projectile & Meter controls
var _proj_count_labels: Dictionary = {}
var _fuel_fill_bar: ColorRect
var _health_pip_rects: Array[ColorRect] = []
var _fuel_inlet_ctrl: Control
var _health_inlet_ctrl: Control
var _fuel_door_phase: float = 0.0    # 0 = open, >0 animates closing to middle then opening
var _health_door_phase: float = 0.0
var _fuel_door_active: bool = false
var _health_door_active: bool = false

# Icons
var _resource_icons: Dictionary = {}
var _proj_icons: Dictionary = {}
var _icon_health: Texture2D
var _icon_fuel: Texture2D
var _white_tex: ImageTexture


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var wimg := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	wimg.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(wimg)

	_load_icons()
	_build_pda_ui()
	_sync_fullscreen_rect()
	_set_pda_open(false)

	if Inventory != null and Inventory.has_signal(&"inventory_changed"):
		Inventory.inventory_changed.connect(_on_inventory_changed)
	if QuestManager != null:
		var q_cb := func(_qid: StringName) -> void: _refresh_quests_panel()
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
	_connect_minimap_signals()
	_sync_inspected_planet_from_world()
	_refresh_cargo_slots()
	_refresh_quests_panel()


func _auto_wire_siblings() -> void:
	if minimap_ref == null and get_parent() != null:
		minimap_ref = get_parent().get_node_or_null("MinimapDisplay") as Control
	if world_ref == null:
		world_ref = get_tree().current_scene
	if ship_ref == null and world_ref != null and "player_ship" in world_ref:
		ship_ref = world_ref.player_ship
	_connect_minimap_signals()
	_sync_inspected_planet_from_world()
	_refresh_cargo_slots()
	_refresh_quests_panel()


func _connect_minimap_signals() -> void:
	if minimap_ref != null and minimap_ref.has_signal(&"planet_selected"):
		if not minimap_ref.planet_selected.is_connected(_on_map_planet_selected):
			minimap_ref.planet_selected.connect(_on_map_planet_selected)


func is_pda_open() -> bool:
	return _is_open


func set_active_ship(ship_id: StringName) -> void:
	var key := str(ship_id)
	if not SHIP_LAYOUTS.has(StringName(key)):
		return
	active_ship_id = key
	_rebuild_ship_silhouette_slots()
	_refresh_cargo_slots()


func inspect_planet(body_data: Dictionary, sector_name: String = "") -> void:
	var p_type: String = str(body_data.get("type", "earth"))
	_inspected_planet = {
		"type": p_type,
		"seed": int(body_data.get("seed", 4123)),
		"sector_name": sector_name if sector_name != "" else str(_inspected_planet.get("sector_name", "SECTOR")),
		"zone": str(body_data.get("zone", "goldilocks")),
		"has_ring": bool(body_data.get("has_ring", p_type == "gas_giant" or p_type == "gas_giant_vortex")),
	}
	_apply_topo_planet_uniforms()
	_refresh_quests_panel()


func _on_map_planet_selected(body_data: Dictionary, sector_record: Dictionary) -> void:
	inspect_planet(body_data, str(sector_record.get("name", "SECTOR")))
	_switch_tab(&"hud")


# --------------------------------------------------
# INPUT (I -> PDA HUD, M -> PDA GALAXY MAP, ESC -> CLOSE)
# --------------------------------------------------

func _input(event: InputEvent) -> void:
	var pressed_hud := false
	var pressed_map := false

	if InputMap.has_action(hud_toggle_action) and event.is_action_pressed(hud_toggle_action):
		pressed_hud = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		pressed_hud = true

	if InputMap.has_action(map_toggle_action) and event.is_action_pressed(map_toggle_action):
		pressed_map = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		pressed_map = true

	if pressed_hud:
		if _is_open and _active_tab == &"hud":
			_set_pda_open(false)
		else:
			_set_pda_open(true)
			_switch_tab(&"hud")
		get_viewport().set_input_as_handled()
		return

	if pressed_map:
		if _is_open and _active_tab == &"galaxy_map":
			_set_pda_open(false)
		else:
			_set_pda_open(true)
			_switch_tab(&"galaxy_map")
		get_viewport().set_input_as_handled()
		return

	if _is_open and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_set_pda_open(false)
		get_viewport().set_input_as_handled()


func _set_pda_open(open: bool) -> void:
	_is_open = open
	_backdrop.visible = open
	_shell.visible = open
	mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE

	if open:
		_sync_fullscreen_rect()
		_sync_inspected_planet_from_world()
		_refresh_cargo_slots()
		_refresh_quests_panel()
		_switch_tab(_active_tab)
		call_deferred(&"_center_all_pan_panels")
		call_deferred(&"_refresh_meters")
	else:
		if minimap_ref != null and minimap_ref.has_method(&"set_pda_embedded"):
			minimap_ref.set_pda_embedded(false)
			minimap_ref.visible = true


func _switch_tab(tab_id: StringName) -> void:
	_active_tab = tab_id
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		var active: bool = (tid == tab_id)
		btn.add_theme_color_override(&"font_color", COL_YELLOW if active else COL_TEXT_DIM)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#1c1538") if active else Color("#0d0a1c")
		sb.border_color = COL_YELLOW if active else COL_PURPLE_DIM
		sb.set_border_width_all(2 if active else 1)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		btn.add_theme_stylebox_override(&"normal", sb)
		btn.add_theme_stylebox_override(&"hover", sb)
		btn.add_theme_stylebox_override(&"pressed", sb)

	var show_hud := (tab_id == &"hud")
	_hud_root.visible = show_hud
	_map_host.visible = not show_hud

	if minimap_ref != null and minimap_ref.has_method(&"set_pda_embedded"):
		if _is_open and tab_id == &"galaxy_map":
			minimap_ref.visible = true
			call_deferred(&"_sync_embedded_galaxy_rect")
		else:
			minimap_ref.set_pda_embedded(false)
			# Hide compact corner minimap while PDA HUD tab is covering screen
			minimap_ref.visible = not _is_open

	tab_changed.emit(tab_id)


func _sync_embedded_galaxy_rect() -> void:
	if not _is_open or _active_tab != &"galaxy_map" or minimap_ref == null:
		return
	var r := _map_host.get_global_rect().grow(-6.0)
	if r.size.x > 64.0 and r.size.y > 64.0:
		minimap_ref.set_pda_embedded(true, r)
		# Keep Galaxy Map drawn above PDA backdrop
		if minimap_ref.get_parent() == get_parent():
			minimap_ref.move_to_front()


func _on_viewport_resized() -> void:
	_sync_fullscreen_rect()
	call_deferred(&"_center_all_pan_panels")
	if _is_open and _active_tab == &"galaxy_map":
		call_deferred(&"_sync_embedded_galaxy_rect")
		

func _sync_fullscreen_rect() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var vp := get_viewport().get_visible_rect().size
	position = Vector2.ZERO
	size = vp

	if _backdrop != null:
		_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_backdrop.position = Vector2.ZERO
		_backdrop.size = vp

	if _shell != null:
		_shell.anchor_left = 0.05
		_shell.anchor_top = 0.06
		_shell.anchor_right = 0.95
		_shell.anchor_bottom = 0.94
		_shell.offset_left = 0.0
		_shell.offset_top = 0.0
		_shell.offset_right = 0.0
		_shell.offset_bottom = 0.0


# --------------------------------------------------
# FRAME ANIMATION (FLOATING DIALOGS + TOPO GLOBE + TEETHED HANGAR DOORS)
# --------------------------------------------------

func _process(delta: float) -> void:
	if not _is_open:
		return
	_time += delta

	if _active_tab == &"hud":
		if _topo_mat != null:
			_topo_mat.set_shader_parameter(&"time_val", _time)

		# Gentle space-floating bob + extra smooth lift on hover for all 4 planet boxes
		for fb in _floating_boxes:
			var ctrl := fb["node"] as Control
			var base_pos: Vector2 = fb["base_pos"]
			var phase: float = float(fb["phase"])
			var hovered: bool = bool(fb["hovered"])
			var cur_lift: float = float(fb["hover_lift"])
			cur_lift = lerpf(cur_lift, 1.0 if hovered else 0.0, 1.0 - exp(-10.0 * delta))
			fb["hover_lift"] = cur_lift

			var float_x := roundf(sin(_time * 1.15 + phase) * 2.5)
			var float_y := roundf(cos(_time * 1.55 + phase * 1.3) * 3.5 - cur_lift * 6.0)
			ctrl.position = base_pos + Vector2(float_x, float_y)

		if _planet_lines_layer != null:
			_planet_lines_layer.queue_redraw()

		# Animate cosmetic teethed hangar-door inlets (close smoothly from top & bottom to middle, fill bar, reopen)
		if _fuel_door_active:
			_fuel_door_phase += delta * 2.4
			if _fuel_door_phase >= 2.0:
				_fuel_door_phase = 0.0
				_fuel_door_active = false
			elif _fuel_door_phase >= 0.95 and _fuel_door_phase <= 1.15:
				fuel_ratio = minf(fuel_ratio + delta * 0.9, 1.0)
				_refresh_meters()
			if _fuel_inlet_ctrl != null:
				_fuel_inlet_ctrl.queue_redraw()

		if _health_door_active:
			_health_door_phase += delta * 2.4
			if _health_door_phase >= 2.0:
				_health_door_phase = 0.0
				_health_door_active = false
			elif _health_door_phase >= 0.95 and _health_door_phase <= 1.15:
				health_hits = health_max_hits
				_refresh_meters()
			if _health_inlet_ctrl != null:
				_health_inlet_ctrl.queue_redraw()


# --------------------------------------------------
# BUILD UNIFIED PDA UI (MATCHES hud.aseprite SKELETON)
# --------------------------------------------------

func _build_pda_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.015, 0.05, 0.72)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	# Outer centered minimal PDA shell (90% viewport, crisp 2px light-purple frame + solar-yellow corner accents)
	_shell = PanelContainer.new()
	_shell.anchor_left = 0.05
	_shell.anchor_top = 0.06
	_shell.anchor_right = 0.95
	_shell.anchor_bottom = 0.94
	_shell.add_theme_stylebox_override(&"panel", _make_box_style(COL_BG, COL_PURPLE, 2))
	add_child(_shell)

	var root_margin := MarginContainer.new()
	root_margin.add_theme_constant_override(&"margin_left", 12)
	root_margin.add_theme_constant_override(&"margin_right", 12)
	root_margin.add_theme_constant_override(&"margin_top", 10)
	root_margin.add_theme_constant_override(&"margin_bottom", 10)
	_shell.add_child(root_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override(&"separation", 10)
	root_margin.add_child(main_vbox)

	# 1. Top Minimal Tab Strip (HUD | GALAXY MAP)
	var top_bar := PanelContainer.new()
	top_bar.custom_minimum_size = Vector2(0, 38)
	top_bar.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL, COL_PURPLE_DIM, 2))
	main_vbox.add_child(top_bar)

	var top_hbox := HBoxContainer.new()
	top_hbox.add_theme_constant_override(&"separation", 8)
	var top_pad := MarginContainer.new()
	top_pad.add_theme_constant_override(&"margin_left", 8)
	top_pad.add_theme_constant_override(&"margin_right", 8)
	top_pad.add_theme_constant_override(&"margin_top", 4)
	top_pad.add_theme_constant_override(&"margin_bottom", 4)
	top_bar.add_child(top_pad)
	top_pad.add_child(top_hbox)

	for tdef in PDA_TABS:
		var tid: StringName = tdef["id"]
		var btn := Button.new()
		btn.text = str(tdef["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override(&"font_size", 13)
		btn.pressed.connect(_switch_tab.bind(tid))
		top_hbox.add_child(btn)
		_tab_buttons[tid] = btn

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hbox.add_child(spacer)

	# Close button [I]
	var close_btn := Button.new()
	close_btn.text = "I"
	close_btn.custom_minimum_size = Vector2(30, 26)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_color_override(&"font_color", COL_YELLOW)
	close_btn.add_theme_stylebox_override(&"normal", _make_box_style(COL_PANEL_DEEP, COL_PURPLE, 1))
	close_btn.add_theme_stylebox_override(&"hover", _make_box_style(Color("#1f163c"), COL_YELLOW, 1))
	close_btn.pressed.connect(_set_pda_open.bind(false))
	top_hbox.add_child(close_btn)

	# 2. Body Area (holds HUD panel and Galaxy Map host)
	var body_stack := Control.new()
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(body_stack)

	# --- 2A. GALAXY MAP HOST ---
	_map_host = PanelContainer.new()
	_map_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_host.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL_DEEP, COL_PURPLE_DIM, 2))
	_map_host.visible = false
	body_stack.add_child(_map_host)

	# --- 2B. HUD PANEL (Left Planet Inspector ~66% | Right Ship Cargo + Projectiles + Meters ~34%) ---
	_hud_root = HBoxContainer.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.add_theme_constant_override(&"separation", 10)
	body_stack.add_child(_hud_root)

	_build_planet_inspector_pane(_hud_root)
	_build_right_ship_column(_hud_root)


# --------------------------------------------------
# LEFT PANE: PANNABLE PLANET INSPECTOR + HOLO TOPO GLOBE + 4 FLOATING BOXES
# --------------------------------------------------

func _build_planet_inspector_pane(parent: HBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 2.05
	frame.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL_DEEP, COL_PURPLE, 2))
	parent.add_child(frame)

	var pan_data := _create_pannable_canvas(&"planet_inspector", frame, Vector2(960, 620), Vector2(180, 140))
	var canvas: Control = pan_data["content"]

	# Background angular leader lines drawn behind floating boxes
	_planet_lines_layer = Control.new()
	_planet_lines_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_planet_lines_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_planet_lines_layer.draw.connect(_draw_planet_callout_lines)
	canvas.add_child(_planet_lines_layer)

	# Center Holographic Topographic Planet Globe (driven by planet shader seed!)
	_topo_globe_rect = ColorRect.new()
	_topo_globe_rect.size = Vector2(260, 260)
	_topo_globe_rect.position = Vector2(350, 175)
	_topo_globe_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_topo_globe_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(TOPO_SHADER_PATH):
		_topo_mat = ShaderMaterial.new()
		_topo_mat.shader = load(TOPO_SHADER_PATH) as Shader
		_topo_globe_rect.material = _topo_mat
	canvas.add_child(_topo_globe_rect)
	_apply_topo_planet_uniforms()

	# 1. TOP-LEFT FLOATING BOX: Quests + Additional Quest Info / Location below
	var box_tl := _create_floating_card(canvas, Vector2(28, 32), Vector2(286, 300), 0.2, Vector2(0.85, 0.72))
	var tl_v := VBoxContainer.new()
	tl_v.add_theme_constant_override(&"separation", 6)
	box_tl.add_child(tl_v)

	var q_bar := _make_header_bar(COL_YELLOW)
	tl_v.add_child(q_bar)

	_quest_list_box = VBoxContainer.new()
	_quest_list_box.add_theme_constant_override(&"separation", 5)
	tl_v.add_child(_quest_list_box)

	var q_div := ColorRect.new()
	q_div.custom_minimum_size = Vector2(0, 2)
	q_div.color = COL_PURPLE_DIM
	tl_v.add_child(q_div)

	# Additional quest info / location sub-box right below quests (matches hud.aseprite)
	var info_panel := PanelContainer.new()
	info_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_panel.add_theme_stylebox_override(&"panel", _make_box_style(Color("#0c091a"), COL_PURPLE_DIM, 1))
	tl_v.add_child(info_panel)

	_quest_info_label = Label.new()
	_quest_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_info_label.add_theme_color_override(&"font_color", COL_TEXT_DIM)
	_quest_info_label.add_theme_font_size_override(&"font_size", 11)
	var info_m := MarginContainer.new()
	info_m.add_theme_constant_override(&"margin_left", 6)
	info_m.add_theme_constant_override(&"margin_right", 6)
	info_m.add_theme_constant_override(&"margin_top", 5)
	info_m.add_theme_constant_override(&"margin_bottom", 5)
	info_panel.add_child(info_m)
	info_m.add_child(_quest_info_label)

	# 2. BOTTOM-LEFT FLOATING BOX: Local Resources Offered + Sell Window
	var box_bl := _create_floating_card(canvas, Vector2(28, 368), Vector2(286, 176), 1.7, Vector2(0.95, 0.35))
	var bl_v := VBoxContainer.new()
	bl_v.add_theme_constant_override(&"separation", 8)
	box_bl.add_child(bl_v)
	bl_v.add_child(_make_header_bar(COL_MINT))

	var bl_row := HBoxContainer.new()
	bl_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bl_row.add_theme_constant_override(&"separation", 8)
	bl_v.add_child(bl_row)

	# 3 local resource offer icon tiles (icons only + price numbers)
	var offer_grid := HBoxContainer.new()
	offer_grid.add_theme_constant_override(&"separation", 6)
	offer_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bl_row.add_child(offer_grid)

	var sample_offers: Array[Dictionary] = [
		{"res": &"oxa", "price": "45"},
		{"res": &"hydro", "price": "30"},
		{"res": &"silica", "price": "20"},
	]
	for offer in sample_offers:
		var slot := _make_icon_price_slot(_resource_icons.get(offer["res"]), str(offer["price"]), COL_PURPLE_DIM)
		offer_grid.add_child(slot)

	# Sell window button on the right (matches hud.aseprite hatched sell pad)
	var sell_btn := Button.new()
	sell_btn.custom_minimum_size = Vector2(72, 74)
	sell_btn.text = "SELL"
	sell_btn.focus_mode = Control.FOCUS_NONE
	sell_btn.add_theme_color_override(&"font_color", COL_YELLOW)
	sell_btn.add_theme_font_size_override(&"font_size", 13)
	sell_btn.add_theme_stylebox_override(&"normal", _make_box_style(Color("#1d1633"), COL_YELLOW, 2))
	sell_btn.add_theme_stylebox_override(&"hover", _make_box_style(Color("#2d214f"), COL_PURPLE_BRIGHT, 2))
	sell_btn.pressed.connect(_on_sell_clicked)
	bl_row.add_child(sell_btn)

	_sell_feedback_label = Label.new()
	_sell_feedback_label.text = ""
	_sell_feedback_label.add_theme_color_override(&"font_color", COL_MINT)
	_sell_feedback_label.add_theme_font_size_override(&"font_size", 11)
	bl_v.add_child(_sell_feedback_label)

	# 3. TOP-RIGHT FLOATING BOX: Available Tech (4 icon slots + prices)
	var box_tr := _create_floating_card(canvas, Vector2(648, 42), Vector2(276, 152), 2.9, Vector2(0.05, 0.72))
	var tr_v := VBoxContainer.new()
	tr_v.add_theme_constant_override(&"separation", 10)
	box_tr.add_child(tr_v)
	tr_v.add_child(_make_header_bar(COL_PURPLE))

	var tech_row := HBoxContainer.new()
	tech_row.add_theme_constant_override(&"separation", 8)
	tech_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tr_v.add_child(tech_row)
	var tech_prices := ["100", "200", "300", "150"]
	var tech_cols := [COL_CYAN, COL_MINT, COL_PURPLE, COL_YELLOW]
	for ti in range(4):
		var t_icon := _make_tech_placeholder_icon(ti, tech_cols[ti])
		tech_row.add_child(_make_icon_price_slot(t_icon, tech_prices[ti], COL_PURPLE))

	# 4. BOTTOM-RIGHT FLOATING BOX: Guns & Ammo (2 weapon slots + 3 ammo slots)
	var box_br := _create_floating_card(canvas, Vector2(648, 232), Vector2(276, 312), 4.1, Vector2(0.05, 0.35))
	var br_v := VBoxContainer.new()
	br_v.add_theme_constant_override(&"separation", 8)
	box_br.add_child(br_v)
	br_v.add_child(_make_header_bar(COL_YELLOW))

	var guns_row := HBoxContainer.new()
	guns_row.add_theme_constant_override(&"separation", 10)
	guns_row.alignment = BoxContainer.ALIGNMENT_CENTER
	br_v.add_child(guns_row)
	guns_row.add_child(_make_icon_price_slot(_proj_icons.get(&"plasma"), "120", COL_YELLOW))
	guns_row.add_child(_make_icon_price_slot(_proj_icons.get(&"photonic"), "280", COL_PURPLE))

	var br_div := _make_header_bar(COL_CYAN)
	br_v.add_child(br_div)

	var ammo_row := HBoxContainer.new()
	ammo_row.add_theme_constant_override(&"separation", 8)
	ammo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	br_v.add_child(ammo_row)
	ammo_row.add_child(_make_icon_price_slot(_proj_icons.get(&"slugs"), "40", COL_PURPLE_DIM))
	ammo_row.add_child(_make_icon_price_slot(_proj_icons.get(&"ion_cells"), "65", COL_PURPLE_DIM))
	ammo_row.add_child(_make_icon_price_slot(_proj_icons.get(&"nuke"), "190", COL_PURPLE_DIM))


func _create_floating_card(
	canvas: Control,
	pos: Vector2,
	sz: Vector2,
	phase: float,
	anchor_uv: Vector2
) -> MarginContainer:
	var panel := PanelContainer.new()
	panel.position = pos
	panel.size = sz
	panel.custom_minimum_size = sz
	panel.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL, COL_PURPLE, 2))
	canvas.add_child(panel)

	var m := MarginContainer.new()
	m.add_theme_constant_override(&"margin_left", 10)
	m.add_theme_constant_override(&"margin_right", 10)
	m.add_theme_constant_override(&"margin_top", 8)
	m.add_theme_constant_override(&"margin_bottom", 8)
	panel.add_child(m)

	var entry := {
		"node": panel,
		"base_pos": pos,
		"phase": phase,
		"anchor_uv": anchor_uv,
		"hovered": false,
		"hover_lift": 0.0,
	}
	var idx := _floating_boxes.size()
	_floating_boxes.append(entry)

	panel.mouse_entered.connect(func() -> void:
		_floating_boxes[idx]["hovered"] = true
		panel.add_theme_stylebox_override(&"panel", _make_box_style(Color("#191332f5"), COL_YELLOW, 2))
	)
	panel.mouse_exited.connect(func() -> void:
		_floating_boxes[idx]["hovered"] = false
		panel.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL, COL_PURPLE, 2))
	)
	return m


func _draw_planet_callout_lines() -> void:
	if _topo_globe_rect == null:
		return
	var globe_center := _topo_globe_rect.position + _topo_globe_rect.size * 0.5
	var globe_r := _topo_globe_rect.size.x * 0.44

	for fb in _floating_boxes:
		var ctrl := fb["node"] as Control
		var uv: Vector2 = fb["anchor_uv"]
		var box_pt := ctrl.position + Vector2(ctrl.size.x * uv.x, ctrl.size.y * uv.y)
		var dir := (box_pt - globe_center).normalized()
		var start_pt := globe_center + dir * (globe_r * 0.92)
		var elbow_pt := Vector2(lerpf(start_pt.x, box_pt.x, 0.55), box_pt.y)
		var col := COL_YELLOW if bool(fb["hovered"]) else Color(COL_PURPLE, 0.72)

		_planet_lines_layer.draw_line(start_pt.round(), elbow_pt.round(), col, 2.0, false)
		_planet_lines_layer.draw_line(elbow_pt.round(), box_pt.round(), col, 2.0, false)
		_planet_lines_layer.draw_rect(Rect2(start_pt.round() - Vector2(2, 2), Vector2(5, 5)), col, true)


# --------------------------------------------------
# RIGHT COLUMN: SHIP CARGO ("OUT THERE" SLOTS) + PROJECTILES + HANGAR METERS
# --------------------------------------------------

func _build_right_ship_column(parent: HBoxContainer) -> void:
	var right_v := VBoxContainer.new()
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_v.size_flags_stretch_ratio = 1.0
	right_v.add_theme_constant_override(&"separation", 10)
	parent.add_child(right_v)

	# 1. Top-Right: Pannable Ship Cargo & Module View ("Out There" Silhouette!)
	var ship_frame := PanelContainer.new()
	ship_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ship_frame.size_flags_stretch_ratio = 1.65
	ship_frame.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL_DEEP, COL_PURPLE, 2))
	right_v.add_child(ship_frame)

	var ship_pan := _create_pannable_canvas(&"ship_cargo", ship_frame, Vector2(380, 340), Vector2(90, 80))
	var ship_canvas: Control = ship_pan["content"]

	# Ship blueprint texture (2x crisp integer scaling: 180x156 -> 360x312)
	_ship_hull_tex = TextureRect.new()
	_ship_hull_tex.position = Vector2(10, 14)
	_ship_hull_tex.size = Vector2(360, 312)
	_ship_hull_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_ship_hull_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ship_hull_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ship_hull_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ship_canvas.add_child(_ship_hull_tex)

	_ship_slots_layer = Control.new()
	_ship_slots_layer.position = _ship_hull_tex.position
	_ship_slots_layer.size = _ship_hull_tex.size
	_ship_slots_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ship_canvas.add_child(_ship_slots_layer)

	_rebuild_ship_silhouette_slots()

	# 2. Bottom-Right Split: [ Projectile Count ] | [ Fuel & Health Hangar Meter ]
	var bottom_h := HBoxContainer.new()
	bottom_h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_h.size_flags_stretch_ratio = 1.0
	bottom_h.add_theme_constant_override(&"separation", 10)
	right_v.add_child(bottom_h)

	_build_projectile_panel(bottom_h)
	_build_fuel_health_panel(bottom_h)


func _rebuild_ship_silhouette_slots() -> void:
	for child in _ship_slots_layer.get_children():
		child.queue_free()
	_ship_slot_nodes.clear()

	var key := StringName(active_ship_id)
	var def: Dictionary = SHIP_LAYOUTS.get(key, SHIP_LAYOUTS[&"vanguard"])
	var tex_path: String = str(def["tex"])
	if ResourceLoader.exists(tex_path):
		_ship_hull_tex.texture = load(tex_path) as Texture2D

	var scale_f := 2.0 # 180x156 native -> 360x312 crisp 2x integer pixel scaling
	var slot_px := float(def["slot_px"]) * scale_f
	var slots_arr: Array = def["slots"]
	var accent: Color = def["accent"]

	for i in range(slots_arr.size()):
		var pt: Vector2 = (slots_arr[i] as Vector2) * scale_f
		var slot := PanelContainer.new()
		slot.position = (pt - Vector2(slot_px * 0.5, slot_px * 0.5)).floor()
		slot.size = Vector2(slot_px, slot_px)
		slot.add_theme_stylebox_override(&"panel", _make_box_style(Color("#0c0918e8"), COL_PURPLE_DIM, 2))
		_ship_slots_layer.add_child(slot)

		var inner := Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(inner)

		var icon := TextureRect.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 4
		icon.offset_top = 3
		icon.offset_right = -4
		icon.offset_bottom = -9
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		inner.add_child(icon)

		var count := Label.new()
		count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -28
		count.offset_top = -14
		count.offset_right = -2
		count.offset_bottom = 0
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.add_theme_color_override(&"font_color", COL_YELLOW)
		count.add_theme_font_size_override(&"font_size", 10)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.visible = false
		inner.add_child(count)

		var slot_idx := i
		slot.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_selected_slot_idx = slot_idx
				_refresh_cargo_slots()
		)
		slot.mouse_entered.connect(func() -> void:
			slot.add_theme_stylebox_override(&"panel", _make_box_style(Color("#1d1638f5"), COL_YELLOW, 2))
		)
		slot.mouse_exited.connect(func() -> void:
			var filled: bool = icon.visible
			var bcol := COL_YELLOW if slot_idx == _selected_slot_idx else (accent if filled else COL_PURPLE_DIM)
			slot.add_theme_stylebox_override(&"panel", _make_box_style(Color("#140f28ee") if filled else Color("#0c0918e8"), bcol, 2))
		)

		_ship_slot_nodes.append({"panel": slot, "icon": icon, "count": count, "accent": accent})


func _build_projectile_panel(parent: HBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL_DEEP, COL_PURPLE, 2))
	parent.add_child(frame)

	var pan := _create_pannable_canvas(&"projectiles", frame, Vector2(210, 195), Vector2(40, 40))
	var canvas: Control = pan["content"]

	var vb := VBoxContainer.new()
	vb.position = Vector2(10, 10)
	vb.size = Vector2(190, 175)
	vb.add_theme_constant_override(&"separation", 8)
	canvas.add_child(vb)

	# Minimal icon-only header bar (no text names!)
	vb.add_child(_make_header_bar(COL_YELLOW))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 10)
	vb.add_child(grid)

	# 5 Projectile Icons + Counts ONLY (Plasma, Nuke, Slugs, Ion Cells, Photonic)
	for pid in PROJECTILE_IDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		grid.add_child(row)

		var ic := TextureRect.new()
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.texture = _proj_icons.get(pid)
		row.add_child(ic)

		var lbl := Label.new()
		lbl.text = "%02d" % int(projectile_counts.get(pid, 0))
		lbl.add_theme_color_override(&"font_color", COL_TEXT)
		lbl.add_theme_font_size_override(&"font_size", 14)
		row.add_child(lbl)
		_proj_count_labels[pid] = lbl


func _build_fuel_health_panel(parent: HBoxContainer) -> void:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override(&"panel", _make_box_style(COL_PANEL_DEEP, COL_PURPLE, 2))
	parent.add_child(frame)

	var pan := _create_pannable_canvas(&"meters", frame, Vector2(210, 195), Vector2(40, 40))
	var canvas: Control = pan["content"]

	var vb := VBoxContainer.new()
	vb.position = Vector2(10, 10)
	vb.size = Vector2(190, 175)
	vb.add_theme_constant_override(&"separation", 8)
	canvas.add_child(vb)

	vb.add_child(_make_header_bar(COL_PURPLE))

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 12)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(body)

	# Left half: Health (discrete single-hit pips) & Fuel (vertical bar) matching hud.aseprite
	var bars_h := HBoxContainer.new()
	bars_h.add_theme_constant_override(&"separation", 10)
	body.add_child(bars_h)

	# Single-hit Health Bar (discrete stacked blocks)
	var hp_col := VBoxContainer.new()
	hp_col.add_theme_constant_override(&"separation", 4)
	hp_col.alignment = BoxContainer.ALIGNMENT_END
	bars_h.add_child(hp_col)

	var hp_frame := PanelContainer.new()
	hp_frame.custom_minimum_size = Vector2(24, 118)
	hp_frame.add_theme_stylebox_override(&"panel", _make_box_style(Color("#080712"), COL_MINT, 2))
	hp_col.add_child(hp_frame)

	var hp_pips_v := VBoxContainer.new()
	hp_pips_v.add_theme_constant_override(&"separation", 3)
	var hp_m := MarginContainer.new()
	hp_m.add_theme_constant_override(&"margin_left", 3)
	hp_m.add_theme_constant_override(&"margin_right", 3)
	hp_m.add_theme_constant_override(&"margin_top", 3)
	hp_m.add_theme_constant_override(&"margin_bottom", 3)
	hp_frame.add_child(hp_m)
	hp_m.add_child(hp_pips_v)

	_health_pip_rects.clear()
	for _pi in range(health_max_hits):
		var pip := ColorRect.new()
		pip.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pip.color = COL_MINT
		hp_pips_v.add_child(pip)
		_health_pip_rects.append(pip)

	# Fuel Bar
	var fuel_frame := PanelContainer.new()
	fuel_frame.custom_minimum_size = Vector2(24, 118)
	fuel_frame.add_theme_stylebox_override(&"panel", _make_box_style(Color("#080712"), COL_YELLOW, 2))
	bars_h.add_child(fuel_frame)

	var fuel_bg := Control.new()
	fuel_bg.clip_contents = true
	fuel_frame.add_child(fuel_bg)
	_fuel_fill_bar = ColorRect.new()
	_fuel_fill_bar.color = COL_YELLOW
	fuel_bg.add_child(_fuel_fill_bar)

	# Right half: Cosmetic Teethed Hangar-Door Inlets (click to cycle hangar door close -> fill!)
	var inlets_v := VBoxContainer.new()
	inlets_v.add_theme_constant_override(&"separation", 14)
	inlets_v.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(inlets_v)

	# Health Inlet + Health Icon
	var hp_inlet_row := HBoxContainer.new()
	hp_inlet_row.add_theme_constant_override(&"separation", 6)
	inlets_v.add_child(hp_inlet_row)
	_health_inlet_ctrl = _make_teethed_door_inlet(COL_MINT, func() -> float: return _health_door_phase, func() -> void:
		if not _health_door_active:
			_health_door_active = true
			_health_door_phase = 0.01
	)
	hp_inlet_row.add_child(_health_inlet_ctrl)
	hp_inlet_row.add_child(_make_small_icon(_icon_health, 20))

	# Fuel Inlet + Fuel Icon
	var fl_inlet_row := HBoxContainer.new()
	fl_inlet_row.add_theme_constant_override(&"separation", 6)
	inlets_v.add_child(fl_inlet_row)
	_fuel_inlet_ctrl = _make_teethed_door_inlet(COL_YELLOW, func() -> float: return _fuel_door_phase, func() -> void:
		if not _fuel_door_active:
			_fuel_door_active = true
			_fuel_door_phase = 0.01
	)
	fl_inlet_row.add_child(_fuel_inlet_ctrl)
	fl_inlet_row.add_child(_make_small_icon(_icon_fuel, 20))

	call_deferred(&"_refresh_meters")


func _make_teethed_door_inlet(accent_col: Color, get_phase: Callable, on_trigger: Callable) -> Control:
	var door := Control.new()
	door.custom_minimum_size = Vector2(44, 44)
	door.mouse_filter = Control.MOUSE_FILTER_STOP
	door.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			on_trigger.call()
	)
	door.draw.connect(func() -> void:
		var sz := door.size
		var phase: float = float(get_phase.call())
		# Smooth ping-pong 0 -> 1 (interlocked at middle) -> 0 (open)
		var close_t: float = phase if phase <= 1.0 else (2.0 - phase)
		close_t = clampf(close_t, 0.0, 1.0)

		# Outer housing frame
		door.draw_rect(Rect2(Vector2.ZERO, sz), COL_PANEL_DEEP, true)
		# Interior energy core visible when open
		var core_pad := 10.0
		door.draw_rect(Rect2(core_pad, core_pad, sz.x - core_pad * 2.0, sz.y - core_pad * 2.0), Color(accent_col, 0.35 + close_t * 0.4), true)
		door.draw_rect(Rect2(core_pad + 4.0, core_pad + 4.0, sz.x - (core_pad + 4.0) * 2.0, sz.y - (core_pad + 4.0) * 2.0), accent_col, true)

		# Interlocking top & bottom teethed hangar doors closing simultaneously to the middle!
		var mid_y := floorf(sz.y * 0.5)
		var inner_x0 := 3.0
		var inner_w := sz.x - 6.0
		var tooth_count := 4
		var tooth_w := inner_w / float(tooth_count)
		var tooth_h := 6.0
		var travel := (mid_y - 3.0) * close_t

		for ti in range(tooth_count):
			var tx := floorf(inner_x0 + float(ti) * tooth_w)
			var tw := ceilf(tooth_w)
			var top_tooth: float = tooth_h if (ti % 2 == 0) else 0.0
			var bot_tooth: float = tooth_h if (ti % 2 == 1) else 0.0

			var top_h := clampf(4.0 + travel + top_tooth * close_t, 4.0, mid_y + (tooth_h * 0.5 if ti % 2 == 0 else -tooth_h * 0.5) - 2.0)
			var bot_top := clampf(sz.y - 4.0 - travel - bot_tooth * close_t, mid_y + (tooth_h * 0.5 if ti % 2 == 0 else -tooth_h * 0.5) - 2.0, sz.y - 4.0)

			# Top jaw tooth
			door.draw_rect(Rect2(tx, 2.0, tw, top_h), Color("#362b54"), true)
			door.draw_rect(Rect2(tx, 2.0 + top_h - 2.0, tw, 2.0), accent_col if close_t > 0.1 else COL_PURPLE_BRIGHT, true)
			# Bottom jaw tooth
			door.draw_rect(Rect2(tx, bot_top, tw, sz.y - 2.0 - bot_top), Color("#362b54"), true)
			door.draw_rect(Rect2(tx, bot_top, tw, 2.0), accent_col if close_t > 0.1 else COL_PURPLE_BRIGHT, true)

		# Crisp 2px outer border
		door.draw_rect(Rect2(0, 0, sz.x, 2), COL_PURPLE, true)
		door.draw_rect(Rect2(0, sz.y - 2, sz.x, 2), COL_PURPLE, true)
		door.draw_rect(Rect2(0, 0, 2, sz.y), COL_PURPLE, true)
		door.draw_rect(Rect2(sz.x - 2, 0, 2, sz.y), COL_PURPLE, true)
	)
	return door


# --------------------------------------------------
# PANNABLE SUB-PANEL ENGINE (EVERY HUD PANEL PANS WITHIN ITSELF)
# --------------------------------------------------

func _create_pannable_canvas(
	panel_id: StringName,
	parent_frame: PanelContainer,
	content_size: Vector2,
	max_pan_offset: Vector2
) -> Dictionary:
	var clip_vp := Control.new()
	clip_vp.clip_contents = true
	clip_vp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_vp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_vp.mouse_filter = Control.MOUSE_FILTER_STOP
	parent_frame.add_child(clip_vp)

	var content := Control.new()
	content.size = content_size
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	clip_vp.add_child(content)

	var state := {
		"viewport": clip_vp,
		"content": content,
		"pan": Vector2.ZERO,
		"max_pan": max_pan_offset,
		"dragging": false,
		"last": Vector2.ZERO,
	}
	_pan_panels[panel_id] = state

	var center_fn := func() -> void:
		var s: Dictionary = _pan_panels[panel_id]
		var vp_sz: Vector2 = (s["viewport"] as Control).size
		var c_sz: Vector2 = (s["content"] as Control).size
		var base := ((vp_sz - c_sz) * 0.5).floor()
		(s["content"] as Control).position = (base + (s["pan"] as Vector2)).floor()

	clip_vp.resized.connect(center_fn)
	clip_vp.gui_input.connect(func(ev: InputEvent) -> void:
		var s: Dictionary = _pan_panels[panel_id]
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
				if mb.double_click and mb.pressed:
					s["pan"] = Vector2.ZERO
					center_fn.call()
				s["dragging"] = mb.pressed
				s["last"] = mb.position
				clip_vp.accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				s["pan"] = Vector2.ZERO
				center_fn.call()
				clip_vp.accept_event()
		elif ev is InputEventMouseMotion and bool(s["dragging"]):
			var mm := ev as InputEventMouseMotion
			var delta_p: Vector2 = mm.position - (s["last"] as Vector2)
			s["last"] = mm.position
			var mp: Vector2 = s["max_pan"]
			var next_pan: Vector2 = (s["pan"] as Vector2) + delta_p
			next_pan.x = clampf(next_pan.x, -mp.x, mp.x)
			next_pan.y = clampf(next_pan.y, -mp.y, mp.y)
			s["pan"] = next_pan
			center_fn.call()
			clip_vp.accept_event()
	)
	call_deferred(&"_center_all_pan_panels")
	return state


func _center_all_pan_panels() -> void:
	for s in _pan_panels.values():
		var vp_sz: Vector2 = (s["viewport"] as Control).size
		var c_sz: Vector2 = (s["content"] as Control).size
		var base := ((vp_sz - c_sz) * 0.5).floor()
		(s["content"] as Control).position = (base + (s["pan"] as Vector2)).floor()


# --------------------------------------------------
# DATA SYNC: INVENTORY, QUESTS, METERS & PLANET SHADER SEED
# --------------------------------------------------

func _on_inventory_changed(_res_type: StringName, _new_amount: int, _delta: int) -> void:
	_refresh_cargo_slots()
	_refresh_quests_panel()


func _refresh_cargo_slots() -> void:
	if _ship_slot_nodes.is_empty():
		return

	var entries: Array[Dictionary] = []
	if Inventory != null:
		for res_type in Inventory.items.keys():
			var remaining: int = int(Inventory.items[res_type])
			while remaining > 0 and entries.size() < _ship_slot_nodes.size():
				var stack := mini(remaining, max_stack_size)
				entries.append({"type": res_type, "amount": stack})
				remaining -= stack

	for i in range(_ship_slot_nodes.size()):
		var sn: Dictionary = _ship_slot_nodes[i]
		var panel := sn["panel"] as PanelContainer
		var icon := sn["icon"] as TextureRect
		var count := sn["count"] as Label
		var accent: Color = sn["accent"]

		if i < entries.size():
			var e := entries[i]
			var rt: StringName = e["type"]
			icon.texture = _resource_icons.get(rt, _resource_icons.get(&"ferrum"))
			icon.visible = true
			count.text = str(e["amount"])
			count.visible = true
			var bcol := COL_YELLOW if i == _selected_slot_idx else accent
			panel.add_theme_stylebox_override(&"panel", _make_box_style(Color("#15102aee"), bcol, 2))
		else:
			icon.visible = false
			count.visible = false
			var bcol := COL_YELLOW if i == _selected_slot_idx else COL_PURPLE_DIM
			panel.add_theme_stylebox_override(&"panel", _make_box_style(Color("#0c0918e8"), bcol, 2))


func _refresh_meters() -> void:
	# Single-hit Health pips (filled from bottom up)
	var total := _health_pip_rects.size()
	for i in range(total):
		var pip_from_bottom := total - 1 - i
		var active := pip_from_bottom < health_hits
		_health_pip_rects[i].color = COL_MINT if active else Color("#18132b")

	if _fuel_fill_bar != null and _fuel_fill_bar.get_parent() is Control:
		var p_sz := (_fuel_fill_bar.get_parent() as Control).size
		var fill_h := floorf(p_sz.y * clampf(fuel_ratio, 0.0, 1.0))
		_fuel_fill_bar.position = Vector2(2, p_sz.y - fill_h)
		_fuel_fill_bar.size = Vector2(maxf(p_sz.x - 4.0, 2.0), fill_h)


func _refresh_quests_panel() -> void:
	if _quest_list_box == null:
		return
	for ch in _quest_list_box.get_children():
		ch.queue_free()

	var p_type := str(_inspected_planet.get("type", "earth")).to_upper().replace("_", " ")
	var p_sec := str(_inspected_planet.get("sector_name", "SECTOR"))
	var p_zone := str(_inspected_planet.get("zone", "goldilocks")).to_upper()
	var p_seed := int(_inspected_planet.get("seed", 0))

	var shown_any := false
	if QuestManager != null and "active_quests" in QuestManager:
		var raw_quests: Variant = QuestManager.active_quests
		var quest_list: Array = raw_quests.values() if raw_quests is Dictionary else (raw_quests as Array if raw_quests is Array else [])
		for q in quest_list:
			if q == null or not ("title" in q):
				continue
			shown_any = true
			var row := HBoxContainer.new()
			var title_lbl := Label.new()
			title_lbl.text = "> " + str(q.title)
			title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title_lbl.add_theme_color_override(&"font_color", COL_TEXT)
			title_lbl.add_theme_font_size_override(&"font_size", 11)
			row.add_child(title_lbl)

			var rew := Label.new()
			rew.text = "250 C"
			rew.add_theme_color_override(&"font_color", COL_YELLOW)
			rew.add_theme_font_size_override(&"font_size", 11)
			row.add_child(rew)
			_quest_list_box.add_child(row)

	if not shown_any:
		var placeholder_rows := [
			["> ORBITAL SURVEY", "100 C"],
			["> MINERAL EXTRACTION", "200 C"],
			["> RELAY CALIBRATION", "500 C"],
		]
		for pr in placeholder_rows:
			var row := HBoxContainer.new()
			var tl := Label.new()
			tl.text = pr[0]
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tl.add_theme_color_override(&"font_color", COL_TEXT)
			tl.add_theme_font_size_override(&"font_size", 11)
			row.add_child(tl)
			var rl := Label.new()
			rl.text = pr[1]
			rl.add_theme_color_override(&"font_color", COL_YELLOW)
			rl.add_theme_font_size_override(&"font_size", 11)
			row.add_child(rl)
			_quest_list_box.add_child(row)

	if _quest_info_label != null:
		_quest_info_label.text = "%s // %s\nZONE: %s\nTOPO SEED: #%04X" % [p_sec, p_type, p_zone, absi(p_seed) % 0xFFFF]


func _on_sell_clicked() -> void:
	if _sell_feedback_label != null:
		_sell_feedback_label.text = "+ TRADE CHANNEL READY"


func _sync_inspected_planet_from_world() -> void:
	if world_ref == null or ship_ref == null or not ("system_records" in world_ref):
		return
	var ship_pos: Vector2 = ship_ref.global_position
	var best_dist_sq := INF
	var best_body: Dictionary = {}
	var best_sector_name: String = "SECTOR"

	for record in world_ref.system_records:
		var sys_pos: Vector2 = record["world_pos"]
		if ship_pos.distance_squared_to(sys_pos) > 35000.0 * 35000.0:
			continue
		var sys_data: Dictionary = world_ref.get_system_map_data(record)
		var bodies: Array = sys_data.get("bodies", [])
		for b_idx in range(1, bodies.size()):
			var b: Dictionary = bodies[b_idx]
			if str(b.get("class", "")) != "planet":
				continue
			var b_world: Vector2 = sys_pos + (b.get("pos", Vector2.ZERO) as Vector2)
			var d_sq := ship_pos.distance_squared_to(b_world)
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				best_body = b
				best_sector_name = str(record.get("name", "SECTOR"))

	if not best_body.is_empty():
		inspect_planet(best_body, best_sector_name)


func _apply_topo_planet_uniforms() -> void:
	if _topo_mat == null:
		return
	var p_type: String = str(_inspected_planet.get("type", "earth"))
	var raw_seed: int = int(_inspected_planet.get("seed", 4123))

	# Exact same seed & axial tilt RNG sequence as celestial_body.gd!
	var rng := RandomNumberGenerator.new()
	rng.seed = raw_seed
	var shader_seed: float = rng.randf_range(1.5, 85.0)
	var planet_tilt: float = rng.randf_range(0.0, TAU)

	var anim_mult: float = 1.0
	if UniverseGenerator != null and UniverseGenerator.has_method(&"get_body_render_config"):
		var cfg: Dictionary = UniverseGenerator.get_body_render_config(p_type)
		anim_mult = maxf(float(cfg.get("anim_speed", 1.0)), 0.0)
	var eff_roll_speed: float = 0.015 * anim_mult

	# Single signature color per planet (exact match to minimap & galaxy map palette)
	var mode := 0
	var p_col := Color("#48c98e")
	match p_type:
		"earth", "earth_like":
			mode = 0; p_col = Color("#48c98e")
		"purple_earth":
			mode = 0; p_col = Color("#be86f7")
		"rocky", "mercury_like":
			mode = 1; p_col = Color("#d99a62")
		"moon":
			mode = 1; p_col = Color("#a2a8c2")
		"desert":
			mode = 2; p_col = Color("#ebc060")
		"lava":
			mode = 3; p_col = Color("#ed5c3b")
		"lava_veins":
			mode = 3; p_col = Color("#f57442")
		"ice":
			mode = 4; p_col = Color("#7cdcf5")
		"ice_wind":
			mode = 4; p_col = Color("#a4e6ff")
		"uranium":
			mode = 5; p_col = Color("#76e85c")
		"gas_giant":
			mode = 6; p_col = Color("#c686f2")
		"gas_giant_vortex":
			mode = 6; p_col = Color("#8f6ef5")

	_topo_mat.set_shader_parameter(&"pixels", topo_pixels)
	_topo_mat.set_shader_parameter(&"contour_shells", topo_contour_shells)
	_topo_mat.set_shader_parameter(&"relief_height", topo_relief_height)
	_topo_mat.set_shader_parameter(&"line_thickness", topo_line_thickness)
	_topo_mat.set_shader_parameter(&"circle_rim_alpha", topo_circle_rim_alpha)
	_topo_mat.set_shader_parameter(&"seed", shader_seed)
	_topo_mat.set_shader_parameter(&"rotation", planet_tilt)
	_topo_mat.set_shader_parameter(&"roll_speed", eff_roll_speed)
	_topo_mat.set_shader_parameter(&"use_engine_time", true)
	_topo_mat.set_shader_parameter(&"planet_mode", mode)
	_topo_mat.set_shader_parameter(&"has_ring", bool(_inspected_planet.get("has_ring", false)))
	_topo_mat.set_shader_parameter(&"planet_color", p_col)

# --------------------------------------------------
# ICONS & COMPACT STYLE HELPERS
# --------------------------------------------------

func _make_box_style(bg: Color, border: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(2)
	return sb


func _make_header_bar(accent_col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 6)
	r.color = Color(accent_col, 0.78)
	return r


func _make_small_icon(tex: Texture2D, px: int) -> TextureRect:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(px, px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.texture = tex
	return tr


func _make_icon_price_slot(tex: Texture2D, price: String, border_col: Color) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 3)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER

	var box := PanelContainer.new()
	box.custom_minimum_size = Vector2(46, 46)
	box.add_theme_stylebox_override(&"panel", _make_box_style(Color("#0c091a"), border_col, 2))
	vb.add_child(box)

	var m := MarginContainer.new()
	m.add_theme_constant_override(&"margin_left", 7)
	m.add_theme_constant_override(&"margin_right", 7)
	m.add_theme_constant_override(&"margin_top", 7)
	m.add_theme_constant_override(&"margin_bottom", 7)
	box.add_child(m)
	m.add_child(_make_small_icon(tex, 28))

	var lbl := Label.new()
	lbl.text = price
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_color_override(&"font_color", COL_YELLOW)
	lbl.add_theme_font_size_override(&"font_size", 11)
	vb.add_child(lbl)
	return vb


func _make_tech_placeholder_icon(idx: int, col: Color) -> ImageTexture:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in range(2, 10):
		img.set_pixel(i, 2, col)
		img.set_pixel(i, 9, col)
		img.set_pixel(2, i, col)
		img.set_pixel(9, i, col)
	if idx % 2 == 0:
		for i in range(4, 8):
			img.set_pixel(i, i, COL_YELLOW)
			img.set_pixel(11 - i, i, COL_YELLOW)
	else:
		for i in range(4, 8):
			img.set_pixel(5, i, COL_YELLOW)
			img.set_pixel(6, i, COL_YELLOW)
			img.set_pixel(i, 5, COL_YELLOW)
			img.set_pixel(i, 6, COL_YELLOW)
	return ImageTexture.create_from_image(img)


func _load_icons() -> void:
	# Load custom 16x16 projectile & status PNGs from assets/pda/
	for pid in PROJECTILE_IDS:
		var path := "res://assets/pda/icon_proj_%s.png" % str(pid)
		if ResourceLoader.exists(path):
			_proj_icons[pid] = load(path) as Texture2D

	if ResourceLoader.exists("res://assets/pda/icon_health.png"):
		_icon_health = load("res://assets/pda/icon_health.png") as Texture2D
	if ResourceLoader.exists("res://assets/pda/icon_fuel.png"):
		_icon_fuel = load("res://assets/pda/icon_fuel.png") as Texture2D

	# Built-in 12x12 pixel icons for all 7 mined resources
	_resource_icons[&"silica"] = _make_pixel_icon([
		"000004400000","000034430000","000034320000","000344321000",
		"000334321000","003344321100","003443221100","034432221110",
		"033322211110","011111111110","000000000000","000000000000",
	], [Color("#0e54af"), Color("#20a2f5"), Color("#7ae5ff"), Color("#edfdff")])
	_resource_icons[&"ferrum"] = _make_pixel_icon([
		"000004400000","000444444000","044443344440","034433334420",
		"033444444220","033334422210","023334422110","022334421110",
		"002234411100","000224411000","000004400000","000000000000",
	], [Color("#1e2532"), Color("#4c5a6e"), Color("#93a4ba"), Color("#f2f8ff")])
	_resource_icons[&"oxa"] = _make_pixel_icon([
		"000034430000","003444432200","034433332210","044320023210",
		"343200002221","333000001221","232000001221","222100002211",
		"022210012110","012222221110","001122211100","000011110000",
	], [Color("#3f0e73"), Color("#7a20c8"), Color("#199efa"), Color("#8cebff")])
	_resource_icons[&"ndymium"] = _make_pixel_icon([
		"000003300000","000033220000","000333221000","003332221100",
		"033444442110","034444444110","022444421110","002222211100",
		"000222111000","000012110000","000001100000","000000000000",
	], [Color("#222936"), Color("#525e70"), Color("#b8c4d4"), Color("#29b6ff")])
	_resource_icons[&"hydro"] = _make_pixel_icon([
		"000033220000","003444322100","034443322110","034433222110",
		"344332221111","333322211111","233222111111","222221111111",
		"022211111110","012111111110","001111111100","000011110000",
	], [Color("#052e47"), Color("#07637c"), Color("#0ea8a7"), Color("#3fe2c6")])
	_resource_icons[&"nevun"] = _make_pixel_icon([
		"000004400000","000044440000","000444333000","003433333200",
		"003334433200","003333332200","002333222100","002222221100",
		"000222211000","000012110000","000001100000","000000000000",
	], [Color("#52119e"), Color("#ad25f1"), Color("#13da6e"), Color("#ffe620")])
	_resource_icons[&"aurum"] = _make_pixel_icon([
		"000034430000","003444443200","034444433210","034444332210",
		"334433322211","333333222111","233322221111","222222111111",
		"022221111110","012211111110","001111111100","000011110000",
	], [Color("#5e2807"), Color("#be640c"), Color("#f5af18"), Color("#ffe852")])


func _make_pixel_icon(pattern: Array, palette: Array[Color]) -> ImageTexture:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(12):
		var row: String = str(pattern[y])
		for x in range(12):
			var idx: int = int(row[x])
			if idx > 0 and idx <= palette.size():
				img.set_pixel(x, y, palette[idx - 1])
	return ImageTexture.create_from_image(img)
