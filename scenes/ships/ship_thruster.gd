class_name ShipThruster
extends Node2D

const THRUSTER_SHADER_PATH := "res://shaders/ship_thruster.gdshader"

@export_group("Canvas & Engine Fit")
@export var canvas_size: Vector2 = Vector2(56.0, 96.0)
@export_range(2.0, 24.0, 1.0) var nozzle_width: float = 8.0
## Automatically reads parent ship velocity & turning
@export var auto_track_parent_ship: bool = true
## Fallback max speed if parent ship does not declare a 'max_speed' property
@export var fallback_max_speed: float = 420.0
## Speed fraction (0..1) where Layer 2 blue-white full-speed particles kick in
@export_range(0.50, 0.99, 0.01) var full_speed_threshold: float = 0.86
## Check temporarily to preview full-speed flame + particles while parked
@export var preview_full_speed: bool = false

@export_group("Layer 1 - Neon Blue Flame")
@export_range(4.0, 32.0, 1.0) var flame_width: float = 13.0
@export_range(8.0, 80.0, 1.0) var flame_length: float = 36.0
@export_range(0.0, 0.5, 0.02) var idle_flame_scale: float = 0.16
@export_range(1.0, 24.0, 0.5) var flame_speed: float = 11.5
@export_range(1.0, 6.0, 0.5) var shock_diamonds: float = 2.5
@export_range(0.0, 1.0, 0.05) var dither_strength: float = 0.85

@export_group("Layer 2 - Full-Speed Particles")
@export_range(0, 28, 1) var particle_count: int = 18
@export_range(0.10, 1.50, 0.02) var particle_lifetime: float = 0.42
@export_range(20.0, 260.0, 5.0) var particle_speed: float = 135.0
@export_range(0.0, 26.0, 0.5) var particle_spread: float = 11.0
@export_range(1.0, 5.0, 0.2) var particle_size: float = 2.2
@export_range(0.0, 1.0, 0.05) var particle_stray_chance: float = 0.45
@export_range(1.0, 2.5, 0.05) var stray_glow_boost: float = 1.65
@export_range(0.0, 5.0, 0.2) var stray_glow_radius: float = 2.4

@export_group("Thruster Glow Light")
@export var enable_engine_light: bool = true
@export var light_color: Color = Color(0.25, 0.78, 1.0, 1.0)
@export var light_max_energy: float = 1.15
@export var light_scale: float = 1.25

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _light: PointLight2D = null

var _throttle: float = 0.0
var _full_speed: float = 0.0
var _bend: float = 0.0
var _prev_forward_speed: float = 0.0
var _prev_parent_rot: float = 0.0
var _seed_val: float = 1.0
var _disabled: bool = false

static var _shared_light_tex: GradientTexture2D = null


func _ready() -> void:
	# Tuck exhaust behind the ship's rear engine cowling
	if z_index == 0:
		z_index = -1

	_seed_val = randf() * 97.0 + 1.0
	_build_visual()
	if enable_engine_light:
		_build_light()

	var owner_ship := _resolve_owner_ship()
	if owner_ship != null:
		_prev_parent_rot = owner_ship.global_rotation


func _resolve_owner_ship() -> Node2D:
	var n: Node = get_parent()
	while n != null:
		if n is CharacterBody2D or n is RigidBody2D:
			return n as Node2D
		n = n.get_parent()
	return get_parent() as Node2D


func _build_visual() -> void:
	_rect = ColorRect.new()
	_rect.name = "ThrusterCanvas"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.size = canvas_size
	# Anchor top-center (2 px inside top edge) right at this Node2D's origin
	_rect.position = Vector2(-canvas_size.x * 0.5, -2.0)

	if ResourceLoader.exists(THRUSTER_SHADER_PATH):
		_mat = ShaderMaterial.new()
		_mat.shader = load(THRUSTER_SHADER_PATH) as Shader
		_sync_static_params()
		_rect.material = _mat
	else:
		push_error("ShipThruster: Shader not found at '%s'." % THRUSTER_SHADER_PATH)

	add_child(_rect)


func _build_light() -> void:
	_light = PointLight2D.new()
	_light.name = "EngineGlow"
	_light.texture = _get_radial_light_texture()
	_light.color = light_color
	_light.energy = 0.0
	_light.texture_scale = light_scale
	_light.blend_mode = Light2D.BLEND_MODE_ADD
	_light.position = Vector2(0.0, 10.0)
	add_child(_light)


func _sync_static_params() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("canvas_size", canvas_size)
	_mat.set_shader_parameter("seed", _seed_val)

	_mat.set_shader_parameter("nozzle_width", nozzle_width)
	_mat.set_shader_parameter("flame_width", flame_width)
	_mat.set_shader_parameter("flame_length", flame_length)
	_mat.set_shader_parameter("idle_flame_scale", idle_flame_scale)
	_mat.set_shader_parameter("flame_speed", flame_speed)
	_mat.set_shader_parameter("shock_diamonds", shock_diamonds)
	_mat.set_shader_parameter("dither_strength", dither_strength)

	_mat.set_shader_parameter("particle_count", particle_count)
	_mat.set_shader_parameter("particle_lifetime", particle_lifetime)
	_mat.set_shader_parameter("particle_speed", particle_speed)
	_mat.set_shader_parameter("particle_spread", particle_spread)
	_mat.set_shader_parameter("particle_size", particle_size)
	_mat.set_shader_parameter("particle_stray_chance", particle_stray_chance)
	_mat.set_shader_parameter("stray_glow_boost", stray_glow_boost)
	_mat.set_shader_parameter("stray_glow_radius", stray_glow_radius)


