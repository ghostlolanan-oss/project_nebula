class_name ShipWreckage
extends Node2D

@export var debris_lifetime: float = 32.0 # Set to 0.0 to keep wreckage indefinitely
@export var linear_drag: float = 0.85
@export var angular_drag: float = 1.1

@export_group("Engine Thrust Wake Interaction")
@export var hull_push_radius: float = 68.0
@export var hull_push_strength: float = 260.0
@export var thrust_cone_length: float = 165.0
@export var thrust_cone_half_width: float = 52.0
@export var thrust_push_strength: float = 540.0

var _pieces: Array[Dictionary] = []
var _age: float = 0.0
var _ship_prev_pos: Dictionary = {}

static var _debris_textures: Array[Texture2D] = []
static var _smoke_sheet_tex: ImageTexture = null
static var _fire_smoke_sheet_tex: ImageTexture = null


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
	field.z_index = 4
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

	var full_img := src_tex.get_image()
	if full_img == null:
		return
	if full_img.is_compressed():
		full_img.decompress()
	if full_img.get_format() != Image.FORMAT_RGBA8:
		full_img.convert(Image.FORMAT_RGBA8)

	var hf: int = maxi(sprite.hframes, 1)
	var vf: int = maxi(sprite.vframes, 1)
	var fw: int = full_img.get_width() / hf
	var fh: int = full_img.get_height() / vf
	var col_idx: int = sprite.frame % hf
	var row_idx: int = sprite.frame / hf

	var frame_img := full_img.get_region(Rect2i(col_idx * fw, row_idx * fh, fw, fh))
	var used := frame_img.get_used_rect()
	if used.size.x <= 2 or used.size.y <= 2:
		return

	var src_bytes := frame_img.get_data()

	# 1. Collect all opaque silhouette pixels
	var opaque_pixels := PackedInt32Array()
	for y in range(used.position.y, used.position.y + used.size.y):
		var row_base: int = y * fw
		for x in range(used.position.x, used.position.x + used.size.x):
			var p_idx: int = row_base + x
			if src_bytes[p_idx * 4 + 3] >= 16:
				opaque_pixels.append(p_idx)

	var count: int = clampi(chunk_count, 2, 8)
	if opaque_pixels.size() < count:
		return

	# 2. Pick Voronoi seeds on actual opaque pixels (farthest-point spread)
	var centers := _pick_silhouette_seeds(opaque_pixels, fw, count)

	# 3. Euclidean Voronoi pass (creates crisp polygonal fracture planes)
	var total_px: int = fw * fh
	var voronoi_id := PackedInt32Array()
	voronoi_id.resize(total_px)
	voronoi_id.fill(-1)

	for p_idx: int in opaque_pixels:
		var px: float = float(p_idx % fw)
		var py: float = float(p_idx / fw)
		var best_c: int = 0
		var best_d2: float = INF
		for c in count:
			var dx: float = px - centers[c].x
			var dy: float = py - centers[c].y
			var d2: float = dx * dx + dy * dy
			if d2 < best_d2:
				best_d2 = d2
				best_c = c
		voronoi_id[p_idx] = best_c

	# 4. Post-Voronoi Connected-Component Check (8-way flood-fill)
	# Guarantees every chunk is ONE physically connected silhouette polygon
	var island_map := PackedInt32Array()
	island_map.resize(total_px)
	island_map.fill(-1)

	var islands: Array[PackedInt32Array] = []
	var dirs_8: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]

	for start_idx: int in opaque_pixels:
		if island_map[start_idx] != -1:
			continue

		var cell_id: int = voronoi_id[start_idx]
		var new_island_id: int = islands.size()
		var queue := PackedInt32Array([start_idx])
		island_map[start_idx] = new_island_id

		var head: int = 0
		while head < queue.size():
			var curr: int = queue[head]
			head += 1
			var cx: int = curr % fw
			var cy: int = curr / fw

			for d: Vector2i in dirs_8:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or nx >= fw or ny < 0 or ny >= fh:
					continue
				var n_idx: int = ny * fw + nx
				if island_map[n_idx] == -1 and voronoi_id[n_idx] == cell_id:
					island_map[n_idx] = new_island_id
					queue.append(n_idx)

		islands.append(queue)

	# 5. Merge tiny disconnected slivers into the chunk they physically touch
	var order: Array[int] = []
	order.resize(islands.size())
	for i in islands.size():
		order[i] = i
	order.sort_custom(func(a: int, b: int) -> bool:
		return islands[a].size() < islands[b].size()
	)

	for id: int in order:
		var pixels: PackedInt32Array = islands[id]
		if pixels.is_empty() or pixels.size() >= min_chunk_pixels:
			continue

		var touch_counts: Dictionary = {}
		for p_idx: int in pixels:
			var cx: int = p_idx % fw
			var cy: int = p_idx / fw
			for d: Vector2i in dirs_8:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or nx >= fw or ny < 0 or ny >= fh:
					continue
				var n_id: int = island_map[ny * fw + nx]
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
			islands[best_neighbor].append_array(pixels)
			for p_idx: int in pixels:
				island_map[p_idx] = best_neighbor
			islands[id] = PackedInt32Array()

	# 6. Build tightly-cropped Sprite2D chunks with charred fracture seams
	var frame_half := Vector2(fw, fh) * 0.5
	var spr_scale := sprite.scale

	for id in islands.size():
		var pixels: PackedInt32Array = islands[id]
		if pixels.size() < 6:
			continue

		var min_x: int = fw
		var max_x: int = 0
		var min_y: int = fh
		var max_y: int = 0
		for p_idx: int in pixels:
			var px: int = p_idx % fw
			var py: int = p_idx / fw
			min_x = mini(min_x, px)
			max_x = maxi(max_x, px)
			min_y = mini(min_y, py)
			max_y = maxi(max_y, py)

		var bw: int = max_x - min_x + 1
		var bh: int = max_y - min_y + 1
		if bw < 2 or bh < 2:
			continue

		var chunk_bytes := PackedByteArray()
		chunk_bytes.resize(bw * bh * 4)

		for p_idx: int in pixels:
			var px: int = p_idx % fw
			var py: int = p_idx / fw
			var is_seam: bool = _is_fracture_seam(px, py, id, fw, fh, island_map)
			var shade: float = 0.22 if is_seam else 0.42

			var src_i: int = p_idx * 4
			var dst_i: int = ((py - min_y) * bw + (px - min_x)) * 4
			chunk_bytes[dst_i] = int(float(src_bytes[src_i]) * shade)
			chunk_bytes[dst_i + 1] = int(float(src_bytes[src_i + 1]) * shade * 0.96)
			chunk_bytes[dst_i + 2] = int(float(src_bytes[src_i + 2]) * shade * 0.94)
			chunk_bytes[dst_i + 3] = src_bytes[src_i + 3]

		var cropped := Image.create_from_data(bw, bh, false, Image.FORMAT_RGBA8, chunk_bytes)
		var local_center := (Vector2(min_x, min_y) + Vector2(bw, bh) * 0.5 - frame_half) * spr_scale
		var rotated_offset := local_center.rotated(world_rot)

		var chunk_spr := Sprite2D.new()
		chunk_spr.texture = ImageTexture.create_from_image(cropped)
		chunk_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chunk_spr.scale = spr_scale
		chunk_spr.position = rotated_offset
		chunk_spr.rotation = world_rot
		add_child(chunk_spr)

		var outward_dir := rotated_offset.normalized() if rotated_offset.length_squared() > 1.0 else Vector2.RIGHT.rotated(randf() * TAU)
		var area_mass: float = clampf(float(pixels.size()) / 380.0, 0.75, 2.5)
		_pieces.append({
			"node": chunk_spr,
			"vel": base_velocity * 0.55 + outward_dir * randf_range(45.0, 125.0),
			"ang_vel": randf_range(-3.6, 3.6) / sqrt(area_mass),
			"mass": area_mass,
		})


