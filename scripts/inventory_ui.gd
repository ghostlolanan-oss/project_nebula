extends Control
class_name InventoryUI

const GRID_SIZE: int = 5
const TOTAL_SLOTS: int = GRID_SIZE * GRID_SIZE

# Neon-green sci-fi terminal palette
const COL_BG := Color("#041108e6")
const COL_SLOT_EMPTY := Color("#071c0dd9")
const COL_SLOT_FILLED := Color("#0b2e16f0")
const COL_NEON := Color("#39ff14")
const COL_NEON_DIM := Color("#1a7a1f")
const COL_NEON_SOFT := Color("#9cff8a")

@export var toggle_action: StringName = &"inventory" # Matches your Input Map action name (falls back to I)
@export var slot_pixel_size: int = 60
@export var max_stack_size: int = 99

var _panel: PanelContainer
var _title_label: Label
var _info_label: Label
var _slot_panels: Array[PanelContainer] = []
var _slot_icons: Array[TextureRect] = []
var _slot_counts: Array[Label] = []
var _slot_items: Array[Dictionary] = []

var _style_slot_empty: StyleBoxFlat
var _style_slot_filled: StyleBoxFlat
var _style_slot_hover: StyleBoxFlat
var _ore_icons: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_styles()
	_build_ore_icons()
	_build_ui()

	# Start closed
	_panel.visible = false

	Inventory.inventory_changed.connect(_on_inventory_changed)
	refresh_grid()


func _unhandled_input(event: InputEvent) -> void:
	var pressed_toggle := false
	if InputMap.has_action(toggle_action):
		pressed_toggle = event.is_action_pressed(toggle_action)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I:
		pressed_toggle = true

	if pressed_toggle:
		toggle_inventory()
		get_viewport().set_input_as_handled()
	elif _panel.visible and event.is_action_pressed(&"ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()


func toggle_inventory() -> void:
	set_open(not _panel.visible)


func set_open(open: bool) -> void:
	_panel.visible = open
	mouse_filter = Control.MOUSE_FILTER_STOP if open else Control.MOUSE_FILTER_IGNORE
	if open:
		refresh_grid()


func _on_inventory_changed(_resource_type: StringName, _new_amount: int, _delta: int) -> void:
	refresh_grid()


func refresh_grid() -> void:
	# Convert collected totals into stacked 5x5 grid entries
	var entries: Array[Dictionary] = []
	for res_type in Inventory.items.keys():
		var remaining: int = int(Inventory.items[res_type])
		while remaining > 0 and entries.size() < TOTAL_SLOTS:
			var stack := mini(remaining, max_stack_size)
			entries.append({
				"type": res_type,
				"amount": stack,
			})
			remaining -= stack

	_slot_items.resize(TOTAL_SLOTS)

	for i in range(TOTAL_SLOTS):
		if i < entries.size():
			var entry := entries[i]
			var res_type: StringName = entry["type"]
			_slot_items[i] = entry
			_slot_panels[i].add_theme_stylebox_override(&"panel", _style_slot_filled)
			_slot_icons[i].texture = _ore_icons.get(res_type, _ore_icons[&"gray"])
			_slot_icons[i].visible = true
			_slot_counts[i].text = str(entry["amount"])
			_slot_counts[i].visible = true
		else:
			_slot_items[i] = {}
			_slot_panels[i].add_theme_stylebox_override(&"panel", _style_slot_empty)
			_slot_icons[i].visible = false
			_slot_counts[i].visible = false

	_title_label.text = "CARGO HOLD  [%d/%d]" % [entries.size(), TOTAL_SLOTS]


func _build_ui() -> void:
	# Centered outer neon frame
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = COL_BG
	frame_style.border_color = COL_NEON
	frame_style.set_border_width_all(2)
	frame_style.set_corner_radius_all(4)
	frame_style.shadow_color = Color(COL_NEON.r, COL_NEON.g, COL_NEON.b, 0.28)
	frame_style.shadow_size = 10
	_panel.add_theme_stylebox_override(&"panel", frame_style)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override(&"margin_left", 16)
	margin.add_theme_constant_override(&"margin_right", 16)
	margin.add_theme_constant_override(&"margin_top", 14)
	margin.add_theme_constant_override(&"margin_bottom", 14)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(vbox)

	# Header bar
	var header := HBoxContainer.new()
	vbox.add_child(header)

	_title_label = Label.new()
	_title_label.text = "CARGO HOLD  [0/25]"
	_title_label.add_theme_color_override(&"font_color", COL_NEON)
	_title_label.add_theme_font_size_override(&"font_size", 16)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)

	var hint := Label.new()
	hint.text = "[I] CLOSE"
	hint.add_theme_color_override(&"font_color", COL_NEON_DIM)
	hint.add_theme_font_size_override(&"font_size", 12)
	header.add_child(hint)

	# 5x5 Grid
	var grid := GridContainer.new()
	grid.columns = GRID_SIZE
	grid.add_theme_constant_override(&"h_separation", 6)
	grid.add_theme_constant_override(&"v_separation", 6)
	vbox.add_child(grid)

	for i in range(TOTAL_SLOTS):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(slot_pixel_size, slot_pixel_size)
		slot.add_theme_stylebox_override(&"panel", _style_slot_empty)
		slot.mouse_entered.connect(_on_slot_hovered.bind(i))
		slot.mouse_exited.connect(_on_slot_unhovered.bind(i))
		grid.add_child(slot)

		var inner := Control.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(inner)

		var icon := TextureRect.new()
		icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 8
		icon.offset_top = 6
		icon.offset_right = -8
		icon.offset_bottom = -12
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.visible = false
		inner.add_child(icon)

		var count := Label.new()
		count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count.offset_left = -36
		count.offset_top = -18
		count.offset_right = -4
		count.offset_bottom = -1
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		count.add_theme_color_override(&"font_color", COL_NEON_SOFT)
		count.add_theme_font_size_override(&"font_size", 13)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.visible = false
		inner.add_child(count)

		_slot_panels.append(slot)
		_slot_icons.append(icon)
		_slot_counts.append(count)

	# Footer status line (shows hovered item name)
	_info_label = Label.new()
	_info_label.text = "HOVER SLOT TO INSPECT"
	_info_label.add_theme_color_override(&"font_color", COL_NEON_DIM)
	_info_label.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_info_label)


