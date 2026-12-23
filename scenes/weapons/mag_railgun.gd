class_name MagRailgun
extends Node2D

signal charge_updated(ratio: float, is_ready: bool)
signal charge_ready()
signal railgun_fired()

const TRAIL_SHADER_PATH := "res://shaders/mag_railgun_trail.gdshader"

enum State {
	IDLE,
	CHARGING,
	CHARGED_READY,
}

@export_group("Focus Charge Timing")
@export var charge_duration: float = 1.25
@export var focus_start_offset: float = 38.0
@export var focus_line_length: float = 900.0
@export var focus_color: Color = Color(0.32, 0.84, 1.0, 0.82)
@export var focus_ready_color: Color = Color(0.92, 0.99, 1.0, 1.0)

@export_group("Instantaneous Shot & Simmering Trail")
@export var max_range: float = 1450.0
@export var damage: float = 95.0
@export var max_pierce_hits: int = 3
@export var pierce_damage_retention: float = 0.80
@export var trail_duration: float = 1.55
@export var trail_canvas_width: float = 128.0
@export var wind_strength_px: float = 54.0
@export_flags_2d_physics var hit_mask: int = 14

@export_group("Lighting")
@export var light_color: Color = Color(0.45, 0.90, 1.0, 1.0)
@export var muzzle_flash_energy: float = 4.2

var shooter: Node2D = null
var state: State = State.IDLE

var _charge_timer: float = 0.0
var _ready_pulse_time: float = 0.0
var _ready_burst_t: float = 0.0
var _time: float = 0.0
var _muzzle_light: PointLight2D = null

static var _shared_light_tex: GradientTexture2D = null
static var _shared_spark_tex: ImageTexture = null


func _ready() -> void:
	z_index = 14
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_setup_muzzle_light()


func _setup_muzzle_light() -> void:
	_muzzle_light = PointLight2D.new()
	_muzzle_light.name = "RailgunMuzzleLight"
	_muzzle_light.texture = _get_radial_light_texture()
	_muzzle_light.color = light_color
	_muzzle_light.energy = 0.0
	_muzzle_light.texture_scale = 1.5
	_muzzle_light.blend_mode = Light2D.BLEND_MODE_ADD
	_muzzle_light.range_item_cull_mask = 3
	add_child(_muzzle_light)


func is_busy() -> bool:
	return state != State.IDLE


func get_charge_ratio() -> float:
	if state == State.CHARGED_READY:
		return 1.0
	if state == State.CHARGING:
		return clampf(_charge_timer / maxf(charge_duration, 0.01), 0.0, 1.0)
	return 0.0


func begin_charge(owner_ship: Node2D) -> void:
	if state != State.IDLE:
		return
	shooter = owner_ship
	state = State.CHARGING
	_charge_timer = 0.0
	_ready_pulse_time = 0.0
	_ready_burst_t = 0.0
	charge_updated.emit(0.0, false)
	queue_redraw()


func release_fire() -> bool:
	if state == State.CHARGED_READY:
		_fire_instantaneous_shot()
		return true
	elif state == State.CHARGING:
		cancel_charge()
		return false
	return false


func cancel_charge() -> void:
	if state != State.IDLE:
		state = State.IDLE
		_charge_timer = 0.0
		if _muzzle_light != null:
			_muzzle_light.energy = 0.0
		charge_updated.emit(0.0, false)
		queue_redraw()


func _physics_process(delta: float) -> void:
	_time += delta
	match state:
		State.IDLE:
			return

		State.CHARGING:
			_charge_timer += delta
			var ratio: float = clampf(_charge_timer / maxf(charge_duration, 0.01), 0.0, 1.0)
			if _muzzle_light != null:
				_muzzle_light.energy = 0.30 + ratio * 1.45
				_muzzle_light.texture_scale = 0.85 + ratio * 0.75
			if ratio >= 1.0:
				state = State.CHARGED_READY
				_ready_pulse_time = 0.0
				_ready_burst_t = 0.01
				charge_updated.emit(1.0, true)
				charge_ready.emit()
			else:
				charge_updated.emit(ratio, false)
			queue_redraw()

		State.CHARGED_READY:
			_ready_pulse_time += delta
			if _ready_burst_t > 0.0 and _ready_burst_t < 1.0:
				_ready_burst_t = minf(_ready_burst_t + delta * 3.6, 1.0)
			if _muzzle_light != null:
				var p: float = sin(_ready_pulse_time * 18.0) * 0.5 + 0.5
				_muzzle_light.energy = 2.0 + p * 1.2
				_muzzle_light.texture_scale = 1.6 + p * 0.3
			queue_redraw()


