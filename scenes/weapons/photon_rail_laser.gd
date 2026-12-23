class_name PhotonRailLaser
extends Node2D

signal charge_updated(ratio: float, is_ready: bool)
signal charge_ready()
signal beam_started()
signal beam_ended()

const SHADER_PATH := "res://shaders/photon_rail_laser.gdshader"

enum State {
	IDLE,
	CHARGING,
	CHARGED_READY,
	FIRING,
	FADING,
}

@export_group("Timing (Matches Pulse Laser)")
@export var charge_duration: float = 2.0
@export var fire_duration: float = 1.0
@export var fade_duration: float = 0.14

@export_group("60-Degree Focused Charge Telegraph")
@export var charge_arc_deg: float = 60.0
@export var telegraph_length: float = 620.0
@export var telegraph_dash_len: float = 10.0
@export var telegraph_gap_len: float = 8.0
@export var telegraph_color: Color = Color(0.84, 0.66, 1.0, 0.88)
@export var telegraph_ready_color: Color = Color(1.0, 0.96, 0.68, 1.0)

@export_group("Helical Coil Beam Combat & Visuals")
@export var max_beam_length: float = 1280.0
@export var canvas_width: float = 84.0
@export var core_half_width: float = 6.5
@export var coil_radius_px: float = 15.0
@export var damage_per_tick: float = 18.0
@export var damage_tick_interval: float = 0.06
@export_flags_2d_physics var hit_mask: int = 14

@export_group("Lighting")
@export var light_color: Color = Color(0.95, 0.84, 1.0, 1.0)
@export var fire_light_energy: float = 3.5
@export var impact_light_energy: float = 3.0

var shooter: Node2D = null
var state: State = State.IDLE

var _charge_timer: float = 0.0
var _fire_timer: float = 0.0
var _fade_timer: float = 0.0
var _damage_tick_timer: float = 0.0
var _ready_pulse_time: float = 0.0
var _ready_burst_t: float = 0.0
var _current_length: float = 1280.0
var _hit_active: bool = false
var _last_hit_pos: Vector2 = Vector2.ZERO
var _time: float = 0.0

var _beam_rect: ColorRect = null
var _mat: ShaderMaterial = null
var _muzzle_light: PointLight2D = null
var _impact_light: PointLight2D = null
var _impact_sparks: CPUParticles2D = null

static var _shared_light_tex: GradientTexture2D = null
static var _shared_spark_tex: ImageTexture = null


func _ready() -> void:
	z_index = 14
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_setup_visuals()
	_setup_lights()
	_setup_impact_sparks()
	_set_beam_visible(false)


func _setup_visuals() -> void:
	_beam_rect = ColorRect.new()
	_beam_rect.name = "PhotonRailBeamRect"
	_beam_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_beam_rect)

	if ResourceLoader.exists(SHADER_PATH):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER_PATH) as Shader
		_mat.set_shader_parameter(&"canvas_width", canvas_width)
		_mat.set_shader_parameter(&"core_half_width", core_half_width)
		_mat.set_shader_parameter(&"coil_radius_px", coil_radius_px)
		_mat.set_shader_parameter(&"fire_intensity", 0.0)
		_mat.set_shader_parameter(&"hit_active", 0.0)
		_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_beam_rect.material = _mat

	_resize_beam_rect(max_beam_length)


func _setup_lights() -> void:
	_muzzle_light = PointLight2D.new()
	_muzzle_light.name = "PhotonRailMuzzleLight"
	_muzzle_light.texture = _get_radial_light_texture()
	_muzzle_light.color = light_color
	_muzzle_light.energy = 0.0
	_muzzle_light.texture_scale = 1.7
	_muzzle_light.blend_mode = Light2D.BLEND_MODE_ADD
	_muzzle_light.range_item_cull_mask = 3
	add_child(_muzzle_light)

	_impact_light = PointLight2D.new()
	_impact_light.name = "PhotonRailImpactLight"
	_impact_light.top_level = true
	_impact_light.texture = _get_radial_light_texture()
	_impact_light.color = Color(1.0, 0.94, 0.62, 1.0)
	_impact_light.energy = 0.0
	_impact_light.texture_scale = 1.5
	_impact_light.blend_mode = Light2D.BLEND_MODE_ADD
	_impact_light.range_item_cull_mask = 3
	add_child(_impact_light)


