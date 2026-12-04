extends Node2D

@onready var world_container: Node2D = $WorldContainer
@onready var player_ship: CharacterBody2D = $PlayerShip
@onready var minimap: TextureRect = $HUD/MinimapDisplay
# Replace these preloads with your actual PackedScenes (.tscn) when ready
# Example: const PLANET_SCENE = preload("res://scenes/Planet.tscn")

# Temporary crisp placeholder textures so you can test immediately without art assets
var placeholder_textures := {}

func _ready() -> void:
	_build_placeholder_textures()
	
	# 1. Initialize seed and generate Galaxy 0 -> First Star System
	UniverseGenerator.set_universe_seed(98765)
	var galaxy_data := UniverseGenerator.generate_galaxy_data(0, 45)
	var target_system: Dictionary = galaxy_data["systems"][1]
	
	load_star_system(target_system["system_seed"])

func load_star_system(system_seed: int) -> void:
	# Clear any existing planets/stars from a previous system
	for child in world_container.get_children():
		child.queue_free()
		
	var system_data := UniverseGenerator.generate_system_data(system_seed)
	var bodies: Array[Dictionary] = system_data["bodies"]
	
	# Feed the 640x640 image and ship reference into the minimap HUD
	minimap.setup_minimap(system_data["image"], player_ship, UniverseGenerator.SYSTEM_SCALE)
	
	for body in bodies:
		_spawn_celestial_body(body)
		
	# Spawn player ship near the inner-mid system (safe distance from center star at 32000, 32000)
	var system_center := Vector2(32000.0, 32000.0)
	player_ship.global_position = system_center + Vector2(4500.0, 0.0)
	print("Loaded Star System! Bodies spawned: ", bodies.size())
	


func _spawn_celestial_body(body_data: Dictionary) -> void:
	var body_type: String = body_data["type"]
	var world_pos: Vector2 = body_data["world_pos"]
	var target_size: float = body_data["size_px"] # e.g. 100px moon, 200px earth, 600px neutron star
	
	# Create root Node2D for the celestial body
	var body_node := Node2D.new()
	body_node.name = body_type + "_" + str(body_data["seed"])
	body_node.global_position = world_pos
	
	# Add Sprite2D (or instantiate your custom .tscn here)
	var sprite := Sprite2D.new()
	sprite.texture = placeholder_textures.get(body_type, placeholder_textures["mercury_like"])
	
	# Scale the sprite so its pixel dimensions match target_size (e.g., 64px base scaled to 200px)
	var tex_size := float(sprite.texture.get_width())
	var scale_factor := target_size / tex_size
	sprite.scale = Vector2(scale_factor, scale_factor)
	body_node.add_child(sprite)
	
	# Add Area2D for scanning, gravity wells, or landing prompts
	var interact_area := Area2D.new()
	var col_shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = (target_size * 0.5) + 120.0 # Interaction ring extends 120px beyond surface
	col_shape.shape = circle
	interact_area.add_child(col_shape)
	
	# Connect proximity signal
	interact_area.body_entered.connect(_on_body_approached.bind(body_data))
	body_node.add_child(interact_area)
	
	world_container.add_child(body_node)

func _on_body_approached(entering_node: Node2D, body_data: Dictionary) -> void:
	if entering_node == player_ship:
		print("Approaching ", body_data["type"], " | Seed: ", body_data["seed"])

# Generates crisp 64x64 circular pixel-art placeholders in memory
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
