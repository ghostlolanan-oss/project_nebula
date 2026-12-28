extends Node2D

var space_bg: SpaceBackground


func _setup_space_background() -> void:
	space_bg = get_node_or_null("SpaceBackground") as SpaceBackground
	if space_bg == null:
		space_bg = SpaceBackground.new()
		space_bg.name = "SpaceBackground"
		add_child(space_bg)

	if _cam != null:
		space_bg.set_target_camera(_cam)

	_register_sectors_with_background(galaxy_data["sectors"])


func _register_sectors_with_background(sectors: Array) -> void:
	var bg_systems: Array[Dictionary] = []
	for s in sectors:
		bg_systems.append({
			"position": s["world_pos"],
			"seed": int(s["system_seed"]),
		})
	space_bg.configure_star_systems(bg_systems)


@onready var galaxy_container: Node2D = $GalaxyContainer
@onready var world_container: Node2D = $WorldContainer
@onready var player_ship: CharacterBody2D = $PlayerShip
@onready var minimap: TextureRect = $HUD/MinimapDisplay
@onready var pda_ui: GamePDA = $HUD/GamePDA

const ASTEROID_SCENE = preload("res://asteroid.tscn")
const CELESTIAL_BODY_SCENE = preload("res://scenes/celestial_body.tscn")
const MARKER_BODY := {
	"red_dwarf_system": "red_dwarf",
	"brown_dwarf_system": "brown_dwarf",
	"neutron_star_system": "neutron_star",
	"black_hole_system": "black_hole",
	"jump_gate": "jump_gate",
}

const GALAXY_MARKER_SIZE: float = 6000.0

@export_group("Quests")
@export var populated_planet_scene: PackedScene = preload("res://PopulatedPlanetOverlay.tscn")

@export_group("Asteroid Clusters")
@export var asteroid_cluster_scene: PackedScene
@export var spawn_test_asteroids_on_start: bool = false
@export var cluster_respawn_time: float = 600.0 # 10 minutes after depletion

@export_group("Pirate Turret Clusters (Testing)")
const PirateTurretClusterScript = preload("res://scenes/asteroids/pirate_turret_asteroid_cluster.gd")
@export var pirate_turret_cluster_scene: PackedScene = preload("res://scenes/asteroids/PirateTurretAsteroidCluster.tscn")
@export var spawn_test_pirate_turret_clusters: bool = true
@export var max_test_pirate_planets_in_start_system: int = 2
@export var pirate_turret_clusters_per_planet: int = 2
@export var pirate_cluster_orbit_gap: float = 340.0

const PIRATE_OUTPOST_SCENE_PATH := "res://scenes/stations/PirateOutpostStation.tscn"

@export_group("Pirate Outpost Stations")
@export var pirate_outpost_scene: PackedScene = null
@export var spawn_pirate_outpost_in_start_sector: bool = true
@export var pirate_outpost_visual_radius: float = 360.0

@export_group("Galaxy Generation")
@export var universe_seed: int = 98765
@export var galaxy_system_count: int = 80
@export var galaxy_structure: UniverseGenerator.GalaxyStructure = UniverseGenerator.GalaxyStructure.SPIRAL_THREE_ARMED

@export_group("Streaming")
@export var min_stream_radius: float = 5000.0
@export var max_stream_radius: float = 16000.0
@export var unload_margin: float = 1.3
@export var streaming_interval: float = 0.25
@export var system_cache_limit: int = 24

@export_group("Celestial Controls")
@export var live_sync_celestial_controls: bool = false
@export_range(0.01, 0.5, 0.005) var host_star_parallax: float = 0.25
@export_range(0.0, 1.0, 0.05) var host_star_zoom_coupling: float = 0.55

@export_group("Camera Zoom")
@export var zoom_in_level: float = 2.0
@export var default_zoom: float = 1.0
@export var zoom_out_level: float = 0.5

@export_group("Star Lighting")
@export var star_light_base_energy: float = 1.65
@export var star_light_close_boost: float = 0.75
@export var star_light_height: float = 160.0

@export_group("Planet Area Tinting")
@export var planet_tinting_enabled: bool = true
@export_range(0.0, 2.0, 0.05) var planet_tint_intensity: float = 1.0
@export_range(0.5, 4.0, 0.05) var planet_tint_range_scale: float = 1.0
@export_range(0.0, 0.20, 0.005) var screen_atmosphere_wash: float = 0.045 # Set to 0.0 for ship-only tinting

@export_group("Enemy Spawning")
@export var sickle_raider_scene: PackedScene = preload("res://scenes/ships/SickleRaider.tscn")
@export var raider_spawn_interval: float = 120.0 # 2 minutes
@export var raider_spawn_radius_min: float = 650.0
@export var raider_spawn_radius_max: float = 950.0
@export var max_active_raiders: int = 3 # Set to 0 for unlimited
@export var spawn_raider_on_start: bool = false

@export_group("Dogfighter Spawning")
@export var swift_fang_scene: PackedScene = preload("res://scenes/ships/SwiftFang.tscn")
@export var blood_hawk_scene: PackedScene = preload("res://scenes/ships/BloodHawk.tscn")
@export var spawn_dogfighters_on_start: bool = true
@export var dogfighter_spawn_radius_min: float = 12600.0
@export var dogfighter_spawn_radius_max: float = 14200.0
@export var dogfighter_spawn_interval: float = 120.0
@export var max_active_dogfighters: int = 4

@export_group("Capital Ship Spawning")
@export var iron_hammer_scene: PackedScene = preload("res://scenes/ships/IronHammerSiege.tscn")
@export var slab_juggernaut_scene: PackedScene = preload("res://scenes/ships/SlabJuggernaut.tscn")
@export var stepped_slab_scene: PackedScene = preload("res://scenes/ships/SteppedSlab.tscn")
@export var spawn_capital_ships_on_start: bool = false
@export var capital_spawn_radius_min: float = 700.0
@export var capital_spawn_radius_max: float = 950.0
@export var max_active_capital_ships: int = 3
@export var enable_capital_debug_hotkeys: bool = true

var galaxy_data: Dictionary = {}
var system_records: Array = []
var galaxy_markers: Array[Node2D] = []
var streaming_timer: float = 0.0

# Discovery tracking: system_seed -> true
var discovered_systems: Dictionary = {}
var _active_system_seed: int = 0

var _cam: Camera2D
var _zoom_levels: Array[float] = []
var _zoom_index: int = 0

var _star_light: PointLight2D
var _active_star_pos: Vector2 = Vector2.ZERO
var _active_star_type: String = "yellow_star_system"
var _atmos_wash_rect: ColorRect = null

# Dedicated parallax background layer for host stars (sits behind planets, in front of starfields)
var _host_star_layer: CanvasLayer = null
var _live_host_stars: Dictionary = {} # system_seed -> { "node": CelestialBody, "world_pos": Vector2, "body": Dictionary }

var _galactic_core_visual: CelestialBody = null
var _galactic_core_data: Dictionary = {}
var _jump_gate_markers: Array[Sprite2D] = []
var _last_celestial_fingerprint: int = 0

var system_cache: Dictionary = {}
var system_roots: Dictionary = {}
var live_bodies: Dictionary = {}
var live_clusters: Dictionary = {}
var live_outposts: Dictionary = {}                 # system_seed -> { outpost_id: Node2D }
var pirate_outposts_data: Dictionary = {}          # system_seed -> Array[Dictionary]
var system_clusters_state: Dictionary = {}      # system_seed -> Array[Dictionary] (active clusters)
var lingering_bg_clusters: Array[Dictionary] = [] # depleted clusters kept alive until player flies away
var _cluster_respawn_queue: Array[Dictionary] = []
var _next_cluster_id: int = 100000
var _world_elapsed_time: float = 0.0


