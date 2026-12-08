class_name TerrainGenerator
extends RefCounted
## Pure procedural voxel terrain generator using FastNoiseLite (fBm), Curve height shaping, and strata bands.


static func _make_aux_noise(seed_value: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	if octaves <= 1:
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	else:
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = octaves
		noise.fractal_lacunarity = 2.0
		noise.fractal_gain = 0.5
	noise.frequency = frequency
	noise.seed = seed_value
	return noise


## Extracts primitive FastNoiseLite parameters on the main thread for safe worker-thread reconstruction.
static func extract_noise_params(noise: FastNoiseLite, seed_val: int, defaults: Dictionary = {}) -> Dictionary:
	if noise == null:
		return {
			"noise_type": int(defaults.get("noise_type", FastNoiseLite.TYPE_SIMPLEX_SMOOTH)),
			"seed": seed_val,
			"frequency": float(defaults.get("frequency", 0.022)),
			"fractal_type": int(defaults.get("fractal_type", FastNoiseLite.FRACTAL_FBM)),
			"fractal_octaves": int(defaults.get("fractal_octaves", 4)),
			"fractal_lacunarity": float(defaults.get("fractal_lacunarity", 2.0)),
			"fractal_gain": float(defaults.get("fractal_gain", 0.5)),
			"fractal_weighted_strength": float(defaults.get("fractal_weighted_strength", 0.0)),
			"cellular_distance_function": int(defaults.get("cellular_distance_function", FastNoiseLite.DISTANCE_EUCLIDEAN)),
			"cellular_return_type": int(defaults.get("cellular_return_type", FastNoiseLite.RETURN_DISTANCE)),
			"cellular_jitter": float(defaults.get("cellular_jitter", 1.0)),
			"domain_warp_enabled": bool(defaults.get("domain_warp_enabled", false)),
			"domain_warp_amplitude": float(defaults.get("domain_warp_amplitude", 30.0)),
			"domain_warp_frequency": float(defaults.get("domain_warp_frequency", 0.05)),
		}
	return {
		"noise_type": int(noise.noise_type),
		"seed": seed_val,
		"frequency": float(noise.frequency),
		"fractal_type": int(noise.fractal_type),
		"fractal_octaves": int(noise.fractal_octaves),
		"fractal_lacunarity": float(noise.fractal_lacunarity),
		"fractal_gain": float(noise.fractal_gain),
		"fractal_weighted_strength": float(noise.fractal_weighted_strength),
		"cellular_distance_function": int(noise.cellular_distance_function),
		"cellular_return_type": int(noise.cellular_return_type),
		"cellular_jitter": float(noise.cellular_jitter),
		"domain_warp_enabled": bool(noise.domain_warp_enabled),
		"domain_warp_amplitude": float(noise.domain_warp_amplitude),
		"domain_warp_frequency": float(noise.domain_warp_frequency),
	}


## Reconstructs an isolated FastNoiseLite instance from plain parameter data (safe inside worker threads).
static func build_noise_from_params(params: Dictionary) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = int(params.get("noise_type", FastNoiseLite.TYPE_SIMPLEX_SMOOTH)) as FastNoiseLite.NoiseType
	noise.seed = int(params.get("seed", 1337))
	noise.frequency = float(params.get("frequency", 0.022))
	noise.fractal_type = int(params.get("fractal_type", FastNoiseLite.FRACTAL_FBM)) as FastNoiseLite.FractalType
	noise.fractal_octaves = int(params.get("fractal_octaves", 4))
	noise.fractal_lacunarity = float(params.get("fractal_lacunarity", 2.0))
	noise.fractal_gain = float(params.get("fractal_gain", 0.5))
	noise.fractal_weighted_strength = float(params.get("fractal_weighted_strength", 0.0))
	noise.cellular_distance_function = int(params.get("cellular_distance_function", FastNoiseLite.DISTANCE_EUCLIDEAN)) as FastNoiseLite.CellularDistanceFunction
	noise.cellular_return_type = int(params.get("cellular_return_type", FastNoiseLite.RETURN_DISTANCE)) as FastNoiseLite.CellularReturnType
	noise.cellular_jitter = float(params.get("cellular_jitter", 1.0))
	noise.domain_warp_enabled = bool(params.get("domain_warp_enabled", false))
	noise.domain_warp_amplitude = float(params.get("domain_warp_amplitude", 30.0))
	noise.domain_warp_frequency = float(params.get("domain_warp_frequency", 0.05))
	return noise


## Bakes a Curve resource into a uniform LUT on the main thread for lock-free worker sampling.
static func bake_curve_lut(curve: Curve, steps: int = 256) -> PackedFloat32Array:
	var lut := PackedFloat32Array()
	if curve == null or steps < 2:
		return lut
	curve.bake()
	lut.resize(steps)
	var denom: float = float(steps - 1)
	for i: int in range(steps):
		lut[i] = clampf(curve.sample_baked(float(i) / denom), 0.0, 1.0)
	return lut


## Samples a baked LUT in [0.0, 1.0], returning `default_val` when the LUT is empty.
static func sample_lut(lut: PackedFloat32Array, t: float, default_val: float = -1.0) -> float:
	var clamped_t: float = clampf(t, 0.0, 1.0)
	if lut.is_empty():
		return clamped_t if default_val < 0.0 else default_val
	if lut.size() == 1:
		return lut[0]
	var scaled: float = clamped_t * float(lut.size() - 1)
	var idx0: int = clampi(int(floor(scaled)), 0, lut.size() - 1)
	var idx1: int = mini(idx0 + 1, lut.size() - 1)
	var frac: float = scaled - float(idx0)
	return lerpf(lut[idx0], lut[idx1], frac)


static func _normalize_noise(raw: float) -> float:
	# Simplex fBm outputs roughly within [-0.85, +0.85]; remap to [0.0, 1.0] for full Curve span.
	return clampf((raw + 0.85) / 1.7, 0.0, 1.0)


static func _normalize_single_octave(raw: float) -> float:
	# 1-octave Simplex spans roughly [-0.65, +0.65]; remap across [0.0, 1.0] for broad dirt variation.
	return clampf(raw * 0.8 + 0.5, 0.0, 1.0)


static func _compute_layer_heights(
	height_noise: FastNoiseLite,
	cfg: TerrainConfig,
	world_width: int,
	world_height: int,
	layer: int
) -> PackedInt32Array:
	var heights := PackedInt32Array()
	heights.resize(world_width)
	var sample_z: float = -float(layer) * cfg.bg_layer_z_stride
	var min_y: int = cfg.min_surface_y + layer * cfg.bg_layer_height_step
	var max_y: int = cfg.max_surface_y + layer * cfg.bg_layer_height_step
	var clamp_max: int = world_height - 4 if layer == 0 else world_height - 2
	for x: int in range(world_width):
		var raw_h: float = height_noise.get_noise_2d(float(x), sample_z)
		var factor_h: float = cfg.sample_height_factor(_normalize_noise(raw_h))
		heights[x] = clampi(roundi(lerpf(float(min_y), float(max_y), factor_h)), 4, clamp_max)
	return heights


static func _compute_dirt_depth(
	x: int,
	layer: int,
	heights: PackedInt32Array,
	dirt_noise: FastNoiseLite,
	cfg: TerrainConfig
) -> int:
	var left_h: int = heights[maxi(0, x - 1)]
	var right_h: int = heights[mini(heights.size() - 1, x + 1)]
	var slope: float = absf(float(right_h - left_h)) * 0.5
	var dirt_t: float = _normalize_single_octave(
		dirt_noise.get_noise_2d(float(x), -float(layer) * cfg.bg_layer_z_stride)
	)
	var surface_y: int = heights[x]
	var min_band_y: int = cfg.min_surface_y + layer * cfg.bg_layer_height_step
	var peak_y: int = cfg.rocky_peak_y + layer * cfg.bg_layer_height_step
	var elev_t: float = clampf(
		inverse_lerp(float(min_band_y), float(maxi(min_band_y + 1, peak_y)), float(surface_y)),
		0.0,
		1.0
	)
	var base_depth: float = lerpf(float(cfg.min_dirt_depth), float(cfg.max_dirt_depth), dirt_t)
	var modulated: float = base_depth + (0.6 - elev_t * 1.4) - slope * cfg.slope_dirt_thinning
	return clampi(roundi(modulated), cfg.min_dirt_depth, cfg.max_dirt_depth)


## Generates deterministic foreground blocks, continuous 3D-slice background layers, surface heights, and safe spawn position.
static func generate(
	config: TerrainConfig,
	seed_value: int,
	world_width: int,
	world_height: int,
	bg_layer_count: int,
	spawn_x: int = -1
) -> Dictionary:
	var cfg: TerrainConfig = config if config != null else TerrainConfig.new()
	var height_noise: FastNoiseLite = cfg.create_height_noise(seed_value)
	var dirt_noise: FastNoiseLite = _make_aux_noise(seed_value + 37, cfg.dirt_depth_frequency, 1)
	var bedrock_noise: FastNoiseLite = _make_aux_noise(seed_value + 73, 0.35, 1)

	var fg_blocks: Dictionary = {}
	var bg_blocks: Dictionary = {}

	# 1. Foreground heightmap (Z = 0)
	var surface_heights: PackedInt32Array = _compute_layer_heights(height_noise, cfg, world_width, world_height, 0)

	# 2. Continuous 3D-slice background depth layers (Z = -1 .. -bg_layer_count) with occlusion culling
	var bg_layer_heights: Array[PackedInt32Array] = []
	var prev_tops: PackedInt32Array = surface_heights
	for layer: int in range(1, bg_layer_count + 1):
		var layer_heights: PackedInt32Array = _compute_layer_heights(height_noise, cfg, world_width, world_height, layer)
		bg_layer_heights.append(layer_heights)
		for x: int in range(world_width):
			var bg_top: int = layer_heights[x]
			var y_start: int = 0
			if layer >= 2:
				var shell_depth: int = 3 if layer == 2 else 2
				var min_prev_neighbor: int = mini(
					prev_tops[x],
					mini(prev_tops[maxi(0, x - 1)], prev_tops[mini(world_width - 1, x + 1)])
				)
				y_start = maxi(0, mini(bg_top - shell_depth, min_prev_neighbor - 1))
			var bg_dirt_depth: int = _compute_dirt_depth(x, layer, layer_heights, dirt_noise, cfg)
			var is_rocky_bg: bool = bg_top >= cfg.rocky_peak_y + layer * cfg.bg_layer_height_step
			for y: int in range(y_start, bg_top + 1):
				var bg_type: String = "stone"
				if y == 0:
					bg_type = "bedrock"
				elif is_rocky_bg:
					bg_type = "stone"
				elif y == bg_top:
					bg_type = "grass"
				elif y >= bg_top - bg_dirt_depth:
					bg_type = "dirt"
				bg_blocks[Vector3i(x, y, layer)] = bg_type
		prev_tops = layer_heights

	# 3. Foreground bedrock frame (bottom floor and side walls)
	for x: int in range(world_width):
		fg_blocks[Vector2i(x, 0)] = "bedrock"
	for y: int in range(world_height):
		fg_blocks[Vector2i(0, y)] = "bedrock"
		fg_blocks[Vector2i(world_width - 1, y)] = "bedrock"

	# 4. Foreground columns (Z = 0)
	for x: int in range(1, world_width - 1):
		var surface_y: int = surface_heights[x]
		var dirt_depth: int = _compute_dirt_depth(x, 0, surface_heights, dirt_noise, cfg)
		var is_rocky_peak: bool = surface_y >= cfg.rocky_peak_y

		for y: int in range(1, surface_y + 1):
			var btype: String = "stone"
			if y < cfg.bedrock_layers and bedrock_noise.get_noise_2d(float(x), float(y)) > 0.15:
				btype = "bedrock"
			elif is_rocky_peak:
				btype = "stone"
			elif y == surface_y:
				btype = "grass"
			elif y >= surface_y - dirt_depth:
				btype = "dirt"
			else:
				btype = "stone"

			fg_blocks[Vector2i(x, y)] = btype

	# 5. Dynamic spawn on real surface, keeping 2 air blocks free for the 2-block-tall miner
	var resolved_spawn_x: int = int(world_width * 0.5) if spawn_x < 0 else clampi(spawn_x, 2, world_width - 3)
	var resolved_spawn_y: int = clampi(surface_heights[resolved_spawn_x] + 1, 2, world_height - 2)
	fg_blocks.erase(Vector2i(resolved_spawn_x, resolved_spawn_y))
	fg_blocks.erase(Vector2i(resolved_spawn_x, resolved_spawn_y + 1))

	# 5.5. 3D noise procedural caves (carved BEFORE ores, with 3D depth layers & solid backing)
	var carved_fg_cells: Dictionary = {}
	var cave_wall_bonus: float = 0.0
	var cave_stats: Dictionary = {}
	if cfg.enable_caves:
		var cave_cfg: CaveConfig = cfg.get_effective_cave_config()
		var cave_res: Dictionary = CaveGenerator.carve_caves(
			fg_blocks,
			bg_blocks,
			surface_heights,
			bg_layer_heights,
			cave_cfg,
			seed_value,
			world_width,
			world_height,
			bg_layer_count
		)
		carved_fg_cells = cave_res.get("carved_fg_cells", {})
		cave_wall_bonus = cave_cfg.cave_wall_ore_bonus
		cave_stats = {
			"fg_carved_count": int(cave_res.get("fg_carved_count", 0)),
			"bg_carved_count": int(cave_res.get("bg_carved_count", 0)),
			"eligible_stone_count": int(cave_res.get("eligible_stone_count", 0)),
		}

	# 6. Procedural ore veins by 2D density map + depth curve + deterministic keys + cave-wall bonus
	var item_keys: Dictionary = {}
	var ore_counts: Dictionary = {}
	var vein_counts: Dictionary = {}
	if cfg.enable_ore_bands:
		var ore_result: Dictionary = OreDensityGenerator.populate_ores(
			fg_blocks,
			surface_heights,
			cfg.get_effective_ore_rules(),
			seed_value,
			world_width,
			world_height,
			{},
			carved_fg_cells,
			cave_wall_bonus
		)
		item_keys = ore_result.get("item_keys", {})
		ore_counts = ore_result.get("ore_counts", {})
		vein_counts = ore_result.get("vein_counts", {})

	# 6.5. Procedural underground cave fluids (deep lava lakes & mid-depth water pools)
	var fluid_states: Dictionary = {}
	if cfg.enable_fluids and not carved_fg_cells.is_empty():
		_populate_cave_fluids(
			fg_blocks,
			fluid_states,
			carved_fg_cells,
			1,
			world_width - 2,
			seed_value,
			resolved_spawn_x,
			cfg.lava_lake_max_y,
			cfg.water_pool_min_y,
			cfg.water_pool_max_y,
			cfg.water_pool_chance,
			cfg.fluid_spawn_clear_radius
		)

	# 7. Surface 3D Oak trees (Z = 0 interactive + Z <= -5 decorative background)
	var tree_roots: Array[Vector2i] = []
	var oak_tmpl: Dictionary = VoxelTree.get_oak_template()
	if cfg.enable_trees:
		var t_cell_w: int = maxi(6, cfg.tree_cell_width)
		var min_cell: int = floori(2.0 / float(t_cell_w)) - 1
		var max_cell: int = floori(float(world_width - 3) / float(t_cell_w)) + 1
		for cell_id: int in range(min_cell, max_cell + 1):
			var tx: int = VoxelTree.get_cell_candidate_x(seed_value, cell_id, t_cell_w, 419)
			if tx < 3 or tx > world_width - 4:
				continue
			if VoxelTree.hash_float01(seed_value, cell_id, 991) > cfg.tree_spawn_chance:
				continue
			if absi(tx - resolved_spawn_x) <= cfg.tree_spawn_clear_radius:
				continue
			var sy: int = surface_heights[tx]
			if sy >= cfg.rocky_peak_y or sy > world_height - VoxelTree.TREE_CLEAR_HEIGHT - 1:
				continue
			if fg_blocks.get(Vector2i(tx, sy), "") != "grass":
				continue
			if absi(sy - surface_heights[tx - 1]) > 2 or absi(sy - surface_heights[tx + 1]) > 2:
				continue
			var root_pos := Vector2i(tx, sy)
			_place_oak_fg_blocks(fg_blocks, root_pos, oak_tmpl)
			tree_roots.append(root_pos)

	if cfg.enable_bg_trees and bg_layer_count >= cfg.bg_tree_min_layer:
		var bg_cell_w: int = maxi(6, cfg.bg_tree_cell_width)
		var layer_step: int = maxi(1, cfg.bg_tree_layer_step)
		var all_bg_voxels: Array[Dictionary] = oak_tmpl["all_bg_voxels"]
		for layer: int in range(cfg.bg_tree_min_layer, bg_layer_count - 1, layer_step):
			var min_bg_cell: int = floori(2.0 / float(bg_cell_w)) - 1
			var max_bg_cell: int = floori(float(world_width - 3) / float(bg_cell_w)) + 1
			for cell_id: int in range(min_bg_cell, max_bg_cell + 1):
				var tx: int = VoxelTree.get_cell_candidate_x(seed_value, cell_id, bg_cell_w, 1300 + layer * 31)
				if tx < 3 or tx > world_width - 4:
					continue
				if VoxelTree.hash_float01(seed_value, cell_id, 2700 + layer * 47) > cfg.bg_tree_spawn_chance:
					continue
				var bg_top: int = bg_layer_heights[layer - 1][tx]
				if bg_top >= cfg.rocky_peak_y + layer * cfg.bg_layer_height_step or bg_top > world_height - VoxelTree.TREE_CLEAR_HEIGHT - 1:
					continue
				if absi(bg_top - bg_layer_heights[layer - 1][tx - 1]) > 2 or absi(bg_top - bg_layer_heights[layer - 1][tx + 1]) > 2:
					continue
				var prev_top: int = bg_layer_heights[layer - 2][tx] if layer >= 2 else surface_heights[tx]
				if bg_top + 4 < prev_top:
					continue
				for vox: Dictionary in all_bg_voxels:
					var off: Vector3i = vox["offset"] as Vector3i
					var wx: int = tx + off.x
					var wy: int = bg_top + off.y
					var vz_layer: int = layer - off.z
					if wx >= 0 and wx < world_width and wy > 0 and wy < world_height and vz_layer >= 1 and vz_layer <= bg_layer_count:
						var key := Vector3i(wx, wy, vz_layer)
						if not bg_blocks.has(key):
							bg_blocks[key] = vox["type"]

	return {
		"seed": seed_value,
		"surface_heights": surface_heights,
		"fg_blocks": fg_blocks,
		"fluid_states": fluid_states,
		"bg_blocks": bg_blocks,
		"spawn_pos": Vector2i(resolved_spawn_x, resolved_spawn_y),
		"item_keys": item_keys,
		"ore_counts": ore_counts,
		"vein_counts": vein_counts,
		"cave_cells": carved_fg_cells,
		"cave_stats": cave_stats,
		"tree_roots": tree_roots,
	}


static func _place_oak_fg_blocks(fg_blocks: Dictionary, root_pos: Vector2i, oak_tmpl: Dictionary) -> void:
	var trunk_offsets: Array[Vector2i] = oak_tmpl["trunk_offsets"]
	for t_off: Vector2i in trunk_offsets:
		fg_blocks[root_pos + t_off] = "wood"
	var leaf_offsets: Array[Vector2i] = oak_tmpl["fg_leaf_offsets"]
	for l_off: Vector2i in leaf_offsets:
		var lpos: Vector2i = root_pos + l_off
		if not fg_blocks.has(lpos):
			fg_blocks[lpos] = "leaves"


## Builds an immutable, plain-data snapshot of all configs and baked curves for safe WorkerThreadPool chunk generation.
static func build_thread_safe_context(
	config: TerrainConfig,
	seed_value: int,
	world_height: int,
	bg_layer_count: int,
	stream_cfg: ChunkStreamConfig,
	collected_keys: Dictionary = {},
	generation_id: int = 0,
	block_palette: Dictionary = {},
	spawn_x: int = 0,
	felled_tree_ids: Dictionary = {}
) -> Dictionary:
	var cfg: TerrainConfig = config if config != null else TerrainConfig.new()
	var scfg: ChunkStreamConfig = stream_cfg if stream_cfg != null else ChunkStreamConfig.new()
	var cave_cfg: CaveConfig = cfg.get_effective_cave_config()
	var raw_rules: Array[OreDensityRule] = cfg.get_effective_ore_rules()

	var sorted_rules: Array[OreDensityRule] = []
	for r: OreDensityRule in raw_rules:
		if r != null:
			sorted_rules.append(r)
	sorted_rules.sort_custom(func(a: OreDensityRule, b: OreDensityRule) -> bool:
		if a.priority != b.priority:
			return a.priority > b.priority
		return a.block_id < b.block_id
	)

	var ore_rules_data: Array[Dictionary] = []
	var max_ore_spacing: int = 0
	for r: OreDensityRule in sorted_rules:
		max_ore_spacing = maxi(max_ore_spacing, r.min_vein_spacing)
		ore_rules_data.append({
			"block_id": r.block_id,
			"display_name": r.display_name,
			"priority": r.priority,
			"seed_salt": r.seed_salt,
			"density_noise_params": extract_noise_params(r.density_noise, seed_value + r.seed_salt, {
				"frequency": 0.055,
				"fractal_octaves": 3,
			}),
			"min_density_threshold": r.min_density_threshold,
			"spawn_chance_at_peak": r.spawn_chance_at_peak,
			"density_exponent": r.density_exponent,
			"min_y": r.min_y,
			"max_y": r.max_y,
			"min_depth_below_surface": r.min_depth_below_surface,
			"depth_curve_lut": bake_curve_lut(r.depth_curve),
			"min_vein_size": r.min_vein_size,
			"max_vein_size": r.max_vein_size,
			"min_vein_spacing": r.min_vein_spacing,
			"min_guaranteed_blocks": r.min_guaranteed_blocks,
		})

	var cave_params: Dictionary = {}
	if cave_cfg != null:
		cave_params = {
			"tunnel_noise_params": extract_noise_params(cave_cfg.tunnel_noise, seed_value + cave_cfg.seed_salt, {
				"frequency": 0.048,
				"fractal_octaves": 2,
			}),
			"chamber_noise_params": extract_noise_params(cave_cfg.chamber_noise, seed_value + cave_cfg.seed_salt + 173, {
				"frequency": 0.042,
				"fractal_octaves": 2,
			}),
			"tunnel_threshold": cave_cfg.tunnel_threshold,
			"vertical_stretch": cave_cfg.vertical_stretch,
			"z_scale": cave_cfg.z_scale,
			"enable_chambers": cave_cfg.enable_chambers,
			"chamber_threshold": cave_cfg.chamber_threshold,
			"min_y": cave_cfg.min_y,
			"min_surface_cover": cave_cfg.min_surface_cover,
			"carve_bg_layers": cave_cfg.carve_bg_layers,
			"min_pocket_size": cave_cfg.min_pocket_size,
			"cave_wall_ore_bonus": cave_cfg.cave_wall_ore_bonus,
		}

	var resolved_palette: Dictionary = block_palette.duplicate(true)
	if resolved_palette.is_empty():
		for bid: String in VoxelWorld.BLOCK_COLORS.keys():
			var c: Color = VoxelWorld.BLOCK_COLORS[bid]
			var hi: float = 0.04
			if bid == "grass":
				hi = 0.12
			elif bid == "leaves":
				hi = 0.08
			resolved_palette[bid] = {
				"color": c.srgb_to_linear(),
				"top_highlight": hi,
				"is_fluid": (bid == "water" or bid == "lava"),
			}

	return {
		"generation_id": generation_id,
		"seed": seed_value,
		"world_height": world_height,
		"bg_layer_count": bg_layer_count,
		"chunk_width": maxi(1, scfg.chunk_width),
		"cave_halo_columns": scfg.cave_halo_columns,
		"ore_halo_columns": scfg.ore_halo_columns,
		"spawn_guarantee_radius_chunks": scfg.spawn_guarantee_radius_chunks,
		"max_ore_spacing": max_ore_spacing,
		"block_palette": resolved_palette,
		"height_noise_params": extract_noise_params(cfg.height_noise, seed_value, {
			"frequency": 0.022,
			"fractal_octaves": 4,
		}),
		"height_curve_lut": bake_curve_lut(cfg.height_curve),
		"min_surface_y": cfg.min_surface_y,
		"max_surface_y": cfg.max_surface_y,
		"bedrock_layers": cfg.bedrock_layers,
		"min_dirt_depth": cfg.min_dirt_depth,
		"max_dirt_depth": cfg.max_dirt_depth,
		"dirt_depth_frequency": cfg.dirt_depth_frequency,
		"slope_dirt_thinning": cfg.slope_dirt_thinning,
		"rocky_peak_y": cfg.rocky_peak_y,
		"bg_layer_z_stride": cfg.bg_layer_z_stride,
		"bg_layer_height_step": cfg.bg_layer_height_step,
		"enable_caves": cfg.enable_caves,
		"cave_params": cave_params,
		"enable_ore_bands": cfg.enable_ore_bands,
		"ore_rules_data": ore_rules_data,
		"collected_keys": collected_keys.duplicate(),
		"spawn_x": spawn_x,
		"enable_trees": cfg.enable_trees,
		"tree_cell_width": cfg.tree_cell_width,
		"tree_spawn_chance": cfg.tree_spawn_chance,
		"tree_spawn_clear_radius": cfg.tree_spawn_clear_radius,
		"enable_bg_trees": cfg.enable_bg_trees,
		"bg_tree_min_layer": cfg.bg_tree_min_layer,
		"bg_tree_layer_step": cfg.bg_tree_layer_step,
		"bg_tree_cell_width": cfg.bg_tree_cell_width,
		"bg_tree_spawn_chance": cfg.bg_tree_spawn_chance,
		"felled_tree_ids": felled_tree_ids.duplicate(),
		"enable_fluids": cfg.enable_fluids,
		"lava_lake_max_y": cfg.lava_lake_max_y,
		"water_pool_min_y": cfg.water_pool_min_y,
		"water_pool_max_y": cfg.water_pool_max_y,
		"water_pool_chance": cfg.water_pool_chance,
		"fluid_spawn_clear_radius": cfg.fluid_spawn_clear_radius,
		"water_max_spread": 7,
		"lava_max_spread": 3,
	}


static func _compute_layer_heights_range(
	height_noise: FastNoiseLite,
	height_lut: PackedFloat32Array,
	ctx: Dictionary,
	x0: int,
	x1: int,
	layer: int
) -> PackedInt32Array:
	var count: int = x1 - x0 + 1
	var heights := PackedInt32Array()
	heights.resize(count)
	var sample_z: float = -float(layer) * float(ctx["bg_layer_z_stride"])
	var step_y: int = layer * int(ctx["bg_layer_height_step"])
	var min_y: int = int(ctx["min_surface_y"]) + step_y
	var max_y: int = int(ctx["max_surface_y"]) + step_y
	var world_height: int = int(ctx["world_height"])
	var clamp_max: int = world_height - 4 if layer == 0 else world_height - 2
	for i: int in range(count):
		var wx: int = x0 + i
		var raw_h: float = height_noise.get_noise_2d(float(wx), sample_z)
		var factor_h: float = sample_lut(height_lut, _normalize_noise(raw_h))
		heights[i] = clampi(roundi(lerpf(float(min_y), float(max_y), factor_h)), 4, clamp_max)
	return heights


static func _compute_dirt_depth_from_ctx(
	world_x: int,
	local_idx: int,
	layer: int,
	heights: PackedInt32Array,
	dirt_noise: FastNoiseLite,
	ctx: Dictionary
) -> int:
	var left_h: int = heights[maxi(0, local_idx - 1)]
	var right_h: int = heights[mini(heights.size() - 1, local_idx + 1)]
	var slope: float = absf(float(right_h - left_h)) * 0.5
	var dirt_t: float = _normalize_single_octave(
		dirt_noise.get_noise_2d(float(world_x), -float(layer) * float(ctx["bg_layer_z_stride"]))
	)
	var surface_y: int = heights[local_idx]
	var min_band_y: int = int(ctx["min_surface_y"]) + layer * int(ctx["bg_layer_height_step"])
	var peak_y: int = int(ctx["rocky_peak_y"]) + layer * int(ctx["bg_layer_height_step"])
	var elev_t: float = clampf(
		inverse_lerp(float(min_band_y), float(maxi(min_band_y + 1, peak_y)), float(surface_y)),
		0.0,
		1.0
	)
	var min_dd: int = int(ctx["min_dirt_depth"])
	var max_dd: int = int(ctx["max_dirt_depth"])
	var base_depth: float = lerpf(float(min_dd), float(max_dd), dirt_t)
	var modulated: float = base_depth + (0.6 - elev_t * 1.4) - slope * float(ctx["slope_dirt_thinning"])
	return clampi(roundi(modulated), min_dd, max_dd)


## Generates one seamless horizontal chunk from a thread-safe context (safe to invoke inside WorkerThreadPool).
static func generate_chunk(ctx: Dictionary, chunk_x: int) -> Dictionary:
	var chunk_width: int = int(ctx["chunk_width"])
	var bg_layer_count: int = int(ctx["bg_layer_count"])
	var seed_value: int = int(ctx["seed"])

	var x_start: int = chunk_x * chunk_width
	var x_end: int = x_start + chunk_width - 1
	var cave_halo: int = int(ctx.get("cave_halo_columns", 6))
	var ore_halo: int = int(ctx.get("ore_halo_columns", 4))
	var max_spacing: int = int(ctx.get("max_ore_spacing", 5))
	var halo: int = maxi(2, maxi(cave_halo, ore_halo + max_spacing))
	var ext_x0: int = x_start - halo
	var ext_x1: int = x_end + halo

	var height_noise: FastNoiseLite = build_noise_from_params(ctx["height_noise_params"])
	var height_lut: PackedFloat32Array = ctx["height_curve_lut"]
	var dirt_noise: FastNoiseLite = _make_aux_noise(seed_value + 37, float(ctx["dirt_depth_frequency"]), 1)
	var bedrock_noise: FastNoiseLite = _make_aux_noise(seed_value + 73, 0.35, 1)

	# 1. Extended foreground surface heightmap (for seamless slope & cave/ore halo)
	var ext_surface_heights: PackedInt32Array = _compute_layer_heights_range(
		height_noise, height_lut, ctx, ext_x0, ext_x1, 0
	)
	var chunk_surface_heights := PackedInt32Array()
	chunk_surface_heights.resize(chunk_width)
	for i: int in range(chunk_width):
		chunk_surface_heights[i] = ext_surface_heights[(x_start - ext_x0) + i]

	# 2. Background layers for [x_start .. x_end] using halo-3 for BG trees and halo-1 for neighbor culling
	var bg_halo_x0: int = x_start - 3
	var bg_halo_x1: int = x_end + 3
	var chunk_bg_blocks: Dictionary = {}
	var bg_layer_heights_halo1: Array[PackedInt32Array] = []
	var bg_layer_heights_halo3: Array[PackedInt32Array] = []

	var prev_tops := PackedInt32Array()
	prev_tops.resize(chunk_width + 6)
	for i: int in range(chunk_width + 6):
		prev_tops[i] = ext_surface_heights[(bg_halo_x0 - ext_x0) + i]

	var rocky_peak_base: int = int(ctx["rocky_peak_y"])
	var bg_height_step: int = int(ctx["bg_layer_height_step"])
	for layer: int in range(1, bg_layer_count + 1):
		var layer_heights: PackedInt32Array = _compute_layer_heights_range(
			height_noise, height_lut, ctx, bg_halo_x0, bg_halo_x1, layer
		)
		bg_layer_heights_halo3.append(layer_heights)
		bg_layer_heights_halo1.append(layer_heights.slice(2, chunk_width + 4))
		for i: int in range(3, chunk_width + 3):
			var wx: int = bg_halo_x0 + i
			var bg_top: int = layer_heights[i]
			var y_start: int = 0
			if layer >= 2:
				var shell_depth: int = 3 if layer == 2 else 2
				var min_prev_neighbor: int = mini(prev_tops[i], mini(prev_tops[i - 1], prev_tops[i + 1]))
				y_start = maxi(0, mini(bg_top - shell_depth, min_prev_neighbor - 1))
			var bg_dirt_depth: int = _compute_dirt_depth_from_ctx(wx, i, layer, layer_heights, dirt_noise, ctx)
			var is_rocky_bg: bool = bg_top >= rocky_peak_base + layer * bg_height_step
			for y: int in range(y_start, bg_top + 1):
				var bg_type: String = "stone"
				if y == 0:
					bg_type = "bedrock"
				elif is_rocky_bg:
					bg_type = "stone"
				elif y == bg_top:
					bg_type = "grass"
				elif y >= bg_top - bg_dirt_depth:
					bg_type = "dirt"
				chunk_bg_blocks[Vector3i(wx, y, layer)] = bg_type
		prev_tops = layer_heights

	# 3. Extended foreground blocks (floor bedrock at y = 0; open sides)
	var ext_fg_blocks: Dictionary = {}
	var bedrock_layers: int = int(ctx["bedrock_layers"])
	for wx: int in range(ext_x0, ext_x1 + 1):
		var lidx: int = wx - ext_x0
		var surface_y: int = ext_surface_heights[lidx]
		var dirt_depth: int = _compute_dirt_depth_from_ctx(wx, lidx, 0, ext_surface_heights, dirt_noise, ctx)
		var is_rocky_peak: bool = surface_y >= rocky_peak_base
		ext_fg_blocks[Vector2i(wx, 0)] = "bedrock"
		for y: int in range(1, surface_y + 1):
			var btype: String = "stone"
			if y < bedrock_layers and bedrock_noise.get_noise_2d(float(wx), float(y)) > 0.15:
				btype = "bedrock"
			elif is_rocky_peak:
				btype = "stone"
			elif y == surface_y:
				btype = "grass"
			elif y >= surface_y - dirt_depth:
				btype = "dirt"
			ext_fg_blocks[Vector2i(wx, y)] = btype

	# 4. Seamless 3D caves over extended window
	var ext_carved_fg: Dictionary = {}
	var chunk_cave_cells: Dictionary = {}
	var cave_stats: Dictionary = {}
	if bool(ctx["enable_caves"]):
		var cave_res: Dictionary = CaveGenerator.carve_chunk_caves(
			ext_fg_blocks,
			chunk_bg_blocks,
			ext_surface_heights,
			bg_layer_heights_halo1,
			ctx,
			x_start,
			x_end,
			ext_x0,
			ext_x1
		)
		ext_carved_fg = cave_res.get("ext_carved_fg", {})
		chunk_cave_cells = cave_res.get("chunk_carved_fg", {})
		cave_stats = {
			"fg_carved_count": int(cave_res.get("fg_carved_count", 0)),
			"bg_carved_count": int(cave_res.get("bg_carved_count", 0)),
			"eligible_stone_count": int(cave_res.get("eligible_stone_count", 0)),
		}

	# 5. Seamless ore veins over extended window
	var chunk_item_keys: Dictionary = {}
	var ore_counts: Dictionary = {}
	var vein_counts: Dictionary = {}
	if bool(ctx["enable_ore_bands"]):
		var ore_res: Dictionary = OreDensityGenerator.populate_chunk_ores(
			ext_fg_blocks,
			ext_surface_heights,
			ctx,
			chunk_x,
			x_start,
			x_end,
			ext_x0,
			ext_x1,
			ext_carved_fg
		)
		chunk_item_keys = ore_res.get("item_keys", {})
		ore_counts = ore_res.get("ore_counts", {})
		vein_counts = ore_res.get("vein_counts", {})

	# 5.25. Procedural cave fluids (deep lava lakes & enclosed water pools)
	var ext_fluid_states: Dictionary = {}
	if bool(ctx.get("enable_fluids", false)) and not ext_carved_fg.is_empty():
		_populate_cave_fluids(
			ext_fg_blocks,
			ext_fluid_states,
			ext_carved_fg,
			ext_x0,
			ext_x1,
			seed_value,
			int(ctx.get("spawn_x", 0)),
			int(ctx.get("lava_lake_max_y", 5)),
			int(ctx.get("water_pool_min_y", 9)),
			int(ctx.get("water_pool_max_y", 20)),
			float(ctx.get("water_pool_chance", 0.35)),
			int(ctx.get("fluid_spawn_clear_radius", 10))
		)

	# 5.5. Surface 3D Oak trees (foreground Z = 0 + decorative background Z <= -5)
	var world_height: int = int(ctx["world_height"])
	var oak_tmpl: Dictionary = VoxelTree.get_oak_template()
	var chunk_tree_roots: Array[Vector2i] = []
	var felled_tree_ids: Dictionary = ctx.get("felled_tree_ids", {})
	if bool(ctx.get("enable_trees", true)):
		var t_cell_w: int = maxi(6, int(ctx.get("tree_cell_width", 12)))
		var t_chance: float = float(ctx.get("tree_spawn_chance", 0.85))
		var t_spawn_x: int = int(ctx.get("spawn_x", 0))
		var t_clear_r: int = int(ctx.get("tree_spawn_clear_radius", 3))
		var min_cell: int = floori(float(ext_x0 + 2) / float(t_cell_w)) - 1
		var max_cell: int = floori(float(ext_x1 - 2) / float(t_cell_w)) + 1
		for cell_id: int in range(min_cell, max_cell + 1):
			var tx: int = VoxelTree.get_cell_candidate_x(seed_value, cell_id, t_cell_w, 419)
			if tx < ext_x0 + 2 or tx > ext_x1 - 2:
				continue
			if VoxelTree.hash_float01(seed_value, cell_id, 991) > t_chance:
				continue
			if absi(tx - t_spawn_x) <= t_clear_r:
				continue
			var lidx: int = tx - ext_x0
			var sy: int = ext_surface_heights[lidx]
			if sy >= rocky_peak_base or sy > world_height - VoxelTree.TREE_CLEAR_HEIGHT - 1:
				continue
			if ext_fg_blocks.get(Vector2i(tx, sy), "") != "grass":
				continue
			if absi(sy - ext_surface_heights[lidx - 1]) > 2 or absi(sy - ext_surface_heights[lidx + 1]) > 2:
				continue
			var root_pos := Vector2i(tx, sy)
			var tree_id: String = VoxelTree.make_tree_id(root_pos)
			if felled_tree_ids.has(tree_id):
				continue
			_place_oak_fg_blocks(ext_fg_blocks, root_pos, oak_tmpl)
			if tx >= x_start and tx <= x_end:
				chunk_tree_roots.append(root_pos)

	var bg_min_layer: int = int(ctx.get("bg_tree_min_layer", 5))
	if bool(ctx.get("enable_bg_trees", true)) and bg_layer_count >= bg_min_layer:
		var bg_cell_w: int = maxi(6, int(ctx.get("bg_tree_cell_width", 14)))
		var bg_chance: float = float(ctx.get("bg_tree_spawn_chance", 0.60))
		var bg_step: int = maxi(1, int(ctx.get("bg_tree_layer_step", 4)))
		var all_bg_voxels: Array[Dictionary] = oak_tmpl["all_bg_voxels"]
		var min_bg_cell: int = floori(float(x_start - 2) / float(bg_cell_w)) - 1
		var max_bg_cell: int = floori(float(x_end + 2) / float(bg_cell_w)) + 1
		for layer: int in range(bg_min_layer, bg_layer_count - 1, bg_step):
			var layer_heights: PackedInt32Array = bg_layer_heights_halo3[layer - 1]
			for cell_id: int in range(min_bg_cell, max_bg_cell + 1):
				var tx: int = VoxelTree.get_cell_candidate_x(seed_value, cell_id, bg_cell_w, 1300 + layer * 31)
				if tx < x_start - 2 or tx > x_end + 2:
					continue
				if VoxelTree.hash_float01(seed_value, cell_id, 2700 + layer * 47) > bg_chance:
					continue
				var idx: int = tx - bg_halo_x0
				var bg_top: int = layer_heights[idx]
				if bg_top >= rocky_peak_base + layer * bg_height_step or bg_top > world_height - VoxelTree.TREE_CLEAR_HEIGHT - 1:
					continue
				if absi(bg_top - layer_heights[idx - 1]) > 2 or absi(bg_top - layer_heights[idx + 1]) > 2:
					continue
				var prev_top: int = bg_layer_heights_halo3[layer - 2][idx] if layer >= 2 else ext_surface_heights[tx - ext_x0]
				if bg_top + 4 < prev_top:
					continue
				for vox: Dictionary in all_bg_voxels:
					var off: Vector3i = vox["offset"] as Vector3i
					var wx: int = tx + off.x
					var wy: int = bg_top + off.y
					var vz_layer: int = layer - off.z
					if wx >= x_start and wx <= x_end and wy > 0 and wy < world_height and vz_layer >= 1 and vz_layer <= bg_layer_count:
						var key := Vector3i(wx, wy, vz_layer)
						if not chunk_bg_blocks.has(key):
							chunk_bg_blocks[key] = vox["type"]

	# 6. Slice final foreground blocks and fluid states to [x_start .. x_end]
	var chunk_fg_blocks: Dictionary = {}
	var chunk_fluid_states: Dictionary = {}
	for pos_key: Vector2i in ext_fg_blocks.keys():
		if pos_key.x >= x_start and pos_key.x <= x_end:
			chunk_fg_blocks[pos_key] = ext_fg_blocks[pos_key]
			if ext_fluid_states.has(pos_key):
				chunk_fluid_states[pos_key] = ext_fluid_states[pos_key]

	# 7. Build face-culled FG, Fluid & BG ArrayMesh surface arrays inside the worker thread
	var palette: Dictionary = ctx.get("block_palette", {})
	var fg_mesh_arrays: Array = VoxelMeshBuilder.build_fg_mesh_arrays(
		chunk_fg_blocks, x_start, chunk_width, palette, ext_fg_blocks
	)
	var water_mesh_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		chunk_fg_blocks, chunk_fluid_states, "water", int(ctx.get("water_max_spread", 7)),
		x_start, chunk_width, palette, ext_fg_blocks, ext_fluid_states
	)
	var lava_mesh_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		chunk_fg_blocks, chunk_fluid_states, "lava", int(ctx.get("lava_max_spread", 3)),
		x_start, chunk_width, palette, ext_fg_blocks, ext_fluid_states
	)
	var bg_mesh_arrays: Array = VoxelMeshBuilder.build_bg_mesh_arrays(
		chunk_bg_blocks, chunk_surface_heights, bg_layer_heights_halo1,
		ext_carved_fg, x_start, chunk_width, palette
	)

	return {
		"generation_id": int(ctx.get("generation_id", 0)),
		"chunk_x": chunk_x,
		"world_x_start": x_start,
		"chunk_width": chunk_width,
		"fg_blocks": chunk_fg_blocks,
		"fluid_states": chunk_fluid_states,
		"bg_blocks": chunk_bg_blocks,
		"surface_heights": chunk_surface_heights,
		"item_keys": chunk_item_keys,
		"cave_cells": chunk_cave_cells,
		"ore_counts": ore_counts,
		"vein_counts": vein_counts,
		"cave_stats": cave_stats,
		"tree_roots": chunk_tree_roots,
		"fg_mesh_arrays": fg_mesh_arrays,
		"water_mesh_arrays": water_mesh_arrays,
		"lava_mesh_arrays": lava_mesh_arrays,
		"bg_mesh_arrays": bg_mesh_arrays,
	}


