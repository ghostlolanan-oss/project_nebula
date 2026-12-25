class_name PirateTurretAsteroidCluster
extends Node2D

signal cluster_cleared(cluster: Node2D)

const ASTEROID_SCENE: PackedScene = preload("res://Asteroid.tscn")
const PIRATE_TURRET_SCENE: PackedScene = preload("res://scenes/ships/PirateAsteroidTurret.tscn")
const PirateAsteroidTurretScript = preload("res://scenes/ships/pirate_asteroid_turret.gd")

@export_group("Fortified Pirate Asteroid")
## Single fortified chunky LARGE asteroid carrying ONE centerpiece PirateAsteroidTurret
@export var min_turret_asteroids: int = 1
@export var max_turret_asteroids: int = 1
@export var escort_asteroid_count: int = 0
@export var cluster_radius: float = 220.0
@export var min_asteroid_spacing: float = 280.0
## Minimum solid interior rock radius (world px) required underneath the 96x96 turret anchor
@export var min_turret_pad_radius_world: float = 32.0
@export var fortified_asteroid_health: float = 120.0

@export_group("Planet Orbit")
@export var orbit_enabled: bool = false
@export var orbit_radius: float = 950.0
@export var orbit_speed: float = 0.022
@export var orbit_angle: float = 0.0
## Softly pulls drifting fortified rock back toward its orbital slot so it keeps guarding the planet
@export var tether_stiffness: float = 0.20

@export_group("Background Decor Asteroids")
@export var bg_asteroid_count: int = 5
@export var bg_radius_multiplier: float = 1.45
@export var bg_tint: Color = Color(0.50, 0.52, 0.58, 0.38)
@export var bg_z_index: int = -1

var cluster_seed: int = 0
var star_world_pos: Vector2 = Vector2.ZERO
var cluster_zone: String = "goldilocks"
var host_planet_type: String = ""
var star_type: String = "red_dwarf"
var is_cleared: bool = false

var _bg_container: Node2D
var _asteroid_container: Node2D
var _bg_asteroids: Array[Dictionary] = []
var _tethered_asteroids: Array[Dictionary] = [] # {"node": Asteroid, "slot": Vector2}
var _active_turrets: Array = []
var _star_light_timer: float = 0.0


## Call BEFORE add_child() when attaching to an uninhabited planet's body_node in space_world.gd
func configure_orbit(
	p_seed: int,
	p_star_world_pos: Vector2,
	p_planet_radius: float,
	p_orbit_gap: float = 340.0,
	p_orbit_angle: float = 0.0,
	p_orbit_speed: float = 0.022,
	p_zone: String = "goldilocks",
	p_planet_type: String = "",
	p_star_type: String = "red_dwarf"
) -> void:
	cluster_seed = p_seed
	star_world_pos = p_star_world_pos
	orbit_enabled = true
	orbit_radius = p_planet_radius + p_orbit_gap
	orbit_angle = p_orbit_angle
	orbit_speed = p_orbit_speed
	cluster_zone = p_zone
	host_planet_type = p_planet_type
	star_type = p_star_type
	position = Vector2.from_angle(orbit_angle) * orbit_radius


func _ready() -> void:
	if cluster_seed == 0:
		cluster_seed = randi()

	_bg_container = get_node_or_null("BackgroundChunks") as Node2D
	if _bg_container == null:
		_bg_container = Node2D.new()
		_bg_container.name = "BackgroundChunks"
		add_child(_bg_container)
	_bg_container.z_index = bg_z_index
	_bg_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg_container.modulate = bg_tint

	_asteroid_container = get_node_or_null("FortifiedAsteroids") as Node2D
	if _asteroid_container == null:
		_asteroid_container = Node2D.new()
		_asteroid_container.name = "FortifiedAsteroids"
		add_child(_asteroid_container)
	_asteroid_container.z_index = 0

	var rng := RandomNumberGenerator.new()
	rng.seed = cluster_seed

	_spawn_background_asteroids(rng)
	_spawn_fortified_asteroids(rng)