func _ready() -> void:
	UniverseGenerator.set_universe_seed(universe_seed)
	_last_celestial_fingerprint = UniverseGenerator.get_settings_fingerprint()

	galaxy_data = UniverseGenerator.generate_galaxy_data(0, galaxy_system_count, galaxy_structure)
	system_records = galaxy_data["systems"]

	_spawn_galaxy_markers(system_records, galaxy_data["core"])

	player_ship.global_position = _find_start_position()
	if player_ship.has_method(&"reset_physics_interpolation"):
		player_ship.reset_physics_interpolation()
	_mark_nearby_systems_discovered()

	minimap.setup_minimap(player_ship, self)
	if pda_ui != null:
		pda_ui.setup_pda(player_ship, self, minimap)

	_setup_camera_zoom()
	if _cam != null:
		_cam.make_current()
		_cam.reset_smoothing()
	_setup_space_background()
	_setup_host_star_layer()
	_setup_star_light()
	_setup_atmosphere_wash()
	_resolve_asteroid_cluster_scene()
	_resolve_pirate_outpost_scene()
	_update_streaming()
	_update_background_host_stars()
	_setup_raider_spawner()
	_setup_dogfighter_spawner()
	_setup_capital_ship_spawner()

	print(
		"Galaxy generated (%s): %d sectors" % [
			galaxy_data["structure_name"],
			galaxy_data["sectors"].size(),
		]
	)


func _unhandled_input(event: InputEvent) -> void:
	# Do not zoom the gameplay camera while scrolling inside the full galaxy map
	if (minimap != null and minimap.has_method(&"is_expanded") and minimap.is_expanded()) or (pda_ui != null and pda_ui.is_pda_open()):
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step_zoom(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step_zoom(-1)
	elif event.is_action_pressed("zoom_in"):
		step_zoom(1)
	elif event.is_action_pressed("zoom_out"):
		step_zoom(-1)

	if enable_capital_debug_hotkeys and event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_spawn_capital_ship_near_player(iron_hammer_scene, true)
			KEY_2:
				_spawn_capital_ship_near_player(slab_juggernaut_scene, true)
			KEY_3:
				_spawn_capital_ship_near_player(stepped_slab_scene, true)
			KEY_4:
				_clear_capital_ships()


func _process(delta: float) -> void:
	_world_elapsed_time += delta
	_update_star_light()
	_update_planet_tinting(delta)
	_update_background_host_stars()

	streaming_timer += delta
	if streaming_timer >= streaming_interval:
		streaming_timer = 0.0
		if live_sync_celestial_controls:
			var fp := UniverseGenerator.get_settings_fingerprint()
			if fp != _last_celestial_fingerprint:
				_last_celestial_fingerprint = fp
				UniverseGenerator.invalidate_body_config_cache()
				refresh_live_celestial_bodies()
		_refresh_nearest_star()
		_mark_nearby_systems_discovered()
		_process_cluster_respawns()
		_update_streaming()


# --------------------------------------------------
# PARALLAX BACKGROUND HOST STARS
# --------------------------------------------------

func _setup_host_star_layer() -> void:
	_host_star_layer = CanvasLayer.new()
	_host_star_layer.name = "HostStarBackgroundLayer"
	_host_star_layer.layer = -5 # In front of SpaceBackground (-10), behind WorldContainer (0)
	add_child(_host_star_layer)


func _update_background_host_stars() -> void:
	if _host_star_layer == null or player_ship == null:
		return

	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return

	var cam_pos := player_ship.global_position
	var cam_zoom := 1.0
	if is_instance_valid(_cam):
		cam_pos = _cam.get_screen_center_position()
		cam_zoom = (_cam.zoom.x + _cam.zoom.y) * 0.5

	var eff_zoom := lerpf(1.0, cam_zoom, host_star_zoom_coupling)
	var half_vp := vp_size * 0.5
	var active_range := UniverseGenerator.SYSTEM_RADIUS * 1.45
	var active_range_sq := active_range * active_range
	var keep_seeds: Dictionary = {}

	for record in system_records:
		var sys_type: String = str(record["type"])
		if sys_type == "jump_gate" or sys_type == "black_hole_system":
			continue

		var sys_pos: Vector2 = record["world_pos"]
		if cam_pos.distance_squared_to(sys_pos) > active_range_sq:
			continue

		var sys_seed: int = int(record["system_seed"])
		keep_seeds[sys_seed] = true

		if not _live_host_stars.has(sys_seed):
			var data := _get_system_data(record)
			var bodies: Array = data.get("bodies", [])
			if bodies.is_empty():
				continue
			var star_body: Dictionary = bodies[0]
			if not bool(star_body.get("is_background_star", false)):
				continue

			var star_type: String = str(star_body["type"])
			star_body["size_px"] = UniverseGenerator.get_body_world_diameter(star_type)
			star_body["render_config"] = UniverseGenerator.get_body_render_config(star_type)

			var star_visual := CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
			star_visual.name = "BgHostStar_%d" % sys_seed
			star_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_host_star_layer.add_child(star_visual)
			star_visual.setup(star_body, Vector2.ZERO, 1.0)

			_live_host_stars[sys_seed] = {
				"node": star_visual,
				"world_pos": sys_pos,
				"body": star_body,
			}

		var entry: Dictionary = _live_host_stars[sys_seed]
		var visual := entry["node"] as CelestialBody
		if visual != null and is_instance_valid(visual):
			var screen_offset := (sys_pos - cam_pos) * host_star_parallax * eff_zoom
			visual.position = half_vp + screen_offset
			visual.scale = Vector2.ONE * eff_zoom

	for existing_seed in _live_host_stars.keys():
		if not keep_seeds.has(existing_seed):
			var entry: Dictionary = _live_host_stars[existing_seed]
			var visual := entry["node"] as Node2D
			if visual != null and is_instance_valid(visual):
				visual.queue_free()
			_live_host_stars.erase(existing_seed)


# Live-applies UniverseGenerator render & scaling changes to all spawned celestial bodies.
func refresh_live_celestial_bodies() -> void:
	for system_seed in live_bodies:
		var entries: Dictionary = live_bodies[system_seed]
		for index in entries:
			var entry: Dictionary = entries[index]
			var body: Dictionary = entry["body"]
			var body_type: String = str(body["type"])
			var new_size := UniverseGenerator.get_body_world_diameter(body_type)
			var cfg := UniverseGenerator.get_body_render_config(body_type)

			body["size_px"] = new_size
			body["render_config"] = cfg

			var visual := entry["visual"] as CelestialBody
			if visual != null and is_instance_valid(visual):
				visual.apply_render_config(cfg, new_size)

			var shape := entry["interact_shape"] as CircleShape2D
			if shape != null:
				shape.radius = (new_size * 0.5) + 120.0

	for sys_seed in _live_host_stars:
		var entry: Dictionary = _live_host_stars[sys_seed]
		var star_body: Dictionary = entry["body"]
		var star_type: String = str(star_body["type"])
		var new_size := UniverseGenerator.get_body_world_diameter(star_type)
		var cfg := UniverseGenerator.get_body_render_config(star_type)
		star_body["size_px"] = new_size
		star_body["render_config"] = cfg
		var visual := entry["node"] as CelestialBody
		if visual != null and is_instance_valid(visual):
			visual.apply_render_config(cfg, new_size)

	if _galactic_core_visual != null and is_instance_valid(_galactic_core_visual) and not _galactic_core_data.is_empty():
		var core_type: String = str(_galactic_core_data.get("type", "supermassive_black_hole"))
		var core_size := UniverseGenerator.get_body_world_diameter(core_type)
		var core_cfg := UniverseGenerator.get_body_render_config(core_type)
		_galactic_core_data["size_px"] = core_size
		_galactic_core_data["render_config"] = core_cfg
		_galactic_core_visual.apply_render_config(core_cfg, core_size)

	var gate_cfg := UniverseGenerator.get_body_render_config("jump_gate")
	var gate_size := UniverseGenerator.get_body_world_diameter("jump_gate")
	var gate_vis_scale := float(gate_cfg["visual_scale"])
	var gate_enabled := bool(gate_cfg["render_enabled"])
	for gate_sprite in _jump_gate_markers:
		if gate_sprite != null and is_instance_valid(gate_sprite):
			gate_sprite.visible = gate_enabled
			gate_sprite.scale = Vector2.ONE * ((gate_size * gate_vis_scale) / 8.0)


# --------------------------------------------------
# GALAXY MAP & DISCOVERY API (QUERIED BY MINIMAP)
# --------------------------------------------------

func get_galaxy_map_data() -> Dictionary:
	return galaxy_data


func is_system_discovered(system_seed: int) -> bool:
	return discovered_systems.has(system_seed)


func get_active_system_seed() -> int:
	return _active_system_seed


func get_system_map_data(sector_record: Dictionary) -> Dictionary:
	return _get_system_data(sector_record)


func get_system_pirate_outposts(system_seed: int) -> Array:
	if pirate_outposts_data.has(system_seed):
		return pirate_outposts_data[system_seed] as Array
	return []


func _mark_nearby_systems_discovered() -> void:
	if player_ship == null or galaxy_data.is_empty():
		return
	var ship_pos := player_ship.global_position
	var discover_radius := UniverseGenerator.SYSTEM_RADIUS * 1.1
	var nearest_seed := _active_system_seed
	var nearest_dist_sq := INF

	for sector in galaxy_data["sectors"]:
		var s_pos: Vector2 = sector["world_pos"]
		var d_sq := ship_pos.distance_squared_to(s_pos)
		if d_sq < nearest_dist_sq:
			nearest_dist_sq = d_sq
			nearest_seed = int(sector["system_seed"])
		if d_sq <= discover_radius * discover_radius:
			discovered_systems[int(sector["system_seed"])] = true

	_active_system_seed = nearest_seed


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

func _find_start_position() -> Vector2:
	for record in system_records:
		if record["type"] != "red_dwarf_system" and record["type"] != "brown_dwarf_system":
			continue

		var sys_pos: Vector2 = record["world_pos"]
		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions := UniverseGenerator.get_body_positions(bodies)
		discovered_systems[int(record["system_seed"])] = true
		_active_system_seed = int(record["system_seed"])

		# Find an existing habitable planet, or convert the first planet into the populated homeworld
		var home_idx := -1
		for i in range(1, bodies.size()):
			var t_str: String = str(bodies[i]["type"])
			if t_str == "earth" or t_str == "purple_earth":
				home_idx = i
				break
		if home_idx == -1:
			for i in range(1, bodies.size()):
				if str(bodies[i]["class"]) == "planet":
					home_idx = i
					bodies[i]["type"] = "earth"
					bodies[i]["size_px"] = UniverseGenerator.get_body_world_diameter("earth")
					bodies[i]["render_config"] = UniverseGenerator.get_body_render_config("earth")
					bodies[i]["has_ring"] = false
					break

		if home_idx != -1:
			var planet: Dictionary = bodies[home_idx]
			planet["is_populated_homeworld"] = true
			var planet_pos := positions[home_idx]
			if spawn_pirate_outpost_in_start_sector:
				_plan_start_sector_pirate_outpost(record, data, positions, home_idx)
			if spawn_test_pirate_turret_clusters and max_test_pirate_planets_in_start_system > 0:
				var uninhabited_candidates: Array[Dictionary] = []
				for bi in range(1, bodies.size()):
					if bi == home_idx:
						continue
					var b_dict: Dictionary = bodies[bi]
					if str(b_dict.get("class", "")) != "planet":
						continue
					if bool(b_dict.get("is_populated_homeworld", false)):
						continue
					uninhabited_candidates.append({
						"index": bi,
						"dist2": planet_pos.distance_squared_to(positions[bi]),
					})
				uninhabited_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					return float(a["dist2"]) < float(b["dist2"])
				)
				var pick_n: int = mini(max_test_pirate_planets_in_start_system, uninhabited_candidates.size())
				for pi in range(pick_n):
					var p_idx: int = int(uninhabited_candidates[pi]["index"])
					bodies[p_idx]["has_test_pirate_turret_cluster"] = true
			var away := planet_pos.normalized() if planet_pos.length_squared() > 1.0 else Vector2.RIGHT
			var visual_scale: float = float(planet.get("render_config", {}).get("visual_scale", 1.0))
			var safe_radius: float = float(planet["size_px"]) * 0.5 * maxf(1.0, visual_scale)
			return sys_pos + planet_pos + away * (safe_radius + 600.0)

		return sys_pos + Vector2(8000.0, 0.0)

	return Vector2.ZERO


