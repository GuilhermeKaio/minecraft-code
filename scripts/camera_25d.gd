class_name Camera25D
extends Camera3D

signal lock_changed(is_locked: bool)
signal manual_zoom_changed()

const MIN_Z: float = 8.0
const MAX_Z: float = 95.0
const PAN_SPEED: float = 16.0
const DRAG_SENSITIVITY: float = 0.022

@export var follow_offset_ratio_x: float = -0.16
@export var zoom_step: float = 1.6
@export var ctrl_zoom_multiplier: float = 3.0
@export var leash_x: float = 24.0
@export var max_z_infinite: float = 60.0
@export var frustum_margin: float = 2.0

var target_pos: Vector3 = Vector3(float(VoxelWorld.SPAWN_POS.x) - 24.0 * 0.16, float(VoxelWorld.BASE_SURFACE_Y), 24.0)
var world: VoxelWorld = null
var follow_target: Node3D = null
var is_locked_on_target: bool = true
var _is_dragging: bool = false


func _ready() -> void:
	fov = 38.0
	position = target_pos
	rotation_degrees = Vector3(-4.0, 0.0, 0.0)


func _get_follow_offset_x() -> float:
	return target_pos.z * follow_offset_ratio_x


func _get_max_z() -> float:
	if world != null and world.is_infinite_world:
		return world.get_chunk_stream_config().max_camera_z
	return MAX_Z


func _get_leash_x() -> float:
	if world != null and world.is_infinite_world:
		return world.get_chunk_stream_config().camera_leash_x
	return leash_x


func _get_frustum_margin() -> float:
	if world != null and world.is_infinite_world:
		return world.get_chunk_stream_config().camera_frustum_margin
	return frustum_margin


func reset_view() -> void:
	var spawn_world: Vector3 = world.grid_to_world(world.get_spawn_pos(), 0.0) if world != null else Vector3(float(VoxelWorld.SPAWN_POS.x), float(VoxelWorld.BASE_SURFACE_Y), 0.0)
	target_pos = Vector3(spawn_world.x + _get_follow_offset_x(), spawn_world.y, 24.0)
	_clamp_target()


## Centers the camera target on `grid_pos` (snapping immediately if `snap` is true).
func center_on(grid_pos: Vector2i, snap: bool = false) -> void:
	var render_pos: Vector3 = world.grid_to_world(grid_pos, 0.0) if world != null else Vector3(float(grid_pos.x), float(grid_pos.y), 0.0)
	target_pos.x = render_pos.x + _get_follow_offset_x()
	target_pos.y = render_pos.y
	_clamp_target()
	if snap:
		position = target_pos


func set_zoom_preset(z_dist: float) -> void:
	target_pos.z = clampf(z_dist, MIN_Z, _get_max_z())
	_clamp_target()


func _process(delta: float) -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	var move_vec := Vector2.ZERO
	if focus_owner == null or not (focus_owner is CodeEdit or focus_owner is LineEdit):
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_vec.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_vec.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_vec.y += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move_vec.y -= 1.0

	if move_vec != Vector2.ZERO:
		if is_locked_on_target:
			is_locked_on_target = false
			lock_changed.emit(false)
		var zoom_factor: float = target_pos.z / 20.0
		target_pos.x += move_vec.normalized().x * PAN_SPEED * zoom_factor * delta
		target_pos.y += move_vec.normalized().y * PAN_SPEED * zoom_factor * delta
	elif is_locked_on_target and follow_target != null:
		target_pos.x = follow_target.position.x + _get_follow_offset_x()
		target_pos.y = follow_target.position.y

	_clamp_target()
	position = position.lerp(target_pos, clampf(delta * 12.0, 0.0, 1.0))


func handle_world_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_is_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			var step: float = zoom_step * (ctrl_zoom_multiplier if mb.is_command_or_control_pressed() else 1.0)
			target_pos.z = clampf(target_pos.z - step, MIN_Z, _get_max_z())
			_clamp_target()
			manual_zoom_changed.emit()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var step: float = zoom_step * (ctrl_zoom_multiplier if mb.is_command_or_control_pressed() else 1.0)
			target_pos.z = clampf(target_pos.z + step, MIN_Z, _get_max_z())
			_clamp_target()
			manual_zoom_changed.emit()
	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		if is_locked_on_target and mm.relative != Vector2.ZERO:
			is_locked_on_target = false
			lock_changed.emit(false)
		var scale_factor: float = target_pos.z * 0.0014
		target_pos.x -= mm.relative.x * scale_factor
		target_pos.y += mm.relative.y * scale_factor
		_clamp_target()


## Shifts both camera position and target when Floating Origin recenters.
func apply_origin_shift(delta_x: int) -> void:
	position.x -= float(delta_x)
	target_pos.x -= float(delta_x)


func _get_viewport_aspect() -> float:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var vp_size: Vector2 = vp.get_visible_rect().size
			if vp_size.y > 0.0:
				return vp_size.x / vp_size.y
	return 16.0 / 9.0


func _clamp_target() -> void:
	target_pos.z = clampf(target_pos.z, MIN_Z, _get_max_z())
	target_pos.y = clampf(target_pos.y, 1.0, float(VoxelWorld.WORLD_HEIGHT - 1))

	if world != null and world.is_infinite_world:
		var anchor_x: float = follow_target.position.x if follow_target != null else world.grid_to_world(world.get_spawn_pos(), 0.0).x
		var center_bias: float = _get_follow_offset_x()
		var anchor_centered_x: float = anchor_x + center_bias
		var half_leash: float = _get_leash_x()
		var leash_min_x: float = anchor_centered_x - half_leash
		var leash_max_x: float = anchor_centered_x + half_leash

		var bounds_x: Vector2 = world.get_loaded_world_x_bounds()
		var loaded_min_render_x: float = bounds_x.x - float(world.origin_offset_x)
		var loaded_max_render_x: float = bounds_x.y - float(world.origin_offset_x)

		var vis_half_w: float = target_pos.z * tan(deg_to_rad(fov * 0.5)) * _get_viewport_aspect()
		var margin: float = _get_frustum_margin()
		var safe_min_x: float = loaded_min_render_x + vis_half_w + margin
		var safe_max_x: float = loaded_max_render_x - vis_half_w - margin

		if safe_min_x > safe_max_x:
			target_pos.x = clampf(anchor_centered_x, loaded_min_render_x, loaded_max_render_x)
		else:
			var final_min: float = maxf(leash_min_x, safe_min_x)
			var final_max: float = minf(leash_max_x, safe_max_x)
			if final_min <= final_max:
				target_pos.x = clampf(target_pos.x, final_min, final_max)
			else:
				target_pos.x = clampf(anchor_centered_x, safe_min_x, safe_max_x)
		return

	target_pos.x = clampf(target_pos.x, 1.0, float(VoxelWorld.WORLD_WIDTH - 2))


func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var ray_origin: Vector3 = project_ray_origin(screen_pos)
	var ray_normal: Vector3 = project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, 0.0)
	var hit: Variant = plane.intersects_ray(ray_origin, ray_normal)
	if hit == null:
		return Vector2i(0, -1)
	var hit_vec: Vector3 = hit
	if world != null:
		return world.world_to_grid(hit_vec)
	return Vector2i(roundi(hit_vec.x), roundi(hit_vec.y))
