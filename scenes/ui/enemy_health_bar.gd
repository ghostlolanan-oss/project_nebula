class_name EnemyHealthBar
extends Node2D

const SHADER_PATH := "res://shaders/enemy_hp_bar.gdshader"

@export var bar_size: Vector2 = Vector2(50.0, 10.0)
@export var corner_radius: float = 4.0
@export var border_width: float = 1.0
@export var world_offset: Vector2 = Vector2(0.0, -44.0)
@export var show_when_full: bool = true
@export var trail_delay: float = 0.16
@export var trail_speed: float = 1.65

var _anchor: Node2D = null
var _bar_rect: ColorRect = null
var _mat: ShaderMaterial = null
var _style: StringName = &"hull"

var _hp_ratio: float = 1.0
var _trail_ratio: float = 1.0
var _trail_wait: float = 0.0
var _hit_flash: float = 0.0
var _deflect_flash: float = 0.0
var _force_hidden: bool = false

static var _cached_shader: Shader = null


static func attach_to(
	owner_node: Node,
	anchor_node: Node2D,
	max_hp_val: float,
	offset: Vector2 = Vector2(0.0, -44.0),
	initial_style: StringName = &"hull",
	visible_when_full: bool = true
) -> Node2D:
	if owner_node == null or not is_instance_valid(owner_node):
		return null
	var bar := EnemyHealthBar.new()
	bar.name = "EnemyHealthBar"
	bar.world_offset = offset
	bar.show_when_full = visible_when_full
	bar._anchor = anchor_node if is_instance_valid(anchor_node) else (owner_node as Node2D)
	bar._style = initial_style
	owner_node.add_child(bar)
	bar.set_health(max_hp_val, max_hp_val, false)
	return bar


func _ready() -> void:
	top_level = true
	z_index = 20
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	global_rotation = 0.0

	if _cached_shader == null and ResourceLoader.exists(SHADER_PATH):
		_cached_shader = load(SHADER_PATH) as Shader

	_bar_rect = ColorRect.new()
	_bar_rect.name = "HPBarRect"
	_bar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bar_rect.size = bar_size
	_bar_rect.position = -bar_size * 0.5
	add_child(_bar_rect)

	if _cached_shader != null:
		_mat = ShaderMaterial.new()
		_mat.shader = _cached_shader
		_mat.set_shader_parameter(&"bar_size", bar_size)
		_mat.set_shader_parameter(&"corner_radius", corner_radius)
		_mat.set_shader_parameter(&"border_width", border_width)
		_mat.set_shader_parameter(&"hp_ratio", _hp_ratio)
		_mat.set_shader_parameter(&"trail_ratio", _trail_ratio)
		_mat.set_shader_parameter(&"hit_flash", 0.0)
		_mat.set_shader_parameter(&"deflect_flash", 0.0)
		_bar_rect.material = _mat

	_apply_palette()
	_sync_transform()
	_sync_visibility()


func _process(delta: float) -> void:
	if _force_hidden:
		return

	if not is_instance_valid(_anchor):
		visible = false
		return

	_sync_transform()

	var dirty_mat := false
	if _trail_ratio > _hp_ratio:
		if _trail_wait > 0.0:
			_trail_wait = maxf(_trail_wait - delta, 0.0)
		else:
			_trail_ratio = move_toward(_trail_ratio, _hp_ratio, trail_speed * delta)
			dirty_mat = true
	elif _trail_ratio < _hp_ratio:
		_trail_ratio = _hp_ratio
		dirty_mat = true

	if _hit_flash > 0.0:
		_hit_flash = maxf(_hit_flash - delta * 7.2, 0.0)
		dirty_mat = true

	if _deflect_flash > 0.0:
		_deflect_flash = maxf(_deflect_flash - delta * 5.8, 0.0)
		dirty_mat = true

	if dirty_mat and _mat != null:
		_mat.set_shader_parameter(&"trail_ratio", _trail_ratio)
		_mat.set_shader_parameter(&"hit_flash", _hit_flash)
		_mat.set_shader_parameter(&"deflect_flash", _deflect_flash)


func set_anchor(anchor_node: Node2D) -> void:
	_anchor = anchor_node
	_sync_transform()


