extends Node2D
## Asteroid Shader Variant Test Scene
## Controls:
##   WASD / Mouse : Fly PlayerShip & inspect shaders up close
##   LMB / Space  : Shoot asteroids to test cracks, debris & smoke
##   Q / E        : Rotate star light angle live (test metallic glints & ice reflections)
##   R            : Respawn all asteroids with fresh random seeds

@export_dir var shaders_dir: String = "res://shaders/asteroids"
@export var asteroid_scene: PackedScene = preload("res://Asteroid.tscn")
@export var player_ship_scene: PackedScene = preload("res://scenes/ships/PlayerShip.tscn")
@export var background_scene: PackedScene = preload("res://scenes/main/space_background.tscn")

@export_group("Layout")
@export_range(2, 5, 1) var asteroids_per_variant: int = 3
@export var column_spacing: float = 420.0
@export var row_spacing: float = 340.0
@export var light_angle_deg: float = 225.0

const VARIANT_DEFS: Array[Dictionary] = [
	{"name": "ROCKY (DEFAULT)",     "enum_idx": 0, "shader": ""},
	{"name": "ICY (GLACIAL)",       "enum_idx": 1, "shader": "asteroid_icy.gdshader"},
	{"name": "METALLIC SILVER",     "enum_idx": 2, "shader": "asteroid_metallic_silver.gdshader"},
	{"name": "METALLIC + GOLD",     "enum_idx": 3, "shader": "asteroid_metallic_gold.gdshader"},
	{"name": "DARK BLUE ROUND ICE", "enum_idx": 4, "shader": "asteroid_dark_blue_ice.gdshader"},
	{"name": "OBSIDIAN GLASS",      "enum_idx": 5, "shader": "asteroid_obsidian.gdshader"},
]

var _rng := RandomNumberGenerator.new()
var _shader_cache: Dictionary = {}
var _asteroids_root: Node2D = null
var _ship: Node2D = null
var _star_light: PointLight2D = null
var _spawned_asteroids: Array[Asteroid] = []


func _ready() -> void:
	_rng.seed = 42
	_setup_background()
	_setup_player_ship()
	_setup_star_light()
	_spawn_all_variants()
	_update_lights()


func _process(delta: float) -> void:
	var light_delta: float = 0.0
	if Input.is_key_pressed(KEY_Q):
		light_delta -= 75.0 * delta
	if Input.is_key_pressed(KEY_E):
		light_delta += 75.0 * delta
	if not is_zero_approx(light_delta):
		light_angle_deg = fposmod(light_angle_deg + light_delta, 360.0)
		_update_lights()
	elif _star_light != null and is_instance_valid(_ship):
		var light_dir: Vector2 = Vector2.from_angle(deg_to_rad(light_angle_deg))
		_star_light.global_position = _ship.global_position + light_dir * 320.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_rng.randomize()
			_spawn_all_variants()
			_update_lights()


func _setup_background() -> void:
	if get_node_or_null("SpaceBackground") != null or background_scene == null:
		return
	var bg: Node = background_scene.instantiate()
	bg.name = "SpaceBackground"
	add_child(bg)


func _setup_player_ship() -> void:
	_ship = get_node_or_null("PlayerShip") as Node2D
	if _ship == null and player_ship_scene != null:
		_ship = player_ship_scene.instantiate() as Node2D
		_ship.name = "PlayerShip"
		add_child(_ship)

	if _ship != null:
		var total_w: float = float(VARIANT_DEFS.size() - 1) * column_spacing
		var total_h: float = float(asteroids_per_variant - 1) * row_spacing
		_ship.position = Vector2(total_w * 0.5, total_h + 360.0)
		_ship.z_index = 10

		var bg: Node = get_node_or_null("SpaceBackground")
		var cam := _ship.get_node_or_null("Camera2D") as Camera2D
		if bg != null and cam != null and bg.has_method(&"set_target_camera"):
			bg.set_target_camera(cam)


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
	_star_light.name = "TestStarLight"
	_star_light.texture = tex
	_star_light.texture_scale = 8.0
	_star_light.height = 160.0
	_star_light.energy = 1.6
	_star_light.color = Color(1.0, 0.94, 0.82)
	_star_light.blend_mode = Light2D.BLEND_MODE_ADD
	_star_light.range_item_cull_mask = 2
	add_child(_star_light)


