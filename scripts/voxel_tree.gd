class_name VoxelTree
extends Node3D
## Represents a 3D Minecraft-style Oak tree whose canopy protrudes beyond the Z = 0 slice.

const TRUNK_HEIGHT: int = 4
const CANOPY_MIN_DY: int = 3
const CANOPY_MAX_DY: int = 6
const CANOPY_RADIUS: int = 2
const TREE_CLEAR_HEIGHT: int = 7

@onready var canopy_mesh_inst: MeshInstance3D = $CanopyMesh

var tree_id: String = ""
var root_pos: Vector2i = Vector2i.ZERO
var is_felling: bool = false

var _remaining_ext_leaves: Dictionary = {} # Vector3i (local offset with dz != 0) -> true
var _block_palette: Dictionary = {}
var _fg_chunk_mat: ShaderMaterial = null


## Builds a deterministic string identifier for a tree rooted at `p_root_pos`.
static func make_tree_id(p_root_pos: Vector2i) -> String:
	return "tree_%d_%d" % [p_root_pos.x, p_root_pos.y]


## Returns a pure-data template describing the fixed 3D Minecraft Oak trunk and canopy offsets.
static func get_oak_template() -> Dictionary:
	var trunk_offsets: Array[Vector2i] = [
		Vector2i(0, 1),
		Vector2i(0, 2),
		Vector2i(0, 3),
		Vector2i(0, 4),
	]

	var fg_leaf_offsets: Array[Vector2i] = []
	for dy: int in [3, 4]:
		for dx: int in [-2, -1, 1, 2]:
			fg_leaf_offsets.append(Vector2i(dx, dy))
	for dy: int in [5, 6]:
		for dx: int in [-1, 0, 1]:
			fg_leaf_offsets.append(Vector2i(dx, dy))

	var ext_leaf_offsets: Array[Vector3i] = []
	for dy: int in [3, 4]:
		for dx: int in range(-2, 3):
			for dz: int in range(-2, 3):
				if dz == 0:
					continue
				if absi(dx) == 2 and absi(dz) == 2:
					continue
				ext_leaf_offsets.append(Vector3i(dx, dy, dz))

	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			if dz == 0:
				continue
			ext_leaf_offsets.append(Vector3i(dx, 5, dz))

	ext_leaf_offsets.append(Vector3i(0, 6, -1))
	ext_leaf_offsets.append(Vector3i(0, 6, 1))

	var all_bg_voxels: Array[Dictionary] = []
	for t_off: Vector2i in trunk_offsets:
		all_bg_voxels.append({"offset": Vector3i(t_off.x, t_off.y, 0), "type": "wood"})
	for f_off: Vector2i in fg_leaf_offsets:
		all_bg_voxels.append({"offset": Vector3i(f_off.x, f_off.y, 0), "type": "leaves"})
	for e_off: Vector3i in ext_leaf_offsets:
		all_bg_voxels.append({"offset": e_off, "type": "leaves"})

	return {
		"trunk_offsets": trunk_offsets,
		"fg_leaf_offsets": fg_leaf_offsets,
		"ext_leaf_offsets": ext_leaf_offsets,
		"all_bg_voxels": all_bg_voxels,
	}


## Returns a deterministic 31-bit non-negative integer hash from up to three integer inputs.
static func hash_int(a: int, b: int, c: int = 0) -> int:
	var x: int = ((a & 0x7fffffff) ^ 0x9e3779b9) & 0xffffffff
	x = (x ^ ((b & 0x7fffffff) * 0x85ebca6b)) & 0xffffffff
	x = (x ^ ((c & 0x7fffffff) * 0xc2b2ae35)) & 0xffffffff
	x = ((x ^ (x >> 15)) * 0x27d4eb2f) & 0xffffffff
	return (x ^ (x >> 13)) & 0x7fffffff


## Returns a deterministic pseudo-random float in [0.0, 1.0).
static func hash_float01(a: int, b: int, c: int = 0) -> float:
	return float(hash_int(a, b, c)) / 2147483648.0


## Returns the deterministic candidate world X coordinate inside `cell_id` with interior padding.
static func get_cell_candidate_x(seed_value: int, cell_id: int, cell_width: int, salt: int = 0) -> int:
	var safe_width: int = maxi(1, cell_width)
	var margin: int = mini(3, maxi(1, int((safe_width - 1) / 3.0)))
	if margin * 2 >= safe_width:
		margin = 0
	var span: int = maxi(1, safe_width - margin * 2)
	return cell_id * safe_width + margin + (hash_int(seed_value, cell_id, salt) % span)


## Initializes this tree instance and builds its protruding Z != 0 3D canopy mesh.
func setup(
	p_tree_id: String,
	p_root_pos: Vector2i,
	fg_chunk_mat: ShaderMaterial,
	block_palette: Dictionary,
	shadows_enabled: bool = true,
	is_fg_solid_fn: Callable = Callable()
) -> void:
	tree_id = p_tree_id
	root_pos = p_root_pos
	is_felling = false
	_fg_chunk_mat = fg_chunk_mat
	_block_palette = block_palette
	name = "VoxelTree_%d_%d" % [p_root_pos.x, p_root_pos.y]

	if canopy_mesh_inst == null:
		canopy_mesh_inst = get_node_or_null("CanopyMesh") as MeshInstance3D
	if canopy_mesh_inst == null:
		canopy_mesh_inst = MeshInstance3D.new()
		canopy_mesh_inst.name = "CanopyMesh"
		add_child(canopy_mesh_inst)

	canopy_mesh_inst.material_override = _fg_chunk_mat
	set_shadows_enabled(shadows_enabled)

	_remaining_ext_leaves.clear()
	var tmpl: Dictionary = get_oak_template()
	var ext_offsets: Array[Vector3i] = tmpl["ext_leaf_offsets"]
	for off: Vector3i in ext_offsets:
		_remaining_ext_leaves[off] = true

	rebuild_canopy_mesh(is_fg_solid_fn)


## Updates shadow casting on the 3D protruding canopy mesh.
func set_shadows_enabled(enabled: bool) -> void:
	if canopy_mesh_inst != null:
		canopy_mesh_inst.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if enabled
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)


## Rebuilds the face-culled ArrayMesh for all remaining Z != 0 canopy leaves.
func rebuild_canopy_mesh(is_fg_solid_fn: Callable = Callable()) -> void:
	if canopy_mesh_inst == null:
		return
	var arrays: Array = VoxelMeshBuilder.build_tree_canopy_mesh_arrays(
		_remaining_ext_leaves,
		root_pos,
		_block_palette,
		is_fg_solid_fn
	)
	if arrays.is_empty():
		canopy_mesh_inst.mesh = null
		return
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	canopy_mesh_inst.mesh = arr_mesh


## Removes all Z != 0 canopy leaves at height offset `dy`, rebuilds the mesh, and returns removed local offsets.
func remove_canopy_y_layer(dy: int, is_fg_solid_fn: Callable = Callable()) -> Array[Vector3i]:
	var removed: Array[Vector3i] = []
	for key_var: Variant in _remaining_ext_leaves.keys():
		var off: Vector3i = key_var as Vector3i
		if off.y == dy:
			removed.append(off)
	for off: Vector3i in removed:
		_remaining_ext_leaves.erase(off)
	if not removed.is_empty():
		rebuild_canopy_mesh(is_fg_solid_fn)
	return removed


## Returns true if any Z != 0 canopy blocks remain on this tree.
func has_remaining_ext_leaves() -> bool:
	return not _remaining_ext_leaves.is_empty()
