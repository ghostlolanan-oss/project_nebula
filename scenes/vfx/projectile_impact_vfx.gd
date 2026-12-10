class_name ProjectileImpactVFX
extends Node2D

@export var particle_count: int = 14
@export var spread_angle_deg: float = 55.0
@export var speed_min: float = 95.0
@export var speed_max: float = 220.0
@export var lifetime_min: float = 0.28
@export var lifetime_max: float = 0.55

@export_group("Sinusoidal Pathing")
@export var wave_amp_min: float = 5.0
@export var wave_amp_max: float = 13.0
@export var wave_freq_min: float = 18.0
@export var wave_freq_max: float = 30.0

@export_group("Impact Lighting")
@export var impact_light_color: Color = Color(1.0, 0.72, 0.22, 1.0)
@export var impact_light_energy: float = 3.2
@export var impact_light_scale: float = 1.8
@export var impact_light_duration: float = 0.22

var _sparks: Array[Dictionary] = []
var _light_done: bool = false
var _setup_called: bool = false

static var _shared_light_tex: GradientTexture2D = null


func _ready() -> void:
	# Additive blend makes the drawn pixels glow like light particles
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat

	_spawn_impact_light()
	if not _setup_called:
		setup(Vector2.RIGHT, Vector2.LEFT)


func setup(projectile_dir: Vector2, surface_normal: Vector2 = Vector2.ZERO) -> void:
	_setup_called = true
	_sparks.clear()

	# Base rebound direction: opposite to incoming impact (blended with surface normal if available)
	var base_dir: Vector2 = -projectile_dir.normalized()
	if surface_normal.length_squared() > 0.01:
		base_dir = (surface_normal.normalized() * 0.65 + base_dir * 0.35).normalized()

	var spread_rad := deg_to_rad(spread_angle_deg)
	var palette: Array[Color] = [
		Color(1.0, 0.98, 0.78, 1.0),
		Color(1.0, 0.80, 0.18, 1.0),
		Color(1.0, 0.45, 0.05, 1.0),
	]

	for i in particle_count:
		var dir := base_dir.rotated(randf_range(-spread_rad, spread_rad)).normalized()
		var perp := Vector2(-dir.y, dir.x)
		_sparks.append({
			"dir": dir,
			"perp": perp,
			"dist": 0.0,
			"speed": randf_range(speed_min, speed_max),
			"drag": randf_range(2.4, 4.2),
			"amp": randf_range(wave_amp_min, wave_amp_max),
			"freq": randf_range(wave_freq_min, wave_freq_max),
			"phase": randf_range(0.0, TAU),
			"sign": 1.0 if randf() >= 0.5 else -1.0,
			"age": 0.0,
			"lifetime": randf_range(lifetime_min, lifetime_max),
			"size": randi_range(2, 3),
			"color": palette[i % palette.size()],
			"trail": PackedVector2Array(),
		})


func _spawn_impact_light() -> void:
	var light := PointLight2D.new()
	light.texture = _get_radial_light_texture()
	light.color = impact_light_color
	light.energy = impact_light_energy
	light.texture_scale = impact_light_scale
	light.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(light)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(light, "energy", 0.0, impact_light_duration) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(light, "texture_scale", impact_light_scale * 1.45, impact_light_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func() -> void:
		_light_done = true
		if is_instance_valid(light):
			light.queue_free()
	)


func _process(delta: float) -> void:
	var any_alive := false

	for s in _sparks:
		s["age"] += delta
		var age: float = s["age"]
		var life: float = s["lifetime"]
		if age >= life:
			continue

		any_alive = true
		var t_norm := age / life

		# Forward travel with smooth exponential drag
		s["speed"] = maxf(s["speed"] * exp(-s["drag"] * delta), 12.0)
		s["dist"] += s["speed"] * delta

		# Sinusoidal lateral displacement perpendicular to travel axis
		var envelope := minf(t_norm * 5.0, 1.0) * (1.0 - t_norm * 0.35)
		var lateral: float = sin(age * s["freq"] + s["phase"]) * s["amp"] * s["sign"] * envelope
		var pos: Vector2 = s["dir"] * s["dist"] + s["perp"] * lateral

		var trail: PackedVector2Array = s["trail"]
		trail.append(pos)
		if trail.size() > 6:
			trail.remove_at(0)
		s["trail"] = trail

	queue_redraw()

	if not any_alive and _light_done:
		queue_free()


func _draw() -> void:
	for s in _sparks:
		var age: float = s["age"]
		var life: float = s["lifetime"]
		if age >= life:
			continue

		var trail: PackedVector2Array = s["trail"]
		if trail.is_empty():
			continue

		var fade := 1.0 - (age / life)
		var base_col: Color = s["color"]
		var px_size: float = float(s["size"])

		# Draw fading sinusoidal trail dots so the wave curve is unmistakably visible
		var count := trail.size()
		for idx in count:
			var seg_ratio := float(idx + 1) / float(count)
			var c := base_col
			c.a = fade * seg_ratio * (0.95 if idx == count - 1 else 0.45)
			var sz := px_size if idx == count - 1 else maxf(1.0, px_size - 1.0)
			var p := trail[idx].round()
			draw_rect(Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), c)


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
		grad.add_point(0.35, Color(1.0, 0.85, 0.55, 0.55))
		grad.set_color(1, Color(0.0, 0.0, 0.0, 0.0))

		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 128
		tex.height = 128
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_shared_light_tex = tex
	return _shared_light_tex
