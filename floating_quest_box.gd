class_name FloatingQuestBox
extends Node2D

signal quest_turned_in(quest_id: StringName)

@export var box_size: Vector2 = Vector2(300.0, 145.0)
@export var expand_duration: float = 0.45
@export var color_bg: Color = Color(0.05, 0.08, 0.12, 0.86)
@export var color_bg_hover: Color = Color(0.09, 0.18, 0.22, 0.94)
@export var color_border_idle: Color = Color(0.32, 0.80, 0.72, 0.90)
@export var color_border_ready: Color = Color(0.35, 1.0, 0.58, 1.0)
@export var color_border_missing: Color = Color(0.95, 0.68, 0.25, 1.0)
@export var color_border_done: Color = Color(0.45, 0.85, 1.0, 0.90)

@onready var anchor_line: Line2D = $AnchorLine
@onready var interact_area: Area2D = $InteractArea
@onready var interact_shape: CollisionShape2D = $InteractArea/CollisionShape2D

var quest_data: QuestData
var _planet_radius: float = 600.0
var _player_inside: bool = false
var _expand_t: float = 0.0
var _is_expanded: bool = false
var _panel_root: Control
var _title_label: Label
var _body_label: Label
var _prompt_label: Label
var _bg_rect: ColorRect
var _border_line: Line2D


func _ready() -> void:
	# Effective z is above planets (-3) and right under PlayerShip (0) so ship flies over it
	z_index = 0

	interact_area.collision_layer = 0
	interact_area.collision_mask = 1 # Layer 1 = Player
	interact_area.monitoring = true
	interact_area.monitorable = false # Projectiles ignore the textbox
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)

	var rect_shape := RectangleShape2D.new()
	rect_shape.size = box_size
	interact_shape.shape = rect_shape
	interact_shape.position = Vector2.ZERO

	_build_box_ui()

	QuestManager.quest_updated.connect(_on_quest_changed)
	QuestManager.quest_completed.connect(_on_quest_changed)


func setup(p_quest: QuestData, p_planet_radius: float, p_offset: Vector2) -> void:
	quest_data = p_quest
	_planet_radius = p_planet_radius
	position = p_offset

	QuestManager.start_quest(quest_data)
	_update_anchor_line()
	_refresh_text_and_style()
	play_expand_animation()


func play_expand_animation() -> void:
	_expand_t = 0.0
	_is_expanded = false
	_panel_root.scale = Vector2(0.02, 0.06)
	_title_label.modulate.a = 0.0
	_body_label.modulate.a = 0.0
	_prompt_label.modulate.a = 0.0

	var tw := create_tween()
	# Step 1: Expand width, then height (tactical terminal unfold)
	tw.tween_property(_panel_root, "scale", Vector2(1.0, 0.08), expand_duration * 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_panel_root, "scale", Vector2.ONE, expand_duration * 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		_is_expanded = true
		var fade := create_tween().set_parallel(true)
		fade.tween_property(_title_label, "modulate:a", 1.0, 0.18)
		fade.tween_property(_body_label, "modulate:a", 1.0, 0.22)
		fade.tween_property(_prompt_label, "modulate:a", 1.0, 0.22)
	)


func _unhandled_input(event: InputEvent) -> void:
	if not _player_inside or not _is_expanded or quest_data == null:
		return
	if not _is_interact_pressed(event):
		return

	if QuestManager.is_active(quest_data.quest_id):
		if QuestManager.try_complete_quest(quest_data.quest_id):
			quest_turned_in.emit(quest_data.quest_id)
			_refresh_text_and_style()
			get_viewport().set_input_as_handled()


func _is_interact_pressed(event: InputEvent) -> bool:
	if InputMap.has_action(&"interact") and event.is_action_pressed(&"interact"):
		return true
	if InputMap.has_action(&"interact  ") and event.is_action_pressed(&"interact  "):
		return true
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E


