extends Node2D
## Drop-in Planet & Stellar Shader Test Grid (All Planets + Stars + Black Hole)
## Attach to a Node2D in a new scene (e.g. res://scenes/test/PlanetShaderTestGrid.tscn).
##
## Controls while running:
##   WASD / Mouse  : Fly PlayerShip & inspect shaders up close
##   Q / E         : Rotate global star light direction around all shaded bodies
##   R             : Randomize seeds & tilts across the grid
##   C             : Toggle optional Clouds / FX layers

@export_dir var shaders_dir: String = "res://shaders/planet_v2"
@export var player_ship_scene: PackedScene = preload("res://scenes/ships/PlayerShip.tscn")
@export var background_scene: PackedScene = preload("res://scenes/main/space_background.tscn")

@export_group("Grid Layout")
@export var columns: int = 5
@export var column_spacing: float = 1120.0
@export var row_spacing: float = 1120.0
@export var default_planet_diameter: float = 650.0
@export var gas_giant_diameter: float = 820.0
@export var mercury_diameter: float = 480.0
@export var star_diameter: float = 1020.0

@export_group("Shader Defaults")
@export_range(32.0, 512.0, 2.0) var default_pixels: float = 240.0
@export_range(1.0, 12.0, 0.5) var outline_width_px: float = 3.0
@export_range(0.0, 360.0, 1.0) var light_angle_deg: float = 225.0
@export var light_distance: float = 0.35

