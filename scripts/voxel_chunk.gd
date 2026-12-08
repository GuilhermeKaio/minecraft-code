class_name VoxelChunk
extends Node3D
## Represents one vertical strip chunk of the 2.5D voxel world using 1 face-culled FG mesh and 1 BG mesh.

const BLOCK_CRACK_OVERLAY_SCENE: PackedScene = preload("res://scenes/effects/block_crack_overlay.tscn")

var chunk_x: int = 0
var chunk_width: int = 16
var world_x_start: int = 0

var fg_blocks: Dictionary = {}       # Vector2i (world grid) -> String
var fluid_states: Dictionary = {}    # Vector2i (world grid) -> int
var bg_blocks: Dictionary = {}       # Vector3i (world grid + layer) -> String
var surface_heights: PackedInt32Array = PackedInt32Array()
var item_keys: Dictionary = {}       # Vector2i (world grid) -> String
var cave_cells: Dictionary = {}      # Vector2i (world grid) -> bool
var ore_counts: Dictionary = {}
var vein_counts: Dictionary = {}
var cave_stats: Dictionary = {}
var tree_roots: Array[Vector2i] = []
var tree_nodes: Dictionary = {}       # String tree_id -> VoxelTree

var _cube_mesh: BoxMesh
var _fg_mesh_inst: MeshInstance3D
var _bg_mesh_inst: MeshInstance3D
var _fluid_mesh_inst: MeshInstance3D
var _hidden_fg_cells: Dictionary = {} # Vector2i -> true (temporarily hidden for tween/crack MeshInstance3D)
var _fg_tween_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D
var _crack_overlays: Dictionary = {}  # Vector2i -> BlockCrackOverlay
var _block_palette: Dictionary = {}
var _neighbor_solid_fn: Callable = Callable()
var _neighbor_fluid_fn: Callable = Callable()
var _water_mat: Material
var _lava_mat: Material
var _water_max_spread: int = 7
var _lava_max_spread: int = 3


## Initializes chunk data, applies optional custom level overrides and user deltas, and uploads FG/BG/Fluid ArrayMeshes.
func setup_from_data(
	data: Dictionary,
	cube_mesh: BoxMesh,
	fg_chunk_mat: ShaderMaterial,
	bg_chunk_mat: ShaderMaterial,
	block_palette: Dictionary,
	origin_offset_x: int,
	valid_block_checker: Callable,
	shadows_enabled: bool = true,
	neighbor_solid_fn: Callable = Callable(),
	deltas: Dictionary = {},
	custom_blocks: Dictionary = {},
	water_mat: Material = null,
	lava_mat: Material = null,
	water_max_spread: int = 7,
	lava_max_spread: int = 3,
	neighbor_fluid_fn: Callable = Callable(),
	fluid_deltas: Dictionary = {}
) -> void:
	chunk_x = int(data["chunk_x"])
	chunk_width = int(data["chunk_width"])
	world_x_start = int(data["world_x_start"])
	name = "Chunk_%d" % chunk_x
	_cube_mesh = cube_mesh
	_block_palette = block_palette
	_neighbor_solid_fn = neighbor_solid_fn
	_neighbor_fluid_fn = neighbor_fluid_fn
	_water_mat = water_mat
	_lava_mat = lava_mat
	_water_max_spread = water_max_spread
	_lava_max_spread = lava_max_spread

	fg_blocks = (data["fg_blocks"] as Dictionary).duplicate()
	fluid_states = (data.get("fluid_states", {}) as Dictionary).duplicate()
	bg_blocks = (data["bg_blocks"] as Dictionary).duplicate()
	surface_heights = (data["surface_heights"] as PackedInt32Array).duplicate()
	item_keys = (data.get("item_keys", {}) as Dictionary).duplicate()
	cave_cells = (data.get("cave_cells", {}) as Dictionary).duplicate()
	ore_counts = (data.get("ore_counts", {}) as Dictionary).duplicate()
	vein_counts = (data.get("vein_counts", {}) as Dictionary).duplicate()
	cave_stats = (data.get("cave_stats", {}) as Dictionary).duplicate()
	tree_roots.clear()
	for root_var: Variant in (data.get("tree_roots", []) as Array):
		if root_var is Vector2i:
			tree_roots.append(root_var as Vector2i)

	var has_overrides: bool = false
	if _apply_block_overrides(custom_blocks, valid_block_checker):
		has_overrides = true
	if _apply_block_overrides(deltas, valid_block_checker):
		has_overrides = true
	if _apply_fluid_state_overrides(fluid_deltas):
		has_overrides = true

	if _fg_mesh_inst == null:
		_fg_mesh_inst = MeshInstance3D.new()
		_fg_mesh_inst.name = "ForegroundMesh"
		_fg_mesh_inst.material_override = fg_chunk_mat
		add_child(_fg_mesh_inst)
	set_shadows_enabled(shadows_enabled)

	if _bg_mesh_inst == null:
		_bg_mesh_inst = MeshInstance3D.new()
		_bg_mesh_inst.name = "BackgroundMesh"
		_bg_mesh_inst.material_override = bg_chunk_mat
		_bg_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bg_mesh_inst)

	if _fluid_mesh_inst == null:
		_fluid_mesh_inst = MeshInstance3D.new()
		_fluid_mesh_inst.name = "FluidMesh"
		_fluid_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_fluid_mesh_inst)

	update_origin_offset(origin_offset_x)

	if not has_overrides and data.has("fg_mesh_arrays"):
		_upload_mesh_arrays(_fg_mesh_inst, data["fg_mesh_arrays"] as Array)
	else:
		rebuild_fg_mesh()

	if not has_overrides and (data.has("water_mesh_arrays") or data.has("lava_mesh_arrays")):
		_upload_fluid_mesh_surfaces(
			data.get("water_mesh_arrays", []) as Array,
			data.get("lava_mesh_arrays", []) as Array
		)
	else:
		rebuild_fluid_mesh()

	if data.has("bg_mesh_arrays"):
		_upload_mesh_arrays(_bg_mesh_inst, data["bg_mesh_arrays"] as Array)
	else:
		var bg_arrays: Array = VoxelMeshBuilder.build_bg_mesh_arrays(
			bg_blocks, surface_heights, [], cave_cells, world_x_start, chunk_width, _block_palette
		)
		_upload_mesh_arrays(_bg_mesh_inst, bg_arrays)


