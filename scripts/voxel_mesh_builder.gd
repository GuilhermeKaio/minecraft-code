class_name VoxelMeshBuilder
extends RefCounted
## Pure-data thread-safe voxel mesher that builds face-culled ArrayMesh surface arrays for chunks.


static func _append_quad(
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	colors: PackedColorArray,
	indices: PackedInt32Array,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	v3: Vector3,
	normal: Vector3,
	col: Color
) -> void:
	var base: int = verts.size()
	verts.append(v0)
	verts.append(v1)
	verts.append(v2)
	verts.append(v3)
	normals.append(normal)
	normals.append(normal)
	normals.append(normal)
	normals.append(normal)
	uvs.append(Vector2(-0.5, 0.5))
	uvs.append(Vector2(0.5, 0.5))
	uvs.append(Vector2(0.5, -0.5))
	uvs.append(Vector2(-0.5, -0.5))
	colors.append(col)
	colors.append(col)
	colors.append(col)
	colors.append(col)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)


static func _append_quad_uv2(
	uv2s: PackedVector2Array,
	uv2_val: Vector2
) -> void:
	uv2s.append(uv2_val)
	uv2s.append(uv2_val)
	uv2s.append(uv2_val)
	uv2s.append(uv2_val)


static func _resolve_palette_color(block_palette: Dictionary, block_id: String) -> Color:
	if block_palette.has(block_id):
		var entry: Dictionary = block_palette[block_id]
		var c: Color = entry.get("color", Color(0.5, 0.5, 0.5))
		var hi: float = float(entry.get("top_highlight", 0.04))
		return Color(c.r, c.g, c.b, hi)
	return Color(0.5, 0.5, 0.5, 0.04)


static func _is_fluid_id(block_id: String, block_palette: Dictionary) -> bool:
	if block_id == "water" or block_id == "lava":
		return true
	if block_palette.has(block_id):
		return bool((block_palette[block_id] as Dictionary).get("is_fluid", false))
	return false


static func _is_fg_neighbor_solid(
	npos: Vector2i,
	x_start: int,
	x_end: int,
	fg_blocks: Dictionary,
	hidden_cells: Dictionary,
	ext_solid_lookup: Dictionary,
	neighbor_solid_fn: Callable,
	block_palette: Dictionary
) -> bool:
	if npos.x >= x_start and npos.x <= x_end:
		if not fg_blocks.has(npos) or hidden_cells.has(npos):
			return false
		return not _is_fluid_id(String(fg_blocks[npos]), block_palette)
	if not ext_solid_lookup.is_empty():
		if not ext_solid_lookup.has(npos):
			return false
		return not _is_fluid_id(String(ext_solid_lookup[npos]), block_palette)
	if neighbor_solid_fn.is_valid():
		return bool(neighbor_solid_fn.call(npos))
	return false


## Builds a face-culled ArrayMesh surface array for a chunk's foreground blocks (Z = 0, skipping hidden back -Z faces and fluids).
static func build_fg_mesh_arrays(
	fg_blocks: Dictionary,
	world_x_start: int,
	chunk_width: int,
	block_palette: Dictionary,
	ext_solid_lookup: Dictionary = {},
	hidden_cells: Dictionary = {},
	neighbor_solid_fn: Callable = Callable()
) -> Array:
	if fg_blocks.is_empty():
		return []

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var x_end: int = world_x_start + chunk_width - 1

	for pos_var: Variant in fg_blocks.keys():
		var pos: Vector2i = pos_var
		if hidden_cells.has(pos):
			continue
		var btype: String = String(fg_blocks[pos])
		if _is_fluid_id(btype, block_palette):
			continue
		var col: Color = _resolve_palette_color(block_palette, btype)
		var lx: float = float(pos.x - world_x_start)
		var ly: float = float(pos.y)

		var x0: float = lx - 0.5
		var x1: float = lx + 0.5
		var y0: float = ly - 0.5
		var y1: float = ly + 0.5
		var z0: float = -0.5
		var z1: float = 0.5

		# +Z front face (always visible in 2.5D view)
		_append_quad(
			verts, normals, uvs, colors, indices,
			Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
			Vector3(0.0, 0.0, 1.0), col
		)

		# +Y top face
		if not _is_fg_neighbor_solid(pos + Vector2i(0, 1), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn, block_palette):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
				Vector3(0.0, 1.0, 0.0), col
			)

		# -Y bottom face (skip bottom bedrock underside at y == 0)
		if pos.y > 0 and not _is_fg_neighbor_solid(pos + Vector2i(0, -1), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn, block_palette):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
				Vector3(0.0, -1.0, 0.0), col
			)

		# +X right face
		if not _is_fg_neighbor_solid(pos + Vector2i(1, 0), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn, block_palette):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
				Vector3(1.0, 0.0, 0.0), col
			)

		# -X left face
		if not _is_fg_neighbor_solid(pos + Vector2i(-1, 0), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn, block_palette):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0),
				Vector3(-1.0, 0.0, 0.0), col
			)

	if verts.is_empty():
		return []

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _query_fluid_neighbor(
	npos: Vector2i,
	x_start: int,
	x_end: int,
	fg_blocks: Dictionary,
	fluid_states: Dictionary,
	ext_fg_blocks: Dictionary,
	ext_fluid_states: Dictionary,
	neighbor_info_fn: Callable
) -> Dictionary:
	if npos.x >= x_start and npos.x <= x_end:
		var btype: String = String(fg_blocks.get(npos, "air"))
		var st: int = int(fluid_states.get(npos, FluidSimulator.STATE_SOURCE))
		return {"type": btype, "state": st}
	if not ext_fg_blocks.is_empty():
		var btype: String = String(ext_fg_blocks.get(npos, "air"))
		var st: int = int(ext_fluid_states.get(npos, FluidSimulator.STATE_SOURCE))
		return {"type": btype, "state": st}
	if neighbor_info_fn.is_valid():
		var res: Variant = neighbor_info_fn.call(npos)
		if res is Dictionary:
			return res as Dictionary
	return {"type": "air", "state": FluidSimulator.STATE_SOURCE}