const PLANET_DEFS: Array[Dictionary] = [
	{"name": "Mercury-Like",          "shader": "planet_mercury.gdshader",          "size_key": "mercury", "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Lava (Fissures)",       "shader": "planet_lava.gdshader",             "size_key": "default", "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Lava (Smooth Veins)",   "shader": "planet_lava_veins.gdshader",       "size_key": "default", "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Desert",                "shader": "planet_desert.gdshader",           "size_key": "default", "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Earth (Puffy Clouds)",  "shader": "planet_earth.gdshader",            "size_key": "default", "clouds": "planet_clouds.gdshader",             "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Earth (Wispy Clouds)",  "shader": "planet_earth.gdshader",            "size_key": "default", "clouds": "planet_clouds_wispy.gdshader",       "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Ice (Rounded Cracks)",  "shader": "planet_ice.gdshader",              "size_key": "default", "clouds": "planet_clouds_wispy.gdshader",       "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Ice (Icy Wind)",        "shader": "planet_ice_wind.gdshader",         "size_key": "default", "clouds": "planet_clouds_circular_wavy.gdshader",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Gas Giant (Pink-Purp)", "shader": "planet_gas_giant.gdshader",        "size_key": "gas",     "clouds": "",                                   "preset": 1,  "sync_overlay": false, "overlay_z": 2},
	{"name": "Gas Giant (Vortex)",    "shader": "planet_gas_giant_vortex.gdshader", "size_key": "gas",     "clouds": "",                                   "preset": 0,  "sync_overlay": false, "overlay_z": 2},
	{"name": "Red Dwarf",             "shader": "star_red_dwarf.gdshader",          "size_key": "star",    "clouds": "star_red_dwarf_corona.gdshader",     "preset": -1, "sync_overlay": true,  "overlay_z": 2},
	{"name": "Brown Dwarf",           "shader": "star_brown_dwarf.gdshader",        "size_key": "star",    "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Neutron (Pulsar)",      "shader": "star_neutron_pulsar.gdshader",     "size_key": "star",    "clouds": "star_neutron_pulsar_fx.gdshader",    "preset": -1, "sync_overlay": true,  "overlay_z": -1},
	{"name": "Neutron (Magnetar)",    "shader": "star_neutron_magnetar.gdshader",   "size_key": "star",    "clouds": "star_neutron_magnetar_fx.gdshader",  "preset": -1, "sync_overlay": true,  "overlay_z": 2},
	{"name": "Black Hole",            "shader": "star_black_hole.gdshader",         "size_key": "star",    "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Uranium Planet",        "shader": "planet_uranium.gdshader",               "size_key": "default", "clouds": "", "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Black Hole (Interst.)", "shader": "star_black_hole_interstellar.gdshader", "size_key": "star",    "clouds": "", "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Earth (Purple)",        "shader": "planet_earth_purple.gdshader",     "size_key": "default", "clouds": "planet_clouds.gdshader", "preset": -1, "sync_overlay": false, "overlay_z": 2},
	{"name": "Moon",          "shader": "planet_moon.gdshader",          "size_key": "mercury", "clouds": "",                                   "preset": -1, "sync_overlay": false, "overlay_z": 2},
]

var _white_tex: ImageTexture
var _all_mats: Array[ShaderMaterial] = []
var _body_pairs: Array[Dictionary] = []
var _cloud_sprites: Array[Sprite2D] = []
var _grid_root: Node2D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 42
	_create_white_texture()
	_setup_background()
	_build_grid()
	_setup_player_ship()
	_update_all_lights()


func _process(delta: float) -> void:
	var light_delta := 0.0
	if Input.is_key_pressed(KEY_Q):
		light_delta -= 65.0 * delta
	if Input.is_key_pressed(KEY_E):
		light_delta += 65.0 * delta
	if not is_zero_approx(light_delta):
		light_angle_deg = fposmod(light_angle_deg + light_delta, 360.0)
		_update_all_lights()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			_randomize_seeds()
		elif event.keycode == KEY_C:
			for sp in _cloud_sprites:
				sp.visible = not sp.visible


func _create_white_texture() -> void:
	var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(img)


func _setup_background() -> void:
	if get_node_or_null("SpaceBackground") != null or background_scene == null:
		return
	var bg := background_scene.instantiate()
	bg.name = "SpaceBackground"
	add_child(bg)


func _setup_player_ship() -> void:
	var ship := get_node_or_null("PlayerShip") as Node2D
	if ship == null and player_ship_scene != null:
		ship = player_ship_scene.instantiate() as Node2D
		ship.name = "PlayerShip"
		add_child(ship)
	if ship != null:
		var cols := maxi(columns, 1)
		var rows := ceili(float(PLANET_DEFS.size()) / float(cols))
		var grid_w := float(cols - 1) * column_spacing
		var grid_h := float(maxi(rows - 1, 0)) * row_spacing
		ship.position = Vector2(grid_w * 0.5, grid_h + 740.0)
		ship.z_index = 10

		var bg := get_node_or_null("SpaceBackground")
		var cam := ship.get_node_or_null("Camera2D") as Camera2D
		if bg != null and cam != null and bg.has_method(&"set_target_camera"):
			bg.set_target_camera(cam)


func _build_grid() -> void:
	if _grid_root != null:
		_grid_root.queue_free()
	_all_mats.clear()
	_body_pairs.clear()
	_cloud_sprites.clear()

	_grid_root = Node2D.new()
	_grid_root.name = "PlanetGrid"
	add_child(_grid_root)

	var cols := maxi(columns, 1)

	for idx in range(PLANET_DEFS.size()):
		var def: Dictionary = PLANET_DEFS[idx]
		var shader_path := shaders_dir.path_join(str(def["shader"]))
		if not ResourceLoader.exists(shader_path):
			push_warning("PlanetShaderTestGrid: missing shader at " + shader_path)
			continue
		var shader: Shader = load(shader_path)

		var diameter := default_planet_diameter
		var px_res := default_pixels
		if def["size_key"] == "gas":
			diameter = gas_giant_diameter
		elif def["size_key"] == "mercury":
			diameter = mercury_diameter
		elif def["size_key"] == "star":
			diameter = star_diameter
			px_res = minf(default_pixels * 1.25, 512.0)

		var col := idx % cols
		var row := idx / cols

		var holder := Node2D.new()
		holder.name = "Planet_%02d_%s" % [idx, str(def["name"]).replace(" ", "_")]
		holder.position = Vector2(float(col) * column_spacing, float(row) * row_spacing)
		_grid_root.add_child(holder)

		var seed_val := _rng.randf_range(1.5, 45.0)
		var rot_val := _rng.randf_range(0.0, TAU)

		var body_mat := ShaderMaterial.new()
		body_mat.shader = shader
		body_mat.set_shader_parameter("pixels", px_res)
		body_mat.set_shader_parameter("outline_width_px", outline_width_px)
		body_mat.set_shader_parameter("seed", seed_val)
		body_mat.set_shader_parameter("rotation", rot_val)
		if int(def["preset"]) >= 0:
			body_mat.set_shader_parameter("palette_preset", int(def["preset"]))
		_all_mats.append(body_mat)

		var body_sprite := Sprite2D.new()
		body_sprite.name = "Surface"
		body_sprite.texture = _white_tex
		body_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		body_sprite.scale = Vector2.ONE * diameter
		body_sprite.material = body_mat
		body_sprite.z_index = 0
		holder.add_child(body_sprite)

		var overlay_mat: ShaderMaterial = null
		var cloud_file: String = str(def["clouds"])
		var sync_overlay: bool = bool(def.get("sync_overlay", false))
		var overlay_z: int = int(def.get("overlay_z", 2))
		if cloud_file != "":
			var cloud_path := shaders_dir.path_join(cloud_file)
			if ResourceLoader.exists(cloud_path):
				overlay_mat = ShaderMaterial.new()
				overlay_mat.shader = load(cloud_path)
				overlay_mat.set_shader_parameter("pixels", px_res)
				overlay_mat.set_shader_parameter("outline_width_px", outline_width_px)
				overlay_mat.set_shader_parameter("seed", seed_val if sync_overlay else seed_val + 11.7)
				overlay_mat.set_shader_parameter("rotation", rot_val)
				_all_mats.append(overlay_mat)

				var cloud_sprite := Sprite2D.new()
				cloud_sprite.name = "FXLayer" if sync_overlay else "Clouds"
				cloud_sprite.texture = _white_tex
				cloud_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				cloud_sprite.scale = Vector2.ONE * diameter
				cloud_sprite.material = overlay_mat
				cloud_sprite.z_index = overlay_z
				holder.add_child(cloud_sprite)
				_cloud_sprites.append(cloud_sprite)

		_body_pairs.append({"body": body_mat, "overlay": overlay_mat, "sync": sync_overlay})

		var lbl := Label.new()
		lbl.text = "%s" % [def["name"]]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = Vector2(-140.0, diameter * 0.5 + 16.0)
		lbl.size = Vector2(280.0, 28.0)
		lbl.z_index = 3
		holder.add_child(lbl)


func _update_all_lights() -> void:
	var rad := deg_to_rad(light_angle_deg)
	var light_origin := Vector2(0.5, 0.5) + Vector2(cos(rad), sin(rad)) * light_distance
	for mat in _all_mats:
		mat.set_shader_parameter("light_origin", light_origin)


func _randomize_seeds() -> void:
	for pair in _body_pairs:
		var s := _rng.randf_range(1.5, 95.0)
		var r := _rng.randf_range(0.0, TAU)
		var body_mat: ShaderMaterial = pair["body"]
		body_mat.set_shader_parameter("seed", s)
		body_mat.set_shader_parameter("rotation", r)
		var overlay_mat: ShaderMaterial = pair["overlay"]
		if overlay_mat != null:
			overlay_mat.set_shader_parameter("seed", s if bool(pair["sync"]) else s + 11.7)
			overlay_mat.set_shader_parameter("rotation", r)
