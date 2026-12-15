class_name CelestialBody
extends Node2D
## Unified Planet V2 celestial renderer for all planets, moons, stars, and black holes.
## Shader pixel resolution (resolution_px) stays independent of world scale (size_px).

@export_group("Look")
@export_range(16.0, 4096.0, 2.0) var default_resolution_px: float = 240.0
@export_range(1.0, 12.0, 0.5) var default_outline_width_px: float = 3.0
@export var light_distance_near_star: float = 0.42
@export var light_distance_far_star: float = 0.35
@export_range(0.05, 1.5, 0.01) var light_elevation_near_star: float = 0.24
@export_range(0.05, 1.5, 0.01) var light_elevation_far_star: float = 0.56

@export_group("Atmospheric Glow & Tint")
@export var enable_planet_glow: bool = true
@export_range(0.0, 3.0, 0.05) var glow_alpha_scale: float = 1.0
@export_range(0.5, 3.0, 0.05) var glow_radius_scale: float = 1.0

@export_group("Editor preview (F6)")
@export var preview_type: String = ""
@export var preview_seed: int = 12345
@export var preview_size_px: float = 650.0
@export_range(16.0, 4096.0, 2.0) var preview_resolution_px: float = 240.0
@export_range(0.05, 5.0, 0.05) var preview_visual_scale: float = 1.0
@export_range(0.1, 3.0, 0.05) var preview_effect_layer_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var preview_anim_speed: float = 1.0
@export var preview_dither_enabled: bool = true

const SHADER_DIR := "res://shaders/planet_v2/"
const GLOW_TEX_SIZE := 128

const SPEED_UNIFORMS: PackedStringArray = [
	"roll_speed",
	"anim_speed",
	"time_speed",
	"spin_speed",
	"revolve_speed",
	"jet_speed",
	"swirl_anim_speed",
	"billow_drift_speed",
	"water_anim_speed",
	"water_flow_speed",
	"pulse_speed",
	"flow_speed",
	"vortex_spin_speed",
	"surge_speed",
	"highlight_speed",
]

# Area-based tint + subtle atmospheric glow profile per canonical body type.
# strength: hull tint intensity at atmosphere edge (0.0 = no tint)
# radius_mult: outer falloff distance in multiples of the planet's world radius
# glow_alpha / glow_scale: additive radial halo sprite behind the planet
const TINT_PRESETS: Dictionary = {
	"earth":                   {"color": Color("#5fb6ff"), "strength": 0.42, "radius_mult": 2.7, "glow_alpha": 0.16, "glow_scale": 1.95},
	"purple_earth":            {"color": Color("#c68cff"), "strength": 0.45, "radius_mult": 2.7, "glow_alpha": 0.18, "glow_scale": 1.95},
	"lava":                    {"color": Color("#ff6f3c"), "strength": 0.46, "radius_mult": 2.6, "glow_alpha": 0.17, "glow_scale": 1.85},
	"lava_veins":              {"color": Color("#ff7c3a"), "strength": 0.48, "radius_mult": 2.6, "glow_alpha": 0.18, "glow_scale": 1.85},
	"uranium":                 {"color": Color("#63ff8b"), "strength": 0.44, "radius_mult": 2.6, "glow_alpha": 0.17, "glow_scale": 1.90},
	"ice":                     {"color": Color("#8cebff"), "strength": 0.38, "radius_mult": 2.5, "glow_alpha": 0.14, "glow_scale": 1.80},
	"ice_wind":                {"color": Color("#99d8ff"), "strength": 0.36, "radius_mult": 2.5, "glow_alpha": 0.14, "glow_scale": 1.80},
	"desert":                  {"color": Color("#f0a45d"), "strength": 0.32, "radius_mult": 2.4, "glow_alpha": 0.12, "glow_scale": 1.75},
	"rocky":                   {"color": Color("#c8b69e"), "strength": 0.14, "radius_mult": 2.0, "glow_alpha": 0.05, "glow_scale": 1.45},
	"moon":                    {"color": Color("#b8c8dc"), "strength": 0.10, "radius_mult": 1.9, "glow_alpha": 0.04, "glow_scale": 1.40},
	"red_dwarf":               {"color": Color("#ff8f44"), "strength": 0.50, "radius_mult": 3.0, "glow_alpha": 0.22, "glow_scale": 2.25},
	"brown_dwarf":             {"color": Color("#e06834"), "strength": 0.42, "radius_mult": 2.7, "glow_alpha": 0.16, "glow_scale": 2.00},
	"pulsar":                  {"color": Color("#6de0ff"), "strength": 0.52, "radius_mult": 3.0, "glow_alpha": 0.22, "glow_scale": 2.30},
	"magnetar":                {"color": Color("#8fa4ff"), "strength": 0.52, "radius_mult": 3.0, "glow_alpha": 0.22, "glow_scale": 2.30},
	"black_hole":              {"color": Color("#ffbe4f"), "strength": 0.40, "radius_mult": 2.8, "glow_alpha": 0.14, "glow_scale": 2.10},
	"supermassive_black_hole": {"color": Color("#c4d8f2"), "strength": 0.38, "radius_mult": 2.8, "glow_alpha": 0.14, "glow_scale": 2.10},
}

