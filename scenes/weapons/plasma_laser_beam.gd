class_name PlasmaLaserBeam
extends Node2D

signal charge_updated(ratio: float, is_ready: bool)
signal charge_ready()
signal beam_started()
signal beam_ended()

const SHADER_PATH := "res://shaders/plasma_laser.gdshader"

enum State {
	IDLE,
	CHARGING,
	CHARGED_READY,
	FIRING,
	FADING,
}

@export_group("Timing")
@export var charge_duration: float = 2.0
@export var fire_duration: float = 1.0
@export var fade_duration: float = 0.14

@export_group("60-Degree Charge Arc Telegraph")
## Total initial arc angle in degrees (60 deg = +-30 deg from turret centerline)
@export var charge_arc_deg: float = 60.0
@export var telegraph_length: float = 540.0
@export var telegraph_dash_len: float = 10.0
@export var telegraph_gap_len: float = 8.0
@export var telegraph_color: Color = Color(1.0, 0.78, 0.24, 0.85)
@export var telegraph_ready_color: Color = Color(1.0, 0.98, 0.78, 1.0)

@export_group("Beam Combat & Visuals")
@export var max_beam_length: float = 1150.0
@export var canvas_width: float = 76.0
@export var beam_half_width: float = 11.0
@export var damage_per_tick: float = 15.0
@export var damage_tick_interval: float = 0.06
@export_flags_2d_physics var hit_mask: int = 14

@export_group("Lighting")
@export var light_color: Color = Color(1.0, 0.68, 0.16, 1.0)
@export var fire_light_energy: float = 3.2
@export var impact_light_energy: float = 2.8

var shooter: Node2D = null
var state: State = State.IDLE

var _charge_timer: float = 0.0
var _fire_timer: float = 0.0
var _fade_timer: float = 0.0
var _damage_tick_timer: float = 0.0
var _ready_pulse_time: float = 0.0
var _ready_burst_t: float = 0.0
var _current_length: float = 1150.0
var _hit_active: bool = false
var _last_hit_pos: Vector2 = Vector2.ZERO
var _time: float = 0.0

var _beam_rect: ColorRect = null
var _mat: ShaderMaterial = null
var _muzzle_light: PointLight2D = null
var _impact_light: PointLight2D = null
var _impact_sparks: CPUParticles2D = null

static var _shared_light_tex: GradientTexture2D = null
static var _shared_pixel_tex: ImageTexture = null


func _ready() -> void:
	z_index = 14
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_setup_visuals()
	_setup_lights()
	_setup_impact_sparks()
	_set_beam_visible(false)


func _setup_visuals() -> void:
	_beam_rect = ColorRect.new()
	_beam_rect.name = "BeamRect"
	_beam_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beam_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_beam_rect)

	if ResourceLoader.exists(SHADER_PATH):
		_mat = ShaderMaterial.new()
		_mat.shader = load(SHADER_PATH) as Shader
		_mat.set_shader_parameter(&"canvas_width", canvas_width)
		_mat.set_shader_parameter(&"beam_half_width", beam_half_width)
		_mat.set_shader_parameter(&"fire_intensity", 0.0)
		_mat.set_shader_parameter(&"hit_active", 0.0)
		_mat.set_shader_parameter(&"seed", randf() * 97.0 + 1.0)
		_beam_rect.material = _mat

	_resize_beam_rect(max_beam_length)


func _setup_lights() -> void:
	_muzzle_light = PointLight2D.new()
	_muzzle_light.name = "MuzzleLight"
	_muzzle_light.texture = _get_radial_light_texture()
	_muzzle_light.color = light_color
	_muzzle_light.energy = 0.0
	_muzzle_light.texture_scale = 1.6
	_muzzle_light.blend_mode = Light2D.BLEND_MODE_ADD
	_muzzle_light.range_item_cull_mask = 3
	add_child(_muzzle_light)

	_impact_light = PointLight2D.new()
	_impact_light.name = "ImpactLight"
	_impact_light.top_level = true
	_impact_light.texture = _get_radial_light_texture()
	_impact_light.color = light_color
	_impact_light.energy = 0.0
	_impact_light.texture_scale = 1.4
	_impact_light.blend_mode = Light2D.BLEND_MODE_ADD
	_impact_light.range_item_cull_mask = 3
	add_child(_impact_light)


