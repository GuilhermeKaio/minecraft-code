class_name CaveGenerator
extends RefCounted
## Carves 3D noise spaghetti tunnels and chambers with walkable clearance and solid receding walls.

const DEFAULT_CAVE_CONFIG_PATH: String = "res://resources/caves/default_caves.tres"


## Loads the default CaveConfig resource or creates a built-in fallback.
static func load_default_config() -> CaveConfig:
	if ResourceLoader.exists(DEFAULT_CAVE_CONFIG_PATH):
		var loaded := load(DEFAULT_CAVE_CONFIG_PATH) as CaveConfig
		if loaded != null:
			return loaded
	return CaveConfig.new()


static func _is_cave_at_3d(
	x: int,
	y: int,
	z_layer: int,
	cfg: CaveConfig,
	tunnel_noise: FastNoiseLite,
	chamber_noise: FastNoiseLite
) -> bool:
	var sx: float = float(x)
	var sy: float = float(y) * cfg.vertical_stretch
	var sz: float = -float(z_layer) * cfg.z_scale

	if cfg.tunnel_threshold > 0.0:
		if absf(tunnel_noise.get_noise_3d(sx, sy, sz)) < cfg.tunnel_threshold:
			return true

	if cfg.enable_chambers and chamber_noise != null:
		var c_norm: float = clampf((chamber_noise.get_noise_3d(sx, sy, sz) + 0.80) / 1.60, 0.0, 1.0)
		if c_norm > cfg.chamber_threshold:
			return true

	return false


