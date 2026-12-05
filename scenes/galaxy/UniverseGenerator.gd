extends Node

# =====================================================================
#  WORLD SCALE  -  the single source of truth. Everything is in WORLD UNITS.
#  (ship sprite = 64x128, ship max speed = 500 units/s)
# =====================================================================
const BLUEPRINT_SIZE: int = 640

# World units per BODY_SIZE step. A size-2 planet is 2 * 600 = 1200 units wide.
const BODY_UNIT: float = 600.0

# Furthest anything inside one star system may be from its star.
# Systems are guaranteed never to overlap (see generate_galaxy_data).
const SYSTEM_RADIUS: float = 28000.0

# World units per galaxy blueprint pixel. 640px * 2400 = ~1.5M units across.
const GALAXY_SCALE: float = 2400.0

# =====================================================================
#  ORBITS  (Kepler-style: period grows with radius^1.5, so inner bodies are
#  quicker but everything is slow. Tweak the *_PERIOD values to taste.)
# =====================================================================
const PLANET_REF_RADIUS: float = 4000.0   # a planet orbiting at this radius...
const PLANET_REF_PERIOD: float = 1800.0   # ...takes 30 minutes per revolution
const MOON_REF_RADIUS: float = 1500.0     # a moon orbiting at this radius...
const MOON_REF_PERIOD: float = 480.0      # ...takes 8 minutes per revolution

const FIRST_ORBIT_GAP: float = 2200.0     # clear space between star surface and 1st orbit
const PLANET_GAP_MIN: float = 1800.0      # clear space between neighbouring planet footprints
const PLANET_GAP_MAX: float = 3200.0
const MOON_GAP: float = 900.0             # planet surface -> first moon orbit
const MOON_STEP: float = 800.0            # spacing between moon orbits

# ---- Blueprint pixel colours (galaxy image / minimap) ----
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

# ---- Body sizes in BODY_UNIT steps (x BODY_UNIT = world units, diameter) ----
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