func _setup_impact_sparks() -> void:
	_impact_sparks = CPUParticles2D.new()
	_impact_sparks.name = "LaserImpactSparks"
	_impact_sparks.top_level = true
	_impact_sparks.z_index = 16
	_impact_sparks.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_impact_sparks.texture = _get_pixel_texture()
	_impact_sparks.emitting = false
	_impact_sparks.amount = 22
	_impact_sparks.lifetime = 0.24
	_impact_sparks.spread = 180.0
	_impact_sparks.gravity = Vector2.ZERO
	_impact_sparks.initial_velocity_min = 60.0
	_impact_sparks.initial_velocity_max = 190.0
	_impact_sparks.scale_amount_min = 1.0
	_impact_sparks.scale_amount_max = 2.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.99, 0.85, 1.0),
		Color(1.0, 0.72, 0.16, 0.95),
		Color(0.95, 0.28, 0.04, 0.0),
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
	## Called when the player releases the fire button.
	## Fires for 1.0 sec ONLY if the 2.0 sec charge completed; otherwise cancels cleanly.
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
			var ratio := clampf(_charge_timer / maxf(charge_duration, 0.01), 0.0, 1.0)
			if _muzzle_light != null:
				_muzzle_light.energy = 0.35 + ratio * 1.45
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
				_ready_burst_t = minf(_ready_burst_t + delta * 3.2, 1.0)
			if _muzzle_light != null:
				var p := sin(_ready_pulse_time * 16.0) * 0.5 + 0.5
				_muzzle_light.energy = 2.0 + p * 1.15
				_muzzle_light.texture_scale = 1.65 + p * 0.30
			queue_redraw()

		State.FIRING:
			_fire_timer += delta
			_update_beam_raycast(delta)
			if _muzzle_light != null:
				_muzzle_light.energy = fire_light_energy + sin(_time * 32.0) * 0.45
				_muzzle_light.texture_scale = 2.0
			if _fire_timer >= fire_duration:
				state = State.FADING
				_fade_timer = 0.0
				if _impact_sparks != null:
					_impact_sparks.emitting = false
				beam_ended.emit()

		State.FADING:
			_fade_timer += delta
			var k := 1.0 - clampf(_fade_timer / maxf(fade_duration, 0.01), 0.0, 1.0)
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
	# Local -Y is forward (matching PlayerShip's forward = -global_transform.y)
	var forward := -global_transform.y.normalized()
	var origin := global_position
	var end_pos := origin + forward * max_beam_length

	var query := PhysicsRayQueryParameters2D.create(origin, end_pos, hit_mask)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.hit_from_inside = true
	query.exclude = _get_shooter_rids()

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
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
		target.flash_impact_light(hit_pos, light_color)


