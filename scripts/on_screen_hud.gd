extends Control
class_name OnScreenHUD

# Minimal On-Screen HUD: Active Weapon Module Slot + Horizontal Single-Hit Health Pips + Horizontal Fuel Bar
# Palette coherent with Unified PDA & Galaxy Map (Light Purple + Solar Yellow + Mint/Cyan)

const COL_BG := Color("#0a0816d8")
const COL_FRAME := Color("#b98eff")
const COL_FRAME_DIM := Color("#3d2d63")
const COL_YELLOW := Color("#f7d154")
const COL_YELLOW_HI := Color("#fff0a8")
const COL_ORANGE := Color("#ff7b24")
const COL_MINT := Color("#5ce6be")
const COL_MINT_HI := Color("#c4ffee")
const COL_CRIT := Color("#f26659")
const COL_EMPTY := Color("#171229")

@export var max_hits: int = 5
@export var current_hits: int = 5
@export_range(0.0, 1.0, 0.01) var fuel_ratio: float = 0.82
@export var margin_bottom_left: Vector2 = Vector2(22.0, 22.0)

var _hit_flash: float = 0.0
var _time: float = 0.0

var _weapon_mount: Node = null
var _weapon_state: Dictionary = {
	"slot": 1,
	"id": &"plasma_cannon",
	"name": "PLASMA CANNON",
	"accent": COL_ORANGE,
	"accent_hi": COL_YELLOW_HI,
	"icon_paths": [],
	"cooldown_ratio": 0.0,
	"charge_ratio": 0.0,
	"charge_ready": false,
	"is_charge_weapon": false,
	"is_firing": false,
}
var _weapon_icon_cache: Dictionary = {}
var _icon_anim_fps: float = 10.5


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	custom_minimum_size = Vector2(276, 124)
	size = custom_minimum_size
	_update_corner_position()
	get_viewport().size_changed.connect(_update_corner_position)
	call_deferred(&"_try_bind_weapon_mount")


func _try_bind_weapon_mount() -> void:
	if _weapon_mount != null and is_instance_valid(_weapon_mount):
		return
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player == null:
		var root: Node = get_tree().current_scene
		if root != null:
			player = root.get_node_or_null("PlayerShip")
	if player == null:
		return
	var mount: Node = player.get_node_or_null("WeaponMount")
	if mount != null:
		_weapon_mount = mount
		if mount.has_signal(&"weapon_state_updated") and not mount.weapon_state_updated.is_connected(_on_weapon_state_updated):
			mount.weapon_state_updated.connect(_on_weapon_state_updated)
		if mount.has_method(&"get_hud_state"):
			_weapon_state = mount.get_hud_state()
			queue_redraw()


func _on_weapon_state_updated(st: Dictionary) -> void:
	_weapon_state = st
	queue_redraw()


func _update_corner_position() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	position = Vector2(floorf(margin_bottom_left.x), floorf(vp.y - size.y - margin_bottom_left.y))


func set_hits(hits: int, p_max_hits: int = -1) -> void:
	if p_max_hits > 0:
		max_hits = p_max_hits
	var clamped: int = clampi(hits, 0, max_hits)
	if clamped < current_hits:
		_hit_flash = 1.0
	current_hits = clamped
	queue_redraw()


func take_hit(amount: int = 1) -> void:
	set_hits(current_hits - maxi(amount, 1))


func heal_hit(amount: int = 1) -> void:
	set_hits(current_hits + maxi(amount, 1))


func set_fuel_ratio(ratio: float) -> void:
	fuel_ratio = clampf(ratio, 0.0, 1.0)
	queue_redraw()


func _get_weapon_icon(weapon_id: StringName, paths: Array) -> Texture2D:
	if _weapon_icon_cache.has(weapon_id):
		return _weapon_icon_cache[weapon_id] as Texture2D
	var found: Texture2D = null
	for p: Variant in paths:
		var path_str: String = str(p)
		if ResourceLoader.exists(path_str):
			found = load(path_str) as Texture2D
			if found != null:
				break
	_weapon_icon_cache[weapon_id] = found
	return found


func _process(delta: float) -> void:
	_time += delta
	if _weapon_mount == null or not is_instance_valid(_weapon_mount):
		_try_bind_weapon_mount()

	var needs_redraw: bool = false
	if _hit_flash > 0.001:
		_hit_flash = maxf(_hit_flash - delta * 4.5, 0.0)
		needs_redraw = true
	if fuel_ratio <= 0.22 or current_hits <= 1:
		needs_redraw = true
	var wid: StringName = _weapon_state.get("id", &"plasma_cannon")
	var icon_paths: Array = _weapon_state.get("icon_paths", [])
	var icon_tex: Texture2D = _get_weapon_icon(wid, icon_paths)
	if icon_tex != null or bool(_weapon_state.get("charge_ready", false)) or bool(_weapon_state.get("is_firing", false)):
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	var w: float = floorf(size.x)
	_draw_weapon_panel(w, 0.0, 50.0)
	_draw_vital_bars(w, 56.0, 68.0)