# --------------------------------------------------
# GALAXY MARKER GENERATION
# --------------------------------------------------

func _spawn_galaxy_markers(systems: Array, core: Dictionary) -> void:
	galaxy_markers.clear()
	_jump_gate_markers.clear()
	_galactic_core_visual = null
	_galactic_core_data = {}

	var gate_cfg := UniverseGenerator.get_body_render_config("jump_gate")
	var gate_size := UniverseGenerator.get_body_world_diameter("jump_gate")
	var gate_vis_scale := float(gate_cfg["visual_scale"])
	var gate_enabled := bool(gate_cfg["render_enabled"])

	var jump_gate_tex: Texture2D = null
	for system in systems:
		if system["type"] != "jump_gate":
			continue
		if jump_gate_tex == null:
			jump_gate_tex = _get_marker_texture("jump_gate")
		var marker := Node2D.new()
		marker.name = "jump_gate_" + str(system["system_seed"])
		marker.position = system["world_pos"]
		marker.z_index = -10

		var sprite := Sprite2D.new()
		sprite.texture = jump_gate_tex
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.scale = Vector2.ONE * ((gate_size * gate_vis_scale) / 8.0)
		sprite.visible = gate_enabled
		_jump_gate_markers.append(sprite)

		marker.add_child(sprite)
		galaxy_container.add_child(marker)
		galaxy_markers.append(marker)

	if not core.is_empty():
		var core_node := Node2D.new()
		core_node.name = "GalacticCore"
		core_node.position = core["world_pos"]
		core_node.z_index = 0

		var black_hole := CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
		core_node.add_child(black_hole)
		black_hole.setup(core, Vector2.ZERO, 1.0)

		_galactic_core_visual = black_hole
		_galactic_core_data = core
		galaxy_container.add_child(core_node)

	galaxy_container.visible = true


func _get_marker_texture(system_type: String) -> Texture2D:
	var color := Color(1.0, 1.0, 1.0, 0.0)
	if system_type == "jump_gate":
		color = UniverseGenerator.COLOR_JUMP_GATE

	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return ImageTexture.create_from_image(img)


# --------------------------------------------------
# SYSTEM DATA CACHE
# --------------------------------------------------

func _get_local_sector_polygon(record: Dictionary) -> PackedVector2Array:
	var world_poly: PackedVector2Array = record.get("sector_polygon", PackedVector2Array())
	if world_poly.size() < 3:
		return PackedVector2Array()
	var origin: Vector2 = record["world_pos"]
	var local_poly := PackedVector2Array()
	local_poly.resize(world_poly.size())
	for i in range(world_poly.size()):
		local_poly[i] = world_poly[i] - origin
	return local_poly


func _get_sector_outer_radius(record: Dictionary) -> float:
	if record.has("_outer_radius"):
		return float(record["_outer_radius"])
	var world_poly: PackedVector2Array = record.get("sector_polygon", PackedVector2Array())
	var origin: Vector2 = record["world_pos"]
	var max_r_sq: float = UniverseGenerator.SYSTEM_RADIUS * UniverseGenerator.SYSTEM_RADIUS
	for v in world_poly:
		max_r_sq = maxf(max_r_sq, origin.distance_squared_to(v))
	var outer_r: float = sqrt(max_r_sq)
	record["_outer_radius"] = outer_r
	return outer_r


func _get_system_data(record: Dictionary) -> Dictionary:
	var system_seed: int = record["system_seed"]
	if not system_cache.has(system_seed):
		system_cache[system_seed] = UniverseGenerator.generate_system_data(
			system_seed,
			record["type"],
			_get_local_sector_polygon(record)
		)
		_trim_system_cache()
	return system_cache[system_seed]


func _trim_system_cache() -> void:
	if system_cache.size() <= system_cache_limit:
		return

	for cached_seed in system_cache.keys():
		if system_cache.size() <= system_cache_limit:
			break
		if not live_bodies.has(cached_seed) and not live_clusters.has(cached_seed) and not live_outposts.has(cached_seed) and not pirate_outposts_data.has(cached_seed):
			system_cache.erase(cached_seed)