func _upload_mesh_arrays(target: MeshInstance3D, arrays: Array) -> void:
	if target == null:
		return
	if arrays.is_empty():
		target.mesh = null
		return
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	target.mesh = arr_mesh


func _upload_fluid_mesh_surfaces(water_arrays: Array, lava_arrays: Array) -> void:
	if _fluid_mesh_inst == null:
		return
	if water_arrays.is_empty() and lava_arrays.is_empty():
		_fluid_mesh_inst.mesh = null
		return
	var arr_mesh := ArrayMesh.new()
	var surf_idx: int = 0
	if not lava_arrays.is_empty():
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lava_arrays)
		if _lava_mat != null:
			arr_mesh.surface_set_material(surf_idx, _lava_mat)
		surf_idx += 1
	if not water_arrays.is_empty():
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
		if _water_mat != null:
			arr_mesh.surface_set_material(surf_idx, _water_mat)
	_fluid_mesh_inst.mesh = arr_mesh


func _is_fluid_type(btype: String) -> bool:
	return btype == "water" or btype == "lava"


func _apply_block_overrides(overrides: Dictionary, valid_block_checker: Callable) -> bool:
	if overrides.is_empty():
		return false
	var applied: bool = false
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
			if _is_fluid_type(btype):
				if not fluid_states.has(pos):
					fluid_states[pos] = FluidSimulator.STATE_SOURCE
			else:
				fluid_states.erase(pos)
		else:
			fg_blocks.erase(pos)
			fluid_states.erase(pos)
		applied = true
	return applied


func _apply_fluid_state_overrides(fluid_overrides: Dictionary) -> bool:
	if fluid_overrides.is_empty():
		return false
	var applied: bool = false
	for pos_key: Variant in fluid_overrides.keys():
		if not (pos_key is Vector2i):
			continue
		var pos: Vector2i = pos_key as Vector2i
		if pos.x < world_x_start or pos.x >= world_x_start + chunk_width:
			continue
		if _is_fluid_type(String(fg_blocks.get(pos, "air"))):
			fluid_states[pos] = int(fluid_overrides[pos])
			applied = true
	return applied


## Toggles shadow casting on the foreground chunk mesh and attached 3D trees.
func set_shadows_enabled(enabled: bool) -> void:
	if _fg_mesh_inst != null:
		_fg_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for tree: VoxelTree in tree_nodes.values():
		if is_instance_valid(tree):
			tree.set_shadows_enabled(enabled)


## Registers a child VoxelTree instance owned by this chunk.
func add_tree_node(tree_id: String, tree: VoxelTree) -> void:
	tree_nodes[tree_id] = tree


## Unregisters a VoxelTree instance from this chunk's active tree map.
func remove_tree_node(tree_id: String) -> void:
	tree_nodes.erase(tree_id)


## Shifts the chunk node horizontally in O(1) when Floating Origin recenters.
func update_origin_offset(origin_offset_x: int) -> void:
	position = Vector3(float(world_x_start - origin_offset_x), 0.0, 0.0)


func _grid_to_chunk_local(pos: Vector2i, z: float = 0.0) -> Vector3:
	return Vector3(float(pos.x - world_x_start), float(pos.y), z)


