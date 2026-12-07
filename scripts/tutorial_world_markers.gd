class_name TutorialWorldMarkers
extends Node3D
## Lightweight 3D translucent markers highlighting active target cells and block placement slots at Z = 0.

var world: VoxelWorld = null

var _target_mesh: BoxMesh
var _target_mat: StandardMaterial3D
var _target_marker: MeshInstance3D

var _place_mesh: BoxMesh
var _place_mat: StandardMaterial3D
var _place_markers: Dictionary = {} # Vector2i -> MeshInstance3D
var _pulse_time: float = 0.0


func _ready() -> void:
	_target_mesh = BoxMesh.new()
	_target_mesh.size = Vector3(1.06, 1.06, 1.06)

	_target_mat = StandardMaterial3D.new()
	_target_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_target_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_target_mat.albedo_color = Color(0.18, 0.92, 0.68, 0.32)

	_target_marker = MeshInstance3D.new()
	_target_marker.name = "TargetCellMarker"
	_target_marker.mesh = _target_mesh
	_target_marker.material_override = _target_mat
	_target_marker.visible = false
	add_child(_target_marker)

	_place_mesh = BoxMesh.new()
	_place_mesh.size = Vector3(0.96, 0.96, 0.96)

	_place_mat = StandardMaterial3D.new()
	_place_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_place_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_place_mat.albedo_color = Color(0.98, 0.72, 0.20, 0.36)


func _process(delta: float) -> void:
	var has_visible: bool = (_target_marker != null and _target_marker.visible) or not _place_markers.is_empty()
	if not has_visible:
		return
	_pulse_time += delta * 3.2
	var s: float = 1.0 + sin(_pulse_time) * 0.04
	if _target_marker != null and _target_marker.visible:
		_target_marker.scale = Vector3(s, s, s)
	if _target_mat != null:
		_target_mat.albedo_color.a = 0.26 + (sin(_pulse_time) * 0.5 + 0.5) * 0.16
	if _place_mat != null:
		_place_mat.albedo_color.a = 0.28 + (sin(_pulse_time + 1.0) * 0.5 + 0.5) * 0.18


## Configures 3D markers for a TutorialTask based on its initial evaluation status.
func configure_for_task(task: TutorialTask, target_met: bool, unsatisfied_cells: Array[Vector2i]) -> void:
	clear_markers()
	if task == null:
		return

	if task.require_target_pos and _target_marker != null:
		_target_marker.position = _grid_to_render_pos(task.target_pos)
		_target_marker.visible = not target_met

	for cell: Vector2i in unsatisfied_cells:
		var ghost := MeshInstance3D.new()
		ghost.name = "PlaceMarker_%d_%d" % [cell.x, cell.y]
		ghost.mesh = _place_mesh
		ghost.material_override = _place_mat
		ghost.position = _grid_to_render_pos(cell)
		add_child(ghost)
		_place_markers[cell] = ghost


## Updates marker visibility during live execution so fulfilled targets disappear immediately.
func update_status(target_met: bool, unsatisfied_cells: Array[Vector2i]) -> void:
	if _target_marker != null and _target_marker.visible and target_met:
		_target_marker.visible = false

	var active_keys: Array = _place_markers.keys()
	for cell: Vector2i in active_keys:
		var marker_node: MeshInstance3D = _place_markers[cell]
		if is_instance_valid(marker_node):
			marker_node.visible = cell in unsatisfied_cells


## Shifts all active marker nodes horizontally when VoxelWorld shifts its Floating Origin.
func apply_origin_shift(delta_x: int) -> void:
	var dx: float = float(delta_x)
	if _target_marker != null:
		_target_marker.position.x -= dx
	for marker_node: MeshInstance3D in _place_markers.values():
		if is_instance_valid(marker_node):
			marker_node.position.x -= dx


## Removes all placement ghost meshes and hides the target beacon.
func clear_markers() -> void:
	if _target_marker != null:
		_target_marker.visible = false
	for marker_node: MeshInstance3D in _place_markers.values():
		if is_instance_valid(marker_node):
			marker_node.queue_free()
	_place_markers.clear()


func _grid_to_render_pos(cell: Vector2i) -> Vector3:
	if world != null:
		return world.grid_to_world(cell, 0.0)
	return Vector3(float(cell.x), float(cell.y), 0.0)
