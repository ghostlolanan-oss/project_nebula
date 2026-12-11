extends RigidBody2D
class_name Asteroid

enum SizeTier {
	SMALL = 64,
	MEDIUM = 128,
	LARGE = 256,
}

enum ClusterShape {
	CONVEX_BLOB,
	CONCAVE_CRESCENT,
	CONCAVE_L_BEND,
	TWIN_LOBE,
}

@export var size_tier: SizeTier = SizeTier.LARGE
@export var health: float = 36.0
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

var asteroid_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var is_destroying: bool = false

# Inherited state when spawned as a broken-off regional piece (guarantees 1:1 visual consistency)
var inherited_from_parent: bool = false
var pattern_origin_offset: Vector2 = Vector2.ZERO
var _inherited_grid_size: int = 0
var _inherited_chunk_grid: PackedInt32Array = PackedInt32Array()
var _inherited_chunks: Dictionary = {} # chunk_id -> Dictionary(facet_normal, albedo_bias, region_id, active)
var _inherited_edges: Dictionary = {}  # edge_key -> Dictionary(a, b, bond_strength, damage, severed, hit_end)

# Runtime asteroid state
var _mat: ShaderMaterial
var _tex_size: int = 64
var _half_size: float = 128.0
var _max_health: float = 36.0

var _chunk_grid: PackedInt32Array = PackedInt32Array() # -1 = empty, >=0 = chunk_id
var _chunks: Dictionary = {}                           # chunk_id -> metadata
var _edges: Dictionary = {}                            # "a_b" -> seam metadata & ordered pixels
static var _default_physics_material: PhysicsMaterial
static var _cached_asteroid_scene: PackedScene

var _crack_tex: ImageTexture
var _base_crack_bytes: PackedByteArray = PackedByteArray()
var _base_crack_tex_size: int = 0
var _extra_colliders: Array[CollisionShape2D] = []


func _ready() -> void:
	scale = Vector2.ONE
	polygon.scale = Vector2.ONE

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
	# Duplicate per asteroid so crack_map, origin offset, and light_angle are strictly per-instance
	_mat = src_mat.duplicate() as ShaderMaterial
	polygon.material = _mat

	if custom_color_ramp != null:
		_mat.set_shader_parameter(&"color_ramp", custom_color_ramp)
		_mat.set_shader_parameter(&"use_color_ramp", true)
	elif _mat.get_shader_parameter(&"color_ramp") == null:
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

	if inherited_from_parent and not _inherited_chunk_grid.is_empty():
		_tex_size = _inherited_grid_size
		_chunk_grid = _inherited_chunk_grid.duplicate()
		_chunks = _inherited_chunks.duplicate(true)
		_extract_seams_from_grid(rng, _inherited_edges)
	else:
		_generate_fresh_chunk_cluster(rng)
		_run_wfc_regional_collapse(rng)
		_extract_seams_from_grid(rng, {})

	_rebuild_visuals_and_colliders()

	var spin_dir := -1.0 if rng.randf() < 0.5 else 1.0
	angular_velocity = spin_dir * rng.randf_range(min_spin_speed, max_spin_speed)

	if _mat != null:
		var seed_float := float(asteroid_seed % 10000) * 0.137 + 1.0
		_mat.set_shader_parameter(&"seed", seed_float)
		_mat.set_shader_parameter(&"render_half_size", _half_size)
		_mat.set_shader_parameter(&"pattern_origin_offset", pattern_origin_offset)
		_mat.set_shader_parameter(&"art_pixel_world", float(art_pixel_size))
	update_star_light(star_world_pos)


