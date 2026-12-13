class_name CelestialBody
extends Node2D
## One script for every body: planets, moons, stars, black holes.
## Shader pixel resolution (resolution_px) is completely independent of world scale (size_px).

@export_group("Look")
@export_range(16.0, 4096.0, 2.0) var default_resolution_px: float = 300.0
@export var light_distance_near_star: float = 0.92 # backlit / mostly shadow when near system center
@export var light_distance_far_star: float = 0.42  # side-lit crescent when far from system center

@export_group("Editor preview (F6)")
@export var preview_type: String = ""    # e.g. lava, ice, gas_giant, red_dwarf, black_hole, supermassive_black_hole
@export var preview_size_px: float = 1200.0
@export_range(16.0, 4096.0, 2.0) var preview_resolution_px: float = 300.0
@export_range(0.05, 5.0, 0.05) var preview_visual_scale: float = 1.0
@export_range(0.1, 3.0, 0.05) var preview_effect_layer_scale: float = 1.0
@export_range(0.0, 5.0, 0.05) var preview_anim_speed: float = 1.0
@export var preview_dither_enabled: bool = true

const SHADER_DIR := "res://shaders/"

# Each recipe = list of layers (bottom -> top) + palettes.
# Every celestial body type uses a fixed shader "size" value (no randomized size ranges).
const RECIPES: Dictionary = {
	"mercury_like": {
		"hue_range": 0.5, "sat_mul": 0.6,
		"palettes": {
			"ground": ["a3a7c2", "4c6885", "3a3f5e"],
			"craters": ["4c6885", "3a3f5e"],
		},
		"layers": [
			{"shader": "NoAtmosphere", "pal": "ground",
			 "params": {"time_speed": 0.4, "dither_size": 2.0, "light_border_1": 0.615, "light_border_2": 0.729, "size": 8.0, "OCTAVES": 4, "should_dither": true}},
			{"shader": "Craters", "pal": "craters",
			 "params": {"time_speed": 0.001, "light_border": 0.465, "size": 5.0}},
		],
	},
	"moon": {"inherit": "mercury_like", "hue_range": 0.0, "sat_mul": 0.08},

	"lava": {
		"hue_range": 0.03, "sat_mul": 1.0,
		"palettes": {
			"ground": ["8f4d57", "52333f", "3d2936"],
			"craters": ["52333f", "3d2936"],
			"rivers": ["ff8933", "e64539", "ad2f45"],
		},
		"layers": [
			{"shader": "NoAtmosphere", "pal": "ground",
			 "params": {"time_speed": 0.2, "dither_size": 2.0, "light_border_1": 0.4, "light_border_2": 0.6, "size": 10.0, "OCTAVES": 3, "should_dither": true}},
			{"shader": "Craters", "pal": "craters",
			 "params": {"time_speed": 0.2, "light_border": 0.4, "size": 4.0}},
			{"shader": "Rivers", "pal": "rivers",
			 "params": {"time_speed": 0.2, "light_border_1": 0.019, "light_border_2": 0.036, "size": 10.0, "OCTAVES": 4},
			 "rand": {"river_cutoff": [0.5, 0.62]}},
		],
	},

	"desert": {
		"hue_range": 0.06, "sat_mul": 1.0,
		"palettes": {"land": ["ff8933", "e64539", "ad2f45", "52333f", "3d2936"]},
		"layers": [
			{"shader": "DryTerran", "pal": "land",
			 "params": {"light_distance1": 0.362, "light_distance2": 0.525, "time_speed": 0.1, "dither_size": 2.0, "n_colors": 5, "size": 8.0, "OCTAVES": 3, "should_dither": true}},
		],
	},

	"earth_like": {
		"hue_range": 0.1, "sat_mul": 1.0,
		"palettes": {
			"water": ["92e8c0", "4fa4b8", "2c354d"],
			"land": ["c8d45d", "63ab3f", "2f5753", "283540"],
			"clouds": ["dfe0e8", "a3a7c2", "686f99", "404973"],
		},
		"layers": [
			{"shader": "PlanetUnder", "pal": "water",
			 "params": {"time_speed": 0.1, "dither_size": 2.0, "light_border_1": 0.4, "light_border_2": 0.6, "size": 5.0, "OCTAVES": 3, "should_dither": true}},
			{"shader": "PlanetLandmass", "pal": "land",
			 "params": {"time_speed": 0.2, "dither_size": 2.0, "light_border_1": 0.32, "light_border_2": 0.534, "size": 4.0, "OCTAVES": 6},
			 "rand": {"land_cutoff": [0.58, 0.68]}},
			{"shader": "Clouds", "pal": "clouds", "shift_scale": 0.0,
			 "params": {"time_speed": 0.47, "stretch": 2.0, "cloud_curve": 1.3, "light_border_1": 0.52, "light_border_2": 0.62, "size": 7.0, "OCTAVES": 2},
			 "rand": {"cloud_cover": [0.3, 0.55]}},
		],
	},

	"ice": {
		"hue_range": 0.04, "sat_mul": 1.0,
		"palettes": {
			"land": ["faffff", "c7d4e1", "928fb8"],
			"lakes": ["4fa4b8", "4c6885", "3a3f5e"],
			"clouds": ["e1f2ff", "c0e3ff", "5e70a5", "404973"],
		},
		"layers": [
			{"shader": "PlanetUnder", "pal": "land",
			 "params": {"time_speed": 0.25, "dither_size": 2.0, "light_border_1": 0.48, "light_border_2": 0.632, "size": 8.0, "OCTAVES": 2, "should_dither": true}},
			{"shader": "IceLand", "pal": "lakes",
			 "params": {"time_speed": 0.2, "light_border_1": 0.024, "light_border_2": 0.047, "size": 10.0, "OCTAVES": 3},
			 "rand": {"lake_cutoff": [0.5, 0.6]}},
			{"shader": "Clouds", "pal": "clouds", "shift_scale": 0.0,
			 "params": {"time_speed": 0.1, "stretch": 2.5, "cloud_curve": 1.3, "light_border_1": 0.566, "light_border_2": 0.781, "size": 4.0, "OCTAVES": 4},
			 "rand": {"cloud_cover": [0.4, 0.6]}},
		],
	},

	"gas_giant": {
		"hue_range": 0.5, "sat_mul": 1.0,
		"palettes": {
			"base": ["3b2027", "3b2027", "000000", "21181b"],
			"bands": ["f0b541", "cf752b", "ab5130", "7d3833"],
		},
		"layers": [
			{"shader": "GasPlanet", "pal": "base", "seed_offset": 0.0,
			 "params": {"cloud_cover": 0.0, "time_speed": 0.7, "stretch": 1.0, "cloud_curve": 1.3, "light_border_1": 0.692, "light_border_2": 0.666, "size": 9.0, "OCTAVES": 5}},
			{"shader": "GasPlanet", "pal": "bands", "seed_offset": 0.0,
			 "params": {"time_speed": 0.47, "stretch": 1.0, "cloud_curve": 1.3, "light_border_1": 0.439, "light_border_2": 0.746, "size": 9.0, "OCTAVES": 5},
			 "rand": {"cloud_cover": [0.45, 0.6]}},
		],
	},

	# ---- Stars: Blobs (glow) 2x, Star (disc) 1x, Flares 2x ----
	"yellow_star": {
		"hue_range": 0.0, "sat_mul": 1.0,
		"palettes": {
			"blobs": ["ffffe4"],
			"star": ["f5ffe8", "ffd832", "ff823b", "7c191a"],
			"flares": ["ffd832", "f5ffe8"],
		},
		"layers": [
			{"shader": "StarBlobs", "pal": "blobs", "scale": 2.0, "lit": false, "time_k": 0.01,
			 "params": {"time_speed": 0.05, "circle_amount": 2.0, "circle_size": 1.0, "size": 4.93, "OCTAVES": 4}},
			{"shader": "Star", "pal": "star", "lit": false, "time_k": 0.005,
			 "params": {"time_speed": 0.05, "n_colors": 4, "should_dither": true, "size": 4.463, "OCTAVES": 4, "TILES": 1.0}},
			{"shader": "StarFlares", "pal": "flares", "scale": 2.0, "lit": false, "time_k": 0.015,
			 "params": {"time_speed": 0.05, "should_dither": true, "storm_width": 0.3, "storm_dither_width": 0.0, "scale": 1.0, "circle_amount": 2.0, "circle_scale": 1.0, "size": 1.6, "OCTAVES": 4}},
		],
	},
	"red_dwarf": {
		"inherit": "yellow_star",
		"palettes": {
			"blobs": ["ffe0c4"],
			"star": ["ffe3c8", "ff7a3d", "c2282a", "4d0f1c"],
			"flares": ["ff7a3d", "ffe3c8"],
		},
	},
	"neutron_star": {
		"inherit": "yellow_star",
		"palettes": {
			"blobs": ["e6f6ff"],
			"star": ["f5ffff", "9fe3ff", "3f8cff", "12275c"],
			"flares": ["77d6ff", "f5ffff"],
		},
	},

	"black_hole": {
		"hue_range": 0.0, "sat_mul": 1.0,
		"palettes": {
			"core": ["272736", "ffffeb", "ed7b39"],
			"disk": ["ffffeb", "fff540", "ffb84a", "ed7b39", "bd4035"],
		},
		"layers": [
			{"shader": "BlackHole", "pal": "core", "lit": false, "animate": false,
			 "params": {"radius": 0.247, "light_width": 0.028}},
			{"shader": "BlackHoleRing", "pal": "disk", "scale": 3.0, "lit": false, "time_mult": 1.2566,
			 "params": {"rotation": 0.766, "light_origin": Vector2(0.607, 0.444), "time_speed": 0.2, "disk_width": 0.065, "ring_perspective": 14.0, "should_dither": true, "n_colors": 5, "size": 6.598, "OCTAVES": 3}},
		],
	},
	"supermassive_black_hole": {
		"inherit": "black_hole",
	},
}

