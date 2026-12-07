class_name OreDensityGenerator
extends RefCounted
## Populates subsurface stone cells with clustered ore veins driven by 2D density maps and deterministic keys.

const DEFAULT_ORE_RULE_PATHS: Array[String] = [
	"res://resources/ores/diamond_density.tres",
	"res://resources/ores/gold_density.tres",
	"res://resources/ores/iron_density.tres",
]


## Loads the default OreDensityRule presets from resources/ores/, falling back to built-in rules if missing.
static func load_default_rules() -> Array[OreDensityRule]:
	var rules: Array[OreDensityRule] = []
	for path: String in DEFAULT_ORE_RULE_PATHS:
		if ResourceLoader.exists(path):
			var loaded := load(path) as OreDensityRule
			if loaded != null:
				rules.append(loaded)
	if not rules.is_empty():
		return rules

	var diamond_fb := OreDensityRule.new()
	diamond_fb.block_id = "diamond"
	diamond_fb.display_name = "Diamante"
	diamond_fb.priority = 30
	diamond_fb.seed_salt = 303
	diamond_fb.min_y = 1
	diamond_fb.max_y = 12
	diamond_fb.min_depth_below_surface = 10
	diamond_fb.min_density_threshold = 0.52
	diamond_fb.spawn_chance_at_peak = 0.12
	diamond_fb.density_exponent = 1.8
	diamond_fb.min_vein_size = 2
	diamond_fb.max_vein_size = 4
	diamond_fb.min_vein_spacing = 5
	diamond_fb.min_guaranteed_blocks = 5

	var gold_fb := OreDensityRule.new()
	gold_fb.block_id = "gold"
	gold_fb.display_name = "Ouro"
	gold_fb.priority = 20
	gold_fb.seed_salt = 202
	gold_fb.min_y = 2
	gold_fb.max_y = 22
	gold_fb.min_depth_below_surface = 6
	gold_fb.min_density_threshold = 0.48
	gold_fb.spawn_chance_at_peak = 0.14
	gold_fb.density_exponent = 1.7
	gold_fb.min_vein_size = 2
	gold_fb.max_vein_size = 5
	gold_fb.min_vein_spacing = 4
	gold_fb.min_guaranteed_blocks = 10

	var iron_fb := OreDensityRule.new()
	iron_fb.block_id = "iron"
	iron_fb.display_name = "Ferro"
	iron_fb.priority = 10
	iron_fb.seed_salt = 101
	iron_fb.min_y = 4
	iron_fb.max_y = 38
	iron_fb.min_depth_below_surface = 3
	iron_fb.min_density_threshold = 0.42
	iron_fb.spawn_chance_at_peak = 0.16
	iron_fb.density_exponent = 1.5
	iron_fb.min_vein_size = 3
	iron_fb.max_vein_size = 6
	iron_fb.min_vein_spacing = 3
	iron_fb.min_guaranteed_blocks = 18

	return [diamond_fb, gold_fb, iron_fb]


## Builds a deterministic unique key for an ore block at `pos` under `world_seed`.
static func make_item_key(world_seed: int, block_id: String, pos: Vector2i) -> String:
	return "%d:%s:%d:%d" % [world_seed, block_id, pos.x, pos.y]


static func _hash_int(world_seed: int, salt: int, x: int, y: int) -> int:
	var h: int = (world_seed * 73856093) ^ (salt * 19349663) ^ (x * 83492791) ^ (y * 2971215073)
	h = h & 0xffffffff
	h = (((h >> 16) ^ h) * 0x45d9f3b) & 0xffffffff
	h = (((h >> 16) ^ h) * 0x45d9f3b) & 0xffffffff
	return ((h >> 16) ^ h) & 0x7fffffff


static func _hash_unit_float(world_seed: int, salt: int, x: int, y: int) -> float:
	return float(_hash_int(world_seed, salt, x, y)) / 2147483647.0


