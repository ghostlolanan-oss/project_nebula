extends Node

const BLUEPRINT_SIZE: int = 640
const GALAXY_SCALE: float = 300.0
const SYSTEM_SCALE: float = 30.0

# ---- Blueprint pixel colours (used by the minimap / debug image) ----
const COLOR_VOID := Color(0.0, 0.0, 0.0, 1.0)
const COLOR_RED_DWARF := Color(1, 0, 0, 1)
const COLOR_NEUTRON_STAR := Color(0, 0, 1, 1)
const COLOR_YELLOW_STAR := Color(1, 0.85, 0, 1)
const COLOR_BLACK_HOLE := Color(0.6, 0, 1, 1)
const COLOR_JUMP_GATE := Color(0, 1, 1, 1)
const COLOR_EARTH_LIKE := Color(0, 1, 0, 1)
const COLOR_MERCURY_LIKE := Color(1, 1, 0, 1)
const COLOR_MOON := Color(0.75, 0.75, 0.8, 1)
const COLOR_LAVA := Color(1, 0.3, 0, 1)
const COLOR_DESERT := Color(0.9, 0.6, 0.3, 1)
const COLOR_ICE := Color(0.6, 0.9, 1, 1)
const COLOR_GAS_GIANT := Color(1, 0.5, 0.8, 1)

# ---- Body sizes in blueprint pixels (x100 = world units) ----
const BODY_SIZE := {
	"yellow_star": 6,
	"red_dwarf": 4,
	"neutron_star": 3,
	"black_hole": 3,
	"jump_gate": 5,
	"lava": 2,
	"mercury_like": 1,
	"desert": 2,
	"earth_like": 2,
	"ice": 2,
	"gas_giant": 4,
	"moon": 1,
}

const BODY_COLOR := {
	"yellow_star": COLOR_YELLOW_STAR,
	"red_dwarf": COLOR_RED_DWARF,
	"neutron_star": COLOR_NEUTRON_STAR,
	"black_hole": COLOR_BLACK_HOLE,
	"jump_gate": COLOR_JUMP_GATE,
	"lava": COLOR_LAVA,
	"mercury_like": COLOR_MERCURY_LIKE,
	"desert": COLOR_DESERT,
	"earth_like": COLOR_EARTH_LIKE,
	"ice": COLOR_ICE,
	"gas_giant": COLOR_GAS_GIANT,
	"moon": COLOR_MOON,
}

# ---- Orbit zones (blueprint px from the star) ----
#  r <= lava_max            -> scorched zone   (lava, rock)
#  lava_max < r < hab_min   -> warm gap        (rock, desert)
#  hab_min <= r <= hab_max  -> goldilocks zone (earth-like*, desert, rock)
#  r > hab_max              -> cold zone       (gas giants, then ice further out)
#  * earth_like only ever spawns around red dwarfs
const STAR_PROFILES := {
	"red_dwarf":   {"lava_max": 65.0, "hab_min": 78.0,  "hab_max": 140.0},
	"yellow_star": {"lava_max": 75.0, "hab_min": 100.0, "hab_max": 175.0},
}

var master_seed: int = 0

func set_universe_seed(new_seed: int) -> void:
	master_seed = new_seed

func get_galaxy_seed(galaxy_index: int) -> int:
	return hash([master_seed, "galaxy", galaxy_index])

func get_system_seed(galaxy_seed: int, grid_pos: Vector2i) -> int:
	return hash([galaxy_seed, "system", grid_pos.x, grid_pos.y])

func get_body_seed(system_seed: int, grid_pos: Vector2i) -> int:
	return hash([system_seed, "body", grid_pos.x, grid_pos.y])


# --------------------------------------------------
# STAR SYSTEM GENERATOR
# system_type comes from the galaxy record: "yellow_star_system",
# "red_dwarf_system", "black_hole_system" or "jump_gate"
# --------------------------------------------------

func get_system_center() -> Vector2:
	return Vector2(
		BLUEPRINT_SIZE * 0.5 * SYSTEM_SCALE,
		BLUEPRINT_SIZE * 0.5 * SYSTEM_SCALE
	)