# Gas giant tint & glow matched to the rolled palette_preset (0=purple, 1=green, 2=blue)
const GAS_GIANT_TINT_BY_PRESET: Dictionary = {
	0: {"color": Color("#e276cc"), "strength": 0.46, "radius_mult": 2.8, "glow_alpha": 0.18, "glow_scale": 2.05},
	1: {"color": Color("#6ee88a"), "strength": 0.46, "radius_mult": 2.8, "glow_alpha": 0.18, "glow_scale": 2.05},
	2: {"color": Color("#5ec4ff"), "strength": 0.46, "radius_mult": 2.8, "glow_alpha": 0.18, "glow_scale": 2.05},
}

# Rocky planet warm glow matched to preset (0 = Warm Bronze-Sand, 1 = Red Mars)
const ROCKY_TINT_BY_PRESET: Dictionary = {
	0: {"color": Color("#e8a464"), "strength": 0.26, "radius_mult": 2.25, "glow_alpha": 0.12, "glow_scale": 1.65},
	1: {"color": Color("#e86c48"), "strength": 0.30, "radius_mult": 2.35, "glow_alpha": 0.14, "glow_scale": 1.72},
}

const RECIPES: Dictionary = {
	# ---- Terrestrial & Rocky Planets ----
	"rocky": {
		"layers": [
			{"shader": "planet_mercury", "lit": true, "z": 0, "presets": [0,1]},
		],
	},
	"desert": {
		"layers": [
			{"shader": "planet_desert", "lit": true, "z": 0},
		],
	},
	"lava": {
		"layers": [
			{"shader": "planet_lava", "lit": true, "z": 0},
		],
	},
	"lava_veins": {
		"layers": [
			{"shader": "planet_lava_veins", "lit": true, "z": 0},
		],
	},
	"uranium": {
		"layers": [
			{"shader": "planet_uranium", "lit": true, "z": 0},
		],
	},
	"earth": {
		"layers": [
			{"shader": "planet_earth", "lit": true, "z": 0},
			{"shader_choices": ["planet_clouds", "planet_clouds_wispy"], "lit": true, "z": 2, "seed_offset": 11.7},
		],
	},
	"purple_earth": {
		"layers": [
			{"shader": "planet_earth_purple", "lit": true, "z": 0},
			{"shader": "planet_clouds", "lit": true, "z": 2, "seed_offset": 11.7},
		],
	},

	# ---- Ice Planets ----
	"ice": {
		"layers": [
			{"shader": "planet_ice", "lit": true, "z": 0},
		],
	},
	"ice_wind": {
		"layers": [
			{"shader": "planet_ice_wind", "lit": true, "z": 0},
		],
	},

	# ---- Gas Giants ----
	"gas_giant": {
		"layers": [
			{"shader": "planet_gas_giant", "lit": true, "z": 0, "presets": [0, 1, 2]},
		],
	},
	"gas_giant_vortex": {
		"layers": [
			{"shader": "planet_gas_giant_vortex", "lit": true, "z": 0, "presets": [0, 1]},
		],
	},

	# ---- Moons ----
	"moon": {
		"layers": [
			{"shader": "planet_moon", "lit": true, "z": 0},
		],
	},

	# ---- Stars & Remnants ----
	"red_dwarf": {
		"layers": [
			{"shader": "star_red_dwarf", "lit": false, "z": 0},
			{"shader": "star_red_dwarf_corona", "lit": false, "z": 2, "sync_seed": true, "is_fx": true},
		],
	},
	"brown_dwarf": {
		"layers": [
			{"shader": "star_brown_dwarf", "lit": true, "z": 0},
		],
	},
	"pulsar": {
		"bounds_mult": 1.75,
		"layers": [
			{"shader": "star_neutron_pulsar", "lit": false, "z": 0},
			{"shader": "star_neutron_pulsar_fx", "lit": false, "z": -1, "sync_seed": true, "is_fx": true, "fx_canvas_scale": 1.65},
		],
	},
	"magnetar": {
		"bounds_mult": 1.75,
		"layers": [
			{"shader": "star_neutron_magnetar", "lit": false, "z": 0},
			{"shader": "star_neutron_magnetar_fx", "lit": false, "z": 2, "sync_seed": true, "is_fx": true, "fx_canvas_scale": 1.65},
		],
	},

	# ---- Black Holes ----
	"black_hole": {
		"layers": [
			{"shader": "star_black_hole", "lit": false, "z": 0},
		],
	},
	"supermassive_black_hole": {
		"layers": [
			{"shader": "star_black_hole_interstellar", "lit": false, "z": 0},
		],
	},

	# ---- Temporary Legacy Aliases ----
	"mercury_like": {"alias": "rocky"},
	"earth_like": {"alias": "earth"},
	"yellow_star": {"alias": "red_dwarf"},
	"neutron_star": {"alias_choices": ["pulsar", "magnetar"]},
}

