class_name SpaceBackgroundGenerator
extends RefCounted

# Curated Power of Ten non-black base sky colors (for Layer 0 void cross-fading)
const VOID_COLORS: Array[Color] = [
	Color("#161923"), # deep slate
	Color("#141d22"), # abyssal teal
]


static func get_void_color_for_seed(sector_seed: int) -> Color:
	return VOID_COLORS[absi(sector_seed) % VOID_COLORS.size()]


# Generates a seamless starfield Image (tier 0 = far, 1 = mid, 2 = near)
static func generate_starfield_image(tier: int, tile_size: int = 1024, star_seed: int = 101) -> Image:
	var img := Image.create(tile_size, tile_size, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = star_seed + tier * 7919

	var star_palette: Array[Color] = [
		Color("#8fa1bd"), # pale slate blue
		Color("#c9d4e3"), # cool star white
		Color("#e6d8bd"), # warm cream
		Color("#cfa37c"), # muted amber
		Color("#b59ac4"), # dusty lavender
		Color("#88b8b8"), # faint teal
	]

	var inner_offsets: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	]
	var outer_offsets: Array[Vector2i] = [
		Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2),
	]

	var star_count: int = 260 if tier == 0 else (115 if tier == 1 else 44)
	var min_alpha: float = 0.35 if tier == 0 else (0.55 if tier == 1 else 0.78)
	var max_alpha: float = 0.72 if tier == 0 else (0.90 if tier == 1 else 1.0)

	for i in star_count:
		var sx: int = rng.randi_range(0, tile_size - 1)
		var sy: int = rng.randi_range(0, tile_size - 1)
		var col: Color = star_palette[rng.randi() % star_palette.size()]
		col.a = rng.randf_range(min_alpha, max_alpha)

		if tier == 0:
			_set_wrapped_pixel(img, sx, sy, tile_size, col)
		elif tier == 1:
			if rng.randf() < 0.65:
				_set_wrapped_pixel(img, sx, sy, tile_size, col)
			else:
				var halo := Color(col.r, col.g, col.b, col.a * 0.42)
				_set_wrapped_pixel(img, sx, sy, tile_size, col)
				_set_wrapped_pixel(img, sx + 1, sy, tile_size, halo)
				_set_wrapped_pixel(img, sx, sy + 1, tile_size, halo)
				_set_wrapped_pixel(img, sx + 1, sy + 1, tile_size, halo * 0.7)
		else:
			if rng.randf() < 0.32:
				var core := Color(minf(col.r * 1.2, 1.0), minf(col.g * 1.2, 1.0), minf(col.b * 1.2, 1.0), 1.0)
				var arm_in := Color(col.r, col.g, col.b, 0.72)
				var arm_out := Color(col.r, col.g, col.b, 0.32)
				_set_wrapped_pixel(img, sx, sy, tile_size, core)
				for off: Vector2i in inner_offsets:
					_set_wrapped_pixel(img, sx + off.x, sy + off.y, tile_size, arm_in)
				for off: Vector2i in outer_offsets:
					_set_wrapped_pixel(img, sx + off.x, sy + off.y, tile_size, arm_out)
			else:
				var sub := Color(col.r, col.g, col.b, col.a * 0.78)
				_set_wrapped_pixel(img, sx, sy, tile_size, col)
				_set_wrapped_pixel(img, sx + 1, sy, tile_size, sub)
				_set_wrapped_pixel(img, sx, sy + 1, tile_size, sub)
				_set_wrapped_pixel(img, sx + 1, sy + 1, tile_size, Color(col.r, col.g, col.b, col.a * 0.55))

	return img


static func generate_starfield_texture(tier: int, tile_size: int = 1024, star_seed: int = 101) -> ImageTexture:
	return ImageTexture.create_from_image(generate_starfield_image(tier, tile_size, star_seed))


static func _set_wrapped_pixel(img: Image, x: int, y: int, size: int, col: Color) -> void:
	var wx: int = posmod(x, size)
	var wy: int = posmod(y, size)
	var existing: Color = img.get_pixel(wx, wy)
	if col.a >= existing.a:
		img.set_pixel(wx, wy, col)
