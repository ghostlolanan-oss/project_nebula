class_name ShipWreckage
extends Node2D

@export var debris_lifetime: float = 32.0 # Set to 0.0 to keep wreckage indefinitely
@export var linear_drag: float = 0.85
@export var angular_drag: float = 1.1

@export_group("Post-Destruction Burning & Smoking Chunks")
## Fraction of shattered hull chunks that stay on fire or billow rising dithered smoke
@export_range(0.0, 1.0, 0.05) var active_hazard_chunk_ratio: float = 0.68
## Share of hazardous chunks that actively burn (remainder billow white/gray smoke)
@export_range(0.0, 1.0, 0.05) var burning_chunk_share: float = 0.52
## Matches flame & smoke brightness to darkened destroyed chunks so fire feels recessed in background
@export_range(0.30, 1.0, 0.02) var background_fire_luminosity: float = 0.54
## Warm orange-amber glow cast onto destroyed hull chunks around burning flames
@export_range(0.0, 2.5, 0.05) var chunk_fire_light_energy: float = 1.15

@export_group("Engine Thrust Wake Interaction")
@export var hull_push_radius: float = 68.0
@export var hull_push_strength: float = 260.0
@export var thrust_cone_length: float = 165.0
@export var thrust_cone_half_width: float = 52.0
@export var thrust_push_strength: float = 540.0

var _pieces: Array[Dictionary] = []
var _age: float = 0.0
var _ship_prev_pos: Dictionary = {}

const MAX_RISING_PARTICLES: int = 150
const DESTROYED_FIRE_LIGHT_BIT: int = 4 # CanvasItem light mask layer 3 (isolated glow onto destroyed parts)
const PLASMA_EXPLOSION_SHADER_PATH := "res://shaders/plasma_nuke_explosion.gdshader"

static var _debris_textures: Array[Texture2D] = []
static var _smoke_sheet_tex: ImageTexture = null
static var _fire_smoke_sheet_tex: ImageTexture = null
static var _rising_smoke_sheet_tex: ImageTexture = null
static var _rising_fire_sheet_tex: ImageTexture = null
static var _chunk_flame_sheet_tex: ImageTexture = null
static var _fire_glow_light_tex: GradientTexture2D = null
static var _plasma_explosion_shader: Shader = null
static var _spark_pixel_tex: ImageTexture = null
static var _blast_light_tex: GradientTexture2D = null
static var _active_rising_particles: int = 0
static var _source_image_cache: Dictionary = {} # int(rid) -> { "bytes": PackedByteArray, "w": int, "h": int }


static func warm_up_assets() -> void:
	_ensure_debris_textures()
	_ensure_smoke_sheets()
	_ensure_plasma_explosion_assets()


static func warm_up_sprite(sprite: Sprite2D) -> void:
	if not is_instance_valid(sprite):
		return
	var src_tex: Texture2D = sprite.texture
	if src_tex is CanvasTexture:
		src_tex = (src_tex as CanvasTexture).diffuse_texture
	if src_tex != null:
		_get_cached_rgba_data(src_tex)


static func _get_cached_rgba_data(src_tex: Texture2D) -> Dictionary:
	var key: int = src_tex.get_rid().get_id()
	if _source_image_cache.has(key):
		return _source_image_cache[key]

	var full_img := src_tex.get_image()
	if full_img == null:
		return {}
	if full_img.is_compressed():
		full_img.decompress()
	if full_img.get_format() != Image.FORMAT_RGBA8:
		full_img.convert(Image.FORMAT_RGBA8)

	var entry := {
		"bytes": full_img.get_data(),
		"w": full_img.get_width(),
		"h": full_img.get_height(),
	}
	_source_image_cache[key] = entry
	return entry


static func spawn_wreckage(
	parent_node: Node,
	sprite: Sprite2D,
	world_pos: Vector2,
	world_rot: float,
	base_velocity: Vector2,
	chunk_count: int = 5,
	small_debris_count: int = 20
) -> ShipWreckage:
	var field := ShipWreckage.new()
	field.name = "ShipWreckage"
	field.z_index = -1
	parent_node.add_child(field)
	field.global_position = world_pos
	field._build_wreckage(sprite, world_rot, base_velocity, chunk_count, small_debris_count)
	return field


# Spawns an animated 6-frame Bayer-dithered pixel-cloud Sprite2D
static func spawn_dithered_smoke(
	parent_node: Node,
	world_pos: Vector2,
	drift_vel: Vector2,
	is_fire_puff: bool = false,
	puff_scale: float = 1.0
) -> void:
	_ensure_smoke_sheets()
	var puff := _DitheredCloudSprite.new()
	puff.texture = _fire_smoke_sheet_tex if is_fire_puff else _smoke_sheet_tex
	puff.hframes = 6
	puff.vframes = 1
	puff.frame = 0
	puff.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	puff.global_position = world_pos
	puff.vel = drift_vel
	puff.life = randf_range(0.36, 0.58) if is_fire_puff else randf_range(0.65, 1.20)
	puff.scale = Vector2.ONE * puff_scale
	puff.flip_h = randf() < 0.5
	puff.flip_v = randf() < 0.5
	# Snap rotation to 90-degree increments so pixels stay razor sharp
	puff.rotation = float(randi() % 4) * (PI * 0.5)
	puff.z_index = 9
	parent_node.add_child(puff)


# Spawns a crisp pixel-art Bayer-dithered fire or white/gray smoke particle rising upward (-Y).
# luminosity (< 1.0) & target_z_index (-1) match darkened destroyed parts so it reads as background fire.
static func spawn_rising_dither_particle(
	parent_node: Node,
	world_pos: Vector2,
	is_fire: bool = false,
	particle_scale: float = 1.0,
	base_drift: Vector2 = Vector2.ZERO,
	luminosity: float = 1.0,
	target_z_index: int = 9
) -> void:
	if parent_node == null or _active_rising_particles >= MAX_RISING_PARTICLES:
		return
	_ensure_smoke_sheets()
	var p := _RisingDitherParticle.new()
	p.texture = _rising_fire_sheet_tex if is_fire else _rising_smoke_sheet_tex
	p.hframes = 6
	p.vframes = 1
	p.frame = 0
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.global_position = world_pos
	p.scale = Vector2.ONE * particle_scale
	p.flip_h = randf() < 0.5
	var lum := clampf(luminosity, 0.25, 1.2)
	if is_fire:
		# Subtle warm shift when dimmed so background fire glows like distant embers rather than muddy gray
		p.modulate = Color(minf(lum * 1.08, 1.0), lum * 0.96, lum * 0.88, 0.92 if lum < 0.85 else 1.0)
	else:
		p.modulate = Color(lum, lum, minf(lum * 1.04, 1.0), 0.86 if lum < 0.85 else 0.96)
	p.rise_speed = randf_range(50.0, 86.0) if is_fire else randf_range(32.0, 62.0)
	p.drift_vel = Vector2(base_drift.x * 0.22 + randf_range(-12.0, 12.0), base_drift.y * 0.10)
	p.wave_amp = randf_range(8.0, 18.0) if is_fire else randf_range(10.0, 22.0)
	p.wave_freq = randf_range(6.5, 11.5) if is_fire else randf_range(3.2, 6.0)
	p.wave_phase = randf() * TAU
	p.life = randf_range(0.42, 0.72) if is_fire else randf_range(0.85, 1.45)
	p.z_index = target_z_index
	parent_node.add_child(p)


