extends Node

# =====================================================================
#  WORLD SCALE  -  the single source of truth. Everything is in WORLD UNITS.
# =====================================================================
const BLUEPRINT_SIZE: int = 640

# World units per BODY_SIZE step. A size-2 planet is 2 * 600 = 1200 units wide.
const BODY_UNIT: float = 600.0

# Furthest anything inside one star system may be from its star.
const SYSTEM_RADIUS: float = 28000.0

# Minimum distance between neighboring sector centers (> 2.25 * SYSTEM_RADIUS -> zero system overlap).
const SECTOR_MIN_SEP: float = 66000.0
const GALAXY_SCALE: float = 2400.0 # Kept for backwards compatibility

enum GalaxyStructure {
	AUTO,
	SPIRAL_THREE_ARMED,
	TWIN_ARMED,
	BARRED_SPIRAL,
	FOUR_ARMED,
	RING_HALO,
}

const STRUCTURE_NAMES := {
	GalaxyStructure.SPIRAL_THREE_ARMED: "THREE-ARMED SPIRAL",
	GalaxyStructure.TWIN_ARMED: "TWIN-ARMED SPIRAL",
	GalaxyStructure.BARRED_SPIRAL: "BARRED SPIRAL",
	GalaxyStructure.FOUR_ARMED: "FOUR-ARMED PINWHEEL",
	GalaxyStructure.RING_HALO: "RING HALO",
}

const SECTOR_PREFIXES: PackedStringArray = [
	"VELA", "CYGNUS", "LYRA", "KESTREL", "ORION", "DRACO", "AQUILA", "CORVUS",
	"HYDRA", "CARINA", "PYXIS", "FORNAX", "CETUS", "VOLANS", "ARA", "NORMA",
	"SERPENS", "VULPEC", "TUCANA", "PAVO", "INDUS", "MUSCA", "APUS", "CRUX",
]

# =====================================================================
#  ORBITS  (Kepler-style)
# =====================================================================
const PLANET_REF_RADIUS: float = 4000.0
const PLANET_REF_PERIOD: float = 1800.0
const MOON_REF_RADIUS: float = 1500.0
const MOON_REF_PERIOD: float = 480.0

const FIRST_ORBIT_GAP: float = 2200.0
const PLANET_GAP_MIN: float = 1800.0
const PLANET_GAP_MAX: float = 3200.0
const MOON_GAP: float = 900.0
const MOON_STEP: float = 800.0

# ---- Harmonized astronomical palette for blips / minimap ----
const COLOR_VOID := Color("#060b13")
const COLOR_RED_DWARF := Color("#e86343")
const COLOR_NEUTRON_STAR := Color("#78d8ff")
const COLOR_YELLOW_STAR := Color("#f5c754")
const COLOR_BLACK_HOLE := Color("#e88c48")
const COLOR_JUMP_GATE := Color("#4ee8c8")
const COLOR_EARTH_LIKE := Color("#54c788")
const COLOR_MERCURY_LIKE := Color("#c4b68c")
const COLOR_MOON := Color("#9fb0c2")
const COLOR_LAVA := Color("#e85d38")
const COLOR_DESERT := Color("#d89a56")
const COLOR_ICE := Color("#88d4ee")
const COLOR_GAS_GIANT := Color("#d98b5f")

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