func _on_slot_hovered(idx: int) -> void:
	_slot_panels[idx].add_theme_stylebox_override(&"panel", _style_slot_hover)
	if idx < _slot_items.size() and not _slot_items[idx].is_empty():
		var res_type: StringName = _slot_items[idx]["type"]
		var amount: int = _slot_items[idx]["amount"]
		var display_name: String = Inventory.RESOURCE_DATA.get(res_type, {}).get("name", str(res_type).capitalize())
		_info_label.text = "> %s  x%d" % [display_name.to_upper(), amount]
		_info_label.add_theme_color_override(&"font_color", COL_NEON)
	else:
		_info_label.text = "> EMPTY SLOT"
		_info_label.add_theme_color_override(&"font_color", COL_NEON_DIM)


func _on_slot_unhovered(idx: int) -> void:
	var has_item := idx < _slot_items.size() and not _slot_items[idx].is_empty()
	_slot_panels[idx].add_theme_stylebox_override(&"panel", _style_slot_filled if has_item else _style_slot_empty)
	_info_label.text = "HOVER SLOT TO INSPECT"
	_info_label.add_theme_color_override(&"font_color", COL_NEON_DIM)


func _build_styles() -> void:
	_style_slot_empty = StyleBoxFlat.new()
	_style_slot_empty.bg_color = COL_SLOT_EMPTY
	_style_slot_empty.border_color = COL_NEON_DIM
	_style_slot_empty.set_border_width_all(1)
	_style_slot_empty.set_corner_radius_all(2)

	_style_slot_filled = StyleBoxFlat.new()
	_style_slot_filled.bg_color = COL_SLOT_FILLED
	_style_slot_filled.border_color = COL_NEON
	_style_slot_filled.set_border_width_all(2)
	_style_slot_filled.set_corner_radius_all(2)

	_style_slot_hover = StyleBoxFlat.new()
	_style_slot_hover.bg_color = Color("#124722f5")
	_style_slot_hover.border_color = COL_NEON_SOFT
	_style_slot_hover.set_border_width_all(2)
	_style_slot_hover.set_corner_radius_all(2)


func _build_ore_icons() -> void:
	_ore_icons[&"gray"] = _make_pixel_ore_icon([
		Color("#1c1f26"),
		Color("#4a5263"),
		Color("#8d99b0"),
		Color("#d5deed"),
	])
	_ore_icons[&"gold"] = _make_pixel_ore_icon([
		Color("#3b2108"),
		Color("#966114"),
		Color("#e8b82e"),
		Color("#fff6b3"),
	])


func _make_pixel_ore_icon(palette: Array[Color]) -> ImageTexture:
	# 12x12 pixel-art ore chunk pattern (0 = transparent, 1..4 = dark to highlight)
	const PATTERN := [
		"000011100000",
		"000134310000",
		"001344321000",
		"013433222100",
		"013322332100",
		"123223432210",
		"122233322110",
		"122222221100",
		"012222111000",
		"001121100000",
		"000011000000",
		"000000000000",
	]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(12):
		var row: String = PATTERN[y]
		for x in range(12):
			var idx := int(row[x])
			if idx > 0:
				img.set_pixel(x, y, palette[idx - 1])
	return ImageTexture.create_from_image(img)