## Carves underground caves in Z = 0 and up to `carve_bg_layers` behind it, ensuring >= 2-block height and solid backing.
static func carve_caves(
	fg_blocks: Dictionary,
	bg_blocks: Dictionary,
	surface_heights: PackedInt32Array,
	bg_layer_heights: Array[PackedInt32Array],
	cfg: CaveConfig,
	world_seed: int,
	world_width: int,
	world_height: int,
	bg_layer_count: int
) -> Dictionary:
	var cave_cfg: CaveConfig = cfg if cfg != null else CaveConfig.new()
	var tunnel_noise: FastNoiseLite = cave_cfg.create_tunnel_noise(world_seed)
	var chamber_noise: FastNoiseLite = cave_cfg.create_chamber_noise(world_seed)

	# Stage A: Sample 3D noise at Z = 0 across eligible stone cells below the protective surface roof.
	var carved_fg: Dictionary = {}
	var eligible_stone_count: int = 0
	for x: int in range(2, world_width - 2):
		var sy: int = surface_heights[x]
		var max_cave_y: int = mini(world_height - 3, sy - cave_cfg.min_surface_cover)
		if max_cave_y < cave_cfg.min_y:
			continue
		for y: int in range(cave_cfg.min_y, max_cave_y + 1):
			var pos := Vector2i(x, y)
			if fg_blocks.get(pos, "") != "stone":
				continue
			eligible_stone_count += 1
			if _is_cave_at_3d(x, y, 0, cave_cfg, tunnel_noise, chamber_noise):
				carved_fg[pos] = true

	# Stage B: Enforce walkable >= 2-block vertical clearance (remove or expand 1-block slits).
	var sorted_cells: Array = carved_fg.keys()
	sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	for pos: Vector2i in sorted_cells:
		if not carved_fg.has(pos):
			continue
		var up := pos + Vector2i(0, 1)
		var down := pos + Vector2i(0, -1)
		if carved_fg.has(up) or carved_fg.has(down):
			continue
		var max_y_col: int = mini(world_height - 3, surface_heights[pos.x] - cave_cfg.min_surface_cover)
		if down.y >= cave_cfg.min_y and fg_blocks.get(down, "") == "stone":
			carved_fg[down] = true
		elif up.y <= max_y_col and fg_blocks.get(up, "") == "stone":
			carved_fg[up] = true
		else:
			carved_fg.erase(pos)

	# Stage C: Prune tiny isolated pockets smaller than min_pocket_size.
	if cave_cfg.min_pocket_size > 1 and not carved_fg.is_empty():
		var visited: Dictionary = {}
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for start_pos: Vector2i in carved_fg.keys():
			if visited.has(start_pos):
				continue
			var component: Array[Vector2i] = []
			var queue: Array[Vector2i] = [start_pos]
			visited[start_pos] = true
			var head: int = 0
			while head < queue.size():
				var cur: Vector2i = queue[head]
				head += 1
				component.append(cur)
				for dir: Vector2i in dirs:
					var nxt: Vector2i = cur + dir
					if carved_fg.has(nxt) and not visited.has(nxt):
						visited[nxt] = true
						queue.append(nxt)
			if component.size() < cave_cfg.min_pocket_size:
				for cpos: Vector2i in component:
					carved_fg.erase(cpos)

	for pos: Vector2i in carved_fg.keys():
		fg_blocks.erase(pos)

	# Stage D: 3D receding depth carving (Z = -1 .. -effective_carve_bg) + solid backing wall.
	var effective_carve_bg: int = mini(cave_cfg.carve_bg_layers, maxi(0, bg_layer_count - 1))
	var back_layer: int = effective_carve_bg + 1
	var bg_carved_count: int = 0

	if not carved_fg.is_empty() and bg_layer_count >= 1:
		var cave_footprint: Dictionary = {}
		var footprint_dirs: Array[Vector2i] = [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
		]
		for pos: Vector2i in carved_fg.keys():
			for d: Vector2i in footprint_dirs:
				var np: Vector2i = pos + d
				if np.x >= 1 and np.x <= world_width - 2 and np.y >= 0 and np.y <= world_height - 2:
					cave_footprint[np] = true

		var carved_prev_layer: Dictionary = carved_fg
		for layer: int in range(1, effective_carve_bg + 1):
			var l_heights: PackedInt32Array = bg_layer_heights[layer - 1]
			var carved_this_layer: Dictionary = {}

			for pos: Vector2i in carved_prev_layer.keys():
				var max_bg_y: int = l_heights[pos.x] - cave_cfg.min_surface_cover
				if pos.y >= cave_cfg.min_y and pos.y <= max_bg_y and _is_cave_at_3d(
					pos.x, pos.y, layer, cave_cfg, tunnel_noise, chamber_noise
				):
					bg_blocks.erase(Vector3i(pos.x, pos.y, layer))
					carved_this_layer[pos] = true
					bg_carved_count += 1

			# Seal alcove walls and any skipped shell blocks along the cave footprint at this layer.
			for npos: Vector2i in cave_footprint.keys():
				if carved_this_layer.has(npos):
					continue
				if npos.y <= l_heights[npos.x]:
					var bkey := Vector3i(npos.x, npos.y, layer)
					if not bg_blocks.has(bkey):
						bg_blocks[bkey] = "bedrock" if npos.y == 0 else "stone"

			carved_prev_layer = carved_this_layer

		# Guarantee a solid backing wall at Z = -back_layer so blue sky never leaks through caves.
		if back_layer <= bg_layer_count:
			for fpos: Vector2i in cave_footprint.keys():
				var max_seal_y: int = mini(surface_heights[fpos.x] - 1, world_height - 2)
				if fpos.y >= 0 and fpos.y <= max_seal_y:
					var back_key := Vector3i(fpos.x, fpos.y, back_layer)
					if not bg_blocks.has(back_key):
						bg_blocks[back_key] = "bedrock" if fpos.y == 0 else "stone"

	return {
		"carved_fg_cells": carved_fg,
		"fg_carved_count": carved_fg.size(),
		"bg_carved_count": bg_carved_count,
		"eligible_stone_count": eligible_stone_count,
	}


static func _is_cave_at_3d_params(
	x: int,
	y: int,
	z_layer: int,
	tunnel_threshold: float,
	vertical_stretch: float,
	z_scale: float,
	enable_chambers: bool,
	chamber_threshold: float,
	tunnel_noise: FastNoiseLite,
	chamber_noise: FastNoiseLite
) -> bool:
	var sx: float = float(x)
	var sy: float = float(y) * vertical_stretch
	var sz: float = -float(z_layer) * z_scale

	if tunnel_threshold > 0.0:
		if absf(tunnel_noise.get_noise_3d(sx, sy, sz)) < tunnel_threshold:
			return true

	if enable_chambers and chamber_noise != null:
		var c_norm: float = clampf((chamber_noise.get_noise_3d(sx, sy, sz) + 0.80) / 1.60, 0.0, 1.0)
		if c_norm > chamber_threshold:
			return true

	return false


