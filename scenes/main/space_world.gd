extends Node2D

@onready var galaxy_container: Node2D = $GalaxyContainer
@onready var world_container: Node2D = $WorldContainer
@onready var player_ship: CharacterBody2D = $PlayerShip
@onready var minimap: TextureRect = $HUD/MinimapDisplay
const ASTEROID_SCENE = preload("res://Asteroid.tscn")
const CELESTIAL_BODY_SCENE = preload("res://scenes/celestial_body.tscn")
const PROCEDURAL_TYPES := ["earth_like", "moon", "ice", "lava", "desert", "gas_giant", "red_dwarf", "neutron_star", "black_hole"]
const MARKER_BODY := {
	"yellow_star_system": "yellow_star",
	"red_dwarf_system": "red_dwarf",
	"black_hole_system": "black_hole",
}

@export var system_load_radius: float = 3600.0
@export var system_unload_radius: float = 5200.0
@export var streaming_interval: float = 0.25

var system_records: Array = []
var loaded_systems: Dictionary = {}
var streaming_timer: float = 0.0
var placeholder_textures := {}
var active_system_origin := Vector2.ZERO
var galaxy_markers: Array[Node2D] = []

func spawn_test_asteroid_field() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var asteroid_count := 15
	var spawn_radius := 2500.0

	for i in range(asteroid_count):
		var asteroid := ASTEROID_SCENE.instantiate() as Asteroid

		if asteroid == null:
			continue

		# Random position around player
		var angle := rng.randf_range(0.0, TAU)
		var distance := rng.randf_range(700.0, spawn_radius)

		var offset := Vector2.RIGHT.rotated(angle) * distance

		# Add asteroid to the world
		world_container.add_child(asteroid)

		asteroid.global_position = player_ship.global_position + offset

		# Random asteroid size
		asteroid.asteroid_radius = rng.randf_range(55.0, 120.0)
		asteroid.health = 30.0
		asteroid.asteroid_seed = rng.randi()

		# Random movement
		var drift := Vector2.RIGHT.rotated(
			rng.randf_range(0.0, TAU)
		)

		asteroid.linear_velocity = drift * rng.randf_range(10.0, 45.0)

	print("Spawned ", asteroid_count, " test asteroids")


func _ready() -> void:

	UniverseGenerator.set_universe_seed(98765)

	var galaxy_data: Dictionary = UniverseGenerator.generate_galaxy_data(
		0,
		45
	)

	system_records = galaxy_data["systems"]

	# Generate star-system markers and galactic core.
	_spawn_galaxy_markers(
		system_records,
		galaxy_data["core"]
	)

	minimap.setup_minimap(player_ship)
	minimap.set_system_markers(galaxy_markers)

	# Start near the second generated system.
	var starting_system: Dictionary = system_records[1]

	player_ship.global_position = (
		starting_system["world_pos"] +
		Vector2(450.0, 0.0)
	)

	# Load systems around the player.
	_update_system_streaming()

	spawn_test_asteroid_field()

	print("Galaxy generated: ", system_records.size(), " systems")
	
	

# --------------------------------------------------
# GALAXY MARKER GENERATION
# --------------------------------------------------



func _spawn_galaxy_markers(
	systems: Array,
	core: Dictionary
) -> void:

	galaxy_markers.clear()

	for system in systems:

		var marker := Node2D.new()

		marker.name = (
			system["type"] + "_" +
			str(system["system_seed"])
		)

		marker.position = system["world_pos"]
		marker.z_index = -10

		var sprite := Sprite2D.new()

		sprite.texture = _get_marker_texture(system["type"])
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		sprite.scale = Vector2.ONE * (
			float(system["size_px"]) / 8.0
		)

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
# CELESTIAL BODY SPAWNING
# --------------------------------------------------

func _spawn_celestial_body(
	body_data: Dictionary,
	system_root: Node2D,
	system_center: Vector2
) -> void:
	
	var body_type: String = body_data["type"]
	var local_position: Vector2 = body_data["world_pos"]
	var target_size: float = body_data["size_px"]
	var body_node := Node2D.new()
	body_node.name = body_type + "_" + str(body_data["seed"])
	
	body_node.position = local_position
	
	if CelestialBody.RECIPES.has(body_type):
		
		var dir_to_star = (
			system_center - local_position
		).normalized()
		
		var planet = CELESTIAL_BODY_SCENE.instantiate() as CelestialBody
		body_node.add_child(planet)
		planet.setup(body_data, dir_to_star)
		
	else:
		var sprite := Sprite2D.new()
		
		sprite.texture = placeholder_textures.get(
			body_type,
			placeholder_textures.get("mercury_like")
		)
		
		if sprite.texture != null:
			sprite.scale = Vector2.ONE * (
				target_size / float(sprite.texture.get_width())
			)
			
		body_node.add_child(sprite)
		
	var interact_area := Area2D.new()
	var col_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	
	circle.radius = (target_size * 0.5) + 120.0
	col_shape.shape = circle
	interact_area.add_child(col_shape)
	
	interact_area.body_entered.connect(
		_on_body_approached.bind(body_data)
	)
	
	body_node.add_child(interact_area)
	system_root.add_child(body_node)


func _on_body_approached(
	entering_node: Node2D,
	body_data: Dictionary
) -> void:

	if entering_node == player_ship:
		print(
			"Approaching ",
			body_data["type"],
			" | Seed: ",
			body_data["seed"]
		)
		

func _process(delta: float) -> void:
	
	streaming_timer += delta
	
	if streaming_timer >= streaming_interval:
		streaming_timer = 0.0
		_update_system_streaming()


func _update_system_streaming() -> void:
	
	var player_position = player_ship.global_position
	
	for system in system_records:
		
		var system_position: Vector2 = system["world_pos"]
		var system_seed: int = system["system_seed"]
		var distance = player_position.distance_to(
			system_position
		)
		
		var is_loaded = loaded_systems.has(system_seed)
		
		# Load systems when approaching.
		if not is_loaded and distance <= system_load_radius:
			_load_star_system(system)
		
		# Unload systems when sufficiently far away.
		elif is_loaded and distance >= system_unload_radius:
			
			_unload_star_system(system_seed)



func _load_star_system(system_record: Dictionary) -> void:

	var system_seed: int = system_record["system_seed"]

	if loaded_systems.has(system_seed):
		return

	var system_data: Dictionary = UniverseGenerator.generate_system_data(
		system_seed,
		system_record["type"]
	)

	var center: Vector2 = UniverseGenerator.get_system_center()

	var system_root := Node2D.new()

	system_root.name = "System_" + str(system_seed)

	system_root.position = (
		system_record["world_pos"] - center
	)

	world_container.add_child(system_root)

	# Register before generating bodies.
	loaded_systems[system_seed] = system_root

	for body in system_data["bodies"]:

		_spawn_celestial_body(
			body,
			system_root,
			center
		)

	print("Loaded system: ", system_seed)
	print("Celestial bodies: ", system_data["bodies"].size())


func _unload_star_system(system_seed: int) -> void:
	if not loaded_systems.has(system_seed):
		return
		
	var system_root: Node2D = loaded_systems[system_seed]
	system_root.queue_free()
	loaded_systems.erase(system_seed)
	print("Unloaded system: ", system_seed)
	