## Builds a face-culled, smoothly sloped ArrayMesh surface array for one fluid type (`water` or `lava`).
static func build_fluid_mesh_arrays(
	fg_blocks: Dictionary,
	fluid_states: Dictionary,
	fluid_type: String,
	max_spread: int,
	world_x_start: int,
	chunk_width: int,
	block_palette: Dictionary,
	ext_fg_blocks: Dictionary = {},
	ext_fluid_states: Dictionary = {},
	neighbor_info_fn: Callable = Callable()
) -> Array:
	if fg_blocks.is_empty():
		return []

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var x_end: int = world_x_start + chunk_width - 1
	var base_col: Color = _resolve_palette_color(block_palette, fluid_type)

	for pos_var: Variant in fg_blocks.keys():
		var pos: Vector2i = pos_var as Vector2i
		if pos.x < world_x_start or pos.x > x_end:
			continue
		if String(fg_blocks[pos]) != fluid_type:
			continue

		var state: int = int(fluid_states.get(pos, FluidSimulator.STATE_SOURCE))
		var above_info: Dictionary = _query_fluid_neighbor(
			pos + Vector2i(0, 1), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
		)
		var same_above: bool = String(above_info.get("type", "air")) == fluid_type
		var my_h: float = FluidSimulator.compute_fill_height(state, max_spread, same_above)

		var left_info: Dictionary = _query_fluid_neighbor(
			pos + Vector2i(-1, 0), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
		)
		var right_info: Dictionary = _query_fluid_neighbor(
			pos + Vector2i(1, 0), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
		)
		var below_info: Dictionary = _query_fluid_neighbor(
			pos + Vector2i(0, -1), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
		)

		var left_type: String = String(left_info.get("type", "air"))
		var right_type: String = String(right_info.get("type", "air"))
		var below_type: String = String(below_info.get("type", "air"))

		var h_left: float = my_h
		var h_right: float = my_h
		var is_falling: bool = same_above or FluidSimulator.is_falling_state(state)

		if is_falling:
			h_left = 1.0
			h_right = 1.0
		else:
			if left_type == fluid_type:
				var la_info: Dictionary = _query_fluid_neighbor(
					pos + Vector2i(-1, 1), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
				)
				var la_same: bool = String(la_info.get("type", "air")) == fluid_type
				var left_h: float = FluidSimulator.compute_fill_height(int(left_info.get("state", 0)), max_spread, la_same)
				h_left = maxf(my_h, left_h)
			if right_type == fluid_type:
				var ra_info: Dictionary = _query_fluid_neighbor(
					pos + Vector2i(1, 1), world_x_start, x_end, fg_blocks, fluid_states, ext_fg_blocks, ext_fluid_states, neighbor_info_fn
				)
				var ra_same: bool = String(ra_info.get("type", "air")) == fluid_type
				var right_h: float = FluidSimulator.compute_fill_height(int(right_info.get("state", 0)), max_spread, ra_same)
				h_right = maxf(my_h, right_h)

		var flow_dir_x: float = 0.0
		if not is_falling:
			if h_left > h_right + 0.01:
				flow_dir_x = 1.0
			elif h_right > h_left + 0.01:
				flow_dir_x = -1.0
		var flow_uv2 := Vector2(flow_dir_x, 1.0 if is_falling else 0.0)
		var col := Color(base_col.r, base_col.g, base_col.b, my_h)

		var lx: float = float(pos.x - world_x_start)
		var ly: float = float(pos.y)
		var x0: float = lx - 0.5
		var x1: float = lx + 0.5
		var y0: float = ly - 0.5
		var y1_l: float = y0 + h_left
		var y1_r: float = y0 + h_right
		var z0: float = -0.49
		var z1: float = 0.49

		# +Z front face (always visible in 2.5D view)
		_append_quad(
			verts, normals, uvs, colors, indices,
			Vector3(x0, y1_l, z1), Vector3(x1, y1_r, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
			Vector3(0.0, 0.0, 1.0), col
		)
		_append_quad_uv2(uv2s, flow_uv2)

		# +Y top face (sloped along X)
		if not same_above:
			var tangent_x := Vector3(1.0, y1_r - y1_l, 0.0)
			var top_normal: Vector3 = Vector3(0.0, 0.0, 1.0).cross(tangent_x).normalized()
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1_l, z0), Vector3(x1, y1_r, z0), Vector3(x1, y1_r, z1), Vector3(x0, y1_l, z1),
				top_normal, col
			)
			_append_quad_uv2(uv2s, flow_uv2)

		# -Y bottom face
		var below_solid: bool = below_type != "air" and not _is_fluid_id(below_type, block_palette)
		if pos.y > 0 and below_type != fluid_type and not below_solid:
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
				Vector3(0.0, -1.0, 0.0), col
			)
			_append_quad_uv2(uv2s, flow_uv2)

		# +X right face
		var right_solid: bool = right_type != "air" and not _is_fluid_id(right_type, block_palette)
		if right_type != fluid_type and not right_solid:
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1_r, z1), Vector3(x1, y1_r, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
				Vector3(1.0, 0.0, 0.0), col
			)
			_append_quad_uv2(uv2s, flow_uv2)

		# -X left face
		var left_solid: bool = left_type != "air" and not _is_fluid_id(left_type, block_palette)
		if left_type != fluid_type and not left_solid:
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1_l, z0), Vector3(x0, y1_l, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0),
				Vector3(-1.0, 0.0, 0.0), col
			)
			_append_quad_uv2(uv2s, flow_uv2)

	if verts.is_empty():
		return []

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _is_tree_canopy_neighbor_solid(
	local_pos: Vector3i,
	ext_leaves: Dictionary,
	root_pos: Vector2i,
	is_fg_solid_fn: Callable
) -> bool:
	if local_pos.z != 0:
		return ext_leaves.has(local_pos)
	if is_fg_solid_fn.is_valid():
		return bool(is_fg_solid_fn.call(root_pos + Vector2i(local_pos.x, local_pos.y)))
	return false