# ---- Orbit zones, as a FRACTION of SYSTEM_RADIUS ----
#  f <= lava_max            -> scorched zone   (lava, rock)
#  lava_max < f < hab_min   -> warm gap        (rock, desert)
#  hab_min <= f <= hab_max  -> goldilocks zone (earth-like*, desert, rock)
#  f > hab_max              -> cold zone       (gas giants, then ice further out)
#  * earth_like only ever spawns around red dwarfs
const COLD_ZONE_WIDTH: float = 0.24
const STAR_PROFILES := {
	"red_dwarf":   {"lava_max": 0.224, "hab_min": 0.269, "hab_max": 0.483},
	"yellow_star": {"lava_max": 0.259, "hab_min": 0.345, "hab_max": 0.603},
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

# Bodies inside a system are identified by their index in the body list.
func get_orbit_body_seed(system_seed: int, body_index: int) -> int:
	return hash([system_seed, "orbit_body", body_index])


# --------------------------------------------------
# STAR SYSTEM GENERATOR
# system_type comes from the galaxy record: "yellow_star_system",
# "red_dwarf_system", "black_hole_system" or "jump_gate"
#
# Returns { "bodies": Array[Dictionary], "system_type": String, "radius": float }
# Every body dictionary:
#   index         position in the list (parents always come before children)
#   type          "yellow_star", "lava", "moon", ...
#   class         "star" | "planet" | "moon" | "gate"
#   parent        index of the body it orbits (-1 = fixed at the system origin)
#   seed          appearance seed (deterministic)
#   size_px       diameter in world units
#   orbit_radius  distance from the parent, world units
#   orbit_phase   angle (radians) at universe_time = 0
#   orbit_speed   radians per second
#
# Positions are NOT stored: they are a pure function of time, see
# get_body_positions(). That keeps unloading/reloading seamless, a body that
# was streamed out comes back exactly where it would have been.
# --------------------------------------------------

func generate_system_data(system_seed: int, system_type: String = "yellow_star_system") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = system_seed

	var bodies: Array[Dictionary] = []

	match system_type:
		"black_hole_system":
			_build_black_hole_system(rng, bodies, system_seed)
		"jump_gate":
			_add_body(bodies, "jump_gate", system_seed, -1)
		"red_dwarf_system":
			_build_planetary_system(rng, bodies, system_seed, "red_dwarf")
		_:
			_build_planetary_system(rng, bodies, system_seed, "yellow_star")

	return {
		"bodies": bodies,
		"system_type": system_type,
		"radius": SYSTEM_RADIUS,
	}


# Position of every body relative to the system origin (the star) at time t.
func get_body_positions(bodies: Array, t: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(bodies.size())
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		var parent: int = b["parent"]
		if parent < 0:
			out[i] = Vector2.ZERO
			continue
		var angle: float = float(b["orbit_phase"]) + float(b["orbit_speed"]) * t
		out[i] = out[parent] + Vector2(cos(angle), sin(angle)) * float(b["orbit_radius"])
	return out


func _build_planetary_system(
	rng: RandomNumberGenerator,
	bodies: Array[Dictionary],
	system_seed: int,
	star_type: String
) -> void:
	var star_index := _add_body(bodies, star_type, system_seed, -1)
	var profile: Dictionary = STAR_PROFILES[star_type]
	var star_radius := _body_diameter(star_type) * 0.5
	var moon_radius := _body_diameter("moon") * 0.5

	# Life is only possible around red dwarfs (70% of them host 1-2 living worlds)
	var life_left := 0
	if star_type == "red_dwarf" and rng.randf() < 0.7:
		life_left = rng.randi_range(1, 2)

	var planet_count := rng.randi_range(5, 9)

	# How far out (from the star) the previous planet + its moons reach.
	var outer_edge := star_radius + FIRST_ORBIT_GAP

	for i in range(planet_count):
		var gap := rng.randf_range(PLANET_GAP_MIN, PLANET_GAP_MAX)

		# The planet type depends on the orbit, the orbit depends on how big the
		# planet's footprint (planet + moons) is. Break the loop with a probe radius.
		var probe_radius := outer_edge + gap + BODY_UNIT * 0.5
		var p_type := _pick_planet_type(
			rng, probe_radius / SYSTEM_RADIUS, profile, life_left, star_type
		)
		var p_radius := _body_diameter(p_type) * 0.5

		var moon_count := 0
		match p_type:
			"gas_giant": moon_count = rng.randi_range(1, 3)
			"earth_like": moon_count = rng.randi_range(0, 2)
			"ice", "desert": moon_count = rng.randi_range(0, 1)

		var moon_orbits: Array[float] = []
		var extent := p_radius
		for m in range(moon_count):
			moon_orbits.append(
				p_radius + MOON_GAP + float(m) * MOON_STEP + rng.randf_range(0.0, 200.0)
			)
		if moon_count > 0:
			extent = moon_orbits[moon_count - 1] + moon_radius

		var orbit_radius := outer_edge + gap + extent
		if orbit_radius + extent > SYSTEM_RADIUS:
			break
		outer_edge = orbit_radius + extent

		if p_type == "earth_like":
			life_left -= 1

		var planet_index := _add_body(
			bodies, p_type, system_seed, star_index,
			orbit_radius,
			rng.randf() * TAU,
			_orbit_speed(orbit_radius, PLANET_REF_RADIUS, PLANET_REF_PERIOD, rng.randf_range(0.9, 1.1))
		)

		for m in range(moon_count):
			_add_body(
				bodies, "moon", system_seed, planet_index,
				moon_orbits[m],
				rng.randf() * TAU,
				_orbit_speed(moon_orbits[m], MOON_REF_RADIUS, MOON_REF_PERIOD, rng.randf_range(0.9, 1.1))
			)


func _pick_planet_type(
	rng: RandomNumberGenerator,
	f: float,
	profile: Dictionary,
	life_left: int,
	star_type: String
) -> String:
	var lava_max: float = profile["lava_max"]
	var hab_min: float = profile["hab_min"]
	var hab_max: float = profile["hab_max"]
	var roll := rng.randf()

	# Scorched zone: close to the star
	if f <= lava_max:
		return "lava" if roll < 0.7 else "mercury_like"

	# Warm gap between scorched and goldilocks
	if f < hab_min:
		return "mercury_like" if roll < 0.6 else "desert"

	# Goldilocks zone
	if f <= hab_max:
		if star_type == "red_dwarf" and life_left > 0 and roll < 0.75:
			return "earth_like"
		return "desert" if roll < 0.6 else "mercury_like"

	# Cold zone: gas giants first, ice worlds further out
	if f < hab_max + COLD_ZONE_WIDTH:
		if roll < 0.60: return "gas_giant"
		if roll < 0.85: return "ice"
		return "mercury_like"
	if roll < 0.55: return "ice"
	if roll < 0.90: return "gas_giant"
	return "mercury_like"


# Black holes: no planets, just 0-2 doomed stars on wide orbits
func _build_black_hole_system(
	rng: RandomNumberGenerator,
	bodies: Array[Dictionary],
	system_seed: int
) -> void:
	var hole_index := _add_body(bodies, "black_hole", system_seed, -1)

	var doomed_pool := ["red_dwarf", "yellow_star", "neutron_star"]
	var doomed_count := rng.randi_range(0, 2)
	var radius := 5000.0

	for i in range(doomed_count):
		radius += rng.randf_range(5000.0, 9000.0)
		var s_type: String = doomed_pool[rng.randi_range(0, doomed_pool.size() - 1)]
		_add_body(
			bodies, s_type, system_seed, hole_index,
			radius,
			rng.randf() * TAU,
			_orbit_speed(radius, PLANET_REF_RADIUS, PLANET_REF_PERIOD, 1.0),
			{"doomed": true}
		)


func _body_diameter(body_type: String) -> float:
	return float(BODY_SIZE[body_type]) * BODY_UNIT


func _body_class(body_type: String) -> String:
	match body_type:
		"yellow_star", "red_dwarf", "neutron_star", "black_hole":
			return "star"
		"jump_gate":
			return "gate"
		"moon":
			return "moon"
	return "planet"


# Kepler-ish: period = ref_period * (r / ref_radius)^1.5
func _orbit_speed(radius: float, ref_radius: float, ref_period: float, jitter: float) -> float:
	var period := ref_period * pow(radius / ref_radius, 1.5) * jitter
	return TAU / period


func _add_body(
	bodies: Array[Dictionary],
	body_type: String,
	system_seed: int,
	parent: int,
	orbit_radius: float = 0.0,
	orbit_phase: float = 0.0,
	orbit_speed: float = 0.0,
	extra: Dictionary = {}
) -> int:
	var index := bodies.size()
	var body := {
		"index": index,
		"type": body_type,
		"class": _body_class(body_type),
		"parent": parent,
		"seed": get_orbit_body_seed(system_seed, index),
		"size_px": _body_diameter(body_type),
		"orbit_radius": orbit_radius,
		"orbit_phase": orbit_phase,
		"orbit_speed": orbit_speed,
	}
	body.merge(extra)
	bodies.append(body)
	return index


# --------------------------------------------------
# GALAXY LAYER GENERATOR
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

	# Two systems must be at least 2 * SYSTEM_RADIUS apart (+ a little slack for
	# the blueprint pixel rounding), so loaded systems can never overlap.
	var min_spacing_px := ceilf(2.0 * SYSTEM_RADIUS / GALAXY_SCALE) + 2.0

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
		if _is_too_close(pos, occupied_positions, min_spacing_px):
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