func _draw_weapon_panel(w: float, top_y: float, h: float) -> void:
	var panel_poly := PackedVector2Array([
		Vector2(10, top_y + 2),
		Vector2(w - 14, top_y + 2),
		Vector2(w - 2, top_y + 14),
		Vector2(w - 2, top_y + h - 4),
		Vector2(w - 10, top_y + h),
		Vector2(4, top_y + h),
		Vector2(4, top_y + 10),
	])
	draw_colored_polygon(panel_poly, COL_BG)
	var accent: Color = _weapon_state.get("accent", COL_ORANGE)
	var accent_hi: Color = _weapon_state.get("accent_hi", COL_YELLOW_HI)
	var ready_now: bool = bool(_weapon_state.get("charge_ready", false))
	var firing_now: bool = bool(_weapon_state.get("is_firing", false))
	var border_col: Color = accent_hi if (ready_now and sin(_time * 14.0) > 0.0) else (accent if firing_now else COL_FRAME_DIM)
	for i: int in range(panel_poly.size()):
		draw_line(panel_poly[i], panel_poly[(i + 1) % panel_poly.size()], border_col, 2.0, false)

	# 40x40 Gun Icon Slot (auto-animates your 8-frame 320x40 PNG strip from res://assets/weapons/<id>.png)
	var icon_rect := Rect2(8.0, top_y + 5.0, 40.0, 40.0)
	draw_rect(icon_rect, COL_EMPTY, true)
	var wid: StringName = _weapon_state.get("id", &"plasma_cannon")
	var icon_paths: Array = _weapon_state.get("icon_paths", [])
	var tex: Texture2D = _get_weapon_icon(wid, icon_paths)
	if tex != null:
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		var nframes: int = maxi(int(roundf(tw / maxf(th, 1.0))), 1)
		var frame_idx: int = int(floorf(_time * _icon_anim_fps)) % nframes
		var fw: float = tw / float(nframes)
		draw_texture_rect_region(tex, icon_rect, Rect2(float(frame_idx) * fw, 0.0, fw, th))
	else:
		var c: Vector2 = icon_rect.get_center()
		draw_circle(c, 9.0, accent)
		draw_circle(c, 4.5, accent_hi)
	draw_rect(icon_rect, accent_hi if (ready_now or firing_now) else COL_FRAME, false, 1.5)

	# Weapon Label + Hotkey [1]-[0]
	var font: Font = ThemeDB.fallback_font
	var slot_lbl: String = str(_weapon_state.get("slot_label", str(int(_weapon_state.get("slot", 1)))))
	var wname: String = str(_weapon_state.get("name", "PLASMA CANNON"))
	var label_col: Color = accent_hi if ready_now else Color("#ede6ff")
	draw_string(font, Vector2(56.0, top_y + 20.0), "[%s] %s" % [slot_lbl, wname], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, label_col)

	# Photon Scythe 3-Hit Combo Pips (L -> R -> DUAL)
	var combo_step: int = int(_weapon_state.get("combo_step", -1))
	if combo_step >= 0:
		var combo_active: bool = bool(_weapon_state.get("combo_active", false))
		for ci: int in range(3):
			var cx: float = w - 48.0 + float(ci) * 11.0
			var cy: float = top_y + 11.0
			var pip_rect := Rect2(cx, cy, 8.0, 8.0)
			var is_next: bool = (ci == combo_step)
			var is_done: bool = (combo_active and ci < combo_step)
			var pcol: Color = accent_hi if is_next else (accent if is_done else COL_EMPTY)
			draw_rect(pip_rect, pcol, true)
			draw_rect(pip_rect, COL_FRAME if (is_next or is_done) else COL_FRAME_DIM, false, 1.0)

	# Cooldown or Charge Bar
	var bar_x: float = 56.0
	var bar_y: float = top_y + 29.0
	var bar_w: float = w - 72.0
	var bar_h: float = 11.0
	draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), COL_EMPTY, true)

	var charge_r: float = float(_weapon_state.get("charge_ratio", 0.0))
	var cd_r: float = float(_weapon_state.get("cooldown_ratio", 0.0))
	var is_charge: bool = bool(_weapon_state.get("is_charge_weapon", false))

	if is_charge and (charge_r > 0.001 or ready_now or firing_now):
		var fill_w: float = floorf((bar_w - 4.0) * clampf(charge_r, 0.0, 1.0))
		var ch_col: Color = accent_hi if ready_now else accent
		if fill_w > 0.0:
			draw_rect(Rect2(bar_x + 2.0, bar_y + 2.0, fill_w, bar_h - 4.0), ch_col, true)
		if ready_now:
			draw_string(font, Vector2(bar_x + bar_w - 46.0, top_y + 20.0), "READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, accent_hi)
	else:
		var ready_ratio: float = 1.0 - cd_r
		var fill_w: float = floorf((bar_w - 4.0) * clampf(ready_ratio, 0.0, 1.0))
		var fill_c: Color = accent if cd_r > 0.01 else accent_hi.lerp(accent, 0.45)
		if fill_w > 0.0:
			draw_rect(Rect2(bar_x + 2.0, bar_y + 2.0, fill_w, bar_h - 4.0), fill_c, true)

	draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), COL_FRAME_DIM, false, 1.5)