func _build_box_ui() -> void:
	_panel_root = Control.new()
	_panel_root.name = "BoxRoot"
	_panel_root.size = box_size
	_panel_root.position = -box_size * 0.5
	_panel_root.pivot_offset = box_size * 0.5
	_panel_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_root)

	_bg_rect = ColorRect.new()
	_bg_rect.size = box_size
	_bg_rect.color = color_bg
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_root.add_child(_bg_rect)

	_border_line = Line2D.new()
	_border_line.width = 2.5
	_border_line.closed = true
	_border_line.points = PackedVector2Array([
		Vector2(0, 0),
		Vector2(box_size.x, 0),
		Vector2(box_size.x, box_size.y),
		Vector2(0, box_size.y),
	])
	_panel_root.add_child(_border_line)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(12, 10)
	vbox.size = box_size - Vector2(24, 20)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_root.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color("#6de0f2"))
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_size_override("font_size", 13)
	_body_label.add_theme_color_override("font_color", Color("#f0e6d8"))
	vbox.add_child(_body_label)

	_prompt_label = Label.new()
	_prompt_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_prompt_label)


func _update_anchor_line() -> void:
	if anchor_line == null:
		return
	# Planet center is at -position in FloatingQuestBox local space
	var planet_center_local := -position
	var dir_to_box := (-planet_center_local).normalized()
	var outline_pt := planet_center_local + dir_to_box * _planet_radius
	var box_corner := Vector2(-box_size.x * 0.5, box_size.y * 0.25)
	var elbow_pt := Vector2(box_corner.x - 45.0, box_corner.y)

	anchor_line.width = 2.0
	anchor_line.default_color = color_border_idle
	anchor_line.points = PackedVector2Array([outline_pt, elbow_pt, box_corner])


func _refresh_text_and_style() -> void:
	if quest_data == null or _title_label == null:
		return

	_title_label.text = quest_data.title

	if QuestManager.is_completed(quest_data.quest_id):
		_body_label.text = quest_data.completed_text
		_prompt_label.text = "[COMPLETE]"
		_prompt_label.add_theme_color_override("font_color", color_border_done)
		_border_line.default_color = color_border_done
		anchor_line.default_color = color_border_done
		_bg_rect.color = color_bg
		return

	var lines: PackedStringArray = [quest_data.description, ""]
	for res_type in quest_data.required_resources:
		var req: int = int(quest_data.required_resources[res_type])
		var cur: int = mini(Inventory.get_amount(res_type), req)
		var display_name: String = str(Inventory.RESOURCE_DATA.get(res_type, {}).get("name", str(res_type)))
		lines.append("- %s: %d / %d" % [display_name, cur, req])
	_body_label.text = "\n".join(lines)

	var ready := QuestManager.can_complete(quest_data.quest_id)
	if _player_inside:
		_bg_rect.color = color_bg_hover
		if ready:
			_border_line.default_color = color_border_ready
			anchor_line.default_color = color_border_ready
			_prompt_label.text = "[E] DEPOSIT RESOURCES & COMPLETE"
			_prompt_label.add_theme_color_override("font_color", color_border_ready)
		else:
			_border_line.default_color = color_border_missing
			anchor_line.default_color = color_border_missing
			_prompt_label.text = "COLLECT 5 OF EACH ORE TO DEPOSIT"
			_prompt_label.add_theme_color_override("font_color", color_border_missing)
	else:
		_bg_rect.color = color_bg
		var border_col := color_border_ready if ready else color_border_idle
		_border_line.default_color = border_col
		anchor_line.default_color = border_col
		_prompt_label.text = "FLY OVER BOX TO DEPOSIT" if ready else "IN PROGRESS"
		_prompt_label.add_theme_color_override("font_color", border_col)


func _on_body_entered(body: Node) -> void:
	if body.name == "PlayerShip" or body.is_in_group("player"):
		_player_inside = true
		_refresh_text_and_style()


func _on_body_exited(body: Node) -> void:
	if body.name == "PlayerShip" or body.is_in_group("player"):
		_player_inside = false
		_refresh_text_and_style()


func _on_quest_changed(q_id: StringName) -> void:
	if quest_data != null and q_id == quest_data.quest_id:
		_refresh_text_and_style()