func _fire_instantaneous_shot() -> void:
	state = State.IDLE
	_charge_timer = 0.0
	queue_redraw()

	var origin: Vector2 = global_position
	var forward: Vector2 = -global_transform.y.normalized()
	var end_pos: Vector2 = origin + forward * max_range

	# Instantaneous piercing hitscan trace (up to max_pierce_hits along the line!)
	var excluded: Array[RID] = _get_shooter_rids()
	var hit_positions: Array[Vector2] = []
	var final_length: float = max_range
	var did_hit_solid: bool = false
	var cur_damage: float = damage

	for _step: int in range(maxi(max_pierce_hits, 1)):
		var query := PhysicsRayQueryParameters2D.create(origin, end_pos, hit_mask)
		query.collide_with_bodies = true
		query.collide_with_areas = true
		query.hit_from_inside = true
		query.exclude = excluded

		var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			break

		var col_obj: Object = hit["collider"]
		var hit_pos: Vector2 = hit["position"]
		if col_obj is CollisionObject2D:
			excluded.append((col_obj as CollisionObject2D).get_rid())

		if col_obj is Node and not _is_from_shooter(col_obj as Node):
			var target := col_obj as Node
			_apply_damage(target, cur_damage, hit_pos)
			hit_positions.append(hit_pos)
			cur_damage *= pierce_damage_retention

			# Stop cleanly on asteroids or capital ship armor after dealing full hit; pierce dogfighters/raiders!
			if target is Asteroid or target is CapitalShipPart:
				final_length = maxf(origin.distance_to(hit_pos), 18.0)
				did_hit_solid = true
				break

	# Spawn world-space detached sparkling simmering railgun trail!
	_spawn_simmering_trail(origin, forward, final_length, did_hit_solid, hit_positions)

	# Brief bright muzzle flash on ship
	if _muzzle_light != null:
		_muzzle_light.energy = muzzle_flash_energy
		_muzzle_light.texture_scale = 2.4
		var ltw := create_tween()
		ltw.tween_property(_muzzle_light, "energy", 0.0, 0.24) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	charge_updated.emit(0.0, false)
	railgun_fired.emit()


func _spawn_simmering_trail(origin: Vector2, forward: Vector2, length_px: float, hit_solid: bool, hit_positions: Array[Vector2]) -> void:
	var root := get_tree().current_scene
	if root == null:
		return

	var trail_holder := Node2D.new()
	trail_holder.name = "RailgunSimmeringTrail"
	trail_holder.z_index = 15
	trail_holder.global_position = origin
	trail_holder.rotation = forward.angle() + PI * 0.5
	trail_holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(trail_holder)

	# 1. Shader-driven instantaneous flash + sparkling simmering ionized path
	var rect := ColorRect.new()
	rect.name = "TrailRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.size = Vector2(trail_canvas_width, length_px)
	rect.position = Vector2(-trail_canvas_width * 0.5, -length_px)
	trail_holder.add_child(rect)

	var mat: ShaderMaterial = null
	if ResourceLoader.exists(TRAIL_SHADER_PATH):
		mat = ShaderMaterial.new()
		mat.shader = load(TRAIL_SHADER_PATH) as Shader
		mat.set_shader_parameter(&"canvas_width", trail_canvas_width)
		mat.set_shader_parameter(&"beam_length", length_px)
		mat.set_shader_parameter(&"progress", 0.0)
		mat.set_shader_parameter(&"hit_active", 1.0 if hit_solid else 0.0)
		# Consistent directional breeze perpendicular-diagonal to the shot so simmering particles sweep across!
		var wind_side: float = 1.0 if randf() > 0.5 else -1.0
		var local_wind := Vector2(wind_side * 0.92, randf_range(-0.35, 0.35)).normalized()
		mat.set_shader_parameter(&"wind_dir", local_wind)
		mat.set_shader_parameter(&"wind_strength_px", wind_strength_px)
		mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		rect.material = mat

	# 2. World-space simmering sparkling particles distributed cleanly along the entire rail path!
	var sim_particles := CPUParticles2D.new()
	sim_particles.name = "SimmeringPathParticles"
	sim_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sim_particles.texture = _get_spark_texture()
	sim_particles.position = Vector2(0.0, -length_px * 0.5)
	sim_particles.one_shot = true
	sim_particles.explosiveness = 0.88
	sim_particles.amount = clampi(int(length_px / 14.0), 28, 120)
	sim_particles.lifetime = trail_duration * 0.92
	sim_particles.randomness = 0.42
	sim_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sim_particles.emission_rect_extents = Vector2(4.0, length_px * 0.5)
	var p_wind := Vector2(1.0, -0.32).normalized()
	if mat != null:
		var wd: Vector2 = mat.get_shader_parameter(&"wind_dir")
		p_wind = Vector2(wd.x, -wd.y).normalized()
	sim_particles.direction = p_wind
	sim_particles.spread = 48.0
	sim_particles.gravity = p_wind * 42.0
	sim_particles.initial_velocity_min = 16.0
	sim_particles.initial_velocity_max = 52.0
	sim_particles.damping_min = 8.0
	sim_particles.damping_max = 22.0
	sim_particles.scale_amount_min = 0.70
	sim_particles.scale_amount_max = 1.50

	var p_ramp := Gradient.new()
	p_ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.65, 1.0])
	p_ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(0.75, 0.96, 1.0, 0.95),
		Color(0.24, 0.75, 1.0, 0.70),
		Color(0.08, 0.30, 0.85, 0.0),
	])
	sim_particles.color_ramp = p_ramp
	sim_particles.emitting = true
	trail_holder.add_child(sim_particles)

	# 3. Impact spark bursts at every hit point along the shot!
	for hp: Vector2 in hit_positions:
		var burst := CPUParticles2D.new()
		burst.top_level = true
		burst.z_index = 17
		burst.global_position = hp
		burst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		burst.texture = _get_spark_texture()
		burst.one_shot = true
		burst.explosiveness = 0.95
		burst.amount = 18
		burst.lifetime = 0.45
		burst.spread = 180.0
		burst.gravity = Vector2.ZERO
		burst.initial_velocity_min = 65.0
		burst.initial_velocity_max = 210.0
		burst.damping_min = 140.0
		burst.damping_max = 240.0
		burst.scale_amount_min = 0.9
		burst.scale_amount_max = 1.7
		burst.color_ramp = p_ramp
		burst.emitting = true
		trail_holder.add_child(burst)

		var hit_light := PointLight2D.new()
		hit_light.top_level = true
		hit_light.global_position = hp
		hit_light.texture = _get_radial_light_texture()
		hit_light.color = light_color
		hit_light.energy = 3.2
		hit_light.texture_scale = 1.6
		hit_light.blend_mode = Light2D.BLEND_MODE_ADD
		hit_light.range_item_cull_mask = 3
		trail_holder.add_child(hit_light)
		var htw := trail_holder.create_tween()
		htw.tween_property(hit_light, "energy", 0.0, 0.32).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	var tw := trail_holder.create_tween()
	if mat != null:
		tw.tween_method(
			func(v: float) -> void:
				if is_instance_valid(mat):
					mat.set_shader_parameter(&"progress", v),
			0.0,
			1.0,
			trail_duration
		).set_trans(Tween.TRANS_LINEAR)
	else:
		tw.tween_interval(trail_duration)
	tw.finished.connect(trail_holder.queue_free)