# --------------------------------------------------
# STREAMING (STATIC CONSTELLATION POSITIONS)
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
		var sys_unload_limit := _get_sector_outer_radius(record) + unload_radius
		if player_pos.distance_squared_to(sys_pos) > sys_unload_limit * sys_unload_limit:
			if live_bodies.has(system_seed) or live_clusters.has(system_seed) or live_outposts.has(system_seed) or _has_lingering_bg_in_system(system_seed):
				_release_system(system_seed)
			continue

		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions: PackedVector2Array = data.get("positions", UniverseGenerator.get_body_positions(bodies))

		for body in bodies:
			# Background parallax host stars are rendered on HostStarBackgroundLayer, not in WorldContainer
			if bool(body.get("is_background_star", false)):
				continue

			var index: int = body["index"]
			var body_type: String = str(body["type"])
			var body_radius: float = maxf(
				float(body["size_px"]) * 0.5,
				UniverseGenerator.get_body_visual_extent_radius(body_type)
			)
			var surface_dist := player_pos.distance_to(sys_pos + positions[index]) - body_radius
			var is_live: bool = live_bodies.has(system_seed) and live_bodies[system_seed].has(index)

			if not is_live and surface_dist <= load_radius:
				_spawn_body(record, body, positions[index])
			elif is_live and surface_dist >= unload_radius:
				_despawn_body(system_seed, index)

		var clusters: Array = _get_active_system_clusters(record)
		for cluster_data in clusters:
			var c_id: int = int(cluster_data.get("id", cluster_data["index"]))
			var c_radius: float = float(cluster_data.get("radius", 750.0))
			var c_dist := player_pos.distance_to(sys_pos + (cluster_data["pos"] as Vector2)) - c_radius
			var c_live: bool = live_clusters.has(system_seed) and live_clusters[system_seed].has(c_id)

			if not c_live and c_dist <= load_radius:
				_spawn_asteroid_cluster(record, cluster_data)
			elif c_live and c_dist >= unload_radius:
				_despawn_asteroid_cluster(system_seed, c_id)

		if pirate_outposts_data.has(system_seed):
			var outpost_load_radius: float = maxf(load_radius, 6500.0)
			var outpost_unload_radius: float = maxf(unload_radius, 7600.0)
			var outposts: Array = pirate_outposts_data[system_seed] as Array
			for outpost_var: Variant in outposts:
				var outpost_data: Dictionary = outpost_var as Dictionary
				var o_id: int = int(outpost_data.get("id", 0))
				var o_radius: float = float(outpost_data.get("radius", pirate_outpost_visual_radius))
				var o_dist: float = player_pos.distance_to(sys_pos + (outpost_data["pos"] as Vector2)) - o_radius
				var o_live: bool = live_outposts.has(system_seed) and (live_outposts[system_seed] as Dictionary).has(o_id)

				if not o_live and o_dist <= outpost_load_radius:
					_spawn_pirate_outpost(record, outpost_data)
				elif o_live and o_dist >= outpost_unload_radius:
					_despawn_pirate_outpost(system_seed, o_id)

	# Despawn depleted clusters' background asteroids ONLY when the player is far enough away
	for i in range(lingering_bg_clusters.size() - 1, -1, -1):
		var entry: Dictionary = lingering_bg_clusters[i]
		var node := entry["node"] as Node2D
		var sys_seed: int = int(entry["system_seed"])
		if node == null or not is_instance_valid(node):
			lingering_bg_clusters.remove_at(i)
			_check_release_empty_system(sys_seed)
			continue
		var bg_dist := player_pos.distance_to(entry["world_pos"] as Vector2) - float(entry["radius"])
		if bg_dist >= unload_radius:
			node.queue_free()
			lingering_bg_clusters.remove_at(i)
			_check_release_empty_system(sys_seed)


# --------------------------------------------------
# CELESTIAL BODY SPAWNING (NO DOTTED LINES IN MAIN WORLD)
# --------------------------------------------------

func _get_system_root(record: Dictionary) -> Node2D:
	var system_seed: int = record["system_seed"]

	if system_roots.has(system_seed):
		return system_roots[system_seed]

	var root := Node2D.new()
	root.name = "System_" + str(system_seed)
	root.position = record["world_pos"]
	world_container.add_child(root)

	system_roots[system_seed] = root
	live_bodies[system_seed] = {}
	live_clusters[system_seed] = {}
	live_outposts[system_seed] = {}

	return root


func _spawn_body(record: Dictionary, body: Dictionary, local_pos: Vector2) -> void:
	var system_seed: int = record["system_seed"]
	var root := _get_system_root(record)

	var body_type: String = str(body["type"])
	var size_type: String = "moon" if str(body.get("class", "")) == "moon" else body_type
	var size: float = UniverseGenerator.get_body_world_diameter(size_type)
	body["size_px"] = size
	body["render_config"] = UniverseGenerator.get_body_render_config(size_type)

	var body_node := Node2D.new()
	body_node.name = "%s_%d" % [body_type, int(body["seed"])]
	body_node.position = local_pos

	var visual: CelestialBody = null
	if CelestialBody.RECIPES.has(body_type):
		visual = CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
		body_node.add_child(visual)
		# Host star sits in the background at local Vector2.ZERO:
		# bodies near the center are backlit (mostly shadow), outer bodies are side-lit.
		var dist_from_star := local_pos.length()
		var dir_to_star := (-local_pos / dist_from_star) if dist_from_star > 1.0 else Vector2.UP
		var dist_norm := clampf(dist_from_star / (UniverseGenerator.SYSTEM_RADIUS * 0.55), 0.0, 1.0)
		visual.setup(body, dir_to_star, dist_norm)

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
		"body": body,
		"interact_shape": circle,
	}

	if bool(body.get("is_populated_homeworld", false)) and populated_planet_scene != null:
		var overlay := populated_planet_scene.instantiate() as PopulatedPlanetOverlay
		if overlay != null:
			body_node.add_child(overlay)
			overlay.setup(size * 0.5)

	if (
		spawn_test_pirate_turret_clusters
		and bool(body.get("has_test_pirate_turret_cluster", false))
		and pirate_turret_cluster_scene != null
	):
		var cluster_count: int = maxi(pirate_turret_clusters_per_planet, 1)
		var base_seed: int = int(body.get("seed", 1)) ^ 0x51A7E
		var base_ang: float = fposmod(float(abs(base_seed % 3600)) * 0.0017453, TAU)
		var p_zone: String = str(body.get("zone", "goldilocks"))
		var p_star_type: String = str(record.get("star_type", "red_dwarf"))
		var spawned_clusters: Array = []

		for ci in range(cluster_count):
			var pirate_cluster := pirate_turret_cluster_scene.instantiate() as PirateTurretClusterScript
			if pirate_cluster == null:
				continue
			var c_seed: int = base_seed ^ (ci * 0x9E377 + 17)
			var c_ang: float = wrapf(base_ang + (TAU * float(ci) / float(cluster_count)), 0.0, TAU)
			var c_gap: float = pirate_cluster_orbit_gap + float(ci % 2) * 85.0
			pirate_cluster.name = "PirateTurretAsteroidCluster_%d" % ci
			pirate_cluster.configure_orbit(
				c_seed,
				record["world_pos"] as Vector2,
				size * 0.5,
				c_gap,
				c_ang,
				0.022,
				p_zone,
				body_type,
				p_star_type
			)
			body_node.add_child(pirate_cluster)
			spawned_clusters.append(pirate_cluster)

		live_bodies[system_seed][int(body["index"])]["pirate_turret_clusters"] = spawned_clusters


func _resolve_asteroid_cluster_scene() -> void:
	if asteroid_cluster_scene != null:
		return
	for path in ["res://AsteroidCluster.tscn", "res://scenes/asteroid_cluster.tscn", "res://asteroid_cluster.tscn"]:
		if ResourceLoader.exists(path):
			asteroid_cluster_scene = load(path) as PackedScene
			return
	push_warning("space_world: Assign asteroid_cluster_scene in the Inspector!")


func _get_active_system_clusters(record: Dictionary) -> Array:
	var system_seed: int = int(record["system_seed"])
	if not system_clusters_state.has(system_seed):
		var data := _get_system_data(record)
		var initial: Array = []
		for c in data.get("asteroid_clusters", []):
			initial.append((c as Dictionary).duplicate())
		system_clusters_state[system_seed] = initial
	return system_clusters_state[system_seed]


func _find_system_record(system_seed: int) -> Dictionary:
	for record in system_records:
		if int(record["system_seed"]) == system_seed:
			return record
	return {}