static func get_fire_glow_light_texture() -> GradientTexture2D:
	if _fire_glow_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.22, 0.52, 0.80, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.92, 0.72, 1.0),
			Color(1.0, 0.58, 0.22, 0.78),
			Color(0.76, 0.24, 0.08, 0.36),
			Color(0.26, 0.06, 0.03, 0.10),
			Color(0.0, 0.0, 0.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 128
		tex.height = 128
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_fire_glow_light_tex = tex
	return _fire_glow_light_tex


static func _ensure_plasma_explosion_assets() -> void:
	if _plasma_explosion_shader == null and ResourceLoader.exists(PLASMA_EXPLOSION_SHADER_PATH):
		_plasma_explosion_shader = load(PLASMA_EXPLOSION_SHADER_PATH) as Shader
	if _spark_pixel_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color.WHITE)
		_spark_pixel_tex = ImageTexture.create_from_image(img)
	if _blast_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.28, 0.68, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(1.0, 0.85, 0.45, 0.80),
			Color(0.95, 0.35, 0.08, 0.25),
			Color(0.0, 0.0, 0.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 128
		tex.height = 128
		_blast_light_tex = tex


## Spawns the full multi-stage Plasma Nuke pixel-art explosion animation (shockwave ring,
## boiling fireball, smoke billows, radial sparks, blinding light flash & nearby camera shake).
static func spawn_plasma_explosion(
	parent_node: Node,
	world_pos: Vector2,
	blast_radius: float = 96.0,
	duration: float = 0.78,
	spark_count: int = 28,
	light_energy: float = 4.6,
	shake_strength: float = 4.5,
	pixel_size: float = 2.0
) -> void:
	if parent_node == null or not is_instance_valid(parent_node):
		return
	_ensure_plasma_explosion_assets()

	var fx := _PlasmaExplosionNode.new()
	fx.name = "ShipPlasmaExplosionFX"
	fx.z_index = 18
	parent_node.add_child(fx)
	fx.global_position = world_pos
	fx.setup_explosion(
		blast_radius,
		duration,
		spark_count,
		light_energy,
		shake_strength,
		pixel_size,
		_plasma_explosion_shader,
		_spark_pixel_tex,
		_blast_light_tex
	)


func _build_wreckage(
	sprite: Sprite2D,
	world_rot: float,
	base_velocity: Vector2,
	chunk_count: int,
	small_debris_count: int
) -> void:
	_ensure_debris_textures()
	_ensure_smoke_sheets()

	# 1. Slice active strafe frame into silhouette-accurate darkened hull chunks
	if is_instance_valid(sprite):
		_spawn_silhouette_chunks(sprite, world_rot, base_velocity, chunk_count)

	# 2. Small mechanical debris (2x6 pipes, 8x8 curves, bent panels, chassis frames)
	for i in small_debris_count:
		var spr := Sprite2D.new()
		spr.texture = _debris_textures[randi() % _debris_textures.size()]
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.light_mask = 1 | DESTROYED_FIRE_LIGHT_BIT
		spr.rotation = randf() * TAU

		var angle := randf() * TAU
		spr.position = Vector2.RIGHT.rotated(angle) * randf_range(6.0, 42.0)
		add_child(spr)

		var blast_speed := randf_range(75.0, 210.0)
		_pieces.append({
			"node": spr,
			"vel": base_velocity * 0.45 + Vector2.RIGHT.rotated(angle) * blast_speed,
			"ang_vel": randf_range(-7.5, 7.5),
			"mass": randf_range(0.55, 1.0),
		})

	# 3. Ring of Bayer-dithered pixel-art cloud sprites billowing out from breakup
	var parent_world := get_parent()
	if parent_world != null:
		for i in 12:
			var ang := (float(i) / 12.0) * TAU + randf_range(-0.25, 0.25)
			var is_fire := i % 3 == 0
			var offset := Vector2.RIGHT.rotated(ang) * randf_range(8.0, 32.0)
			var puff_vel := base_velocity * 0.28 + Vector2.RIGHT.rotated(ang) * randf_range(35.0, 105.0)
			var sc := randf_range(1.0, 1.65)
			spawn_dithered_smoke(parent_world, global_position + offset, puff_vel, is_fire, sc)


func _spawn_silhouette_chunks(
	sprite: Sprite2D,
	world_rot: float,
	base_velocity: Vector2,
	chunk_count: int,
	min_chunk_pixels: int = 24
) -> void:
	var src_tex: Texture2D = sprite.texture
	if src_tex is CanvasTexture:
		src_tex = (src_tex as CanvasTexture).diffuse_texture
	if src_tex == null:
		return

	var cached := _get_cached_rgba_data(src_tex)
	if cached.is_empty():
		return

	var full_bytes: PackedByteArray = cached["bytes"]
	var full_w: int = int(cached["w"])
	var full_h: int = int(cached["h"])

	var hf: int = maxi(sprite.hframes, 1)
	var vf: int = maxi(sprite.vframes, 1)
	var fw: int = full_w / hf
	var fh: int = full_h / vf
	if fw <= 2 or fh <= 2:
		return

	var col_idx: int = sprite.frame % hf
	var row_idx: int = sprite.frame / hf
	var frame_x0: int = col_idx * fw
	var frame_y0: int = row_idx * fh

	# Large capital-ship sprites (>96 px) run Voronoi + BFS on a 2x2 coarse pixel grid:
	# 4x fewer cells & zero per-pixel array allocations -> eliminates shatter micro-lag!
	var grid_step: int = 2 if (fw > 96 or fh > 96) else 1
	var gw: int = (fw + grid_step - 1) / grid_step
	var gh: int = (fh + grid_step - 1) / grid_step
	var total_cells: int = gw * gh

	var grid_rgba := PackedByteArray()
	grid_rgba.resize(total_cells * 4)
	var opaque_cells := PackedInt32Array()

	# 1. Sample active frame into compact RGBA buffer + opaque cell index list
	if grid_step == 1:
		for gy in gh:
			var src_row: int = (frame_y0 + gy) * full_w + frame_x0
			var dst_row: int = gy * gw
			for gx in gw:
				var si: int = (src_row + gx) * 4
				var a: int = full_bytes[si + 3]
				if a >= 16:
					var cell_idx: int = dst_row + gx
					var di: int = cell_idx * 4
					grid_rgba[di] = full_bytes[si]
					grid_rgba[di + 1] = full_bytes[si + 1]
					grid_rgba[di + 2] = full_bytes[si + 2]
					grid_rgba[di + 3] = a
					opaque_cells.append(cell_idx)
	else:
		for gy in gh:
			var sy0: int = frame_y0 + gy * 2
			var sy1: int = mini(sy0 + 1, frame_y0 + fh - 1)
			var dst_row: int = gy * gw
			for gx in gw:
				var sx0: int = frame_x0 + gx * 2
				var sx1: int = mini(sx0 + 1, frame_x0 + fw - 1)
				# Pick first opaque pixel in the 2x2 block so exact palette colors stay crisp
				var pick_i: int = -1
				var i00: int = (sy0 * full_w + sx0) * 4
				if full_bytes[i00 + 3] >= 16:
					pick_i = i00
				else:
					var i10: int = (sy0 * full_w + sx1) * 4
					if full_bytes[i10 + 3] >= 16:
						pick_i = i10
					else:
						var i01: int = (sy1 * full_w + sx0) * 4
						if full_bytes[i01 + 3] >= 16:
							pick_i = i01
						else:
							var i11: int = (sy1 * full_w + sx1) * 4
							if full_bytes[i11 + 3] >= 16:
								pick_i = i11

				if pick_i != -1:
					var cell_idx: int = dst_row + gx
					var di: int = cell_idx * 4
					grid_rgba[di] = full_bytes[pick_i]
					grid_rgba[di + 1] = full_bytes[pick_i + 1]
					grid_rgba[di + 2] = full_bytes[pick_i + 2]
					grid_rgba[di + 3] = full_bytes[pick_i + 3]
					opaque_cells.append(cell_idx)

	var count: int = clampi(chunk_count, 2, 8)
	if opaque_cells.size() < count:
		return

	# 2. Pick Voronoi seeds on actual opaque cells (farthest-point spread)
	var centers := _pick_silhouette_seeds(opaque_cells, gw, count)
	var cx_arr := PackedFloat32Array()
	var cy_arr := PackedFloat32Array()
	cx_arr.resize(count)
	cy_arr.resize(count)
	for c in count:
		cx_arr[c] = centers[c].x
		cy_arr[c] = centers[c].y

	# 3. Euclidean Voronoi pass (flat arrays, zero allocations)
	var voronoi_id := PackedInt32Array()
	voronoi_id.resize(total_cells)
	voronoi_id.fill(-1)

	for cell_idx: int in opaque_cells:
		var px: float = float(cell_idx % gw)
		var py: float = float(cell_idx / gw)
		var best_c: int = 0
		var best_d2: float = INF
		for c in count:
			var dx: float = px - cx_arr[c]
			var dy: float = py - cy_arr[c]
			var d2: float = dx * dx + dy * dy
			if d2 < best_d2:
				best_d2 = d2
				best_c = c
		voronoi_id[cell_idx] = best_c

	# 4. Connected-component check (pre-allocated BFS queue, flat integer neighbors)
	var island_map := PackedInt32Array()
	island_map.resize(total_cells)
	island_map.fill(-1)

	var bfs_queue := PackedInt32Array()
	bfs_queue.resize(opaque_cells.size())
	var islands: Array[PackedInt32Array] = []
	var gw_minus_1: int = gw - 1
	var gh_minus_1: int = gh - 1

	for start_idx: int in opaque_cells:
		if island_map[start_idx] != -1:
			continue

		var cell_id: int = voronoi_id[start_idx]
		var new_island_id: int = islands.size()
		island_map[start_idx] = new_island_id
		bfs_queue[0] = start_idx
		var head: int = 0
		var tail: int = 1

		while head < tail:
			var curr: int = bfs_queue[head]
			head += 1
			var cx: int = curr % gw
			var cy: int = curr / gw

			# 4-way cardinal + 4-way diagonal neighbors with zero Vector2i allocations
			if cx > 0:
				var n_idx: int = curr - 1
				if island_map[n_idx] == -1 and voronoi_id[n_idx] == cell_id:
					island_map[n_idx] = new_island_id
					bfs_queue[tail] = n_idx
					tail += 1
			if cx < gw_minus_1:
				var n_idx: int = curr + 1
				if island_map[n_idx] == -1 and voronoi_id[n_idx] == cell_id:
					island_map[n_idx] = new_island_id
					bfs_queue[tail] = n_idx
					tail += 1
			if cy > 0:
				var up: int = curr - gw
				if island_map[up] == -1 and voronoi_id[up] == cell_id:
					island_map[up] = new_island_id
					bfs_queue[tail] = up
					tail += 1
				if cx > 0:
					var ul: int = up - 1
					if island_map[ul] == -1 and voronoi_id[ul] == cell_id:
						island_map[ul] = new_island_id
						bfs_queue[tail] = ul
						tail += 1
				if cx < gw_minus_1:
					var ur: int = up + 1
					if island_map[ur] == -1 and voronoi_id[ur] == cell_id:
						island_map[ur] = new_island_id
						bfs_queue[tail] = ur
						tail += 1
			if cy < gh_minus_1:
				var dn: int = curr + gw
				if island_map[dn] == -1 and voronoi_id[dn] == cell_id:
					island_map[dn] = new_island_id
					bfs_queue[tail] = dn
					tail += 1
				if cx > 0:
					var dl: int = dn - 1
					if island_map[dl] == -1 and voronoi_id[dl] == cell_id:
						island_map[dl] = new_island_id
						bfs_queue[tail] = dl
						tail += 1
				if cx < gw_minus_1:
					var dr: int = dn + 1
					if island_map[dr] == -1 and voronoi_id[dr] == cell_id:
						island_map[dr] = new_island_id
						bfs_queue[tail] = dr
						tail += 1

		islands.append(bfs_queue.slice(0, tail))

	# 5. Merge tiny disconnected slivers into the neighbor chunk they touch most
	var min_cells: int = maxi(4, min_chunk_pixels / (grid_step * grid_step))
	var order: Array[int] = []
	order.resize(islands.size())
	for i in islands.size():
		order[i] = i
	order.sort_custom(func(a: int, b: int) -> bool:
		return islands[a].size() < islands[b].size()
	)

	for id: int in order:
		var cells: PackedInt32Array = islands[id]
		if cells.is_empty() or cells.size() >= min_cells:
			continue

		var touch_counts: Dictionary = {}
		for c_idx: int in cells:
			var cx: int = c_idx % gw
			var cy: int = c_idx / gw
			var n_id: int
			if cx > 0:
				n_id = island_map[c_idx - 1]
				if n_id != -1 and n_id != id and not islands[n_id].is_empty():
					touch_counts[n_id] = int(touch_counts.get(n_id, 0)) + 1
			if cx < gw_minus_1:
				n_id = island_map[c_idx + 1]
				if n_id != -1 and n_id != id and not islands[n_id].is_empty():
					touch_counts[n_id] = int(touch_counts.get(n_id, 0)) + 1
			if cy > 0:
				n_id = island_map[c_idx - gw]
				if n_id != -1 and n_id != id and not islands[n_id].is_empty():
					touch_counts[n_id] = int(touch_counts.get(n_id, 0)) + 1
			if cy < gh_minus_1:
				n_id = island_map[c_idx + gw]
				if n_id != -1 and n_id != id and not islands[n_id].is_empty():
					touch_counts[n_id] = int(touch_counts.get(n_id, 0)) + 1

		var best_neighbor: int = -1
		var best_touches: int = -1
		for n_id_key in touch_counts.keys():
			var n_id: int = int(n_id_key)
			var touches: int = int(touch_counts[n_id])
			if touches > best_touches or (touches == best_touches and islands[n_id].size() > islands[best_neighbor].size()):
				best_touches = touches
				best_neighbor = n_id

		if best_neighbor != -1:
			islands[best_neighbor].append_array(cells)
			for c_idx: int in cells:
				island_map[c_idx] = best_neighbor
			islands[id] = PackedInt32Array()

	# 6. Build tightly-cropped Sprite2D chunks with charred fracture seams (inline seam check)
	var frame_half := Vector2(fw, fh) * 0.5
	var spr_scale := sprite.scale
	var chunk_scale := spr_scale * float(grid_step)
	var min_emit_cells: int = maxi(3, 6 / (grid_step * grid_step))
	var new_chunk_indices: Array[int] = []

	for id in islands.size():
		var cells: PackedInt32Array = islands[id]
		if cells.size() < min_emit_cells:
			continue

		var min_x: int = gw
		var max_x: int = 0
		var min_y: int = gh
		var max_y: int = 0
		for c_idx: int in cells:
			var px: int = c_idx % gw
			var py: int = c_idx / gw
			if px < min_x:
				min_x = px
			if px > max_x:
				max_x = px
			if py < min_y:
				min_y = py
			if py > max_y:
				max_y = py

		var bw: int = max_x - min_x + 1
		var bh: int = max_y - min_y + 1
		if bw < 2 or bh < 2:
			continue

		var chunk_bytes := PackedByteArray()
		chunk_bytes.resize(bw * bh * 4)

		for c_idx: int in cells:
			var px: int = c_idx % gw
			var py: int = c_idx / gw

			# Fast inline 4-neighbor seam check (zero Array allocations)
			var is_seam: bool = false
			if px > 0:
				var nb: int = island_map[c_idx - 1]
				if nb != -1 and nb != id:
					is_seam = true
			if not is_seam and px < gw_minus_1:
				var nb: int = island_map[c_idx + 1]
				if nb != -1 and nb != id:
					is_seam = true
			if not is_seam and py > 0:
				var nb: int = island_map[c_idx - gw]
				if nb != -1 and nb != id:
					is_seam = true
			if not is_seam and py < gh_minus_1:
				var nb: int = island_map[c_idx + gw]
				if nb != -1 and nb != id:
					is_seam = true

			var shade: float = 0.22 if is_seam else 0.42
			var src_i: int = c_idx * 4
			var dst_i: int = ((py - min_y) * bw + (px - min_x)) * 4
			chunk_bytes[dst_i] = int(float(grid_rgba[src_i]) * shade)
			chunk_bytes[dst_i + 1] = int(float(grid_rgba[src_i + 1]) * shade * 0.96)
			chunk_bytes[dst_i + 2] = int(float(grid_rgba[src_i + 2]) * shade * 0.94)
			chunk_bytes[dst_i + 3] = grid_rgba[src_i + 3]

		var cropped := Image.create_from_data(bw, bh, false, Image.FORMAT_RGBA8, chunk_bytes)
		var local_center := (Vector2(min_x, min_y) * float(grid_step) + Vector2(bw, bh) * (0.5 * float(grid_step)) - frame_half) * spr_scale
		var rotated_offset := local_center.rotated(world_rot)

		var chunk_spr := Sprite2D.new()
		chunk_spr.texture = ImageTexture.create_from_image(cropped)
		chunk_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chunk_spr.light_mask = 1 | DESTROYED_FIRE_LIGHT_BIT
		chunk_spr.scale = chunk_scale
		chunk_spr.position = rotated_offset
		chunk_spr.rotation = world_rot
		add_child(chunk_spr)

		var outward_dir := rotated_offset.normalized() if rotated_offset.length_squared() > 1.0 else Vector2.RIGHT.rotated(randf() * TAU)
		var equiv_pixels: float = float(cells.size() * grid_step * grid_step)
		var area_mass: float = clampf(equiv_pixels / 380.0, 0.75, 2.5)
		var chunk_radius: float = maxf(float(mini(bw, bh)) * float(grid_step) * 0.28, 4.0)
		new_chunk_indices.append(_pieces.size())
		_pieces.append({
			"node": chunk_spr,
			"vel": base_velocity * 0.55 + outward_dir * randf_range(45.0, 125.0),
			"ang_vel": randf_range(-3.6, 3.6) / sqrt(area_mass),
			"mass": area_mass,
			"hazard": "none",
			"emit_timer": randf_range(0.04, 0.16),
			"emit_radius": chunk_radius,
			"flame_node": null,
			"fire_light": null,
			"light_base_energy": 0.0,
			"light_phase": randf() * TAU,
			"flame_local_offset": Vector2.ZERO,
		})

	_assign_chunk_hazards(new_chunk_indices)


func _assign_chunk_hazards(chunk_indices: Array[int]) -> void:
	if chunk_indices.is_empty():
		return
	var shuffled: Array[int] = chunk_indices.duplicate()
	shuffled.shuffle()

	var total_chunks: int = shuffled.size()
	var target_active: int = clampi(int(round(float(total_chunks) * active_hazard_chunk_ratio)), mini(2, total_chunks), total_chunks)
	var target_burning: int = clampi(int(round(float(target_active) * burning_chunk_share)), 1 if target_active >= 1 else 0, target_active)

	for i in target_active:
		var p: Dictionary = _pieces[shuffled[i]]
		var chunk_spr: Sprite2D = p["node"]
		if not is_instance_valid(chunk_spr):
			continue

		var rad: float = float(p.get("emit_radius", 6.0))
		var local_off := Vector2(randf_range(-rad * 0.45, rad * 0.45), randf_range(-rad * 0.45, rad * 0.45))
		p["flame_local_offset"] = local_off

		if i < target_burning:
			p["hazard"] = "fire"
			p["emit_timer"] = randf_range(0.03, 0.10)
			var flame_pos := chunk_spr.position + local_off.rotated(chunk_spr.rotation)

			# Upright undulating pixel-art flame matched to destroyed-chunk background luminosity
			var flame := _ChunkFlameSprite.new()
			flame.texture = _chunk_flame_sheet_tex
			flame.hframes = 6
			flame.vframes = 1
			flame.frame = randi() % 6
			flame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			flame.offset = Vector2(0.0, -7.0)
			var f_scale: float = clampf(rad / 10.0, 0.85, 1.55)
			flame.scale = Vector2.ONE * f_scale
			var lum := clampf(background_fire_luminosity, 0.30, 1.0)
			flame.self_modulate = Color(minf(lum * 1.12, 1.0), lum * 0.96, lum * 0.88, 0.92)
			flame.z_index = 0
			flame.position = flame_pos
			add_child(flame)
			p["flame_node"] = flame

			# Warm flickering PointLight2D that casts glow onto this chunk & adjacent destroyed parts
			if chunk_fire_light_energy > 0.01:
				var glow := PointLight2D.new()
				glow.texture = get_fire_glow_light_texture()
				glow.color = Color(1.0, 0.46, 0.14, 1.0)
				glow.blend_mode = Light2D.BLEND_MODE_ADD
				glow.range_item_cull_mask = DESTROYED_FIRE_LIGHT_BIT
				glow.texture_scale = clampf(rad / 14.0, 0.65, 1.85)
				var base_e := chunk_fire_light_energy * randf_range(0.85, 1.15)
				glow.energy = base_e
				glow.position = flame_pos
				add_child(glow)
				p["fire_light"] = glow
				p["light_base_energy"] = base_e
		else:
			p["hazard"] = "smoke"
			p["emit_timer"] = randf_range(0.05, 0.14)


func _pick_silhouette_seeds(opaque_cells: PackedInt32Array, gw: int, count: int) -> Array[Vector2]:
	var seeds: Array[Vector2] = []
	var first_idx: int = opaque_cells[randi() % opaque_cells.size()]
	seeds.append(Vector2(float(first_idx % gw), float(first_idx / gw)))

	var step: int = maxi(1, opaque_cells.size() / 140)
	while seeds.size() < count:
		var best_pt: Vector2 = seeds[0]
		var best_score: float = -1.0
		for i in range(0, opaque_cells.size(), step):
			var c_idx: int = opaque_cells[i]
			var pt := Vector2(float(c_idx % gw), float(c_idx / gw))
			var min_d2: float = INF
			for s: Vector2 in seeds:
				min_d2 = minf(min_d2, pt.distance_squared_to(s))
			var score: float = min_d2 * randf_range(0.75, 1.25)
			if score > best_score:
				best_score = score
				best_pt = pt
		seeds.append(best_pt)
	return seeds


func _physics_process(delta: float) -> void:
	_age += delta
	var ships := _collect_active_ships()

	for p in _pieces:
		var node: Sprite2D = p["node"]
		if not is_instance_valid(node):
			continue

		var piece_world := node.global_position
		var vel: Vector2 = p["vel"]
		var ang_vel: float = p["ang_vel"]
		var inv_mass := 1.0 / float(p["mass"])

		for ship_info in ships:
			var ship_pos: Vector2 = ship_info["pos"]
			var ship_vel: Vector2 = ship_info["vel"]
			var ship_fwd: Vector2 = ship_info["fwd"]
			var ship_speed := ship_vel.length()

			var to_piece := piece_world - ship_pos
			var dist := to_piece.length()

			# 1. Hull wake push when flying through debris
			if dist < hull_push_radius and dist > 0.001:
				var falloff := 1.0 - (dist / hull_push_radius)
				var push_dir := to_piece / dist
				var speed_factor := clampf(ship_speed / 180.0, 0.35, 2.2)
				vel += (push_dir * hull_push_strength + ship_vel * 0.65) * falloff * speed_factor * inv_mass * delta
				ang_vel += signf(ship_fwd.cross(push_dir)) * 9.0 * falloff * inv_mass * delta

			# 2. Rear engine thrust wash cone
			var back_axis := -ship_fwd
			var along_back := to_piece.dot(back_axis)
			if along_back > 12.0 and along_back < thrust_cone_length and ship_speed > 25.0:
				var perp_vec := to_piece - back_axis * along_back
				var perp_dist := perp_vec.length()
				var cone_width := lerpf(18.0, thrust_cone_half_width, along_back / thrust_cone_length)
				if perp_dist < cone_width:
					var longitudinal_fade := 1.0 - (along_back / thrust_cone_length)
					var radial_fade := 1.0 - (perp_dist / cone_width)
					var thrust_scale := clampf(ship_speed / 240.0, 0.25, 1.8)
					var spray_dir := (back_axis + perp_vec.normalized() * 0.35).normalized()
					vel += spray_dir * thrust_push_strength * longitudinal_fade * radial_fade * thrust_scale * inv_mass * delta
					ang_vel += randf_range(-12.0, 12.0) * radial_fade * inv_mass * delta

		vel = vel.move_toward(Vector2.ZERO, vel.length() * linear_drag * delta)
		ang_vel = move_toward(ang_vel, 0.0, absf(ang_vel) * angular_drag * delta)

		node.position += vel * delta
		node.rotation += ang_vel * delta
		p["vel"] = vel
		p["ang_vel"] = ang_vel

		var fade_alpha := 1.0
		if debris_lifetime > 0.0 and _age > debris_lifetime * 0.78:
			fade_alpha = clampf(1.0 - (_age - debris_lifetime * 0.78) / (debris_lifetime * 0.22), 0.0, 1.0)
			node.modulate.a = fade_alpha

		# Drive post-destruction fire, flickering glow light & rising background dithered particles
		var hazard: String = String(p.get("hazard", "none"))
		if hazard != "none":
			var local_off: Vector2 = p.get("flame_local_offset", Vector2.ZERO)
			var fire_world_pos: Vector2 = node.global_position + local_off.rotated(node.rotation)
			var fire_heat_fade := 1.0
			if debris_lifetime > 0.0 and _age > debris_lifetime * 0.65:
				fire_heat_fade = clampf(1.0 - (_age - debris_lifetime * 0.65) / (debris_lifetime * 0.14), 0.0, 1.0)

			var flame_node = p.get("flame_node", null)
			if is_instance_valid(flame_node):
				var fs := flame_node as Sprite2D
				fs.global_position = fire_world_pos
				fs.global_rotation = 0.0 # Always lick straight screen-UP while chunk tumbles
				fs.modulate.a = fade_alpha * fire_heat_fade
				fs.visible = fire_heat_fade > 0.02

			var fire_light = p.get("fire_light", null)
			if is_instance_valid(fire_light):
				var fl := fire_light as PointLight2D
				fl.global_position = fire_world_pos
				var phase: float = float(p.get("light_phase", 0.0))
				var flick := 0.82 + 0.18 * sin(_age * 13.5 + phase) + 0.08 * sin(_age * 27.0 + phase * 1.7)
				var base_e: float = float(p.get("light_base_energy", chunk_fire_light_energy))
				fl.energy = base_e * flick * fade_alpha * fire_heat_fade
				fl.enabled = fl.energy > 0.02

			if fade_alpha > 0.25:
				var timer: float = float(p.get("emit_timer", 0.1)) - delta
				if timer <= 0.0:
					var world_parent := get_parent()
					var rad: float = float(p.get("emit_radius", 6.0))
					var jitter := Vector2(randf_range(-rad * 0.4, rad * 0.4), randf_range(-rad * 0.3, rad * 0.3))
					var p_scale: float = clampf(rad / 12.0, 0.80, 1.35)
					var bg_lum := background_fire_luminosity
					if hazard == "fire":
						if fire_heat_fade > 0.25 and randf() < 0.45:
							spawn_rising_dither_particle(world_parent, fire_world_pos + jitter * 0.5, true, p_scale, vel, bg_lum, -1)
						else:
							spawn_rising_dither_particle(world_parent, fire_world_pos + Vector2(0.0, -5.0) + jitter * 0.6, false, p_scale * 1.05, vel, bg_lum, -1)
						timer = randf_range(0.09, 0.18)
					else:
						spawn_rising_dither_particle(world_parent, fire_world_pos + jitter, false, p_scale * 1.1, vel, bg_lum * 0.94, -1)
						timer = randf_range(0.11, 0.22)
				p["emit_timer"] = timer

	if debris_lifetime > 0.0 and _age >= debris_lifetime:
		queue_free()


func _collect_active_ships() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var candidates: Array[Node] = []

	candidates.append_array(get_tree().get_nodes_in_group("player"))
	candidates.append_array(get_tree().get_nodes_in_group("enemies"))

	if candidates.is_empty():
		var root := get_tree().current_scene
		if root != null:
			var fallback := root.find_child("PlayerShip", true, false)
			if fallback != null:
				candidates.append(fallback)

	for node in candidates:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var n2d := node as Node2D
		var vel := Vector2.ZERO
		if n2d is CharacterBody2D:
			vel = (n2d as CharacterBody2D).velocity
		elif n2d is RigidBody2D:
			vel = (n2d as RigidBody2D).linear_velocity
		else:
			var id := n2d.get_instance_id()
			if _ship_prev_pos.has(id):
				vel = (n2d.global_position - _ship_prev_pos[id]) / maxf(get_physics_process_delta_time(), 0.001)
			_ship_prev_pos[id] = n2d.global_position

		result.append({
			"pos": n2d.global_position,
			"vel": vel,
			"fwd": -n2d.global_transform.y.normalized(),
		})
	return result


# ------------------------------------------------------------------------------
# PROCEDURAL 6-FRAME BAYER-DITHERED PIXEL CLOUD SPRITE SHEETS (24x24 per frame)
# ------------------------------------------------------------------------------
static func _ensure_smoke_sheets() -> void:
	if _smoke_sheet_tex == null:
		_smoke_sheet_tex = _build_dithered_cloud_sheet(false)
	if _fire_smoke_sheet_tex == null:
		_fire_smoke_sheet_tex = _build_dithered_cloud_sheet(true)
	if _rising_smoke_sheet_tex == null:
		_rising_smoke_sheet_tex = _build_rising_smoke_sheet()
	if _rising_fire_sheet_tex == null:
		_rising_fire_sheet_tex = _build_rising_fire_sheet()
	if _chunk_flame_sheet_tex == null:
		_chunk_flame_sheet_tex = _build_chunk_flame_sheet()


static func _bayer4_val(x: int, y: int) -> float:
	const M := [
		0, 8, 2, 10,
		12, 4, 14, 6,
		3, 11, 1, 9,
		15, 7, 13, 5,
	]
	return (float(M[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0


static func _build_dithered_cloud_sheet(is_fire: bool) -> ImageTexture:
	const FRAME_PX := 24
	const FRAMES := 6
	var img := Image.create(FRAME_PX * FRAMES, FRAME_PX, false, Image.FORMAT_RGBA8)

	# 4-lobe cloud offsets (normalized to frame radius)
	var lobe_dirs := [
		Vector2(-0.34, -0.22),
		Vector2(0.36, -0.18),
		Vector2(0.24, 0.34),
		Vector2(-0.30, 0.28),
	]
	var lobe_radii := [0.46, 0.44, 0.48, 0.42]

	# Palettes (crisp white -> light gray -> mid gray smoke)
	var smoke_hi := Color(0.90, 0.91, 0.95, 1.0)
	var smoke_mid := Color(0.60, 0.62, 0.68, 1.0)
	var smoke_dark := Color(0.30, 0.31, 0.37, 1.0)

	var fire_hi := Color(1.0, 0.90, 0.28, 1.0)
	var fire_mid := Color(1.0, 0.44, 0.08, 1.0)
	var fire_dark := Color(0.64, 0.14, 0.08, 1.0)

	for f in FRAMES:
		var t := float(f) / float(FRAMES - 1) # 0.0 -> 1.0
		var base_r := lerpf(5.2, 10.6, pow(t, 0.65))
		var hollow_r := lerpf(0.0, base_r * 0.88, clampf((t - 0.32) / 0.68, 0.0, 1.0))
		var hollow_center := Vector2(1.8, 1.6) * t
		var dissolve_cut := clampf((t - 0.42) / 0.58, 0.0, 0.86)

		for py in FRAME_PX:
			for px in FRAME_PX:
				var rel := Vector2(float(px) + 0.5 - FRAME_PX * 0.5, float(py) + 0.5 - FRAME_PX * 0.5)

				# Multi-lobe puffy cloud SDF
				var sdf := rel.length() - base_r * 0.68
				for l in lobe_dirs.size():
					var l_pos: Vector2 = lobe_dirs[l] * base_r * lerpf(0.75, 1.12, t)
					var l_r: float = base_r * lobe_radii[l]
					sdf = minf(sdf, (rel - l_pos).length() - l_r)

				if sdf > 0.0:
					continue

				# Hollow out cloud curl on later frames
				if hollow_r > 0.2:
					var h_dist := (rel - hollow_center).length() - hollow_r
					if h_dist < 0.0:
						continue

				var bayer := _bayer4_val(px, py)

				# Bayer-dithered soft outer rim & late-frame pixel erosion
				var edge_softness := clampf(-sdf / 2.2, 0.0, 1.0)
				if bayer > edge_softness * (1.0 - dissolve_cut * 0.85):
					continue
				if t > 0.55 and bayer < dissolve_cut:
					continue

				# Directional cel-shading with Bayer dither between color bands
				var lit := clampf(-sdf / maxf(base_r * 0.5, 1.0), 0.0, 1.0) \
					+ rel.normalized().dot(Vector2(-0.55, -0.65)) * 0.35 \
					+ (bayer - 0.5) * 0.32

				var col: Color
				if is_fire and f <= 2:
					if lit > 0.68 and f == 0:
						col = fire_hi
					elif lit > 0.42 and f <= 1:
						col = fire_mid
					elif lit > 0.22:
						col = fire_dark
					else:
						col = smoke_dark
				else:
					if lit > 0.58 and f <= 2:
						col = smoke_hi
					elif lit > 0.30:
						col = smoke_mid
					else:
						col = smoke_dark

				img.set_pixel(f * FRAME_PX + px, py, col)

	return ImageTexture.create_from_image(img)


static func _ensure_debris_textures() -> void:
	if not _debris_textures.is_empty():
		return

	var dark := Color(0.16, 0.17, 0.19, 1.0)
	var mid := Color(0.32, 0.34, 0.37, 1.0)
	var light := Color(0.56, 0.59, 0.62, 1.0)
	var scorch := Color(0.11, 0.10, 0.11, 1.0)
	var rust := Color(0.42, 0.24, 0.14, 1.0)

	# 1. 2x6 px pipe
	var pipe := Image.create(2, 6, false, Image.FORMAT_RGBA8)
	for y in 6:
		pipe.set_pixel(0, y, light if y % 2 == 0 else mid)
		pipe.set_pixel(1, y, dark)
	pipe.set_pixel(0, 0, scorch)
	pipe.set_pixel(1, 5, scorch)
	_debris_textures.append(ImageTexture.create_from_image(pipe))

	# 2. 8x8 px curved pipe / hull arc
	var curve := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	_paint_ascii(curve, [
		"....###.",
		"..##..#.",
		".#..#...",
		".#.#....",
		"#..#....",
		"#.#.....",
		"#.#.....",
		".#......",
	], mid, light, dark)
	_debris_textures.append(ImageTexture.create_from_image(curve))

	# 3. 9x6 px distorted metal panel
	var panel := Image.create(9, 6, false, Image.FORMAT_RGBA8)
	_paint_ascii(panel, [
		".#####...",
		"###*###..",
		"##...###.",
		".####*###",
		"..######.",
		"...###...",
	], mid, light, scorch, rust)
	_debris_textures.append(ImageTexture.create_from_image(panel))

	# 4. 10x10 px hull chassis frame
	var frame := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	_paint_ascii(frame, [
		"########..",
		"#..#...#..",
		"#.#....#..",
		"##.....#..",
		"#......###",
		"#..##....#",
		"#.#..#...#",
		"##....#..#",
		"##########",
		"....##....",
	], dark, mid, scorch, rust)
	_debris_textures.append(ImageTexture.create_from_image(frame))

	# 5. 6x5 px bent armor shard
	var shard := Image.create(6, 5, false, Image.FORMAT_RGBA8)
	_paint_ascii(shard, [
		"..###.",
		".##*#.",
		"####..",
		"###...",
		".#....",
	], mid, light, dark, rust)
	_debris_textures.append(ImageTexture.create_from_image(shard))


static func _paint_ascii(
	img: Image,
	rows: Array,
	base_c: Color,
	hi_c: Color,
	edge_c: Color,
	accent_c: Color = Color(0.42, 0.24, 0.14, 1.0)
) -> void:
	for y in rows.size():
		var line: String = rows[y]
		for x in line.length():
			var ch := line[x]
			if ch == "#":
				if y == 0 or x == 0:
					img.set_pixel(x, y, hi_c)
				elif y == rows.size() - 1 or x == line.length() - 1:
					img.set_pixel(x, y, edge_c)
				else:
					img.set_pixel(x, y, base_c)
			elif ch == "*":
				img.set_pixel(x, y, accent_c)


class _DitheredCloudSprite extends Sprite2D:
	var vel: Vector2 = Vector2.ZERO
	var life: float = 0.85
	var _age: float = 0.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
			return

		position += vel * delta
		vel = vel.move_toward(Vector2.ZERO, vel.length() * 1.45 * delta)

		var t := clampf(_age / life, 0.0, 0.999)
		frame = clampi(int(t * float(hframes)), 0, hframes - 1)


static func _build_rising_smoke_sheet() -> ImageTexture:
	const FRAME_PX := 14
	const FRAMES := 6
	var img := Image.create(FRAME_PX * FRAMES, FRAME_PX, false, Image.FORMAT_RGBA8)

	var col_white := Color(0.93, 0.94, 0.97, 1.0)
	var col_light := Color(0.70, 0.72, 0.78, 1.0)
	var col_mid := Color(0.42, 0.44, 0.50, 1.0)
	var col_dark := Color(0.24, 0.25, 0.30, 1.0)

	var lobes := [
		Vector2(-0.28, -0.20),
		Vector2(0.30, -0.14),
		Vector2(0.06, 0.26),
	]

	for f in FRAMES:
		var t := float(f) / float(FRAMES - 1)
		var base_r := lerpf(3.0, 5.8, pow(t, 0.6))
		var hollow_r := lerpf(0.0, base_r * 0.72, clampf((t - 0.38) / 0.62, 0.0, 1.0))
		var dissolve := clampf((t - 0.35) / 0.65, 0.0, 0.88)

		for py in FRAME_PX:
			for px in FRAME_PX:
				var rel := Vector2(float(px) + 0.5 - FRAME_PX * 0.5, float(py) + 0.5 - FRAME_PX * 0.5)
				var sdf := rel.length() - base_r * 0.70
				for l_vec: Vector2 in lobes:
					var lp := l_vec * base_r * lerpf(0.75, 1.08, t)
					sdf = minf(sdf, (rel - lp).length() - base_r * 0.48)
				if sdf > 0.0:
					continue

				if hollow_r > 0.3 and (rel - Vector2(0.8, 1.0) * t).length() < hollow_r:
					continue

				var bayer := _bayer4_val(px + f, py)
				var edge_soft := clampf(-sdf / 1.8, 0.0, 1.0)
				if bayer > edge_soft * (1.0 - dissolve * 0.82):
					continue
				if t > 0.50 and bayer < dissolve * 0.92:
					continue

				var lit := clampf(-sdf / maxf(base_r * 0.5, 1.0), 0.0, 1.0) \
					+ rel.normalized().dot(Vector2(-0.45, -0.75)) * 0.34 \
					+ (bayer - 0.5) * 0.30
				var col: Color
				if lit > 0.62 and f <= 3:
					col = col_white
				elif lit > 0.36:
					col = col_light
				elif lit > 0.16:
					col = col_mid
				else:
					col = col_dark
				img.set_pixel(f * FRAME_PX + px, py, col)

	return ImageTexture.create_from_image(img)


static func _build_rising_fire_sheet() -> ImageTexture:
	const FW := 12
	const FH := 14
	const FRAMES := 6
	var img := Image.create(FW * FRAMES, FH, false, Image.FORMAT_RGBA8)

	var col_flash := Color(1.0, 0.98, 0.84, 1.0)
	var col_yellow := Color(1.0, 0.84, 0.20, 1.0)
	var col_orange := Color(1.0, 0.42, 0.06, 1.0)
	var col_red := Color(0.76, 0.14, 0.08, 1.0)
	var col_smoke_w := Color(0.88, 0.90, 0.94, 1.0)
	var col_smoke_g := Color(0.56, 0.58, 0.64, 1.0)

	for f in FRAMES:
		var t := float(f) / float(FRAMES - 1)
		var sway_phase := t * TAU
		for py in FH:
			# yn: 0 at bottom, 1 at top
			var yn := 1.0 - (float(py) + 0.5) / float(FH)
			var cx := float(FW) * 0.5 + sin(yn * 4.2 - sway_phase) * (1.4 + t * 0.8)
			var half_w := lerpf(3.4, 0.6, pow(yn, 0.75)) * lerpf(1.0, 0.55, t)
			for px in FW:
				var dx := absf((float(px) + 0.5) - cx)
				if dx > half_w + 0.6 or yn > lerpf(0.95, 0.75, t) or yn < lerpf(0.08, 0.28, t):
					continue
				var rn := dx / maxf(half_w, 0.5)
				var bayer := _bayer4_val(px + f * 2, py)
				var keep := clampf((1.15 - rn) * (1.05 - t * 0.75), 0.0, 1.0)
				if bayer > keep:
					continue

				var col: Color
				if f <= 1:
					col = col_flash if (rn < 0.35 and yn < 0.55) else (col_yellow if rn < 0.72 else col_orange)
				elif f <= 3:
					col = col_yellow if (rn < 0.30 and yn < 0.50) else (col_orange if rn < 0.70 else col_red)
				else:
					# Final frames cool into rising white/gray dithered smoke wisps
					col = col_smoke_w if (bayer < 0.52) else col_smoke_g
				img.set_pixel(f * FW + px, py, col)

	return ImageTexture.create_from_image(img)


static func _build_chunk_flame_sheet() -> ImageTexture:
	const FW := 16
	const FH := 22
	const FRAMES := 6
	var img := Image.create(FW * FRAMES, FH, false, Image.FORMAT_RGBA8)

	var col_flash := Color(1.0, 0.98, 0.86, 1.0)
	var col_yellow := Color(1.0, 0.84, 0.20, 1.0)
	var col_orange := Color(1.0, 0.42, 0.06, 1.0)
	var col_red := Color(0.76, 0.14, 0.08, 1.0)
	var col_smoke_w := Color(0.92, 0.93, 0.96, 1.0)
	var col_smoke_g := Color(0.64, 0.66, 0.72, 1.0)

	for f in FRAMES:
		var phase := (float(f) / float(FRAMES)) * TAU
		for py in FH:
			# yn: 0 at base (bottom), 1 at top tip
			var yn := 1.0 - (float(py) + 0.5) / float(FH)
			var sway := sin(yn * 5.2 - phase) * (2.2 * pow(yn, 0.85)) + sin(yn * 9.0 - phase * 2.0) * (0.75 * yn)
			var cx := float(FW) * 0.5 + sway

			for px in FW:
				var x := float(px) + 0.5
				var bayer := _bayer4_val(px, py + f)
				var col := Color(0.0, 0.0, 0.0, 0.0)

				# Soft dithered warm ember aura around the flame base (hugs broken metal edge)
				if yn >= 0.0 and yn <= 0.42:
					var g_dx := (x - cx) * 0.82
					var g_dy := (yn - 0.14) * float(FH)
					var g_dist := sqrt(g_dx * g_dx + g_dy * g_dy)
					if g_dist < 6.8:
						var g_keep := pow(1.0 - g_dist / 6.8, 1.5) * 0.65
						if bayer < g_keep:
							col = Color(0.72, 0.22, 0.06, 0.72)

				# Upper white/gray undulating smoke wisp (yn = 0.52 .. 0.98)
				if yn >= 0.48 and yn <= 0.98:
					var sn := (yn - 0.48) / 0.50
					var sw := lerpf(3.2, 4.8, sn) * (1.0 - sn * 0.38)
					var s_dist := absf(x - (cx + sin(yn * 3.0 - phase) * 0.9)) / maxf(sw, 0.5)
					if s_dist < 1.05:
						var s_keep := (1.05 - s_dist) * (1.0 - sn * 0.78) * 1.15
						if bayer < s_keep:
							col = col_smoke_w if (x < cx + 0.5 and bayer < 0.62) else col_smoke_g

				# Main undulating pixel-art flame tongue (yn = 0.04 .. 0.68)
				if yn >= 0.04 and yn <= 0.68:
					var fn := (yn - 0.04) / 0.64
					var fw_prof := lerpf(3.2, 4.6, fn / 0.22) if fn < 0.22 else 4.6 * pow(maxf(1.0 - (fn - 0.22) / 0.78, 0.0001), 0.75)
					var d_main := absf(x - cx) / maxf(fw_prof, 0.4)
					# Secondary licking side-tongue
					var sub_cx := cx + 2.4 * cos(phase + 0.8)
					var d_sub := absf(x - sub_cx) / maxf(2.2 * (1.0 - fn), 0.35) if fn < 0.78 else 9.0
					var dn := minf(d_main, d_sub)
					if dn < 1.08:
						var f_keep := clampf((1.08 - dn) * 2.1 * (1.15 - fn * 0.5), 0.0, 1.0)
						if bayer < f_keep or dn < 0.62:
							var heat := (1.0 - dn * 0.75) * (1.10 - fn * 0.72) + (bayer - 0.5) * 0.20
							if heat > 0.78 and fn < 0.42:
								col = col_flash
							elif heat > 0.52:
								col = col_yellow
							elif heat > 0.28:
								col = col_orange
							else:
								col = col_red

				if col.a > 0.01:
					img.set_pixel(f * FW + px, py, col)

	return ImageTexture.create_from_image(img)


class _RisingDitherParticle extends Sprite2D:
	var rise_speed: float = 48.0
	var drift_vel: Vector2 = Vector2.ZERO
	var wave_amp: float = 12.0
	var wave_freq: float = 5.0
	var wave_phase: float = 0.0
	var life: float = 1.0
	var _age: float = 0.0

	func _enter_tree() -> void:
		ShipWreckage._active_rising_particles += 1

	func _exit_tree() -> void:
		ShipWreckage._active_rising_particles = maxi(ShipWreckage._active_rising_particles - 1, 0)

	func _process(delta: float) -> void:
		_age += delta
		if _age >= life:
			queue_free()
			return

		var sway_x := cos(_age * wave_freq + wave_phase) * wave_amp
		global_position.x += (drift_vel.x + sway_x) * delta
		global_position.y += (-rise_speed + drift_vel.y) * delta
		drift_vel = drift_vel.move_toward(Vector2.ZERO, drift_vel.length() * 2.2 * delta)
		global_rotation = 0.0

		var t := clampf(_age / life, 0.0, 0.999)
		frame = clampi(int(t * float(hframes)), 0, hframes - 1)


class _ChunkFlameSprite extends Sprite2D:
	var fps: float = 12.0
	var _accum: float = 0.0

	func _process(delta: float) -> void:
		_accum += delta * fps
		if _accum >= 1.0:
			var steps := int(_accum)
			_accum -= float(steps)
			frame = (frame + steps) % maxi(hframes, 1)
class _PlasmaExplosionNode extends Node2D:
	var _exp_rect: ColorRect = null
	var _exp_mat: ShaderMaterial = null
	var _light: PointLight2D = null
	var _duration: float = 0.78
	var _light_duration: float = 0.68
	var _light_scale_duration: float = 0.58
	var _total_life: float = 0.86
	var _start_energy: float = 4.6
	var _start_scale: float = 2.6
	var _end_scale: float = 4.2
	var _age: float = 0.0

	func setup_explosion(
		blast_radius: float,
		duration: float,
		spark_count: int,
		light_energy: float,
		shake_strength: float,
		pixel_size: float,
		shader_res: Shader,
		spark_tex: Texture2D,
		light_tex: Texture2D
	) -> void:
		var eff_radius: float = clampf(blast_radius, 60.0, 240.0)
		_duration = maxf(duration, 0.25)
		_light_duration = _duration * 0.88
		_light_scale_duration = _duration * 0.75
		var radius_ratio: float = clampf(eff_radius / 155.0, 0.45, 1.35)
		var spark_life: float = clampf(0.72 * radius_ratio, 0.45, 0.85)
		_total_life = maxf(_duration, spark_life + 0.08)
		_start_energy = light_energy
		_start_scale = 3.8 * radius_ratio
		_end_scale = 5.8 * radius_ratio

		# 1. Multi-stage Plasma Nuke shader ColorRect
		var canvas_px: float = maxf(ceilf(eff_radius * 2.45), 160.0)
		_exp_rect = ColorRect.new()
		_exp_rect.name = "PlasmaExplosionRect"
		_exp_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_exp_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_exp_rect.size = Vector2(canvas_px, canvas_px)
		_exp_rect.position = -Vector2(canvas_px, canvas_px) * 0.5
		if shader_res != null:
			_exp_mat = ShaderMaterial.new()
			_exp_mat.shader = shader_res
			_exp_mat.set_shader_parameter(&"canvas_pixels", canvas_px)
			_exp_mat.set_shader_parameter(&"pixel_size", maxf(pixel_size, 1.0))
			_exp_mat.set_shader_parameter(&"blast_radius_px", eff_radius)
			_exp_mat.set_shader_parameter(&"progress", 0.0)
			_exp_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
			_exp_rect.material = _exp_mat
		add_child(_exp_rect)

		# 2. Radial burst pixel sparks matching PlasmaNukeProjectile
		if spark_count > 0:
			var burst := CPUParticles2D.new()
			burst.name = "BlastSparks"
			burst.z_index = 1
			burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			burst.texture = spark_tex
			burst.one_shot = true
			burst.explosiveness = 0.92
			burst.amount = spark_count
			burst.lifetime = spark_life
			burst.spread = 180.0
			burst.gravity = Vector2.ZERO
			burst.initial_velocity_min = 95.0 * radius_ratio
			burst.initial_velocity_max = 320.0 * radius_ratio
			burst.damping_min = 140.0
			burst.damping_max = 260.0
			burst.scale_amount_min = 1.5
			burst.scale_amount_max = 3.0
			var b_ramp := Gradient.new()
			b_ramp.offsets = PackedFloat32Array([0.0, 0.30, 0.70, 1.0])
			b_ramp.colors = PackedColorArray([
				Color(1.0, 0.99, 0.85, 1.0),
				Color(1.0, 0.78, 0.20, 1.0),
				Color(0.95, 0.30, 0.06, 0.80),
				Color(0.25, 0.10, 0.10, 0.0),
			])
			burst.color_ramp = b_ramp
			burst.emitting = true
			add_child(burst)

		# 3. Blinding warm PointLight2D flash
		if _start_energy > 0.01 and light_tex != null:
			_light = PointLight2D.new()
			_light.name = "BlastFlashLight"
			_light.texture = light_tex
			_light.color = Color(1.0, 0.76, 0.30, 1.0)
			_light.energy = _start_energy
			_light.texture_scale = _start_scale
			_light.blend_mode = Light2D.BLEND_MODE_ADD
			_light.range_item_cull_mask = 3
			add_child(_light)

		# 4. Subtle distance-scaled camera shake on player if nearby
		if shake_strength > 0.01 and get_tree() != null:
			var player_node: Node = get_tree().get_first_node_in_group(&"player")
			if player_node != null and is_instance_valid(player_node) and player_node is Node2D and player_node.has_method(&"add_camera_shake"):
				var dist: float = (player_node as Node2D).global_position.distance_to(global_position)
				if dist < 1200.0:
					var falloff: float = clampf(1.0 - dist / 1200.0, 0.18, 1.0)
					player_node.call(&"add_camera_shake", shake_strength * falloff)

	func _process(delta: float) -> void:
		_age += delta
		var t_shader: float = clampf(_age / _duration, 0.0, 1.0)
		if _exp_mat != null:
			_exp_mat.set_shader_parameter(&"progress", t_shader)
		if _exp_rect != null and _age >= _duration:
			_exp_rect.visible = false

		if _light != null and is_instance_valid(_light):
			var t_e: float = clampf(_age / maxf(_light_duration, 0.01), 0.0, 1.0)
			var decay: float = pow(2.0, -10.0 * t_e) if t_e < 1.0 else 0.0
			_light.energy = _start_energy * decay
			var t_s: float = clampf(_age / maxf(_light_scale_duration, 0.01), 0.0, 1.0)
			var quad_out: float = 1.0 - (1.0 - t_s) * (1.0 - t_s)
			_light.texture_scale = lerpf(_start_scale, _end_scale, quad_out)

		if _age >= _total_life:
			queue_free()