## Carves seamless 3D caves for one chunk using an extended horizontal halo (thread-safe).
static func carve_chunk_caves(
	ext_fg_blocks: Dictionary,
	chunk_bg_blocks: Dictionary,
	ext_surface_heights: PackedInt32Array,
	bg_layer_heights_halo1: Array[PackedInt32Array],
	ctx: Dictionary,
	x_start: int,
	x_end: int,
	ext_x0: int,
	ext_x1: int
) -> Dictionary:
	var cave_params: Dictionary = ctx.get("cave_params", {})
	if cave_params.is_empty():
		return {
			"ext_carved_fg": {},
			"chunk_carved_fg": {},
			"fg_carved_count": 0,
			"bg_carved_count": 0,
			"eligible_stone_count": 0,
		}

	var world_height: int = int(ctx["world_height"])
	var bg_layer_count: int = int(ctx["bg_layer_count"])
	var tunnel_noise: FastNoiseLite = TerrainGenerator.build_noise_from_params(cave_params["tunnel_noise_params"])
	var chamber_noise: FastNoiseLite = TerrainGenerator.build_noise_from_params(cave_params["chamber_noise_params"])

	var tunnel_threshold: float = float(cave_params["tunnel_threshold"])
	var vertical_stretch: float = float(cave_params["vertical_stretch"])
	var z_scale: float = float(cave_params["z_scale"])
	var enable_chambers: bool = bool(cave_params["enable_chambers"])
	var chamber_threshold: float = float(cave_params["chamber_threshold"])
	var min_y: int = int(cave_params["min_y"])
	var min_surface_cover: int = int(cave_params["min_surface_cover"])
	var carve_bg_layers: int = int(cave_params["carve_bg_layers"])
	var min_pocket_size: int = int(cave_params["min_pocket_size"])

	# Stage A: Sample 3D noise at Z = 0 across extended stone cells below surface cover.
	var ext_carved_fg: Dictionary = {}
	var eligible_stone_count: int = 0
	for x: int in range(ext_x0, ext_x1 + 1):
		var sy: int = ext_surface_heights[x - ext_x0]
		var max_cave_y: int = mini(world_height - 3, sy - min_surface_cover)
		if max_cave_y < min_y:
			continue
		var in_chunk: bool = x >= x_start and x <= x_end
		for y: int in range(min_y, max_cave_y + 1):
			var pos := Vector2i(x, y)
			if ext_fg_blocks.get(pos, "") != "stone":
				continue
			if in_chunk:
				eligible_stone_count += 1
			if _is_cave_at_3d_params(
				x, y, 0,
				tunnel_threshold, vertical_stretch, z_scale, enable_chambers, chamber_threshold,
				tunnel_noise, chamber_noise
			):
				ext_carved_fg[pos] = true

	# Stage B: Enforce walkable >= 2-block vertical clearance across extended columns.
	var sorted_cells: Array = ext_carved_fg.keys()
	sorted_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.x != b.x:
			return a.x < b.x
		return a.y < b.y
	)
	for pos: Vector2i in sorted_cells:
		if not ext_carved_fg.has(pos):
			continue
		var up := pos + Vector2i(0, 1)
		var down := pos + Vector2i(0, -1)
		if ext_carved_fg.has(up) or ext_carved_fg.has(down):
			continue
		var max_y_col: int = mini(world_height - 3, ext_surface_heights[pos.x - ext_x0] - min_surface_cover)
		if down.y >= min_y and ext_fg_blocks.get(down, "") == "stone":
			ext_carved_fg[down] = true
		elif up.y <= max_y_col and ext_fg_blocks.get(up, "") == "stone":
			ext_carved_fg[up] = true
		else:
			ext_carved_fg.erase(pos)

	# Stage C: Prune isolated pockets smaller than min_pocket_size unless touching outer halo edge.
	if min_pocket_size > 1 and not ext_carved_fg.is_empty():
		var visited: Dictionary = {}
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for start_pos: Vector2i in ext_carved_fg.keys():
			if visited.has(start_pos):
				continue
			var component: Array[Vector2i] = []
			var queue: Array[Vector2i] = [start_pos]
			visited[start_pos] = true
			var touches_halo_edge: bool = false
			var head: int = 0
			while head < queue.size():
				var cur: Vector2i = queue[head]
				head += 1
				if cur.x == ext_x0 or cur.x == ext_x1:
					touches_halo_edge = true
				component.append(cur)
				for dir: Vector2i in dirs:
					var nxt: Vector2i = cur + dir
					if ext_carved_fg.has(nxt) and not visited.has(nxt):
						visited[nxt] = true
						queue.append(nxt)
			if not touches_halo_edge and component.size() < min_pocket_size:
				for cpos: Vector2i in component:
					ext_carved_fg.erase(cpos)

	for pos: Vector2i in ext_carved_fg.keys():
		ext_fg_blocks.erase(pos)

	var chunk_carved_fg: Dictionary = {}
	for pos: Vector2i in ext_carved_fg.keys():
		if pos.x >= x_start and pos.x <= x_end:
			chunk_carved_fg[pos] = true

	# Stage D: 3D receding depth carving (Z = -1 .. -effective_carve_bg) + solid backing wall for [x_start .. x_end].
	var effective_carve_bg: int = mini(carve_bg_layers, maxi(0, bg_layer_count - 1))
	var back_layer: int = effective_carve_bg + 1
	var bg_carved_count: int = 0

	if not ext_carved_fg.is_empty() and bg_layer_count >= 1:
		var cave_footprint: Dictionary = {}
		var footprint_dirs: Array[Vector2i] = [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)
		]
		for pos: Vector2i in ext_carved_fg.keys():
			for d: Vector2i in footprint_dirs:
				var np: Vector2i = pos + d
				if np.x >= x_start and np.x <= x_end and np.y >= 0 and np.y <= world_height - 2:
					cave_footprint[np] = true

		if not cave_footprint.is_empty():
			var carved_prev_layer: Dictionary = chunk_carved_fg
			for layer: int in range(1, effective_carve_bg + 1):
				var l_heights: PackedInt32Array = bg_layer_heights_halo1[layer - 1]
				var carved_this_layer: Dictionary = {}

				for pos: Vector2i in carved_prev_layer.keys():
					var max_bg_y: int = l_heights[pos.x - (x_start - 1)] - min_surface_cover
					if pos.y >= min_y and pos.y <= max_bg_y and _is_cave_at_3d_params(
						pos.x, pos.y, layer,
						tunnel_threshold, vertical_stretch, z_scale, enable_chambers, chamber_threshold,
						tunnel_noise, chamber_noise
					):
						chunk_bg_blocks.erase(Vector3i(pos.x, pos.y, layer))
						carved_this_layer[pos] = true
						bg_carved_count += 1

				for npos: Vector2i in cave_footprint.keys():
					if carved_this_layer.has(npos):
						continue
					if npos.y <= l_heights[npos.x - (x_start - 1)]:
						var bkey := Vector3i(npos.x, npos.y, layer)
						if not chunk_bg_blocks.has(bkey):
							chunk_bg_blocks[bkey] = "bedrock" if npos.y == 0 else "stone"

				carved_prev_layer = carved_this_layer

			if back_layer <= bg_layer_count:
				for fpos: Vector2i in cave_footprint.keys():
					var max_seal_y: int = mini(ext_surface_heights[fpos.x - ext_x0] - 1, world_height - 2)
					if fpos.y >= 0 and fpos.y <= max_seal_y:
						var back_key := Vector3i(fpos.x, fpos.y, back_layer)
						if not chunk_bg_blocks.has(back_key):
							chunk_bg_blocks[back_key] = "bedrock" if fpos.y == 0 else "stone"

	return {
		"ext_carved_fg": ext_carved_fg,
		"chunk_carved_fg": chunk_carved_fg,
		"fg_carved_count": chunk_carved_fg.size(),
		"bg_carved_count": bg_carved_count,
		"eligible_stone_count": eligible_stone_count,
	}