func _apply_damage(target: Node, amount: float, hit_pos: Vector2) -> void:
	if target is Asteroid:
		(target as Asteroid).take_damage(amount, hit_pos)
	elif target is CapitalShipPart:
		(target as CapitalShipPart).take_damage(amount, hit_pos)
	elif target.has_method(&"take_damage"):
		target.take_damage(amount)

	if target.has_method(&"flash_impact_light"):
		target.flash_impact_light(hit_pos, light_color)


func _draw() -> void:
	if state != State.CHARGING and state != State.CHARGED_READY:
		return

	var ratio: float = get_charge_ratio()
	var is_ready: bool = (state == State.CHARGED_READY)
	var cur_offset: float = focus_start_offset * pow(1.0 - ratio, 1.55)
	var line_col: Color = focus_ready_color if is_ready else focus_color.lerp(focus_ready_color, ratio * 0.70)
	var halo_col := Color(0.20, 0.72, 1.0, 0.28 + ratio * 0.28)

	if not is_ready:
		# Subtle converging electromagnetic focus lane fill
		var lane_rect := Rect2(-cur_offset, -focus_line_length, cur_offset * 2.0, focus_line_length)
		draw_rect(lane_rect, Color(0.24, 0.78, 1.0, 0.04 + ratio * 0.06), true)

		# Twin converging parallel focus lines + range tick brackets pinching tightly onto centerline!
		var tick_spacing: float = 52.0
		var tick_scroll: float = fmod(_time * 160.0, tick_spacing)
		for side: float in [-1.0, 1.0]:
			var x_pos: float = side * cur_offset
			# Subtle angle pinch near muzzle -> parallel sniper focus rails
			var p0 := Vector2(x_pos * 0.45, 0.0)
			var p1 := Vector2(x_pos, -48.0)
			var p2 := Vector2(x_pos, -focus_line_length)
			draw_line(p0, p1, halo_col, 4.0, false)
			draw_line(p0, p1, line_col, 1.5, false)
			draw_line(p1, p2, halo_col, 3.5, false)
			draw_line(p1, p2, line_col, 1.5, false)

			# Scrolling inward-pointing sniper calibration ticks along both focus lines
			var d: float = 48.0 + tick_scroll
			while d < focus_line_length:
				var fade: float = 1.0 - smoothstep(focus_line_length * 0.65, focus_line_length, d)
				var tc := Color(line_col.r, line_col.g, line_col.b, line_col.a * fade * 0.85)
				var tick_len: float = minf(6.0, cur_offset * 0.45)
				draw_line(Vector2(x_pos, -d), Vector2(x_pos - side * tick_len, -d), tc, 1.5, false)
				d += tick_spacing

		# Faint dotted centerline sight
		var cd: float = 12.0
		while cd < focus_line_length:
			var cf: float = 1.0 - smoothstep(focus_line_length * 0.6, focus_line_length, cd)
			draw_line(Vector2(0.0, -cd), Vector2(0.0, -minf(cd + 6.0, focus_line_length)), Color(0.75, 0.96, 1.0, 0.25 * cf), 1.0, false)
			cd += 18.0

		# Growing magnetic charge focus orb at muzzle
		var orb_r: float = 2.0 + ratio * 5.0
		draw_circle(Vector2.ZERO, orb_r + 2.5, Color(0.24, 0.76, 1.0, 0.40))
		draw_circle(Vector2.ZERO, orb_r, Color(0.76, 0.96, 1.0, 0.95))
		draw_circle(Vector2.ZERO, orb_r * 0.5, Color.WHITE)
	else:
		# FULLY FOCUSED LOCK INDICATION: Razor-sharp locked white-cyan sight rail + pulsing muzzle diamond!
		var p: float = sin(_ready_pulse_time * 20.0) * 0.5 + 0.5
		var lock_len: float = focus_line_length * 1.15
		draw_line(Vector2.ZERO, Vector2(0.0, -lock_len), Color(0.28, 0.82, 1.0, 0.45 + p * 0.20), 4.5, false)
		draw_line(Vector2.ZERO, Vector2(0.0, -lock_len), focus_ready_color, 1.8, false)

		if _ready_burst_t < 1.0:
			var br: float = lerpf(5.0, 32.0, _ready_burst_t)
			var ba: float = 1.0 - _ready_burst_t
			draw_arc(Vector2.ZERO, br, 0.0, TAU, 24, Color(0.82, 0.98, 1.0, ba), 2.5, false)

		var core_r: float = 6.5 + p * 2.2
		draw_circle(Vector2.ZERO, core_r + 3.5, Color(0.24, 0.78, 1.0, 0.48))
		draw_circle(Vector2.ZERO, core_r, Color(0.75, 0.96, 1.0, 1.0))
		draw_circle(Vector2.ZERO, core_r * 0.55, Color.WHITE)
		# Crisp diamond focus lock brackets around muzzle
		var d_sz: float = 12.0 + p * 2.5
		var pts := PackedVector2Array([
			Vector2(0.0, -d_sz),
			Vector2(d_sz, 0.0),
			Vector2(0.0, d_sz),
			Vector2(-d_sz, 0.0),
			Vector2(0.0, -d_sz),
		])
		draw_polyline(pts, Color(0.88, 0.99, 1.0, 0.92), 1.8, false)


