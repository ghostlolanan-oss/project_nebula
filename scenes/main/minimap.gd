extends TextureRect

@export var display_size: Vector2 = Vector2(200.0, 200.0)
@export var world_scale: float = UniverseGenerator.SYSTEM_SCALE # 100.0 for systems, 300.0 for galaxies

var ship_ref: Node2D
var blink_timer: float = 0.0

func _ready() -> void:
	# Position in the top-right corner with 16px margin
	custom_minimum_size = display_size
	size = display_size
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	position = Vector2(get_viewport_rect().size.x - display_size.x - 16.0, 16.0)
	
	# Keep pixel art crisp and stretch the 640x640 image to fit the 200x200 box
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func setup_minimap(blueprint_img: Image, player_ship: Node2D, scale_ratio: float) -> void:
	texture = ImageTexture.create_from_image(blueprint_img)
	ship_ref = player_ship
	world_scale = scale_ratio

func _process(delta: float) -> void:
	blink_timer += delta
	# Triggers _draw() every frame so the ship dot moves smoothly
	queue_redraw()

func _draw() -> void:
	# 1. Draw subtle radar border around the minimap
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.4, 0.7, 1.0, 0.5), false, 2.0)
	
	if ship_ref == null:
		return
		
	# 2. Convert 64,000x64,000 world coords -> 640x640 blueprint coords -> 200x200 UI coords
	var blueprint_pos := ship_ref.global_position / world_scale
	var ratio := size / float(UniverseGenerator.BLUEPRINT_SIZE)
	var minimap_pos := (blueprint_pos * ratio).clamp(Vector2.ZERO, size)
	
	# 3. Draw ship direction indicator line (shows where ship nose is pointing)
	var forward_dir := Vector2.UP.rotated(ship_ref.rotation)
	draw_line(minimap_pos, minimap_pos + forward_dir * 10.0, Color(1.0, 1.0, 1.0, 0.6), 1.5)
	
	# 4. Draw blinking white dot for the player ship
	var alpha := 0.5 + 0.5 * sin(blink_timer * 8.0)
	draw_circle(minimap_pos, 3.0, Color(1.0, 1.0, 1.0, alpha))
