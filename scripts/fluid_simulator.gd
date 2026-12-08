class_name FluidSimulator
extends RefCounted
## Simulates 2.5D grid water and lava flow, draining, infinite sources, and water-lava reactions.

const STATE_SOURCE: int = 0
const STATE_FALLING_FLAG: int = 16
const LEVEL_MASK: int = 15
const MAX_CELLS_PER_TICK: int = 256
const MAX_TICKS_PER_FRAME: int = 3

const ORTHO_DIRS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
]

const LATERAL_DIRS: Array[Vector2i] = [
	Vector2i(-1, 0),
	Vector2i(1, 0),
]

var _world: VoxelWorld
var _active_cells: Dictionary = {
	"water": {},
	"lava": {},
}
var _timers: Dictionary = {
	"water": 0.0,
	"lava": 0.0,
}


func _init(world: VoxelWorld) -> void:
	_world = world


static func is_source_state(state: int) -> bool:
	return state == STATE_SOURCE


static func is_falling_state(state: int) -> bool:
	return (state & STATE_FALLING_FLAG) != 0


static func get_effective_level(state: int) -> int:
	return state & LEVEL_MASK


static func make_flowing_state(level: int) -> int:
	return clampi(level, 1, LEVEL_MASK)


static func compute_fill_height(state: int, max_spread: int, same_fluid_above: bool) -> float:
	if same_fluid_above or is_falling_state(state):
		return 1.0
	if is_source_state(state):
		return 0.88
	var lvl: int = clampi(get_effective_level(state), 1, maxi(1, max_spread))
	return lerpf(0.78, 0.16, float(lvl - 1) / float(maxi(1, max_spread - 1)))


## Clears all pending fluid cells and accumulated timers.
func reset() -> void:
	(_active_cells["water"] as Dictionary).clear()
	(_active_cells["lava"] as Dictionary).clear()
	_timers["water"] = 0.0
	_timers["lava"] = 0.0


## Queues `pos` and its 4 orthogonal neighbors for fluid updates if any loaded cell holds water or lava.
func notify_cell_changed(pos: Vector2i) -> void:
	if _world == null:
		return
	_try_enqueue_if_fluid(pos)
	for dir: Vector2i in ORTHO_DIRS:
		_try_enqueue_if_fluid(pos + dir)


func _try_enqueue_if_fluid(pos: Vector2i) -> void:
	if not _world.is_pos_in_bounds(pos):
		return
	var btype: String = _world.get_block_no_load(pos)
	if _active_cells.has(btype):
		(_active_cells[btype] as Dictionary)[pos] = true


## Queues only unsettled fluid cells from `cells` so calm enclosed lakes stay idle.
func enqueue_unsettled_in_cells(cells: Dictionary) -> void:
	if _world == null or cells.is_empty():
		return
	for pos_var: Variant in cells.keys():
		if not (pos_var is Vector2i):
			continue
		var pos: Vector2i = pos_var as Vector2i
		var btype: String = str(cells[pos])
		if not _active_cells.has(btype):
			continue
		var def: BlockDefinition = _world.get_block_definition(btype)
		var max_spread: int = def.fluid_max_spread if def != null else 7
		var my_state: int = _world.get_fluid_state_no_load(pos)
		if not is_source_state(my_state):
			(_active_cells[btype] as Dictionary)[pos] = true
			continue

		var other_fluid: String = "lava" if btype == "water" else "water"
		var unsettled: bool = false

		# Check adjacent reaction with opposite fluid
		for dir: Vector2i in ORTHO_DIRS:
			var npos: Vector2i = pos + dir
			if _world.is_pos_in_bounds(npos) and _world.get_block_no_load(npos) == other_fluid:
				unsettled = true
				break

		# Check downward flow opportunity
		if not unsettled:
			var below: Vector2i = pos + Vector2i(0, -1)
			if below.y >= 1 and _world.is_pos_editable(below):
				var below_type: String = _world.get_block_no_load(below)
				if below_type == "air":
					unsettled = true
				elif below_type == btype:
					var below_state: int = _world.get_fluid_state_no_load(below)
					if not is_source_state(below_state) and not is_falling_state(below_state):
						unsettled = true

		# Check lateral spread opportunity
		if not unsettled and _can_spread_laterally(pos, btype):
			var next_lvl: int = get_effective_level(my_state) + 1
			if next_lvl <= max_spread:
				for dir: Vector2i in LATERAL_DIRS:
					var side: Vector2i = pos + dir
					if not _world.is_pos_editable(side):
						continue
					var side_type: String = _world.get_block_no_load(side)
					if side_type == "air":
						unsettled = true
						break
					elif side_type == btype:
						var side_state: int = _world.get_fluid_state_no_load(side)
						if not is_source_state(side_state) and not is_falling_state(side_state) and get_effective_level(side_state) > next_lvl:
							unsettled = true
							break

		if unsettled:
			(_active_cells[btype] as Dictionary)[pos] = true