func _draw_vital_bars(w: float, top_y: float, h: float) -> void:
	var hub_c := Vector2(20.0, floorf(top_y + h * 0.5))
	var hull_poly := PackedVector2Array([
		Vector2(20, top_y + 6),
		Vector2(w - 14, top_y + 6),
		Vector2(w - 2, top_y + 18),
		Vector2(w - 2, top_y + h - 10),
		Vector2(w - 12, top_y + h - 2),
		Vector2(20, top_y + h - 2),
		Vector2(4, top_y + h - 18),
		Vector2(4, top_y + 22),
	])
	draw_colored_polygon(hull_poly, COL_BG)
	for i: int in range(hull_poly.size()):
		draw_line(hull_poly[i], hull_poly[(i + 1) % hull_poly.size()], COL_FRAME_DIM, 2.0, false)

	var hub_col: Color = COL_CRIT if (current_hits <= 1 and sin(_time * 8.0) > 0.0) else COL_FRAME
	draw_circle(hub_c, 13.0, Color("#140f28"))
	draw_arc(hub_c, 13.0, 0.0, TAU, 24, hub_col, 2.0, false)
	draw_circle(hub_c, 5.0, COL_YELLOW if fuel_ratio > 0.2 else COL_CRIT)

	var bar_x: float = 42.0
	var bar_w: float = w - 58.0
	var hp_y: float = top_y + 13.0
	var hp_h: float = 16.0
	var gap: float = 5.0
	var count: int = maxi(max_hits, 1)
	var pip_w: float = floorf((bar_w - gap * float(count - 1)) / float(count))

	for i: int in range(count):
		var px: float = floorf(bar_x + float(i) * (pip_w + gap))
		var slant: float = 4.0
		var poly := PackedVector2Array([
			Vector2(px + slant, hp_y),
			Vector2(px + pip_w + slant, hp_y),
			Vector2(px + pip_w, hp_y + hp_h),
			Vector2(px, hp_y + hp_h),
		])
		var filled: bool = i < current_hits
		var fill_col: Color = COL_MINT if current_hits > 1 else COL_CRIT
		if _hit_flash > 0.01 and filled:
			fill_col = fill_col.lerp(Color.WHITE, _hit_flash * 0.75)
		draw_colored_polygon(poly, fill_col if filled else COL_EMPTY)
		if filled:
			draw_line(poly[0] + Vector2(1, 1), poly[1] + Vector2(-1, 1), COL_MINT_HI, 2.0, false)
		var border: Color = COL_FRAME if filled else COL_FRAME_DIM
		for k: int in range(4):
			draw_line(poly[k], poly[(k + 1) % 4], border, 1.5, false)

	var fuel_y: float = top_y + 38.0
	var fuel_h: float = 14.0
	var fuel_rect := Rect2(bar_x, fuel_y, bar_w, fuel_h)
	draw_rect(fuel_rect, COL_EMPTY, true)

	var fill_w: float = floorf((bar_w - 4.0) * clampf(fuel_ratio, 0.0, 1.0))
	var fuel_col: Color = COL_YELLOW if fuel_ratio > 0.22 else (COL_CRIT if sin(_time * 8.0) > 0.0 else COL_YELLOW)
	if fill_w > 0.0:
		draw_rect(Rect2(bar_x + 2.0, fuel_y + 2.0, fill_w, fuel_h - 4.0), fuel_col, true)
		draw_rect(Rect2(bar_x + 2.0, fuel_y + 2.0, fill_w, 2.0), COL_YELLOW_HI, true)

	for t_i: int in range(1, 8):
		var tx: float = floorf(bar_x + bar_w * (float(t_i) / 8.0))
		draw_rect(Rect2(tx, fuel_y + 2.0, 1.0, fuel_h - 4.0), Color(COL_BG, 0.55), true)

	draw_rect(Rect2(bar_x, fuel_y, bar_w, 2.0), COL_FRAME, true)
	draw_rect(Rect2(bar_x, fuel_y + fuel_h - 2.0, bar_w, 2.0), COL_FRAME, true)
	draw_rect(Rect2(bar_x, fuel_y, 2.0, fuel_h), COL_FRAME, true)
	draw_rect(Rect2(bar_x + bar_w - 2.0, fuel_y, 2.0, fuel_h), COL_FRAME, true)