func _generate_fresh_chunk_cluster(rng: RandomNumberGenerator) -> void:
	var desired_chunks: int
	match size_tier:
		SizeTier.LARGE:
			desired_chunks = rng.randi_range(7, 11)
		SizeTier.MEDIUM:
			desired_chunks = rng.randi_range(5, 7)
		_:
			desired_chunks = rng.randi_range(1, 2)

	var shape_type: ClusterShape = rng.randi_range(0, 3) as ClusterShape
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
		var base_lobe_r := clampf(float(_tex_size) / sqrt(float(desired_chunks)) * 0.44, 4.5, float(_tex_size) * 0.24)

		for attempt in range(320):
			if sites.size() >= desired_chunks:
				break
			var candidate := _sample_cluster_point(rng, shape_type, max_r).rotated(orient) + center
			var ok := true
			for existing in sites:
				if candidate.distance_to(existing) < min_spacing:
					ok = false
					break
			# Keep new site near the existing cluster so chunks stay solidly connected
			if ok and not sites.is_empty():
				var min_d := INF
				for existing in sites:
					min_d = minf(min_d, candidate.distance_to(existing))
				if min_d > base_lobe_r * 1.65:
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

	# 3. Rasterize lumpy curved metaball union & assign Voronoi chunk IDs
	for y in range(2, _tex_size - 2):
		var row_off := y * _tex_size
		for x in range(2, _tex_size - 2):
			var p := Vector2(float(x) + 0.5, float(y) + 0.5)

			# Smooth metaball field of chunk lobes + Perlin noise curving
			var field := 0.0
			for i in range(sites.size()):
				var d := p.distance_to(sites[i])
				var r := site_radii[i]
				var t := clampf(1.0 - (d / (r * 1.48)), 0.0, 1.0)
				field += t * t * (3.0 - 2.0 * t)

			var n_val := outer_noise.get_noise_2d(p.x, p.y)
			if field + n_val * 0.28 < 0.46:
				continue

			# Slightly Perlin-warped Voronoi assignment gives organic yet polyhedral chunk faces
			var wp := p + Vector2(
				seam_noise.get_noise_2d(p.x, p.y),
				seam_noise.get_noise_2d(p.x + 53.7, p.y - 29.1)
			) * 2.2

			var best_id := 0
			var best_d2 := INF
			for i in range(sites.size()):
				var d2 := wp.distance_squared_to(sites[i])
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
	var active_ids := _get_unique_chunk_ids()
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
			# Curved C-arc leaving a genuine concave bay on one side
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
	var best_island: Array[int] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	for idx in range(total):
		if _chunk_grid[idx] < 0 or visited[idx] == 1:
			continue
		var island: Array[int] = []
		var queue: Array[int] = [idx]
		visited[idx] = 1
		var head := 0
		while head < queue.size():
			var cur: int = queue[head]
			head += 1
			island.append(cur)
			var cx: int = cur % _tex_size
			var cy: int = cur / _tex_size
			for d in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and nx < _tex_size and ny >= 0 and ny < _tex_size:
					var nidx: int = ny * _tex_size + nx
					if _chunk_grid[nidx] >= 0 and visited[nidx] == 0:
						visited[nidx] = 1
						queue.append(nidx)
		if island.size() > best_island.size():
			best_island = island

	var keep := PackedByteArray()
	keep.resize(total)
	for idx in best_island:
		keep[idx] = 1
	for idx in range(total):
		if keep[idx] == 0:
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
				var cid := _chunk_grid[r + x]
				if cid < 0:
					continue
				counts[cid] = int(counts.get(cid, 0)) + 1

				# A "core" pixel has all 4 cardinal neighbors inside the SAME chunk (measures thickness >= 3px)
				var idx := r + x
				var nb0 := _chunk_grid[idx - 1]
				var nb1 := _chunk_grid[idx + 1]
				var nb2 := _chunk_grid[idx - _tex_size]
				var nb3 := _chunk_grid[idx + _tex_size]
				if nb0 == cid and nb1 == cid and nb2 == cid and nb3 == cid:
					core_counts[cid] = int(core_counts.get(cid, 0)) + 1
				else:
					var vmap: Dictionary
					if nb0 >= 0 and nb0 != cid:
						vmap = neighbor_votes.get(cid, {})
						vmap[nb0] = int(vmap.get(nb0, 0)) + 1
						neighbor_votes[cid] = vmap
					if nb1 >= 0 and nb1 != cid:
						vmap = neighbor_votes.get(cid, {})
						vmap[nb1] = int(vmap.get(nb1, 0)) + 1
						neighbor_votes[cid] = vmap
					if nb2 >= 0 and nb2 != cid:
						vmap = neighbor_votes.get(cid, {})
						vmap[nb2] = int(vmap.get(nb2, 0)) + 1
						neighbor_votes[cid] = vmap
					if nb3 >= 0 and nb3 != cid:
						vmap = neighbor_votes.get(cid, {})
						vmap[nb3] = int(vmap.get(nb3, 0)) + 1
						neighbor_votes[cid] = vmap

		if counts.size() <= 1:
			break

		# Find any chunk that is too small OR too thin (sliver check) and merge it into its strongest neighbor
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

			# Fast skip: if all 8 neighbors are empty or match cid, this is not an internal seam pixel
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
				if cnt > best_cnt + 1: # Require clear majority so thin borders don't oscillate
					best_cnt = cnt
					best_cid = k_cid
			smoothed[idx] = best_cid
	_chunk_grid = smoothed

	# 2. Single-pass connectivity check across all chunks at once (O(N) instead of O(chunks * N))
	var visited := PackedByteArray()
	visited.resize(total)
	var comps_by_cid: Dictionary = {} # cid -> Array[Array[int]]
	var q: Array[int] = []

	for idx in range(total):
		var target_cid: int = _chunk_grid[idx]
		if target_cid < 0 or visited[idx] == 1:
			continue
		var comp: Array[int] = []
		q.clear()
		q.append(idx)
		visited[idx] = 1
		var head := 0
		while head < q.size():
			var cur: int = q[head]
			head += 1
			comp.append(cur)
			var cx: int = cur % _tex_size
			var cy: int = cur / _tex_size
			if cx + 1 < _tex_size:
				var nidx := cur + 1
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q.append(nidx)
			if cx > 0:
				var nidx := cur - 1
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q.append(nidx)
			if cy + 1 < _tex_size:
				var nidx := cur + _tex_size
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q.append(nidx)
			if cy > 0:
				var nidx := cur - _tex_size
				if _chunk_grid[nidx] == target_cid and visited[nidx] == 0:
					visited[nidx] = 1
					q.append(nidx)
		if not comps_by_cid.has(target_cid):
			comps_by_cid[target_cid] = [comp]
		else:
			(comps_by_cid[target_cid] as Array).append(comp)

	for target_cid_var in comps_by_cid.keys():
		var target_cid: int = target_cid_var
		var components: Array = comps_by_cid[target_cid]
		if components.size() <= 1:
			continue

		# Keep the largest component for target_cid; reassign every stray pocket to its most common adjacent chunk
		var keep_i := 0
		for i in range(1, components.size()):
			if (components[i] as Array).size() > (components[keep_i] as Array).size():
				keep_i = i

		for i in range(components.size()):
			if i == keep_i:
				continue
			var nb_votes: Dictionary = {}
			for px_var in components[i]:
				var px: int = px_var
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

			for px_var in components[i]:
				_chunk_grid[int(px_var)] = replacement


