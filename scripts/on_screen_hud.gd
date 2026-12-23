extends Control
class_name OnScreenHUD

# Minimal On-Screen Weapon HUD Prototype
# Aesthetic locked to Project Nebula's Minimap & PDA (deep #080712 void + crisp #b98eff lavender + pixel bitmap font)

const PANEL_SHADER_PATH := "res://shaders/hud_curved_panel.gdshader"
const RELOAD_SHADER_PATH := "res://shaders/hud_reload_sweep.gdshader"

const COL_BG := Color("#080712e2")
const COL_DOT := Color("#22193be0")
const COL_BORDER_IDLE := Color("#6a50a3f0")
const COL_BORDER_RELOAD := Color("#46336ee8")
const COL_BORDER_READY := Color("#b98efff5")
const COL_TEXT_MAIN := Color("#f2ecff")
const COL_TEXT_DIM := Color("#8d7fb0")
const COL_TEXT_MUTED := Color("#5f4f85")
const COL_YELLOW := Color("#f7d154")
const COL_CRIT := Color("#f26659")
const COL_DOTTED := Color("#4d3978d8")
const COL_DOTTED_BASE := Color("#2d214cb8")
const COL_DIVIDER := Color("#362858b0")

# Exact 3x5 bitmap font glyphs (matching minimap.gd for 100% cohesive pixel typography)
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
	".": [0, 0, 0, 0, 2], "%": [5, 1, 2, 4, 5],
}

const AMMO_ICON_PATHS: Dictionary = {
	&"plasma": "res://assets/pda/icon_proj_plasma.png",
	&"nuke": "res://assets/pda/icon_proj_nuke.png",
	&"slugs": "res://assets/pda/icon_proj_slugs.png",
	&"ion_cells": "res://assets/pda/icon_proj_ion_cells.png",
	&"photonic": "res://assets/pda/icon_proj_photonic.png",
}

@export var margin_bottom_left: Vector2 = Vector2(24.0, 24.0)
@export var gun_box_size: float = 92.0
@export var ammo_box_size: Vector2 = Vector2(206.0, 60.0)
@export var box_gap: float = 8.0
@export var ammo_indicator_slots: int = 10
@export var gun_anim_fps: float = 10.5
## Optional folder hint where your 8-frame gun PNG strips live (also auto-scans res://assets recursively!)
@export var weapon_sprites_dir: String = "res://assets/weapons"

# Compatibility properties (health & fuel bars intentionally omitted for this weapon HUD prototype)
var max_hits: int = 5
var current_hits: int = 5
var fuel_ratio: float = 1.0

var _time: float = 0.0
var _weapon_mount: Node = null
var _weapon_state: Dictionary = {
	"slot": 1,
	"slot_label": "1",
	"id": &"plasma_cannon",
	"name": "PLASMA CANNON",
	"ammo_type": &"plasma",
	"ammo_label": "PLASMA",
	"ammo": 40,
	"max_ammo": 40,
	"accent": Color("#ff9436"),
	"accent_hi": Color("#fff0a8"),
	"icon_paths": [],
	"cooldown_ratio": 0.0,
	"reload_progress": 1.0,
	"charge_ratio": 0.0,
	"charge_ready": false,
	"is_charge_weapon": false,
	"is_firing": false,
	"combo_step": -1,
	"combo_active": false,
}

var _prev_reload_progress: float = 1.0
var _ready_flash: float = 0.0
var _gun_panel: ColorRect = null
var _gun_panel_mat: ShaderMaterial = null
var _ammo_panel: ColorRect = null
var _ammo_panel_mat: ShaderMaterial = null
var _reload_overlay: ColorRect = null
var _reload_mat: ShaderMaterial = null

var _weapon_icon_cache: Dictionary = {}
var _bullet_icon_cache: Dictionary = {}
var _discovered_asset_pngs: Dictionary = {}
var _assets_scanned: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_BOTTOM_LEFT)

	var total_w: float = gun_box_size + box_gap + ammo_box_size.x
	var total_h: float = maxf(gun_box_size, ammo_box_size.y)
	custom_minimum_size = Vector2(total_w, total_h)
	size = custom_minimum_size

	_setup_panels()
	_preload_bullet_icons()
	_update_corner_position()
	get_viewport().size_changed.connect(_update_corner_position)
	call_deferred(&"_try_bind_weapon_mount")