func set_health(current_hp_val: float, max_hp_val: float, flash_hit: bool = true) -> void:
	var new_ratio: float = clampf(current_hp_val / maxf(max_hp_val, 0.001), 0.0, 1.0)
	var took_damage: bool = new_ratio < _hp_ratio - 0.0005

	if took_damage:
		_trail_ratio = maxf(_trail_ratio, _hp_ratio)
		_trail_wait = trail_delay
		if flash_hit:
			_hit_flash = 1.0
	elif not flash_hit:
		_trail_ratio = new_ratio
		_trail_wait = 0.0

	_hp_ratio = new_ratio
	if _mat != null:
		_mat.set_shader_parameter(&"hp_ratio", _hp_ratio)
		_mat.set_shader_parameter(&"trail_ratio", _trail_ratio)
		_mat.set_shader_parameter(&"hit_flash", _hit_flash)

	_apply_palette()
	_sync_visibility()


func set_style(new_style: StringName) -> void:
	if _style == new_style:
		return
	_style = new_style
	_apply_palette()


func trigger_deflect_flash() -> void:
	_deflect_flash = 1.0
	if _mat != null:
		_mat.set_shader_parameter(&"deflect_flash", 1.0)


func hide_bar() -> void:
	_force_hidden = true
	visible = false


func show_bar() -> void:
	_force_hidden = false
	_sync_visibility()


func _sync_transform() -> void:
	if is_instance_valid(_anchor):
		global_position = (_anchor.global_position + world_offset).round()
		global_rotation = 0.0


func _sync_visibility() -> void:
	if _force_hidden or _hp_ratio <= 0.0:
		visible = false
		return
	visible = show_when_full or _hp_ratio < 0.999


func _apply_palette() -> void:
	if _mat == null:
		return

	match _style:
		&"shield":
			_mat.set_shader_parameter(&"border_color", Color(0.36, 0.72, 0.96, 0.96))
			_mat.set_shader_parameter(&"fill_color", Color(0.22, 0.72, 0.96, 1.0))
			_mat.set_shader_parameter(&"fill_hi_color", Color(0.64, 0.92, 1.00, 1.0))
			_mat.set_shader_parameter(&"fill_lo_color", Color(0.12, 0.42, 0.72, 1.0))
		&"detached":
			_mat.set_shader_parameter(&"border_color", Color(0.56, 0.46, 0.34, 0.94))
			_mat.set_shader_parameter(&"fill_color", Color(0.95, 0.55, 0.16, 1.0))
			_mat.set_shader_parameter(&"fill_hi_color", Color(1.00, 0.82, 0.46, 1.0))
			_mat.set_shader_parameter(&"fill_lo_color", Color(0.64, 0.28, 0.08, 1.0))
		&"shielded_hull":
			_mat.set_shader_parameter(&"border_color", Color(0.36, 0.74, 0.98, 0.96))
			_mat.set_shader_parameter(&"fill_color", Color(0.76, 0.30, 0.40, 1.0))
			_mat.set_shader_parameter(&"fill_hi_color", Color(0.92, 0.62, 0.72, 1.0))
			_mat.set_shader_parameter(&"fill_lo_color", Color(0.46, 0.16, 0.26, 1.0))
		_:
			# Standard enemy hull (war-crimson, shifts hotter below 30% HP)
			_mat.set_shader_parameter(&"border_color", Color(0.290, 0.447, 0.608, 0.95))
			if _hp_ratio <= 0.30:
				_mat.set_shader_parameter(&"fill_color", Color(0.98, 0.34, 0.16, 1.0))
				_mat.set_shader_parameter(&"fill_hi_color", Color(1.00, 0.68, 0.36, 1.0))
				_mat.set_shader_parameter(&"fill_lo_color", Color(0.66, 0.15, 0.08, 1.0))
			else:
				_mat.set_shader_parameter(&"fill_color", Color(0.910, 0.220, 0.280, 1.0))
				_mat.set_shader_parameter(&"fill_hi_color", Color(1.000, 0.560, 0.580, 1.0))
				_mat.set_shader_parameter(&"fill_lo_color", Color(0.600, 0.110, 0.170, 1.0))
