extends Node2D
## All-16 Resource Chunk Shader Test Scene
## Displays 3-4 samples per resource in tight labeled clumps right around the PlayerShip.
##
## Controls:
##   WASD / Mouse : Fly PlayerShip & inspect all 16 resources up close
##   E            : Tether & collect highlighted resource chunks
##   [ / ] or Q/C : Rotate star light angle live (test glints, facets & sheens)
##   R            : Respawn all clumps with fresh random seeds & sample counts

@export var resource_chunk_scene: PackedScene = preload("res://ResourceChunk.tscn")
@export var player_ship_scene: PackedScene = preload("res://scenes/ships/PlayerShip.tscn")
@export var background_scene: PackedScene = preload("res://scenes/main/space_background.tscn")

@export_group("Clump Layout")
@export_range(1, 8, 1) var columns: int = 4
@export_range(1, 8, 1) var min_samples_per_clump: int = 3
@export_range(1, 8, 1) var max_samples_per_clump: int = 4
@export var column_spacing: float = 250.0
@export var row_spacing: float = 215.0
## Extra vertical clearance in the middle of the grid so PlayerShip spawns right among the clumps
@export var player_center_bay_gap: float = 120.0
@export var clump_spread_radius: float = 38.0
@export var min_sample_separation: float = 46.0
@export var light_angle_deg: float = 225.0

const RESOURCE_DEFS: Array[Dictionary] = [
	{"id": &"silica",   "idx": 0,  "sym": "Si", "name": "SILICA"},
	{"id": &"ferrum",   "idx": 1,  "sym": "Fe", "name": "FERRUM"},
	{"id": &"oxa",      "idx": 2,  "sym": "O",  "name": "OXA"},
	{"id": &"ndymium",  "idx": 3,  "sym": "Nd", "name": "NDYMIUM"},
	{"id": &"hydro",    "idx": 4,  "sym": "H",  "name": "HYDRO"},
	{"id": &"nevun",    "idx": 5,  "sym": "Ne", "name": "NEVUN"},
	{"id": &"aurum",    "idx": 6,  "sym": "Au", "name": "AURUM"},
	{"id": &"lithium",  "idx": 7,  "sym": "Li", "name": "LITHIUM"},
	{"id": &"nitrogen", "idx": 8,  "sym": "N",  "name": "NITROGEN"},
	{"id": &"cuprum",   "idx": 9,  "sym": "Cu", "name": "COPPER"},
	{"id": &"cyalite",  "idx": 10, "sym": "Cy", "name": "CYALITE"},
	{"id": &"xenon",    "idx": 11, "sym": "Xe", "name": "XENON"},
	{"id": &"iridium",  "idx": 12, "sym": "Ir", "name": "IRIDIUM"},
	{"id": &"titanium", "idx": 13, "sym": "Ti", "name": "TITANIUM"},
	{"id": &"ad",       "idx": 14, "sym": "Ad", "name": "AD"},
	{"id": &"uranium",  "idx": 15, "sym": "Ur", "name": "URANIUM"},
]

var _rng := RandomNumberGenerator.new()
var _chunks_root: Node2D = null
var _ship: Node2D = null
var _star_light: PointLight2D = null
var _spawned_chunks: Array = []


func _ready() -> void:
	_rng.seed = 42
	_setup_background()
	_setup_player_ship()
	_setup_star_light()
	_spawn_all_resource_clumps()
	_update_lights()


func _process(delta: float) -> void:
	var light_delta: float = 0.0
	if Input.is_key_pressed(KEY_BRACKETLEFT) or Input.is_key_pressed(KEY_Q):
		light_delta -= 75.0 * delta
	if Input.is_key_pressed(KEY_BRACKETRIGHT) or Input.is_key_pressed(KEY_C):
		light_delta += 75.0 * delta

	if not is_zero_approx(light_delta):
		light_angle_deg = fposmod(light_angle_deg + light_delta, 360.0)
		_update_lights()
	elif _star_light != null and is_instance_valid(_ship):
		var light_dir: Vector2 = Vector2.from_angle(deg_to_rad(light_angle_deg))
		_star_light.global_position = _ship.global_position + light_dir * 320.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_rng.randomize()
			_spawn_all_resource_clumps()
			_update_lights()


func _setup_background() -> void:
	if get_node_or_null("SpaceBackground") != null or background_scene == null:
		return
	var bg: Node = background_scene.instantiate()
	bg.name = "SpaceBackground"
	add_child(bg)


func _setup_player_ship() -> void:
	_ship = get_node_or_null("PlayerShip") as Node2D
	if _ship == null and player_ship_scene != null:
		_ship = player_ship_scene.instantiate() as Node2D
		_ship.name = "PlayerShip"
		add_child(_ship)

	if _ship != null:
		_ship.position = _compute_grid_center()
		_ship.z_index = 10

		var bg: Node = get_node_or_null("SpaceBackground")
		var cam := _ship.get_node_or_null("Camera2D") as Camera2D
		if bg != null and cam != null and bg.has_method(&"set_target_camera"):
			bg.set_target_camera(cam)


func _setup_star_light() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
	grad.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(0.0, 0.0, 0.0, 0.0)])

	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256

	_star_light = PointLight2D.new()
	_star_light.name = "TestStarLight"
	_star_light.texture = tex
	_star_light.texture_scale = 16.0
	_star_light.height = 160.0
	_star_light.energy = 1.65
	_star_light.color = Color(1.0, 0.94, 0.82)
	_star_light.blend_mode = Light2D.BLEND_MODE_ADD
	_star_light.range_item_cull_mask = 2
	add_child(_star_light)


func _compute_grid_center() -> Vector2:
	var cols: int = maxi(columns, 1)
	var rows: int = ceili(float(RESOURCE_DEFS.size()) / float(cols))
	var total_w: float = float(maxi(cols - 1, 0)) * column_spacing
	var total_h: float = float(maxi(rows - 1, 0)) * row_spacing
	if rows >= 2:
		total_h += player_center_bay_gap
	return Vector2(total_w * 0.5, total_h * 0.5)


func _get_clump_position(index: int) -> Vector2:
	var cols: int = maxi(columns, 1)
	var rows: int = ceili(float(RESOURCE_DEFS.size()) / float(cols))
	var split_row: int = rows / 2
	var col: int = index % cols
	var row: int = index / cols

	var x: float = float(col) * column_spacing
	var y: float = float(row) * row_spacing
	if rows >= 2 and row >= split_row:
		y += player_center_bay_gap
	return Vector2(x, y)


func _spawn_all_resource_clumps() -> void:
	if _chunks_root != null and is_instance_valid(_chunks_root):
		_chunks_root.queue_free()
	_spawned_chunks.clear()

	_chunks_root = Node2D.new()
	_chunks_root.name = "TestResourceClumps"
	add_child(_chunks_root)

	if resource_chunk_scene == null:
		push_warning("ResourceChunkTest: resource_chunk_scene is not assigned.")
		return

	var star_pos: Vector2 = _compute_virtual_star_pos()
	var lo_cnt: int = mini(min_samples_per_clump, max_samples_per_clump)
	var hi_cnt: int = maxi(min_samples_per_clump, max_samples_per_clump)

	for i: int in range(RESOURCE_DEFS.size()):
		var rdef: Dictionary = RESOURCE_DEFS[i]
		var res_id: StringName = rdef["id"] as StringName
		var res_idx: int = int(rdef["idx"])
		var res_sym: String = str(rdef["sym"])
		var res_name: String = str(rdef["name"])
		var clump_center: Vector2 = _get_clump_position(i)

		var clump_node := Node2D.new()
		clump_node.name = "Clump_%02d_%s" % [res_idx, res_name]
		clump_node.position = clump_center
		_chunks_root.add_child(clump_node)

		var lbl := Label.new()
		lbl.text = "%02d  %s · %s" % [res_idx, res_sym, res_name]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = Vector2(-110.0, clump_spread_radius + 32.0)
		lbl.size = Vector2(220.0, 24.0)
		lbl.z_index = 5
		clump_node.add_child(lbl)

		var sample_count: int = _rng.randi_range(lo_cnt, hi_cnt)
		var offsets: Array[Vector2] = _generate_clump_offsets(sample_count)

		for s: int in range(sample_count):
			var chunk := resource_chunk_scene.instantiate() as ResourceChunk
			if chunk == null:
				continue

			chunk.resource_type = res_id
			chunk.amount = 1
			chunk.chunk_seed = _rng.randi()
			chunk.star_world_pos = star_pos
			chunk.art_pixel_size = 1.0
			chunk.position = offsets[s]
			chunk.linear_velocity = Vector2.ZERO

			clump_node.add_child(chunk)
			if chunk.has_method(&"reset_physics_interpolation"):
				chunk.reset_physics_interpolation()
			chunk.update_star_light(star_pos)
			_spawned_chunks.append(chunk)


func _generate_clump_offsets(count: int) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	if count <= 1:
		pts.append(Vector2.ZERO)
		return pts

	var base_angle: float = _rng.randf_range(0.0, TAU)
	var min_sep_sq: float = min_sample_separation * min_sample_separation
	var ring_r: float = maxf(clump_spread_radius, min_sample_separation * 0.62)

	for i: int in range(count):
		var placed := false
		for _attempt: int in range(18):
			var a: float = base_angle + (TAU * float(i) / float(count)) + _rng.randf_range(-0.34, 0.34)
			var r: float = ring_r * _rng.randf_range(0.76, 1.12)
			var cand := Vector2(cos(a), sin(a)) * r
			var ok := true
			for prev: Vector2 in pts:
				if cand.distance_squared_to(prev) < min_sep_sq:
					ok = false
					break
			if ok:
				pts.append(cand)
				placed = true
				break
		if not placed:
			var fallback_a: float = base_angle + (TAU * float(i) / float(count))
			pts.append(Vector2(cos(fallback_a), sin(fallback_a)) * ring_r)

	return pts


func _compute_virtual_star_pos() -> Vector2:
	var grid_center: Vector2 = _compute_grid_center()
	return grid_center + Vector2.from_angle(deg_to_rad(light_angle_deg)) * 50000.0


func _update_lights() -> void:
	var star_pos: Vector2 = _compute_virtual_star_pos()
	for i: int in range(_spawned_chunks.size() - 1, -1, -1):
		var raw_chunk: Variant = _spawned_chunks[i]
		if not is_instance_valid(raw_chunk):
			_spawned_chunks.remove_at(i)
			continue
		var chunk := raw_chunk as ResourceChunk
		if chunk != null:
			chunk.update_star_light(star_pos)

	if _star_light != null and is_instance_valid(_ship):
		var light_dir: Vector2 = Vector2.from_angle(deg_to_rad(light_angle_deg))
		_star_light.global_position = _ship.global_position + light_dir * 320.0