# Shaves sharp pointy corners/spurs along freshly broken edges and strips any disconnected stray pixels.
# Returns the cleaned PackedInt32Array (Packed arrays are passed by value in Godot 4).
func _round_and_clean_broken_grid(grid: PackedInt32Array, grid_size: int, passes: int = 2) -> PackedInt32Array:
	var out := grid.duplicate()
	var total := grid_size * grid_size
	if out.size() != total:
		return out

	# 1. Morphological corner chamfering:
	# - Removes 1-pixel needles/spurs (cardinal neighbors <= 1)
	# - Rounds sharp 90-deg / acute corners (cardinal == 2 and 8-connected Moore neighbors <= 3)
	# - Preserves smooth 45-deg curves (Moore >= 4) and flat edges (cardinal >= 3)
	for _p in range(passes):
		var to_erode: Array[int] = []
		for y in range(1, grid_size - 1):
			var r := y * grid_size
			for x in range(1, grid_size - 1):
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

	# 2. Keep only the single largest 4-connected solid island (guarantees zero stray floating artifacts)
	var visited := PackedByteArray()
	visited.resize(total)
	var best_island: Array[int] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	for idx in range(total):
		if out[idx] < 0 or visited[idx] == 1:
			continue
		var island: Array[int] = []
		var q: Array[int] = [idx]
		visited[idx] = 1
		var head := 0
		while head < q.size():
			var cur: int = q[head]
			head += 1
			island.append(cur)
			var cx: int = cur % grid_size
			var cy: int = cur / grid_size
			for d in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
					var nidx: int = ny * grid_size + nx
					if out[nidx] >= 0 and visited[nidx] == 0:
						visited[nidx] = 1
						q.append(nidx)
		if island.size() > best_island.size():
			best_island = island

	var keep := PackedByteArray()
	keep.resize(total)
	for idx in best_island:
		keep[idx] = 1
	for idx in range(total):
		if keep[idx] == 0:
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

	# Build chunk adjacency sets from pixel grid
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
	var domains: Dictionary = {} # cid -> Array[int] of allowed region IDs
	var collapsed: Dictionary = {}
	for cid in cids:
		var dom: Array[int] = []
		for r_id in range(num_regions):
			dom.append(r_id)
		domains[cid] = dom

	# Seed 1 well-separated chunk per geological region to anchor contiguous plates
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

	# Minimum-entropy collapse loop with neighbor-cohesion propagation
	while collapsed.size() < cids.size():
		var best_cid := -1
		var best_entropy := 999
		var best_weights: Dictionary = {}

		for cid in cids:
			if collapsed.has(cid):
				continue
			# Gather region votes from already-collapsed neighbors (constraint propagation)
			var neighbor_regions: Dictionary = {}
			for nb_var in (adj[cid] as Dictionary).keys():
				var nb: int = nb_var
				if collapsed.has(nb):
					var nr: int = collapsed[nb]
					neighbor_regions[nr] = int(neighbor_regions.get(nr, 0)) + 1

			var entropy := (domains[cid] as Array).size()
			if not neighbor_regions.is_empty():
				# Chunks touching collapsed plates have lower entropy & collapse first
				entropy = neighbor_regions.size()
			if entropy < best_entropy:
				best_entropy = entropy
				best_cid = cid
				best_weights = neighbor_regions

		if best_cid < 0:
			break

		var chosen_region: int
		if not best_weights.is_empty():
			# Weighted pick favoring the plate sharing the most borders (creates solid multi-chunk plates)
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
	var seam_raw: Dictionary = {} # edge_key -> Array[Dictionary(pos, side_a, side_b, normal)]
	var seam_dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1)]

	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		for x in range(1, _tex_size - 1):
			var a: int = _chunk_grid[r + x]
			if a < 0:
				continue

			# Check right (+X) and down (+Y) neighbors to record every shared pixel boundary once
			for dir in seam_dirs:
				var nx: int = x + dir.x
				var ny: int = y + dir.y
				var b: int = _chunk_grid[ny * _tex_size + nx]
				if b >= 0 and b != a:
					var key := _make_edge_key(a, b)
					if not seam_raw.has(key):
						seam_raw[key] = []
					var lo := mini(a, b)
					var n_vec := Vector2(float(dir.x), float(dir.y)) if a == lo else Vector2(-float(dir.x), -float(dir.y))
					var p_lo := Vector2i(x, y) if a == lo else Vector2i(nx, ny)
					var p_hi := Vector2i(nx, ny) if a == lo else Vector2i(x, y)
					(seam_raw[key] as Array).append({
						"p_lo": p_lo,
						"p_hi": p_hi,
						"normal": n_vec,
					})

	for key_var in seam_raw.keys():
		var key: String = key_var
		var parts := key.split("_")
		var a := int(parts[0])
		var b := int(parts[1])
		var raw_list: Array = seam_raw[key]
		if raw_list.is_empty():
			continue

		# Order seam samples along the seam's principal axis so cracks creep smoothly from one end to the other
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

		# Smooth the local perpendicular normal along the seam for clean specular crack lips
		var count := ordered.size()
		for i in range(count):
			var acc_n := Vector2.ZERO
			for j in range(maxi(0, i - 2), mini(count, i + 3)):
				acc_n += (ordered[j]["normal"] as Vector2)
			ordered[i]["smooth_n"] = acc_n.normalized() if acc_n.length_squared() > 0.001 else Vector2.RIGHT

		# Assign fracture resistance from WFC geological regions (or preserve inherited state)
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
			"damage": dmg,      # 0.0 (intact) -> 1.0 (fully cracked & severed)
			"severed": sev,
			"hit_end": hit_end, # 0 = creep from end_0 -> end_1, 1 = creep from end_1 -> end_0
		}


