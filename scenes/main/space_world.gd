extends Node2D

@onready var galaxy_container: Node2D = $GalaxyContainer
@onready var world_container: Node2D = $WorldContainer
@onready var player_ship: CharacterBody2D = $PlayerShip
@onready var minimap: TextureRect = $HUD/MinimapDisplay

const ASTEROID_SCENE = preload("res://Asteroid.tscn")
const CELESTIAL_BODY_SCENE = preload("res://scenes/celestial_body.tscn")
const MARKER_BODY := {
	"yellow_star_system": "yellow_star",
	"red_dwarf_system": "red_dwarf",
	"black_hole_system": "black_hole",
	"jump_gate": "jump_gate",
}

# Size of the (mostly invisible) galaxy-level marker sprites, world units.
const GALAXY_MARKER_SIZE: float = 6000.0

# A body is spawned once its surface is within the stream radius of the ship and
# freed once it is further than stream radius * unload_margin. The radius grows
# with camera zoom-out so you never see bodies pop in, capped by max_stream_radius.
@export var min_stream_radius: float = 5000.0
@export var max_stream_radius: float = 16000.0
@export var unload_margin: float = 1.3
@export var streaming_interval: float = 0.25
@export var system_cache_limit: int = 24

# ---- Orbits ----
# Seconds of universe time per real second. 1 = normal; raise it to debug orbits.
@export var orbit_time_scale: float = 1.0

# ---- Camera Zoom ----
@export_group("Camera Zoom")
@export var zoom_in_level: float = 2.0
@export var default_zoom: float = 1.0
@export var zoom_out_level: float = 0.5

var universe_time: float = 0.0
var system_records: Array = []
var galaxy_markers: Array[Node2D] = []
var streaming_timer: float = 0.0

var _cam: Camera2D
var _zoom_levels: Array[float] = []
var _zoom_index: int = 0

@export_group("Star Lighting")
@export var star_light_base_energy: float = 1.65
@export var star_light_close_boost: float = 0.75
@export var star_light_height: float = 160.0

var _star_light: PointLight2D
var _active_star_pos: Vector2 = Vector2.ZERO
var _active_star_type: String = "yellow_star_system"

# system_seed -> generated system data. Pure function of the seed, so keeping it
# is just a cache: bodies keep their identity/appearance no matter how often they
# are streamed in and out.
var system_cache: Dictionary = {}
# system_seed -> Node2D that parents that system's live bodies (placed at the star)
var system_roots: Dictionary = {}
# system_seed -> { body_index -> { "node": Node2D, "visual": CelestialBody or null } }
var live_bodies: Dictionary = {}