## Returns the foreground block ID at world grid `pos`, or "air" if empty.
func get_block(pos: Vector2i) -> String:
	return fg_blocks.get(pos, "air")


## Returns the fluid state bitfield at world grid `pos` (0 = source, 1..15 = flowing, 16 = falling).
func get_fluid_state(pos: Vector2i) -> int:
	return int(fluid_states.get(pos, FluidSimulator.STATE_SOURCE))


## Returns the foreground surface Y at world grid column `world_x`.
func get_surface_y(world_x: int, world_height: int) -> int:
	var local_x: int = world_x - world_x_start
	if local_x >= 0 and local_x < surface_heights.size():
		return surface_heights[local_x]
	for y: int in range(world_height - 1, -1, -1):
		var b: String = get_block(Vector2i(world_x, y))
		if b != "air" and not _is_fluid_type(b):
			return y
	return 0


## Rebuilds the chunk's face-culled foreground ArrayMesh on the main thread.
func rebuild_fg_mesh() -> void:
	var fg_arrays: Array = VoxelMeshBuilder.build_fg_mesh_arrays(
		fg_blocks,
		world_x_start,
		chunk_width,
		_block_palette,
		{},
		_hidden_fg_cells,
		_neighbor_solid_fn
	)
	_upload_mesh_arrays(_fg_mesh_inst, fg_arrays)


## Rebuilds the chunk's water and lava ArrayMesh surfaces on the main thread.
func rebuild_fluid_mesh() -> void:
	if _fluid_mesh_inst == null:
		return
	if fluid_states.is_empty():
		var has_fluid: bool = false
		for b_var: Variant in fg_blocks.values():
			if _is_fluid_type(String(b_var)):
				has_fluid = true
				break
		if not has_fluid:
			_fluid_mesh_inst.mesh = null
			return

	var lava_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		fg_blocks,
		fluid_states,
		"lava",
		_lava_max_spread,
		world_x_start,
		chunk_width,
		_block_palette,
		{},
		{},
		_neighbor_fluid_fn
	)
	var water_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		fg_blocks,
		fluid_states,
		"water",
		_water_max_spread,
		world_x_start,
		chunk_width,
		_block_palette,
		{},
		{},
		_neighbor_fluid_fn
	)
	_upload_fluid_mesh_surfaces(water_arrays, lava_arrays)


## Replaces foreground mesh data after live ore tuning and rebuilds the FG and fluid meshes.
func apply_regenerated_fg_data(data: Dictionary, valid_block_checker: Callable, deltas: Dictionary = {}, custom_blocks: Dictionary = {}, fluid_deltas: Dictionary = {}) -> void:
	for node: MeshInstance3D in _fg_tween_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	for overlay: BlockCrackOverlay in _crack_overlays.values():
		if is_instance_valid(overlay):
			overlay.queue_free()
	_fg_tween_nodes.clear()
	_crack_overlays.clear()
	_hidden_fg_cells.clear()

	fg_blocks = (data["fg_blocks"] as Dictionary).duplicate()
	fluid_states = (data.get("fluid_states", {}) as Dictionary).duplicate()
	item_keys = (data.get("item_keys", {}) as Dictionary).duplicate()
	cave_cells = (data.get("cave_cells", {}) as Dictionary).duplicate()
	ore_counts = (data.get("ore_counts", {}) as Dictionary).duplicate()
	vein_counts = (data.get("vein_counts", {}) as Dictionary).duplicate()
	cave_stats = (data.get("cave_stats", {}) as Dictionary).duplicate()
	tree_roots.clear()
	for root_var: Variant in (data.get("tree_roots", []) as Array):
		if root_var is Vector2i:
			tree_roots.append(root_var as Vector2i)

	var has_overrides: bool = false
	if _apply_block_overrides(custom_blocks, valid_block_checker):
		has_overrides = true
	if _apply_block_overrides(deltas, valid_block_checker):
		has_overrides = true
	if _apply_fluid_state_overrides(fluid_deltas):
		has_overrides = true

	if not has_overrides and data.has("fg_mesh_arrays"):
		_upload_mesh_arrays(_fg_mesh_inst, data["fg_mesh_arrays"] as Array)
	else:
		rebuild_fg_mesh()

	if not has_overrides and (data.has("water_mesh_arrays") or data.has("lava_mesh_arrays")):
		_upload_fluid_mesh_surfaces(
			data.get("water_mesh_arrays", []) as Array,
			data.get("lava_mesh_arrays", []) as Array
		)
	else:
		rebuild_fluid_mesh()