func _setup_panels() -> void:
	var panel_shader: Shader = load(PANEL_SHADER_PATH) as Shader if ResourceLoader.exists(PANEL_SHADER_PATH) else null
	var reload_shader: Shader = load(RELOAD_SHADER_PATH) as Shader if ResourceLoader.exists(RELOAD_SHADER_PATH) else null

	# 1. Curved Square Gun Box (drawn BEHIND _draw() via show_behind_parent = true)
	_gun_panel = ColorRect.new()
	_gun_panel.name = "GunBoxPanel"
	_gun_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gun_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_gun_panel.show_behind_parent = true
	_gun_panel.position = Vector2(0.0, size.y - gun_box_size)
	_gun_panel.size = Vector2(gun_box_size, gun_box_size)
	if panel_shader != null:
		_gun_panel_mat = ShaderMaterial.new()
		_gun_panel_mat.shader = panel_shader
		_gun_panel_mat.set_shader_parameter(&"panel_size", _gun_panel.size)
		_gun_panel_mat.set_shader_parameter(&"corner_radius", 12.0)
		_gun_panel_mat.set_shader_parameter(&"border_width", 1.6)
		_gun_panel_mat.set_shader_parameter(&"fill_color", COL_BG)
		_gun_panel_mat.set_shader_parameter(&"dot_color", COL_DOT)
		_gun_panel_mat.set_shader_parameter(&"border_color", COL_BORDER_IDLE)
		_gun_panel.material = _gun_panel_mat
	else:
		_gun_panel.color = COL_BG
	add_child(_gun_panel)

	# 2. Smaller Curved Rectangle Ammo Panel (bottom-aligned beside curved square)
	_ammo_panel = ColorRect.new()
	_ammo_panel.name = "AmmoBoxPanel"
	_ammo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ammo_panel.show_behind_parent = true
	_ammo_panel.position = Vector2(gun_box_size + box_gap, size.y - ammo_box_size.y)
	_ammo_panel.size = ammo_box_size
	if panel_shader != null:
		_ammo_panel_mat = ShaderMaterial.new()
		_ammo_panel_mat.shader = panel_shader
		_ammo_panel_mat.set_shader_parameter(&"panel_size", ammo_box_size)
		_ammo_panel_mat.set_shader_parameter(&"corner_radius", 10.0)
		_ammo_panel_mat.set_shader_parameter(&"border_width", 1.5)
		_ammo_panel_mat.set_shader_parameter(&"fill_color", COL_BG)
		_ammo_panel_mat.set_shader_parameter(&"dot_color", COL_DOT)
		_ammo_panel_mat.set_shader_parameter(&"border_color", COL_BORDER_RELOAD)
		_ammo_panel.material = _ammo_panel_mat
	else:
		_ammo_panel.color = COL_BG
	add_child(_ammo_panel)

	# 3. 360-Degree Reload Sweep Overlay (sits ON TOP of the gun sprite inside the curved square!)
	_reload_overlay = ColorRect.new()
	_reload_overlay.name = "ReloadSweepOverlay"
	_reload_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reload_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_reload_overlay.position = _gun_panel.position
	_reload_overlay.size = _gun_panel.size
	_reload_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	if reload_shader != null:
		_reload_mat = ShaderMaterial.new()
		_reload_mat.shader = reload_shader
		_reload_mat.set_shader_parameter(&"panel_size", _reload_overlay.size)
		_reload_mat.set_shader_parameter(&"corner_radius", 12.0)
		_reload_mat.set_shader_parameter(&"reload_progress", 1.0)
		_reload_mat.set_shader_parameter(&"ready_flash", 0.0)
		_reload_mat.set_shader_parameter(&"charge_progress", 0.0)
		_reload_mat.set_shader_parameter(&"charge_ready", 0.0)
		_reload_overlay.material = _reload_mat
	add_child(_reload_overlay)


func _preload_bullet_icons() -> void:
	for key: StringName in AMMO_ICON_PATHS.keys():
		var path_str: String = str(AMMO_ICON_PATHS[key])
		if ResourceLoader.exists(path_str):
			_bullet_icon_cache[key] = load(path_str) as Texture2D


func _scan_assets_once() -> void:
	if _assets_scanned:
		return
	_assets_scanned = true
	_scan_dir_recursive("res://assets", 0)


