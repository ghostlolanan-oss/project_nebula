class_name SpaceBackground
extends CanvasLayer

const STAR_SHADER_PATH := "res://shaders/scrolling_starfield.gdshader"

@export_group("Sector Backdrop Sprites (Layer 1)")
## Drag your hand-drawn nebula/space cloud PNG sprites here
@export var sector_backdrop_textures: Array[Texture2D] = []
## Displayed width/height of each sector sprite on screen (in pixels)
@export var backdrop_display_size: float = 2048.0
## Optional calm starfield gap (screen px) between adjacent sector backdrops
@export var interstellar_gap_px: float = 220.0
@export_range(0.01, 0.25, 0.005) var backdrop_parallax: float = 0.085
@export var auto_compute_parallax: bool = true
@export var max_active_sector_nodes: int = 4

@export_group("Starfield Layers (Layers 2-4)")
@export var star_tile_size: int = 1024
@export var star_scale: float = 1.0
@export var far_star_parallax: float = 0.14
@export var mid_star_parallax: float = 0.28
@export var near_star_parallax: float = 0.48

@export_group("Reserved Future Layers")
@export var animation_layer_parallax: float = 0.62
@export var midground_props_parallax: float = 0.78

@export_group("Camera Coupling")
@export_range(0.0, 0.25, 0.01) var zoom_coupling: float = 0.06
@export var default_void_color: Color = Color("#161923")

var _camera: Camera2D = null
var _base_void: ColorRect = null
var _sector_layer: Node2D = null
var _star_rects: Array[ColorRect] = []
var _star_mats: Array[ShaderMaterial] = []
var _star_parallaxes: Array[float] = []

var animation_layer: Node2D = null
var midground_props_layer: Node2D = null

var _systems: Array[Dictionary] = []
var _active_nodes: Dictionary = {} # system_index -> Sprite2D
var _texture_cache: Dictionary = {} # path -> Texture2D


func _ready() -> void:
	layer = -10
	_build_layer_stack()


func _build_layer_stack() -> void:
	# Layer 0: Non-black Power of Ten base void
	_base_void = ColorRect.new()
	_base_void.name = "BaseVoid"
	_base_void.color = default_void_color
	_base_void.set_anchors_preset(Control.PRESET_FULL_RECT)
	_base_void.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_base_void)

	# Layer 1: Hand-drawn star-system backdrop sprites
	_sector_layer = Node2D.new()
	_sector_layer.name = "SectorBackdropLayer"
	add_child(_sector_layer)

	# Layers 2, 3, 4: Three parallax starfields
	_star_parallaxes = [far_star_parallax, mid_star_parallax, near_star_parallax]
	var star_names: Array[String] = ["StarLayerFar", "StarLayerMid", "StarLayerNear"]
	var baked_names: Array[String] = ["stars_far.png", "stars_mid.png", "stars_near.png"]
	var twinkle_speeds: Array[float] = [1.4, 2.2, 3.1]
	var twinkle_amps: Array[float] = [0.16, 0.22, 0.28]

	var star_shader: Shader = load(STAR_SHADER_PATH) as Shader if ResourceLoader.exists(STAR_SHADER_PATH) else null

	for i in 3:
		var rect := ColorRect.new()
		rect.name = star_names[i]
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var baked_path := "res://assets/backgrounds/%s" % baked_names[i]
		var tex: Texture2D
		if ResourceLoader.exists(baked_path):
			tex = load(baked_path) as Texture2D
		else:
			tex = SpaceBackgroundGenerator.generate_starfield_texture(i, star_tile_size, 100 + i * 37)

		if star_shader != null:
			var mat := ShaderMaterial.new()
			mat.shader = star_shader
			mat.set_shader_parameter("star_tex", tex)
			mat.set_shader_parameter("tile_size", Vector2(float(tex.get_width()), float(tex.get_height())))
			mat.set_shader_parameter("scale_factor", star_scale)
			mat.set_shader_parameter("twinkle_speed", twinkle_speeds[i])
			mat.set_shader_parameter("twinkle_amount", twinkle_amps[i])
			rect.material = mat
			_star_mats.append(mat)
		else:
			_star_mats.append(null)

		add_child(rect)
		_star_rects.append(rect)

	# Layer 5: Reserved background animation layer (worms, dogfights, comets)
	animation_layer = Node2D.new()
	animation_layer.name = "AnimationLayer"
	add_child(animation_layer)

	# Layer 6: Reserved midground props layer (far planets, derelict stations)
	midground_props_layer = Node2D.new()
	midground_props_layer.name = "MidgroundPropsLayer"
	add_child(midground_props_layer)


func configure_star_systems(systems: Array[Dictionary]) -> void:
	_clear_active_backdrops()
	_systems = systems.duplicate(true)

	if auto_compute_parallax and _systems.size() >= 2:
		var min_spacing: float = _estimate_typical_neighbor_spacing()
		if min_spacing > 100.0:
			backdrop_parallax = clampf((backdrop_display_size + interstellar_gap_px) / min_spacing, 0.02, 0.22)


func set_target_camera(cam: Camera2D) -> void:
	_camera = cam