static var _white_tex: ImageTexture
static var _glow_tex: GradientTexture2D
static var _glow_mat: CanvasItemMaterial
static var _shader_cache: Dictionary = {}
static var _shader_param_cache: Dictionary = {}

var _lit_mats: Array[ShaderMaterial] = []
var _layer_records: Array[Dictionary] = []
var _glow_sprite: Sprite2D = null
var _glow_base_scale: float = 1.0
var _body_type: String = "rocky"
var _chosen_preset: int = -1
var _world_size: float = 600.0
var _visual_scale: float = 1.0
var _bounds_mult: float = 1.15
var _anim_speed_mult: float = 1.0
var _tint_color: Color = Color.WHITE
var _tint_strength: float = 0.0
var _tint_radius_mult: float = 2.0
var _built: bool = false
var _on_screen: bool = true
var _disable_culling: bool = false
var _vis_notifier: VisibleOnScreenNotifier2D = null


func _ready() -> void:
	set_process(false)
	if _built or preview_type == "":
		return
	position = get_viewport_rect().size * 0.5
	setup(
		{
			"type": preview_type,
			"seed": preview_seed,
			"size_px": preview_size_px,
			"render_config": {
				"render_enabled": true,
				"resolution_px": preview_resolution_px,
				"visual_scale": preview_visual_scale,
				"anim_speed": preview_anim_speed,
				"dither_enabled": preview_dither_enabled,
				"effect_layer_scale": preview_effect_layer_scale,
				"z_index": 0,
			},
		},
		Vector2(-1.0, -1.0).normalized(),
		0.85
	)


