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


static func _is_fg_neighbor_solid(
	npos: Vector2i,
	x_start: int,
	x_end: int,
	fg_blocks: Dictionary,
	hidden_cells: Dictionary,
	ext_solid_lookup: Dictionary,
	neighbor_solid_fn: Callable
) -> bool:
	if npos.x >= x_start and npos.x <= x_end:
		return fg_blocks.has(npos) and not hidden_cells.has(npos)
	if not ext_solid_lookup.is_empty():
		return ext_solid_lookup.has(npos)
	if neighbor_solid_fn.is_valid():
		return bool(neighbor_solid_fn.call(npos))
	return false


## Builds a face-culled ArrayMesh surface array for a chunk's foreground blocks (Z = 0, skipping hidden back -Z faces).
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
		if not _is_fg_neighbor_solid(pos + Vector2i(0, 1), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
				Vector3(0.0, 1.0, 0.0), col
			)

		# -Y bottom face (skip bottom bedrock underside at y == 0)
		if pos.y > 0 and not _is_fg_neighbor_solid(pos + Vector2i(0, -1), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0),
				Vector3(0.0, -1.0, 0.0), col
			)

		# +X right face
		if not _is_fg_neighbor_solid(pos + Vector2i(1, 0), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn):
			_append_quad(
				verts, normals, uvs, colors, indices,
				Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1),
				Vector3(1.0, 0.0, 0.0), col
			)

		# -X left face
		if not _is_fg_neighbor_solid(pos + Vector2i(-1, 0), world_x_start, x_end, fg_blocks, hidden_cells, ext_solid_lookup, neighbor_solid_fn):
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
		if layer <= 3 and _is_in_cave_footprint(k.x, k.y, cave_cells):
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

		# -Y bottom face (needed on shallow layers where caves can expose ceilings)
		if layer <= 5 and k.y > 0 and not bg_blocks.has(Vector3i(k.x, k.y - 1, layer)):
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
		elif layer <= 5:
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
		elif layer <= 5:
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