func _scan_dir_recursive(dir_path: String, depth: int) -> void:
	if depth > 4:
		return
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var fname: String = da.get_next()
	while fname != "":
		if not fname.begins_with("."):
			var full: String = dir_path.path_join(fname)
			if da.current_is_dir():
				_scan_dir_recursive(full, depth + 1)
			elif fname.to_lower().ends_with(".png"):
				var stem: String = fname.get_basename().to_lower()
				if not _discovered_asset_pngs.has(stem):
					_discovered_asset_pngs[stem] = full
		fname = da.get_next()
	da.list_dir_end()


func _get_weapon_icon(weapon_id: StringName, paths: Array) -> Texture2D:
	if _weapon_icon_cache.has(weapon_id):
		return _weapon_icon_cache[weapon_id] as Texture2D

	var found: Texture2D = null
	var id_str: String = str(weapon_id)
	var candidates: Array[String] = [
		weapon_sprites_dir.path_join(id_str + ".png"),
		weapon_sprites_dir.path_join(id_str + "_strip_320x40.png"),
		weapon_sprites_dir.path_join(id_str + "_hover_strip_320x40.png"),
	]
	for p: Variant in paths:
		candidates.append(str(p))

	for cpath: String in candidates:
		if ResourceLoader.exists(cpath):
			found = load(cpath) as Texture2D
			if found != null:
				break

	# Smart recursive fallback across res://assets/ so user-pasted PNGs work from any subfolder!
	if found == null:
		_scan_assets_once()
		var key_lower: String = id_str.to_lower()
		if _discovered_asset_pngs.has(key_lower):
			var disc_path: String = str(_discovered_asset_pngs[key_lower])
			if ResourceLoader.exists(disc_path):
				found = load(disc_path) as Texture2D
		else:
			for stem: String in _discovered_asset_pngs.keys():
				if stem.begins_with(key_lower) and not stem.contains("filmstrip") and not stem.contains("master"):
					var disc_path: String = str(_discovered_asset_pngs[stem])
					if ResourceLoader.exists(disc_path):
						found = load(disc_path) as Texture2D
						if found != null:
							break

	_weapon_icon_cache[weapon_id] = found
	return found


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
			_prev_reload_progress = float(_weapon_state.get("reload_progress", 1.0))
			queue_redraw()


func _on_weapon_state_updated(st: Dictionary) -> void:
	var new_rel: float = float(st.get("reload_progress", 1.0 - float(st.get("cooldown_ratio", 0.0))))
	# Trigger crisp brief ready-flash the moment the 360° reload arc finishes!
	if _prev_reload_progress < 0.995 and new_rel >= 0.995:
		_ready_flash = 1.0
	_prev_reload_progress = new_rel
	_weapon_state = st
	queue_redraw()


func _update_corner_position() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	position = Vector2(floorf(margin_bottom_left.x), floorf(vp.y - size.y - margin_bottom_left.y))


# Compatibility stubs (health & fuel bars intentionally hidden for this minimal prototype)
func set_hits(hits: int, p_max_hits: int = -1) -> void:
	if p_max_hits > 0:
		max_hits = p_max_hits
	current_hits = clampi(hits, 0, max_hits)


func take_hit(amount: int = 1) -> void:
	set_hits(current_hits - maxi(amount, 1))


func heal_hit(amount: int = 1) -> void:
	set_hits(current_hits + maxi(amount, 1))


func set_fuel_ratio(ratio: float) -> void:
	fuel_ratio = clampf(ratio, 0.0, 1.0)