func _spawn_all_variants() -> void:
	if _asteroids_root != null and is_instance_valid(_asteroids_root):
		_asteroids_root.queue_free()
	_spawned_asteroids.clear()

	_asteroids_root = Node2D.new()
	_asteroids_root.name = "TestAsteroids"
	add_child(_asteroids_root)

	var star_pos: Vector2 = _compute_virtual_star_pos()

	for col in range(VARIANT_DEFS.size()):
		var vdef: Dictionary = VARIANT_DEFS[col]
		var col_x: float = float(col) * column_spacing

		# Column header label
		var lbl := Label.new()
		lbl.text = str(vdef["name"])
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = Vector2(col_x - 140.0, -210.0)
		lbl.size = Vector2(280.0, 28.0)
		lbl.z_index = 5
		_asteroids_root.add_child(lbl)

		var variant_shader: Shader = _resolve_variant_shader(str(vdef["shader"]))

		for row in range(asteroids_per_variant):
			var ast := asteroid_scene.instantiate() as Asteroid
			if ast == null:
				continue

			# Alternate Large and Medium so you can judge crystal/dome scale on both sizes
			if row % 2 == 0:
				ast.size_tier = Asteroid.SizeTier.LARGE
				ast.health = 96.0
			else:
				ast.size_tier = Asteroid.SizeTier.MEDIUM
				ast.health = 40.0

			ast.asteroid_seed = _rng.randi()
			ast.star_world_pos = star_pos
			ast.position = Vector2(col_x, float(row) * row_spacing)

			# Works both if you've added `asteroid_variant` to asteroid.gd OR before editing asteroid.gd
			if "asteroid_variant" in ast:
				ast.set(&"asteroid_variant", int(vdef["enum_idx"]))
			elif variant_shader != null:
				var poly := ast.get_node_or_null("Polygon2D") as Polygon2D
				if poly != null:
					var fresh_mat := ShaderMaterial.new()
					fresh_mat.shader = variant_shader
					poly.material = fresh_mat

			_asteroids_root.add_child(ast)
			if ast.has_method(&"reset_physics_interpolation"):
				ast.reset_physics_interpolation()
			ast.update_star_light(star_pos)
			_spawned_asteroids.append(ast)


func _resolve_variant_shader(filename: String) -> Shader:
	if filename == "":
		return null
	if _shader_cache.has(filename):
		return _shader_cache[filename] as Shader

	var base: String = shaders_dir.rstrip("/")
	var candidates: PackedStringArray = [
		"%s/%s" % [base, filename],
		"res://shaders/asteroids/%s" % filename,
		"res://shaders/%s" % filename,
		"res://%s" % filename,
	]
	for p in candidates:
		if ResourceLoader.exists(p):
			var sh := load(p) as Shader
			_shader_cache[filename] = sh
			return sh

	push_warning("AsteroidShaderTest: Could not find '%s' in '%s' or res://shaders/" % [filename, base])
	return null


func _compute_virtual_star_pos() -> Vector2:
	var total_w: float = float(VARIANT_DEFS.size() - 1) * column_spacing
	var total_h: float = float(asteroids_per_variant - 1) * row_spacing
	var grid_center := Vector2(total_w * 0.5, total_h * 0.5)
	return grid_center + Vector2.from_angle(deg_to_rad(light_angle_deg)) * 50000.0


func _update_lights() -> void:
	var star_pos: Vector2 = _compute_virtual_star_pos()
	for ast in _spawned_asteroids:
		if is_instance_valid(ast):
			ast.update_star_light(star_pos)

	if _star_light != null and is_instance_valid(_ship):
		var light_dir: Vector2 = Vector2.from_angle(deg_to_rad(light_angle_deg))
		_star_light.global_position = _ship.global_position + light_dir * 320.0