func _has_lingering_bg_in_system(system_seed: int) -> bool:
	for entry in lingering_bg_clusters:
		if int(entry["system_seed"]) == system_seed:
			return true
	return false


func _spawn_asteroid_cluster(record: Dictionary, cluster_data: Dictionary) -> void:
	var system_seed: int = record["system_seed"]
	var root := _get_system_root(record)
	if not live_clusters.has(system_seed):
		live_clusters[system_seed] = {}

	var c_id: int = int(cluster_data.get("id", cluster_data["index"]))
	if live_clusters[system_seed].has(c_id):
		return

	var cluster: AsteroidCluster = null
	if asteroid_cluster_scene != null:
		var inst := asteroid_cluster_scene.instantiate()
		if inst is AsteroidCluster:
			cluster = inst as AsteroidCluster
		else:
			push_warning("space_world: asteroid_cluster_scene root is missing asteroid_cluster.gd — using AsteroidCluster.new() fallback.")
			if inst != null:
				inst.queue_free()

	if cluster == null:
		cluster = AsteroidCluster.new()

	var c_seed: int = int(cluster_data["seed"])
	var c_radius: float = float(cluster_data.get("radius", UniverseGenerator.PLANET_CLUSTER_RADIUS))
	var parent_body: int = int(cluster_data.get("parent_body", -1))
	var c_zone: String = str(cluster_data.get("zone", "goldilocks"))
	var c_planet_type: String = str(cluster_data.get("planet_type", ""))
	var c_star_type: String = str(cluster_data.get("star_type", record.get("star_type", "red_dwarf")))
	var is_void: bool = bool(cluster_data.get(
		"is_void_cluster",
		parent_body < 0 or c_zone == "void" or c_zone == "inner_void" or c_zone == "outer_void"
	))
	var world_pos: Vector2 = (record["world_pos"] as Vector2) + (cluster_data["pos"] as Vector2)

	cluster.name = "AsteroidCluster_%d" % c_id
	cluster.position = cluster_data["pos"]
	cluster.configure(c_seed, record["world_pos"], c_radius, c_zone, c_planet_type, c_star_type, is_void)
	cluster.cluster_depleted.connect(
		_on_cluster_depleted.bind(system_seed, c_id, parent_body, is_void, world_pos, c_radius)
	)

	root.add_child(cluster)
	live_clusters[system_seed][c_id] = cluster


func _despawn_asteroid_cluster(system_seed: int, c_id: int) -> void:
	if not live_clusters.has(system_seed):
		return
	var entries: Dictionary = live_clusters[system_seed]
	if entries.has(c_id):
		var node := entries[c_id] as Node2D
		if node != null and is_instance_valid(node):
			node.queue_free()
		entries.erase(c_id)
	_check_release_empty_system(system_seed)


func _on_cluster_depleted(
	cluster: AsteroidCluster,
	system_seed: int,
	c_id: int,
	parent_body: int,
	is_void: bool,
	world_pos: Vector2,
	c_radius: float
) -> void:
	# 1. Remove from active clusters immediately so its minimap marker disappears
	if system_clusters_state.has(system_seed):
		var active: Array = system_clusters_state[system_seed]
		for i in range(active.size() - 1, -1, -1):
			var entry: Dictionary = active[i]
			if int(entry.get("id", entry["index"])) == c_id:
				active.remove_at(i)
				break

	# 2. Keep background decor alive until player leaves unload range
	if live_clusters.has(system_seed):
		(live_clusters[system_seed] as Dictionary).erase(c_id)

	if cluster != null and is_instance_valid(cluster):
		lingering_bg_clusters.append({
			"node": cluster,
			"system_seed": system_seed,
			"world_pos": world_pos,
			"radius": c_radius,
		})

	# 3. Schedule a respawn in 10 minutes (either around the same planet or in the Void)
	if is_void or parent_body >= 0:
		_cluster_respawn_queue.append({
			"system_seed": system_seed,
			"parent_body": parent_body,
			"is_void": is_void,
			"ready_at": _world_elapsed_time + cluster_respawn_time,
		})


func _process_cluster_respawns() -> void:
	if _cluster_respawn_queue.is_empty():
		return

	for i in range(_cluster_respawn_queue.size() - 1, -1, -1):
		var job: Dictionary = _cluster_respawn_queue[i]
		if _world_elapsed_time < float(job["ready_at"]):
			continue

		_cluster_respawn_queue.remove_at(i)

		var system_seed: int = int(job["system_seed"])
		var parent_body: int = int(job["parent_body"])
		var is_void: bool = bool(job.get("is_void", parent_body < 0))
		var record := _find_system_record(system_seed)
		if record.is_empty():
			continue

		var data := _get_system_data(record)
		var bodies: Array = data.get("bodies", [])
		var active_clusters: Array = _get_active_system_clusters(record)
		var local_poly: PackedVector2Array = _get_local_sector_polygon(record)
		var star_type: String = str(data.get("star_type", record.get("star_type", "red_dwarf")))
		var sys_type: String = str(record["type"])

		if is_void:
			var void_cap: int = clampi(
				int(data.get("void_cluster_target", UniverseGenerator.VOID_CLUSTER_MAX_COUNT)),
				UniverseGenerator.VOID_CLUSTER_MIN_COUNT,
				UniverseGenerator.VOID_CLUSTER_MAX_COUNT
			)
			var current_void: int = 0
			for c in active_clusters:
				if bool((c as Dictionary).get("is_void_cluster", false)):
					current_void += 1
			if current_void >= void_cap:
				continue

			_next_cluster_id += 1
			var zones_dict: Dictionary = data.get("zones", {})
			var void_start: float = float(zones_dict.get("void_start", UniverseGenerator.ZONE_VOID_MIN))
			var new_void := UniverseGenerator.create_random_void_cluster(
				system_seed,
				void_start,
				bodies,
				active_clusters,
				_next_cluster_id,
				star_type,
				sys_type,
				local_poly
			)
			if not new_void.is_empty():
				active_clusters.append(new_void)
		else:
			# <-- Added here inside the existing else:
			if UniverseGenerator.is_exotic_star_type(star_type):
				continue
			if parent_body < 0 or parent_body >= bodies.size():
				continue
			var planet_body: Dictionary = bodies[parent_body]
			var max_for_planet: int = int(planet_body.get("max_asteroid_clusters", 0))
			if max_for_planet <= 0:
				continue

			var current_for_planet: int = 0
			for c in active_clusters:
				if int((c as Dictionary).get("parent_body", -1)) == parent_body:
					current_for_planet += 1
			if current_for_planet >= max_for_planet:
				continue

			if str(planet_body.get("zone", "")) == "goldilocks":
				var current_goldilocks: int = 0
				for c in active_clusters:
					var cd: Dictionary = c
					if not bool(cd.get("is_void_cluster", false)) and str(cd.get("zone", "")) == "goldilocks":
						current_goldilocks += 1
				if current_goldilocks >= UniverseGenerator.GOLDILOCKS_ZONE_MAX_CLUSTERS:
					continue

			_next_cluster_id += 1
			var new_cluster := UniverseGenerator.create_random_planet_cluster(
				system_seed,
				planet_body,
				active_clusters,
				_next_cluster_id,
				bodies,
				star_type,
				sys_type,
				local_poly
			)
			if not new_cluster.is_empty():
				active_clusters.append(new_cluster)


func _despawn_body(system_seed: int, index: int) -> void:
	var entries: Dictionary = live_bodies[system_seed]
	(entries[index]["node"] as Node2D).queue_free()
	entries.erase(index)
	_check_release_empty_system(system_seed)


func _check_release_empty_system(system_seed: int) -> void:
	var no_bodies: bool = not live_bodies.has(system_seed) or (live_bodies[system_seed] as Dictionary).is_empty()
	var no_clusters: bool = not live_clusters.has(system_seed) or (live_clusters[system_seed] as Dictionary).is_empty()
	var no_outposts: bool = not live_outposts.has(system_seed) or (live_outposts[system_seed] as Dictionary).is_empty()
	var no_lingering: bool = not _has_lingering_bg_in_system(system_seed)
	if no_bodies and no_clusters and no_outposts and no_lingering:
		_release_system(system_seed)