# ============================================================================
# 4. BAKED SOFT-POLY NORMAL TEXTURE + PROGRESSIVE UV SPECULAR CRACK MAP
# ============================================================================
func _rebuild_visuals_and_colliders() -> void:
	var shape_tex := _bake_shape_normal_texture()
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
	_rebuild_compound_colliders()
	
	var solid_px := 0
	for cid in _chunk_grid:
		if cid >= 0:
			solid_px += 1
	mass = maxf(float(solid_px) * 0.015, 0.8)


# Bakes soft-edged polyhedral chunk normals + rounded silhouette dome into TEXTURE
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
			d = minf(d, dist[idx - 1] + 1.0)
			d = minf(d, dist[pr + x] + 1.0)
			d = minf(d, dist[pr + x - 1] + 1.4142)
			d = minf(d, dist[pr + x + 1] + 1.4142)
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
			d = minf(d, dist[idx + 1] + 1.0)
			d = minf(d, dist[nr + x] + 1.0)
			d = minf(d, dist[nr + x - 1] + 1.4142)
			d = minf(d, dist[nr + x + 1] + 1.4142)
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
			h[i] = sqrt(maxf(0.0, 1.0 - (1.0 - t) * (1.0 - t)))
		else:
			h[i] = 0.0

	# Build per-pixel blended normal: chunk's poly facet plane + smooth outer silhouette curve
	var nx_arr := PackedFloat32Array()
	var ny_arr := PackedFloat32Array()
	nx_arr.resize(total)
	ny_arr.resize(total)
	var slope_scale := maxf(float(_tex_size) * 0.13, 2.0)

	for y in range(1, _tex_size - 1):
		var r := y * _tex_size
		for x in range(1, _tex_size - 1):
			var idx := r + x
			var cid := _chunk_grid[idx]
			if cid < 0:
				continue
			var gx := (h[idx + 1] - h[idx - 1]) * 0.5 * slope_scale
			var gy := (h[idx + _tex_size] - h[idx - _tex_size]) * 0.5 * slope_scale
			var dome_n := Vector3(-gx, -gy, 1.0).normalized()

			var facet_n: Vector3 = (_chunks[cid] as Dictionary)["facet_normal"]
			# Interior leans strongly toward flat chunk facet; rim wraps smoothly into curved dome
			var rim_w := clampf(1.0 - dist[idx] / 4.5, 0.0, 1.0)
			var blended := facet_n.lerp(dome_n, 0.32 + rim_w * 0.55).normalized()
			nx_arr[idx] = blended.x
			ny_arr[idx] = blended.y

	# 2 targeted smoothing passes soften internal facet seams (poly look without harsh soccer-ball edges)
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
				tmp_x[idx] = sx / sw
				tmp_y[idx] = sy / sw
		var swx := nx_arr; nx_arr = tmp_x; tmp_x = swx
		var swy := ny_arr; ny_arr = tmp_y; tmp_y = swy

	var bytes := PackedByteArray()
	bytes.resize(total * 4)
	for i in range(total):
		var bo := i * 4
		if _chunk_grid[i] < 0:
			bytes[bo] = 128
			bytes[bo + 1] = 128
			bytes[bo + 2] = 0
			bytes[bo + 3] = 0
		else:
			bytes[bo] = clampi(int(round((nx_arr[i] * 0.5 + 0.5) * 255.0)), 0, 255)
			bytes[bo + 1] = clampi(int(round((ny_arr[i] * 0.5 + 0.5) * 255.0)), 0, 255)
			bytes[bo + 2] = clampi(int(round(clampf(h[i], 0.0, 1.0) * 255.0)), 0, 255)
			bytes[bo + 3] = 255

	var img := Image.create_from_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, bytes)
	return ImageTexture.create_from_image(img)


