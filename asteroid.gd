extends RigidBody2D
class_name Asteroid

enum SizeTier {
	SMALL = 64,
	MEDIUM = 128,
	LARGE = 210,
}

enum ClusterShape {
	CONVEX_BLOB,
	CONCAVE_CRESCENT,
	CONCAVE_L_BEND,
	TWIN_LOBE,
}

enum AsteroidVariant {
	ROCKY,
	ICY,
	METALLIC_SILVER,
	METALLIC_GOLD,
	DARK_BLUE_ICE,
	OBSIDIAN,
}

const VARIANT_SHADERS: Dictionary = {
	AsteroidVariant.ICY: "res://shaders/asteroids/asteroid_icy.gdshader",
	AsteroidVariant.METALLIC_SILVER: "res://shaders/asteroids/asteroid_metallic_silver.gdshader",
	AsteroidVariant.METALLIC_GOLD: "res://shaders/asteroids/asteroid_metallic_gold.gdshader",
	AsteroidVariant.DARK_BLUE_ICE: "res://shaders/asteroids/asteroid_dark_blue_ice.gdshader",
	AsteroidVariant.OBSIDIAN: "res://shaders/asteroids/asteroid_obsidian.gdshader",
}

# Pre-calculated yields per variant & size tier ("bonus" = independent +0..1 flat rolls at spawn)
const VARIANT_LOOT_TABLES: Dictionary = {
	AsteroidVariant.ROCKY: {
		SizeTier.SMALL:  {"fixed": {&"silica": 1}, "bonus": [&"ferrum"]},
		SizeTier.MEDIUM: {"fixed": {&"silica": 2, &"ferrum": 1}, "bonus": [&"silica"]},
		SizeTier.LARGE:  {"fixed": {&"silica": 3, &"ferrum": 2}, "bonus": [&"silica"]},
	},
	AsteroidVariant.ICY: {
		SizeTier.SMALL:  {"fixed": {&"hydro": 1}, "bonus": []},
		SizeTier.MEDIUM: {"fixed": {&"hydro": 2, &"oxa": 1}, "bonus": [&"hydro", &"silica"]},
		SizeTier.LARGE:  {"fixed": {&"hydro": 3, &"oxa": 2}, "bonus": [&"oxa", &"silica"]},
	},
	AsteroidVariant.DARK_BLUE_ICE: {
		SizeTier.SMALL:  {"fixed": {&"oxa": 1}, "bonus": []},
		SizeTier.MEDIUM: {"fixed": {&"oxa": 2, &"nevun": 1}, "bonus": [&"oxa"]},
		SizeTier.LARGE:  {"fixed": {&"oxa": 3, &"nevun": 2}, "bonus": [&"nevun"]},
	},
	AsteroidVariant.METALLIC_SILVER: {
		SizeTier.SMALL:  {"fixed": {&"ferrum": 1}, "bonus": [&"silica"]},
		SizeTier.MEDIUM: {"fixed": {&"ferrum": 2, &"silica": 1}, "bonus": [&"ndymium"]},
		SizeTier.LARGE:  {"fixed": {&"ferrum": 4, &"ndymium": 1}, "bonus": [&"ferrum", &"ndymium"]},
	},
	AsteroidVariant.METALLIC_GOLD: {
		SizeTier.SMALL:  {"fixed": {&"aurum": 1}, "bonus": []},
		SizeTier.MEDIUM: {"fixed": {&"ferrum": 2, &"aurum": 1}, "bonus": [&"aurum"]},
		SizeTier.LARGE:  {"fixed": {&"ferrum": 3, &"aurum": 2}, "bonus": [&"aurum"]},
	},
	AsteroidVariant.OBSIDIAN: {
		SizeTier.SMALL:  {"fixed": {&"ndymium": 1}, "bonus": []},
		SizeTier.MEDIUM: {"fixed": {&"silica": 1, &"ndymium": 2}, "bonus": [&"ndymium", &"silica"]},
		SizeTier.LARGE:  {"fixed": {&"ndymium": 3, &"silica": 2}, "bonus": [&"ndymium"]},
	},
}

static var _variant_shader_cache: Dictionary = {}

@export var asteroid_variant: AsteroidVariant = AsteroidVariant.ROCKY
@export var system_star_type: String = "red_dwarf"
@export_range(0.0, 1.0) var bonus_drop_chance: float = 0.50 # Chance for the +1 bonus primary resource

@export var size_tier: SizeTier = SizeTier.LARGE
@export var health: float = 50.0
@export var is_background_decor: bool = false
@export var force_chunky_shape: bool = false
@export var start_turret_protected: bool = false
# World pixels per art pixel (4 gives 64x64 art px for Large, 32x32 Medium, 16x16 Small)
@export_range(1, 8) var art_pixel_size: int = 4
@export var min_spin_speed: float = 0.08
@export var max_spin_speed: float = 0.25
@export var split_impulse_min: float = 28.0
@export var split_impulse_max: float = 70.0
# Minimum number of art pixels a chunk must contain (prevents thin 2-3 px slivers)
@export var min_chunk_pixels: int = 24

@export var custom_color_ramp: GradientTexture1D
@export var resource_chunk_scene: PackedScene = preload("res://ResourceChunk.tscn")
@export var drops_on_chunk_break: int = 0
@export var drops_on_destroy_min: int = 0
@export var drops_on_destroy_max: int = 1
@export_range(0.0, 1.0) var small_chunk_drop_chance: float = 0.6

@onready var polygon: Polygon2D = $Polygon2D
@onready var base_collision_shape: CollisionShape2D = $CollisionShape2D

static var _default_ramp: GradientTexture1D
static var _default_physics_material: PhysicsMaterial
static var _cached_asteroid_scene: PackedScene

var asteroid_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_destroying: bool = false

# Inherited state when spawned as a broken-off regional piece (guarantees 1:1 visual consistency
# without re-running normal baking, seam extraction, or convex hull generation)
var inherited_from_parent: bool = false
var pattern_origin_offset: Vector2 = Vector2.ZERO
var _inherited_grid_size: int = 0
var _inherited_chunk_grid: PackedInt32Array = PackedInt32Array()
var _inherited_chunks: Dictionary = {}        # chunk_id -> Dictionary(facet_normal, albedo_bias, region_id, active)
var _inherited_edges: Dictionary = {}         # edge_key -> full seam Dictionary (with shifted samples)
var _inherited_shape_bytes: PackedByteArray = PackedByteArray()
var _inherited_chunk_hulls: Dictionary = {}   # chunk_id -> PackedVector2Array (already shifted to child local space)

# Runtime asteroid state
var _mat: ShaderMaterial
var _tex_size: int = 64
var _half_size: float = 100.0
var _max_health: float = 36.0

var _chunk_grid: PackedInt32Array = PackedInt32Array() # -1 = empty, >=0 = chunk_id
var _chunks: Dictionary = {}                           # chunk_id -> metadata
var _edges: Dictionary = {}                            # "a_b" -> seam metadata & ordered pixels
var _chunk_hulls: Dictionary = {}                      # chunk_id -> PackedVector2Array (cached convex hulls)

# Cached GPU textures & backing buffers (avoids per-hit/per-split reallocations & rebakes)
var _shape_tex: ImageTexture
var _shape_bytes: PackedByteArray = PackedByteArray()
var _crack_tex: ImageTexture
var _crack_img: Image
var _base_crack_bytes: PackedByteArray = PackedByteArray()
var _base_crack_tex_size: int = 0
var _crack_dirty: bool = false

var _extra_colliders: Array[CollisionShape2D] = []
var _debris_tween: Tween
var _mounted_turrets: Array[Dictionary] = [] # {"node": Node2D, "chunk_id": int}
var _turret_protected: bool = false


func _ready() -> void:
	scale = Vector2.ONE
	polygon.scale = Vector2.ONE

	if is_background_decor:
		freeze = true
		freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
		collision_layer = 0
		collision_mask = 0
		gravity_scale = 0.0
		if base_collision_shape != null:
			base_collision_shape.disabled = true
		polygon.z_index = 0
		set_physics_process(false)
	else:
		_turret_protected = start_turret_protected
		if _turret_protected:
			collision_layer = 0
			collision_mask = 0
			if base_collision_shape != null:
				base_collision_shape.disabled = true
		else:
			collision_layer = 2
			collision_mask = 2 # Change to (1 | 2) if your player ship is on Layer 1 and should also collide
		gravity_scale = 0.0
		lock_rotation = false
		can_sleep = true
		angular_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
		angular_damp = 0.0

		if physics_material_override == null:
			if _default_physics_material == null:
				_default_physics_material = PhysicsMaterial.new()
				_default_physics_material.bounce = 0.35
				_default_physics_material.friction = 0.25
			physics_material_override = _default_physics_material

	polygon.antialiased = false
	polygon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	polygon.color = Color.WHITE

	_setup_unique_material()
	generate_asteroid()


func _setup_unique_material() -> void:
	var src_mat := polygon.material as ShaderMaterial
	if src_mat == null:
		return

	if (
		not is_background_decor
		and not inherited_from_parent
		and asteroid_variant != AsteroidVariant.ROCKY
		and VARIANT_SHADERS.has(asteroid_variant)
	):
		var sh_path: String = str(VARIANT_SHADERS[asteroid_variant])
		if not _variant_shader_cache.has(sh_path) and ResourceLoader.exists(sh_path):
			_variant_shader_cache[sh_path] = load(sh_path)
		var variant_shader := _variant_shader_cache.get(sh_path) as Shader
		if variant_shader != null:
			_mat = ShaderMaterial.new()
			_mat.shader = variant_shader
			polygon.material = _mat
			return

	_mat = src_mat.duplicate() as ShaderMaterial
	polygon.material = _mat

	if is_background_decor:
		_mat.set_shader_parameter(&"use_color_ramp", false)
		_mat.set_shader_parameter(&"color_shadow", Color(0.11, 0.12, 0.14, 1.0))
		_mat.set_shader_parameter(&"color_mid", Color(0.20, 0.22, 0.25, 1.0))
		_mat.set_shader_parameter(&"color_highlight", Color(0.32, 0.34, 0.38, 1.0))
	elif custom_color_ramp != null:
		_mat.set_shader_parameter(&"color_ramp", custom_color_ramp)
		_mat.set_shader_parameter(&"use_color_ramp", true)
	elif asteroid_variant == AsteroidVariant.ROCKY and _mat.get_shader_parameter(&"color_ramp") == null:
		_mat.set_shader_parameter(&"color_ramp", _get_default_color_ramp())


static func _get_default_color_ramp() -> GradientTexture1D:
	if _default_ramp == null:
		var grad := Gradient.new()
		grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		grad.offsets = PackedFloat32Array([0.0, 0.333, 0.667])
		grad.colors = PackedColorArray([
			Color("#352226"), # Deep plum-brown shadow
			Color("#7F3832"), # Terracotta midtone
			Color("#DEA166"), # Warm ochre highlight
		])
		_default_ramp = GradientTexture1D.new()
		_default_ramp.gradient = grad
		_default_ramp.width = 64
	return _default_ramp


# ============================================================================
# 1. BOTTOM-UP CHUNK GENERATION + PERLIN CURVING + WFC REGIONAL COLLAPSE
# ============================================================================
func generate_asteroid() -> void:
	if asteroid_seed == 0:
		asteroid_seed = randi()

	var rng := RandomNumberGenerator.new()
	rng.seed = asteroid_seed

	_half_size = float(size_tier) * 0.5
	_tex_size = maxi(8, int(round(float(size_tier) / float(art_pixel_size))))
	_max_health = maxf(health, 1.0)

	var reused_shape := false
	if is_background_decor:
		_generate_fresh_chunk_cluster(rng)
		_edges.clear()
		_chunk_hulls.clear()
	elif inherited_from_parent and not _inherited_chunk_grid.is_empty():
		_tex_size = _inherited_grid_size
		_chunk_grid = _inherited_chunk_grid
		_chunks = _inherited_chunks

		if _edges_have_samples(_inherited_edges):
			_edges = _inherited_edges
		else:
			_extract_seams_from_grid(rng, _inherited_edges)

		if not _inherited_chunk_hulls.is_empty():
			_chunk_hulls = _inherited_chunk_hulls

		if _inherited_shape_bytes.size() == _tex_size * _tex_size * 4:
			_shape_bytes = _inherited_shape_bytes
			reused_shape = true
	else:
		_generate_fresh_chunk_cluster(rng)
		_run_wfc_regional_collapse(rng)
		_extract_seams_from_grid(rng, {})
		_assign_fixed_chunk_loot(rng)
		_chunk_hulls.clear()

	_rebuild_visuals_and_colliders(reused_shape)

	if not is_background_decor:
		var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
		angular_velocity = spin_dir * rng.randf_range(min_spin_speed, max_spin_speed)

	if _mat != null:
		var seed_float := float(asteroid_seed % 10000) * 0.137 + 1.0
		_mat.set_shader_parameter(&"seed", seed_float)
		_mat.set_shader_parameter(&"render_half_size", _half_size)
		_mat.set_shader_parameter(&"pattern_origin_offset", pattern_origin_offset)
		_mat.set_shader_parameter(&"art_pixel_world", float(art_pixel_size))
	update_star_light(star_world_pos)