func generate_system_data(system_seed: int, system_type: String = "yellow_star_system") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = system_seed

	var img := Image.create(BLUEPRINT_SIZE, BLUEPRINT_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(COLOR_VOID)

	var bodies: Array[Dictionary] = []

	match system_type:
		"black_hole_system":
			_build_black_hole_system(rng, img, bodies, system_seed)
		"jump_gate":
			_add_centered(img, bodies, "jump_gate", system_seed)
		"red_dwarf_system":
			_build_planetary_system(rng, img, bodies, system_seed, "red_dwarf")
		_:
			_build_planetary_system(rng, img, bodies, system_seed, "yellow_star")

	return {
		"image": img,
		"bodies": bodies,
		"system_type": system_type,
	}


func _build_planetary_system(
	rng: RandomNumberGenerator,
	img: Image,
	bodies: Array[Dictionary],
	system_seed: int,
	star_type: String
) -> void:
	_add_centered(img, bodies, star_type, system_seed)
	
	var center := Vector2i( BLUEPRINT_SIZE / 2,BLUEPRINT_SIZE / 2)
	var profile: Dictionary = STAR_PROFILES[star_type]
	
	var lava_max: float = profile["lava_max"]
	var hab_min: float = profile["hab_min"]
	var hab_max: float = profile["hab_max"]

	# Life is only possible around red dwarfs (70% of them host 1-2 living worlds)
	var life_left := 0
	if star_type == "red_dwarf" and rng.randf() < 0.7:
		life_left = rng.randi_range(1, 2)

	var planet_count := rng.randi_range(5, 9)
	var star_radius: float = float(BODY_SIZE[star_type]) * 0.5
	var current_radius := star_radius + 22.0

	for i in range(planet_count):
		current_radius += rng.randf_range(24.0, 38.0)
		if current_radius > 290.0:
			break

		var p_type := _pick_planet_type(rng, current_radius, lava_max, hab_min, hab_max, life_left, star_type)
		if p_type == "earth_like":
			life_left -= 1

		var angle := rng.randf() * TAU
		var p_size: int = BODY_SIZE[p_type]
		var px := int(center.x + cos(angle) * current_radius)
		var py := int(center.y + sin(angle) * current_radius)
		_add_body(img, bodies, Vector2i(px, py), p_size, p_type, system_seed)

		# Moons
		var moon_count := 0
		match p_type:
			"gas_giant": moon_count = rng.randi_range(1, 3)
			"earth_like": moon_count = rng.randi_range(0, 2)
			"ice", "desert": moon_count = rng.randi_range(0, 1)

		for m in range(moon_count):
			var m_angle := rng.randf() * TAU
			var m_dist := float(p_size) * 0.5 + 5.0 + float(m) * 4.0
			var mx := int(px + cos(m_angle) * m_dist)
			var my := int(py + sin(m_angle) * m_dist)
			_add_body(img, bodies, Vector2i(mx, my), BODY_SIZE["moon"], "moon", system_seed)


func _pick_planet_type(rng: RandomNumberGenerator, r: float, lava_max: float, hab_min: float, hab_max: float, life_left: int, star_type: String) -> String:
	var roll := rng.randf()

	# Scorched zone: close to the star
	if r <= lava_max:
		return "lava" if roll < 0.7 else "mercury_like"

	# Warm gap between scorched and goldilocks
	if r < hab_min:
		return "mercury_like" if roll < 0.6 else "desert"

	# Goldilocks zone
	if r <= hab_max:
		if star_type == "red_dwarf" and life_left > 0 and roll < 0.75:
			return "earth_like"
		return "desert" if roll < 0.6 else "mercury_like"

	# Cold zone: gas giants first, ice worlds further out
	if r < hab_max + 70.0:
		if roll < 0.60: return "gas_giant"
		if roll < 0.85: return "ice"
		return "mercury_like"
	if roll < 0.55: return "ice"
	if roll < 0.90: return "gas_giant"
	return "mercury_like"


# Black holes: no planets, just 0-2 doomed stars on tight orbits
func _build_black_hole_system(rng: RandomNumberGenerator, img: Image, bodies: Array[Dictionary], system_seed: int) -> void:
	_add_centered(img, bodies, "black_hole", system_seed)

	var center := Vector2i(BLUEPRINT_SIZE / 2, BLUEPRINT_SIZE / 2)
	var doomed_pool := ["red_dwarf", "yellow_star", "neutron_star"]
	var doomed_count := rng.randi_range(0, 2)
	var radius := 45.0

	for i in range(doomed_count):
		radius += rng.randf_range(40.0, 75.0)
		var angle := rng.randf() * TAU
		var s_type: String = doomed_pool[rng.randi_range(0, doomed_pool.size() - 1)]
		var s_size: int = BODY_SIZE[s_type]
		var sx := int(center.x + cos(angle) * radius) - s_size / 2
		var sy := int(center.y + sin(angle) * radius) - s_size / 2
		_add_body(img, bodies, Vector2i(sx, sy), s_size, s_type, system_seed, {"doomed": true})


func _add_centered(img: Image, bodies: Array[Dictionary], body_type: String, system_seed: int) -> void:
	var size: int = BODY_SIZE[body_type]
	var center := Vector2i(BLUEPRINT_SIZE / 2, BLUEPRINT_SIZE / 2)
	_add_body(img, bodies, center - Vector2i(size / 2, size / 2), size, body_type, system_seed)


func _add_body(img: Image, bodies: Array[Dictionary], top_left: Vector2i, size: int, body_type: String, parent_seed: int, extra: Dictionary = {}) -> void:
	var color: Color = BODY_COLOR[body_type]
	for x in range(top_left.x, top_left.x + size):
		for y in range(top_left.y, top_left.y + size):
			if x >= 0 and x < BLUEPRINT_SIZE and y >= 0 and y < BLUEPRINT_SIZE:
				img.set_pixel(x, y, color)

	var center_px := Vector2(top_left.x + size * 0.5, top_left.y + size * 0.5)
	var body := {
		"type": body_type,
		"grid_pos": top_left,
		"world_pos": center_px * SYSTEM_SCALE,
		"size_px": size * SYSTEM_SCALE,
		"seed": get_body_seed(parent_seed, top_left),
	}
	body.merge(extra)
	bodies.append(body)


# --------------------------------------------------
# GALAXY LAYER GENERATOR (unchanged)
# --------------------------------------------------

func generate_galaxy_data(galaxy_index: int, system_count: int = 35) -> Dictionary:
	
	var gal_seed := get_galaxy_seed(galaxy_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = gal_seed
	
	var img := Image.create(
		BLUEPRINT_SIZE,
		BLUEPRINT_SIZE,
		false,
		Image.FORMAT_RGBA8
	)
	
	img.fill(COLOR_VOID)
	
	var systems: Array[Dictionary] = []
	var occupied_positions: Array[Vector2i] = []
	
	var center := Vector2i(
		BLUEPRINT_SIZE / 2,
		BLUEPRINT_SIZE / 2
	)
	
	var galactic_core := {
		"type": "black_hole",
		"grid_pos": center,
		"world_pos": Vector2(center) * GALAXY_SCALE,
		"size_px": 12.0 * GALAXY_SCALE,
		"seed": get_body_seed(gal_seed, center)
	}
	
	var gate_angle := rng.randf() * TAU
	
	var gate_pos := Vector2i(
		int(center.x + cos(gate_angle) * 275.0),
		int(center.y + sin(gate_angle) * 275.0)
	)
	
	_add_galaxy_node(
		img,
		systems,
		occupied_positions,
		gate_pos,
		5,
		COLOR_JUMP_GATE,
		"jump_gate",
		gal_seed
	)
	
	var arm_count := 3
	var attempts := 0

	while systems.size() < system_count and attempts < 500:

		attempts += 1

		var arm_index := rng.randi_range(0, arm_count - 1)

		var arm_offset := (TAU / arm_count) * arm_index

		var distance := rng.randf_range(35.0, 290.0)

		var spiral_twist := (distance / 290.0) * 2.8

		var scatter := rng.randf_range(-0.35, 0.35)

		var final_angle := arm_offset + spiral_twist + scatter

		var gx := int(center.x + cos(final_angle) * distance)
		var gy := int(center.y + sin(final_angle) * distance)

		var pos := Vector2i(gx, gy)

		# Keep ordinary systems away from the galactic core.
		if Vector2(pos - center).length() < 45.0:
			continue

		# Prevent systems from overlapping.
		if _is_too_close(pos, occupied_positions, 24.0):
			continue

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

		_add_galaxy_node(
			img,
			systems,
			occupied_positions,
			pos,
			sys_size,
			sys_color,
			sys_type,
			gal_seed
		)

	return {
		"galaxy_index": galaxy_index,
		"galaxy_seed": gal_seed,
		"image": img,
		"systems": systems,
		"core": galactic_core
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