# Packs progressive crack mask + crack-wall UV normals + per-chunk albedo tint into crack_map:
#   R = crack depth (0.0 = intact, 0.3..0.65 = beveled specular lip, 0.7..1.0 = deep dark fissure)
#   G = crack-wall normal X (0..1 mapped to -1..+1)
#   B = crack-wall normal Y (0..1 mapped to -1..+1)
#   A = persistent per-chunk albedo bias (0.5 = neutral)
func _rebuild_base_crack_bytes() -> void:
	var total := _tex_size * _tex_size
	_base_crack_tex_size = _tex_size
	_base_crack_bytes.resize(total * 4)
	for i in range(total):
		var bo := i * 4
		var cid := _chunk_grid[i]
		var bias := 0.0
		if cid >= 0 and _chunks.has(cid):
			bias = float((_chunks[cid] as Dictionary)["albedo_bias"])
		_base_crack_bytes[bo] = 0
		_base_crack_bytes[bo + 1] = 128
		_base_crack_bytes[bo + 2] = 128
		_base_crack_bytes[bo + 3] = clampi(int(round((bias + 0.5) * 255.0)), 0, 255)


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
		var active_len := clampi(int(ceil(float(n) * clampf(dmg, 0.0, 1.0))), 1, n)
		var from_end: int = e["hit_end"]

		for step_i in range(active_len):
			var idx := step_i if from_end == 0 else (n - 1 - step_i)
			var sample: Dictionary = samples[idx]
			var p_lo: Vector2i = sample["p_lo"]
			var p_hi: Vector2i = sample["p_hi"]
			var wn: Vector2 = sample["smooth_n"]

			# Taper slightly at the advancing crack tip for a natural growing fissure
			var tip_t := clampf(float(active_len - step_i) / 3.0, 0.35, 1.0)
			var fissure_strength := clampf((0.55 + 0.45 * dmg) * tip_t, 0.25, 1.0)

			# Deep dark crack trough on the seam pixels + opposing beveled specular lips
			_write_crack_px(bytes, p_lo, fissure_strength, -wn)
			_write_crack_px(bytes, p_hi, fissure_strength * 0.85, wn)

			# Outer 1-pixel beveled fracture lips (catch bright specular glints when lit!)
			var off_lo := Vector2i(roundi(-wn.x), roundi(-wn.y))
			var off_hi := Vector2i(roundi(wn.x), roundi(wn.y))
			var lip_strength := clampf(0.42 * tip_t, 0.20, 0.55)
			_write_crack_px(bytes, p_lo + off_lo, lip_strength, wn)
			_write_crack_px(bytes, p_hi + off_hi, lip_strength, -wn)

	var img := Image.create_from_data(_tex_size, _tex_size, false, Image.FORMAT_RGBA8, bytes)
	if _crack_tex == null or _crack_tex.get_width() != _tex_size:
		_crack_tex = ImageTexture.create_from_image(img)
	else:
		_crack_tex.update(img)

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
	var new_r := clampi(int(round(strength * 255.0)), 0, 255)
	if new_r > bytes[bo]:
		bytes[bo] = new_r
		bytes[bo + 1] = clampi(int(round((wall_n.x * 0.5 + 0.5) * 255.0)), 0, 255)
		bytes[bo + 2] = clampi(int(round((wall_n.y * 0.5 + 0.5) * 255.0)), 0, 255)


# Builds compound per-chunk convex colliders so concave bays collide accurately
func _rebuild_compound_colliders() -> void:
	for col in _extra_colliders:
		if is_instance_valid(col):
			col.queue_free()
	_extra_colliders.clear()

	var chunk_pts: Dictionary = {} # cid -> Array of Vector2 (reference type!)
	for y in range(_tex_size):
		var r := y * _tex_size
		for x in range(_tex_size):
			var cid := _chunk_grid[r + x]
			if cid < 0:
				continue
			var is_border := (
				x == 0 or y == 0 or x == _tex_size - 1 or y == _tex_size - 1
				or _chunk_grid[r + x - 1] != cid or _chunk_grid[r + x + 1] != cid
				or _chunk_grid[r + x - _tex_size] != cid or _chunk_grid[r + x + _tex_size] != cid
			)
			if is_border:
				if not chunk_pts.has(cid):
					chunk_pts[cid] = []
				var wp := Vector2(
					(float(x) + 0.5 - float(_tex_size) * 0.5) * float(art_pixel_size),
					(float(y) + 0.5 - float(_tex_size) * 0.5) * float(art_pixel_size)
				)
				(chunk_pts[cid] as Array).append(wp)

	var first := true
	for cid_var in chunk_pts.keys():
		var pts := PackedVector2Array(chunk_pts[cid_var] as Array)
		if pts.size() < 3:
			continue
		var hull := Geometry2D.convex_hull(pts)
		if hull.size() < 3:
			continue
		var shape := ConvexPolygonShape2D.new()
		shape.points = hull
		if first:
			base_collision_shape.set_deferred("disabled", false)
			base_collision_shape.set_deferred("shape", shape)
			first = false
		else:
			var extra := CollisionShape2D.new()
			extra.shape = shape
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
	if is_destroying:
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

	for ek in fault_path:
		if remaining_stress <= 0.001:
			break
		var e: Dictionary = _edges[ek]
		if bool(e["severed"]):
			continue

		# Set growth direction the first time this seam begins cracking
		if float(e["damage"]) <= 0.01:
			var d0 := hit_px.distance_squared_to(e["end_0"] as Vector2)
			var d1 := hit_px.distance_squared_to(e["end_1"] as Vector2)
			e["hit_end"] = 0 if d0 <= d1 else 1

		# Weaker inter-region fault seams crack much faster than fused intra-region bonds
		var res := maxf(float(e["bond_strength"]), 0.15)
		var eff_dmg := remaining_stress / (0.45 + res * 1.15)
		var needed := 1.0 - float(e["damage"])

		if eff_dmg >= needed:
			e["damage"] = 1.0
			e["severed"] = true
			remaining_stress -= needed * (0.45 + res * 1.15)
			# Shift impact focus to the far end of this cracked seam so the next seam creeps continuously
			hit_px = (e["end_1"] as Vector2) if int(e["hit_end"]) == 0 else (e["end_0"] as Vector2)
		else:
			e["damage"] = float(e["damage"]) + eff_dmg
			remaining_stress = 0.0

	# Check if severed fault lines disconnected any single chunk OR multi-chunk regional plate!
	var split_happened := _check_and_detach_disconnected_regions()

	if health <= 0.0:
		# If health hits 0 while multiple chunks remain, sever the weakest remaining fault to burst apart
		if not split_happened and _get_unique_chunk_ids().size() > 1:
			_force_sever_weakest_cut()
			_check_and_detach_disconnected_regions()
		if _get_unique_chunk_ids().size() <= 1 or health <= -_max_health * 0.25:
			is_destroying = true
			call_deferred("destroy_asteroid")
			return
		# Remaining core stays alive with proportional health for the player to finish off
		health = maxf(_max_health * 0.35, 8.0)

	_update_crack_texture()