## Builds a face-culled ArrayMesh surface array for a VoxelTree's protruding Z != 0 canopy blocks.
static func build_tree_canopy_mesh_arrays(
	ext_leaves: Dictionary,
	root_pos: Vector2i,
	block_palette: Dictionary,
	is_fg_solid_fn: Callable = Callable()
) -> Array:
	if ext_leaves.is_empty():
		return []

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var col: Color = _resolve_palette_color(block_palette, "leaves")

	for pos_var: Variant in ext_leaves.keys():
		var off: Vector3i = pos_var as Vector3i
		var lx: float = float(off.x)
		var ly: float = float(off.y)
		var lz: float = float(off.z)

		var x0: float = lx - 0.5
		var x1: float = lx + 0.5
		var y0: float = ly - 0.5
		var y1: float = ly + 0.5
		var z0: float = lz - 0.5
		var z1: float = lz + 0.5

		# +Z front face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(0, 0, 1), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
				Vector3(0.0, 0.0, 1.0), col
			)

		# -Z back face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(0, 0, -1), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z0),
				Vector3(0.0, 0.0, -1.0), col
			)

		# +Y top face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(0, 1, 0), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
				Vector3(0.0, 1.0, 0.0), col
			)

		# -Y bottom face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(0, -1, 0), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
				Vector3(0.0, -1.0, 0.0), col
			)

		# +X right face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(1, 0, 0), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
				Vector3(1.0, 0.0, 0.0), col
			)

		# -X left face
		if not _is_tree_canopy_neighbor_solid(off + Vector3i(-1, 0, 0), ext_leaves, root_pos, is_fg_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0),
				Vector3(-1.0, 0.0, 0.0), col
			)

	if verts.is_empty():
		return []

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


static func _is_in_cave_footprint(x: int, y: int, cave_cells: Dictionary) -> bool:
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