## Updates chunk block/fluid dictionaries without rebuilding meshes; returns dirty bitmask (1=solid, 2=fluid).
func set_block_data_only(
	pos: Vector2i,
	block_type: String,
	fluid_state: int,
	valid_block_checker: Callable
) -> int:
	var old_type: String = get_block(pos)
	var old_was_fluid: bool = _is_fluid_type(old_type)
	var new_is_fluid: bool = _is_fluid_type(block_type)

	clear_block_crack(pos, false)
	_hidden_fg_cells.erase(pos)
	item_keys.erase(pos)

	if _fg_tween_nodes.has(pos):
		var old_tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(old_tween_node):
			old_tween_node.queue_free()
		_fg_tween_nodes.erase(pos)

	if block_type != "air" and valid_block_checker.call(block_type):
		fg_blocks[pos] = block_type
		if new_is_fluid:
			fluid_states[pos] = fluid_state
		else:
			fluid_states.erase(pos)
	else:
		fg_blocks.erase(pos)
		fluid_states.erase(pos)

	var dirty_mask: int = 0
	if not old_was_fluid or not new_is_fluid:
		dirty_mask |= 1
	if old_was_fluid or new_is_fluid or not fluid_states.is_empty():
		dirty_mask |= 2
	return dirty_mask


## Sets or clears a foreground block at world grid `pos` and rebuilds affected FG and fluid meshes.
func set_block(
	pos: Vector2i,
	block_type: String,
	valid_block_checker: Callable,
	fluid_state: int = FluidSimulator.STATE_SOURCE
) -> bool:
	var dirty_mask: int = set_block_data_only(pos, block_type, fluid_state, valid_block_checker)
	if (dirty_mask & 1) != 0:
		rebuild_fg_mesh()
	if (dirty_mask & 2) != 0:
		rebuild_fluid_mesh()
	return true


## Replaces a static block face in the chunk mesh with an on-demand MeshInstance3D for miner tweens/cracks.
func get_block_node(pos: Vector2i, fg_single_materials: Dictionary) -> MeshInstance3D:
	if _fg_tween_nodes.has(pos) and is_instance_valid(_fg_tween_nodes[pos]):
		return _fg_tween_nodes[pos]
	if not fg_blocks.has(pos):
		return null
	var btype: String = fg_blocks[pos]
	if not _hidden_fg_cells.has(pos):
		_hidden_fg_cells[pos] = true
		rebuild_fg_mesh()
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _cube_mesh
	mesh_inst.material_override = fg_single_materials.get(btype, null)
	mesh_inst.position = _grid_to_chunk_local(pos, 0.0)
	add_child(mesh_inst)
	_fg_tween_nodes[pos] = mesh_inst
	return mesh_inst


## Shows or updates the progressive crack overlay on the block at `pos`.
func set_block_crack_progress(pos: Vector2i, normalized_progress: float, fg_single_materials: Dictionary) -> BlockCrackOverlay:
	if not fg_blocks.has(pos):
		return null
	var block_node: MeshInstance3D = get_block_node(pos, fg_single_materials)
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


## Removes any crack overlay at `pos` and optionally restores the block to the chunk FG mesh.
func clear_block_crack(pos: Vector2i, restore_mesh: bool = true) -> void:
	if _crack_overlays.has(pos):
		var overlay: BlockCrackOverlay = _crack_overlays[pos]
		if is_instance_valid(overlay):
			overlay.queue_free()
		_crack_overlays.erase(pos)

	if restore_mesh and _fg_tween_nodes.has(pos):
		var tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(tween_node):
			tween_node.queue_free()
		_fg_tween_nodes.erase(pos)
		if _hidden_fg_cells.erase(pos):
			rebuild_fg_mesh()


## Returns draw-call and triangle statistics for this chunk's FG and BG meshes.
func get_mesh_stats() -> Dictionary:
	var fg_tris: int = 0
	var bg_tris: int = 0
	var draw_calls: int = 0
	if _fg_mesh_inst != null and _fg_mesh_inst.mesh != null and _fg_mesh_inst.mesh.get_surface_count() > 0:
		fg_tris = floori(float(_fg_mesh_inst.mesh.surface_get_array_index_len(0)) / 3.0)
		draw_calls += 1
	if _bg_mesh_inst != null and _bg_mesh_inst.mesh != null and _bg_mesh_inst.mesh.get_surface_count() > 0:
		bg_tris = floori(float(_bg_mesh_inst.mesh.surface_get_array_index_len(0)) / 3.0)
		draw_calls += 1
	if _fluid_mesh_inst != null and _fluid_mesh_inst.mesh != null:
		for s_idx: int in range(_fluid_mesh_inst.mesh.get_surface_count()):
			fg_tris += floori(float(_fluid_mesh_inst.mesh.surface_get_array_index_len(s_idx)) / 3.0)
			draw_calls += 1
	return {
		"fg_triangles": fg_tris,
		"bg_triangles": bg_tris,
		"fg_blocks": fg_blocks.size(),
		"bg_blocks": bg_blocks.size(),
		"draw_calls": draw_calls,
	}