# Dijkstra over the seam-junction graph: finds the lowest-resistance geological fault chain from hit_px
func _find_fault_path_from_hit(hit_px: Vector2) -> Array[String]:
	var active_keys: Array[String] = []
	for k_var in _edges.keys():
		var k: String = k_var
		if not bool((_edges[k] as Dictionary)["severed"]):
			active_keys.append(k)
	if active_keys.is_empty():
		return []

	# Pick starting seam closest to impact (biased gently toward nearby weak regional faults)
	var start_key := active_keys[0]
	var best_score := INF
	for k in active_keys:
		var e: Dictionary = _edges[k]
		var dist := hit_px.distance_to(e["mid_px"] as Vector2)
		var score := dist * (0.72 + float(e["bond_strength"]) * 0.55) - float(e["damage"]) * 8.0
		if score < best_score:
			best_score = score
			start_key = k

	# Build seam-to-seam adjacency (two seams connect if their endpoints meet at a junction)
	var seam_adj: Dictionary = {}
	for k in active_keys:
		seam_adj[k] = []
	var junction_thresh_sq := 18.0
	for i in range(active_keys.size()):
		var ka := active_keys[i]
		var ea: Dictionary = _edges[ka]
		var pts_a: Array[Vector2] = [ea["end_0"], ea["end_1"]]
		for j in range(i + 1, active_keys.size()):
			var kb := active_keys[j]
			var eb: Dictionary = _edges[kb]
			var pts_b: Array[Vector2] = [eb["end_0"], eb["end_1"]]
			var touches := false
			for pa in pts_a:
				for pb in pts_b:
					if pa.distance_squared_to(pb) <= junction_thresh_sq:
						touches = true
						break
				if touches:
					break
			if touches:
				(seam_adj[ka] as Array).append(kb)
				(seam_adj[kb] as Array).append(ka)

	# Standard Dijkstra choosing lowest fracture-resistance path up to 4 connected seams deep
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

		# Prefer terminating on a seam that reaches the outer perimeter or has low regional resistance
		if cur_depth > best_end_depth and cur_depth <= 4:
			best_end_depth = cur_depth
			best_end = cur

		for nb_var in (seam_adj[cur] as Array):
			var nb: String = nb_var
			if visited.has(nb):
				continue
			var en: Dictionary = _edges[nb]
			# Already-cracked seams and inter-region faults have the lowest path cost
			var step_cost := (0.25 + float(en["bond_strength"])) * (1.0 - float(en["damage"]) * 0.7)
			var alt := cur_d + step_cost
			if alt < float(dist_map.get(nb, INF)):
				dist_map[nb] = alt
				prev_map[nb] = cur
				depth_map[nb] = cur_depth + 1

	# Reconstruct ordered fault path from start_key -> best_end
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

	# Keep the largest component (by pixel count) on this RigidBody2D; detach all other islands
	var comp_areas: Array[int] = []
	var keep_idx := 0
	var max_area := -1
	for i in range(components.size()):
		var area := _count_chunks_area(components[i])
		comp_areas.append(area)
		if area > max_area:
			max_area = area
			keep_idx = i

	var keep_set: Dictionary = {}
	for cid_var in components[keep_idx]:
		keep_set[int(cid_var)] = true

	# Detach every smaller regional island with 1:1 exact pixels, normals, and shader offset
	for i in range(components.size()):
		if i == keep_idx:
			continue
		_detach_chunk_island(components[i])

	# Clear detached pixels from parent grid without shifting remaining pixels
	for idx in range(_chunk_grid.size()):
		var cid := _chunk_grid[idx]
		if cid >= 0 and not keep_set.has(cid):
			_chunk_grid[idx] = -1
	# Round sharp fracture corners & prune any stray pixels on the remaining parent body
	_chunk_grid = _round_and_clean_broken_grid(_chunk_grid, _tex_size, 2)

	for cid_var in _chunks.keys().duplicate():
		if not keep_set.has(int(cid_var)):
			_chunks.erase(cid_var)

	# Preserve remaining seams & their current crack progress on the parent body
	var surviving_edges: Dictionary = {}
	for k_var in _edges.keys():
		var e: Dictionary = _edges[k_var]
		if keep_set.has(int(e["a"])) and keep_set.has(int(e["b"])):
			surviving_edges[k_var] = e

	var rng := RandomNumberGenerator.new()
	rng.seed = asteroid_seed + 17
	_extract_seams_from_grid(rng, surviving_edges)
	_rebuild_visuals_and_colliders()
	return true