func _ready() -> void:

	UniverseGenerator.set_universe_seed(98765)

	var galaxy_data: Dictionary = UniverseGenerator.generate_galaxy_data(0, 45)
	system_records = galaxy_data["systems"]

	_spawn_galaxy_markers(system_records, galaxy_data["core"])

	minimap.setup_minimap(player_ship, self)

	player_ship.global_position = _find_start_position()
	_setup_camera_zoom()
	_setup_star_light()

	_update_streaming()
	spawn_test_asteroid_field()

	print("Galaxy generated: ", system_records.size(), " systems")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step_zoom(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step_zoom(-1)
	elif event.is_action_pressed("zoom_in"):
		step_zoom(1)
	elif event.is_action_pressed("zoom_out"):
		step_zoom(-1)


func _process(delta: float) -> void:
	universe_time += delta * orbit_time_scale
	_update_live_orbits(false)
	_update_star_light()

	streaming_timer += delta
	if streaming_timer >= streaming_interval:
		streaming_timer = 0.0
		_update_streaming()
		_update_live_orbits(true)


# --------------------------------------------------
# FIXED CAMERA ZOOM
# --------------------------------------------------

func _setup_camera_zoom() -> void:
	_cam = player_ship.get_node_or_null("Camera2D") as Camera2D
	if _cam == null:
		_cam = get_viewport().get_camera_2d()

	var raw: Array[float] = [zoom_out_level, default_zoom, zoom_in_level]
	raw.sort()
	_zoom_levels.clear()
	for z in raw:
		var clamped_z := maxf(z, 0.05)
		if _zoom_levels.is_empty() or not is_equal_approx(_zoom_levels[-1], clamped_z):
			_zoom_levels.append(clamped_z)

	var target_default := maxf(default_zoom, 0.05)
	_zoom_index = 0
	for i in range(_zoom_levels.size()):
		if is_equal_approx(_zoom_levels[i], target_default):
			_zoom_index = i
			break

	_apply_zoom()


func step_zoom(delta_steps: int) -> void:
	if _zoom_levels.is_empty():
		return
	_zoom_index = clampi(_zoom_index + delta_steps, 0, _zoom_levels.size() - 1)
	_apply_zoom()


func _apply_zoom() -> void:
	if _cam == null or _zoom_levels.is_empty():
		return
	var z := _zoom_levels[_zoom_index]
	_cam.zoom = Vector2(z, z)


# --------------------------------------------------
# START POSITION
# --------------------------------------------------

# Park the ship just outside the first planet of the first real planetary system.
func _find_start_position() -> Vector2:
	for record in system_records:
		if record["type"] != "yellow_star_system" and record["type"] != "red_dwarf_system":
			continue

		var sys_pos: Vector2 = record["world_pos"]
		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions := UniverseGenerator.get_body_positions(bodies, universe_time)

		if bodies.size() > 1:
			var planet: Dictionary = bodies[1]
			var planet_pos := positions[1]
			var away := planet_pos.normalized()
			return sys_pos + planet_pos + away * (float(planet["size_px"]) * 0.5 + 600.0)

		return sys_pos + Vector2(8000.0, 0.0)

	return Vector2.ZERO


# --------------------------------------------------
# GALAXY MARKER GENERATION
# --------------------------------------------------

func _spawn_galaxy_markers(systems: Array, core: Dictionary) -> void:

	galaxy_markers.clear()

	for system in systems:

		var marker := Node2D.new()
		marker.name = system["type"] + "_" + str(system["system_seed"])
		marker.position = system["world_pos"]
		marker.z_index = -10

		var sprite := Sprite2D.new()
		sprite.texture = _get_marker_texture(system["type"])
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * (GALAXY_MARKER_SIZE / 8.0)

		marker.add_child(sprite)
		galaxy_container.add_child(marker)
		galaxy_markers.append(marker)

	# Create the galactic black hole.
	var core_node := Node2D.new()
	core_node.name = "GalacticCore"
	core_node.position = core["world_pos"]
	core_node.z_index = -10

	var black_hole := CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
	core_node.add_child(black_hole)
	black_hole.setup(core, Vector2.ZERO)

	galaxy_container.add_child(core_node)
	galaxy_container.visible = true


func _get_marker_texture(system_type: String) -> Texture2D:
	var color := Color.WHITE

	match system_type:
		"yellow_star_system":
			color = Color(1.0, 0.851, 0.0, 0.0)
		"red_dwarf_system":
			color = Color(1.0, 0.0, 0.0, 0.0)
		"black_hole_system":
			color = Color(0.6, 0.0, 1.0, 0.0)
		"jump_gate":
			color = Color(0.0, 1.0, 1.0)

	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(color)

	return ImageTexture.create_from_image(img)


# --------------------------------------------------
# SYSTEM DATA CACHE
# --------------------------------------------------

func _get_system_data(record: Dictionary) -> Dictionary:
	var system_seed: int = record["system_seed"]

	if not system_cache.has(system_seed):
		system_cache[system_seed] = UniverseGenerator.generate_system_data(
			system_seed,
			record["type"]
		)
		_trim_system_cache()

	return system_cache[system_seed]


func _trim_system_cache() -> void:
	if system_cache.size() <= system_cache_limit:
		return

	# Oldest first; never evict a system that has live bodies.
	for cached_seed in system_cache.keys():
		if system_cache.size() <= system_cache_limit:
			break
		if not live_bodies.has(cached_seed):
			system_cache.erase(cached_seed)


# --------------------------------------------------
# STREAMING  (centred on the player, not on any star)
# --------------------------------------------------

func _stream_radius() -> float:
	var radius := min_stream_radius

	var cam := get_viewport().get_camera_2d()
	if cam != null:
		var half_view := get_viewport_rect().size / cam.zoom * 0.5
		radius = maxf(radius, half_view.length() * 1.15)

	return minf(radius, max_stream_radius)


func _update_streaming() -> void:
	var player_pos := player_ship.global_position
	var load_radius := _stream_radius()
	var unload_radius := load_radius * unload_margin

	for record in system_records:
		var system_seed: int = record["system_seed"]
		var sys_pos: Vector2 = record["world_pos"]

		# Whole system is out of range: nothing in it can be within range.
		if player_pos.distance_to(sys_pos) > UniverseGenerator.SYSTEM_RADIUS + unload_radius:
			if live_bodies.has(system_seed):
				_release_system(system_seed)
			continue

		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions := UniverseGenerator.get_body_positions(bodies, universe_time)

		for body in bodies:
			var index: int = body["index"]
			var surface_dist := (
				player_pos.distance_to(sys_pos + positions[index])
				- float(body["size_px"]) * 0.5
			)
			var is_live: bool = live_bodies.has(system_seed) and live_bodies[system_seed].has(index)

			if not is_live and surface_dist <= load_radius:
				_spawn_body(record, body, positions[index])
			elif is_live and surface_dist >= unload_radius:
				_despawn_body(system_seed, index)


# Move every live body along its orbit. Cheap: only systems with live bodies.
func _update_live_orbits(update_light: bool) -> void:
	for system_seed in live_bodies:
		var data: Dictionary = system_cache[system_seed]
		var positions := UniverseGenerator.get_body_positions(data["bodies"], universe_time)
		var entries: Dictionary = live_bodies[system_seed]

		for index in entries:
			var entry: Dictionary = entries[index]
			(entry["node"] as Node2D).position = positions[index]

			if update_light and entry["visual"] != null:
				# The star sits at the system origin, so "towards the star" is just -position.
				(entry["visual"] as CelestialBody).set_light_direction(
					(-positions[index]).normalized()
				)


# --------------------------------------------------
# CELESTIAL BODY SPAWNING
# --------------------------------------------------

func _get_system_root(record: Dictionary) -> Node2D:
	var system_seed: int = record["system_seed"]

	if system_roots.has(system_seed):
		return system_roots[system_seed]

	var root := Node2D.new()
	root.name = "System_" + str(system_seed)
	root.position = record["world_pos"]   # the star's position; bodies are local to it
	world_container.add_child(root)

	system_roots[system_seed] = root
	live_bodies[system_seed] = {}
	return root


func _spawn_body(record: Dictionary, body: Dictionary, local_pos: Vector2) -> void:
	var system_seed: int = record["system_seed"]
	var root := _get_system_root(record)

	var body_type: String = body["type"]
	var size: float = body["size_px"]

	var body_node := Node2D.new()
	body_node.name = "%s_%d" % [body_type, int(body["seed"])]
	body_node.position = local_pos

	var visual: CelestialBody = null
	if CelestialBody.RECIPES.has(body_type):
		visual = CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
		body_node.add_child(visual)
		visual.setup(body, (-local_pos).normalized())

	var interact_area := Area2D.new()
	var col_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = (size * 0.5) + 120.0
	col_shape.shape = circle
	interact_area.add_child(col_shape)
	interact_area.body_entered.connect(_on_body_approached.bind(body))
	body_node.add_child(interact_area)

	root.add_child(body_node)
	live_bodies[system_seed][int(body["index"])] = {
		"node": body_node,
		"visual": visual,
	}


func _despawn_body(system_seed: int, index: int) -> void:
	var entries: Dictionary = live_bodies[system_seed]
	(entries[index]["node"] as Node2D).queue_free()
	entries.erase(index)

	if entries.is_empty():
		_release_system(system_seed)


func _release_system(system_seed: int) -> void:
	if system_roots.has(system_seed):
		(system_roots[system_seed] as Node2D).queue_free()
		system_roots.erase(system_seed)
	live_bodies.erase(system_seed)


func _on_body_approached(entering_node: Node2D, body_data: Dictionary) -> void:
	if entering_node == player_ship:
		print("Approaching ", body_data["type"], " | Seed: ", body_data["seed"])


# --------------------------------------------------
# RADAR  (queried by the minimap every frame)
# --------------------------------------------------
# Returns one dictionary per blip:
#   pos, kind ("system" | "star" | "planet" | "moon" | "gate"), color,
#   and for planets/moons also orbit_center + orbit_radius (to draw the orbit ring).
#
# Blips come from generated DATA, not from spawned nodes, so planets show up on
# the radar long before they are streamed in (and keep moving while unloaded).
func get_radar_contacts(
	center: Vector2,
	radar_range: float,
	show_bodies: bool,
	show_moons: bool
) -> Array:
	var contacts: Array = []
	var half := radar_range * 0.5

	for record in system_records:
		var sys_pos: Vector2 = record["world_pos"]
		var dist := center.distance_to(sys_pos)
		var sys_type: String = record["type"]

		var detailed: bool = (
			show_bodies
			and sys_type != "jump_gate"
			and dist <= half * 1.42 + UniverseGenerator.SYSTEM_RADIUS
		)

		if not detailed:
			if dist <= half * 1.5:
				var marker_type: String = MARKER_BODY.get(sys_type, "yellow_star")
				contacts.append({
					"pos": sys_pos,
					"kind": "gate" if sys_type == "jump_gate" else "system",
					"color": UniverseGenerator.BODY_COLOR[marker_type],
				})
			continue

		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions := UniverseGenerator.get_body_positions(bodies, universe_time)

		for body in bodies:
			var body_class: String = body["class"]
			if body_class == "moon" and not show_moons:
				continue

			var index: int = body["index"]
			var contact := {
				"pos": sys_pos + positions[index],
				"kind": body_class,
				"color": UniverseGenerator.BODY_COLOR[body["type"]],
			}
			if body["parent"] >= 0:
				contact["orbit_center"] = sys_pos + positions[int(body["parent"])]
				contact["orbit_radius"] = float(body["orbit_radius"])
			contacts.append(contact)

	return contacts


# --------------------------------------------------
# TEST ASTEROIDS
# --------------------------------------------------

func spawn_test_asteroid_field() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var asteroid_count := 15
	var spawn_radius := 2500.0

	for i in range(asteroid_count):
		var asteroid := ASTEROID_SCENE.instantiate() as Asteroid
		if asteroid == null:
			continue

		# Pick a discrete render tier (256x256, 128x128, or 64x64) with matching health
		var roll := rng.randf()
		if roll < 0.35:
			asteroid.size_tier = Asteroid.SizeTier.LARGE
			asteroid.health = 96.0
		elif roll < 0.75:
			asteroid.size_tier = Asteroid.SizeTier.MEDIUM
			asteroid.health = 40.0
		else:
			asteroid.size_tier = Asteroid.SizeTier.SMALL
			asteroid.health = 20.0

		# Set seed, tier, and health BEFORE add_child() so _ready() generates with them
		asteroid.asteroid_seed = rng.randi()

		var angle := rng.randf_range(0.0, TAU)
		var distance := rng.randf_range(700.0, spawn_radius)
		var offset := Vector2.RIGHT.rotated(angle) * distance

		world_container.add_child(asteroid)

		asteroid.global_position = player_ship.global_position + offset
		asteroid.update_star_light(_active_star_pos)

		var drift := Vector2.RIGHT.rotated(rng.randf_range(0.0, TAU))
		asteroid.linear_velocity = drift * rng.randf_range(10.0, 45.0)

	print("Spawned ", asteroid_count, " test asteroids")

# --------------------------------------------------
# STAR LIGHTING (LAYER 2 NORMAL-MAPPED SHIPS)
# --------------------------------------------------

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
	_star_light.name = "StarLight"
	_star_light.texture = tex
	_star_light.texture_scale = 8.0 # 2048px span -> uniform plateau over player & nearby ships
	_star_light.height = star_light_height
	_star_light.blend_mode = Light2D.BLEND_MODE_ADD
	_star_light.range_item_cull_mask = 2 # ONLY lights ships on Light Mask Layer 2
	add_child(_star_light)

	_refresh_nearest_star()
	_update_star_light()


func _refresh_nearest_star() -> void:
	if player_ship == null or system_records.is_empty():
		return

	var ship_pos := player_ship.global_position
	var best_dist_sq := INF
	for record in system_records:
		if record["type"] == "jump_gate":
			continue
		var d_sq := ship_pos.distance_squared_to(record["world_pos"])
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			_active_star_pos = record["world_pos"]
			_active_star_type = record["type"]


func _update_star_light() -> void:
	if _star_light == null or player_ship == null:
		return

	_refresh_nearest_star()

	var to_star := _active_star_pos - player_ship.global_position
	var dist := to_star.length()
	var dir := to_star / maxf(dist, 0.001) if dist > 0.01 else Vector2.UP

	# Keep light 320px toward the star (or directly at star center when flying right over it)
	_star_light.global_position = player_ship.global_position + dir * minf(dist, 320.0)

	# Tint by star type
	match _active_star_type:
		"red_dwarf_system":
			_star_light.color = Color(1.0, 0.62, 0.44)
		"black_hole_system":
			_star_light.color = Color(1.0, 0.72, 0.48)
		_:
			_star_light.color = Color(1.0, 0.94, 0.78)

	# Brighten smoothly when flying close to the star; dim slightly in deep interstellar space
	var proximity := clampf(1.0 - (dist / UniverseGenerator.SYSTEM_RADIUS), 0.0, 1.0)
	_star_light.energy = star_light_base_energy * (0.45 + 0.55 * proximity) + pow(proximity, 3.0) * star_light_close_boost
