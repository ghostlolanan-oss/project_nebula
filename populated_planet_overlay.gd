class_name PopulatedPlanetOverlay
extends Node2D

# ==============================================================================
# ORBIT & ANIMATION SETTINGS
# ==============================================================================
@export_group("Orbits")
@export var station_orbit_gap: float = 115.0
@export var station_orbit_speed: float = 0.065
@export var stations_align_radially: bool = true # true = vertically aligned to planet surface (bottom faces planet)
@export var trader_orbit_gap: float = 250.0
@export var trader_orbit_speed: float = 0.042
@export var asset_scale: float = 1.0

@export_group("Visuals")
@export var sprite_tint: Color = Color(0.52, 0.56, 0.65, 1.0) # Darkens hull to match PlayerShip under StarLight
@export var rim_light_strength: float = 0.16 # Lower = darker overall, higher = stronger Y-elevation rim pop
@export var orbital_z_index: int = -1 # -1 renders beneath PlayerShip, 0 puts them on the same layer

@export_group("Interaction & Animation")
@export var station_interact_radius: float = 95.0
@export var trader_interact_radius: float = 135.0
@export var station_idle_fps: float = 12.0
@export var station_fold_fps: float = 18.0
@export var trader_idle_fps: float = 10.0
@export var trader_eject_fps: float = 15.0
@export var allow_trader_restock_for_testing: bool = true

@export_group("Asset Folder")
@export var orbital_assets_dir: String = "res://assets/orbital"

@export_group("Quest")
@export var first_quest: QuestData

@onready var orbital_defenses: Node2D = $OrbitalDefenses
@onready var quest_box: FloatingQuestBox = $FloatingQuestBox

var _planet_radius: float = 600.0
var _shield_ring: Line2D
var _is_repaired: bool = false
var _flicker_time: float = 0.0
var _is_setup: bool = false

var _player_ref: Node2D = null
var _units: Array[Dictionary] = []
var _focused_unit: Dictionary = {}
var _shared_shader: Shader = null
var _asset_file_index: Dictionary = {}

# Inline 2.5D shader: works with SpaceWorld's Layer-2 PointLight2D normal maps,
# tints hull metal while preserving emissives, adds Y-elevation rim lighting,
# and draws a crisp cell-clamped white silhouette outline on highlight.
const ORBITAL_HIGHLIGHT_SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D height_rim_sheet : filter_nearest;
uniform float use_height_rim = 0.0;
uniform float highlight_amount = 0.0;
uniform float outline_px = 1.5;
uniform vec2 grid_frames = vec2(8.0, 6.0);
uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float rim_strength = 0.16;
uniform vec4 base_tint : source_color = vec4(0.52, 0.56, 0.65, 1.0);