func setup(body: Dictionary, dir_to_star: Vector2, dist_to_star_norm: float = 1.0) -> void:
	if _built:
		_clear_generated_layers()

	var rng := RandomNumberGenerator.new()
	rng.seed = int(body.get("seed", 0))

	var raw_type: String = str(body.get("type", "rocky"))
	var resolved_type: String = _resolve_recipe_type(raw_type, rng)
	_body_type = resolved_type
	_chosen_preset = -1
	_disable_culling = bool(body.get("is_background_star", false)) or bool(body.get("disable_culling", false))

	var recipe: Dictionary = RECIPES[resolved_type]
	var layers: Array = recipe["layers"]
	_bounds_mult = float(recipe.get("bounds_mult", 1.15))

	_world_size = maxf(float(body.get("size_px", preview_size_px)), 1.0)
	var cfg: Dictionary = _resolve_render_config(body, raw_type)

	var render_enabled: bool = bool(cfg.get("render_enabled", true))
	var resolution_px: float = maxf(float(cfg.get("resolution_px", default_resolution_px)), 16.0)
	_visual_scale = maxf(float(cfg.get("visual_scale", 1.0)), 0.05)
	var dither_enabled: bool = bool(cfg.get("dither_enabled", true))
	var effect_layer_scale: float = maxf(float(cfg.get("effect_layer_scale", 1.0)), 0.1)
	var outline_px: float = float(cfg.get("outline_width_px", default_outline_width_px))
	_anim_speed_mult = maxf(float(cfg.get("anim_speed", 1.0)), 0.0)

	visible = render_enabled
	z_index = int(cfg.get("z_index", 0))

	var base_seed: float = rng.randf_range(1.5, 85.0)
	var tilt: float = rng.randf_range(0.0, TAU)
	var light_origin: Vector2 = _compute_light_origin(dir_to_star, dist_to_star_norm)
	var light_elev: float = _compute_light_elevation(dist_to_star_norm)
	var tex: ImageTexture = _get_white_tex()

	for i in range(layers.size()):
		var def: Dictionary = layers[i]
		var shader_name: String = _pick_layer_shader(def, body, rng)
		var shader: Shader = _get_shader(shader_name)
		if shader == null:
			continue

		var param_defaults: Dictionary = _get_shader_param_defaults(shader_name, shader)
		var is_fx: bool = bool(def.get("is_fx", false))
		var base_layer_scale: float = float(def.get("scale", 1.0))
		var effective_layer_scale: float = (
			base_layer_scale * effect_layer_scale if (is_fx and not param_defaults.has("fx_canvas_scale")) else base_layer_scale
		)
		var lit: bool = bool(def.get("lit", true))
		var sync_seed: bool = bool(def.get("sync_seed", false))
		var seed_offset: float = float(def.get("seed_offset", 0.0))
		var layer_seed: float = base_seed if sync_seed else (1.0 + fposmod(base_seed + seed_offset, 98.0))

		var mat := ShaderMaterial.new()
		mat.shader = shader

		if param_defaults.has("pixels"):
			mat.set_shader_parameter("pixels", maxf(roundf(resolution_px * effective_layer_scale), 16.0))
		if param_defaults.has("seed"):
			mat.set_shader_parameter("seed", layer_seed)
		if param_defaults.has("rotation"):
			mat.set_shader_parameter("rotation", tilt)
		if param_defaults.has("outline_width_px"):
			mat.set_shader_parameter("outline_width_px", outline_px)
		if param_defaults.has("should_dither"):
			mat.set_shader_parameter("should_dither", dither_enabled)
		if param_defaults.has("fx_canvas_scale"):
			var base_fx_scale: float = float(def.get("fx_canvas_scale", param_defaults["fx_canvas_scale"]))
			mat.set_shader_parameter("fx_canvas_scale", clampf(base_fx_scale * effect_layer_scale, 1.0, 2.8))

		if lit:
			if param_defaults.has("light_origin"):
				mat.set_shader_parameter("light_origin", light_origin)
			if param_defaults.has("light_elevation"):
				mat.set_shader_parameter("light_elevation", light_elev)
			_lit_mats.append(mat)

		if def.has("presets") and param_defaults.has("palette_preset"):
			var presets: Array = def["presets"]
			var chosen_preset: int = int(presets[rng.randi() % presets.size()])
			if body.has("palette_preset"):
				var forced: int = int(body["palette_preset"])
				if presets.has(forced):
					chosen_preset = forced
			_chosen_preset = chosen_preset
			mat.set_shader_parameter("palette_preset", chosen_preset)

		var fixed_params: Dictionary = def.get("params", {})
		for key in fixed_params:
			if param_defaults.has(key):
				mat.set_shader_parameter(key, fixed_params[key])

		if not is_equal_approx(_anim_speed_mult, 1.0):
			_apply_speed_multiplier(mat, param_defaults, _anim_speed_mult)

		var sprite := Sprite2D.new()
		sprite.name = "%s_%d" % [shader_name, i]
		sprite.texture = tex
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * _world_size * _visual_scale * effective_layer_scale
		sprite.z_index = int(def.get("z", 0))
		sprite.material = mat
		add_child(sprite)

		_layer_records.append({
			"sprite": sprite,
			"material": mat,
			"shader_name": shader_name,
			"param_defaults": param_defaults,
			"base_layer_scale": base_layer_scale,
			"is_fx": is_fx,
			"base_fx_scale": float(def.get("fx_canvas_scale", param_defaults.get("fx_canvas_scale", 1.0))),
		})

	_setup_atmospheric_tint_and_glow(resolved_type)

	_built = true
	_update_visibility_notifier(_visual_scale, effect_layer_scale)
	_sync_visibility()