## Evaluates the combined 2D regional noise and depth weight density in [0.0, 1.0].
static func sample_density(rule: OreDensityRule, noise: FastNoiseLite, x: int, y: int, surface_y: int) -> float:
	var depth_w: float = rule.sample_depth_weight(y, surface_y)
	if depth_w <= 0.0:
		return 0.0
	var regional: float = clampf((noise.get_noise_2d(float(x), float(y)) + 0.80) / 1.60, 0.0, 1.0)
	return clampf(regional * depth_w, 0.0, 1.0)


static func _is_far_from_seeds(pos: Vector2i, seeds: Array[Vector2i], min_spacing: int) -> bool:
	if min_spacing <= 0:
		return true
	var min_dist_sq: int = min_spacing * min_spacing
	for s: Vector2i in seeds:
		var dx: int = pos.x - s.x
		var dy: int = pos.y - s.y
		if dx * dx + dy * dy < min_dist_sq:
			return false
	return true


static func _grow_vein(
	origin: Vector2i,
	target_size: int,
	rule: OreDensityRule,
	world_seed: int,
	world_width: int,
	surface_heights: PackedInt32Array,
	fg_blocks: Dictionary,
	item_keys: Dictionary,
	collected_keys: Dictionary
) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash_int(world_seed, rule.seed_salt + 997, origin.x, origin.y)

	var frontier: Array[Vector2i] = [origin]
	var visited: Dictionary = {origin: true}
	var placed: int = 0
	var offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	while not frontier.is_empty() and placed < target_size:
		# Bias toward earlier frontier cells so veins form compact Minecraft-style clusters around origin.
		var max_pick: int = mini(frontier.size() - 1, 2)
		var pick_idx: int = 0 if frontier.size() == 1 else rng.randi_range(0, max_pick)
		var pos: Vector2i = frontier[pick_idx]
		frontier.remove_at(pick_idx)

		if pos.x < 1 or pos.x >= world_width - 1:
			continue
		if pos.y < rule.min_y or pos.y > rule.get_effective_max_y(surface_heights[pos.x]):
			continue
		if fg_blocks.get(pos, "") != "stone":
			continue

		var key: String = make_item_key(world_seed, rule.block_id, pos)
		if not collected_keys.has(key):
			fg_blocks[pos] = rule.block_id
			item_keys[pos] = key
			placed += 1

		if placed >= target_size:
			break

		# Shuffle orthogonal directions deterministically so veins take organic Minecraft-like shapes.
		var shuffled: Array[Vector2i] = offsets.duplicate()
		for i: int in range(shuffled.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: Vector2i = shuffled[i]
			shuffled[i] = shuffled[j]
			shuffled[j] = tmp

		for dir: Vector2i in shuffled:
			var nxt: Vector2i = pos + dir
			if not visited.has(nxt):
				visited[nxt] = true
				frontier.append(nxt)

	return placed


static func _is_adjacent_to_cave(pos: Vector2i, cave_cells: Dictionary) -> bool:
	return (
		cave_cells.has(pos + Vector2i(1, 0))
		or cave_cells.has(pos + Vector2i(-1, 0))
		or cave_cells.has(pos + Vector2i(0, 1))
		or cave_cells.has(pos + Vector2i(0, -1))
	)


## Populates `fg_blocks` with ore veins according to `rules`, returning `item_keys`, `ore_counts`, and `vein_counts`.
static func populate_ores(
	fg_blocks: Dictionary,
	surface_heights: PackedInt32Array,
	rules: Array[OreDensityRule],
	world_seed: int,
	world_width: int,
	world_height: int,
	collected_keys: Dictionary = {},
	cave_cells: Dictionary = {},
	cave_wall_bonus: float = 0.0
) -> Dictionary:
	var sorted_rules: Array[OreDensityRule] = []
	for r: OreDensityRule in rules:
		if r != null:
			sorted_rules.append(r)
	sorted_rules.sort_custom(func(a: OreDensityRule, b: OreDensityRule) -> bool:
		if a.priority != b.priority:
			return a.priority > b.priority
		return a.block_id < b.block_id
	)

	var item_keys: Dictionary = {}
	var ore_counts: Dictionary = {}
	var vein_counts: Dictionary = {}

	for rule: OreDensityRule in sorted_rules:
		var noise: FastNoiseLite = rule.create_density_noise(world_seed)
		var placed_total: int = 0
		var veins_placed: int = 0
		var vein_seeds: Array[Vector2i] = []
		var candidates: Array[Dictionary] = []

		# Pass 1: Density-driven deterministic vein placement
		for x: int in range(1, world_width - 1):
			var sy: int = surface_heights[x]
			var max_y: int = mini(world_height - 2, rule.get_effective_max_y(sy))
			if max_y < rule.min_y:
				continue
			for y: int in range(rule.min_y, max_y + 1):
				var pos := Vector2i(x, y)
				if fg_blocks.get(pos, "") != "stone":
					continue
				var d: float = sample_density(rule, noise, x, y, sy)
				if cave_wall_bonus > 0.0 and not cave_cells.is_empty() and _is_adjacent_to_cave(pos, cave_cells):
					d = minf(1.0, d + cave_wall_bonus)
				candidates.append({"pos": pos, "density": d})
				if d < rule.min_density_threshold:
					continue
				if not _is_far_from_seeds(pos, vein_seeds, rule.min_vein_spacing):
					continue
				var excess: float = clampf(
					(d - rule.min_density_threshold) / maxf(0.001, 1.0 - rule.min_density_threshold),
					0.0,
					1.0
				)
				var chance: float = pow(excess, rule.density_exponent) * rule.spawn_chance_at_peak
				if _hash_unit_float(world_seed, rule.seed_salt, x, y) < chance:
					var size_roll: float = _hash_unit_float(world_seed, rule.seed_salt + 53, x, y)
					var size_t: float = clampf(lerpf(size_roll, excess, 0.45), 0.0, 1.0)
					var vein_size: int = clampi(
						roundi(lerpf(float(rule.min_vein_size), float(rule.max_vein_size), size_t)),
						1,
						16
					)
					var added: int = _grow_vein(
						pos,
						vein_size,
						rule,
						world_seed,
						world_width,
						surface_heights,
						fg_blocks,
						item_keys,
						collected_keys
					)
					if added > 0:
						placed_total += added
						veins_placed += 1
						vein_seeds.append(pos)

		# Pass 2: Anti-impossible-map guarantee at highest-density stone cells
		if placed_total < rule.min_guaranteed_blocks and not candidates.is_empty():
			candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var da: float = float(a["density"])
				var db: float = float(b["density"])
				if not is_equal_approx(da, db):
					return da > db
				var pa: Vector2i = a["pos"]
				var pb: Vector2i = b["pos"]
				if pa.x != pb.x:
					return pa.x < pb.x
				return pa.y < pb.y
			)
			for enforce_spacing: bool in [true, false]:
				if placed_total >= rule.min_guaranteed_blocks:
					break
				for cand: Dictionary in candidates:
					if placed_total >= rule.min_guaranteed_blocks:
						break
					var cpos: Vector2i = cand["pos"]
					if fg_blocks.get(cpos, "") != "stone":
						continue
					if enforce_spacing and not _is_far_from_seeds(cpos, vein_seeds, rule.min_vein_spacing):
						continue
					var needed: int = rule.min_guaranteed_blocks - placed_total
					var vein_target: int = mini(rule.max_vein_size, maxi(rule.min_vein_size, needed))
					var added: int = _grow_vein(
						cpos,
						vein_target,
						rule,
						world_seed,
						world_width,
						surface_heights,
						fg_blocks,
						item_keys,
						collected_keys
					)
					if added > 0:
						placed_total += added
						veins_placed += 1
						vein_seeds.append(cpos)

		ore_counts[rule.block_id] = placed_total
		vein_counts[rule.block_id] = veins_placed

	return {
		"item_keys": item_keys,
		"ore_counts": ore_counts,
		"vein_counts": vein_counts,
	}