func _release_system(system_seed: int) -> void:
	if system_roots.has(system_seed):
		(system_roots[system_seed] as Node2D).queue_free()
		system_roots.erase(system_seed)
	live_bodies.erase(system_seed)
	live_clusters.erase(system_seed)
	live_outposts.erase(system_seed)
	for i in range(lingering_bg_clusters.size() - 1, -1, -1):
		if int(lingering_bg_clusters[i]["system_seed"]) == system_seed:
			lingering_bg_clusters.remove_at(i)


func _on_body_approached(entering_node: Node2D, body_data: Dictionary) -> void:
	if entering_node == player_ship:
		print("Approaching ", body_data["type"], " | Seed: ", body_data["seed"])


# --------------------------------------------------
# RADAR  (queried by the minimap every frame)
# Minimap shows ONLY planet constellations, moon branches, asteroid clusters,
# and jump gates. Stars and black holes are excluded from the minimap.
# --------------------------------------------------

func get_radar_data(
	center: Vector2,
	radar_range: float,
	show_bodies: bool,
	show_moons: bool
) -> Dictionary:
	var contacts: Array = []
	var constellation_lines: Array = []
	var half := radar_range * 0.5

	for record in system_records:
		var sys_pos: Vector2 = record["world_pos"]
		var dist := center.distance_to(sys_pos)
		var sys_type: String = record["type"]

		# Black holes (and their doomed stars) never appear on the minimap
		if sys_type == "black_hole_system":
			continue

		if sys_type == "jump_gate":
			if dist <= half * 1.75:
				contacts.append({
					"pos": sys_pos,
					"kind": "gate",
					"type": "jump_gate",
					"has_ring": false,
					"color": UniverseGenerator.COLOR_JUMP_GATE,
				})
			continue

		if not show_bodies or dist > half * 1.65 + _get_sector_outer_radius(record):
			continue

		var data := _get_system_data(record)
		var bodies: Array = data["bodies"]
		var positions := UniverseGenerator.get_body_positions(bodies)

		var edges: Array = data.get("constellation_edges", [])
		for edge in edges:
			var e: Vector2i = edge
			if e.x < 0 or e.y < 0 or e.x >= bodies.size() or e.y >= bodies.size():
				continue
			var class_a: String = str(bodies[e.x]["class"])
			var class_b: String = str(bodies[e.y]["class"])
			if class_a == "star" or class_b == "star":
				continue
			var is_moon_edge := (class_a == "moon" or class_b == "moon")
			if is_moon_edge and not show_moons:
				continue
			constellation_lines.append({
				"a": sys_pos + positions[e.x],
				"b": sys_pos + positions[e.y],
				"is_moon_branch": is_moon_edge,
			})

		for body in bodies:
			var body_class: String = str(body["class"])
			# Exclude host stars & black holes from minimap markers
			if body_class == "star":
				continue
			if body_class == "moon" and not show_moons:
				continue
			var body_type: String = str(body["type"])
			contacts.append({
				"pos": sys_pos + positions[int(body["index"])],
				"kind": body_class,
				"type": body_type,
				"has_ring": bool(body.get("has_ring", body_type == "gas_giant")),
				"color": UniverseGenerator.BODY_COLOR.get(body_type, Color.WHITE),
			})
			if bool(body.get("has_test_pirate_turret_cluster", false)):
				var radar_sys_seed: int = int(record["system_seed"])
				var b_idx: int = int(body["index"])
				var planet_world_p: Vector2 = sys_pos + positions[b_idx]
				var added_live_pt: bool = false
				if live_bodies.has(radar_sys_seed) and (live_bodies[radar_sys_seed] as Dictionary).has(b_idx):
					var live_b: Dictionary = live_bodies[radar_sys_seed][b_idx]
					var live_arr: Array = live_b.get("pirate_turret_clusters", [])
					if not live_arr.is_empty():
						added_live_pt = true
						for item in live_arr:
							if not is_instance_valid(item):
								continue
							var live_pt := item as PirateTurretClusterScript
							if live_pt != null and not live_pt.is_cleared:
								contacts.append({
									"pos": live_pt.global_position,
									"kind": "asteroid_cluster",
									"type": "pirate_turret_cluster",
									"has_ring": false,
									"color": Color(0.92, 0.24, 0.30, 1.0),
								})
				if not added_live_pt:
					var c_cnt: int = maxi(pirate_turret_clusters_per_planet, 1)
					for ci in range(c_cnt):
						var ang_f: float = TAU * float(ci) / float(c_cnt)
						contacts.append({
							"pos": planet_world_p + Vector2.from_angle(ang_f) * 420.0,
							"kind": "asteroid_cluster",
							"type": "pirate_turret_cluster",
							"has_ring": false,
							"color": Color(0.92, 0.24, 0.30, 1.0),
						})

		for cluster_data in _get_active_system_clusters(record):
			contacts.append({
				"pos": sys_pos + (cluster_data["pos"] as Vector2),
				"kind": "asteroid_cluster",
				"type": "asteroid_cluster",
				"has_ring": false,
				"color": UniverseGenerator.COLOR_ASTEROID_CLUSTER,
			})

		var outpost_sys_seed: int = int(record["system_seed"])
		if pirate_outposts_data.has(outpost_sys_seed):
			for outpost_var: Variant in (pirate_outposts_data[outpost_sys_seed] as Array):
				var outpost_data: Dictionary = outpost_var as Dictionary
				contacts.append({
					"pos": sys_pos + (outpost_data["pos"] as Vector2),
					"kind": "pirate_outpost",
					"type": "pirate_outpost",
					"has_ring": false,
					"color": Color("#ff2a3c"),
					"system_seed": outpost_sys_seed,
				})

	return {
		"contacts": contacts,
		"constellation_lines": constellation_lines,
	}


func get_radar_contacts(
	center: Vector2,
	radar_range: float,
	show_bodies: bool,
	show_moons: bool
) -> Array:
	return get_radar_data(center, radar_range, show_bodies, show_moons)["contacts"]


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
	_star_light.texture_scale = 18.0
	_star_light.height = star_light_height
	_star_light.blend_mode = Light2D.BLEND_MODE_ADD
	_star_light.range_item_cull_mask = 2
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

	var to_star := _active_star_pos - player_ship.global_position
	var dist := to_star.length()
	var dir := to_star / maxf(dist, 0.001) if dist > 0.01 else Vector2.UP

	_star_light.global_position = player_ship.global_position + dir * minf(dist, 320.0)

	match _active_star_type:
		"red_dwarf_system":
			_star_light.color = Color(1.0, 0.62, 0.44)
		"brown_dwarf_system":
			_star_light.color = Color(0.95, 0.48, 0.32)
		"neutron_star_system":
			_star_light.color = Color(0.68, 0.88, 1.0)
		"black_hole_system":
			_star_light.color = Color(1.0, 0.82, 0.48)
		_:
			_star_light.color = Color(1.0, 0.94, 0.78)

	var proximity := clampf(1.0 - (dist / UniverseGenerator.SYSTEM_RADIUS), 0.0, 1.0)
	_star_light.energy = star_light_base_energy * (0.65 + 0.35 * proximity) + pow(proximity, 3.0) * star_light_close_boost

func _setup_atmosphere_wash() -> void:
	var wash_layer := CanvasLayer.new()
	wash_layer.name = "AtmosphereTintLayer"
	wash_layer.layer = 1 # Subtle tint over world, below HUD if HUD is higher or above world sprites
	add_child(wash_layer)

	_atmos_wash_rect = ColorRect.new()
	_atmos_wash_rect.name = "AtmosphereWash"
	_atmos_wash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_atmos_wash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmos_wash_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	wash_layer.add_child(_atmos_wash_rect)