func _setup_atmospheric_tint_and_glow(resolved_type: String) -> void:
	var profile: Dictionary = {}
	if (resolved_type == "gas_giant" or resolved_type == "gas_giant_vortex") and GAS_GIANT_TINT_BY_PRESET.has(_chosen_preset):
		profile = GAS_GIANT_TINT_BY_PRESET[_chosen_preset]
	elif resolved_type == "rocky" and ROCKY_TINT_BY_PRESET.has(_chosen_preset):
		profile = ROCKY_TINT_BY_PRESET[_chosen_preset]
	elif TINT_PRESETS.has(resolved_type):
		profile = TINT_PRESETS[resolved_type]

	if profile.is_empty():
		_tint_color = Color.WHITE
		_tint_strength = 0.0
		_tint_radius_mult = 2.0
		_glow_base_scale = 1.0
		return

	_tint_color = profile["color"]
	_tint_strength = float(profile["strength"])
	_tint_radius_mult = float(profile["radius_mult"])
	_glow_base_scale = float(profile["glow_scale"])

	var glow_alpha: float = float(profile["glow_alpha"]) * glow_alpha_scale
	if not enable_planet_glow or glow_alpha <= 0.002:
		return

	_glow_sprite = Sprite2D.new()
	_glow_sprite.name = "AtmosphericGlow"
	_glow_sprite.texture = _get_glow_tex()
	_glow_sprite.material = _get_glow_mat()
	_glow_sprite.z_index = -1
	_glow_sprite.modulate = Color(_tint_color.r, _tint_color.g, _tint_color.b, clampf(glow_alpha, 0.0, 1.0))
	var glow_diameter: float = _world_size * _visual_scale * _glow_base_scale * glow_radius_scale
	_glow_sprite.scale = Vector2.ONE * (glow_diameter / float(GLOW_TEX_SIZE))
	add_child(_glow_sprite)


func get_tint_data() -> Dictionary:
	return {
		"color": _tint_color,
		"strength": _tint_strength,
		"radius_mult": _tint_radius_mult,
		"world_radius": _world_size * _visual_scale * 0.5,
	}