## Removes queued fluid cells inside an unloaded chunk horizontal span `[x_start .. x_end]`.
func purge_x_range(x_start: int, x_end: int) -> void:
	for fluid_type: String in _active_cells.keys():
		var queue_dict: Dictionary = _active_cells[fluid_type]
		var to_remove: Array[Vector2i] = []
		for pos_var: Variant in queue_dict.keys():
			if pos_var is Vector2i:
				var p: Vector2i = pos_var as Vector2i
				if p.x >= x_start and p.x <= x_end:
					to_remove.append(p)
		for p: Vector2i in to_remove:
			queue_dict.erase(p)


## Returns true when any fluid cell is currently queued for simulation.
func has_active_work() -> bool:
	return not (_active_cells["water"] as Dictionary).is_empty() or not (_active_cells["lava"] as Dictionary).is_empty()


## Advances fluid timers and executes up to MAX_TICKS_PER_FRAME discrete ticks per fluid.
func process(delta: float, speed_mult: float) -> bool:
	if _world == null:
		return false
	var clamped_speed: float = clampf(speed_mult, 0.25, 6.0)
	var changed: bool = false

	for fluid_type: String in ["water", "lava"]:
		var queue_dict: Dictionary = _active_cells[fluid_type]
		if queue_dict.is_empty():
			_timers[fluid_type] = 0.0
			continue

		var def: BlockDefinition = _world.get_block_definition(fluid_type)
		var base_interval: float = def.fluid_flow_interval if def != null else (0.25 if fluid_type == "water" else 0.75)
		var eff_interval: float = maxf(0.02, base_interval / clamped_speed)

		_timers[fluid_type] = float(_timers[fluid_type]) + delta
		var ticks: int = 0
		while float(_timers[fluid_type]) >= eff_interval and ticks < MAX_TICKS_PER_FRAME:
			_timers[fluid_type] = float(_timers[fluid_type]) - eff_interval
			ticks += 1
			if step_fluid(fluid_type):
				changed = true
			if queue_dict.is_empty():
				_timers[fluid_type] = 0.0
				break

	return changed