## Builds a front-to-back sorted, face-culled ArrayMesh surface array for a chunk's background layers (Z <= -1).
static func build_bg_mesh_arrays(
	bg_blocks: Dictionary,
	surface_heights: PackedInt32Array,
	bg_layer_heights_halo1: Array[PackedInt32Array],
	cave_cells: Dictionary,
	world_x_start: int,
	chunk_width: int,
	block_palette: Dictionary
) -> Array:
	if bg_blocks.is_empty():
		return []

	var bg_layer_tops: Dictionary = {}
	var keys_arr: Array = bg_blocks.keys()
	for key_var: Variant in keys_arr:
		var k: Vector3i = key_var
		var col_key := Vector2i(k.x, k.z)
		if k.y > int(bg_layer_tops.get(col_key, -1)):
			bg_layer_tops[col_key] = k.y

	# Sort front-to-back (smaller Z layer first) for Early-Z rejection on integrated GPUs
	keys_arr.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return a.z < b.z
	)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var x_end: int = world_x_start + chunk_width - 1
	var max_sh_idx: int = maxi(0, surface_heights.size() - 1)

	for key_var: Variant in keys_arr:
		var k: Vector3i = key_var
		var btype: String = String(bg_blocks[k])
		var col: Color = _resolve_palette_color(block_palette, btype)
		var layer: int = k.z

		var local_x: int = clampi(k.x - world_x_start, 0, max_sh_idx)
		var fg_top: int = surface_heights[local_x] if not surface_heights.is_empty() else k.y
		var col_top: int = int(bg_layer_tops.get(Vector2i(k.x, layer), k.y))
		var depth_below_fg: float = maxf(0.0, float(fg_top - k.y))
		var depth_below_layer: float = maxf(0.0, float(col_top - k.y))
		var effective_depth: float = minf(depth_below_fg, depth_below_layer)
		if btype == "wood" or btype == "leaves":
			effective_depth = 0.0
		elif layer <= 3 and _is_in_cave_footprint(k.x, k.y, cave_cells):
			effective_depth = maxf(effective_depth, depth_below_fg)
		var raw_depth_norm: float = clampf(effective_depth / 10.0, 0.0, 1.0)
		var bedrock_t: float = clampf(1.0 - float(k.y) / 16.0, 0.0, 1.0)
		var uv2_val := Vector2(raw_depth_norm, bedrock_t)

		var lx: float = float(k.x - world_x_start)
		var ly: float = float(k.y)
		var lz: float = -float(layer)

		var x0: float = lx - 0.5
		var x1: float = lx + 0.5
		var y0: float = ly - 0.5
		var y1: float = ly + 0.5
		var z0: float = lz - 0.5
		var z1: float = lz + 0.5

		# +Z front face: always keep layer 1 so mining FG reveals solid BG; deeper layers cull when block in front exists
		if layer == 1 or not bg_blocks.has(Vector3i(k.x, k.y, layer - 1)):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z1),
				Vector3(0.0, 0.0, 1.0), col
			)
			_append_quad_uv2(uv2s, uv2_val)

		# +Y top face
		if not bg_blocks.has(Vector3i(k.x, k.y + 1, layer)):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
				Vector3(0.0, 1.0, 0.0), col
			)
			_append_quad_uv2(uv2s, uv2_val)

		# -Y bottom face (needed on shallow layers where caves can expose ceilings, and for tree canopy overhangs)
		if (layer <= 5 or btype == "leaves") and k.y > 0 and not bg_blocks.has(Vector3i(k.x, k.y - 1, layer)):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
				Vector3(0.0, -1.0, 0.0), col
			)
			_append_quad_uv2(uv2s, uv2_val)

		# +X right face (always emit on shallow chunk seams so cross-border caves never leak sky)
		var emit_right: bool = false
		if k.x < x_end:
			emit_right = not bg_blocks.has(Vector3i(k.x + 1, k.y, layer))
		elif layer <= 5 or btype == "wood" or btype == "leaves":
			emit_right = true
		elif layer - 1 < bg_layer_heights_halo1.size():
			var l_heights: PackedInt32Array = bg_layer_heights_halo1[layer - 1]
			if l_heights.size() >= chunk_width + 2:
				emit_right = k.y > l_heights[chunk_width + 1]
		if emit_right:
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
				Vector3(1.0, 0.0, 0.0), col
			)
			_append_quad_uv2(uv2s, uv2_val)

		# -X left face (always emit on shallow chunk seams so cross-border caves never leak sky)
		var emit_left: bool = false
		if k.x > world_x_start:
			emit_left = not bg_blocks.has(Vector3i(k.x - 1, k.y, layer))
		elif layer <= 5 or btype == "wood" or btype == "leaves":
			emit_left = true
		elif layer - 1 < bg_layer_heights_halo1.size():
			var l_heights: PackedInt32Array = bg_layer_heights_halo1[layer - 1]
			if l_heights.size() >= chunk_width + 2:
				emit_left = k.y > l_heights[0]
		if emit_left:
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3(x0, y0, z0),
				Vector3(-1.0, 0.0, 0.0), col
			)
			_append_quad_uv2(uv2s, uv2_val)

	if verts.is_empty():
		return []

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
