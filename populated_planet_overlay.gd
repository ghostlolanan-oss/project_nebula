class_name PopulatedPlanetOverlay
extends Node2D

@export var defense_orbit_speed: float = 0.08
@export var defense_orbit_gap: float = 110.0
@export var orbital_gun_count: int = 3
@export var first_quest: QuestData

@onready var orbital_defenses: Node2D = $OrbitalDefenses
@onready var quest_box: FloatingQuestBox = $FloatingQuestBox

var _planet_radius: float = 600.0
var _gun_polys: Array[Polygon2D] = []
var _shield_gen_poly: Polygon2D
var _shield_ring: Line2D
var _is_repaired: bool = false
var _flicker_time: float = 0.0


func _ready() -> void:
	_ensure_nodes()
	orbital_defenses.z_index = -1
	if quest_box != null and not quest_box.quest_turned_in.is_connected(_on_quest_turned_in):
		quest_box.quest_turned_in.connect(_on_quest_turned_in)


func _ensure_nodes() -> void:
	if orbital_defenses == null:
		orbital_defenses = get_node_or_null("OrbitalDefenses") as Node2D
		if orbital_defenses == null:
			orbital_defenses = Node2D.new()
			orbital_defenses.name = "OrbitalDefenses"
			add_child(orbital_defenses)
	if quest_box == null:
		quest_box = get_node_or_null("FloatingQuestBox") as FloatingQuestBox


func setup(p_planet_radius: float) -> void:
	_ensure_nodes()
	_planet_radius = p_planet_radius

	if first_quest == null:
		first_quest = QuestData.new()
		first_quest.quest_id = &"restore_homeworld_defenses"
		first_quest.title = "ORBITAL DEFENSE REPAIR"
		first_quest.description = "Mine asteroids and deliver 5 of each ore to repair the broken orbital guns & shield generator."
		first_quest.required_resources = {&"gray": 5, &"gold": 5}
		first_quest.completed_text = "ORBITAL GUNS & SHIELD GENERATOR RESTORED."

	_build_placeholder_defenses()

	if quest_box != null:
		var box_offset := Vector2(_planet_radius + 310.0, -_planet_radius * 0.45)
		quest_box.setup(first_quest, _planet_radius, box_offset)

	if QuestManager.is_completed(first_quest.quest_id):
		_set_repaired_visuals(true)


func _process(delta: float) -> void:
	orbital_defenses.rotation += defense_orbit_speed * delta
	if _shield_ring != null and not _is_repaired:
		_flicker_time += delta
		_shield_ring.modulate.a = 0.22 + 0.16 * absf(sin(_flicker_time * 5.0))


func _build_placeholder_defenses() -> void:
	for c in orbital_defenses.get_children():
		c.queue_free()
	_gun_polys.clear()

	var orbit_r := _planet_radius + defense_orbit_gap

	# 1. Broken Orbital Guns (placeholder Polygon2D turret + crooked barrel)
	for i in range(orbital_gun_count):
		var angle := (TAU * float(i) / float(orbital_gun_count)) + 0.4
		var gun_root := Node2D.new()
		gun_root.name = "BrokenOrbitalGun_%d" % i
		gun_root.position = Vector2.from_angle(angle) * orbit_r
		gun_root.rotation = angle

		var poly := Polygon2D.new()
		poly.polygon = PackedVector2Array([
			Vector2(-24, -18), Vector2(16, -14), Vector2(40, -6),
			Vector2(40, 4), Vector2(14, 14), Vector2(-24, 18),
		])
		poly.color = Color("#5b4a4a") # Damaged dark iron/rust placeholder
		gun_root.add_child(poly)
		orbital_defenses.add_child(gun_root)
		_gun_polys.append(poly)

	# 2. Broken Shield Generator (placeholder Polygon2D hexagonal orbital station)
	var gen_angle := -PI * 0.5
	var gen_root := Node2D.new()
	gen_root.name = "BrokenShieldGenerator"
	gen_root.position = Vector2.from_angle(gen_angle) * (orbit_r + 35.0)
	gen_root.rotation = gen_angle

	_shield_gen_poly = Polygon2D.new()
	_shield_gen_poly.polygon = PackedVector2Array([
		Vector2(-28, -16), Vector2(0, -34), Vector2(28, -16),
		Vector2(28, 16), Vector2(0, 34), Vector2(-28, 16),
	])
	_shield_gen_poly.color = Color("#545a66") # Offline grey placeholder
	gen_root.add_child(_shield_gen_poly)
	orbital_defenses.add_child(gen_root)

	# 3. Broken Shield Arc (partial flickering ring -> becomes full ring when repaired)
	_shield_ring = Line2D.new()
	_shield_ring.name = "PlanetaryShieldRing"
	_shield_ring.width = 4.0
	orbital_defenses.add_child(_shield_ring)
	_set_repaired_visuals(false)


func _set_repaired_visuals(repaired: bool) -> void:
	_is_repaired = repaired
	for poly in _gun_polys:
		poly.color = Color("#4ee8c8") if repaired else Color("#5b4a4a")
	if _shield_gen_poly != null:
		_shield_gen_poly.color = Color("#6de0f2") if repaired else Color("#545a66")

	if _shield_ring != null:
		var ring_r := _planet_radius + 42.0
		var pts := PackedVector2Array()
		var segs := 64
		var arc_end := TAU if repaired else TAU * 0.35
		for s in range(segs + 1):
			var a := arc_end * float(s) / float(segs)
			pts.append(Vector2.from_angle(a) * ring_r)
		_shield_ring.closed = repaired
		_shield_ring.points = pts
		_shield_ring.default_color = Color(0.32, 0.88, 1.0, 0.55) if repaired else Color(0.85, 0.38, 0.28, 0.45)
		_shield_ring.modulate.a = 1.0


func _on_quest_turned_in(_quest_id: StringName) -> void:
	_set_repaired_visuals(true)
