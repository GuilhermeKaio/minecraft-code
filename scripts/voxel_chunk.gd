class_name VoxelChunk
extends Node3D
## Represents one vertical strip chunk of the 2.5D voxel world with local FG/BG MultiMeshes.

const BLOCK_CRACK_OVERLAY_SCENE: PackedScene = preload("res://scenes/effects/block_crack_overlay.tscn")

var chunk_x: int = 0
var chunk_width: int = 16
var world_x_start: int = 0

var fg_blocks: Dictionary = {}       # Vector2i (world grid) -> String
var bg_blocks: Dictionary = {}       # Vector3i (world grid + layer) -> String
var surface_heights: PackedInt32Array = PackedInt32Array()
var item_keys: Dictionary = {}       # Vector2i (world grid) -> String
var cave_cells: Dictionary = {}      # Vector2i (world grid) -> bool
var ore_counts: Dictionary = {}
var vein_counts: Dictionary = {}
var cave_stats: Dictionary = {}

var _cube_mesh: BoxMesh
var _fg_container: Node3D
var _bg_container: Node3D
var _fg_multimeshes: Dictionary = {} # String -> MultiMeshInstance3D
var _bg_multimeshes: Dictionary = {} # String -> MultiMeshInstance3D
var _fg_instance_map: Dictionary = {} # Vector2i -> Dictionary {type, idx}
var _fg_tween_nodes: Dictionary = {} # Vector2i -> MeshInstance3D
var _crack_overlays: Dictionary = {} # Vector2i -> BlockCrackOverlay


## Initializes chunk data, applies optional custom level overrides and user deltas, and builds local MultiMeshes.
func setup_from_data(
	data: Dictionary,
	cube_mesh: BoxMesh,
	fg_materials: Dictionary,
	bg_material_getter: Callable,
	origin_offset_x: int,
	valid_block_checker: Callable,
	deltas: Dictionary = {},
	custom_blocks: Dictionary = {}
) -> void:
	chunk_x = int(data["chunk_x"])
	chunk_width = int(data["chunk_width"])
	world_x_start = int(data["world_x_start"])
	name = "Chunk_%d" % chunk_x
	_cube_mesh = cube_mesh

	fg_blocks = (data["fg_blocks"] as Dictionary).duplicate()
	bg_blocks = (data["bg_blocks"] as Dictionary).duplicate()
	surface_heights = (data["surface_heights"] as PackedInt32Array).duplicate()
	item_keys = (data.get("item_keys", {}) as Dictionary).duplicate()
	cave_cells = (data.get("cave_cells", {}) as Dictionary).duplicate()
	ore_counts = (data.get("ore_counts", {}) as Dictionary).duplicate()
	vein_counts = (data.get("vein_counts", {}) as Dictionary).duplicate()
	cave_stats = (data.get("cave_stats", {}) as Dictionary).duplicate()

	_apply_block_overrides(custom_blocks, valid_block_checker)
	_apply_block_overrides(deltas, valid_block_checker)

	if _fg_container == null:
		_fg_container = Node3D.new()
		_fg_container.name = "ForegroundLayer"
		add_child(_fg_container)
	if _bg_container == null:
		_bg_container = Node3D.new()
		_bg_container.name = "BackgroundLayer"
		add_child(_bg_container)

	update_origin_offset(origin_offset_x)
	_rebuild_fg_multimeshes(fg_materials)
	_rebuild_bg_multimeshes(bg_material_getter)


func _apply_block_overrides(overrides: Dictionary, valid_block_checker: Callable) -> void:
	if overrides.is_empty():
		return
	for pos_key: Variant in overrides.keys():
		if not (pos_key is Vector2i):
			continue
		var pos: Vector2i = pos_key as Vector2i
		if pos.x < world_x_start or pos.x >= world_x_start + chunk_width:
			continue
		var btype: String = str(overrides[pos])
		item_keys.erase(pos)
		if btype != "air" and valid_block_checker.call(btype):
			fg_blocks[pos] = btype
		else:
			fg_blocks.erase(pos)


## Shifts the chunk node horizontally in O(1) when Floating Origin recenters.
func update_origin_offset(origin_offset_x: int) -> void:
	position = Vector3(float(world_x_start - origin_offset_x), 0.0, 0.0)


func _grid_to_chunk_local(pos: Vector2i, z: float = 0.0) -> Vector3:
	return Vector3(float(pos.x - world_x_start), float(pos.y), z)


## Returns the foreground block ID at world grid `pos`, or "air" if empty.
func get_block(pos: Vector2i) -> String:
	return fg_blocks.get(pos, "air")


## Returns the foreground surface Y at world grid column `world_x`.
func get_surface_y(world_x: int, world_height: int) -> int:
	var local_x: int = world_x - world_x_start
	if local_x >= 0 and local_x < surface_heights.size():
		return surface_heights[local_x]
	for y: int in range(world_height - 1, -1, -1):
		if get_block(Vector2i(world_x, y)) != "air":
			return y
	return 0


