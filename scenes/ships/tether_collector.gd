extends Node2D
class_name TetherCollector

const CABLE_SHADER := preload("res://shaders/tether_cable.gdshader")

enum State { IDLE, EXTENDING, REELING }

@export var highlight_range: float = 280.0
@export var max_tether_length: float = 380.0
@export var extend_speed: float = 1200.0
@export var reel_speed: float = 115.0 # ~1.5 to 2.5 seconds to pull a chunk in
@export var collect_distance: float = 28.0
@export var input_action: StringName = &"tether"

var state: State = State.IDLE
var highlighted_chunk: ResourceChunk = null
var active_chunk: ResourceChunk = null
var _tip_world_pos: Vector2 = Vector2.ZERO
var _cable_line: Line2D
var _cable_mat: ShaderMaterial

static var _white_tex: ImageTexture


func _ready() -> void:
	_setup_cable_line()


func _unhandled_input(event: InputEvent) -> void:
	var triggered := false
	if InputMap.has_action(input_action) and event.is_action_pressed(input_action):
		triggered = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E:
		triggered = true

	if not triggered:
		return

	if state == State.IDLE and is_instance_valid(highlighted_chunk):
		_start_tether(highlighted_chunk)
	elif state != State.IDLE:
		_release_tether() # Pressing again cancels the active tether


func _physics_process(delta: float) -> void:
	match state:
		State.IDLE:
			_update_nearest_highlight()
			_cable_line.visible = false

		State.EXTENDING:
			if not is_instance_valid(active_chunk):
				_release_tether()
				return
			_tip_world_pos = _tip_world_pos.move_toward(active_chunk.global_position, extend_speed * delta)
			_update_cable_visual(_tip_world_pos, -28.0) # Links shoot outward

			if _tip_world_pos.distance_to(active_chunk.global_position) <= 10.0:
				state = State.REELING
				active_chunk.is_tethered = true
				active_chunk.queue_redraw()

		State.REELING:
			if not is_instance_valid(active_chunk):
				_release_tether()
				return

			var to_ship := global_position - active_chunk.global_position
			var dist := to_ship.length()

			# Snap cable if ship boosts too far away
			if dist > max_tether_length:
				_release_tether()
				return

			# Collect once reeled into the ship
			if dist <= collect_distance:
				_collect_active_chunk()
				return

			# Smoothly winch the chunk toward the ship (compensating for ship movement)
			var pull_dir := to_ship / maxf(dist, 0.001)
			var ship_vel := Vector2.ZERO
			if get_parent() is CharacterBody2D or get_parent() is RigidBody2D:
				ship_vel = get_parent().get("velocity") if get_parent() is CharacterBody2D else get_parent().linear_velocity

			var desired_vel := pull_dir * reel_speed + ship_vel * 0.65
			active_chunk.linear_velocity = active_chunk.linear_velocity.lerp(desired_vel, minf(delta * 8.0, 1.0))
			_update_cable_visual(active_chunk.global_position, 22.0) # Links winch inward


func _update_nearest_highlight() -> void:
	var best: ResourceChunk = null
	var best_dist_sq := highlight_range * highlight_range

	for node in get_tree().get_nodes_in_group(&"resource_chunks"):
		var chunk := node as ResourceChunk
		if not is_instance_valid(chunk) or chunk.is_tethered:
			continue
		var d_sq := global_position.distance_squared_to(chunk.global_position)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = chunk

	if best != highlighted_chunk:
		if is_instance_valid(highlighted_chunk):
			highlighted_chunk.set_highlighted(false)
		highlighted_chunk = best
		if is_instance_valid(highlighted_chunk):
			highlighted_chunk.set_highlighted(true)


func _start_tether(chunk: ResourceChunk) -> void:
	active_chunk = chunk
	highlighted_chunk = null
	chunk.set_highlighted(true)
	_tip_world_pos = global_position
	state = State.EXTENDING
	_cable_line.visible = true


func _collect_active_chunk() -> void:
	if is_instance_valid(active_chunk):
		Inventory.add_resource(active_chunk.resource_type, active_chunk.amount)
		active_chunk.queue_free()
	_release_tether()


func _release_tether() -> void:
	if is_instance_valid(active_chunk):
		active_chunk.is_tethered = false
		active_chunk.set_highlighted(false)
	active_chunk = null
	state = State.IDLE
	_cable_line.visible = false


func _update_cable_visual(target_world_pos: Vector2, anim_speed: float) -> void:
	_cable_line.visible = true
	_cable_line.points = PackedVector2Array([Vector2.ZERO, to_local(target_world_pos)])
	var length := global_position.distance_to(target_world_pos)
	_cable_mat.set_shader_parameter(&"cable_length", maxf(length, 4.0))
	_cable_mat.set_shader_parameter(&"scroll_speed", anim_speed)


func _setup_cable_line() -> void:
	if _white_tex == null:
		var img := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		img.set_pixel(0, 0, Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)

	_cable_mat = ShaderMaterial.new()
	_cable_mat.shader = CABLE_SHADER
	_cable_mat.set_shader_parameter(&"cable_width", 6.0)
	_cable_mat.set_shader_parameter(&"pixel_size", 2.0)

	_cable_line = Line2D.new()
	_cable_line.width = 6.0
	_cable_line.texture = _white_tex
	_cable_line.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	_cable_line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_cable_line.antialiased = false
	_cable_line.material = _cable_mat
	_cable_line.z_index = -1 # Draws cleanly from under the ship hull
	_cable_line.visible = false
	add_child(_cable_line)