func _process(delta: float) -> void:
	_time += delta
	if _weapon_mount == null or not is_instance_valid(_weapon_mount):
		_try_bind_weapon_mount()

	if _ready_flash > 0.001:
		_ready_flash = maxf(_ready_flash - delta * 5.2, 0.0)

	var rel_prog: float = clampf(float(_weapon_state.get("reload_progress", 1.0 - float(_weapon_state.get("cooldown_ratio", 0.0)))), 0.0, 1.0)
	var charge_r: float = clampf(float(_weapon_state.get("charge_ratio", 0.0)), 0.0, 1.0)
	var charge_ready: bool = bool(_weapon_state.get("charge_ready", false))
	var accent: Color = _weapon_state.get("accent", COL_BORDER_READY)
	var accent_hi: Color = _weapon_state.get("accent_hi", Color.WHITE)

	if _reload_mat != null:
		_reload_mat.set_shader_parameter(&"reload_progress", rel_prog)
		_reload_mat.set_shader_parameter(&"ready_flash", _ready_flash)
		_reload_mat.set_shader_parameter(&"charge_progress", charge_r)
		_reload_mat.set_shader_parameter(&"charge_ready", 1.0 if charge_ready else 0.0)
		_reload_mat.set_shader_parameter(&"accent_color", accent_hi if charge_ready else accent)

	if _gun_panel_mat != null:
		var b_col: Color = COL_BORDER_RELOAD if rel_prog < 0.995 else (accent_hi if charge_ready else COL_BORDER_IDLE)
		if _ready_flash > 0.05:
			b_col = b_col.lerp(Color.WHITE, _ready_flash * 0.75)
		_gun_panel_mat.set_shader_parameter(&"border_color", b_col)

	queue_redraw()


func _draw() -> void:
	var sq_origin := Vector2(0.0, size.y - gun_box_size)
	var ammo_origin := Vector2(gun_box_size + box_gap, size.y - ammo_box_size.y)

	_draw_gun_box_contents(sq_origin)
	_draw_ammo_box_contents(ammo_origin)


func _draw_gun_box_contents(origin: Vector2) -> void:
	# 1. Animated 8-frame gun sprite rendered at crisp 2x integer pixel scale (80x80 inside 92x92 box)
	var wid: StringName = _weapon_state.get("id", &"plasma_cannon")
	var icon_paths: Array = _weapon_state.get("icon_paths", [])
	var tex: Texture2D = _get_weapon_icon(wid, icon_paths)
	var sprite_draw_size: float = 80.0
	var pad: float = floorf((gun_box_size - sprite_draw_size) * 0.5)
	var dst_rect := Rect2(origin.x + pad, origin.y + pad, sprite_draw_size, sprite_draw_size)

	if tex != null:
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		var nframes: int = maxi(int(roundf(tw / maxf(th, 1.0))), 1)
		var frame_idx: int = int(floorf(_time * gun_anim_fps)) % nframes
		var fw: float = tw / float(nframes)
		draw_texture_rect_region(tex, dst_rect, Rect2(float(frame_idx) * fw, 0.0, fw, th))
	else:
		# Clean minimal fallback badge only if gun sprite PNG has not been imported yet
		var c: Vector2 = dst_rect.get_center()
		var accent: Color = _weapon_state.get("accent", COL_YELLOW)
		var accent_hi: Color = _weapon_state.get("accent_hi", Color.WHITE)
		draw_circle(c, 16.0, Color(accent.r, accent.g, accent.b, 0.25))
		draw_arc(c, 16.0, 0.0, TAU, 24, accent, 2.0, false)
		draw_circle(c, 6.0, accent_hi)

	# 2. Minimal crisp hotkey digit tucked in top-left corner inside the curved square
	var slot_lbl: String = str(_weapon_state.get("slot_label", str(int(_weapon_state.get("slot", 1)))))
	_draw_pixel_text(origin + Vector2(9.0, 8.0), slot_lbl, COL_TEXT_DIM, 2)


