extends Node2D

@onready var galaxy_container: Node2D = $GalaxyContainer
@onready var world_container: Node2D = $WorldContainer
@onready var player_ship: CharacterBody2D = $PlayerShip
@onready var minimap: TextureRect = $HUD/MinimapDisplay
const ASTEROID_SCENE = preload("res://Asteroid.tscn")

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
	_build_placeholder_textures()

	UniverseGenerator.set_universe_seed(98765)

	var galaxy_data := UniverseGenerator.generate_galaxy_data(0, 45)

	# Generate all galaxy markers
	_spawn_galaxy_markers(galaxy_data["systems"])

	# Give the minimap all galaxy markers and the player reference
	minimap.setup_minimap(player_ship)
	minimap.set_system_markers(galaxy_markers)

	print("Galaxy generated: ", galaxy_data["systems"].size(), " systems")

	# Select a star system (index 0 is the jump gate)
	var target_system: Dictionary = galaxy_data["systems"][1]

	load_star_system(target_system)
	spawn_test_asteroid_field()

# --------------------------------------------------
# GALAXY MARKER GENERATION
# --------------------------------------------------

func _spawn_galaxy_markers(systems: Array) -> void:
	galaxy_markers.clear()

	for system in systems:
		var marker := Node2D.new()

		marker.name = system["type"] + "_" + str(system["system_seed"])
		marker.position = system["world_pos"]
		marker.z_index = -10

		var sprite := Sprite2D.new()
		sprite.texture = _get_marker_texture(system["type"])
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		var target_size: float = system["size_px"]
		sprite.scale = Vector2.ONE * (target_size / 8.0)

		marker.add_child(sprite)
		galaxy_container.add_child(marker)

		galaxy_markers.append(marker)


func _get_marker_texture(system_type: String) -> Texture2D:
	var color := Color.WHITE

	match system_type:
		"yellow_star_system":
			color = Color(1.0, 0.85, 0.0)
		"red_dwarf_system":
			color = Color(1.0, 0.0, 0.0)
		"black_hole_system":
			color = Color(0.6, 0.0, 1.0)
		"jump_gate":
			color = Color(0.0, 1.0, 1.0)

	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(color)

	return ImageTexture.create_from_image(img)


# --------------------------------------------------
# STAR SYSTEM LOADING
# --------------------------------------------------

func load_star_system(system_record: Dictionary) -> void:

	# Clear previously loaded detailed objects
	for child in world_container.get_children():
		child.queue_free()

	var system_seed: int = system_record["system_seed"]

	# Generate local system data
	var system_data := UniverseGenerator.generate_system_data(system_seed)

	var bodies: Array[Dictionary] = system_data["bodies"]

	# Align the local system centre with its galaxy position
	active_system_origin = (
		system_record["world_pos"] - Vector2(32000.0, 32000.0)
	)


	# Spawn celestial bodies
	for body in bodies:
		_spawn_celestial_body(body)

	# Spawn ship near the central star
	player_ship.global_position = (
		active_system_origin + Vector2(36500.0, 32000.0)
	)

	print("Loaded system: ", system_seed)
	print("Celestial bodies: ", bodies.size())
	print("System origin: ", active_system_origin)


# --------------------------------------------------
# CELESTIAL BODY SPAWNING
# --------------------------------------------------

func _spawn_celestial_body(body_data: Dictionary) -> void:

	var body_type: String = body_data["type"]
	var local_position: Vector2 = body_data["world_pos"]
	var target_size: float = body_data["size_px"]

	var body_node := Node2D.new()

	body_node.name = body_type + "_" + str(body_data["seed"])

	# Convert local system coordinates to galaxy coordinates
	body_node.position = active_system_origin + local_position

	var sprite := Sprite2D.new()
	sprite.texture = placeholder_textures.get(
		body_type,
		placeholder_textures["mercury_like"]
	)

	var tex_size := float(sprite.texture.get_width())
	var scale_factor := target_size / tex_size

	sprite.scale = Vector2.ONE * scale_factor
	body_node.add_child(sprite)

	# Interaction detection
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

	world_container.add_child(body_node)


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


# --------------------------------------------------
# PLACEHOLDER TEXTURES
# --------------------------------------------------

func _build_placeholder_textures() -> void:

	var colors := {
		"neutron_star": Color(0.2, 0.5, 1.0),
		"red_dwarf": Color(1.0, 0.25, 0.2),
		"earth_like": Color(0.2, 0.85, 0.35),
		"mercury_like": Color(0.95, 0.8, 0.2),
		"moon": Color(0.75, 0.75, 0.8)
	}

	for key in colors:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		var center := Vector2(32, 32)

		for x in range(64):
			for y in range(64):
				if Vector2(x, y).distance_to(center) <= 30.0:
					img.set_pixel(x, y, colors[key])

		placeholder_textures[key] = ImageTexture.create_from_image(img)