func _is_from_shooter(node: Node) -> bool:
	if not is_instance_valid(shooter) or node == null:
		return false
	return node == shooter or shooter.is_ancestor_of(node)


func _get_shooter_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if not is_instance_valid(shooter):
		return rids
	if shooter is CollisionObject2D:
		rids.append((shooter as CollisionObject2D).get_rid())
	for child: Node in shooter.find_children("*", "CollisionObject2D", true, false):
		rids.append((child as CollisionObject2D).get_rid())
	return rids


static func _get_spark_texture() -> ImageTexture:
	if _shared_spark_tex == null:
		var img := Image.create(3, 3, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.0, 0.0, 0.0))
		img.set_pixel(1, 0, Color(0.85, 0.98, 1.0, 0.85))
		img.set_pixel(0, 1, Color(0.85, 0.98, 1.0, 0.85))
		img.set_pixel(1, 1, Color(1.0, 1.0, 1.0, 1.0))
		img.set_pixel(2, 1, Color(0.85, 0.98, 1.0, 0.85))
		img.set_pixel(1, 2, Color(0.85, 0.98, 1.0, 0.85))
		_shared_spark_tex = ImageTexture.create_from_image(img)
	return _shared_spark_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.58, 0.85, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.60, 0.85, 1.0, 0.75),
			Color(0.18, 0.42, 0.80, 0.30),
			Color(0.03, 0.08, 0.22, 0.05),
			Color(0.0, 0.0, 0.0, 0.0),
		])
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 128
		tex.height = 128
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		_shared_light_tex = tex
	return _shared_light_tex