func _process(delta: float) -> void:
	if orbit_enabled:
		orbit_angle = wrapf(orbit_angle + orbit_speed * delta, 0.0, TAU)
		position = Vector2.from_angle(orbit_angle) * orbit_radius

	var max_bg_dist: float = cluster_radius * bg_radius_multiplier
	for data in _bg_asteroids:
		var raw_bg: Variant = data.get("node")
		if not is_instance_valid(raw_bg):
			continue
		var node := raw_bg as Node2D
		node.rotation += float(data["rot_speed"]) * delta
		node.position += (data["velocity"] as Vector2) * delta
		if node.position.length() > max_bg_dist:
			node.position = -node.position.normalized() * (max_bg_dist * 0.94)

	_star_light_timer += delta
	if _star_light_timer >= 0.25:
		_star_light_timer = 0.0
		for child in _asteroid_container.get_children():
			if child is Asteroid and is_instance_valid(child):
				(child as Asteroid).update_star_light(star_world_pos)


func _physics_process(delta: float) -> void:
	for i in range(_tethered_asteroids.size() - 1, -1, -1):
		var entry: Dictionary = _tethered_asteroids[i]
		var raw_ast: Variant = entry.get("node")
		if not is_instance_valid(raw_ast):
			_tethered_asteroids.remove_at(i)
			continue
		var ast := raw_ast as Asteroid
		# Only tether the rock while its turret is still active; once destroyed, let it drift/mine freely!
		if not ast.is_turret_protected():
			continue
		var slot: Vector2 = entry["slot"]
		var offset: Vector2 = slot - ast.position
		if offset.length_squared() > 900.0: # > 30 px from orbital slot
			ast.linear_velocity += offset * tether_stiffness * delta
			ast.linear_velocity = ast.linear_velocity.limit_length(24.0)


func _spawn_fortified_asteroids(rng: RandomNumberGenerator) -> void:
	var turret_count: int = rng.randi_range(mini(min_turret_asteroids, max_turret_asteroids), maxi(min_turret_asteroids, max_turret_asteroids))
	var placed_positions: Array[Vector2] = []

	for i in range(turret_count):
		var slot_pos: Vector2 = Vector2.ZERO if turret_count == 1 else _find_valid_position(rng, placed_positions, cluster_radius * 0.78, min_asteroid_spacing)
		placed_positions.append(slot_pos)

		var asteroid := _spawn_chunky_turret_asteroid(rng, slot_pos)
		if asteroid == null:
			continue

		_tethered_asteroids.append({
			"node": asteroid,
			"slot": slot_pos,
		})

	for _j in range(escort_asteroid_count):
		var cover_pos: Vector2 = _find_valid_position(rng, placed_positions, cluster_radius * 0.92, min_asteroid_spacing * 0.75)
		placed_positions.append(cover_pos)

		var cover := ASTEROID_SCENE.instantiate() as Asteroid
		if cover == null:
			continue
		cover.size_tier = Asteroid.SizeTier.MEDIUM
		cover.health = 42.0
		cover.asteroid_variant = _pick_variant(rng)
		cover.system_star_type = star_type
		cover.asteroid_seed = rng.randi()
		cover.star_world_pos = star_world_pos
		cover.position = cover_pos
		_asteroid_container.add_child(cover)
		if cover.has_method(&"reset_physics_interpolation"):
			cover.reset_physics_interpolation()
		cover.update_star_light(star_world_pos)
		cover.linear_velocity = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 9.0)