func _detach_chunk_island(chunk_ids: Array) -> void:
	var id_set: Dictionary = {}
	for c_var in chunk_ids:
		id_set[int(c_var)] = true

	var min_x := _tex_size
	var min_y := _tex_size
	var max_x := -1
	var max_y := -1
	for y in range(_tex_size):
		var r := y * _tex_size
		for x in range(_tex_size):
			if id_set.has(_chunk_grid[r + x]):
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)

	if max_x < min_x:
		return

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

	var new_grid := PackedInt32Array()
	new_grid.resize(new_tex_size * new_tex_size)
	new_grid.fill(-1)

	for y in range(min_y, max_y + 1):
		var src_r := y * _tex_size
		var dst_y := y - shift_y
		if dst_y < 0 or dst_y >= new_tex_size:
			continue
		var dst_r := dst_y * new_tex_size
		for x in range(min_x, max_x + 1):
			var cid := _chunk_grid[src_r + x]
			if id_set.has(cid):
				var dst_x := x - shift_x
				if dst_x >= 0 and dst_x < new_tex_size:
					new_grid[dst_r + dst_x] = cid
	# Round sharp fracture corners & strip any stray artifacts on the detached chunk
	new_grid = _round_and_clean_broken_grid(new_grid, new_tex_size, 2)

	# Exact origin shift in parent-local space so pixels, craters & dither align 100% on break!
	var origin_delta_local := Vector2(
		float(shift_x) + float(new_tex_size - _tex_size) * 0.5,
		float(shift_y) + float(new_tex_size - _tex_size) * 0.5
	) * float(art_pixel_size)

	var child_chunks: Dictionary = {}
	for cid_var in id_set.keys():
		var cid: int = cid_var
		if _chunks.has(cid):
			child_chunks[cid] = (_chunks[cid] as Dictionary).duplicate(true)

	var child_edges: Dictionary = {}
	for k_var in _edges.keys():
		var e: Dictionary = _edges[k_var]
		if id_set.has(int(e["a"])) and id_set.has(int(e["b"])):
			child_edges[k_var] = {
				"a": e["a"],
				"b": e["b"],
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

	call_deferred(
		"_spawn_detached_region",
		new_tier,
		new_tex_size,
		new_grid,
		child_chunks,
		child_edges,
		pattern_origin_offset + origin_delta_local,
		spawn_world,
		global_rotation,
		outward
	)

	if drops_on_chunk_break > 0:
		call_deferred("_spawn_resource_drops", drops_on_chunk_break, spawn_world)

func _spawn_detached_region(
	tier: SizeTier,
	grid_size: int,
	chunk_grid: PackedInt32Array,
	chunks_dict: Dictionary,
	edges_dict: Dictionary,
	new_origin_offset: Vector2,
	spawn_pos: Vector2,
	spawn_rot: float,
	outward_dir: Vector2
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

	piece.inherited_from_parent = true
	piece.pattern_origin_offset = new_origin_offset
	piece._inherited_grid_size = grid_size
	piece._inherited_chunk_grid = chunk_grid
	piece._inherited_chunks = chunks_dict
	piece._inherited_edges = edges_dict

	var container := get_parent() if get_parent() != null else get_tree().current_scene
	container.add_child(piece)
	
	# Ignore parent-child overlap for 0.3s while the detached chunk clears the fracture seam
	add_collision_exception_with(piece)
	piece.add_collision_exception_with(self)
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if is_instance_valid(self) and is_instance_valid(piece):
			remove_collision_exception_with(piece)
			piece.remove_collision_exception_with(self)
	)

	piece.global_position = spawn_pos
	piece.global_rotation = spawn_rot
	piece.linear_velocity = linear_velocity
	piece.update_star_light(star_world_pos)

	var launch_dir := outward_dir.rotated(randf_range(-0.22, 0.22))
	piece.apply_central_impulse(launch_dir * randf_range(split_impulse_min, split_impulse_max))
	var spin_dir := -1.0 if randf() < 0.5 else 1.0
	piece.angular_velocity = angular_velocity + spin_dir * randf_range(min_spin_speed * 1.1, max_spin_speed * 1.5)


func destroy_asteroid() -> void:
	# Play subtle cloudy smoke explosion + white debris burst on a self-freeing overlay
	_spawn_fx_overlay(Vector2.ZERO, Vector2.RIGHT, randf_range(1.0, 999.0), true, true)
	var is_smallest_unit := size_tier == SizeTier.SMALL or _chunks.size() <= 1
	if is_smallest_unit and randf() < small_chunk_drop_chance:
		var count := maxi(1, randi_range(drops_on_destroy_min, drops_on_destroy_max))
		_spawn_resource_drops(count, global_position)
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

	container.add_child(fx_poly)
	fx_poly.global_position = global_position
	fx_poly.global_rotation = global_rotation

	var max_duration: float = 0.0
	var tw := fx_poly.create_tween()
	tw.set_parallel(true)

	if play_debris:
		var d_life: float = float(fx_mat.get_shader_parameter(&"debris_lifetime"))
		if d_life <= 0.0:
			d_life = 0.85
		max_duration = maxf(max_duration, d_life)

		# Use front-only filter (2) when splitting, or all particles (0) on full destruction
		fx_mat.set_shader_parameter(&"debris_layer_filter", 0 if play_smoke else 2)
		fx_mat.set_shader_parameter(&"debris_origin_local", origin_local)
		fx_mat.set_shader_parameter(&"debris_dir_local", dir_local)
		fx_mat.set_shader_parameter(&"debris_seed", fx_seed)
		fx_mat.set_shader_parameter(&"debris_age", 0.0)
		if play_smoke:
			fx_mat.set_shader_parameter(&"debris_spread", 1.0)

		tw.tween_method(
			func(t: float) -> void:
				fx_mat.set_shader_parameter(&"debris_age", t),
			0.0,
			d_life + 0.05,
			d_life + 0.05
		)

	if play_smoke:
		var s_life: float = float(fx_mat.get_shader_parameter(&"smoke_lifetime"))
		if s_life <= 0.0:
			s_life = 0.75
		max_duration = maxf(max_duration, s_life)

		fx_mat.set_shader_parameter(&"smoke_origin_local", origin_local)
		fx_mat.set_shader_parameter(&"smoke_seed", fx_seed + 17.3)
		fx_mat.set_shader_parameter(&"smoke_age", 0.0)

		tw.tween_method(
			func(t: float) -> void:
				fx_mat.set_shader_parameter(&"smoke_age", t),
			0.0,
			s_life + 0.05,
			s_life + 0.05
		)

	tw.chain().tween_callback(fx_poly.queue_free)

func _spawn_resource_drops(count: int, origin_pos: Vector2 = Vector2.ZERO) -> void:
	if resource_chunk_scene == null or count <= 0:
		return
	var spawn_origin := origin_pos if origin_pos != Vector2.ZERO else global_position
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var container := get_parent() if get_parent() != null else get_tree().current_scene
	for i in range(count):
		var chunk := resource_chunk_scene.instantiate() as ResourceChunk
		if chunk == null:
			continue
		chunk.resource_type = Inventory.pick_random_resource(rng)
		chunk.chunk_seed = rng.randi()
		chunk.chunk_radius = rng.randf_range(11.0, 15.0)
		chunk.star_world_pos = star_world_pos

		container.add_child(chunk)
		var offset := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU)) * rng.randf_range(6.0, 18.0)
		chunk.global_position = spawn_origin + offset
		chunk.update_star_light(star_world_pos)

		var dir := offset.normalized()
		chunk.apply_central_impulse(dir * rng.randf_range(28.0, 65.0))