func apply_render_config(cfg: Dictionary, new_world_size: float = -1.0) -> void:
	if not _built:
		return

	if new_world_size > 0.0:
		_world_size = new_world_size

	var render_enabled: bool = bool(cfg.get("render_enabled", true))
	var resolution_px: float = maxf(float(cfg.get("resolution_px", default_resolution_px)), 16.0)
	_visual_scale = maxf(float(cfg.get("visual_scale", 1.0)), 0.05)
	var dither_enabled: bool = bool(cfg.get("dither_enabled", true))
	var effect_layer_scale: float = maxf(float(cfg.get("effect_layer_scale", 1.0)), 0.1)
	_anim_speed_mult = maxf(float(cfg.get("anim_speed", 1.0)), 0.0)

	visible = render_enabled
	z_index = int(cfg.get("z_index", z_index))

	for rec in _layer_records:
		var sprite := rec["sprite"] as Sprite2D
		var mat := rec["material"] as ShaderMaterial
		if sprite == null or mat == null:
			continue

		var param_defaults: Dictionary = rec["param_defaults"]
		var is_fx: bool = bool(rec["is_fx"])
		var base_layer_scale: float = float(rec["base_layer_scale"])
		var effective_layer_scale: float = (
			base_layer_scale * effect_layer_scale if (is_fx and not param_defaults.has("fx_canvas_scale")) else base_layer_scale
		)

		sprite.scale = Vector2.ONE * _world_size * _visual_scale * effective_layer_scale
		if param_defaults.has("pixels"):
			mat.set_shader_parameter("pixels", maxf(roundf(resolution_px * effective_layer_scale), 16.0))
		if param_defaults.has("should_dither"):
			mat.set_shader_parameter("should_dither", dither_enabled)
		if param_defaults.has("fx_canvas_scale"):
			var base_fx_scale: float = float(rec["base_fx_scale"])
			mat.set_shader_parameter("fx_canvas_scale", clampf(base_fx_scale * effect_layer_scale, 1.0, 2.8))

		_apply_speed_multiplier(mat, param_defaults, _anim_speed_mult)

	if _glow_sprite != null and is_instance_valid(_glow_sprite):
		var glow_diameter: float = _world_size * _visual_scale * _glow_base_scale * glow_radius_scale
		_glow_sprite.scale = Vector2.ONE * (glow_diameter / float(GLOW_TEX_SIZE))

	_update_visibility_notifier(_visual_scale, effect_layer_scale)
	_sync_visibility()


func set_light_direction(dir_to_star: Vector2, dist_to_star_norm: float = 1.0) -> void:
	var light_origin: Vector2 = _compute_light_origin(dir_to_star, dist_to_star_norm)
	var light_elev: float = _compute_light_elevation(dist_to_star_norm)
	for mat in _lit_mats:
		mat.set_shader_parameter("light_origin", light_origin)
		mat.set_shader_parameter("light_elevation", light_elev)


func _resolve_recipe_type(raw_type: String, rng: RandomNumberGenerator) -> String:
	var t: String = raw_type if RECIPES.has(raw_type) else "rocky"
	var guard: int = 0
	while guard < 4:
		guard += 1
		var entry: Dictionary = RECIPES[t]
		if entry.has("alias"):
			t = str(entry["alias"])
		elif entry.has("alias_choices"):
			var choices: Array = entry["alias_choices"]
			t = str(choices[rng.randi() % choices.size()])
		else:
			break
	return t if RECIPES.has(t) else "rocky"


func _pick_layer_shader(def: Dictionary, body: Dictionary, rng: RandomNumberGenerator) -> String:
	if def.has("shader_choices"):
		var choices: Array = def["shader_choices"]
		if body.has("cloud_variant"):
			var forced: String = str(body["cloud_variant"])
			if forced == "wispy" and choices.has("planet_clouds_wispy"):
				return "planet_clouds_wispy"
			if forced == "clouds" and choices.has("planet_clouds"):
				return "planet_clouds"
		return str(choices[rng.randi() % choices.size()])
	return str(def.get("shader", ""))


func _compute_light_origin(dir_to_star: Vector2, dist_to_star_norm: float) -> Vector2:
	var t: float = clampf(dist_to_star_norm, 0.0, 1.0)
	var eff_dist: float = lerpf(light_distance_near_star, light_distance_far_star, t)
	var dir: Vector2 = dir_to_star.normalized() if dir_to_star.length_squared() > 0.0001 else Vector2.UP
	return Vector2(0.5, 0.5) + dir * eff_dist


func _compute_light_elevation(dist_to_star_norm: float) -> float:
	return lerpf(light_elevation_near_star, light_elevation_far_star, clampf(dist_to_star_norm, 0.0, 1.0))


func _apply_speed_multiplier(mat: ShaderMaterial, param_defaults: Dictionary, mult: float) -> void:
	for uname in SPEED_UNIFORMS:
		if param_defaults.has(uname):
			var base_v: Variant = param_defaults[uname]
			if base_v is float or base_v is int:
				mat.set_shader_parameter(uname, float(base_v) * mult)