func _spawn_chunky_turret_asteroid(rng: RandomNumberGenerator, slot_pos: Vector2) -> Asteroid:
	var asteroid := ASTEROID_SCENE.instantiate() as Asteroid
	if asteroid == null:
		return null

	asteroid.size_tier = Asteroid.SizeTier.LARGE
	asteroid.force_chunky_shape = true
	asteroid.start_turret_protected = true
	asteroid.health = fortified_asteroid_health
	asteroid.asteroid_variant = _pick_variant(rng)
	asteroid.system_star_type = star_type
	asteroid.asteroid_seed = rng.randi()
	asteroid.star_world_pos = star_world_pos
	asteroid.position = slot_pos
	asteroid.min_spin_speed = 0.03
	asteroid.max_spin_speed = 0.09

	_asteroid_container.add_child(asteroid)
	if asteroid.has_method(&"reset_physics_interpolation"):
		asteroid.reset_physics_interpolation()

	var mount: Dictionary = asteroid.find_single_turret_mount(min_turret_pad_radius_world)
	var rerolls: int = 0
	while not bool(mount.get("valid", false)) and rerolls < 6:
		rerolls += 1
		asteroid.asteroid_seed = rng.randi()
		asteroid.generate_asteroid()
		mount = asteroid.find_single_turret_mount(min_turret_pad_radius_world)

	asteroid.update_star_light(star_world_pos)
	asteroid.linear_velocity = Vector2.ZERO

	if bool(mount.get("valid", false)):
		var turret := PIRATE_TURRET_SCENE.instantiate() as PirateAsteroidTurretScript
		if turret != null:
			turret.position = mount["local_pos"] as Vector2
			turret.rotation = rng.randf_range(0.0, TAU)
			turret.bind_to_asteroid(asteroid, int(mount["chunk_id"]))
			asteroid.add_child(turret)
			asteroid.register_mounted_turret(turret, int(mount["chunk_id"]))
			turret.turret_destroyed.connect(_on_turret_destroyed)
			_active_turrets.append(turret)
		else:
			asteroid.set_turret_protection(false)
	else:
		asteroid.set_turret_protection(false)

	return asteroid


func _spawn_background_asteroids(rng: RandomNumberGenerator) -> void:
	var max_r: float = cluster_radius * bg_radius_multiplier
	var placed: Array[Vector2] = []
	for _i in range(bg_asteroid_count):
		var ast := ASTEROID_SCENE.instantiate() as Asteroid
		if ast == null:
			continue
		ast.is_background_decor = true
		var roll: float = rng.randf()
		if roll < 0.55:
			ast.size_tier = Asteroid.SizeTier.SMALL
		else:
			ast.size_tier = Asteroid.SizeTier.MEDIUM
		var pos: Vector2 = _find_valid_position(rng, placed, max_r, 120.0)
		placed.append(pos)
		ast.asteroid_seed = rng.randi()
		ast.star_world_pos = star_world_pos
		ast.position = pos
		ast.rotation = rng.randf() * TAU
		_bg_container.add_child(ast)
		ast.update_star_light(star_world_pos)
		_bg_asteroids.append({
			"node": ast,
			"rot_speed": rng.randf_range(-0.12, 0.12),
			"velocity": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 7.0),
		})


func _pick_variant(rng: RandomNumberGenerator) -> Asteroid.AsteroidVariant:
	var roll: float = rng.randf()
	if cluster_zone == "frost":
		if roll < 0.45:
			return Asteroid.AsteroidVariant.ICY
		elif roll < 0.85:
			return Asteroid.AsteroidVariant.ROCKY
		return Asteroid.AsteroidVariant.METALLIC_SILVER
	if roll < 0.72:
		return Asteroid.AsteroidVariant.ROCKY
	elif roll < 0.88:
		return Asteroid.AsteroidVariant.METALLIC_SILVER
	return Asteroid.AsteroidVariant.ICY


func _find_valid_position(
	rng: RandomNumberGenerator,
	existing: Array[Vector2],
	max_radius: float,
	min_spacing: float
) -> Vector2:
	for _attempt in range(32):
		var ang: float = rng.randf() * TAU
		var dist: float = sqrt(rng.randf()) * max_radius
		var cand := Vector2(cos(ang), sin(ang)) * dist
		var ok: bool = true
		for p in existing:
			if cand.distance_to(p) < min_spacing:
				ok = false
				break
		if ok:
			return cand
	return Vector2.from_angle(rng.randf() * TAU) * (max_radius * 0.75)


func _on_turret_destroyed(turret: Node2D) -> void:
	_active_turrets.erase(turret)
	for i in range(_active_turrets.size() - 1, -1, -1):
		if not is_instance_valid(_active_turrets[i]):
			_active_turrets.remove_at(i)
	if _active_turrets.is_empty() and not is_cleared:
		is_cleared = true
		cluster_cleared.emit(self)


func get_active_turret_count() -> int:
	var alive: int = 0
	for raw_t in _active_turrets:
		if not is_instance_valid(raw_t):
			continue
		var t := raw_t as Node2D
		if t != null and not bool(t.get(&"is_destroyed")):
			alive += 1
	return alive