static func _is_solid_for_fluid_basin(fg_blocks: Dictionary, pos: Vector2i) -> bool:
	if not fg_blocks.has(pos):
		return false
	var btype: String = String(fg_blocks[pos])
	return btype != "water" and btype != "lava"


static func _populate_cave_fluids(
	ext_fg_blocks: Dictionary,
	ext_fluid_states: Dictionary,
	ext_carved_fg: Dictionary,
	ext_x0: int,
	ext_x1: int,
	seed_value: int,
	spawn_x: int,
	lava_lake_max_y: int,
	water_pool_min_y: int,
	water_pool_max_y: int,
	water_pool_chance: float,
	spawn_clear_radius: int
) -> void:
	# 1. Deep lava lakes inside bottom cave pockets
	for pos_var: Variant in ext_carved_fg.keys():
		var pos: Vector2i = pos_var as Vector2i
		if pos.y < 1 or pos.y > lava_lake_max_y:
			continue
		if absi(pos.x - spawn_x) <= spawn_clear_radius:
			continue
		if not ext_fg_blocks.has(pos):
			ext_fg_blocks[pos] = "lava"
			ext_fluid_states[pos] = FluidSimulator.STATE_SOURCE

	# 2. Mid-depth enclosed cave water basins (up to 2 blocks deep)
	if water_pool_chance <= 0.0 or water_pool_max_y < water_pool_min_y:
		return
	for y: int in range(water_pool_min_y, water_pool_max_y + 1):
		var x: int = ext_x0 + 1
		while x <= ext_x1 - 1:
			var start_pos := Vector2i(x, y)
			if ext_fg_blocks.has(start_pos) or not ext_carved_fg.has(start_pos):
				x += 1
				continue
			if not _is_solid_for_fluid_basin(ext_fg_blocks, Vector2i(x - 1, y)):
				while x <= ext_x1 - 1 and not ext_fg_blocks.has(Vector2i(x, y)):
					x += 1
				continue

			var span_x0: int = x
			var valid_basin: bool = true
			while x <= ext_x1 - 1 and not ext_fg_blocks.has(Vector2i(x, y)) and ext_carved_fg.has(Vector2i(x, y)):
				if absi(x - spawn_x) <= spawn_clear_radius:
					valid_basin = false
				var below_pos := Vector2i(x, y - 1)
				var below_btype: String = String(ext_fg_blocks.get(below_pos, "air"))
				if below_btype != "water" and not _is_solid_for_fluid_basin(ext_fg_blocks, below_pos):
					valid_basin = false
				if below_btype == "water" and String(ext_fg_blocks.get(Vector2i(x, y - 2), "air")) == "water":
					valid_basin = false
				x += 1
			var span_x1: int = x - 1
			if valid_basin and span_x1 >= span_x0 and _is_solid_for_fluid_basin(ext_fg_blocks, Vector2i(span_x1 + 1, y)):
				var region_id: int = floori(float(span_x0) / 14.0) * 131 + floori(float(y) / 8.0) * 313
				if VoxelTree.hash_float01(seed_value, region_id, 5107) <= water_pool_chance:
					for wx: int in range(span_x0, span_x1 + 1):
						var wpos := Vector2i(wx, y)
						ext_fg_blocks[wpos] = "water"
						ext_fluid_states[wpos] = FluidSimulator.STATE_SOURCE