func _pick_silhouette_seeds(opaque_pixels: PackedInt32Array, fw: int, count: int) -> Array[Vector2]:
	var seeds: Array[Vector2] = []
	var first_idx: int = opaque_pixels[randi() % opaque_pixels.size()]
	seeds.append(Vector2(float(first_idx % fw), float(first_idx / fw)))

	var step: int = maxi(1, opaque_pixels.size() / 160)
	while seeds.size() < count:
		var best_pt: Vector2 = seeds[0]
		var best_score: float = -1.0
		for i in range(0, opaque_pixels.size(), step):
			var p_idx: int = opaque_pixels[i]
			var pt := Vector2(float(p_idx % fw), float(p_idx / fw))
			var min_d2: float = INF
			for s: Vector2 in seeds:
				min_d2 = minf(min_d2, pt.distance_squared_to(s))
			var score: float = min_d2 * randf_range(0.75, 1.25)
			if score > best_score:
				best_score = score
				best_pt = pt
		seeds.append(best_pt)
	return seeds


func _is_fracture_seam(px: int, py: int, my_id: int, fw: int, fh: int, island_map: PackedInt32Array) -> bool:
	var seam_offsets: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2),
	]
	for off: Vector2i in seam_offsets:
		var nx: int = px + off.x
		var ny: int = py + off.y
		if nx < 0 or nx >= fw or ny < 0 or ny >= fh:
			continue
		var n_id: int = island_map[ny * fw + nx]
		if n_id != -1 and n_id != my_id:
			return true
	return false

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

		if debris_lifetime > 0.0 and _age > debris_lifetime * 0.78:
			var fade := clampf(1.0 - (_age - debris_lifetime * 0.78) / (debris_lifetime * 0.22), 0.0, 1.0)
			node.modulate.a = fade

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

	# Palettes
	var smoke_hi := Color(0.46, 0.44, 0.50, 1.0)
	var smoke_mid := Color(0.28, 0.26, 0.31, 1.0)
	var smoke_dark := Color(0.14, 0.12, 0.16, 1.0)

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