func _process(_delta: float) -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	if not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_2d()

	var cam_pos: Vector2 = Vector2.ZERO
	var cam_zoom: float = 1.0
	if is_instance_valid(_camera):
		cam_pos = _camera.get_screen_center_position()
		cam_zoom = (_camera.zoom.x + _camera.zoom.y) * 0.5

	var effective_zoom: float = lerpf(1.0, cam_zoom, zoom_coupling)

	# 1. Update seamless scrolling starfields
	for i in _star_mats.size():
		var mat: ShaderMaterial = _star_mats[i]
		if mat == null:
			continue
		var p: float = _star_parallaxes[i]
		var t_size: float = float(star_tile_size)
		var scroll := Vector2(
			fposmod(cam_pos.x * p, t_size),
			fposmod(cam_pos.y * p, t_size)
		)
		mat.set_shader_parameter("viewport_size", vp_size)
		mat.set_shader_parameter("scroll_px", scroll)
		mat.set_shader_parameter("scale_factor", star_scale * effective_zoom)

	# 2. Update Layer 0 void color cross-fade & Layer 1 hand-drawn sector sprites
	_update_sector_backdrops(cam_pos, vp_size, effective_zoom)

	# 3. Position reserved Layer 5 & Layer 6 containers in parallax space
	var half_vp := vp_size * 0.5
	animation_layer.position = half_vp - cam_pos * animation_layer_parallax
	midground_props_layer.position = half_vp - cam_pos * midground_props_parallax


func _update_sector_backdrops(cam_pos: Vector2, vp_size: Vector2, effective_zoom: float) -> void:
	if _systems.is_empty():
		return

	var ranked: Array[Dictionary] = []
	for idx in _systems.size():
		var s_pos: Vector2 = _systems[idx]["position"]
		ranked.append({
			"idx": idx,
			"dist_sq": cam_pos.distance_squared_to(s_pos),
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var keep_count: int = mini(max_active_sector_nodes, ranked.size())
	var keep_ids: Dictionary = {}
	var half_vp := vp_size * 0.5
	var cull_margin: float = (backdrop_display_size * 0.5 * effective_zoom) + maxf(vp_size.x, vp_size.y) * 0.65

	var blended_void := Color(0.0, 0.0, 0.0, 1.0)
	var total_weight: float = 0.0

	for r in keep_count:
		var idx: int = int(ranked[r]["idx"])
		var sys: Dictionary = _systems[idx]
		var s_pos: Vector2 = sys["position"]
		var s_seed: int = int(sys.get("seed", idx + 1))

		# Smoothly cross-fade Layer 0 void tint across the 3 closest star systems
		if r < 3:
			var dist: float = sqrt(float(ranked[r]["dist_sq"]))
			var w: float = 1.0 / pow(maxf(dist, 400.0), 2.0)
			var base_c: Color = SpaceBackgroundGenerator.get_void_color_for_seed(s_seed)
			blended_void.r += base_c.r * w
			blended_void.g += base_c.g * w
			blended_void.b += base_c.b * w
			total_weight += w

		# Pan hand-drawn sector sprite (skipped cleanly if no textures are assigned yet)
		var screen_offset: Vector2 = (s_pos - cam_pos) * backdrop_parallax * effective_zoom
		if absf(screen_offset.x) > cull_margin or absf(screen_offset.y) > cull_margin:
			continue

		var spr: Sprite2D = _active_nodes.get(idx, null) as Sprite2D
		if spr == null:
			spr = _create_sector_sprite(sys, idx)
			if spr == null:
				continue
			_sector_layer.add_child(spr)
			_active_nodes[idx] = spr

		keep_ids[idx] = true
		spr.position = half_vp + screen_offset
		var tex_w: float = float(spr.texture.get_width()) if spr.texture != null else backdrop_display_size
		var sc: float = (backdrop_display_size / maxf(tex_w, 1.0)) * effective_zoom
		spr.scale = Vector2(sc, sc)

	if total_weight > 0.0:
		_base_void.color = Color(
			blended_void.r / total_weight,
			blended_void.g / total_weight,
			blended_void.b / total_weight,
			1.0
		)

	for existing_id_key in _active_nodes.keys():
		var existing_id: int = int(existing_id_key)
		if not keep_ids.has(existing_id):
			var old_node: Node = _active_nodes[existing_id]
			if is_instance_valid(old_node):
				old_node.queue_free()
			_active_nodes.erase(existing_id)


func _create_sector_sprite(sys: Dictionary, idx: int) -> Sprite2D:
	var s_seed: int = int(sys.get("seed", idx + 1))
	var tex: Texture2D = null

	# 1. Explicit per-system sprite path if provided
	var tex_path: String = str(sys.get("texture_path", ""))
	if not tex_path.is_empty() and ResourceLoader.exists(tex_path):
		tex = _texture_cache.get(tex_path, null) as Texture2D
		if tex == null:
			tex = load(tex_path) as Texture2D
			_texture_cache[tex_path] = tex

	# 2. Otherwise pick deterministically from the Inspector texture array
	if tex == null and not sector_backdrop_textures.is_empty():
		tex = sector_backdrop_textures[absi(s_seed) % sector_backdrop_textures.size()]

	if tex == null:
		return null

	var spr := Sprite2D.new()
	spr.texture = tex
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return spr


func _estimate_typical_neighbor_spacing() -> float:
	var nearest_dists: Array[float] = []
	for i in _systems.size():
		var p_i: Vector2 = _systems[i]["position"]
		var best_d2: float = INF
		for j in _systems.size():
			if i == j:
				continue
			var d2: float = p_i.distance_squared_to(_systems[j]["position"])
			if d2 < best_d2:
				best_d2 = d2
		if best_d2 < INF:
			nearest_dists.append(sqrt(best_d2))
	if nearest_dists.is_empty():
		return 24000.0
	nearest_dists.sort()
	return nearest_dists[nearest_dists.size() / 2]


func _clear_active_backdrops() -> void:
	for node in _active_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	_active_nodes.clear()