func _get_unique_chunk_ids() -> Array[int]:
	var seen: Dictionary = {}
	var out: Array[int] = []
	for cid in _chunk_grid:
		if cid >= 0 and not seen.has(cid):
			seen[cid] = true
			out.append(cid)
	return out


func _count_chunks_area(cids: Array) -> int:
	var s: Dictionary = {}
	for c_var in cids:
		s[int(c_var)] = true
	var count := 0
	for cid in _chunk_grid:
		if s.has(cid):
			count += 1
	return count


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
	
func _trigger_debris_burst(origin_local: Vector2, dir_local: Vector2) -> void:
	if _mat == null:
		return
	var lifetime: float = float(_mat.get_shader_parameter(&"debris_lifetime"))
	if lifetime <= 0.0:
		lifetime = 0.85

	var burst_seed: float = randf_range(1.0, 999.0)
	var dir_n: Vector2 = dir_local.normalized() if dir_local.length_squared() > 0.001 else Vector2.RIGHT

	# 1. Back-layer particles render on this asteroid behind the rock
	_mat.set_shader_parameter(&"debris_layer_filter", 1)
	_mat.set_shader_parameter(&"debris_origin_local", origin_local)
	_mat.set_shader_parameter(&"debris_dir_local", dir_n)
	_mat.set_shader_parameter(&"debris_seed", burst_seed)
	_mat.set_shader_parameter(&"debris_age", 0.0)

	var tw := create_tween()
	tw.tween_method(
		func(t: float) -> void:
			if _mat != null:
				_mat.set_shader_parameter(&"debris_age", t),
		0.0,
		lifetime + 0.05,
		lifetime + 0.05
	)

	# 2. Front-layer particles render on a z_index=10 overlay ABOVE both parent & detached child chunks
	_spawn_fx_overlay(origin_local, dir_n, burst_seed, true, false)