static func star_type_allows_ndymium(p_star_type: String) -> bool:
	return (
		p_star_type == "black_hole"
		or p_star_type == "supermassive_black_hole"
		or p_star_type == "neutron_star"
		or p_star_type == "pulsar"
		or p_star_type == "magnetar"
	)


func _assign_fixed_chunk_loot(rng: RandomNumberGenerator) -> void:
	if is_background_decor or _chunks.is_empty():
		return

	var variant_table: Dictionary = VARIANT_LOOT_TABLES.get(
		asteroid_variant,
		VARIANT_LOOT_TABLES[AsteroidVariant.ROCKY]
	)
	var tier_entry: Dictionary = variant_table.get(size_tier, variant_table[SizeTier.SMALL])

	# Metallic Silver only drops Nd in Neutron Star & Black Hole systems; otherwise Si replaces Nd
	var replace_silver_nd_with_si: bool = (
		asteroid_variant == AsteroidVariant.METALLIC_SILVER
		and not star_type_allows_ndymium(system_star_type)
	)

	# 1. Pre-calculate exact drops once at spawn (flat RNG before any damage occurs)
	var bag: Array[StringName] = []
	var fixed_map: Dictionary = tier_entry.get("fixed", {})
	for res_type in fixed_map.keys():
		var resolved_res: StringName = res_type as StringName
		if replace_silver_nd_with_si and resolved_res == &"ndymium":
			resolved_res = &"silica"
		var qty: int = int(fixed_map[res_type])
		for _q in range(qty):
			bag.append(resolved_res)

	var bonus_list: Array = tier_entry.get("bonus", [])
	for bonus_var in bonus_list:
		var bonus_res: StringName = bonus_var as StringName
		if replace_silver_nd_with_si and bonus_res == &"ndymium":
			bonus_res = &"silica"
		if bonus_res != &"" and rng.randf() < bonus_drop_chance:
			bag.append(bonus_res)

	# 2. Initialize empty loot slots on every chunk & shuffle chunk order
	var cids: Array[int] = []
	for cid_var in _chunks.keys():
		var cid: int = int(cid_var)
		(_chunks[cid] as Dictionary)["loot"] = []
		cids.append(cid)

	for i in range(cids.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = cids[i]
		cids[i] = cids[j]
		cids[j] = tmp

	# 3. Assign every pre-rolled resource across chunks so 100% of the bag is guaranteed to drop
	for idx in range(bag.size()):
		var target_cid: int = cids[idx % cids.size()]
		var chunk_data: Dictionary = _chunks[target_cid]
		(chunk_data["loot"] as Array).append(bag[idx])


func _edges_have_samples(edges_dict: Dictionary) -> bool:
	if edges_dict.is_empty():
		return _chunks.size() <= 1
	for k_var in edges_dict.keys():
		var e: Dictionary = edges_dict[k_var]
		return e.has("samples")
	return false


func _generate_fresh_chunk_cluster(rng: RandomNumberGenerator) -> void:
	var desired_chunks: int
	match size_tier:
		SizeTier.LARGE:
			desired_chunks = rng.randi_range(7, 11)
		SizeTier.MEDIUM:
			desired_chunks = rng.randi_range(5, 7)
		_:
			desired_chunks = rng.randi_range(1, 2)

	var shape_type: ClusterShape
	if force_chunky_shape:
		shape_type = ClusterShape.CONVEX_BLOB if rng.randf() < 0.72 else ClusterShape.TWIN_LOBE
	else:
		shape_type = rng.randi_range(0, 3) as ClusterShape
	var orient := rng.randf_range(0.0, TAU)
	var center := Vector2(_tex_size * 0.5, _tex_size * 0.5)
	var max_r := float(_tex_size) * 0.36

	# 1. Place well-spaced chunk centers in concave or convex arrangements
	var sites: Array[Vector2] = []
	var site_radii: Array[float] = []

	if desired_chunks == 1:
		sites.append(center)
		site_radii.append(float(_tex_size) * 0.34)
	else:
		var min_spacing := maxf(float(_tex_size) * 0.18, 4.5)
		var min_spacing_sq := min_spacing * min_spacing
		var base_lobe_r := clampf(float(_tex_size) / sqrt(float(desired_chunks)) * 0.44, 4.5, float(_tex_size) * 0.24)
		var max_cluster_d_sq := (base_lobe_r * 1.65) * (base_lobe_r * 1.65)

		for _attempt in range(320):
			if sites.size() >= desired_chunks:
				break
			var candidate := _sample_cluster_point(rng, shape_type, max_r).rotated(orient) + center
			var ok := true
			var min_d2 := INF
			for existing in sites:
				var d2 := candidate.distance_squared_to(existing)
				if d2 < min_spacing_sq:
					ok = false
					break
				if d2 < min_d2:
					min_d2 = d2
			if ok and not sites.is_empty() and min_d2 > max_cluster_d_sq:
				ok = false
			if ok:
				sites.append(candidate)
				site_radii.append(base_lobe_r * rng.randf_range(0.86, 1.16))

		# Fallback guarantee if cluster constraints were too tight
		while sites.size() < mini(desired_chunks, 5):
			var a := TAU * float(sites.size()) / float(maxi(desired_chunks, 1))
			sites.append(center + Vector2(cos(a), sin(a)) * (max_r * 0.45))
			site_radii.append(base_lobe_r)

	# 2. Perlin noise for lumpy organic outer curving + subtle wavy internal seams
	var outer_noise := FastNoiseLite.new()
	outer_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	outer_noise.seed = asteroid_seed
	outer_noise.frequency = 0.085
	outer_noise.fractal_octaves = 2

	var seam_noise := FastNoiseLite.new()
	seam_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	seam_noise.seed = asteroid_seed + 7919
	seam_noise.frequency = 0.11
	seam_noise.fractal_octaves = 1

	var total := _tex_size * _tex_size
	_chunk_grid.resize(total)
	_chunk_grid.fill(-1)

	# Precompute site coordinates & squared falloff radii to avoid sqrt on distant lobes
	var site_count := sites.size()
	var sx_arr := PackedFloat32Array()
	var sy_arr := PackedFloat32Array()
	var inv_r_arr := PackedFloat32Array()
	var max_r2_arr := PackedFloat32Array()
	sx_arr.resize(site_count)
	sy_arr.resize(site_count)
	inv_r_arr.resize(site_count)
	max_r2_arr.resize(site_count)
	for i in range(site_count):
		sx_arr[i] = sites[i].x
		sy_arr[i] = sites[i].y
		var eff_r := site_radii[i] * 1.48
		inv_r_arr[i] = 1.0 / maxf(eff_r, 0.001)
		max_r2_arr[i] = eff_r * eff_r

	# 3. Rasterize lumpy curved metaball union & assign Voronoi chunk IDs
	for y in range(2, _tex_size - 2):
		var row_off := y * _tex_size
		var py := float(y) + 0.5
		for x in range(2, _tex_size - 2):
			var px := float(x) + 0.5

			# Smooth metaball field of chunk lobes + Perlin noise curving
			var field := 0.0
			for i in range(site_count):
				var dx := px - sx_arr[i]
				var dy := py - sy_arr[i]
				var d2 := dx * dx + dy * dy
				if d2 >= max_r2_arr[i]:
					continue
				var t := 1.0 - sqrt(d2) * inv_r_arr[i]
				field += t * t * (3.0 - 2.0 * t)

			# Fast reject before evaluating Perlin noise (noise amplitude is at most +-0.28)
			if field < 0.18:
				continue
			var n_val := outer_noise.get_noise_2d(px, py)
			if field + n_val * 0.28 < 0.46:
				continue

			# Slightly Perlin-warped Voronoi assignment gives organic yet polyhedral chunk faces
			var wx := px + seam_noise.get_noise_2d(px, py) * 2.2
			var wy := py + seam_noise.get_noise_2d(px + 53.7, py - 29.1) * 2.2

			var best_id := 0
			var best_d2 := INF
			for i in range(site_count):
				var dx := wx - sx_arr[i]
				var dy := wy - sy_arr[i]
				var d2 := dx * dx + dy * dy
				if d2 < best_d2:
					best_d2 = d2
					best_id = i
			_chunk_grid[row_off + x] = best_id

	# 4. Enforce single connected body + merge any sliver/tiny chunks (< min_chunk_pixels)
	_keep_largest_pixel_island()
	_cleanup_thin_and_tiny_chunks()
	_smooth_and_validate_chunk_seams()

	# 5. Build persistent chunk metadata (soft 3D facet normal + subtle albedo bias)
	_chunks.clear()
	var centroids := _compute_all_chunk_centroids_px()
	var active_ids := _scan_unique_chunk_ids()
	for cid in active_ids:
		var c_center: Vector2 = centroids.get(cid, center)
		var radial := (c_center - center) / maxf(float(_tex_size) * 0.5, 1.0)
		var rand_tilt := Vector2(rng.randf_range(-0.48, 0.48), rng.randf_range(-0.48, 0.48))
		var facet_n := Vector3(radial.x * 0.55 + rand_tilt.x, radial.y * 0.55 + rand_tilt.y, 1.0).normalized()
		_chunks[cid] = {
			"facet_normal": facet_n,
			"albedo_bias": rng.randf_range(-0.055, 0.055),
			"region_id": 0,
			"active": true,
		}


func _sample_cluster_point(rng: RandomNumberGenerator, shape: ClusterShape, max_r: float) -> Vector2:
	match shape:
		ClusterShape.CONCAVE_CRESCENT:
			var a := rng.randf_range(-PI * 0.72, PI * 0.72)
			var r := max_r * rng.randf_range(0.45, 0.92)
			return Vector2(cos(a) * r - max_r * 0.25, sin(a) * r)
		ClusterShape.CONCAVE_L_BEND:
			if rng.randf() < 0.55:
				return Vector2(rng.randf_range(-max_r * 0.85, max_r * 0.85), rng.randf_range(-max_r * 0.75, -max_r * 0.05))
			else:
				return Vector2(rng.randf_range(-max_r * 0.85, -max_r * 0.05), rng.randf_range(-max_r * 0.2, max_r * 0.85))
		ClusterShape.TWIN_LOBE:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			return Vector2(side * max_r * rng.randf_range(0.15, 0.78), rng.randf_range(-max_r * 0.58, max_r * 0.58))
		_:
			var a := rng.randf_range(0.0, TAU)
			var r := sqrt(rng.randf()) * max_r * 0.85
			return Vector2(cos(a), sin(a)) * r


func _keep_largest_pixel_island() -> void:
	var total := _tex_size * _tex_size
	var visited := PackedByteArray()
	visited.resize(total)
	var queue := PackedInt32Array()
	queue.resize(total)

	var best_island_start := -1
	var best_island_size := 0
	var best_island := PackedInt32Array()

	for idx in range(total):
		if _chunk_grid[idx] < 0 or visited[idx] == 1:
			continue
		var head := 0
		var tail := 0
		queue[tail] = idx
		tail += 1
		visited[idx] = 1

		while head < tail:
			var cur := queue[head]
			head += 1
			var cx := cur % _tex_size
			var cy := cur / _tex_size
			if cx + 1 < _tex_size:
				var n := cur + 1
				if _chunk_grid[n] >= 0 and visited[n] == 0:
					visited[n] = 1
					queue[tail] = n
					tail += 1
			if cx > 0:
				var n := cur - 1
				if _chunk_grid[n] >= 0 and visited[n] == 0:
					visited[n] = 1
					queue[tail] = n
					tail += 1
			if cy + 1 < _tex_size:
				var n := cur + _tex_size
				if _chunk_grid[n] >= 0 and visited[n] == 0:
					visited[n] = 1
					queue[tail] = n
					tail += 1
			if cy > 0:
				var n := cur - _tex_size
				if _chunk_grid[n] >= 0 and visited[n] == 0:
					visited[n] = 1
					queue[tail] = n
					tail += 1

		if tail > best_island_size:
			best_island_size = tail
			best_island_start = idx
			best_island = queue.slice(0, tail)

	if best_island_start < 0:
		return

	var keep := PackedByteArray()
	keep.resize(total)
	for i in range(best_island_size):
		keep[best_island[i]] = 1
	for idx in range(total):
		if keep[idx] == 0 and _chunk_grid[idx] >= 0:
			_chunk_grid[idx] = -1


# Guarantees every chunk is solid and thick (no 2-3 pixel slivers or tiny detached pockets)
func _cleanup_thin_and_tiny_chunks() -> void:
	var min_area := maxi(min_chunk_pixels if size_tier == SizeTier.LARGE else int(min_chunk_pixels * 0.55), 10)
	var min_core_px := 4 if size_tier == SizeTier.LARGE else 2

	for _pass in range(6):
		var counts: Dictionary = {}
		var core_counts: Dictionary = {}
		var neighbor_votes: Dictionary = {} # cid -> Dictionary(other_cid -> touching_px_count)

		for y in range(1, _tex_size - 1):
			var r := y * _tex_size
			for x in range(1, _tex_size - 1):
				var idx := r + x
				var cid := _chunk_grid[idx]
				if cid < 0:
					continue
				counts[cid] = int(counts.get(cid, 0)) + 1

				var nb0 := _chunk_grid[idx - 1]
				var nb1 := _chunk_grid[idx + 1]
				var nb2 := _chunk_grid[idx - _tex_size]
				var nb3 := _chunk_grid[idx + _tex_size]
				if nb0 == cid and nb1 == cid and nb2 == cid and nb3 == cid:
					core_counts[cid] = int(core_counts.get(cid, 0)) + 1
				else:
					var vmap: Dictionary
					if neighbor_votes.has(cid):
						vmap = neighbor_votes[cid]
					else:
						vmap = {}
						neighbor_votes[cid] = vmap
					if nb0 >= 0 and nb0 != cid:
						vmap[nb0] = int(vmap.get(nb0, 0)) + 1
					if nb1 >= 0 and nb1 != cid:
						vmap[nb1] = int(vmap.get(nb1, 0)) + 1
					if nb2 >= 0 and nb2 != cid:
						vmap[nb2] = int(vmap.get(nb2, 0)) + 1
					if nb3 >= 0 and nb3 != cid:
						vmap[nb3] = int(vmap.get(nb3, 0)) + 1

		if counts.size() <= 1:
			break

		var merged_any := false
		for cid_var in counts.keys():
			var cid: int = cid_var
			var area: int = counts[cid]
			var core_px: int = int(core_counts.get(cid, 0))
			if area < min_area or core_px < min_core_px:
				if neighbor_votes.has(cid):
					var vmap: Dictionary = neighbor_votes[cid]
					var best_nb := -1
					var best_cnt := -1
					for nb_var in vmap.keys():
						var nb: int = nb_var
						var cnt: int = vmap[nb]
						if cnt > best_cnt:
							best_cnt = cnt
							best_nb = nb
					if best_nb >= 0:
						for i in range(_chunk_grid.size()):
							if _chunk_grid[i] == cid:
								_chunk_grid[i] = best_nb
						merged_any = true
						break
		if not merged_any:
			break


# Smooths jagged Voronoi seam kinks and eliminates any stray disconnected sub-pockets per chunk ID
func _smooth_and_validate_chunk_seams() -> void:
	var total := _tex_size * _tex_size

	# 1. Majority-vote smoothing pass on internal seams (only allocates votes on actual seam pixels)
	var smoothed := _chunk_grid.duplicate()
	var votes: Dictionary = {}
	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		var pr := r - _tex_size
		var nr := r + _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			var cid: int = _chunk_grid[idx]
			if cid < 0:
				continue

			var n0: int = _chunk_grid[pr + x - 1]
			var n1: int = _chunk_grid[pr + x]
			var n2: int = _chunk_grid[pr + x + 1]
			var n3: int = _chunk_grid[idx - 1]
			var n4: int = _chunk_grid[idx + 1]
			var n5: int = _chunk_grid[nr + x - 1]
			var n6: int = _chunk_grid[nr + x]
			var n7: int = _chunk_grid[nr + x + 1]
			if (n0 < 0 or n0 == cid) and (n1 < 0 or n1 == cid) and (n2 < 0 or n2 == cid) and \
				(n3 < 0 or n3 == cid) and (n4 < 0 or n4 == cid) and (n5 < 0 or n5 == cid) and \
				(n6 < 0 or n6 == cid) and (n7 < 0 or n7 == cid):
				continue

			votes.clear()
			votes[cid] = 1
			if n0 >= 0: votes[n0] = int(votes.get(n0, 0)) + 1
			if n1 >= 0: votes[n1] = int(votes.get(n1, 0)) + 1
			if n2 >= 0: votes[n2] = int(votes.get(n2, 0)) + 1
			if n3 >= 0: votes[n3] = int(votes.get(n3, 0)) + 1
			if n4 >= 0: votes[n4] = int(votes.get(n4, 0)) + 1
			if n5 >= 0: votes[n5] = int(votes.get(n5, 0)) + 1
			if n6 >= 0: votes[n6] = int(votes.get(n6, 0)) + 1
			if n7 >= 0: votes[n7] = int(votes.get(n7, 0)) + 1

			var best_cid: int = cid
			var best_cnt: int = int(votes[cid])
			for k_var in votes.keys():
				var k_cid: int = k_var
				var cnt: int = votes[k_cid]
				if cnt > best_cnt + 1:
					best_cnt = cnt
					best_cid = k_cid
			smoothed[idx] = best_cid
	_chunk_grid = smoothed

	# 2. Single-pass connectivity check across all chunks at once
	var visited := PackedByteArray()
	visited.resize(total)
	var comps_by_cid: Dictionary = {} # cid -> Array[PackedInt32Array]
	var q := PackedInt32Array()
	q.resize(total)

	for idx in range(total):
		var target_cid: int = _chunk_grid[idx]
		if target_cid < 0 or visited[idx] == 1:
			continue
		var head := 0
		var tail := 0
		q[tail] = idx
		tail += 1
		visited[idx] = 1
		while head < tail:
			var cur: int = q[head]
			head += 1
			var cx: int = cur % _tex_size
			var cy: int = cur / _tex_size
			if cx + 1 < _tex_size:
				var nidx := cur + 1
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q[tail] = nidx
					tail += 1
			if cx > 0:
				var nidx := cur - 1
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q[tail] = nidx
					tail += 1
			if cy + 1 < _tex_size:
				var nidx := cur + _tex_size
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q[tail] = nidx
					tail += 1
			if cy > 0:
				var nidx := cur - _tex_size
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q[tail] = nidx
					tail += 1
		var comp := q.slice(0, tail)
		if not comps_by_cid.has(target_cid):
			comps_by_cid[target_cid] = [comp]
		else:
			(comps_by_cid[target_cid] as Array).append(comp)

	for target_cid_var in comps_by_cid.keys():
		var target_cid: int = target_cid_var
		var components: Array = comps_by_cid[target_cid]
		if components.size() <= 1:
			continue

		var keep_i := 0
		for i in range(1, components.size()):
			if (components[i] as PackedInt32Array).size() > (components[keep_i] as PackedInt32Array).size():
				keep_i = i

		for i in range(components.size()):
			if i == keep_i:
				continue
			var comp: PackedInt32Array = components[i]
			var nb_votes: Dictionary = {}
			for px in comp:
				var cx: int = px % _tex_size
				var cy: int = px / _tex_size
				if cx + 1 < _tex_size:
					var nb: int = _chunk_grid[px + 1]
					if nb >= 0 and nb != target_cid: nb_votes[nb] = int(nb_votes.get(nb, 0)) + 1
				if cx > 0:
					var nb: int = _chunk_grid[px - 1]
					if nb >= 0 and nb != target_cid: nb_votes[nb] = int(nb_votes.get(nb, 0)) + 1
				if cy + 1 < _tex_size:
					var nb: int = _chunk_grid[px + _tex_size]
					if nb >= 0 and nb != target_cid: nb_votes[nb] = int(nb_votes.get(nb, 0)) + 1
				if cy > 0:
					var nb: int = _chunk_grid[px - _tex_size]
					if nb >= 0 and nb != target_cid: nb_votes[nb] = int(nb_votes.get(nb, 0)) + 1

			var replacement: int = -1
			var best_v := -1
			for nb_var in nb_votes.keys():
				var nb: int = nb_var
				var v: int = nb_votes[nb]
				if v > best_v:
					best_v = v
					replacement = nb

			for px in comp:
				_chunk_grid[px] = replacement


# Shaves sharp pointy corners/spurs along freshly broken edges and strips any disconnected stray pixels.
# Bounded to the active pixel bounding box + PackedInt32Array BFS for minimal split-frame latency.
func _round_and_clean_broken_grid(
	grid: PackedInt32Array,
	grid_size: int,
	passes: int = 1,
	bx_min: int = 1,
	by_min: int = 1,
	bx_max: int = -1,
	by_max: int = -1
) -> PackedInt32Array:
	var out := grid.duplicate()
	var total := grid_size * grid_size
	if out.size() != total:
		return out

	var min_x := maxi(1, bx_min)
	var min_y := maxi(1, by_min)
	var max_x := mini(grid_size - 2, bx_max if bx_max >= 0 else grid_size - 2)
	var max_y := mini(grid_size - 2, by_max if by_max >= 0 else grid_size - 2)

	# 1. Morphological corner chamfering within active bounds
	var to_erode := PackedInt32Array()
	for _p in range(passes):
		to_erode.clear()
		for y in range(min_y, max_y + 1):
			var r := y * grid_size
			for x in range(min_x, max_x + 1):
				var idx := r + x
				if out[idx] < 0:
					continue

				var card := 0
				if out[idx - 1] >= 0: card += 1
				if out[idx + 1] >= 0: card += 1
				if out[idx - grid_size] >= 0: card += 1
				if out[idx + grid_size] >= 0: card += 1

				if card <= 1:
					to_erode.append(idx)
					continue

				if card == 2:
					var moore := card
					if out[idx - grid_size - 1] >= 0: moore += 1
					if out[idx - grid_size + 1] >= 0: moore += 1
					if out[idx + grid_size - 1] >= 0: moore += 1
					if out[idx + grid_size + 1] >= 0: moore += 1
					if moore <= 3:
						to_erode.append(idx)

		if to_erode.is_empty():
			break
		for idx in to_erode:
			out[idx] = -1

	# 2. Keep only the single largest 4-connected solid island (bounded BFS, zero Array allocations)
	var visited := PackedByteArray()
	visited.resize(total)
	var q := PackedInt32Array()
	q.resize((max_x - min_x + 3) * (max_y - min_y + 3))

	var best_island := PackedInt32Array()
	var best_size := 0
	var island_count := 0

	var scan_x0 := maxi(0, min_x - 1)
	var scan_y0 := maxi(0, min_y - 1)
	var scan_x1 := mini(grid_size - 1, max_x + 1)
	var scan_y1 := mini(grid_size - 1, max_y + 1)

	for y in range(scan_y0, scan_y1 + 1):
		var r := y * grid_size
		for x in range(scan_x0, scan_x1 + 1):
			var idx := r + x
			if out[idx] < 0 or visited[idx] == 1:
				continue
			island_count += 1
			var head := 0
			var tail := 0
			q[tail] = idx
			tail += 1
			visited[idx] = 1
			while head < tail:
				var cur := q[head]
				head += 1
				var cx := cur % grid_size
				var cy := cur / grid_size
				if cx + 1 < grid_size:
					var n := cur + 1
					if out[n] >= 0 and visited[n] == 0:
						visited[n] = 1
						q[tail] = n
						tail += 1
				if cx > 0:
					var n := cur - 1
					if out[n] >= 0 and visited[n] == 0:
						visited[n] = 1
						q[tail] = n
						tail += 1
				if cy + 1 < grid_size:
					var n := cur + grid_size
					if out[n] >= 0 and visited[n] == 0:
						visited[n] = 1
						q[tail] = n
						tail += 1
				if cy > 0:
					var n := cur - grid_size
					if out[n] >= 0 and visited[n] == 0:
						visited[n] = 1
						q[tail] = n
						tail += 1
			if tail > best_size:
				best_size = tail
				best_island = q.slice(0, tail)

	# Fast path: if only 1 connected island exists, nothing to prune!
	if island_count <= 1:
		return out

	var keep := PackedByteArray()
	keep.resize(total)
	for i in range(best_size):
		keep[best_island[i]] = 1
	for y in range(scan_y0, scan_y1 + 1):
		var r := y * grid_size
		for x in range(scan_x0, scan_x1 + 1):
			var idx := r + x
			if keep[idx] == 0 and out[idx] >= 0:
				out[idx] = -1

	return out


# ============================================================================
# 2. WAVE FUNCTION COLLAPSE (WFC) REGIONAL COLLAPSE FOR MULTI-CHUNK PLATES
# ============================================================================
func _run_wfc_regional_collapse(rng: RandomNumberGenerator) -> void:
	var cids := _get_unique_chunk_ids()
	if cids.size() <= 2:
		for cid in cids:
			var cdata: Dictionary = _chunks[cid]
			cdata["region_id"] = cid
		return

	var adj: Dictionary = {}
	for cid in cids:
		adj[cid] = {}
	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			var a := _chunk_grid[idx]
			if a < 0:
				continue
			var b_r := _chunk_grid[idx + 1]
			if b_r >= 0 and b_r != a:
				(adj[a] as Dictionary)[b_r] = true
				(adj[b_r] as Dictionary)[a] = true
			var b_d := _chunk_grid[idx + _tex_size]
			if b_d >= 0 and b_d != a:
				(adj[a] as Dictionary)[b_d] = true
				(adj[b_d] as Dictionary)[a] = true

	var num_regions := 3 if cids.size() >= 6 else 2
	var domains: Dictionary = {}
	var collapsed: Dictionary = {}
	for cid in cids:
		var dom: Array[int] = []
		for r_id in range(num_regions):
			dom.append(r_id)
		domains[cid] = dom

	var centroids := _compute_all_chunk_centroids_px()
	var fallback_center := Vector2(_tex_size * 0.5, _tex_size * 0.5)
	var seed_chunks: Array[int] = []
	var shuffled := cids.duplicate()
	shuffled.shuffle()
	for r_id in range(num_regions):
		var pick := -1
		if seed_chunks.is_empty():
			pick = shuffled[0]
		else:
			var best_d := -1.0
			for cand in shuffled:
				if collapsed.has(cand):
					continue
				var cpos: Vector2 = centroids.get(cand, fallback_center)
				var min_d := INF
				for sc in seed_chunks:
					min_d = minf(min_d, cpos.distance_squared_to(centroids.get(sc, fallback_center)))
				if min_d > best_d:
					best_d = min_d
					pick = cand
		if pick >= 0:
			seed_chunks.append(pick)
			collapsed[pick] = r_id
			domains[pick] = [r_id]

	while collapsed.size() < cids.size():
		var best_cid := -1
		var best_entropy := 999
		var best_weights: Dictionary = {}

		for cid in cids:
			if collapsed.has(cid):
				continue
			var neighbor_regions: Dictionary = {}
			for nb_var in (adj[cid] as Dictionary).keys():
				var nb: int = nb_var
				if collapsed.has(nb):
					var nr: int = collapsed[nb]
					neighbor_regions[nr] = int(neighbor_regions.get(nr, 0)) + 1

			var entropy := (domains[cid] as Array).size()
			if not neighbor_regions.is_empty():
				entropy = neighbor_regions.size()
			if entropy < best_entropy:
				best_entropy = entropy
				best_cid = cid
				best_weights = neighbor_regions

		if best_cid < 0:
			break

		var chosen_region: int
		if not best_weights.is_empty():
			var total_w := 0
			for w_var in best_weights.values():
				total_w += int(w_var) * 3
			var roll := rng.randi_range(0, maxi(total_w - 1, 0))
			chosen_region = best_weights.keys()[0]
			var acc := 0
			for rk_var in best_weights.keys():
				acc += int(best_weights[rk_var]) * 3
				if roll < acc:
					chosen_region = int(rk_var)
					break
		else:
			chosen_region = rng.randi_range(0, num_regions - 1)

		collapsed[best_cid] = chosen_region
		domains[best_cid] = [chosen_region]

	for cid in cids:
		var cdata: Dictionary = _chunks[cid]
		cdata["region_id"] = int(collapsed.get(cid, 0))


# ============================================================================
# 3. SEAM EXTRACTION (ORDERED PIXELS + PERPENDICULAR CRACK-WALL UV NORMALS)
# ============================================================================
func _make_edge_key(a: int, b: int) -> String:
	return "%d_%d" % [mini(a, b), maxi(a, b)]


func _extract_seams_from_grid(rng: RandomNumberGenerator, prev_edges: Dictionary) -> void:
	_edges.clear()
	var seam_raw: Dictionary = {} # edge_key -> Array[Dictionary(p_lo, p_hi, normal)]

	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			var a: int = _chunk_grid[idx]
			if a < 0:
				continue

			# Right (+X) neighbor
			var b_r: int = _chunk_grid[idx + 1]
			if b_r >= 0 and b_r != a:
				var key := _make_edge_key(a, b_r)
				var arr: Array
				if seam_raw.has(key):
					arr = seam_raw[key]
				else:
					arr = []
					seam_raw[key] = arr
				var a_is_lo := a < b_r
				arr.append({
					"p_lo": Vector2i(x, y) if a_is_lo else Vector2i(x + 1, y),
					"p_hi": Vector2i(x + 1, y) if a_is_lo else Vector2i(x, y),
					"normal": Vector2(1.0, 0.0) if a_is_lo else Vector2(-1.0, 0.0),
				})

			# Down (+Y) neighbor
			var b_d: int = _chunk_grid[idx + _tex_size]
			if b_d >= 0 and b_d != a:
				var key := _make_edge_key(a, b_d)
				var arr: Array
				if seam_raw.has(key):
					arr = seam_raw[key]
				else:
					arr = []
					seam_raw[key] = arr
				var a_is_lo := a < b_d
				arr.append({
					"p_lo": Vector2i(x, y) if a_is_lo else Vector2i(x, y + 1),
					"p_hi": Vector2i(x, y + 1) if a_is_lo else Vector2i(x, y),
					"normal": Vector2(0.0, 1.0) if a_is_lo else Vector2(0.0, -1.0),
				})

	for key_var in seam_raw.keys():
		var key: String = key_var
		var parts := key.split("_")
		var a := int(parts[0])
		var b := int(parts[1])
		var raw_list: Array = seam_raw[key]
		if raw_list.is_empty():
			continue

		var mean := Vector2.ZERO
		for item in raw_list:
			var p_lo: Vector2i = item["p_lo"]
			var p_hi: Vector2i = item["p_hi"]
			mean += Vector2(p_lo + p_hi) * 0.5
		mean /= float(raw_list.size())

		var cov_xx := 0.0
		var cov_xy := 0.0
		var cov_yy := 0.0
		for item in raw_list:
			var p_lo: Vector2i = item["p_lo"]
			var p_hi: Vector2i = item["p_hi"]
			var d := Vector2(p_lo + p_hi) * 0.5 - mean
			cov_xx += d.x * d.x
			cov_xy += d.x * d.y
			cov_yy += d.y * d.y

		var axis := Vector2(1.0, 0.0)
		if absf(cov_xy) > 0.001 or absf(cov_xx - cov_yy) > 0.001:
			var ang := 0.5 * atan2(2.0 * cov_xy, cov_xx - cov_yy)
			axis = Vector2(cos(ang), sin(ang))

		var keyed: Array = []
		for item in raw_list:
			var p_lo: Vector2i = item["p_lo"]
			var p_hi: Vector2i = item["p_hi"]
			var mid := Vector2(p_lo + p_hi) * 0.5
			keyed.append([mid.dot(axis), item])
		keyed.sort_custom(func(u, v): return u[0] < v[0])

		var ordered: Array = []
		for k_entry in keyed:
			ordered.append(k_entry[1])

		var count := ordered.size()
		for i in range(count):
			var acc_n := Vector2.ZERO
			for j in range(maxi(0, i - 2), mini(count, i + 3)):
				acc_n += (ordered[j]["normal"] as Vector2)
			ordered[i]["smooth_n"] = acc_n.normalized() if acc_n.length_squared() > 0.001 else Vector2.RIGHT

		var reg_a: int = (_chunks[a] as Dictionary)["region_id"]
		var reg_b: int = (_chunks[b] as Dictionary)["region_id"]
		var bond := rng.randf_range(0.76, 1.0) if reg_a == reg_b else rng.randf_range(0.18, 0.42)
		var dmg := 0.0
		var sev := false
		var hit_end := 0

		if prev_edges.has(key):
			var old_e: Dictionary = prev_edges[key]
			bond = float(old_e["bond_strength"])
			dmg = float(old_e["damage"])
			sev = bool(old_e["severed"])
			hit_end = int(old_e["hit_end"])

		var end_0 := Vector2((ordered[0]["p_lo"] as Vector2i) + (ordered[0]["p_hi"] as Vector2i)) * 0.5
		var end_1 := Vector2((ordered[count - 1]["p_lo"] as Vector2i) + (ordered[count - 1]["p_hi"] as Vector2i)) * 0.5

		_edges[key] = {
			"a": a,
			"b": b,
			"samples": ordered,
			"mid_px": mean,
			"end_0": end_0,
			"end_1": end_1,
			"bond_strength": bond,
			"damage": dmg,
			"severed": sev,
			"hit_end": hit_end,
		}


# ============================================================================
# 4. BAKED SOFT-POLY NORMAL TEXTURE + PROGRESSIVE UV SPECULAR CRACK MAP
# ============================================================================
func _rebuild_visuals_and_colliders(reuse_shape_bytes: bool = false) -> void:
	var shape_tex: ImageTexture
	if reuse_shape_bytes and _shape_bytes.size() == _tex_size * _tex_size * 4:
		var img := Image.create_from_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, _shape_bytes)
		if _shape_tex != null and _shape_tex.get_width() == _tex_size:
			_shape_tex.update(img)
			shape_tex = _shape_tex
		else:
			_shape_tex = ImageTexture.create_from_image(img)
			shape_tex = _shape_tex
	else:
		shape_tex = _bake_shape_normal_texture()

	var tex_w := float(shape_tex.get_width())
	var tex_h := float(shape_tex.get_height())

	polygon.texture = shape_tex
	polygon.texture_scale = Vector2.ONE
	polygon.texture_offset = Vector2.ZERO
	polygon.texture_rotation = 0.0
	polygon.polygons = []

	polygon.polygon = PackedVector2Array([
		Vector2(-_half_size, -_half_size),
		Vector2(_half_size, -_half_size),
		Vector2(_half_size, _half_size),
		Vector2(-_half_size, _half_size),
	])
	polygon.uv = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(tex_w, 0.0),
		Vector2(tex_w, tex_h),
		Vector2(0.0, tex_h),
	])

	_rebuild_base_crack_bytes()
	_update_crack_texture()
	if is_background_decor:
		return
	_rebuild_compound_colliders()

	var solid_px := 0
	for cid in _chunk_grid:
		if cid >= 0:
			solid_px += 1
	mass = maxf(float(solid_px) * 0.015, 0.8)