## Executes one deterministic simulation tick for `fluid_type` and returns true if any cell mutated.
func step_fluid(fluid_type: String) -> bool:
	if _world == null or not _active_cells.has(fluid_type):
		return false
	var queue_dict: Dictionary = _active_cells[fluid_type]
	if queue_dict.is_empty():
		return false

	var def: BlockDefinition = _world.get_block_definition(fluid_type)
	var max_spread: int = def.fluid_max_spread if def != null else (7 if fluid_type == "water" else 3)
	var other_fluid: String = "lava" if fluid_type == "water" else "water"

	var all_queued: Array = queue_dict.keys()
	all_queued.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y > b.y
		return a.x < b.x
	)

	var batch_count: int = mini(all_queued.size(), MAX_CELLS_PER_TICK)
	var batch: Array[Vector2i] = []
	batch.resize(batch_count)
	for i: int in range(batch_count):
		var p: Vector2i = all_queued[i] as Vector2i
		batch[i] = p
		queue_dict.erase(p)

	_world.begin_fluid_batch()

	# Phase A: Contact Reactions (Water + Lava -> Obsidian / Stone / Cobblestone)
	for pos: Vector2i in batch:
		if not _world.is_pos_in_bounds(pos) or _world.get_block_no_load(pos) != fluid_type:
			continue
		for dir: Vector2i in ORTHO_DIRS:
			var npos: Vector2i = pos + dir
			if not _world.is_pos_in_bounds(npos):
				continue
			if _world.get_block_no_load(npos) == other_fluid:
				if fluid_type == "lava":
					_apply_reaction(npos, pos, npos == pos + Vector2i(0, -1))
				else:
					_apply_reaction(pos, npos, npos == pos + Vector2i(0, 1))
				if _world.get_block_no_load(pos) != fluid_type:
					break

	# Phase B: Level Recomputation, Infinite Water Source & Draining (Double-Buffered Snapshot)
	var snap_type: Dictionary = {}
	var snap_state: Dictionary = {}
	for pos: Vector2i in batch:
		if not _world.is_pos_in_bounds(pos):
			continue
		_snapshot_cell(pos, snap_type, snap_state)
		for dir: Vector2i in ORTHO_DIRS:
			var npos: Vector2i = pos + dir
			if _world.is_pos_in_bounds(npos):
				_snapshot_cell(npos, snap_type, snap_state)

	var updates: Dictionary = {} # Vector2i -> int (-1 means clear to air)
	for pos: Vector2i in batch:
		if snap_type.get(pos, "air") != fluid_type:
			continue
		var cur_state: int = int(snap_state.get(pos, STATE_SOURCE))
		if is_source_state(cur_state):
			continue

		# Minecraft-style infinite water source: two adjacent horizontal sources over solid/source support
		if fluid_type == "water":
			var left_p: Vector2i = pos + Vector2i(-1, 0)
			var right_p: Vector2i = pos + Vector2i(1, 0)
			if snap_type.get(left_p, "air") == "water" and snap_type.get(right_p, "air") == "water":
				if is_source_state(int(snap_state.get(left_p, -1))) and is_source_state(int(snap_state.get(right_p, -1))):
					if _can_spread_laterally_from_snap(pos, "water", snap_type, snap_state):
						updates[pos] = STATE_SOURCE
						continue

		var above_p: Vector2i = pos + Vector2i(0, 1)
		var desired: int = -1
		if snap_type.get(above_p, "air") == fluid_type:
			desired = STATE_FALLING_FLAG
		else:
			var best_lvl: int = 999
			for dir: Vector2i in LATERAL_DIRS:
				var npos: Vector2i = pos + dir
				if snap_type.get(npos, "air") == fluid_type:
					if _can_spread_laterally_from_snap(npos, fluid_type, snap_type, snap_state):
						var n_lvl: int = get_effective_level(int(snap_state.get(npos, STATE_SOURCE)))
						if n_lvl < best_lvl:
							best_lvl = n_lvl
			var desired_lvl: int = best_lvl + 1
			if desired_lvl <= max_spread:
				desired = make_flowing_state(desired_lvl)

		if desired == -1:
			if is_falling_state(cur_state):
				updates[pos] = -1
			else:
				var next_decay: int = get_effective_level(cur_state) + 1
				updates[pos] = -1 if next_decay > max_spread else make_flowing_state(next_decay)
		elif desired != cur_state:
			if not is_falling_state(cur_state) and not is_falling_state(desired) and get_effective_level(desired) > get_effective_level(cur_state):
				var next_l: int = get_effective_level(cur_state) + 1
				updates[pos] = -1 if next_l > max_spread else make_flowing_state(next_l)
			else:
				updates[pos] = desired

	for pos_var: Variant in updates.keys():
		var pos: Vector2i = pos_var as Vector2i
		var new_state: int = int(updates[pos])
		if new_state == -1:
			_world.set_block_from_fluid(pos, "air")
		else:
			_world.set_fluid_cell_from_sim(pos, fluid_type, new_state)
		notify_cell_changed(pos)

	# Phase C: Outward Flow Propagation (Downward Gravity + Lateral Spread)
	for pos: Vector2i in batch:
		if not _world.is_pos_in_bounds(pos) or _world.get_block_no_load(pos) != fluid_type:
			continue
		var cur_state: int = _world.get_fluid_state_no_load(pos)

		# 1. Downward gravity
		var down: Vector2i = pos + Vector2i(0, -1)
		if down.y >= 1 and _world.is_pos_editable(down):
			var down_type: String = _world.get_block_no_load(down)
			if down_type == "air":
				_world.set_fluid_cell_from_sim(down, fluid_type, STATE_FALLING_FLAG)
				notify_cell_changed(down)
			elif down_type == fluid_type:
				var down_state: int = _world.get_fluid_state_no_load(down)
				if not is_source_state(down_state) and not is_falling_state(down_state):
					_world.set_fluid_cell_from_sim(down, fluid_type, STATE_FALLING_FLAG)
					notify_cell_changed(down)
			elif down_type == other_fluid:
				if fluid_type == "lava":
					_apply_reaction(down, pos, true)
				else:
					_apply_reaction(pos, down, false)

		# 2. Lateral spread when supported
		if _world.get_block_no_load(pos) != fluid_type:
			continue
		if not _can_spread_laterally(pos, fluid_type):
			continue
		var next_level: int = get_effective_level(cur_state) + 1
		if next_level > max_spread:
			continue

		for dir: Vector2i in LATERAL_DIRS:
			var side: Vector2i = pos + dir
			if not _world.is_pos_editable(side):
				continue
			var side_type: String = _world.get_block_no_load(side)
			if side_type == "air":
				_world.set_fluid_cell_from_sim(side, fluid_type, make_flowing_state(next_level))
				notify_cell_changed(side)
			elif side_type == fluid_type:
				var side_state: int = _world.get_fluid_state_no_load(side)
				if not is_source_state(side_state) and not is_falling_state(side_state) and get_effective_level(side_state) > next_level:
					_world.set_fluid_cell_from_sim(side, fluid_type, make_flowing_state(next_level))
					notify_cell_changed(side)
			elif side_type == other_fluid:
				if fluid_type == "water":
					_apply_reaction(pos, side, false)
				else:
					_apply_reaction(side, pos, false)

	return _world.end_fluid_batch()