func _draw_ammo_box_contents(origin: Vector2) -> void:
	var rw: float = ammo_box_size.x
	var ammo: int = int(_weapon_state.get("ammo", 0))
	var max_ammo: int = maxi(int(_weapon_state.get("max_ammo", 1)), 1)
	var ammo_ratio: float = clampf(float(ammo) / float(max_ammo), 0.0, 1.0)
	var ammo_type: StringName = _weapon_state.get("ammo_type", &"plasma")
	var ammo_label: String = str(_weapon_state.get("ammo_label", "PLASMA"))
	var accent: Color = _weapon_state.get("accent", COL_YELLOW)
	var accent_hi: Color = _weapon_state.get("accent_hi", Color.WHITE)

	# 1. Top Row: Minimal ammo type tag (left) + crisp numeric count (right)
	_draw_pixel_text(origin + Vector2(12.0, 9.0), ammo_label, COL_TEXT_DIM, 2)

	# Optional minimal 3-pip combo indicator when Photon Scythe is equipped
	var combo_step: int = int(_weapon_state.get("combo_step", -1))
	if combo_step >= 0:
		var combo_active: bool = bool(_weapon_state.get("combo_active", false))
		var lbl_end_x: float = origin.x + 12.0 + _measure_pixel_text(ammo_label, 2) + 8.0
		for ci: int in range(3):
			var p_rect := Rect2(lbl_end_x + float(ci) * 8.0, origin.y + 11.0, 5.0, 5.0)
			var is_next: bool = (ci == combo_step)
			var is_done: bool = (combo_active and ci < combo_step)
			var pcol: Color = accent_hi if is_next else (accent if is_done else Color("#1c1532"))
			draw_rect(p_rect, pcol, true)

	var cur_str: String = str(ammo)
	var max_str: String = "/%d" % max_ammo
	var w_max: float = _measure_pixel_text(max_str, 2)
	var w_cur: float = _measure_pixel_text(cur_str, 2)
	var cur_col: Color = COL_CRIT if ammo <= 0 else (COL_YELLOW if ammo_ratio <= 0.30 else COL_TEXT_MAIN)

	var right_edge: float = origin.x + rw - 12.0
	_draw_pixel_text(Vector2(right_edge - w_max, origin.y + 9.0), max_str, COL_TEXT_MUTED, 2)
	_draw_pixel_text(Vector2(right_edge - w_max - w_cur - 2.0, origin.y + 9.0), cur_str, cur_col, 2)

	# Subtle 1px horizontal hairline divider
	draw_rect(Rect2(origin.x + 10.0, origin.y + 24.0, rw - 20.0, 1.0), COL_DIVIDER, true)

	# 2. Bottom Row: 10 Dotted Lines & Native 16x16 Bullet Sprites Fullness Indicator!
	# Example: 10 dotted lines and 30% ammo left -> 3 bullet sprites + 7 dotted lines!
	var slots: int = maxi(ammo_indicator_slots, 1)
	var filled_bullets: int = 0
	if ammo > 0:
		filled_bullets = clampi(int(ceilf(ammo_ratio * float(slots) - 0.0001)), 1, slots)

	var bullet_tex: Texture2D = _bullet_icon_cache.get(ammo_type, null) as Texture2D
	var slot_step: float = floorf((rw - 24.0) / float(slots))
	var start_x: float = origin.x + floorf((rw - slot_step * float(slots)) * 0.5)
	var slot_y: float = origin.y + 31.0

	for i: int in range(slots):
		var sx: float = start_x + float(i) * slot_step
		var cx: float = sx + floorf(slot_step * 0.5)
		if i < filled_bullets:
			if bullet_tex != null:
				draw_texture_rect(bullet_tex, Rect2(floorf(cx - 8.0), slot_y, 16.0, 16.0), false)
			else:
				# Crisp fallback pixel bullet diamond if icon texture is missing
				draw_rect(Rect2(cx - 3.0, slot_y + 3.0, 6.0, 10.0), accent, true)
				draw_rect(Rect2(cx - 1.0, slot_y + 1.0, 2.0, 4.0), accent_hi, true)
			# Subtle 2x2 lit anchor pip right underneath active bullet
			draw_rect(Rect2(cx - 1.0, slot_y + 18.0, 2.0, 2.0), accent, true)
		else:
			# Crisp minimal vertical dotted line (4 stacked 2x2 pixel dots) representing empty ammo slot!
			for d_i: int in range(4):
				var dy: float = slot_y + 2.0 + float(d_i) * 4.0
				draw_rect(Rect2(cx - 1.0, dy, 2.0, 2.0), COL_DOTTED, true)
			draw_rect(Rect2(cx - 1.0, slot_y + 18.0, 2.0, 2.0), COL_DOTTED_BASE, true)


func _draw_pixel_text(pos: Vector2, text: String, col: Color, px_scale: int = 2) -> void:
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
				draw_rect(Rect2(cx, cy + float(r) * s, s, s), col, true)
			if (bits & 2) != 0:
				draw_rect(Rect2(cx + s, cy + float(r) * s, s, s), col, true)
			if (bits & 1) != 0:
				draw_rect(Rect2(cx + s * 2.0, cy + float(r) * s, s, s), col, true)
		cx += s * 4.0


func _measure_pixel_text(text: String, px_scale: int = 2) -> float:
	if text.is_empty():
		return 0.0
	return float(text.length() * 4 * px_scale - px_scale)
