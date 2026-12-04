class_name Camera25D
extends Camera3D

signal lock_changed(is_locked: bool)

const MIN_Z: float = 8.0
const MAX_Z: float = 95.0
const PAN_SPEED: float = 16.0
const DRAG_SENSITIVITY: float = 0.022

@export var follow_offset_ratio_x: float = -0.16
@export var zoom_step: float = 1.6
@export var ctrl_zoom_multiplier: float = 3.0

var target_pos: Vector3 = Vector3(float(VoxelWorld.SPAWN_POS.x) - 24.0 * 0.16, float(VoxelWorld.BASE_SURFACE_Y), 24.0)
var follow_target: Node3D = null
var is_locked_on_target: bool = true
var _is_dragging: bool = false


func _ready() -> void:
	fov = 38.0
	position = target_pos
	rotation_degrees = Vector3(-4.0, 0.0, 0.0)


func _get_follow_offset_x() -> float:
	return target_pos.z * follow_offset_ratio_x


func reset_view() -> void:
	target_pos = Vector3(float(VoxelWorld.SPAWN_POS.x) + _get_follow_offset_x(), float(VoxelWorld.BASE_SURFACE_Y), 24.0)
	_clamp_target()


func center_on(grid_pos: Vector2i) -> void:
	target_pos.x = float(grid_pos.x) + _get_follow_offset_x()
	target_pos.y = float(grid_pos.y)
	_clamp_target()


func set_zoom_preset(z_dist: float) -> void:
	target_pos.z = clampf(z_dist, MIN_Z, MAX_Z)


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
		_clamp_target()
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
			target_pos.z = clampf(target_pos.z - step, MIN_Z, MAX_Z)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var step: float = zoom_step * (ctrl_zoom_multiplier if mb.is_command_or_control_pressed() else 1.0)
			target_pos.z = clampf(target_pos.z + step, MIN_Z, MAX_Z)
	elif event is InputEventMouseMotion and _is_dragging:
		var mm := event as InputEventMouseMotion
		if is_locked_on_target and mm.relative != Vector2.ZERO:
			is_locked_on_target = false
			lock_changed.emit(false)
		var scale_factor: float = target_pos.z * 0.0014
		target_pos.x -= mm.relative.x * scale_factor
		target_pos.y += mm.relative.y * scale_factor
		_clamp_target()


func _clamp_target() -> void:
	target_pos.x = clampf(target_pos.x, 1.0, float(VoxelWorld.WORLD_WIDTH - 2))
	target_pos.y = clampf(target_pos.y, 1.0, float(VoxelWorld.WORLD_HEIGHT - 1))
	target_pos.z = clampf(target_pos.z, MIN_Z, MAX_Z)


func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	var ray_origin: Vector3 = project_ray_origin(screen_pos)
	var ray_normal: Vector3 = project_ray_normal(screen_pos)
	var plane := Plane(Vector3.BACK, 0.0)
	var hit: Variant = plane.intersects_ray(ray_origin, ray_normal)
	if hit == null:
		return Vector2i(-1, -1)
	var hit_vec: Vector3 = hit
	return Vector2i(roundi(hit_vec.x), roundi(hit_vec.y))