const COLD_ZONE_WIDTH: float = 0.24
const STAR_PROFILES := {
	"red_dwarf":    {"lava_max": 0.224, "hab_min": 0.269, "hab_max": 0.483},
	"yellow_star":  {"lava_max": 0.259, "hab_min": 0.345, "hab_max": 0.603},
	"neutron_star": {"lava_max": 0.320, "hab_min": 0.420, "hab_max": 0.560},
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


func get_orbit_body_seed(system_seed: int, body_index: int) -> int:
	return hash([system_seed, "orbit_body", body_index])


# --------------------------------------------------
# STAR SYSTEM GENERATOR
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
		"neutron_star_system":
			_build_planetary_system(rng, bodies, system_seed, "neutron_star")
		_:
			_build_planetary_system(rng, bodies, system_seed, "yellow_star")

	return {
		"bodies": bodies,
		"system_type": system_type,
		"radius": SYSTEM_RADIUS,
	}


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
	var profile: Dictionary = STAR_PROFILES.get(star_type, STAR_PROFILES["yellow_star"])
	var star_radius := _body_diameter(star_type) * 0.5
	var moon_radius := _body_diameter("moon") * 0.5

	var life_left := 0
	if star_type == "red_dwarf" and rng.randf() < 0.7:
		life_left = rng.randi_range(1, 2)

	var planet_count := rng.randi_range(5, 9)
	var outer_edge := star_radius + FIRST_ORBIT_GAP

	for i in range(planet_count):
		var gap := rng.randf_range(PLANET_GAP_MIN, PLANET_GAP_MAX)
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

	if f <= lava_max:
		return "lava" if roll < 0.7 else "mercury_like"
	if f < hab_min:
		return "mercury_like" if roll < 0.6 else "desert"
	if f <= hab_max:
		if star_type == "red_dwarf" and life_left > 0 and roll < 0.75:
			return "earth_like"
		return "desert" if roll < 0.6 else "mercury_like"
	if f < hab_max + COLD_ZONE_WIDTH:
		if roll < 0.60: return "gas_giant"
		if roll < 0.85: return "ice"
		return "mercury_like"
	if roll < 0.55: return "ice"
	if roll < 0.90: return "gas_giant"
	return "mercury_like"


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
# CONVEX POLYGON MESH GALAXY GENERATOR (STRICTLY 5-7 VERTICES)
# --------------------------------------------------

func generate_galaxy_data(
	galaxy_index: int,
	system_count: int = 80,
	structure: GalaxyStructure = GalaxyStructure.AUTO
) -> Dictionary:
	var gal_seed := get_galaxy_seed(galaxy_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = gal_seed

	var resolved_structure: GalaxyStructure = structure
	if resolved_structure == GalaxyStructure.AUTO:
		var pool: Array[GalaxyStructure] = [
			GalaxyStructure.SPIRAL_THREE_ARMED,
			GalaxyStructure.TWIN_ARMED,
			GalaxyStructure.BARRED_SPIRAL,
			GalaxyStructure.FOUR_ARMED,
			GalaxyStructure.RING_HALO,
		]
		resolved_structure = pool[rng.randi_range(0, pool.size() - 1)]

	# 1. Sample organic sector sites along the selected galaxy morphology
	#    Index 0 is always the Galactic Core at Vector2.ZERO.
	var sites: PackedVector2Array = _sample_galaxy_sites(rng, resolved_structure, system_count)
	var active_count := sites.size()

	# 2. Surround outer arm edges with ghost clipping sites so Voronoi cells stay compact & organic
	var ghosts := _build_ghost_boundary_sites(rng, sites)
	var all_clip_sites := PackedVector2Array()
	all_clip_sites.append_array(sites)
	all_clip_sites.append_array(ghosts)

	# 3. Compute clipped convex Voronoi polygons + neighbor adjacency graph
	var raw_polys: Array[PackedVector2Array] = []
	var neighbors_list: Array[PackedInt32Array] = []
	raw_polys.resize(active_count)
	neighbors_list.resize(active_count)

	var max_clip_dist_sq := (SECTOR_MIN_SEP * 3.1) * (SECTOR_MIN_SEP * 3.1)
	var box_half := SECTOR_MIN_SEP * 2.1

	for i in range(active_count):
		var s := sites[i]
		var poly := PackedVector2Array([
			Vector2(s.x - box_half, s.y - box_half),
			Vector2(s.x + box_half, s.y - box_half),
			Vector2(s.x + box_half, s.y + box_half),
			Vector2(s.x - box_half, s.y + box_half),
		])

		# Sort nearby clipping sites by distance so nearest neighbors clip first
		var nearby: Array[Dictionary] = []
		for j in range(all_clip_sites.size()):
			if j == i:
				continue
			var d_sq := s.distance_squared_to(all_clip_sites[j])
			if d_sq <= max_clip_dist_sq:
				nearby.append({"idx": j, "d_sq": d_sq})
		nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d_sq"] < b["d_sq"])

		var nbs := PackedInt32Array()
		for entry in nearby:
			var j: int = entry["idx"]
			var o := all_clip_sites[j]
			var mid := (s + o) * 0.5
			var normal := o - s
			var clipped_res := _clip_polygon_halfplane(poly, mid, normal)
			poly = clipped_res["poly"]
			if clipped_res["touched"] and j < active_count:
				nbs.append(j)
			if poly.size() < 3:
				break

		# Guarantee strictly 5-7 vertices and strictly convex geometry
		poly = _enforce_5_to_7_convex(poly, s, SECTOR_MIN_SEP * 0.45)
		raw_polys[i] = poly
		neighbors_list[i] = nbs

	# 4. Curve every polygon's vertices (subtle channel inset + Quadratic Bezier filleting)
	#    and spawn each star system safely inside its curved convex cell.
	var sectors: Array[Dictionary] = []
	var systems: Array[Dictionary] = []

	# Pick the furthest outer sector for the Jump Gate
	var gate_idx := -1
	var max_dist_sq := -1.0
	for i in range(1, active_count):
		var d_sq := sites[i].length_squared()
		if d_sq > max_dist_sq:
			max_dist_sq = d_sq
			gate_idx = i

	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)

	var core_record: Dictionary = {}

	for i in range(active_count):
		var raw_poly: PackedVector2Array = raw_polys[i]
		var centroid := _polygon_centroid(raw_poly)
		var inset_poly := _inset_polygon(raw_poly, centroid, 0.945)
		var curved_poly := _curve_polygon_vertices(inset_poly, 0.25, 4)

		for v in curved_poly:
			min_pt = min_pt.min(v)
			max_pt = max_pt.max(v)

		var is_core := (i == 0)
		var inscribed_r := _inscribed_radius(raw_poly, centroid)
		var star_world_pos := Vector2.ZERO
		if not is_core:
			# Place star safely inside the polygon's interior while preserving >= 2 * SYSTEM_RADIUS spacing
			var jitter_r := minf(inscribed_r * 0.22, SECTOR_MIN_SEP * 0.08)
			var jitter_a := rng.randf() * TAU
			star_world_pos = centroid + Vector2(cos(jitter_a), sin(jitter_a)) * rng.randf_range(0.0, jitter_r)

		var sys_seed := hash([gal_seed, "sector_system", i])
		var sys_type := "yellow_star_system"
		var star_type := "yellow_star"

		if is_core:
			sys_type = "black_hole_system"
			star_type = "black_hole"
		elif i == gate_idx:
			sys_type = "jump_gate"
			star_type = "jump_gate"
		else:
			var roll := rng.randf()
			if roll < 0.11:
				sys_type = "black_hole_system"
				star_type = "black_hole"
			elif roll < 0.25:
				sys_type = "neutron_star_system"
				star_type = "neutron_star"
			elif roll < 0.56:
				sys_type = "red_dwarf_system"
				star_type = "red_dwarf"
			else:
				sys_type = "yellow_star_system"
				star_type = "yellow_star"

		var sector_name := "SAGITTARIUS CORE" if is_core else (
			"%s-%02d" % [SECTOR_PREFIXES[i % SECTOR_PREFIXES.size()], rng.randi_range(1, 99)]
		)
		var star_seed := get_orbit_body_seed(sys_seed, 0)

		var sector := {
			"id": i,
			"name": sector_name,
			"is_core": is_core,
			"type": sys_type,
			"star_type": star_type,
			"system_seed": sys_seed,
			"star_seed": star_seed,
			"world_pos": star_world_pos,
			"centroid": centroid,
			"raw_polygon": raw_poly,
			"curved_polygon": curved_poly,
			"vertex_count": raw_poly.size(),
			"neighbors": neighbors_list[i],
			"size_px": _body_diameter(star_type),
		}
		sectors.append(sector)

		if is_core:
			core_record = {
				"type": "black_hole",
				"world_pos": Vector2.ZERO,
				"size_px": 14.0 * BODY_UNIT,
				"seed": star_seed,
				"system_seed": sys_seed,
				"sector_id": 0,
			}
		else:
			systems.append(sector)

	var bounds := Rect2(min_pt, max_pt - min_pt).grow(SECTOR_MIN_SEP * 0.4)

	return {
		"galaxy_index": galaxy_index,
		"galaxy_seed": gal_seed,
		"structure": resolved_structure,
		"structure_name": STRUCTURE_NAMES.get(resolved_structure, "SPIRAL"),
		"sectors": sectors,
		"systems": systems,
		"core": core_record,
		"bounds": bounds,
	}


# --------------------------------------------------
# MORPHOLOGY SITE SAMPLERS
# --------------------------------------------------

func _sample_galaxy_sites(
	rng: RandomNumberGenerator,
	structure: GalaxyStructure,
	target_count: int
) -> PackedVector2Array:
	var sites := PackedVector2Array([Vector2.ZERO])
	var max_r := SECTOR_MIN_SEP * 5.6
	var global_rot := rng.randf() * TAU

	# Ring of 5-6 inner sectors around the galactic core
	var core_n := 6 if structure in [
		GalaxyStructure.SPIRAL_THREE_ARMED,
		GalaxyStructure.TWIN_ARMED,
		GalaxyStructure.RING_HALO,
	] else 5
	for k in range(core_n):
		var ang := global_rot + (TAU * float(k) / float(core_n)) + rng.randf_range(-0.16, 0.16)
		var r := SECTOR_MIN_SEP * rng.randf_range(1.04, 1.18)
		_try_append_site(sites, Vector2(cos(ang), sin(ang)) * r, SECTOR_MIN_SEP * 0.94)

	var attempts := 0
	while sites.size() < target_count + 1 and attempts < 5500:
		attempts += 1
		var p := Vector2.ZERO

		match structure:
			GalaxyStructure.SPIRAL_THREE_ARMED:
				var arm := rng.randi_range(0, 2)
				var t := pow(rng.randf_range(0.16, 1.0), 0.85)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (TAU * float(arm) / 3.0) + t * 2.95 + rng.randf_range(-0.34, 0.34)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.TWIN_ARMED:
				var arm := rng.randi_range(0, 1)
				var t := pow(rng.randf_range(0.14, 1.0), 0.86)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (PI * float(arm)) + t * 3.85 + rng.randf_range(-0.38, 0.38)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.BARRED_SPIRAL:
				if rng.randf() < 0.30:
					var local_bar := Vector2(
						rng.randf_range(-max_r * 0.48, max_r * 0.48),
						rng.randf_range(-SECTOR_MIN_SEP * 0.72, SECTOR_MIN_SEP * 0.72)
					)
					p = local_bar.rotated(global_rot)
				else:
					var arm := rng.randi_range(0, 1)
					var t := rng.randf()
					var ang_start := 0.0 if arm == 0 else PI
					var r := max_r * (0.42 + t * 0.58)
					var ang := global_rot + ang_start + t * 2.65 + rng.randf_range(-0.30, 0.30)
					p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.FOUR_ARMED:
				var arm := rng.randi_range(0, 3)
				var t := pow(rng.randf_range(0.16, 1.0), 0.85)
				var r := SECTOR_MIN_SEP * 1.1 + t * (max_r - SECTOR_MIN_SEP * 1.1)
				var ang := global_rot + (PI * 0.5 * float(arm)) + t * 2.35 + rng.randf_range(-0.27, 0.27)
				p = Vector2(cos(ang), sin(ang)) * r

			GalaxyStructure.RING_HALO:
				if rng.randf() < 0.78:
					var ang := rng.randf() * TAU
					var r := max_r * rng.randf_range(0.66, 0.98)
					p = Vector2(cos(ang), sin(ang)) * r
				else:
					var spoke := rng.randi_range(0, 2)
					var ang := global_rot + (TAU * float(spoke) / 3.0) + rng.randf_range(-0.18, 0.18)
					var r := max_r * rng.randf_range(0.26, 0.66)
					p = Vector2(cos(ang), sin(ang)) * r

		_try_append_site(sites, p, SECTOR_MIN_SEP)

	return sites


func _try_append_site(sites: PackedVector2Array, candidate: Vector2, min_sep: float) -> bool:
	var min_sq := min_sep * min_sep
	for existing in sites:
		if existing.distance_squared_to(candidate) < min_sq:
			return false
	sites.append(candidate)
	return true


func _build_ghost_boundary_sites(rng: RandomNumberGenerator, sites: PackedVector2Array) -> PackedVector2Array:
	var ghosts := PackedVector2Array()
	var active_clear_sq := (SECTOR_MIN_SEP * 0.96) * (SECTOR_MIN_SEP * 0.96)
	var ghost_clear_sq := (SECTOR_MIN_SEP * 0.72) * (SECTOR_MIN_SEP * 0.72)

	for s in sites:
		var base_a := rng.randf() * TAU
		for k in range(6):
			var a := base_a + float(k) * (TAU / 6.0)
			var g := s + Vector2(cos(a), sin(a)) * (SECTOR_MIN_SEP * 1.16)

			var ok := true
			for o in sites:
				if g.distance_squared_to(o) < active_clear_sq:
					ok = false
					break
			if not ok:
				continue
			for og in ghosts:
				if g.distance_squared_to(og) < ghost_clear_sq:
					ok = false
					break
			if ok:
				ghosts.append(g)

	return ghosts


# --------------------------------------------------
# CONVEX POLYGON CLIPPING, 5-7 ENFORCEMENT & CURVING
# --------------------------------------------------

func _clip_polygon_halfplane(poly: PackedVector2Array, origin: Vector2, normal: Vector2) -> Dictionary:
	var n := poly.size()
	if n < 3:
		return {"poly": PackedVector2Array(), "touched": false}

	var out := PackedVector2Array()
	var touched := false

	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var da := (a - origin).dot(normal)
		var db := (b - origin).dot(normal)
		var in_a := da <= 0.001
		var in_b := db <= 0.001

		if in_a and in_b:
			out.append(b)
		elif in_a and not in_b:
			touched = true
			var t := da / (da - db)
			out.append(a.lerp(b, t))
		elif not in_a and in_b:
			touched = true
			var t := da / (da - db)
			out.append(a.lerp(b, t))
			out.append(b)

	# Remove near-duplicate vertices
	var cleaned := PackedVector2Array()
	for p in out:
		if cleaned.is_empty() or cleaned[-1].distance_squared_to(p) > 4.0:
			cleaned.append(p)
	if cleaned.size() >= 2 and cleaned[0].distance_squared_to(cleaned[-1]) <= 4.0:
		cleaned.remove_at(cleaned.size() - 1)

	return {"poly": cleaned, "touched": touched}


func _enforce_5_to_7_convex(poly: PackedVector2Array, fallback_center: Vector2, fallback_r: float) -> PackedVector2Array:
	var pts: Array[Vector2] = []
	for p in poly:
		pts.append(p)

	if pts.size() < 3:
		for k in range(6):
			var a := TAU * float(k) / 6.0
			pts.append(fallback_center + Vector2(cos(a), sin(a)) * fallback_r)

	# Ensure consistent CCW winding
	if _signed_area_array(pts) < 0.0:
		pts.reverse()

	# Prune collinear or near-zero-turn vertices first
	var i := 0
	while i < pts.size() and pts.size() > 5:
		var n := pts.size()
		var a := pts[(i - 1 + n) % n]
		var b := pts[i]
		var c := pts[(i + 1) % n]
		var cross := (b - a).cross(c - b)
		if cross <= 1.0:
			pts.remove_at(i)
		else:
			i += 1

	# If > 7 vertices, remove the vertex contributing the smallest triangle area (strictly preserves convexity!)
	while pts.size() > 7:
		var best_i := 0
		var best_area := INF
		var n := pts.size()
		for idx in range(n):
			var a := pts[(idx - 1 + n) % n]
			var b := pts[idx]
			var c := pts[(idx + 1) % n]
			var area := absf((b - a).cross(c - a))
			if area < best_area:
				best_area = area
				best_i = idx
		pts.remove_at(best_i)

	# If < 5 vertices, bevel the widest corner slightly inward -> adds +1 vertex while guaranteeing convexity!
	while pts.size() < 5:
		var n := pts.size()
		var best_i := 0
		var best_span := -1.0
		for idx in range(n):
			var a := pts[(idx - 1 + n) % n]
			var b := pts[idx]
			var c := pts[(idx + 1) % n]
			var span := a.distance_to(b) + b.distance_to(c)
			if span > best_span:
				best_span = span
				best_i = idx
		var a := pts[(best_i - 1 + n) % n]
		var b := pts[best_i]
		var c := pts[(best_i + 1) % n]
		var p1 := b.lerp(a, 0.16)
		var p2 := b.lerp(c, 0.16)
		pts[best_i] = p1
		pts.insert(best_i + 1, p2)

	return PackedVector2Array(pts)


func _inset_polygon(poly: PackedVector2Array, centroid: Vector2, factor: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly.size())
	for i in range(poly.size()):
		out[i] = centroid.lerp(poly[i], factor)
	return out


func _curve_polygon_vertices(poly: PackedVector2Array, round_ratio: float = 0.25, steps: int = 4) -> PackedVector2Array:
	var n := poly.size()
	if n < 3:
		return poly

	var r := clampf(round_ratio, 0.05, 0.45)
	var curved := PackedVector2Array()

	for i in range(n):
		var prev := poly[(i - 1 + n) % n]
		var curr := poly[i]
		var next := poly[(i + 1) % n]

		var p0 := curr.lerp(prev, r)
		var p2 := curr.lerp(next, r)

		for s in range(steps + 1):
			var t := float(s) / float(steps)
			var u := 1.0 - t
			# Quadratic Bezier: (1-t)^2 * p0 + 2(1-t)t * curr + t^2 * p2
			var q := (u * u) * p0 + (2.0 * u * t) * curr + (t * t) * p2
			curved.append(q)

	return curved


func _signed_area_array(pts: Array[Vector2]) -> float:
	var area := 0.0
	var n := pts.size()
	for i in range(n):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


func _polygon_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for p in poly:
		sum += p
	return sum / float(poly.size())


func _inscribed_radius(poly: PackedVector2Array, center: Vector2) -> float:
	var min_d := INF
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var ab := b - a
		var len_sq := ab.length_squared()
		if len_sq < 0.001:
			continue
		var t := clampf((center - a).dot(ab) / len_sq, 0.0, 1.0)
		var closest := a + ab * t
		min_d = minf(min_d, center.distance_to(closest))
	return min_d if min_d < INF else SECTOR_MIN_SEP * 0.3