## Completely turns off thruster flame animation, particles, and glow light (for detached/shutdown engines)
func set_thruster_disabled(disabled: bool) -> void:
	_disabled = disabled
	if disabled:
		_throttle = 0.0
		_full_speed = 0.0
		_bend = 0.0
		visible = false
		set_physics_process(false)
		if is_instance_valid(_rect):
			_rect.visible = false
		if is_instance_valid(_light):
			_light.energy = 0.0
			_light.enabled = false
		if _mat != null:
			_mat.set_shader_parameter("throttle", 0.0)
			_mat.set_shader_parameter("full_speed_amount", 0.0)
			_mat.set_shader_parameter("exhaust_bend", 0.0)
	else:
		visible = true
		set_physics_process(true)
		if is_instance_valid(_rect):
			_rect.visible = true
		if is_instance_valid(_light):
			_light.enabled = true


## Optional manual override if you want to drive throttle/full-speed directly from player_ship.gd
func set_thruster_state(throttle_val: float, full_speed_val: float, bend_val: float = 0.0) -> void:
	_throttle = clampf(throttle_val, 0.0, 1.0)
	_full_speed = clampf(full_speed_val, 0.0, 1.0)
	_bend = clampf(bend_val, -1.0, 1.0)
	_push_runtime_uniforms()


func _physics_process(delta: float) -> void:
	if _disabled:
		return
	if preview_full_speed:
		_throttle = 1.0
		_full_speed = 1.0
		_bend = 0.0
		_push_runtime_uniforms()
		return

	if not auto_track_parent_ship:
		_push_runtime_uniforms()
		return

	var ship := _resolve_owner_ship()
	if ship == null:
		return

	var vel := Vector2.ZERO
	if ship is CharacterBody2D:
		vel = (ship as CharacterBody2D).velocity
	elif ship is RigidBody2D:
		vel = (ship as RigidBody2D).linear_velocity

	var max_spd: float = fallback_max_speed
	var prop_max = ship.get("max_speed")
	if prop_max is float or prop_max is int:
		max_spd = maxf(float(prop_max), 1.0)

	var forward: Vector2 = -ship.global_transform.y.normalized()
	var right: Vector2 = ship.global_transform.x.normalized()
	var forward_spd: float = maxf(vel.dot(forward), 0.0)
	var speed_ratio: float = clampf(forward_spd / max_spd, 0.0, 1.0)

	# Forward acceleration kick flares the flame immediately as soon as you begin thrusting
	var forward_accel: float = (forward_spd - _prev_forward_speed) / maxf(delta, 0.001)
	_prev_forward_speed = forward_spd
	var accel_boost: float = clampf(forward_accel / 350.0, 0.0, 0.65)

	var target_throttle: float = clampf(speed_ratio + accel_boost, 0.0, 1.0)
	var target_full: float = smoothstep(full_speed_threshold - 0.08, full_speed_threshold, speed_ratio)

	# Exhaust bends slightly opposite to angular turn and lateral strafe
	var rot_rate: float = angle_difference(_prev_parent_rot, ship.global_rotation) / maxf(delta, 0.001)
	_prev_parent_rot = ship.global_rotation
	var lateral_ratio: float = clampf(vel.dot(right) / max_spd, -1.0, 1.0)
	var target_bend: float = clampf(-rot_rate * 0.22 - lateral_ratio * 0.65, -1.0, 1.0)

	var smooth: float = clampf(delta * 10.0, 0.0, 1.0)
	_throttle = lerpf(_throttle, target_throttle, smooth)
	_full_speed = lerpf(_full_speed, target_full, clampf(delta * 8.0, 0.0, 1.0))
	_bend = lerpf(_bend, target_bend, clampf(delta * 9.0, 0.0, 1.0))

	_push_runtime_uniforms()


func _push_runtime_uniforms() -> void:
	if _mat != null:
		_sync_static_params()
		_mat.set_shader_parameter("throttle", _throttle)
		_mat.set_shader_parameter("full_speed_amount", _full_speed)
		_mat.set_shader_parameter("exhaust_bend", _bend)

	if is_instance_valid(_light):
		var pulse: float = 0.90 + 0.10 * sin(Time.get_ticks_msec() * 0.025)
		_light.energy = light_max_energy * (_throttle * 0.72 + _full_speed * 0.28) * pulse


static func _get_radial_light_texture() -> GradientTexture2D:
	if _shared_light_tex == null:
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.28, 0.60, 0.85, 0.95])
		grad.colors = PackedColorArray([
			Color(1.0, 1.0, 1.0, 1.0),
			Color(0.62, 0.75, 0.92, 0.65),
			Color(0.22, 0.34, 0.55, 0.25),
			Color(0.04, 0.08, 0.16, 0.05),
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