static var _white_tex: ImageTexture
static var _shader_cache: Dictionary = {}

var _anim: Array = []                       # [ShaderMaterial, time multiplier]
var _lit_mats: Array[ShaderMaterial] = []   # layers that react to the star's light direction
var _layer_records: Array[Dictionary] = []  # generated layer metadata for live updates
var _body_type: String = "mercury_like"
var _world_size: float = 600.0
var _anim_speed_mult: float = 1.0
var _time: float = 0.0
var _built: bool = false
var _on_screen: bool = true
var _disable_culling: bool = false
var _vis_notifier: VisibleOnScreenNotifier2D = null


func _ready() -> void:
	if _built or preview_type == "":
		return
	position = get_viewport_rect().size * 0.5
	setup(
		{
			"type": preview_type,
			"seed": 12345,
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


# body: dictionary from UniverseGenerator.
# dir_to_star: normalized 2D direction body -> central background star.
# dist_to_star_norm: 0.0 when directly in front of the background star (mostly shadow),
#                    1.0 when far from system center (side-lit crescent).
func setup(body: Dictionary, dir_to_star: Vector2, dist_to_star_norm: float = 1.0) -> void:
	if _built:
		_clear_generated_layers()

	var type: String = str(body.get("type", "mercury_like"))
	if not RECIPES.has(type):
		type = "mercury_like"
	_body_type = type
	_disable_culling = bool(body.get("is_background_star", false)) or bool(body.get("disable_culling", false))

	var recipe: Dictionary = RECIPES[type]
	var layout: Dictionary = recipe
	if recipe.has("inherit"):
		layout = RECIPES[recipe["inherit"]]

	var palettes: Dictionary = recipe.get("palettes", layout.get("palettes", {}))
	var hue_range: float = recipe.get("hue_range", layout.get("hue_range", 0.0))
	var sat_mul: float = recipe.get("sat_mul", layout.get("sat_mul", 1.0))
	var layers: Array = layout["layers"]

	var rng := RandomNumberGenerator.new()
	rng.seed = int(body.get("seed", 0))

	_world_size = maxf(float(body.get("size_px", preview_size_px)), 1.0)
	var cfg: Dictionary = _resolve_render_config(body, type)

	var render_enabled: bool = bool(cfg.get("render_enabled", true))
	var resolution_px: float = maxf(float(cfg.get("resolution_px", default_resolution_px)), 16.0)
	var visual_scale: float = maxf(float(cfg.get("visual_scale", 1.0)), 0.05)
	var dither_enabled: bool = bool(cfg.get("dither_enabled", true))
	var effect_layer_scale: float = maxf(float(cfg.get("effect_layer_scale", 1.0)), 0.1)
	_anim_speed_mult = maxf(float(cfg.get("anim_speed", 1.0)), 0.0)

	visible = render_enabled
	z_index = int(cfg.get("z_index", 0))

	var hue_shift: float = rng.randf_range(-1.0, 1.0) * hue_range
	var base_seed: float = rng.randf_range(1.0, 10.0)
	var tilt: float = rng.randf_range(0.0, 6.28)
	var light: Vector2 = _compute_backlit_origin(dir_to_star, dist_to_star_norm)

	var tex: ImageTexture = _get_white_tex()

	for i in layers.size():
		var def: Dictionary = layers[i]
		var base_layer_scale: float = float(def.get("scale", 1.0))
		var effective_layer_scale: float = (
			base_layer_scale * effect_layer_scale if base_layer_scale > 1.0 else base_layer_scale
		)
		var lit: bool = def.get("lit", true)

		# ---- parameters (resolution is strictly independent of _world_size / visual_scale) ----
		var params: Dictionary = {}
		params["pixels"] = maxf(roundf(resolution_px * effective_layer_scale), 16.0)
		params["time"] = 0.0
		params["seed"] = 1.0 + fposmod(base_seed + float(def.get("seed_offset", float(i) * 2.3)), 9.0)
		if lit:
			params["light_origin"] = light
			params["rotation"] = tilt

		var fixed_params: Dictionary = def.get("params", {})
		params.merge(fixed_params, true)

		var has_dither: bool = fixed_params.has("should_dither")
		var default_dither: bool = bool(fixed_params.get("should_dither", false))
		if has_dither:
			params["should_dither"] = default_dither and dither_enabled

		var rand_defs: Dictionary = def.get("rand", {})
		for key in rand_defs:
			var r: Array = rand_defs[key]
			var v: float = rng.randf_range(float(r[0]), float(r[1]))
			if key == "size":
				v = roundf(v)
			params[key] = v

		var shift: float = hue_shift * float(def.get("shift_scale", 1.0))
		params["colors"] = _palette(palettes[def["pal"]], shift, sat_mul)

		# ---- material ----
		var mat := ShaderMaterial.new()
		mat.shader = _get_shader(def["shader"])
		for key in params:
			mat.set_shader_parameter(key, params[key])
		if lit:
			_lit_mats.append(mat)

		# ---- sprite ----
		var sprite := Sprite2D.new()
		sprite.name = "%s_%d" % [def["shader"], i]
		sprite.texture = tex
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * _world_size * visual_scale * effective_layer_scale
		sprite.material = mat
		add_child(sprite)

		_layer_records.append({
			"sprite": sprite,
			"material": mat,
			"base_layer_scale": base_layer_scale,
			"has_dither": has_dither,
			"default_dither": default_dither,
		})

		# ---- animation speed (same formula PixelPlanets uses) ----
		if def.get("animate", true):
			var mult: float = 0.0
			var ts: float = float(params.get("time_speed", 0.0))
			if def.has("time_mult"):
				mult = float(def["time_mult"])
			elif ts != 0.0:
				mult = roundf(float(params.get("size", 1.0))) * 2.0 / ts * float(def.get("time_k", 0.02))
			_anim.append([mat, mult])

	_built = true
	_update_visibility_notifier(visual_scale, effect_layer_scale)
	_sync_visibility_and_process()


# Live-update render and scaling settings without recreating sprites or changing seeds.
func apply_render_config(cfg: Dictionary, new_world_size: float = -1.0) -> void:
	if not _built:
		return

	if new_world_size > 0.0:
		_world_size = new_world_size

	var render_enabled: bool = bool(cfg.get("render_enabled", true))
	var resolution_px: float = maxf(float(cfg.get("resolution_px", default_resolution_px)), 16.0)
	var visual_scale: float = maxf(float(cfg.get("visual_scale", 1.0)), 0.05)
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

		var base_layer_scale: float = float(rec["base_layer_scale"])
		var effective_layer_scale: float = (
			base_layer_scale * effect_layer_scale if base_layer_scale > 1.0 else base_layer_scale
		)

		sprite.scale = Vector2.ONE * _world_size * visual_scale * effective_layer_scale
		mat.set_shader_parameter("pixels", maxf(roundf(resolution_px * effective_layer_scale), 16.0))
		if bool(rec["has_dither"]):
			mat.set_shader_parameter("should_dither", bool(rec["default_dither"]) and dither_enabled)

	_update_visibility_notifier(visual_scale, effect_layer_scale)
	_sync_visibility_and_process()


func _compute_backlit_origin(dir_to_star: Vector2, dist_to_star_norm: float) -> Vector2:
	# Planets near the center sit directly in front of the background star -> pushed-out light_origin
	# produces deep backlit shadow across most of the disk. Outer planets see a fuller side-lit phase.
	var t := clampf(dist_to_star_norm, 0.0, 1.0)
	var eff_dist := lerpf(light_distance_near_star, light_distance_far_star, t)
	var dir := dir_to_star.normalized() if dir_to_star.length_squared() > 0.0001 else Vector2.UP
	return Vector2(0.5, 0.5) + dir * eff_dist


func _update_visibility_notifier(visual_scale: float, effect_layer_scale: float) -> void:
	if _disable_culling:
		_on_screen = true
		return
	var max_scale := 1.0
	for rec in _layer_records:
		var base_s: float = float(rec["base_layer_scale"])
		var eff_s: float = base_s * effect_layer_scale if base_s > 1.0 else base_s
		if eff_s > max_scale:
			max_scale = eff_s
	var half_extent := _world_size * visual_scale * max_scale * 0.6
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
	_sync_visibility_and_process()


func _on_screen_exited() -> void:
	_on_screen = false
	_sync_visibility_and_process()


func _sync_visibility_and_process() -> void:
	for rec in _layer_records:
		var sprite := rec["sprite"] as Sprite2D
		if sprite != null and is_instance_valid(sprite):
			sprite.visible = _on_screen
	var should_process := visible and _on_screen and not _anim.is_empty() and not is_zero_approx(_anim_speed_mult)
	set_process(should_process)


# Updates the day/night terminator relative to the central background star.
func set_light_direction(dir_to_star: Vector2, dist_to_star_norm: float = 1.0) -> void:
	var light: Vector2 = _compute_backlit_origin(dir_to_star, dist_to_star_norm)
	for mat in _lit_mats:
		mat.set_shader_parameter("light_origin", light)


func _process(delta: float) -> void:
	if not visible or _anim.is_empty() or is_zero_approx(_anim_speed_mult):
		return
	_time += delta * _anim_speed_mult
	for entry in _anim:
		(entry[0] as ShaderMaterial).set_shader_parameter("time", _time * float(entry[1]))


func _resolve_render_config(body: Dictionary, type: String) -> Dictionary:
	if body.has("render_config") and body["render_config"] is Dictionary:
		return body["render_config"]

	var gen := get_node_or_null("/root/UniverseGenerator")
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
	_layer_records.clear()
	_anim.clear()
	_lit_mats.clear()
	_built = false


func _palette(hexes: Array, shift: float, sat_mul: float) -> PackedColorArray:
	var out := PackedColorArray()
	for hex in hexes:
		var c := Color.html(str(hex))
		out.append(Color.from_hsv(fposmod(c.h + shift, 1.0), clampf(c.s * sat_mul, 0.0, 1.0), c.v, 1.0))
	return out


static func _get_shader(shader_name: String) -> Shader:
	if not _shader_cache.has(shader_name):
		var path: String = SHADER_DIR + shader_name + ".gdshader"
		if not ResourceLoader.exists(path):
			push_error("CelestialBody: missing shader file " + path)
			return null
		_shader_cache[shader_name] = load(path)
	return _shader_cache[shader_name]


static func _get_white_tex() -> ImageTexture:
	if _white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex
