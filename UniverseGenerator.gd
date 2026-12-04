extends Node

const BLUEPRINT_SIZE: int = 640
const GALAXY_SCALE: float = 300.0
const SYSTEM_SCALE: float = 100.0

const COLOR_VOID := Color(0.0, 0.0, 0.0, 1.0)
const COLOR_RED_DWARF := Color(1, 0, 0, 1)     # 4x4
const COLOR_NEUTRON_STAR := Color(0, 0, 1, 1)  # 6x6
const COLOR_EARTH_LIKE := Color(0, 1, 0, 1)    # 2x2
const COLOR_MERCURY_LIKE := Color(1, 1, 0, 1)  # 1x1

var master_seed: int = 0

func set_universe_seed(new_seed: int) -> void:
	master_seed = new_seed

func get_galaxy_seed(galaxy_index: int) -> int:
	return hash([master_seed, "galaxy", galaxy_index])

func get_system_seed(galaxy_seed: int, grid_pos: Vector2i) -> int:
	return hash([galaxy_seed, "system", grid_pos.x, grid_pos.y])

func get_body_seed(system_seed: int, grid_pos: Vector2i) -> int:
	return hash([system_seed, "body", grid_pos.x, grid_pos.y])

# Generates both the 640x640 Image AND the parsed spawn data simultaneously (runs in <2ms)
func generate_system_data(system_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = system_seed
	
	var img := Image.create(BLUEPRINT_SIZE, BLUEPRINT_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(COLOR_VOID)
	
	var bodies: Array[Dictionary] = []
	var center := Vector2i(BLUEPRINT_SIZE / 2, BLUEPRINT_SIZE / 2)
	
	# 1. Central Star
	var is_neutron := rng.randf() < 0.25
	var star_size := 6 if is_neutron else 4
	var star_color := COLOR_NEUTRON_STAR if is_neutron else COLOR_RED_DWARF
	var star_type := "neutron_star" if is_neutron else "red_dwarf"
	var star_pos := center - Vector2i(star_size / 2, star_size / 2)
	_add_body(img, bodies, star_pos, star_size, star_color, star_type, system_seed)
	
	# 2. Planets & Moons
	var planet_count := rng.randi_range(5, 9)
	var current_radius := 35.0
	
	for i in range(planet_count):
		current_radius += rng.randf_range(26.0, 38.0)
		if current_radius > 290.0:
			break
			
		var angle := rng.randf() * TAU
		var px := int(center.x + cos(angle) * current_radius)
		var py := int(center.y + sin(angle) * current_radius)
		
		var is_earth := rng.randf() > 0.45
		var p_size := 2 if is_earth else 1
		var p_color := COLOR_EARTH_LIKE if is_earth else COLOR_MERCURY_LIKE
		var p_type := "earth_like" if is_earth else "mercury_like"
		_add_body(img, bodies, Vector2i(px, py), p_size, p_color, p_type, system_seed)
		
		if is_earth:
			var moon_count := rng.randi_range(1, 2)
			for m in range(moon_count):
				var m_angle := rng.randf() * TAU
				var mx := int(px + cos(m_angle) * 6.0)
				var my := int(py + sin(m_angle) * 6.0)
				_add_body(img, bodies, Vector2i(mx, my), 1, COLOR_MERCURY_LIKE, "moon", system_seed)
				
	return {
		"image": img,
		"bodies": bodies
	}

func _add_body(img: Image, bodies: Array[Dictionary], top_left: Vector2i, size: int, color: Color, body_type: String, parent_seed: int) -> void:
	for x in range(top_left.x, top_left.x + size):
		for y in range(top_left.y, top_left.y + size):
			if x >= 0 and x < BLUEPRINT_SIZE and y >= 0 and y < BLUEPRINT_SIZE:
				img.set_pixel(x, y, color)
				
	var center_px := Vector2(top_left.x + size * 0.5, top_left.y + size * 0.5)
	bodies.append({
		"type": body_type,
		"grid_pos": top_left,
		"world_pos": center_px * SYSTEM_SCALE,
		"size_px": size * SYSTEM_SCALE,
		"seed": get_body_seed(parent_seed, top_left)
	})

# Add these new color keys at the top of UniverseGenerator.gd
const COLOR_YELLOW_STAR := Color(1, 0.85, 0, 1)  # 3x3 block (Standard G-Type System)
const COLOR_BLACK_HOLE := Color(0.6, 0, 1, 1)    # 4x4 block (High-risk anomaly system)
const COLOR_JUMP_GATE := Color(0, 1, 1, 1)       # 5x5 block (Exit to next galaxy)

# --- GALAXY LAYER GENERATOR (640x640 @ 1:300 Scale) ---
func generate_galaxy_data(galaxy_index: int, system_count: int = 35) -> Dictionary:
	var gal_seed := get_galaxy_seed(galaxy_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = gal_seed
	
	var img := Image.create(BLUEPRINT_SIZE, BLUEPRINT_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(COLOR_VOID)
	
	var systems: Array[Dictionary] = []
	var occupied_positions: Array[Vector2i] = []
	var center := Vector2i(BLUEPRINT_SIZE / 2, BLUEPRINT_SIZE / 2)
	
	# 1. Place Intergalactic Jump Gate near the outer rim
	var gate_angle := rng.randf() * TAU
	var gate_pos := Vector2i(
		int(center.x + cos(gate_angle) * 275.0),
		int(center.y + sin(gate_angle) * 275.0)
	)
	_add_galaxy_node(img, systems, occupied_positions, gate_pos, 5, COLOR_JUMP_GATE, "jump_gate", gal_seed)
	
	# 2. Generate Star Systems along 3 Spiral Arms
	var arm_count := 3
	var attempts := 0
	
	while systems.size() < system_count and attempts < 500:
		attempts += 1
		
		# Spiral math: distance from center pushes the angle forward
		var arm_index := rng.randi_range(0, arm_count - 1)
		var arm_offset := (TAU / arm_count) * arm_index
		var distance := rng.randf_range(35.0, 290.0)
		var spiral_twist := (distance / 290.0) * 2.8
		var scatter := rng.randf_range(-0.35, 0.35)
		
		var final_angle := arm_offset + spiral_twist + scatter
		var gx := int(center.x + cos(final_angle) * distance)
		var gy := int(center.y + sin(final_angle) * distance)
		var pos := Vector2i(gx, gy)
		
		# Enforce minimum spacing (24 blueprint px = 7,200 world units apart)
		if _is_too_close(pos, occupied_positions, 24.0):
			continue
			
		# Roll system rarity
		var roll := rng.randf()
		var sys_size := 3
		var sys_color := COLOR_YELLOW_STAR
		var sys_type := "yellow_star_system"
		
		if roll < 0.12:
			sys_size = 4
			sys_color = COLOR_BLACK_HOLE
			sys_type = "black_hole_system"
		elif roll < 0.35:
			sys_size = 2
			sys_color = COLOR_RED_DWARF
			sys_type = "red_dwarf_system"
			
		_add_galaxy_node(img, systems, occupied_positions, pos, sys_size, sys_color, sys_type, gal_seed)
		
	return {
		"galaxy_index": galaxy_index,
		"galaxy_seed": gal_seed,
		"image": img,
		"systems": systems
	}

func _is_too_close(pos: Vector2i, existing: Array[Vector2i], min_dist: float) -> bool:
	for other in existing:
		if Vector2(pos).distance_to(Vector2(other)) < min_dist:
			return true
	return false

func _add_galaxy_node(img: Image, systems: Array[Dictionary], occupied: Array[Vector2i], top_left: Vector2i, size: int, color: Color, sys_type: String, gal_seed: int) -> void:
	for x in range(top_left.x, top_left.x + size):
		for y in range(top_left.y, top_left.y + size):
			if x >= 0 and x < BLUEPRINT_SIZE and y >= 0 and y < BLUEPRINT_SIZE:
				img.set_pixel(x, y, color)
				
	occupied.append(top_left)
	var center_px := Vector2(top_left.x + size * 0.5, top_left.y + size * 0.5)
	
	systems.append({
		"type": sys_type,
		"grid_pos": top_left,
		"world_pos": center_px * GALAXY_SCALE,
		"size_px": size * GALAXY_SCALE,
		"system_seed": get_system_seed(gal_seed, top_left)
	})