## Sets or clears a foreground block at world grid `pos` and updates the local MultiMesh incrementally.
func set_block(
	pos: Vector2i,
	block_type: String,
	fg_materials: Dictionary,
	valid_block_checker: Callable
) -> bool:
	clear_block_crack(pos, false)
	item_keys.erase(pos)

	if _fg_tween_nodes.has(pos):
		var old_tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(old_tween_node):
			old_tween_node.queue_free()
		_fg_tween_nodes.erase(pos)

	if _fg_instance_map.has(pos):
		var info: Dictionary = _fg_instance_map[pos]
		var old_mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
		if old_mm_inst and old_mm_inst.multimesh:
			old_mm_inst.multimesh.set_instance_transform(
				int(info["idx"]),
				Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
			)
		_fg_instance_map.erase(pos)
		fg_blocks.erase(pos)

	if block_type != "air" and valid_block_checker.call(block_type):
		fg_blocks[pos] = block_type
		var mm_inst: MultiMeshInstance3D = _get_or_create_fg_multimesh(block_type, fg_materials, 32)
		var mm: MultiMesh = mm_inst.multimesh
		var idx: int = mm.visible_instance_count
		if idx >= mm.instance_count:
			_grow_multimesh(mm, mm.instance_count + 32)
		mm.visible_instance_count = idx + 1
		mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, _grid_to_chunk_local(pos, 0.0)))
		_fg_instance_map[pos] = {"type": block_type, "idx": idx}

	return true


## Replaces a static MultiMesh block at `pos` with an on-demand MeshInstance3D for miner tweens/cracks.
func get_block_node(pos: Vector2i, fg_materials: Dictionary) -> MeshInstance3D:
	if _fg_tween_nodes.has(pos) and is_instance_valid(_fg_tween_nodes[pos]):
		return _fg_tween_nodes[pos]
	if not fg_blocks.has(pos):
		return null
	var btype: String = fg_blocks[pos]
	if _fg_instance_map.has(pos):
		var info: Dictionary = _fg_instance_map[pos]
		var mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
		if mm_inst and mm_inst.multimesh:
			mm_inst.multimesh.set_instance_transform(
				int(info["idx"]),
				Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0))
			)
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _cube_mesh
	mesh_inst.material_override = fg_materials[btype]
	mesh_inst.position = _grid_to_chunk_local(pos, 0.0)
	_fg_container.add_child(mesh_inst)
	_fg_tween_nodes[pos] = mesh_inst
	return mesh_inst


## Shows or updates the progressive crack overlay on the block at `pos`.
func set_block_crack_progress(pos: Vector2i, normalized_progress: float, fg_materials: Dictionary) -> BlockCrackOverlay:
	if not fg_blocks.has(pos):
		return null
	var block_node: MeshInstance3D = get_block_node(pos, fg_materials)
	if block_node == null:
		return null

	var overlay: BlockCrackOverlay = _crack_overlays.get(pos, null)
	if overlay == null or not is_instance_valid(overlay):
		overlay = BLOCK_CRACK_OVERLAY_SCENE.instantiate() as BlockCrackOverlay
		overlay.name = "CrackOverlay"
		block_node.add_child(overlay)
		overlay.set_crack_seed(float(pos.x * 31 + pos.y * 17))
		_crack_overlays[pos] = overlay
	overlay.set_progress(normalized_progress)
	return overlay


## Removes any crack overlay at `pos` and optionally restores the static MultiMesh instance.
func clear_block_crack(pos: Vector2i, restore_multimesh: bool = true) -> void:
	if _crack_overlays.has(pos):
		var overlay: BlockCrackOverlay = _crack_overlays[pos]
		if is_instance_valid(overlay):
			overlay.queue_free()
		_crack_overlays.erase(pos)

	if restore_multimesh and _fg_tween_nodes.has(pos):
		var tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(tween_node):
			tween_node.queue_free()
		_fg_tween_nodes.erase(pos)
		if fg_blocks.has(pos) and _fg_instance_map.has(pos):
			var info: Dictionary = _fg_instance_map[pos]
			var mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
			if mm_inst and mm_inst.multimesh:
				mm_inst.multimesh.set_instance_transform(
					int(info["idx"]),
					Transform3D(Basis.IDENTITY, _grid_to_chunk_local(pos, 0.0))
				)


## Rebuilds only foreground MultiMeshes (e.g. after live ore density tuning).
func rebuild_fg_only(fg_materials: Dictionary) -> void:
	_clear_fg_meshes()
	_rebuild_fg_multimeshes(fg_materials)


func _clear_fg_meshes() -> void:
	for mm_inst: MultiMeshInstance3D in _fg_multimeshes.values():
		if is_instance_valid(mm_inst):
			mm_inst.queue_free()
	for node: MeshInstance3D in _fg_tween_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	for overlay: BlockCrackOverlay in _crack_overlays.values():
		if is_instance_valid(overlay):
			overlay.queue_free()
	_fg_multimeshes.clear()
	_fg_instance_map.clear()
	_fg_tween_nodes.clear()
	_crack_overlays.clear()