func _update_visibility_notifier(visual_scale: float, effect_layer_scale: float) -> void:
	if _disable_culling:
		_on_screen = true
		return
	var max_scale: float = maxf(_bounds_mult * maxf(1.0, effect_layer_scale), _glow_base_scale * glow_radius_scale)
	for rec in _layer_records:
		var base_s: float = float(rec["base_layer_scale"])
		var eff_s: float = base_s * effect_layer_scale if bool(rec["is_fx"]) else base_s
		if eff_s > max_scale:
			max_scale = eff_s
	var half_extent: float = _world_size * visual_scale * max_scale * 0.6
	if _vis_notifier == null or not is_instance_valid(_vis_notifier):
		_vis_notifier = VisibleOnScreenNotifier2D.new()
		_vis_notifier.name = "VisibilityNotifier"
		add_child(_vis_notifier)
		_vis_notifier.screen_entered.connect(_on_screen_entered)
		_vis_notifier.screen_exited.connect(_on_screen_exited)
	_vis_notifier.rect = Rect2(-half_extent, -half_extent, half_extent * 2.0, half_extent * 2.0)
	_on_screen = _vis_notifier.is_on_screen()


func _on_screen_entered() -> void:
	_on_screen = true
	_sync_visibility()


func _on_screen_exited() -> void:
	_on_screen = false
	_sync_visibility()


func _sync_visibility() -> void:
	for rec in _layer_records:
		var sprite := rec["sprite"] as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			sprite.visible = _on_screen
	if _glow_sprite != null and is_instance_valid(_glow_sprite):
		_glow_sprite.visible = _on_screen


func _resolve_render_config(body: Dictionary, type: String) -> Dictionary:
	if body.has("render_config") and body["render_config"] is Dictionary:
		return body["render_config"]

	var gen: Node = get_node_or_null("/root/UniverseGenerator")
	if gen != null and gen.has_method(&"get_body_render_config"):
		return gen.get_body_render_config(type)

	return {
		"render_enabled": true,
		"resolution_px": default_resolution_px,
		"visual_scale": 1.0,
		"anim_speed": 1.0,
		"dither_enabled": true,
		"effect_layer_scale": 1.0,
		"z_index": 0,
	}


func _clear_generated_layers() -> void:
	for rec in _layer_records:
		var sprite := rec["sprite"] as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			sprite.queue_free()
	if _glow_sprite != null and is_instance_valid(_glow_sprite):
		_glow_sprite.queue_free()
	_glow_sprite = null
	_layer_records.clear()
	_lit_mats.clear()
	_built = false


static func _get_shader(shader_name: String) -> Shader:
	if not _shader_cache.has(shader_name):
		var path: String = SHADER_DIR + shader_name + ".gdshader"
		if not ResourceLoader.exists(path):
			push_error("CelestialBody: missing shader file " + path)
			return null
		_shader_cache[shader_name] = load(path)
	return _shader_cache[shader_name] as Shader


static func _get_shader_param_defaults(shader_name: String, shader: Shader) -> Dictionary:
	if _shader_param_cache.has(shader_name):
		return _shader_param_cache[shader_name] as Dictionary
	var map: Dictionary = {}
	if shader != null:
		var rid: RID = shader.get_rid()
		var params: Array = RenderingServer.get_shader_parameter_list(rid)
		for p in params:
			var pdict: Dictionary = p
			var pname: String = str(pdict.get("name", ""))
			if pname != "":
				map[pname] = RenderingServer.shader_get_parameter_default(rid, pname)
	_shader_param_cache[shader_name] = map
	return map


static func _get_white_tex() -> ImageTexture:
	if _white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex


static func _get_glow_tex() -> GradientTexture2D:
	if _glow_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.38, 0.68, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 1.0, 1.0, 0.55),
			Color(1.0, 1.0, 1.0, 0.14),
			Color(1.0, 1.0, 1.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = GLOW_TEX_SIZE
		tex.height = GLOW_TEX_SIZE
		_glow_tex = tex
	return _glow_tex


static func _get_glow_mat() -> CanvasItemMaterial:
	if _glow_mat == null:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_glow_mat = mat
	return _glow_mat