func _snapshot_cell(pos: Vector2i, snap_type: Dictionary, snap_state: Dictionary) -> void:
	if snap_type.has(pos):
		return
	var btype: String = _world.get_block_no_load(pos)
	snap_type[pos] = btype
	if _active_cells.has(btype):
		snap_state[pos] = _world.get_fluid_state_no_load(pos)


func _can_spread_laterally(pos: Vector2i, fluid_type: String) -> bool:
	var below: Vector2i = pos + Vector2i(0, -1)
	if below.y < 0:
		return true
	if not _world.is_pos_in_bounds(below):
		return false
	var below_type: String = _world.get_block_no_load(below)
	if _world.is_block_type_solid(below_type):
		return true
	if below_type == fluid_type and is_source_state(_world.get_fluid_state_no_load(below)):
		return true
	return false


func _can_spread_laterally_from_snap(pos: Vector2i, fluid_type: String, snap_type: Dictionary, snap_state: Dictionary) -> bool:
	var below: Vector2i = pos + Vector2i(0, -1)
	if below.y < 0:
		return true
	if not snap_type.has(below):
		return _can_spread_laterally(pos, fluid_type)
	var below_type: String = str(snap_type[below])
	if _world.is_block_type_solid(below_type):
		return true
	if below_type == fluid_type and is_source_state(int(snap_state.get(below, -1))):
		return true
	return false


func _apply_reaction(water_pos: Vector2i, lava_pos: Vector2i, lava_is_above_water: bool) -> void:
	if _world.get_block_no_load(water_pos) != "water" or _world.get_block_no_load(lava_pos) != "lava":
		return
	var lava_state: int = _world.get_fluid_state_no_load(lava_pos)
	if is_source_state(lava_state):
		_world.set_block_from_fluid(lava_pos, "obsidian")
		_world.emit_fluid_reaction(lava_pos, "obsidian")
		notify_cell_changed(lava_pos)
	elif lava_is_above_water:
		_world.set_block_from_fluid(water_pos, "stone")
		_world.emit_fluid_reaction(water_pos, "stone")
		notify_cell_changed(water_pos)
	else:
		_world.set_block_from_fluid(lava_pos, "cobblestone")
		_world.emit_fluid_reaction(lava_pos, "cobblestone")
		notify_cell_changed(lava_pos)