func _get_or_create_fg_multimesh(
	block_type: String,
	fg_materials: Dictionary,
	initial_capacity: int = 32
) -> MultiMeshInstance3D:
	if _fg_multimeshes.has(block_type):
		return _fg_multimeshes[block_type]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cube_mesh
	mm.instance_count = maxi(1, initial_capacity)
	mm.visible_instance_count = 0
	var mm_inst := MultiMeshInstance3D.new()
	mm_inst.name = "FG_%s" % block_type
	mm_inst.multimesh = mm
	mm_inst.material_override = fg_materials.get(block_type, null)
	_fg_container.add_child(mm_inst)
	_fg_multimeshes[block_type] = mm_inst
	return mm_inst


func _grow_multimesh(mm: MultiMesh, new_capacity: int) -> void:
	var old_count: int = mm.visible_instance_count
	var transforms: Array[Transform3D] = []
	transforms.resize(old_count)
	for i: int in range(old_count):
		transforms[i] = mm.get_instance_transform(i)
	mm.instance_count = new_capacity
	mm.visible_instance_count = old_count
	for i: int in range(old_count):
		mm.set_instance_transform(i, transforms[i])


func _rebuild_fg_multimeshes(fg_materials: Dictionary) -> void:
	var fg_groups: Dictionary = {}
	for pos: Vector2i in fg_blocks.keys():
		var btype: String = fg_blocks[pos]
		if not fg_groups.has(btype):
			fg_groups[btype] = []
		fg_groups[btype].append(pos)

	for btype: String in fg_groups.keys():
		var positions: Array = fg_groups[btype]
		var mm_inst: MultiMeshInstance3D = _get_or_create_fg_multimesh(btype, fg_materials, positions.size() + 16)
		var mm: MultiMesh = mm_inst.multimesh
		mm.visible_instance_count = positions.size()
		for i: int in range(positions.size()):
			var p: Vector2i = positions[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _grid_to_chunk_local(p, 0.0)))
			_fg_instance_map[p] = {"type": btype, "idx": i}


func _is_in_cave_footprint(x: int, y: int) -> bool:
	if cave_cells.is_empty():
		return false
	var pos := Vector2i(x, y)
	return (
		cave_cells.has(pos)
		or cave_cells.has(pos + Vector2i(1, 0))
		or cave_cells.has(pos + Vector2i(-1, 0))
		or cave_cells.has(pos + Vector2i(0, 1))
		or cave_cells.has(pos + Vector2i(0, -1))
	)


func _rebuild_bg_multimeshes(bg_material_getter: Callable) -> void:
	var bg_groups: Dictionary = {}
	var bg_layer_tops: Dictionary = {} # Vector2i(world_x, layer) -> max_y
	for key: Vector3i in bg_blocks.keys():
		var btype: String = bg_blocks[key]
		if not bg_groups.has(btype):
			bg_groups[btype] = []
		bg_groups[btype].append(key)
		var col_key := Vector2i(key.x, key.z)
		var prev_top: int = int(bg_layer_tops.get(col_key, -1))
		if key.y > prev_top:
			bg_layer_tops[col_key] = key.y

	for btype: String in bg_groups.keys():
		var keys_arr: Array = bg_groups[btype]
		keys_arr.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
			return a.z < b.z
		)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _cube_mesh
		mm.instance_count = keys_arr.size()
		mm.visible_instance_count = keys_arr.size()
		for i: int in range(keys_arr.size()):
			var k: Vector3i = keys_arr[i]
			mm.set_instance_transform(
				i,
				Transform3D(Basis.IDENTITY, Vector3(float(k.x - world_x_start), float(k.y), -float(k.z)))
			)
			var local_x: int = clampi(k.x - world_x_start, 0, maxi(0, surface_heights.size() - 1))
			var fg_top: int = surface_heights[local_x] if not surface_heights.is_empty() else k.y
			var col_top: int = int(bg_layer_tops.get(Vector2i(k.x, k.z), k.y))
			var depth_below_fg: float = maxf(0.0, float(fg_top - k.y))
			var depth_below_layer: float = maxf(0.0, float(col_top - k.y))
			var effective_depth: float = minf(depth_below_fg, depth_below_layer)
			if k.z <= 3 and _is_in_cave_footprint(k.x, k.y):
				effective_depth = maxf(effective_depth, depth_below_fg)
			var raw_depth_norm: float = clampf(effective_depth / 10.0, 0.0, 1.0)
			var bedrock_t: float = clampf(1.0 - float(k.y) / 16.0, 0.0, 1.0)
			mm.set_instance_custom_data(i, Color(raw_depth_norm, bedrock_t, 0.0, 1.0))
		var mm_inst := MultiMeshInstance3D.new()
		mm_inst.name = "BG_%s" % btype
		mm_inst.multimesh = mm
		mm_inst.material_override = bg_material_getter.call(btype)
		mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bg_container.add_child(mm_inst)
		_bg_multimeshes[btype] = mm_inst