func _update_planet_tinting(delta: float) -> void:
	if player_ship == null or not is_instance_valid(player_ship):
		return

	if not planet_tinting_enabled or is_zero_approx(planet_tint_intensity):
		if player_ship.has_method(&"set_planet_tint"):
			player_ship.set_planet_tint(Color.WHITE, 0.0, delta)
		if _atmos_wash_rect != null:
			_atmos_wash_rect.color = _atmos_wash_rect.color.lerp(Color(0.0, 0.0, 0.0, 0.0), 1.0 - exp(-6.0 * delta))
		return

	var ship_pos: Vector2 = player_ship.global_position
	var accum_r: float = 0.0
	var accum_g: float = 0.0
	var accum_b: float = 0.0
	var total_w: float = 0.0
	var peak_w: float = 0.0

	for sys_seed in live_bodies:
		var bodies_map: Dictionary = live_bodies[sys_seed]
		for body_idx in bodies_map:
			var entry: Dictionary = bodies_map[body_idx]
			var body_node: Node2D = entry["node"] as Node2D
			var visual: CelestialBody = entry["visual"] as CelestialBody
			if body_node == null or not is_instance_valid(body_node) or visual == null or not is_instance_valid(visual):
				continue

			var tdata: Dictionary = visual.get_tint_data()
			var base_strength: float = float(tdata["strength"])
			if base_strength <= 0.001:
				continue

			var world_r: float = maxf(float(tdata["world_radius"]), 16.0)
			var inner_r: float = world_r * 1.05
			var outer_r: float = world_r * float(tdata["radius_mult"]) * planet_tint_range_scale
			if outer_r <= inner_r:
				continue

			var d_sq: float = ship_pos.distance_squared_to(body_node.global_position)
			if d_sq >= outer_r * outer_r:
				continue

			var dist: float = sqrt(d_sq)
			var falloff: float = 1.0 - smoothstep(inner_r, outer_r, dist)
			var w: float = falloff * base_strength * planet_tint_intensity
			if w <= 0.001:
				continue

			var c: Color = tdata["color"]
			accum_r += c.r * w
			accum_g += c.g * w
			accum_b += c.b * w
			total_w += w
			if w > peak_w:
				peak_w = w

	var final_col: Color = Color.WHITE
	var final_strength: float = 0.0
	if total_w > 0.001:
		final_col = Color(accum_r / total_w, accum_g / total_w, accum_b / total_w, 1.0)
		final_strength = clampf(peak_w, 0.0, 1.0)

	if player_ship.has_method(&"set_planet_tint"):
		player_ship.set_planet_tint(final_col, final_strength, delta)

	if _atmos_wash_rect != null:
		var target_wash := Color(final_col.r, final_col.g, final_col.b, final_strength * screen_atmosphere_wash)
		_atmos_wash_rect.color = _atmos_wash_rect.color.lerp(target_wash, 1.0 - exp(-5.0 * delta))


func _setup_raider_spawner() -> void:
	var spawn_timer := Timer.new()
	spawn_timer.name = "SickleRaiderSpawnTimer"
	spawn_timer.wait_time = raider_spawn_interval
	spawn_timer.one_shot = false
	spawn_timer.autostart = true
	spawn_timer.timeout.connect(_spawn_sickle_raider_near_player)
	add_child(spawn_timer)

	if spawn_raider_on_start:
		_spawn_sickle_raider_near_player()


func _spawn_sickle_raider_near_player() -> void:
	if sickle_raider_scene == null:
		return

	if max_active_raiders > 0 and get_tree().get_nodes_in_group("enemies").size() >= max_active_raiders:
		return

	var player := _get_player_ship()
	if player == null:
		return

	var angle := randf() * TAU
	var dist := randf_range(raider_spawn_radius_min, raider_spawn_radius_max)
	var spawn_pos := player.global_position + Vector2.RIGHT.rotated(angle) * dist

	var raider := sickle_raider_scene.instantiate() as Node2D
	add_child(raider)
	raider.global_position = spawn_pos
	# Face the player on spawn (matches -Y forward orientation)
	raider.rotation = (player.global_position - spawn_pos).angle() + PI * 0.5


func _setup_dogfighter_spawner() -> void:
	var spawn_timer := Timer.new()
	spawn_timer.name = "DogfighterSpawnTimer"
	spawn_timer.wait_time = dogfighter_spawn_interval
	spawn_timer.one_shot = false
	spawn_timer.autostart = true
	spawn_timer.timeout.connect(_spawn_random_dogfighter_near_player)
	add_child(spawn_timer)

	if spawn_dogfighters_on_start:
		call_deferred(&"_spawn_test_dogfighter_pair")


func _spawn_test_dogfighter_pair() -> void:
	var base_angle := randf() * TAU
	_spawn_dogfighter_near_player(swift_fang_scene, base_angle)
	_spawn_dogfighter_near_player(blood_hawk_scene, base_angle + PI * 0.72)


func _spawn_random_dogfighter_near_player() -> void:
	var scene: PackedScene = swift_fang_scene if randf() < 0.55 else blood_hawk_scene
	_spawn_dogfighter_near_player(scene, randf() * TAU)


func _spawn_dogfighter_near_player(scene: PackedScene, spawn_angle: float) -> void:
	if scene == null:
		return

	if max_active_dogfighters > 0:
		var live_df := 0
		for n in get_tree().get_nodes_in_group("enemies"):
			if n is Dogfighter:
				live_df += 1
		if live_df >= max_active_dogfighters:
			return

	var player := _get_player_ship()
	if player == null:
		return

	var dist := randf_range(dogfighter_spawn_radius_min, dogfighter_spawn_radius_max)
	var spawn_pos := player.global_position + Vector2.RIGHT.rotated(spawn_angle) * dist

	var fighter := scene.instantiate() as Node2D
	add_child(fighter)
	fighter.global_position = spawn_pos
	fighter.rotation = (player.global_position - spawn_pos).angle() + PI * 0.5


func _setup_capital_ship_spawner() -> void:
	if spawn_capital_ships_on_start:
		call_deferred(&"_spawn_capital_ship_near_player", slab_juggernaut_scene, true)


func _spawn_capital_ship_near_player(scene: PackedScene, spawn_ahead: bool = false) -> CapitalShip:
	if scene == null:
		return null

	if max_active_capital_ships > 0 and get_tree().get_nodes_in_group(&"capital_ships").size() >= max_active_capital_ships:
		print("[CapitalShip] Cap reached (%d). Press 4 to clear." % max_active_capital_ships)
		return null

	var player := _get_player_ship()
	if player == null:
		return null

	var dist := randf_range(capital_spawn_radius_min, capital_spawn_radius_max)
	var dir := (-player.global_transform.y) if spawn_ahead else Vector2.RIGHT.rotated(randf() * TAU)
	var spawn_pos := player.global_position + dir * dist

	var cap := scene.instantiate() as CapitalShip
	add_child(cap)
	cap.global_position = spawn_pos
	cap.rotation = (player.global_position - spawn_pos).angle() + PI * 0.5

	# Temporary console hooks so Iron Hammer Siege weapons can be verified before plugging projectiles in
	cap.railgun_fire_requested.connect(_on_iron_hammer_railgun)
	cap.side_missile_requested.connect(_on_iron_hammer_missile)
	cap.ship_destroyed.connect(func(s: CapitalShip) -> void:
		print("[CapitalShip] Destroyed: ", s.name)
	)
	print("[CapitalShip] Spawned %s at %s" % [cap.name, str(spawn_pos.round())])
	return cap


func _clear_capital_ships() -> void:
	for node in get_tree().get_nodes_in_group(&"capital_ships"):
		if is_instance_valid(node):
			node.queue_free()
	for part in get_tree().get_nodes_in_group(&"capital_ship_parts"):
		if is_instance_valid(part):
			part.queue_free()
	print("[CapitalShip] Cleared all capital ships & detached parts.")


func _on_iron_hammer_railgun(ship: CapitalShip, muzzle_pos: Vector2, aim_dir: Vector2) -> void:
	print("[%s] RAILGUN FIRE from %s dir=%s" % [ship.name, str(muzzle_pos.round()), str(aim_dir.snappedf(0.01))])


func _on_iron_hammer_missile(ship: CapitalShip, muzzle_pos: Vector2, launch_dir: Vector2, target: Node2D) -> void:
	print("[%s] SIDE MISSILE from %s dir=%s target=%s" % [ship.name, str(muzzle_pos.round()), str(launch_dir.snappedf(0.01)), target.name if target != null else "none"])


func _get_player_ship() -> Node2D:
	var player := get_node_or_null("PlayerShip") as Node2D
	if player != null:
		return player
	return get_tree().get_first_node_in_group("player") as Node2D
# --------------------------------------------------
# PIRATE OUTPOST SPACE STATIONS (VOID ZONE SPAWNING)
# --------------------------------------------------