static func _sample_rule_depth_weight(rule_data: Dictionary, y: int, surface_y: int) -> float:
	var min_y: int = int(rule_data["min_y"])
	var max_y: int = int(rule_data["max_y"])
	var min_depth: int = int(rule_data["min_depth_below_surface"])
	var effective_max_y: int = mini(max_y, surface_y - min_depth)
	if y < min_y or y > effective_max_y or effective_max_y < min_y:
		return 0.0
	var t: float = 0.5
	if effective_max_y > min_y:
		t = clampf(inverse_lerp(float(min_y), float(effective_max_y), float(y)), 0.0, 1.0)
	var lut: PackedFloat32Array = rule_data["depth_curve_lut"]
	return TerrainGenerator.sample_lut(lut, t, 1.0)


static func _grow_vein_chunk(
	origin: Vector2i,
	target_size: int,
	rule_data: Dictionary,
	world_seed: int,
	x_start: int,
	x_end: int,
	ext_x0: int,
	ext_x1: int,
	ext_surface_heights: PackedInt32Array,
	ext_fg_blocks: Dictionary,
	chunk_item_keys: Dictionary,
	collected_keys: Dictionary
) -> Vector2i:
	var block_id: String = String(rule_data["block_id"])
	var salt: int = int(rule_data["seed_salt"])
	var min_y: int = int(rule_data["min_y"])
	var max_y: int = int(rule_data["max_y"])
	var min_depth: int = int(rule_data["min_depth_below_surface"])

	var rng := RandomNumberGenerator.new()
	rng.seed = _hash_int(world_seed, salt + 997, origin.x, origin.y)

	var frontier: Array[Vector2i] = [origin]
	var visited: Dictionary = {origin: true}
	var placed_total: int = 0
	var placed_in_chunk: int = 0
	var offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	while not frontier.is_empty() and placed_total < target_size:
		var max_pick: int = mini(frontier.size() - 1, 2)
		var pick_idx: int = 0 if frontier.size() == 1 else rng.randi_range(0, max_pick)
		var pos: Vector2i = frontier[pick_idx]
		frontier.remove_at(pick_idx)

		if pos.x < ext_x0 or pos.x > ext_x1:
			continue
		var sy: int = ext_surface_heights[pos.x - ext_x0]
		if pos.y < min_y or pos.y > mini(max_y, sy - min_depth):
			continue
		if ext_fg_blocks.get(pos, "") != "stone":
			continue

		var key: String = make_item_key(world_seed, block_id, pos)
		if not collected_keys.has(key):
			ext_fg_blocks[pos] = block_id
			placed_total += 1
			if pos.x >= x_start and pos.x <= x_end:
				chunk_item_keys[pos] = key
				placed_in_chunk += 1

		if placed_total >= target_size:
			break

		var shuffled: Array[Vector2i] = offsets.duplicate()
		for i: int in range(shuffled.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: Vector2i = shuffled[i]
			shuffled[i] = shuffled[j]
			shuffled[j] = tmp

		for dir: Vector2i in shuffled:
			var nxt: Vector2i = pos + dir
			if not visited.has(nxt):
				visited[nxt] = true
				frontier.append(nxt)

	return Vector2i(placed_total, placed_in_chunk)


## Populates one chunk with seamless cross-border ore veins using order-independent suppression (thread-safe).
static func populate_chunk_ores(
	ext_fg_blocks: Dictionary,
	ext_surface_heights: PackedInt32Array,
	ctx: Dictionary,
	chunk_x: int,
	x_start: int,
	x_end: int,
	ext_x0: int,
	ext_x1: int,
	ext_carved_fg: Dictionary = {}
) -> Dictionary:
	var world_seed: int = int(ctx["seed"])
	var world_height: int = int(ctx["world_height"])
	var ore_halo: int = int(ctx.get("ore_halo_columns", 4))
	var spawn_radius: int = int(ctx.get("spawn_guarantee_radius_chunks", 2))
	var collected_keys: Dictionary = ctx.get("collected_keys", {})
	var rules_data: Array = ctx.get("ore_rules_data", [])
	var cave_wall_bonus: float = 0.0
	if bool(ctx.get("enable_caves", false)):
		cave_wall_bonus = float(ctx.get("cave_params", {}).get("cave_wall_ore_bonus", 0.0))

	var chunk_item_keys: Dictionary = {}
	var ore_counts: Dictionary = {}
	var vein_counts: Dictionary = {}

	for rule_var: Variant in rules_data:
		var rule_data: Dictionary = rule_var
		var block_id: String = String(rule_data["block_id"])
		var salt: int = int(rule_data["seed_salt"])
		var min_y: int = int(rule_data["min_y"])
		var max_y_cfg: int = int(rule_data["max_y"])
		var min_depth: int = int(rule_data["min_depth_below_surface"])
		var min_thresh: float = float(rule_data["min_density_threshold"])
		var peak_chance: float = float(rule_data["spawn_chance_at_peak"])
		var exponent: float = float(rule_data["density_exponent"])
		var min_vein_size: int = int(rule_data["min_vein_size"])
		var max_vein_size: int = int(rule_data["max_vein_size"])
		var spacing: int = int(rule_data["min_vein_spacing"])
		var min_guaranteed: int = int(rule_data["min_guaranteed_blocks"])

		var noise: FastNoiseLite = TerrainGenerator.build_noise_from_params(rule_data["density_noise_params"])
		var qualifying: Dictionary = {} # Vector2i -> int priority hash
		var candidates: Array[Dictionary] = []

		for x: int in range(ext_x0, ext_x1 + 1):
			var sy: int = ext_surface_heights[x - ext_x0]
			var max_y: int = mini(world_height - 2, mini(max_y_cfg, sy - min_depth))
			if max_y < min_y:
				continue
			var in_chunk: bool = x >= x_start and x <= x_end
			for y: int in range(min_y, max_y + 1):
				var pos := Vector2i(x, y)
				if ext_fg_blocks.get(pos, "") != "stone":
					continue
				var depth_w: float = _sample_rule_depth_weight(rule_data, y, sy)
				var d: float = 0.0
				if depth_w > 0.0:
					var regional: float = clampf((noise.get_noise_2d(float(x), float(y)) + 0.80) / 1.60, 0.0, 1.0)
					d = clampf(regional * depth_w, 0.0, 1.0)
				if cave_wall_bonus > 0.0 and not ext_carved_fg.is_empty() and _is_adjacent_to_cave(pos, ext_carved_fg):
					d = minf(1.0, d + cave_wall_bonus)
				if in_chunk:
					candidates.append({"pos": pos, "density": d})
				if d < min_thresh:
					continue
				var excess: float = clampf((d - min_thresh) / maxf(0.001, 1.0 - min_thresh), 0.0, 1.0)
				var chance: float = pow(excess, exponent) * peak_chance
				if _hash_unit_float(world_seed, salt, x, y) < chance:
					qualifying[pos] = _hash_int(world_seed, salt + 31, x, y)

		# Order-independent spatial suppression so veins never depend on chunk evaluation order.
		var surviving_origins: Array[Vector2i] = []
		var origin_x0: int = x_start - ore_halo
		var origin_x1: int = x_end + ore_halo
		var spacing_sq: int = spacing * spacing
		for pos: Vector2i in qualifying.keys():
			if pos.x < origin_x0 or pos.x > origin_x1:
				continue
			var suppressed: bool = false
			if spacing > 0:
				var pp: int = int(qualifying[pos])
				for dx: int in range(-spacing, spacing + 1):
					if suppressed:
						break
					for dy: int in range(-spacing, spacing + 1):
						if dx == 0 and dy == 0:
							continue
						if dx * dx + dy * dy >= spacing_sq:
							continue
						var q := Vector2i(pos.x + dx, pos.y + dy)
						if qualifying.has(q):
							var pq: int = int(qualifying[q])
							if pq > pp or (pq == pp and (q.x < pos.x or (q.x == pos.x and q.y < pos.y))):
								suppressed = true
								break
			if not suppressed:
				surviving_origins.append(pos)

		surviving_origins.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			if a.x != b.x:
				return a.x < b.x
			return a.y < b.y
		)

		var placed_in_chunk: int = 0
		var veins_in_chunk: int = 0
		var local_vein_seeds: Array[Vector2i] = []

		for origin: Vector2i in surviving_origins:
			var sy: int = ext_surface_heights[origin.x - ext_x0]
			var depth_w: float = _sample_rule_depth_weight(rule_data, origin.y, sy)
			var regional: float = clampf((noise.get_noise_2d(float(origin.x), float(origin.y)) + 0.80) / 1.60, 0.0, 1.0)
			var d: float = clampf(regional * depth_w, 0.0, 1.0)
			if cave_wall_bonus > 0.0 and not ext_carved_fg.is_empty() and _is_adjacent_to_cave(origin, ext_carved_fg):
				d = minf(1.0, d + cave_wall_bonus)
			var excess: float = clampf((d - min_thresh) / maxf(0.001, 1.0 - min_thresh), 0.0, 1.0)
			var size_roll: float = _hash_unit_float(world_seed, salt + 53, origin.x, origin.y)
			var size_t: float = clampf(lerpf(size_roll, excess, 0.45), 0.0, 1.0)
			var vein_size: int = clampi(roundi(lerpf(float(min_vein_size), float(max_vein_size), size_t)), 1, 16)
			var res: Vector2i = _grow_vein_chunk(
				origin, vein_size, rule_data, world_seed,
				x_start, x_end, ext_x0, ext_x1,
				ext_surface_heights, ext_fg_blocks, chunk_item_keys, collected_keys
			)
			if res.x > 0:
				local_vein_seeds.append(origin)
			if res.y > 0:
				placed_in_chunk += res.y
				veins_in_chunk += 1

		# Pass 2: Spawn-zone guarantee only (preserves rich/poor exploration regions elsewhere)
		if absi(chunk_x) <= spawn_radius and min_guaranteed > 0 and not candidates.is_empty():
			var span_chunks: int = spawn_radius * 2 + 1
			var chunk_quota: int = ceili(float(min_guaranteed) / float(span_chunks))
			if placed_in_chunk < chunk_quota:
				candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					var da: float = float(a["density"])
					var db: float = float(b["density"])
					if not is_equal_approx(da, db):
						return da > db
					var pa: Vector2i = a["pos"]
					var pb: Vector2i = b["pos"]
					if pa.x != pb.x:
						return pa.x < pb.x
					return pa.y < pb.y
				)
				for enforce_spacing: bool in [true, false]:
					if placed_in_chunk >= chunk_quota:
						break
					for cand: Dictionary in candidates:
						if placed_in_chunk >= chunk_quota:
							break
						var cpos: Vector2i = cand["pos"]
						if ext_fg_blocks.get(cpos, "") != "stone":
							continue
						if enforce_spacing and not _is_far_from_seeds(cpos, local_vein_seeds, spacing):
							continue
						var needed: int = chunk_quota - placed_in_chunk
						var vein_target: int = mini(max_vein_size, maxi(min_vein_size, needed))
						var res: Vector2i = _grow_vein_chunk(
							cpos, vein_target, rule_data, world_seed,
							x_start, x_end, ext_x0, ext_x1,
							ext_surface_heights, ext_fg_blocks, chunk_item_keys, collected_keys
						)
						if res.x > 0:
							local_vein_seeds.append(cpos)
						if res.y > 0:
							placed_in_chunk += res.y
							veins_in_chunk += 1

		ore_counts[block_id] = placed_in_chunk
		vein_counts[block_id] = veins_in_chunk

	return {
		"item_keys": chunk_item_keys,
		"ore_counts": ore_counts,
		"vein_counts": vein_counts,
	}