func _resize_beam_rect(length_px: float) -> void:
	if _beam_rect == null:
		return
	var len_clamped := maxf(length_px, 8.0)
	_beam_rect.size = Vector2(canvas_width, len_clamped)
	# UV.y = 1.0 is at muzzle (y = 0); UV.y = 0.0 is at beam tip (y = -len_clamped)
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

	var ratio := get_charge_ratio()
	var is_ready := (state == State.CHARGED_READY)
	var half_arc_rad := deg_to_rad(charge_arc_deg * 0.5)
	# Smoothly converge the 60-degree arc (+-30 deg -> 0 deg) across the 2.0 sec charge!
	var cur_half_ang := half_arc_rad * pow(1.0 - ratio, 1.35)

	var base_col := telegraph_ready_color if is_ready else telegraph_color.lerp(telegraph_ready_color, ratio * 0.65)
	var glow_col := Color(1.0, 0.48, 0.08, 0.34 + ratio * 0.25)

	# 1. Highlighted converging dotted lines (protruding along local -Y forward at +-cur_half_ang)
	if not is_ready:
		# Subtle converging energy cone fill
		var left_end := Vector2(-sin(cur_half_ang), -cos(cur_half_ang)) * telegraph_length
		var right_end := Vector2(sin(cur_half_ang), -cos(cur_half_ang)) * telegraph_length
		var cone_poly := PackedVector2Array([Vector2.ZERO, left_end, right_end])
		draw_colored_polygon(cone_poly, Color(1.0, 0.65, 0.14, 0.05 + ratio * 0.06))

		# Draw both converging dotted boundary rays (+-cur_half_ang)
		var scroll := fmod(_time * 140.0, telegraph_dash_len + telegraph_gap_len)
		for side: float in [-1.0, 1.0]:
			var ang: float = side * cur_half_ang
			var dir := Vector2(sin(ang), -cos(ang))
			_draw_dotted_ray(dir, telegraph_length, scroll, glow_col, base_col, 2.0)

		# Subtle dotted arc curve connecting the two converging rays near muzzle (shows the 60° sweep closing!)
		var arc_r := 42.0 + ratio * 16.0
		var arc_segs := 10
		for i in range(arc_segs):
			if i % 2 != 0:
				continue
			var a0 := lerpf(-cur_half_ang, cur_half_ang, float(i) / float(arc_segs))
			var a1 := lerpf(-cur_half_ang, cur_half_ang, float(i + 1) / float(arc_segs))
			var p0 := Vector2(sin(a0), -cos(a0)) * arc_r
			var p1 := Vector2(sin(a1), -cos(a1)) * arc_r
			draw_line(p0, p1, Color(base_col.r, base_col.g, base_col.b, 0.55), 1.5, false)

		# Growing plasma charge orb at turret muzzle
		var orb_r := 2.5 + ratio * 5.5
		draw_circle(Vector2.ZERO, orb_r + 2.5, Color(1.0, 0.45, 0.08, 0.42))
		draw_circle(Vector2.ZERO, orb_r, Color(1.0, 0.85, 0.24, 0.95))
		draw_circle(Vector2.ZERO, orb_r * 0.52, Color(1.0, 0.99, 0.88, 1.0))
	else:
		# 2. FULLY CHARGED INDICATION: Converged glowing lock line + pulsing muzzle charge ring!
		var p := sin(_ready_pulse_time * 18.0) * 0.5 + 0.5
		var scroll := fmod(_time * 260.0, telegraph_dash_len + telegraph_gap_len)
		_draw_dotted_ray(Vector2.UP, telegraph_length * 1.15, scroll, Color(1.0, 0.55, 0.10, 0.55), telegraph_ready_color, 2.5)

		# Expanding ready-lock shock ring burst when charge hits 100%
		if _ready_burst_t < 1.0:
			var br := lerpf(6.0, 34.0, _ready_burst_t)
			var ba := 1.0 - _ready_burst_t
			draw_arc(Vector2.ZERO, br, 0.0, TAU, 24, Color(1.0, 0.96, 0.72, ba), 2.5, false)

		# Pulsing charged-up muzzle plasma core & lock brackets ("RELEASE TO FIRE!")
		var core_r := 7.5 + p * 2.5
		draw_circle(Vector2.ZERO, core_r + 4.0, Color(1.0, 0.48, 0.08, 0.48))
		draw_circle(Vector2.ZERO, core_r, Color(1.0, 0.86, 0.24, 1.0))
		draw_circle(Vector2.ZERO, core_r * 0.58, Color(1.0, 1.0, 0.92, 1.0))
		draw_arc(Vector2.ZERO, 13.0 + p * 2.5, 0.0, TAU, 20, Color(1.0, 0.96, 0.72, 0.90), 2.0, false)


func _draw_dotted_ray(dir: Vector2, length_px: float, scroll: float, halo_c: Color, core_c: Color, width: float) -> void:
	var period := telegraph_dash_len + telegraph_gap_len
	var d := scroll
	while d < length_px:
		var d_end := minf(d + telegraph_dash_len, length_px)
		var fade := 1.0 - smoothstep(length_px * 0.65, length_px, d)
		var hc := Color(halo_c.r, halo_c.g, halo_c.b, halo_c.a * fade)
		var cc := Color(core_c.r, core_c.g, core_c.b, core_c.a * fade)
		var p0 := dir * d
		var p1 := dir * d_end
		draw_line(p0, p1, hc, width + 2.5, false)
		draw_line(p0, p1, cc, width, false)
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


static func _get_pixel_texture() -> ImageTexture:
	if _shared_pixel_tex == null:
		var img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_shared_pixel_tex = ImageTexture.create_from_image(img)
	return _shared_pixel_tex


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.25, 0.58, 0.85, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.75, 0.62, 0.38, 0.75),
			Color(0.30, 0.20, 0.08, 0.30),
			Color(0.05, 0.03, 0.01, 0.05),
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