# Bakes soft-edged polyhedral chunk normals + rounded silhouette dome into TEXTURE (initial spawn only)
func _bake_shape_normal_texture() -> ImageTexture:
	var total := _tex_size * _tex_size
	var dist := PackedFloat32Array()
	dist.resize(total)

	for i in range(total):
		dist[i] = 999.0 if _chunk_grid[i] >= 0 else 0.0

	# 2-pass Chamfer distance transform from outer silhouette
	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		var pr := r - _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			if _chunk_grid[idx] < 0:
				continue
			var d := dist[idx]
			var v := dist[idx - 1] + 1.0
			if v < d: d = v
			v = dist[pr + x] + 1.0
			if v < d: d = v
			v = dist[pr + x - 1] + 1.4142
			if v < d: d = v
			v = dist[pr + x + 1] + 1.4142
			if v < d: d = v
			dist[idx] = d

	var max_d := 1.0
	for y in range(_tex_size - 2, 0, -1):
		var r := y * _tex_size
		var nr := r + _tex_size
		for x in range(_tex_size - 2, 0, -1):
			var idx := r + x
			if _chunk_grid[idx] < 0:
				continue
			var d := dist[idx]
			var v := dist[idx + 1] + 1.0
			if v < d: d = v
			v = dist[nr + x] + 1.0
			if v < d: d = v
			v = dist[nr + x - 1] + 1.4142
			if v < d: d = v
			v = dist[nr + x + 1] + 1.4142
			if v < d: d = v
			dist[idx] = d
			if d > max_d:
				max_d = d

	# Smooth dome height for curved rim lighting
	var h := PackedFloat32Array()
	h.resize(total)
	var inv_max := 1.0 / max_d
	for i in range(total):
		if _chunk_grid[i] >= 0:
			var t := clampf(dist[i] * inv_max, 0.0, 1.0)
			var omt := 1.0 - t
			h[i] = sqrt(maxf(0.0, 1.0 - omt * omt))
		else:
			h[i] = 0.0

	# Pre-unpack chunk facet normals into flat arrays to avoid Dictionary lookups inside the pixel loop
	var max_cid := 0
	for cid_var in _chunks.keys():
		if int(cid_var) > max_cid:
			max_cid = int(cid_var)
	var fnx := PackedFloat32Array()
	var fny := PackedFloat32Array()
	var fnz := PackedFloat32Array()
	fnx.resize(max_cid + 1)
	fny.resize(max_cid + 1)
	fnz.resize(max_cid + 1)
	for cid_var in _chunks.keys():
		var cid: int = cid_var
		var fn: Vector3 = (_chunks[cid] as Dictionary)["facet_normal"]
		fnx[cid] = fn.x
		fny[cid] = fn.y
		fnz[cid] = fn.z

	# Build per-pixel blended normal using scalar math (avoids 16k+ Vector3 allocations)
	var nx_arr := PackedFloat32Array()
	var ny_arr := PackedFloat32Array()
	nx_arr.resize(total)
	ny_arr.resize(total)
	var slope_scale := maxf(float(_tex_size) * 0.13, 2.0) * 0.5

	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			var cid := _chunk_grid[idx]
			if cid < 0:
				continue
			var gx := (h[idx + 1] - h[idx - 1]) * slope_scale
			var gy := (h[idx + _tex_size] - h[idx - _tex_size]) * slope_scale
			var d_inv := 1.0 / sqrt(gx * gx + gy * gy + 1.0)
			var dnx := -gx * d_inv
			var dny := -gy * d_inv
			var dnz := d_inv

			var rim_w := clampf(1.0 - dist[idx] / 4.5, 0.0, 1.0)
			var w := 0.32 + rim_w * 0.55
			var omw := 1.0 - w
			var bx := fnx[cid] * omw + dnx * w
			var by := fny[cid] * omw + dny * w
			var bz := fnz[cid] * omw + dnz * w
			var b_inv := 1.0 / sqrt(bx * bx + by * by + bz * bz)
			nx_arr[idx] = bx * b_inv
			ny_arr[idx] = by * b_inv

	# 2 targeted smoothing passes soften internal facet seams
	var tmp_x := PackedFloat32Array()
	var tmp_y := PackedFloat32Array()
	tmp_x.resize(total)
	tmp_y.resize(total)
	for _p in range(2):
		for y in range(1, _tex_size - 1):
			var r := y * _tex_size
			for x in range(1, _tex_size - 1):
				var idx := r + x
				if _chunk_grid[idx] < 0:
					continue
				var sx := nx_arr[idx] * 4.0
				var sy := ny_arr[idx] * 4.0
				var sw := 4.0
				var nb := idx - 1
				if _chunk_grid[nb] >= 0:
					sx += nx_arr[nb] * 1.5; sy += ny_arr[nb] * 1.5; sw += 1.5
				nb = idx + 1
				if _chunk_grid[nb] >= 0:
					sx += nx_arr[nb] * 1.5; sy += ny_arr[nb] * 1.5; sw += 1.5
				nb = idx - _tex_size
				if _chunk_grid[nb] >= 0:
					sx += nx_arr[nb] * 1.5; sy += ny_arr[nb] * 1.5; sw += 1.5
				nb = idx + _tex_size
				if _chunk_grid[nb] >= 0:
					sx += nx_arr[nb] * 1.5; sy += ny_arr[nb] * 1.5; sw += 1.5
				var inv_sw := 1.0 / sw
				tmp_x[idx] = sx * inv_sw
				tmp_y[idx] = sy * inv_sw
		var swx := nx_arr; nx_arr = tmp_x; tmp_x = swx
		var swy := ny_arr; ny_arr = tmp_y; tmp_y = swy

	_shape_bytes.resize(total * 4)
	for i in range(total):
		var bo := i * 4
		if _chunk_grid[i] < 0:
			_shape_bytes[bo] = 128
			_shape_bytes[bo + 1] = 128
			_shape_bytes[bo + 2] = 0
			_shape_bytes[bo + 3] = 0
		else:
			_shape_bytes[bo] = clampi(int((nx_arr[i] * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)
			_shape_bytes[bo + 1] = clampi(int((ny_arr[i] * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)
			_shape_bytes[bo + 2] = clampi(int(clampf(h[i], 0.0, 1.0) * 255.0 + 0.5), 0, 255)
			_shape_bytes[bo + 3] = 255

	var img := Image.create_from_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, _shape_bytes)
	_shape_tex = ImageTexture.create_from_image(img)
	return _shape_tex


# Packs progressive crack mask + crack-wall UV normals + per-chunk albedo tint into crack_map:
#   R = crack depth (0.0 = intact, 0.3..0.65 = beveled specular lip, 0.7..1.0 = deep dark fissure)
#   G = crack-wall normal X (0..1 mapped to -1..+1)
#   B = crack-wall normal Y (0..1 mapped to -1..+1)
#   A = persistent per-chunk albedo bias (0.5 = neutral)
func _rebuild_base_crack_bytes() -> void:
	var total := _tex_size * _tex_size
	_base_crack_tex_size = _tex_size
	_base_crack_bytes.resize(total * 4)

	# Pre-pack chunk albedo biases into a small int array for O(1) lookup
	var max_cid := 0
	for cid_var in _chunks.keys():
		if int(cid_var) > max_cid:
			max_cid = int(cid_var)
	var bias_lut := PackedByteArray()
	bias_lut.resize(max_cid + 1)
	bias_lut.fill(128)
	for cid_var in _chunks.keys():
		var cid: int = cid_var
		var bias := float((_chunks[cid] as Dictionary)["albedo_bias"])
		bias_lut[cid] = clampi(int((bias + 0.5) * 255.0 + 0.5), 0, 255)

	for i in range(total):
		var bo := i * 4
		var cid := _chunk_grid[i]
		_base_crack_bytes[bo] = 0
		_base_crack_bytes[bo + 1] = 128
		_base_crack_bytes[bo + 2] = 128
		_base_crack_bytes[bo + 3] = bias_lut[cid] if (cid >= 0 and cid <= max_cid) else 128


func _mark_crack_dirty() -> void:
	if not _crack_dirty:
		_crack_dirty = true
		call_deferred("_flush_crack_texture")


func _flush_crack_texture() -> void:
	if not _crack_dirty or is_destroying:
		return
	_crack_dirty = false
	_update_crack_texture()


func _update_crack_texture() -> void:
	if _base_crack_tex_size != _tex_size or _base_crack_bytes.size() != _tex_size * _tex_size * 4:
		_rebuild_base_crack_bytes()
	var bytes := _base_crack_bytes.duplicate()

	# Paint ONLY damaged edges, growing pixel-by-pixel according to each edge's damage (0..1)
	for key_var in _edges.keys():
		var e: Dictionary = _edges[key_var]
		var dmg: float = e["damage"]
		if dmg <= 0.02:
			continue

		var samples: Array = e["samples"]
		var n := samples.size()
		if n == 0:
			continue
		var active_len := clampi(int(ceil(float(n) * clampf(dmg, 0.0, 1.0))), 1, n)
		var from_end: int = e["hit_end"]

		for step_i in range(active_len):
			var idx := step_i if from_end == 0 else (n - 1 - step_i)
			var sample: Dictionary = samples[idx]
			var p_lo: Vector2i = sample["p_lo"]
			var p_hi: Vector2i = sample["p_hi"]
			var wn: Vector2 = sample["smooth_n"]

			var tip_t := clampf(float(active_len - step_i) / 3.0, 0.35, 1.0)
			var fissure_strength := clampf((0.55 + 0.45 * dmg) * tip_t, 0.25, 1.0)

			_write_crack_px(bytes, p_lo, fissure_strength, -wn)
			_write_crack_px(bytes, p_hi, fissure_strength * 0.85, wn)

			var off_lo := Vector2i(roundi(-wn.x), roundi(-wn.y))
			var off_hi := Vector2i(roundi(wn.x), roundi(wn.y))
			var lip_strength := clampf(0.42 * tip_t, 0.20, 0.55)
			_write_crack_px(bytes, p_lo + off_lo, lip_strength, wn)
			_write_crack_px(bytes, p_hi + off_hi, lip_strength, -wn)

	if _crack_img == null or _crack_img.get_width() != _tex_size:
		_crack_img = Image.create_from_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, bytes)
	else:
		_crack_img.set_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, bytes)

	if _crack_tex == null or _crack_tex.get_width() != _tex_size:
		_crack_tex = ImageTexture.create_from_image(_crack_img)
	else:
		_crack_tex.update(_crack_img)

	if _mat != null:
		_mat.set_shader_parameter(&"crack_map", _crack_tex)
		_mat.set_shader_parameter(&"has_crack_map", true)


func _write_crack_px(bytes: PackedByteArray, pos: Vector2i, strength: float, wall_n: Vector2) -> void:
	if pos.x < 0 or pos.x >= _tex_size or pos.y < 0 or pos.y >= _tex_size:
		return
	var idx := pos.y * _tex_size + pos.x
	if _chunk_grid[idx] < 0:
		return
	var bo := idx * 4
	var new_r := clampi(int(strength * 255.0 + 0.5), 0, 255)
	if new_r > bytes[bo]:
		bytes[bo] = new_r
		bytes[bo + 1] = clampi(int((wall_n.x * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)
		bytes[bo + 2] = clampi(int((wall_n.y * 0.5 + 0.5) * 255.0 + 0.5), 0, 255)


# Builds compound per-chunk convex colliders; caches hulls so splits never re-scan the grid or re-run convex_hull()
func _rebuild_compound_colliders() -> void:
	for col in _extra_colliders:
		if is_instance_valid(col):
			col.queue_free()
	_extra_colliders.clear()

	# Only scan the pixel grid if any active chunk is missing a cached hull
	var missing_hull := false
	for cid_var in _chunks.keys():
		if not _chunk_hulls.has(int(cid_var)):
			missing_hull = true
			break

	if missing_hull:
		var chunk_pts: Dictionary = {}
		var half_tex := float(_tex_size) * 0.5
		var px_world := float(art_pixel_size)
		for y in range(_tex_size):
			var r := y * _tex_size
			for x in range(_tex_size):
				var cid := _chunk_grid[r + x]
				if cid < 0 or _chunk_hulls.has(cid):
					continue
				var is_border := (
					x == 0 or y == 0 or x == _tex_size - 1 or y == _tex_size - 1
					or _chunk_grid[r + x - 1] != cid or _chunk_grid[r + x + 1] != cid
					or _chunk_grid[r + x - _tex_size] != cid or _chunk_grid[r + x + _tex_size] != cid
				)
				if is_border:
					var arr: Array
					if chunk_pts.has(cid):
						arr = chunk_pts[cid]
					else:
						arr = []
						chunk_pts[cid] = arr
					arr.append(Vector2(
						(float(x) + 0.5 - half_tex) * px_world,
						(float(y) + 0.5 - half_tex) * px_world
					))

		for cid_var in chunk_pts.keys():
			var pts := PackedVector2Array(chunk_pts[cid_var] as Array)
			if pts.size() < 3:
				continue
			var hull := Geometry2D.convex_hull(pts)
			if hull.size() >= 3:
				_chunk_hulls[int(cid_var)] = hull

	var first := true
	for cid_var in _chunks.keys():
		var cid: int = cid_var
		if not _chunk_hulls.has(cid):
			continue
		var hull: PackedVector2Array = _chunk_hulls[cid]
		if hull.size() < 3:
			continue
		var shape := ConvexPolygonShape2D.new()
		shape.points = hull
		if first:
			base_collision_shape.set_deferred("disabled", _turret_protected)
			base_collision_shape.set_deferred("shape", shape)
			first = false
		else:
			var extra := CollisionShape2D.new()
			extra.shape = shape
			extra.disabled = _turret_protected
			call_deferred("add_child", extra)
			_extra_colliders.append(extra)


# ============================================================================
# 5. PROGRESSIVE FAULT-LINE PATHFINDING & REGIONAL BREAKING
# ============================================================================
func update_star_light(star_pos: Vector2) -> void:
	star_world_pos = star_pos
	if _mat == null or polygon == null:
		return
	var to_star := star_world_pos - polygon.global_position
	var angle := to_star.angle() if to_star.length_squared() > 0.001 else -PI * 0.25
	_mat.set_shader_parameter(&"light_angle", angle)


func take_damage(amount: float, hit_global_pos: Vector2 = Vector2.ZERO) -> void:
	if is_destroying or is_background_decor or _turret_protected:
		return
	
	health -= amount

	# Single-chunk asteroid has no internal seams: shatter cleanly into resources when depleted
	if _edges.is_empty():
		if health <= 0.0:
			is_destroying = true
			call_deferred("destroy_asteroid")
		return

	# Convert impact point into art-pixel coordinates
	var hit_local := to_local(hit_global_pos) if hit_global_pos != Vector2.ZERO else Vector2.ZERO
	var hit_px := Vector2(
		hit_local.x / float(art_pixel_size) + float(_tex_size) * 0.5,
		hit_local.y / float(art_pixel_size) + float(_tex_size) * 0.5
	)

	# Propagate fracture stress progressively along the lowest-resistance fault path from the hit
	var fault_path := _find_fault_path_from_hit(hit_px)
	var base_seam_hp := maxf(_max_health / float(maxi(_edges.size(), 2)), 7.5)
	var remaining_stress := amount / base_seam_hp
	var severed_any := false

	for ek in fault_path:
		if remaining_stress <= 0.001:
			break
		var e: Dictionary = _edges[ek]
		if bool(e["severed"]):
			continue

		if float(e["damage"]) <= 0.01:
			var d0 := hit_px.distance_squared_to(e["end_0"] as Vector2)
			var d1 := hit_px.distance_squared_to(e["end_1"] as Vector2)
			e["hit_end"] = 0 if d0 <= d1 else 1

		var res := maxf(float(e["bond_strength"]), 0.15)
		var eff_dmg := remaining_stress / (0.45 + res * 1.15)
		var needed := 1.0 - float(e["damage"])

		if eff_dmg >= needed:
			e["damage"] = 1.0
			e["severed"] = true
			severed_any = true
			remaining_stress -= needed * (0.45 + res * 1.15)
			hit_px = (e["end_1"] as Vector2) if int(e["hit_end"]) == 0 else (e["end_0"] as Vector2)
		else:
			e["damage"] = float(e["damage"]) + eff_dmg
			remaining_stress = 0.0

	# Only run connected-component BFS if at least one seam was actually severed!
	var split_happened := false
	if severed_any:
		split_happened = _check_and_detach_disconnected_regions()

	if health <= 0.0:
		if not split_happened and _chunks.size() > 1:
			_force_sever_weakest_cut()
			_check_and_detach_disconnected_regions()
		if _chunks.size() <= 1 or health <= -_max_health * 0.25:
			is_destroying = true
			call_deferred("destroy_asteroid")
			return
		health = maxf(_max_health * 0.35, 8.0)

	# Coalesce crack-map GPU uploads to at most once per frame (outside _physics_process)
	_mark_crack_dirty()


# Dijkstra over the seam-junction graph: finds the lowest-resistance geological fault chain from hit_px
func _find_fault_path_from_hit(hit_px: Vector2) -> Array[String]:
	var active_keys: Array[String] = []
	for k_var in _edges.keys():
		var k: String = k_var
		if not bool((_edges[k] as Dictionary)["severed"]):
			active_keys.append(k)
	if active_keys.is_empty():
		return []

	var start_key := active_keys[0]
	var best_score := INF
	for k in active_keys:
		var e: Dictionary = _edges[k]
		var dist := hit_px.distance_to(e["mid_px"] as Vector2)
		var score := dist * (0.72 + float(e["bond_strength"]) * 0.55) - float(e["damage"]) * 8.0
		if score < best_score:
			best_score = score
			start_key = k

	var seam_adj: Dictionary = {}
	for k in active_keys:
		seam_adj[k] = []
	var junction_thresh_sq := 18.0
	for i in range(active_keys.size()):
		var ka := active_keys[i]
		var ea: Dictionary = _edges[ka]
		var ea0: Vector2 = ea["end_0"]
		var ea1: Vector2 = ea["end_1"]
		for j in range(i + 1, active_keys.size()):
			var kb := active_keys[j]
			var eb: Dictionary = _edges[kb]
			var eb0: Vector2 = eb["end_0"]
			var eb1: Vector2 = eb["end_1"]
			if (
				ea0.distance_squared_to(eb0) <= junction_thresh_sq
				or ea0.distance_squared_to(eb1) <= junction_thresh_sq
				or ea1.distance_squared_to(eb0) <= junction_thresh_sq
				or ea1.distance_squared_to(eb1) <= junction_thresh_sq
			):
				(seam_adj[ka] as Array).append(kb)
				(seam_adj[kb] as Array).append(ka)

	var dist_map: Dictionary = {start_key: 0.0}
	var prev_map: Dictionary = {}
	var visited: Dictionary = {}
	var best_end := start_key
	var best_end_depth := 0
	var depth_map: Dictionary = {start_key: 0}

	while visited.size() < active_keys.size():
		var cur := ""
		var cur_d := INF
		for k_var in dist_map.keys():
			var k: String = k_var
			if not visited.has(k) and float(dist_map[k]) < cur_d:
				cur_d = float(dist_map[k])
				cur = k
		if cur == "":
			break
		visited[cur] = true
		var cur_depth: int = int(depth_map[cur])

		if cur_depth > best_end_depth and cur_depth <= 4:
			best_end_depth = cur_depth
			best_end = cur

		for nb_var in (seam_adj[cur] as Array):
			var nb: String = nb_var
			if visited.has(nb):
				continue
			var en: Dictionary = _edges[nb]
			var step_cost := (0.25 + float(en["bond_strength"])) * (1.0 - float(en["damage"]) * 0.7)
			var alt := cur_d + step_cost
			if alt < float(dist_map.get(nb, INF)):
				dist_map[nb] = alt
				prev_map[nb] = cur
				depth_map[nb] = cur_depth + 1

	var path: Array[String] = []
	var node := best_end
	while node != "":
		path.push_front(node)
		node = str(prev_map.get(node, ""))
	return path


func _force_sever_weakest_cut() -> void:
	var best_k := ""
	var best_cost := INF
	for k_var in _edges.keys():
		var k: String = k_var
		var e: Dictionary = _edges[k]
		if bool(e["severed"]):
			continue
		var c := float(e["bond_strength"]) * (1.0 - float(e["damage"]) * 0.6)
		if c < best_cost:
			best_cost = c
			best_k = k
	if best_k != "":
		var e: Dictionary = _edges[best_k]
		e["damage"] = 1.0
		e["severed"] = true


# Connected-component BFS over intact edges: splits off 1 chunk OR multi-chunk regional plates!
func _check_and_detach_disconnected_regions() -> bool:
	var cids := _get_unique_chunk_ids()
	if cids.size() <= 1:
		return false

	var intact_adj: Dictionary = {}
	for cid in cids:
		intact_adj[cid] = []
	for k_var in _edges.keys():
		var e: Dictionary = _edges[k_var]
		if not bool(e["severed"]):
			var a: int = e["a"]
			var b: int = e["b"]
			if intact_adj.has(a) and intact_adj.has(b):
				(intact_adj[a] as Array).append(b)
				(intact_adj[b] as Array).append(a)

	var visited: Dictionary = {}
	var components: Array[Array] = []
	for cid in cids:
		if visited.has(cid):
			continue
		var comp: Array[int] = []
		var q: Array[int] = [cid]
		visited[cid] = true
		var head := 0
		while head < q.size():
			var cur := q[head]
			head += 1
			comp.append(cur)
			for nb_var in (intact_adj[cur] as Array):
				var nb: int = nb_var
				if not visited.has(nb):
					visited[nb] = true
					q.append(nb)
		components.append(comp)

	if components.size() <= 1:
		return false

	# Single-pass area + bounding box calculation across all chunks at once
	var chunk_areas: Dictionary = {}
	var chunk_min_x: Dictionary = {}
	var chunk_min_y: Dictionary = {}
	var chunk_max_x: Dictionary = {}
	var chunk_max_y: Dictionary = {}
	for y in range(_tex_size):
		var r := y * _tex_size
		for x in range(_tex_size):
			var cid := _chunk_grid[r + x]
			if cid < 0:
				continue
			if chunk_areas.has(cid):
				chunk_areas[cid] = int(chunk_areas[cid]) + 1
				if x < int(chunk_min_x[cid]): chunk_min_x[cid] = x
				if y < int(chunk_min_y[cid]): chunk_min_y[cid] = y
				if x > int(chunk_max_x[cid]): chunk_max_x[cid] = x
				if y > int(chunk_max_y[cid]): chunk_max_y[cid] = y
			else:
				chunk_areas[cid] = 1
				chunk_min_x[cid] = x
				chunk_min_y[cid] = y
				chunk_max_x[cid] = x
				chunk_max_y[cid] = y

	# Keep the largest component (by pixel count) on this RigidBody2D; detach all other islands
	var keep_idx := 0
	var max_area := -1
	for i in range(components.size()):
		var area := 0
		for cid_var in components[i]:
			area += int(chunk_areas.get(int(cid_var), 0))
		if area > max_area:
			max_area = area
			keep_idx = i

	var keep_set: Dictionary = {}
	var p_min_x := _tex_size
	var p_min_y := _tex_size
	var p_max_x := -1
	var p_max_y := -1
	for cid_var in components[keep_idx]:
		var cid: int = cid_var
		keep_set[cid] = true
		if chunk_min_x.has(cid):
			p_min_x = mini(p_min_x, int(chunk_min_x[cid]))
			p_min_y = mini(p_min_y, int(chunk_min_y[cid]))
			p_max_x = maxi(p_max_x, int(chunk_max_x[cid]))
			p_max_y = maxi(p_max_y, int(chunk_max_y[cid]))

	# Detach every smaller regional island with sliced shape bytes, shifted seams & cached hulls
	for i in range(components.size()):
		if i == keep_idx:
			continue
		var isl_min_x := _tex_size
		var isl_min_y := _tex_size
		var isl_max_x := -1
		var isl_max_y := -1
		for cid_var in components[i]:
			var cid: int = cid_var
			if chunk_min_x.has(cid):
				isl_min_x = mini(isl_min_x, int(chunk_min_x[cid]))
				isl_min_y = mini(isl_min_y, int(chunk_min_y[cid]))
				isl_max_x = maxi(isl_max_x, int(chunk_max_x[cid]))
				isl_max_y = maxi(isl_max_y, int(chunk_max_y[cid]))
		if isl_max_x >= isl_min_x:
			_detach_chunk_island(components[i], isl_min_x, isl_min_y, isl_max_x, isl_max_y)

	# Clear detached pixels from parent grid without shifting remaining pixels
	for idx in range(_chunk_grid.size()):
		var cid := _chunk_grid[idx]
		if cid >= 0 and not keep_set.has(cid):
			_chunk_grid[idx] = -1

	# Round sharp fracture corners & prune stray pixels within parent's active bounds (1 pass)
	if p_max_x >= p_min_x:
		_chunk_grid = _round_and_clean_broken_grid(_chunk_grid, _tex_size, 1, p_min_x, p_min_y, p_max_x, p_max_y)

	# Update parent's baked normal/shape texture IN PLACE (skips all 7 passes of _bake_shape_normal_texture!)
	if _shape_bytes.size() == _tex_size * _tex_size * 4:
		for idx in range(_chunk_grid.size()):
			if _chunk_grid[idx] < 0:
				var bo := idx * 4
				if _shape_bytes[bo + 3] != 0:
					_shape_bytes[bo] = 128
					_shape_bytes[bo + 1] = 128
					_shape_bytes[bo + 2] = 0
					_shape_bytes[bo + 3] = 0

	for cid_var in _chunks.keys().duplicate():
		if not keep_set.has(int(cid_var)):
			_chunks.erase(cid_var)
			_chunk_hulls.erase(int(cid_var))

	# Preserve surviving seams directly (pruning any shaved border samples; skips full-grid seam extraction + PCA!)
	var surviving_edges: Dictionary = {}
	for k_var in _edges.keys():
		var e: Dictionary = _edges[k_var]
		if keep_set.has(int(e["a"])) and keep_set.has(int(e["b"])):
			var pruned := _prune_edge_samples(e, _chunk_grid, _tex_size)
			if not pruned.is_empty():
				surviving_edges[k_var] = pruned
	_edges = surviving_edges

	_rebuild_visuals_and_colliders(true)
	return true


func _prune_edge_samples(edge: Dictionary, grid: PackedInt32Array, grid_size: int) -> Dictionary:
	var samples: Array = edge.get("samples", [])
	if samples.is_empty():
		return {}
	var kept: Array = []
	for s in samples:
		var p_lo: Vector2i = s["p_lo"]
		var p_hi: Vector2i = s["p_hi"]
		if (
			p_lo.x >= 0 and p_lo.x < grid_size and p_lo.y >= 0 and p_lo.y < grid_size
			and p_hi.x >= 0 and p_hi.x < grid_size and p_hi.y >= 0 and p_hi.y < grid_size
			and grid[p_lo.y * grid_size + p_lo.x] >= 0
			and grid[p_hi.y * grid_size + p_hi.x] >= 0
		):
			kept.append(s)
	if kept.is_empty():
		return {}
	edge["samples"] = kept
	var last := kept.size() - 1
	edge["end_0"] = Vector2((kept[0]["p_lo"] as Vector2i) + (kept[0]["p_hi"] as Vector2i)) * 0.5
	edge["end_1"] = Vector2((kept[last]["p_lo"] as Vector2i) + (kept[last]["p_hi"] as Vector2i)) * 0.5
	return edge


func _detach_chunk_island(chunk_ids: Array, min_x: int, min_y: int, max_x: int, max_y: int) -> void:
	var id_set: Dictionary = {}
	for c_var in chunk_ids:
		id_set[int(c_var)] = true

	var bw := max_x - min_x + 1
	var bh := max_y - min_y + 1
	var max_span := maxi(bw, bh) + 4 # 2px margin each side

	# Choose smallest fixed render tier (64 / 128 / 256) that fits without ANY scaling!
	var new_tier: SizeTier
	if max_span <= int(64.0 / float(art_pixel_size)):
		new_tier = SizeTier.SMALL
	elif max_span <= int(128.0 / float(art_pixel_size)):
		new_tier = SizeTier.MEDIUM
	else:
		new_tier = SizeTier.LARGE

	var new_tex_size := maxi(8, int(round(float(new_tier) / float(art_pixel_size))))
	var shift_x := min_x - int((new_tex_size - bw) / 2.0)
	var shift_y := min_y - int((new_tex_size - bh) / 2.0)

	var new_total := new_tex_size * new_tex_size
	var new_grid := PackedInt32Array()
	new_grid.resize(new_total)
	new_grid.fill(-1)

	# Slice already-baked normal/shape RGBA8 bytes directly from parent (skips 7-pass bake on child!)
	var has_parent_shape := _shape_bytes.size() == _tex_size * _tex_size * 4
	var child_shape_bytes := PackedByteArray()
	if has_parent_shape:
		child_shape_bytes.resize(new_total * 4)
		for i in range(new_total):
			var bo := i * 4
			child_shape_bytes[bo] = 128
			child_shape_bytes[bo + 1] = 128
			child_shape_bytes[bo + 2] = 0
			child_shape_bytes[bo + 3] = 0

	var dst_min_x := new_tex_size
	var dst_min_y := new_tex_size
	var dst_max_x := -1
	var dst_max_y := -1

	for y in range(min_y, max_y + 1):
		var src_r := y * _tex_size
		var dst_y := y - shift_y
		if dst_y < 0 or dst_y >= new_tex_size:
			continue
		var dst_r := dst_y * new_tex_size
		for x in range(min_x, max_x + 1):
			var src_idx := src_r + x
			var cid := _chunk_grid[src_idx]
			if id_set.has(cid):
				var dst_x := x - shift_x
				if dst_x >= 0 and dst_x < new_tex_size:
					var dst_idx := dst_r + dst_x
					new_grid[dst_idx] = cid
					if dst_x < dst_min_x: dst_min_x = dst_x
					if dst_y < dst_min_y: dst_min_y = dst_y
					if dst_x > dst_max_x: dst_max_x = dst_x
					if dst_y > dst_max_y: dst_max_y = dst_y
					if has_parent_shape:
						var sbo := src_idx * 4
						var dbo := dst_idx * 4
						child_shape_bytes[dbo] = _shape_bytes[sbo]
						child_shape_bytes[dbo + 1] = _shape_bytes[sbo + 1]
						child_shape_bytes[dbo + 2] = _shape_bytes[sbo + 2]
						child_shape_bytes[dbo + 3] = _shape_bytes[sbo + 3]

	# Round sharp fracture corners & strip stray artifacts within child's active bounds (1 pass)
	if dst_max_x >= dst_min_x:
		new_grid = _round_and_clean_broken_grid(new_grid, new_tex_size, 1, dst_min_x, dst_min_y, dst_max_x, dst_max_y)
		if has_parent_shape:
			for y in range(maxi(0, dst_min_y - 1), mini(new_tex_size, dst_max_y + 2)):
				var dr := y * new_tex_size
				for x in range(maxi(0, dst_min_x - 1), mini(new_tex_size, dst_max_x + 2)):
					var di := dr + x
					if new_grid[di] < 0:
						var dbo := di * 4
						if child_shape_bytes[dbo + 3] != 0:
							child_shape_bytes[dbo] = 128
							child_shape_bytes[dbo + 1] = 128
							child_shape_bytes[dbo + 2] = 0
							child_shape_bytes[dbo + 3] = 0

	# Exact origin shift in parent-local space so pixels, craters & dither align 100% on break!
	var origin_delta_local := Vector2(
		float(shift_x) + float(new_tex_size - _tex_size) * 0.5,
		float(shift_y) + float(new_tex_size - _tex_size) * 0.5
	) * float(art_pixel_size)

	var child_chunks: Dictionary = {}
	var child_hulls: Dictionary = {}
	for cid_var in id_set.keys():
		var cid: int = cid_var
		if _chunks.has(cid):
			child_chunks[cid] = (_chunks[cid] as Dictionary).duplicate(true)
		# Shift cached convex hull into child's local space (skips grid scan + convex_hull on child!)
		if _chunk_hulls.has(cid):
			var parent_hull: PackedVector2Array = _chunk_hulls[cid]
			var shifted_hull := PackedVector2Array()
			shifted_hull.resize(parent_hull.size())
			for hi in range(parent_hull.size()):
				shifted_hull[hi] = parent_hull[hi] - origin_delta_local
			child_hulls[cid] = shifted_hull

	# Shift surviving seam samples directly into child's grid space (skips seam extraction + PCA on child!)
	var shift_vec_i := Vector2i(shift_x, shift_y)
	var shift_vec_f := Vector2(float(shift_x), float(shift_y))
	var child_edges: Dictionary = {}
	for k_var in _edges.keys():
		var e: Dictionary = _edges[k_var]
		if id_set.has(int(e["a"])) and id_set.has(int(e["b"])):
			var parent_samples: Array = e.get("samples", [])
			var shifted_samples: Array = []
			for s in parent_samples:
				var np_lo: Vector2i = (s["p_lo"] as Vector2i) - shift_vec_i
				var np_hi: Vector2i = (s["p_hi"] as Vector2i) - shift_vec_i
				if (
					np_lo.x >= 0 and np_lo.x < new_tex_size and np_lo.y >= 0 and np_lo.y < new_tex_size
					and np_hi.x >= 0 and np_hi.x < new_tex_size and np_hi.y >= 0 and np_hi.y < new_tex_size
					and new_grid[np_lo.y * new_tex_size + np_lo.x] >= 0
					and new_grid[np_hi.y * new_tex_size + np_hi.x] >= 0
				):
					shifted_samples.append({
						"p_lo": np_lo,
						"p_hi": np_hi,
						"normal": s["normal"],
						"smooth_n": s["smooth_n"],
					})
			if not shifted_samples.is_empty():
				var last_i := shifted_samples.size() - 1
				child_edges[k_var] = {
					"a": e["a"],
					"b": e["b"],
					"samples": shifted_samples,
					"mid_px": (e["mid_px"] as Vector2) - shift_vec_f,
					"end_0": Vector2((shifted_samples[0]["p_lo"] as Vector2i) + (shifted_samples[0]["p_hi"] as Vector2i)) * 0.5,
					"end_1": Vector2((shifted_samples[last_i]["p_lo"] as Vector2i) + (shifted_samples[last_i]["p_hi"] as Vector2i)) * 0.5,
					"bond_strength": e["bond_strength"],
					"damage": e["damage"],
					"severed": e["severed"],
					"hit_end": e["hit_end"],
				}

	var spawn_world := to_global(origin_delta_local)
	var outward := (spawn_world - global_position).normalized()
	if outward.length_squared() < 0.01:
		outward = Vector2.RIGHT.rotated(randf_range(0.0, TAU))

	# Trigger 1-3 px shader debris puff along the fracture seam
	var break_dir_local := origin_delta_local.normalized() if origin_delta_local.length_squared() > 0.01 else Vector2.RIGHT
	_trigger_debris_burst(origin_delta_local * 0.55, break_dir_local)

	var transferring_turrets: Array[Dictionary] = []
	for ti in range(_mounted_turrets.size() - 1, -1, -1):
		var entry: Dictionary = _mounted_turrets[ti]
		var raw_t: Variant = entry.get("node")
		if not is_instance_valid(raw_t):
			_mounted_turrets.remove_at(ti)
			continue
		var t_node := raw_t as Node2D
		var t_cid: int = int(entry.get("chunk_id", -1))
		if id_set.has(t_cid):
			_mounted_turrets.remove_at(ti)
			if new_tier == SizeTier.SMALL:
				if t_node.has_method(&"destroy_turret"):
					t_node.call(&"destroy_turret", true)
				else:
					t_node.queue_free()
			else:
				transferring_turrets.append({
					"node": t_node,
					"chunk_id": t_cid,
					"child_local_pos": t_node.position - origin_delta_local,
				})

	call_deferred(
		"_spawn_detached_region",
		new_tier,
		new_tex_size,
		new_grid,
		child_chunks,
		child_edges,
		child_shape_bytes,
		child_hulls,
		pattern_origin_offset + origin_delta_local,
		spawn_world,
		global_rotation,
		outward,
		transferring_turrets
	)

	if drops_on_chunk_break > 0:
		call_deferred("_spawn_resource_drops", drops_on_chunk_break, spawn_world)


func _spawn_detached_region(
	tier: SizeTier,
	grid_size: int,
	chunk_grid: PackedInt32Array,
	chunks_dict: Dictionary,
	edges_dict: Dictionary,
	shape_bytes: PackedByteArray,
	chunk_hulls: Dictionary,
	new_origin_offset: Vector2,
	spawn_pos: Vector2,
	spawn_rot: float,
	outward_dir: Vector2,
	transferring_turrets: Array[Dictionary] = []
) -> void:
	if _cached_asteroid_scene == null:
		_cached_asteroid_scene = load(scene_file_path) as PackedScene
	if _cached_asteroid_scene == null:
		push_error("Could not load asteroid scene!")
		return

	var piece := _cached_asteroid_scene.instantiate() as Asteroid
	if piece == null:
		return

	piece.size_tier = tier
	piece.art_pixel_size = art_pixel_size
	piece.asteroid_seed = asteroid_seed # Exact same seed -> craters & hills stay identical!
	piece.star_world_pos = star_world_pos
	piece.custom_color_ramp = custom_color_ramp
	piece.health = maxf(float(chunks_dict.size()) * 7.5, 9.0)

	if "asteroid_variant" in self:
		piece.set(&"asteroid_variant", get(&"asteroid_variant"))
	piece.system_star_type = system_star_type

	if _mat != null:
		var piece_poly := piece.get_node_or_null("Polygon2D") as Polygon2D
		if piece_poly != null:
			var inherited_mat := _mat.duplicate() as ShaderMaterial
			inherited_mat.set_shader_parameter(&"has_crack_map", false)
			inherited_mat.set_shader_parameter(&"crack_map", null)
			inherited_mat.set_shader_parameter(&"debris_age", -1.0)
			inherited_mat.set_shader_parameter(&"smoke_age", -1.0)
			inherited_mat.set_shader_parameter(&"debris_layer_filter", 0)
			inherited_mat.set_shader_parameter(&"hide_rock", false)
			piece_poly.material = inherited_mat

	piece.inherited_from_parent = true
	piece.pattern_origin_offset = new_origin_offset
	piece._inherited_grid_size = grid_size
	piece._inherited_chunk_grid = chunk_grid
	piece._inherited_chunks = chunks_dict
	piece._inherited_edges = edges_dict
	piece._inherited_shape_bytes = shape_bytes
	piece._inherited_chunk_hulls = chunk_hulls

	var container := get_parent() if get_parent() != null else get_tree().current_scene
	piece.position = container.to_local(spawn_pos)
	piece.rotation = spawn_rot
	container.add_child(piece)

	piece.global_position = spawn_pos
	piece.global_rotation = spawn_rot
	if piece.has_method(&"reset_physics_interpolation"):
		piece.reset_physics_interpolation()

	# Ignore parent-child overlap for 0.3s while the detached chunk clears the fracture seam
	add_collision_exception_with(piece)
	piece.add_collision_exception_with(self)
	var piece_ref: WeakRef = weakref(piece)
	var ex_tw := create_tween()
	ex_tw.tween_interval(0.3)
	ex_tw.tween_callback(_clear_split_collision_exception.bind(piece_ref))

	piece.linear_velocity = linear_velocity
	piece.update_star_light(star_world_pos)

	var launch_dir := outward_dir.rotated(randf_range(-0.22, 0.22))
	piece.apply_central_impulse(launch_dir * randf_range(split_impulse_min, split_impulse_max))
	var spin_dir := -1.0 if randf() < 0.5 else 1.0
	piece.angular_velocity = angular_velocity + spin_dir * randf_range(min_spin_speed * 1.1, max_spin_speed * 1.5)

	for t_entry in transferring_turrets:
		var raw_t: Variant = t_entry.get("node")
		if not is_instance_valid(raw_t):
			continue
		var t_node := raw_t as Node2D
		var t_cid: int = int(t_entry.get("chunk_id", -1))
		var keep_rot: float = t_node.rotation
		if t_node.get_parent() != null:
			t_node.get_parent().remove_child(t_node)
		piece.add_child(t_node)
		t_node.position = t_entry["child_local_pos"] as Vector2
		t_node.rotation = keep_rot
		if t_node.has_method(&"bind_to_asteroid"):
			t_node.call(&"bind_to_asteroid", piece, t_cid)
		piece.register_mounted_turret(t_node, t_cid)

func destroy_asteroid() -> void:
	for entry in _mounted_turrets:
		var raw_t: Variant = entry.get("node")
		if is_instance_valid(raw_t):
			var t_node := raw_t as Node2D
			if t_node.has_method(&"destroy_turret"):
				t_node.call(&"destroy_turret", true)
			else:
				t_node.queue_free()
	_mounted_turrets.clear()
	_spawn_fx_overlay(Vector2.ZERO, Vector2.RIGHT, randf_range(1.0, 999.0), true, true)

	var drops_to_spawn: Array[StringName] = []
	for cid_var in _chunks.keys():
		var chunk_data: Dictionary = _chunks[cid_var]
		var chunk_loot: Array = chunk_data.get("loot", [])
		for res_var in chunk_loot:
			drops_to_spawn.append(res_var as StringName)

	if not drops_to_spawn.is_empty():
		_spawn_specific_resource_drops(drops_to_spawn, global_position)
	queue_free()

func _spawn_fx_overlay(
	origin_local: Vector2,
	dir_local: Vector2,
	fx_seed: float,
	play_debris: bool,
	play_smoke: bool
) -> void:
	if _mat == null or polygon == null:
		return
	var container := get_parent() if get_parent() != null else get_tree().current_scene
	if container == null:
		return

	var fx_poly := Polygon2D.new()
	fx_poly.texture = polygon.texture
	fx_poly.polygon = polygon.polygon
	fx_poly.uv = polygon.uv
	fx_poly.antialiased = false
	fx_poly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fx_poly.z_index = 10 # Draws cleanly OVER all asteroid chunks

	var fx_mat := _mat.duplicate() as ShaderMaterial
	fx_mat.set_shader_parameter(&"hide_rock", true)
	fx_mat.set_shader_parameter(&"debris_age", -1.0)
	fx_mat.set_shader_parameter(&"smoke_age", -1.0)
	fx_poly.material = fx_mat

	fx_poly.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fx_poly.position = position
	fx_poly.rotation = rotation
	container.add_child(fx_poly)
	fx_poly.global_position = global_position
	fx_poly.global_rotation = global_rotation
	if fx_poly.has_method(&"reset_physics_interpolation"):
		fx_poly.reset_physics_interpolation()

	var tw := fx_poly.create_tween()
	tw.set_parallel(true)

	if play_debris:
		var d_life: float = _get_shader_float(fx_mat, &"debris_lifetime", 1.55)

		fx_mat.set_shader_parameter(&"debris_layer_filter", 0 if play_smoke else 2)
		fx_mat.set_shader_parameter(&"debris_origin_local", origin_local)
		fx_mat.set_shader_parameter(&"debris_dir_local", dir_local)
		fx_mat.set_shader_parameter(&"debris_seed", fx_seed)
		fx_mat.set_shader_parameter(&"debris_age", 0.0)
		if play_smoke:
			fx_mat.set_shader_parameter(&"debris_spread", 1.0)

		tw.tween_method(
			func(t: float) -> void:
				if is_instance_valid(fx_mat):
					fx_mat.set_shader_parameter(&"debris_age", t),
			0.0,
			d_life + 0.05,
			d_life + 0.05
		)

	if play_smoke:
		var s_life: float = _get_shader_float(fx_mat, &"smoke_lifetime", 0.75)

		fx_mat.set_shader_parameter(&"smoke_origin_local", origin_local)
		fx_mat.set_shader_parameter(&"smoke_seed", fx_seed + 17.3)
		fx_mat.set_shader_parameter(&"smoke_age", 0.0)

		tw.tween_method(
			func(t: float) -> void:
				if is_instance_valid(fx_mat):
					fx_mat.set_shader_parameter(&"smoke_age", t),
			0.0,
			s_life + 0.05,
			s_life + 0.05
		)

	tw.chain().tween_callback(fx_poly.queue_free)


func _spawn_specific_resource_drops(resources: Array[StringName], origin_pos: Vector2 = Vector2.ZERO) -> void:
	if resource_chunk_scene == null or resources.is_empty():
		return
	var spawn_origin := origin_pos if origin_pos != Vector2.ZERO else global_position
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var container := get_parent() if get_parent() != null else get_tree().current_scene
	for res_type in resources:
		var chunk := resource_chunk_scene.instantiate() as ResourceChunk
		if chunk == null:
			continue
		chunk.resource_type = res_type
		chunk.chunk_seed = rng.randi()
		chunk.chunk_radius = ResourceChunk.FIXED_CHUNK_RADIUS
		chunk.star_world_pos = star_world_pos

		var offset := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU)) * rng.randf_range(8.0, 22.0)
		chunk.position = container.to_local(spawn_origin + offset)
		container.add_child(chunk)
		chunk.global_position = spawn_origin + offset
		if chunk.has_method(&"reset_physics_interpolation"):
			chunk.reset_physics_interpolation()

		var dir := offset.normalized()
		chunk.apply_central_impulse(dir * rng.randf_range(28.0, 65.0))


func _get_unique_chunk_ids() -> Array[int]:
	if not _chunks.is_empty():
		var out: Array[int] = []
		for cid_var in _chunks.keys():
			out.append(int(cid_var))
		return out
	return _scan_unique_chunk_ids()


func _scan_unique_chunk_ids() -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	for cid in _chunk_grid:
		if cid >= 0 and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	return out


func _compute_all_chunk_centroids_px() -> Dictionary:
	var sums: Dictionary = {}
	var counts: Dictionary = {}
	for y in range(_tex_size):
		var r := y * _tex_size
		for x in range(_tex_size):
			var cid := _chunk_grid[r + x]
			if cid >= 0:
				sums[cid] = (sums.get(cid, Vector2.ZERO) as Vector2) + Vector2(x, y)
				counts[cid] = int(counts.get(cid, 0)) + 1
	var out: Dictionary = {}
	for cid_var in counts.keys():
		var cid: int = cid_var
		out[cid] = (sums[cid] as Vector2) / float(counts[cid])
	return out


func _compute_chunk_centroid_px(target_cid: int) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for y in range(_tex_size):
		var r := y * _tex_size
		for x in range(_tex_size):
			if _chunk_grid[r + x] == target_cid:
				sum += Vector2(float(x) + 0.5, float(y) + 0.5)
				count += 1
	return sum / float(maxi(count, 1))
	
func _get_shader_float(mat: ShaderMaterial, param: StringName, fallback: float) -> float:
	if mat == null:
		return fallback
	var val: Variant = mat.get_shader_parameter(param)
	if val is float or val is int:
		var f: float = float(val)
		return f if f > 0.0 else fallback
	return fallback


func _trigger_debris_burst(origin_local: Vector2, dir_local: Vector2) -> void:
	if _mat == null:
		return
	var lifetime: float = _get_shader_float(_mat, &"debris_lifetime", 1.55)

	var burst_seed: float = randf_range(1.0, 999.0)
	var dir_n: Vector2 = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector2.RIGHT

	# 1. Back-layer particles render on this asteroid behind the rock
	_mat.set_shader_parameter(&"debris_layer_filter", 1)
	_mat.set_shader_parameter(&"debris_origin_local", origin_local)
	_mat.set_shader_parameter(&"debris_dir_local", dir_n)
	_mat.set_shader_parameter(&"debris_seed", burst_seed)
	_mat.set_shader_parameter(&"debris_age", 0.0)

	if _debris_tween != null and _debris_tween.is_valid():
		_debris_tween.kill()
	_debris_tween = create_tween()
	_debris_tween.tween_method(
		_set_debris_age,
		0.0,
		lifetime + 0.05,
		lifetime + 0.05
	)

	# 2. Front-layer particles render on a z_index=10 overlay ABOVE both parent & detached child chunks
	_spawn_fx_overlay(origin_local, dir_n, burst_seed, true, false)
func _set_debris_age(t: float) -> void:
	if _mat != null:
		_mat.set_shader_parameter(&"debris_age", t)


func _clear_split_collision_exception(piece_ref: WeakRef) -> void:
	if piece_ref == null:
		return
	var p_obj: Variant = piece_ref.get_ref()
	if not is_instance_valid(p_obj):
		return
	var piece := p_obj as PhysicsBody2D
	if piece != null:
		remove_collision_exception_with(piece)
		piece.remove_collision_exception_with(self)


# ==============================================================================
# PIRATE TURRET MOUNTING API (SINGLE CENTERPIECE TURRET ON CHUNKY LARGE ROCKS)
# ==============================================================================

func is_turret_protected() -> bool:
	return _turret_protected


func set_turret_protection(protected: bool) -> void:
	if is_background_decor:
		return
	_turret_protected = protected
	if _turret_protected:
		set_deferred(&"collision_layer", 0)
		set_deferred(&"collision_mask", 0)
		if base_collision_shape != null:
			base_collision_shape.set_deferred(&"disabled", true)
		for col in _extra_colliders:
			if is_instance_valid(col):
				col.set_deferred(&"disabled", true)
	else:
		set_deferred(&"collision_layer", 2)
		set_deferred(&"collision_mask", 2)
		if base_collision_shape != null:
			base_collision_shape.set_deferred(&"disabled", false)
		for col in _extra_colliders:
			if is_instance_valid(col):
				col.set_deferred(&"disabled", false)


func register_mounted_turret(turret: Node2D, chunk_id: int) -> void:
	if turret == null:
		return
	_mounted_turrets.append({
		"node": turret,
		"chunk_id": chunk_id,
	})
	set_turret_protection(true)
	if turret.has_signal(&"turret_destroyed"):
		var cb := Callable(self, &"_on_mounted_turret_destroyed")
		if not turret.is_connected(&"turret_destroyed", cb):
			turret.connect(&"turret_destroyed", cb)


func _on_mounted_turret_destroyed(turret: Node2D) -> void:
	for i in range(_mounted_turrets.size() - 1, -1, -1):
		var raw_t: Variant = _mounted_turrets[i].get("node")
		if not is_instance_valid(raw_t) or raw_t == turret:
			_mounted_turrets.remove_at(i)
	if _mounted_turrets.is_empty():
		set_turret_protection(false)


## Scans _chunk_grid with a 2-pass Chamfer distance transform to find the single deepest
## interior rock pixel. Returns {"valid": true, "local_pos": Vector2, "chunk_id": int,
## "clearance_world": float} only if the asteroid has at least `min_pad_radius_world` px
## of solid rock in all 4 directions around the anchor point.
func find_single_turret_mount(min_pad_radius_world: float = 32.0) -> Dictionary:
	if size_tier != SizeTier.LARGE or is_background_decor or inherited_from_parent:
		return {"valid": false}

	var n: int = _tex_size
	if _chunk_grid.size() != n * n:
		return {"valid": false}

	var dist := PackedInt32Array()
	dist.resize(n * n)

	for y in range(n):
		var row: int = y * n
		for x in range(n):
			var idx: int = row + x
			if _chunk_grid[idx] < 0 or x == 0 or y == 0 or x == n - 1 or y == n - 1:
				dist[idx] = 0
			else:
				dist[idx] = 1 + mini(dist[idx - 1], dist[idx - n])

	var best_dist: int = 0
	var best_x: int = -1
	var best_y: int = -1
	var center_f: float = float(n) * 0.5
	var best_center_tiebreak: float = INF

	for y in range(n - 2, 0, -1):
		var row: int = y * n
		for x in range(n - 2, 0, -1):
			var idx: int = row + x
			var d: int = dist[idx]
			if d > 0:
				d = mini(d, 1 + mini(dist[idx + 1], dist[idx + n]))
				dist[idx] = d
				var dx: float = float(x) - center_f
				var dy: float = float(y) - center_f
				var c_dist2: float = dx * dx + dy * dy
				if d > best_dist or (d == best_dist and c_dist2 < best_center_tiebreak):
					best_dist = d
					best_x = x
					best_y = y
					best_center_tiebreak = c_dist2

	var clearance_world: float = float(best_dist) * float(art_pixel_size)
	if best_x < 0 or clearance_world < min_pad_radius_world:
		return {
			"valid": false,
			"clearance_world": clearance_world,
		}

	var local_pos := Vector2(
		(float(best_x) + 0.5) * float(art_pixel_size) - _half_size,
		(float(best_y) + 0.5) * float(art_pixel_size) - _half_size
	)
	return {
		"valid": true,
		"local_pos": local_pos,
		"chunk_id": _chunk_grid[best_y * n + best_x],
		"clearance_world": clearance_world,
	}