func _setup_impact_sparks() -> void:
	_impact_sparks = CPUParticles2D.new()
	_impact_sparks.name = "PhotonRailImpactSparks"
	_impact_sparks.top_level = true
	_impact_sparks.z_index = 16
	_impact_sparks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_impact_sparks.texture = _get_spark_texture()
	_impact_sparks.emitting = false
	_impact_sparks.amount = 24
	_impact_sparks.lifetime = 0.26
	_impact_sparks.spread = 180.0
	_impact_sparks.gravity = Vector2.ZERO
	_impact_sparks.initial_velocity_min = 65.0
	_impact_sparks.initial_velocity_max = 200.0
	_impact_sparks.scale_amount_min = 0.9
	_impact_sparks.scale_amount_max = 1.7
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 0.94, 1.0),
		Color(1.0, 0.94, 0.56, 0.95),
		Color(0.84, 0.64, 1.0, 0.80),
		Color(0.48, 0.24, 0.86, 0.0),
	])
	_impact_sparks.color_ramp = ramp
	add_child(_impact_sparks)


func is_busy() -> bool:
	return state != State.IDLE


func is_firing() -> bool:
	return state == State.FIRING


func get_charge_ratio() -> float:
	if state == State.CHARGED_READY or state == State.FIRING:
		return 1.0
	if state == State.CHARGING:
		return clampf(_charge_timer / maxf(charge_duration, 0.01), 0.0, 1.0)
	return 0.0


func begin_charge(owner_ship: Node2D) -> void:
	if state == State.FIRING or state == State.FADING:
		return
	shooter = owner_ship
	state = State.CHARGING
	_charge_timer = 0.0
	_ready_pulse_time = 0.0
	_ready_burst_t = 0.0
	_set_beam_visible(false)
	charge_updated.emit(0.0, false)
	queue_redraw()


func release_fire() -> bool:
	if state == State.CHARGED_READY:
		_start_firing()
		return true
	elif state == State.CHARGING:
		cancel_charge()
		return false
	return false


func cancel_charge() -> void:
	if state == State.CHARGING or state == State.CHARGED_READY:
		state = State.IDLE
		_charge_timer = 0.0
		if _muzzle_light != null:
			_muzzle_light.energy = 0.0
		charge_updated.emit(0.0, false)
		queue_redraw()


func _start_firing() -> void:
	state = State.FIRING
	_fire_timer = 0.0
	_damage_tick_timer = 0.0
	_set_beam_visible(true)
	if _mat != null:
		_mat.set_shader_parameter(&"fire_intensity", 1.0)
		_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
	beam_started.emit()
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
				_muzzle_light.energy = 0.35 + ratio * 1.55
				_muzzle_light.texture_scale = 0.85 + ratio * 0.80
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
				_ready_burst_t = minf(_ready_burst_t + delta * 3.2, 1.0)
			if _muzzle_light != null:
				var p: float = sin(_ready_pulse_time * 16.0) * 0.5 + 0.5
				_muzzle_light.energy = 2.1 + p * 1.2
				_muzzle_light.texture_scale = 1.7 + p * 0.30
			queue_redraw()

		State.FIRING:
			_fire_timer += delta
			_update_beam_raycast(delta)
			if _muzzle_light != null:
				_muzzle_light.energy = fire_light_energy + sin(_time * 32.0) * 0.45
				_muzzle_light.texture_scale = 2.1
			if _fire_timer >= fire_duration:
				state = State.FADING
				_fade_timer = 0.0
				if _impact_sparks != null:
					_impact_sparks.emitting = false
				beam_ended.emit()

		State.FADING:
			_fade_timer += delta
			var k: float = 1.0 - clampf(_fade_timer / maxf(fade_duration, 0.01), 0.0, 1.0)
			if _mat != null:
				_mat.set_shader_parameter(&"fire_intensity", k)
			if _muzzle_light != null:
				_muzzle_light.energy = fire_light_energy * k
			if _impact_light != null:
				_impact_light.energy = impact_light_energy * k
			if k <= 0.001:
				state = State.IDLE
				_set_beam_visible(false)
				charge_updated.emit(0.0, false)


