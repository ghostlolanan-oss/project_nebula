extends Node2D
## New Enemy Variants Combat Test Scene (2 Laser + 2 AoE Cannon)
## Controls:
##   WASD / Mouse : Fly & fight with PlayerShip
##   1            : Spawn CrimsonLance (Laser 1 - Rail-Laser)
##   2            : Spawn SolarViper   (Laser 2 - Plasma Beam)
##   3            : Spawn CinderMortar (AoE 1 - Plasma Mortar)
##   4            : Spawn ArcBomber    (AoE 2 - Mag-Arc Bomb)
##   5            : Spawn full squad of all 4 new enemies
##   R            : Clear all active enemies & respawn full squad

@export var player_ship_scene: PackedScene = preload("res://scenes/ships/PlayerShip.tscn")
@export var background_scene: PackedScene = preload("res://scenes/main/space_background.tscn")

const ENEMY_SCENES: Array[PackedScene] = [
	preload("res://scenes/ships/CrimsonLance.tscn"),
	preload("res://scenes/ships/SolarViper.tscn"),
	preload("res://scenes/ships/CinderMortar.tscn"),
	preload("res://scenes/ships/ArcBomber.tscn"),
]
const ENEMY_NAMES: PackedStringArray = [
	"CrimsonLance (Laser 1)",
	"SolarViper (Laser 2)",
	"CinderMortar (AoE 1)",
	"ArcBomber (AoE 2)",
]

@export var spawn_distance: float = 950.0
@export var light_angle_deg: float = 225.0

var _ship: Node2D = null
var _star_light: PointLight2D = null
var _enemies_root: Node2D = null
var _hud_label: Label = null


func _ready() -> void:
	_setup_background()
	_setup_player_ship()
	_setup_star_light()
	_setup_hud()
	_enemies_root = Node2D.new()
	_enemies_root.name = "TestEnemies"
	add_child(_enemies_root)
	_spawn_full_squad()


func _process(_delta: float) -> void:
	if _star_light != null and is_instance_valid(_ship):
		var light_dir: Vector2 = Vector2.from_angle(deg_to_rad(light_angle_deg))
		_star_light.global_position = _ship.global_position + light_dir * 320.0


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return

	match key_ev.keycode:
		KEY_1:
			_spawn_enemy_by_index(0, randf() * TAU)
		KEY_2:
			_spawn_enemy_by_index(1, randf() * TAU)
		KEY_3:
			_spawn_enemy_by_index(2, randf() * TAU)
		KEY_4:
			_spawn_enemy_by_index(3, randf() * TAU)
		KEY_5:
			_spawn_full_squad()
		KEY_R:
			_clear_enemies()
			_spawn_full_squad()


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
		_ship.position = Vector2.ZERO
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
	_star_light.texture_scale = 18.0
	_star_light.height = 160.0
	_star_light.energy = 1.65
	_star_light.color = Color(1.0, 0.94, 0.82)
	_star_light.blend_mode = Light2D.BLEND_MODE_ADD
	_star_light.range_item_cull_mask = 2
	add_child(_star_light)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TestHUD"
	add_child(layer)

	_hud_label = Label.new()
	_hud_label.position = Vector2(18.0, 14.0)
	_hud_label.text = "[1] CrimsonLance (Rail Laser)   [2] SolarViper (Plasma Laser)   [3] CinderMortar (Plasma AoE)   [4] ArcBomber (Mag AoE)   [5] Spawn All 4   [R] Reset"
	layer.add_child(_hud_label)


func _clear_enemies() -> void:
	if _enemies_root == null:
		return
	for child: Node in _enemies_root.get_children():
		child.queue_free()


func _spawn_full_squad() -> void:
	for i: int in range(ENEMY_SCENES.size()):
		var ang: float = -PI * 0.75 + float(i) * (TAU / float(ENEMY_SCENES.size()))
		_spawn_enemy_by_index(i, ang)


func _spawn_enemy_by_index(idx: int, angle_rad: float) -> void:
	if idx < 0 or idx >= ENEMY_SCENES.size() or _enemies_root == null:
		return
	var scene: PackedScene = ENEMY_SCENES[idx]
	var enemy := scene.instantiate() as Node2D
	if enemy == null:
		return
	var center: Vector2 = _ship.global_position if is_instance_valid(_ship) else Vector2.ZERO
	enemy.global_position = center + Vector2.from_angle(angle_rad) * spawn_distance
	enemy.rotation = (center - enemy.global_position).angle() + PI * 0.5
	enemy.z_index = 9
	_enemies_root.add_child(enemy)
	print("Spawned ", ENEMY_NAMES[idx])