void fragment() {
	vec4 alb = texture(TEXTURE, UV);
	vec2 cell_size = 1.0 / grid_frames;
	vec2 cell_min = floor(UV / cell_size) * cell_size;
	vec2 cell_max = cell_min + cell_size;

	if (alb.a < 0.08) {
		if (highlight_amount > 0.01) {
			vec2 px = TEXTURE_PIXEL_SIZE * outline_px;
			float n = 0.0;
			vec2 offsets[8] = vec2[8](
				vec2( px.x,  0.0), vec2(-px.x,  0.0),
				vec2( 0.0,  px.y), vec2( 0.0, -px.y),
				vec2( px.x,  px.y), vec2(-px.x,  px.y),
				vec2( px.x, -px.y), vec2(-px.x, -px.y)
			);
			for (int i = 0; i < 8; i++) {
				vec2 u = UV + offsets[i];
				float in_cell = step(cell_min.x, u.x) * step(u.x, cell_max.x)
					* step(cell_min.y, u.y) * step(u.y, cell_max.y);
				n = max(n, texture(TEXTURE, clamp(u, cell_min, cell_max)).a * in_cell);
			}
			if (n > 0.35) {
				COLOR = vec4(highlight_color.rgb, highlight_color.a * highlight_amount);
			} else {
				discard;
			}
		} else {
			discard;
		}
	} else {
		vec3 col = alb.rgb * base_tint.rgb;
		if (use_height_rim > 0.5) {
			vec3 hdata = texture(height_rim_sheet, UV).rgb;
			float y_h = hdata.r;
			float rim_m = hdata.g;
			float emissive = clamp((hdata.b - 0.5) * 2.0, 0.0, 1.0);
			col += rim_m * mix(0.30, 1.0, y_h) * rim_strength * vec3(0.75, 0.86, 0.96);
			col = mix(col, alb.rgb * 1.15, emissive);
		}
		if (highlight_amount > 0.01) {
			col = mix(col, highlight_color.rgb, 0.14 * highlight_amount);
		}
		COLOR = vec4(col, alb.a);
	}
}
"""


func _ready() -> void:
	_ensure_nodes()
	orbital_defenses.z_index = orbital_z_index
	if quest_box != null and not quest_box.quest_turned_in.is_connected(_on_quest_turned_in):
		quest_box.quest_turned_in.connect(_on_quest_turned_in)

	# Allow pressing F6 directly on PopulatedPlanetOverlay.tscn for quick standalone inspection
	if get_tree().current_scene == self and not _is_setup:
		call_deferred(&"setup", 300.0)


func _ensure_nodes() -> void:
	if orbital_defenses == null:
		orbital_defenses = get_node_or_null("OrbitalDefenses") as Node2D
		if orbital_defenses == null:
			orbital_defenses = Node2D.new()
			orbital_defenses.name = "OrbitalDefenses"
			add_child(orbital_defenses)
	if quest_box == null:
		quest_box = get_node_or_null("FloatingQuestBox") as FloatingQuestBox
	if _shared_shader == null:
		_shared_shader = Shader.new()
		_shared_shader.code = ORBITAL_HIGHLIGHT_SHADER_CODE


func setup(p_planet_radius: float) -> void:
	_ensure_nodes()
	_is_setup = true
	_planet_radius = p_planet_radius
	orbital_defenses.z_index = orbital_z_index

	if first_quest == null:
		first_quest = QuestData.new()
		first_quest.quest_id = &"restore_homeworld_defenses"
		first_quest.title = "ORBITAL DEFENSE REPAIR"
		first_quest.description = "Mine asteroids and deliver 5 of each ore to repair the broken orbital guns & shield generator."
		first_quest.required_resources = {&"gray": 5, &"gold": 5}
		first_quest.completed_text = "ORBITAL GUNS & SHIELD GENERATOR RESTORED."

	_build_orbital_test_assets()

	if quest_box != null:
		var box_offset := Vector2(_planet_radius + 310.0, -_planet_radius * 0.45)
		quest_box.setup(first_quest, _planet_radius, box_offset)

	if QuestManager.is_completed(first_quest.quest_id):
		_set_repaired_visuals(true)


# ==============================================================================
# SPAWN ALL 4 FOLDABLE STATIONS (INNER ORBIT) + 2 TRADER SHIPS (OUTER ORBIT)
# ==============================================================================
func _build_orbital_test_assets() -> void:
	for c in orbital_defenses.get_children():
		c.queue_free()
	_units.clear()
	_focused_unit = {}

	# Shield ring (preserved from original overlay)
	_shield_ring = Line2D.new()
	_shield_ring.name = "PlanetaryShieldRing"
	_shield_ring.width = 4.0
	orbital_defenses.add_child(_shield_ring)
	_set_repaired_visuals(false)

	var station_r: float = _planet_radius + station_orbit_gap
	var trader_r: float = _planet_radius + trader_orbit_gap

	# 1. Four Foldable Orbital Stations orbiting closely (evenly spaced every 90 deg)
	var station_defs: Array[Dictionary] = [
		{"id": "orbital_turret",   "label": "TURRET",   "angle": -PI * 0.50},
		{"id": "orbital_siphon",   "label": "SIPHON",   "angle":  0.00},
		{"id": "orbital_furnace",  "label": "FURNACE",  "angle":  PI * 0.50},
		{"id": "orbital_research", "label": "RESEARCH", "angle":  PI},
	]
	for sdef in station_defs:
		_spawn_orbital_unit(
			str(sdef["id"]),
			str(sdef["label"]),
			&"station",
			station_r,
			float(sdef["angle"]),
			station_orbit_speed,
			station_interact_radius,
			false
		)

	# 2. Two Trader Ships orbiting farther out (opposite sides of orbit)
	# Catamaran trader orbits clockwise (rear stern ejects along its trail)
	_spawn_orbital_unit(
		"orbital_trader",
		"TRADER",
		&"trader",
		trader_r,
		-PI * 0.25,
		trader_orbit_speed,
		trader_interact_radius,
		false
	)
	# Long bottle-green trader orbits counter-clockwise so its starboard (+X) bay ejects OUTWARD into space
	_spawn_orbital_unit(
		"orbital_trader_long",
		"FREIGHTER",
		&"trader",
		trader_r + 35.0,
		PI * 0.75,
		-trader_orbit_speed * 0.88,
		trader_interact_radius,
		true
	)


func _spawn_orbital_unit(
	asset_id: String,
	display_name: String,
	kind: StringName,
	orbit_r: float,
	start_angle: float,
	orbit_speed: float,
	interact_r: float,
	counter_clockwise: bool
) -> void:
	var root := Node2D.new()
	root.name = asset_id.to_pascal_case()
	orbital_defenses.add_child(root)

	var albedo: Texture2D = _resolve_texture(asset_id, "%s_albedo.png" % asset_id)
	var normal: Texture2D = _resolve_texture(asset_id, "%s_normal.png" % asset_id)
	var height_rim: Texture2D = _resolve_texture(asset_id, "%s_height_rim.png" % asset_id)

	var sprite := Sprite2D.new()
	sprite.name = "Sprite2D"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.hframes = 8
	sprite.vframes = 6
	sprite.frame = 0
	sprite.scale = Vector2.ONE * asset_scale
	# Layer 2 so SpaceWorld's dynamic StarLight (PointLight2D) lights the normal map
	sprite.light_mask = 2

	if albedo != null:
		var ctex := CanvasTexture.new()
		ctex.diffuse_texture = albedo
		if normal != null:
			ctex.normal_texture = normal
		ctex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.texture = ctex
	else:
		push_warning("PopulatedPlanetOverlay: Missing '%s_albedo.png' in '%s' (or res://assets/)." % [asset_id, orbital_assets_dir])

	var mat := ShaderMaterial.new()
	mat.shader = _shared_shader
	mat.set_shader_parameter(&"grid_frames", Vector2(8.0, 6.0))
	mat.set_shader_parameter(&"highlight_amount", 0.0)
	mat.set_shader_parameter(&"outline_px", 1.5)
	mat.set_shader_parameter(&"base_tint", sprite_tint)
	mat.set_shader_parameter(&"rim_strength", rim_light_strength)
	if height_rim != null:
		mat.set_shader_parameter(&"height_rim_sheet", height_rim)
		mat.set_shader_parameter(&"use_height_rim", 1.0)
	else:
		mat.set_shader_parameter(&"use_height_rim", 0.0)
	sprite.material = mat
	root.add_child(sprite)

	# Small upright world-space interact prompt (stays horizontal regardless of orbit angle)
	var prompt_pivot := Node2D.new()
	prompt_pivot.name = "PromptPivot"
	prompt_pivot.z_index = 10
	prompt_pivot.visible = false
	root.add_child(prompt_pivot)

	var prompt_panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12, 0.88)
	sb.border_color = Color(0.95, 0.97, 1.0, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	prompt_panel.add_theme_stylebox_override(&"panel", sb)
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_pivot.add_child(prompt_panel)

	var prompt_label := Label.new()
	prompt_label.text = "[E] INTERACT"
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_size_override(&"font_size", 11)
	prompt_label.add_theme_color_override(&"font_color", Color(0.96, 0.98, 1.0, 1.0))
	prompt_panel.add_child(prompt_label)

	var unit: Dictionary = {
		"id": asset_id,
		"name": display_name,
		"kind": kind,
		"root": root,
		"sprite": sprite,
		"material": mat,
		"prompt_pivot": prompt_pivot,
		"prompt_panel": prompt_panel,
		"prompt_label": prompt_label,
		"orbit_r": orbit_r,
		"angle": start_angle,
		"orbit_speed": orbit_speed,
		"interact_r": interact_r * maxf(1.0, asset_scale),
		"ccw": counter_clockwise,
		"state": &"deployed" if kind == &"station" else &"idle",
		"anim_frame": 0.0,
		"prompt_y_offset": -64.0 * asset_scale if kind == &"station" else -96.0 * asset_scale,
	}
	_units.append(unit)
	_apply_unit_transform(unit)


func _resolve_texture(folder_name: String, filename: String) -> Texture2D:
	var base: String = orbital_assets_dir.rstrip("/")
	var candidates: PackedStringArray = [
		"%s/%s/%s" % [base, folder_name, filename],
		"%s/%s" % [base, filename],
		"res://assets/oribital_trader_pack/%s" % filename,
		"res://assets/orbital_trader_pack/%s" % filename,
		"res://assets/%s/%s" % [folder_name, filename],
		"res://assets/%s" % filename,
		"res://%s/%s" % [folder_name, filename],
		"res://%s" % filename,
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			return load(p) as Texture2D

	# Fallback: index all PNGs under res://assets once so any folder name works
	if _asset_file_index.is_empty():
		_index_pngs_recursive("res://assets")
	if _asset_file_index.has(filename):
		var found_path: String = str(_asset_file_index[filename])
		if ResourceLoader.exists(found_path):
			return load(found_path) as Texture2D
	return null


func _index_pngs_recursive(dir_path: String) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_index_pngs_recursive(full_path)
			elif entry.ends_with(".png"):
				_asset_file_index[entry] = full_path
			elif entry.ends_with(".png.import"):
				var raw_name: String = entry.trim_suffix(".import")
				if not _asset_file_index.has(raw_name):
					_asset_file_index[raw_name] = dir_path.path_join(raw_name)
		entry = dir.get_next()
	dir.list_dir_end()


# ==============================================================================
# FRAME UPDATE: ORBIT, ALIGNMENT, ANIMATIONS & PROXIMITY HIGHLIGHT
# ==============================================================================
func _process(delta: float) -> void:
	if _shield_ring != null and not _is_repaired:
		_flicker_time += delta
		_shield_ring.modulate.a = 0.22 + 0.16 * absf(sin(_flicker_time * 5.0))

	if _units.is_empty():
		return

	_ensure_player_ref()

	var closest_unit: Dictionary = {}
	var closest_dist_sq: float = INF

	for unit in _units:
		# 1. Advance orbit & update transform
		unit["angle"] = wrapf(float(unit["angle"]) + float(unit["orbit_speed"]) * delta, -PI, PI)
		_apply_unit_transform(unit)

		# 2. Advance 48-frame sprite sheet animation
		_advance_unit_animation(unit, delta)

		# 3. Measure player distance for single-target proximity highlight
		if _player_ref != null and is_instance_valid(_player_ref):
			var root: Node2D = unit["root"]
			var d_sq: float = _player_ref.global_position.distance_squared_to(root.global_position)
			var r: float = float(unit["interact_r"])
			if d_sq <= r * r and d_sq < closest_dist_sq:
				closest_dist_sq = d_sq
				closest_unit = unit

	_focused_unit = closest_unit

	# 4. Update white silhouette highlight & upright interact prompt
	for unit in _units:
		var is_focused: bool = (not _focused_unit.is_empty() and unit["root"] == _focused_unit["root"])
		var mat: ShaderMaterial = unit["material"]
		var cur_hl: float = float(mat.get_shader_parameter(&"highlight_amount"))
		var target_hl: float = 1.0 if is_focused else 0.0
		mat.set_shader_parameter(&"highlight_amount", move_toward(cur_hl, target_hl, delta * 9.0))

		var pivot: Node2D = unit["prompt_pivot"]
		pivot.visible = is_focused
		if is_focused:
			_update_unit_prompt(unit)


func _apply_unit_transform(unit: Dictionary) -> void:
	var root: Node2D = unit["root"]
	var angle: float = float(unit["angle"])
	var orbit_r: float = float(unit["orbit_r"])
	var kind: StringName = unit["kind"]
	root.position = Vector2.from_angle(angle) * orbit_r

	if kind == &"station":
		# Vertically aligned to the planet: local +Y (bottom/intake) points straight into planet center,
		# local -Y (cannon/dish/smokestack) points radially outward into space
		root.rotation = (angle + PI * 0.5) if stations_align_radially else 0.0
	else:
		# Traders fly nose-first along their orbital tangent (sprites face local -Y / UP).
		# CCW (speed < 0) -> rotation = angle (starboard +X faces outward into space).
		# CW  (speed > 0) -> rotation = angle + PI (stern +Y trails along orbit).
		root.rotation = angle if bool(unit["ccw"]) else (angle + PI)

	# Keep floating prompt upright in world space above the asset
	var pivot: Node2D = unit["prompt_pivot"]
	pivot.global_rotation = 0.0
	pivot.global_position = root.global_position + Vector2(0.0, float(unit["prompt_y_offset"]))


func _advance_unit_animation(unit: Dictionary, delta: float) -> void:
	var sprite: Sprite2D = unit["sprite"]
	var kind: StringName = unit["kind"]
	var state: StringName = unit["state"]
	var f: float = float(unit["anim_frame"])

	if kind == &"station":
		match state:
			&"deployed":
				# Seamless active idle loop: frames 0..23
				f = fposmod(f + station_idle_fps * delta, 24.0)
				sprite.frame = clampi(int(f), 0, 23)
			&"folding":
				# Fold smoothly into 40x40 crate: frames 24 -> 47
				f += station_fold_fps * delta
				if f >= 47.0:
					f = 47.0
					unit["state"] = &"folded"
				sprite.frame = clampi(int(f), 24, 47)
			&"folded":
				f = 47.0
				sprite.frame = 47
			&"unfolding":
				# Reverse fold back into deployed station: frames 47 -> 24
				f -= station_fold_fps * delta
				if f <= 24.0:
					f = 0.0
					unit["state"] = &"deployed"
					sprite.frame = 0
				else:
					sprite.frame = clampi(int(f), 24, 47)
	else:
		match state:
			&"idle":
				# Loaded with 40x40 module: loop frames 0..15
				f = fposmod(f + trader_idle_fps * delta, 16.0)
				sprite.frame = clampi(int(f), 0, 15)
			&"bought":
				# Clamps open -> thrusters fling 40x40 crate out: one-shot frames 16 -> 39
				f += trader_eject_fps * delta
				if f >= 39.0:
					f = 40.0
					unit["state"] = &"empty"
					sprite.frame = 40
				else:
					sprite.frame = clampi(int(f), 16, 39)
			&"empty":
				# Hollow empty cargo bay: loop frames 40..47
				f += trader_idle_fps * delta
				if f >= 48.0:
					f = 40.0 + fposmod(f - 40.0, 8.0)
				sprite.frame = clampi(int(f), 40, 47)

	unit["anim_frame"] = f


func _update_unit_prompt(unit: Dictionary) -> void:
	var lbl: Label = unit["prompt_label"]
	var panel: PanelContainer = unit["prompt_panel"]
	var kind: StringName = unit["kind"]
	var state: StringName = unit["state"]
	var uname: String = str(unit["name"])

	if kind == &"station":
		match state:
			&"deployed":
				lbl.text = "[E] FOLD %s" % uname
			&"folded":
				lbl.text = "[E] DEPLOY %s" % uname
			&"folding":
				lbl.text = "FOLDING..."
			&"unfolding":
				lbl.text = "DEPLOYING..."
	else:
		match state:
			&"idle":
				lbl.text = "[E] BUY CARGO"
			&"bought":
				lbl.text = "EJECTING..."
			&"empty":
				lbl.text = "[E] RESTOCK (TEST)" if allow_trader_restock_for_testing else "CARGO EMPTY"

	panel.reset_size()
	panel.position = -panel.size * 0.5


# ==============================================================================
# INPUT HANDLING ([E] / interact)
# ==============================================================================
func _unhandled_input(event: InputEvent) -> void:
	if _focused_unit.is_empty() or not _is_interact_pressed(event):
		return

	var kind: StringName = _focused_unit["kind"]
	var state: StringName = _focused_unit["state"]
	if kind == &"station":
		if state == &"deployed":
			_focused_unit["state"] = &"folding"
			_focused_unit["anim_frame"] = 24.0
			get_viewport().set_input_as_handled()
		elif state == &"folded":
			_focused_unit["state"] = &"unfolding"
			_focused_unit["anim_frame"] = 47.0
			get_viewport().set_input_as_handled()
	else:
		if state == &"idle":
			_focused_unit["state"] = &"bought"
			_focused_unit["anim_frame"] = 16.0
			get_viewport().set_input_as_handled()
		elif state == &"empty" and allow_trader_restock_for_testing:
			_focused_unit["state"] = &"idle"
			_focused_unit["anim_frame"] = 0.0
			get_viewport().set_input_as_handled()


func _is_interact_pressed(event: InputEvent) -> bool:
	if InputMap.has_action(&"interact") and event.is_action_pressed(&"interact"):
		return true
	if InputMap.has_action(&"interact  ") and event.is_action_pressed(&"interact  "):
		return true
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E


func _ensure_player_ref() -> void:
	if _player_ref != null and is_instance_valid(_player_ref):
		return
	var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
	if not players.is_empty() and players[0] is Node2D:
		_player_ref = players[0] as Node2D
		return
	var root: Node = get_tree().current_scene
	if root != null:
		_player_ref = root.find_child("PlayerShip", true, false) as Node2D


# ==============================================================================
# QUEST SHIELD RING VISUALS (PRESERVED)
# ==============================================================================
func _set_repaired_visuals(repaired: bool) -> void:
	_is_repaired = repaired
	if _shield_ring != null:
		var ring_r: float = _planet_radius + 42.0
		var pts := PackedVector2Array()
		var segs: int = 64
		var arc_end: float = TAU if repaired else TAU * 0.35
		for s in range(segs + 1):
			var a: float = arc_end * float(s) / float(segs)
			pts.append(Vector2.from_angle(a) * ring_r)
		_shield_ring.closed = repaired
		_shield_ring.points = pts
		_shield_ring.default_color = Color(0.32, 0.88, 1.0, 0.55) if repaired else Color(0.85, 0.38, 0.28, 0.45)
		_shield_ring.modulate.a = 1.0


func _on_quest_turned_in(_quest_id: StringName) -> void:
	_set_repaired_visuals(true)
