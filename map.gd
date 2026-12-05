extends TextureRect

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	
	UniverseGenerator.set_universe_seed(98765)
	
	# Generate Galaxy 0
	var galaxy_data := UniverseGenerator.generate_galaxy_data(0, )
	texture = ImageTexture.create_from_image(galaxy_data["image"])
	
	print("Generated Galaxy 0 with ", galaxy_data["systems"].size(), " star systems!")
	
	# Test drilling down into the first generated star system
	if galaxy_data["systems"].size() > 1:
		var first_star: Dictionary = galaxy_data["systems"][2]
		var child_system := UniverseGenerator.generate_system_data(first_star["system_seed"], first_star["type"])
		print("Drilled into ", first_star["type"], " at galaxy pos ", first_star["world_pos"])
		print(" -> Contains ", child_system["bodies"].size(), " planets/moons.")