func _resolve_pirate_outpost_scene() -> void:
	if pirate_outpost_scene != null:
		return
	if ResourceLoader.exists(PIRATE_OUTPOST_SCENE_PATH):
		pirate_outpost_scene = load(PIRATE_OUTPOST_SCENE_PATH) as PackedScene
	else:
		push_warning("space_world: PirateOutpostStation.tscn not found at " + PIRATE_OUTPOST_SCENE_PATH)


func _plan_start_sector_pirate_outpost(
	record: Dictionary,
	data: Dictionary,
	positions: PackedVector2Array,
	home_idx: int
) -> void:
	var system_seed: int = int(record["system_seed"])
	if pirate_outposts_data.has(system_seed) and not (pirate_outposts_data[system_seed] as Array).is_empty():
		return

	var sys_pos: Vector2 = record["world_pos"] as Vector2
	var local_poly: PackedVector2Array = _get_local_sector_polygon(record)
	var zones_dict: Dictionary = data.get("zones", {}) as Dictionary
	var void_start: float = float(zones_dict.get("void_start", UniverseGenerator.ZONE_VOID_MIN))
	var bodies: Array = data.get("bodies", []) as Array
	var active_clusters: Array = _get_active_system_clusters(record)

	var home_pos: Vector2 = positions[home_idx] if home_idx >= 0 and home_idx < positions.size() else Vector2(9000.0, 0.0)
	var home_ang: float = home_pos.angle() if home_pos.length_squared() > 1.0 else 0.0

	var rng := RandomNumberGenerator.new()
	rng.seed = hash([system_seed, "pirate_outpost_start_void", 1])

	var chosen_pos: Vector2 = Vector2.ZERO
	var found: bool = false

	# Pass 1: Prefer Inner Void on the same sector half as the populated homeworld (within +/-18..62 deg)
	# so the red skull appears cleanly inside the 4X minimap right on spawn while remaining strictly in the Void!
	for _attempt: int in range(90):
		var side_sign: float = -1.0 if rng.randf() < 0.5 else 1.0
		var ang: float = home_ang + side_sign * deg_to_rad(rng.randf_range(18.0, 62.0))
		var dir: Vector2 = Vector2.from_angle(ang)
		var wall_r: float = _ray_local_polygon_distance(dir, local_poly, 27500.0)
		var r_min: float = void_start + 1200.0
		var r_max: float = minf(wall_r - 2200.0, void_start + 5200.0)
		if r_max <= r_min + 200.0:
			continue
		var cand: Vector2 = dir * rng.randf_range(r_min, r_max)
		if _is_valid_pirate_outpost_pos(cand, void_start, bodies, positions, active_clusters, local_poly, 1600.0):
			chosen_pos = cand
			found = true
			break

	# Pass 2: Broad fallback anywhere in the sector's Void Zone
	if not found:
		for _attempt: int in range(140):
			var ang: float = rng.randf() * TAU
			var dir: Vector2 = Vector2.from_angle(ang)
			var wall_r: float = _ray_local_polygon_distance(dir, local_poly, 27500.0)
			var r_min: float = void_start + 1100.0
			var r_max: float = wall_r - 2000.0
			if r_max <= r_min + 200.0:
				continue
			var cand: Vector2 = dir * rng.randf_range(r_min, r_max)
			if _is_valid_pirate_outpost_pos(cand, void_start, bodies, positions, active_clusters, local_poly, 1100.0):
				chosen_pos = cand
				found = true
				break

	# Guaranteed fallback inside the Void Zone along an offset ray from the homeworld
	if not found:
		var fb_dir: Vector2 = Vector2.from_angle(home_ang + 0.55)
		var fb_wall: float = _ray_local_polygon_distance(fb_dir, local_poly, 25000.0)
		var fb_r: float = clampf(void_start + 1800.0, void_start + 900.0, maxf(fb_wall - 1800.0, void_start + 900.0))
		chosen_pos = fb_dir * fb_r

	pirate_outposts_data[system_seed] = [{
		"id": 1,
		"name": "Pirate Outpost",
		"pos": chosen_pos,
		"world_pos": sys_pos + chosen_pos,
		"radius": pirate_outpost_visual_radius,
		"zone": "void",
	}]

	print(
		"[PirateOutpost] Planned in start sector void (seed=%d) local=%s dist_from_star=%.0f (void_start=%.0f)" % [
			system_seed,
			str(chosen_pos.round()),
			chosen_pos.length(),
			void_start,
		]
	)


func _ray_local_polygon_distance(dir: Vector2, local_poly: PackedVector2Array, fallback_r: float = 27500.0) -> float:
	var n: int = local_poly.size()
	if n < 3 or dir.length_squared() < 0.0001:
		return fallback_r
	var best_t: float = INF
	for i: int in range(n):
		var a: Vector2 = local_poly[i]
		var b: Vector2 = local_poly[(i + 1) % n]
		var e: Vector2 = b - a
		var denom: float = dir.cross(e)
		if absf(denom) < 0.00001:
			continue
		var t: float = a.cross(e) / denom
		var u: float = a.cross(dir) / denom
		if t > 0.0 and u >= -0.0001 and u <= 1.0001 and t < best_t:
			best_t = t
	return best_t if best_t < INF else fallback_r


func _is_point_inside_local_polygon(pt: Vector2, local_poly: PackedVector2Array, margin: float) -> bool:
	var n: int = local_poly.size()
	if n < 3:
		return true
	if not Geometry2D.is_point_in_polygon(pt, local_poly):
		return false
	for i: int in range(n):
		var a: Vector2 = local_poly[i]
		var b: Vector2 = local_poly[(i + 1) % n]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(pt, a, b)
		if pt.distance_to(closest) < margin:
			return false
	return true


func _is_valid_pirate_outpost_pos(
	cand: Vector2,
	void_start: float,
	bodies: Array,
	positions: PackedVector2Array,
	clusters: Array,
	local_poly: PackedVector2Array,
	min_cluster_sep: float
) -> bool:
	if cand.length() < void_start + 900.0:
		return false
	if not _is_point_inside_local_polygon(cand, local_poly, 1800.0):
		return false

	for b_var: Variant in bodies:
		var b: Dictionary = b_var as Dictionary
		if str(b.get("class", "")) == "star":
			continue
		var b_idx: int = int(b.get("index", -1))
		if b_idx < 0 or b_idx >= positions.size():
			continue
		var b_pos: Vector2 = positions[b_idx]
		var b_rad: float = float(b.get("size_px", 560.0)) * 0.5
		if cand.distance_to(b_pos) < b_rad + 2200.0:
			return false

	for c_var: Variant in clusters:
		var c: Dictionary = c_var as Dictionary
		var c_pos: Vector2 = c["pos"] as Vector2
		var c_rad: float = float(c.get("radius", 750.0))
		if cand.distance_to(c_pos) < c_rad + min_cluster_sep:
			return false

	return true


func _spawn_pirate_outpost(record: Dictionary, outpost_data: Dictionary) -> void:
	_resolve_pirate_outpost_scene()
	if pirate_outpost_scene == null:
		return

	var system_seed: int = int(record["system_seed"])
	var root: Node2D = _get_system_root(record)
	if not live_outposts.has(system_seed):
		live_outposts[system_seed] = {}

	var o_id: int = int(outpost_data.get("id", 0))
	if (live_outposts[system_seed] as Dictionary).has(o_id):
		return

	var inst := pirate_outpost_scene.instantiate() as Node2D
	if inst == null:
		return

	inst.name = "PirateOutpost_%d" % o_id
	inst.position = outpost_data["pos"] as Vector2
	inst.z_index = 2
	root.add_child(inst)
	if inst.has_method(&"update_star_light"):
		inst.call(&"update_star_light", record["world_pos"] as Vector2)

	(live_outposts[system_seed] as Dictionary)[o_id] = inst


func _despawn_pirate_outpost(system_seed: int, o_id: int) -> void:
	if not live_outposts.has(system_seed):
		return
	var entries: Dictionary = live_outposts[system_seed] as Dictionary
	if entries.has(o_id):
		var node := entries[o_id] as Node2D
		if node != null and is_instance_valid(node):
			node.queue_free()
		entries.erase(o_id)
	_check_release_empty_system(system_seed)