func _update_beam_raycast(delta: float) -> void:
	var forward: Vector2 = -global_transform.y.normalized()
	var origin: Vector2 = global_position
	var end_pos: Vector2 = origin + forward * max_beam_length

	var query := PhysicsRayQueryParameters2D.create(origin, end_pos, hit_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	var hit_target: Node = null

	if not hit.is_empty():
		var col_obj: Object = hit["collider"]
		if col_obj is Node and not _is_from_shooter(col_obj as Node):
			_hit_active = true
			_last_hit_pos = hit["position"]
			_current_length = maxf(origin.distance_to(_last_hit_pos), 16.0)
			hit_target = col_obj as Node
		else:
			_hit_active = false
			_current_length = max_beam_length
	else:
		_hit_active = false
		_current_length = max_beam_length

	_resize_beam_rect(_current_length)
	if _mat != null:
		_mat.set_shader_parameter(&"hit_active", 1.0 if _hit_active else 0.0)

	if _hit_active:
		if _impact_light != null:
			_impact_light.global_position = _last_hit_pos
			_impact_light.energy = impact_light_energy + sin(_time * 28.0) * 0.45
		if _impact_sparks != null:
			_impact_sparks.global_position = _last_hit_pos
			_impact_sparks.emitting = true

		_damage_tick_timer -= delta
		if _damage_tick_timer <= 0.0 and hit_target != null and is_instance_valid(hit_target):
			_damage_tick_timer = damage_tick_interval
			_apply_damage(hit_target, damage_per_tick, _last_hit_pos)
	else:
		if _impact_light != null:
			_impact_light.energy = 0.0
		if _impact_sparks != null:
			_impact_sparks.emitting = false


func _apply_damage(target: Node, amount: float, hit_pos: Vector2) -> void:
	if target is Asteroid:
		(target as Asteroid).take_damage(amount, hit_pos)
	elif target is CapitalShipPart:
		(target as CapitalShipPart).take_damage(amount, hit_pos)
	elif target.has_method(&"take_damage"):
		target.take_damage(amount)

	if target.has_method(&"flash_impact_light"):
		target.flash_impact_light(hit_pos, Color(1.0, 0.94, 0.62, 1.0))


func _resize_beam_rect(length_px: float) -> void:
	if _beam_rect == null:
		return
	var len_clamped: float = maxf(length_px, 8.0)
	_beam_rect.size = Vector2(canvas_width, len_clamped)
	_beam_rect.position = Vector2(-canvas_width * 0.5, -len_clamped)
	if _mat != null:
		_mat.set_shader_parameter(&"beam_length", len_clamped)


func _set_beam_visible(v: bool) -> void:
	if _beam_rect != null:
		_beam_rect.visible = v
	if not v:
		if _impact_light != null:
			_impact_light.energy = 0.0
		if _impact_sparks != null:
			_impact_sparks.emitting = false


func _draw() -> void:
	if state != State.CHARGING and state != State.CHARGED_READY:
		return

	var ratio: float = get_charge_ratio()
	var is_ready: bool = (state == State.CHARGED_READY)
	var half_arc_rad: float = deg_to_rad(charge_arc_deg * 0.5)
	var cur_half_ang: float = half_arc_rad * pow(1.0 - ratio, 1.35)

	var base_col: Color = telegraph_ready_color if is_ready else telegraph_color.lerp(telegraph_ready_color, ratio * 0.65)
	var glow_col := Color(0.76, 0.48, 1.0, 0.34 + ratio * 0.25)

	if not is_ready:
		var left_end := Vector2(-sin(cur_half_ang), -cos(cur_half_ang)) * telegraph_length
		var right_end := Vector2(sin(cur_half_ang), -cos(cur_half_ang)) * telegraph_length
		var cone_poly := PackedVector2Array([Vector2.ZERO, left_end, right_end])
		draw_colored_polygon(cone_poly, Color(0.84, 0.66, 1.0, 0.05 + ratio * 0.06))

		var scroll: float = fmod(_time * 150.0, telegraph_dash_len + telegraph_gap_len)
		for side: float in [-1.0, 1.0]:
			var ang: float = side * cur_half_ang
			var dir := Vector2(sin(ang), -cos(ang))
			_draw_dotted_ray(dir, telegraph_length, scroll, glow_col, base_col, 2.0)

		# Preview helical charge rings tightening near the muzzle!
		var ring_count: int = 3
		for r_i: int in range(ring_count):
			var rd: float = 14.0 + float(r_i) * 14.0
			var rw: float = lerpf(18.0, 6.0, ratio) * (1.0 - float(r_i) * 0.15)
			var ry_wob: float = sin(_time * 16.0 + float(r_i) * 2.1) * 2.0
			draw_line(Vector2(-rw, -rd + ry_wob), Vector2(rw, -rd - ry_wob), Color(0.84, 0.66, 1.0, 0.55 + ratio * 0.35), 1.5, false)

		var orb_r: float = 2.5 + ratio * 5.5
		draw_circle(Vector2.ZERO, orb_r + 2.5, Color(0.80, 0.56, 1.0, 0.45))
		draw_circle(Vector2.ZERO, orb_r, Color(1.0, 0.94, 0.58, 0.95))
		draw_circle(Vector2.ZERO, orb_r * 0.52, Color.WHITE)
	else:
		var p: float = sin(_ready_pulse_time * 18.0) * 0.5 + 0.5
		var scroll: float = fmod(_time * 280.0, telegraph_dash_len + telegraph_gap_len)
		_draw_dotted_ray(Vector2.UP, telegraph_length * 1.15, scroll, Color(0.82, 0.56, 1.0, 0.55), telegraph_ready_color, 2.5)

		if _ready_burst_t < 1.0:
			var br: float = lerpf(6.0, 34.0, _ready_burst_t)
			var ba: float = 1.0 - _ready_burst_t
			draw_arc(Vector2.ZERO, br, 0.0, TAU, 24, Color(1.0, 0.96, 0.68, ba), 2.5, false)

		var core_r: float = 7.5 + p * 2.5
		draw_circle(Vector2.ZERO, core_r + 4.0, Color(0.80, 0.56, 1.0, 0.52))
		draw_circle(Vector2.ZERO, core_r, Color(1.0, 0.95, 0.60, 1.0))
		draw_circle(Vector2.ZERO, core_r * 0.56, Color.WHITE)
		draw_arc(Vector2.ZERO, 13.5 + p * 2.5, 0.0, TAU, 20, Color(0.90, 0.78, 1.0, 0.92), 2.0, false)


func _draw_dotted_ray(dir: Vector2, length_px: float, scroll: float, halo_c: Color, core_c: Color, width: float) -> void:
	var period: float = telegraph_dash_len + telegraph_gap_len
	var d: float = scroll
	while d < length_px:
		var d_end: float = minf(d + telegraph_dash_len, length_px)
		var fade: float = 1.0 - smoothstep(length_px * 0.65, length_px, d)
		var hc := Color(halo_c.r, halo_c.g, halo_c.b, halo_c.a * fade)
		var cc := Color(core_c.r, core_c.g, core_c.b, core_c.a * fade)
		draw_line(dir * d, dir * d_end, hc, width + 2.5, false)
		draw_line(dir * d, dir * d_end, cc, width, false)
		d += period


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
		img.set_pixel(1, 0, Color(0.92, 0.78, 1.0, 0.85))
		img.set_pixel(0, 1, Color(1.0, 0.96, 0.72, 0.85))
		img.set_pixel(1, 1, Color(1.0, 1.0, 1.0, 1.0))
		img.set_pixel(2, 1, Color(1.0, 0.96, 0.72, 0.85))
		img.set_pixel(1, 2, Color(0.92, 0.78, 1.0, 0.85))
		_shared_spark_tex = ImageTexture.create_from_image(img)
	return _shared_spark_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.58, 0.85, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.99, 0.94, 1.0),
			Color(0.88, 0.74, 0.96, 0.75),
			Color(0.42, 0.26, 0.68, 0.30),
			Color(0.10, 0.05, 0.20, 0.05),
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
