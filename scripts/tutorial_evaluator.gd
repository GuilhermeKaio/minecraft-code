class_name TutorialEvaluator
extends RefCounted
## Evaluates a TutorialTask against the current VoxelWorld, MinerAgent, and MiniScript metrics.

const BLOCK_DISPLAY_NAMES: Dictionary = {
	"dirt": "Terra",
	"stone": "Pedra",
	"cobblestone": "Pedregulho",
	"obsidian": "Obsidiana",
	"grass": "Grama",
	"wood": "Madeira",
	"leaves": "Folhas",
	"iron": "Ferro",
	"gold": "Ouro",
	"diamond": "Diamante",
	"water": "Água",
	"lava": "Lava",
	"bedrock": "Bedrock",
}

const CONSTRUCT_DISPLAY_NAMES: Dictionary = {
	"for": "loop for",
	"while": "loop while",
	"if": "condicional if",
	"func_def": "função (func/def)",
}


## Evaluates live or final task state and returns checklist items and 3D marker metadata.
static func evaluate_task(
	task: TutorialTask,
	world: VoxelWorld,
	miner: MinerAgent,
	context: Dictionary,
	metrics: Dictionary = {},
	exec_res: Dictionary = {},
	code_language: int = MiniScriptLanguage.CodeLanguage.PT
) -> Dictionary:
	var checks: Array[Dictionary] = []
	var unsatisfied_placed_cells: Array[Vector2i] = []
	var target_pos_met: bool = true

	if task == null:
		return {
			"passed": false,
			"checks": checks,
			"unsatisfied_placed_cells": unsatisfied_placed_cells,
			"target_pos_met": false,
		}

	var all_passed: bool = true

	if not exec_res.is_empty() and not bool(exec_res.get("ok", true)):
		var err_line: int = int(exec_res.get("line", -1))
		var err_msg: String = String(exec_res.get("error", "Erro de execução."))
		checks.append({
			"id": "script_error",
			"label": "Execução do Script",
			"detail": "Linha %d: %s" % [err_line, err_msg] if err_line > 0 else err_msg,
			"passed": false,
		})
		all_passed = false

	var start_pos: Vector2i = context.get("start_pos", miner.grid_pos if miner else Vector2i.ZERO) as Vector2i
	var start_inv: Dictionary = context.get("start_inventory", {}) as Dictionary

	if task.require_target_pos:
		var m_pos: Vector2i = miner.grid_pos if miner else Vector2i.ZERO
		var dist: int = absi(m_pos.x - task.target_pos.x) + absi(m_pos.y - task.target_pos.y)
		var pos_ok: bool = miner != null and dist <= task.target_pos_tolerance
		target_pos_met = pos_ok
		if not pos_ok:
			all_passed = false
		checks.append({
			"id": "target_pos",
			"label": "Chegar em (%d, %d)" % [task.target_pos.x, task.target_pos.y],
			"detail": "Atual: (%d, %d)" % [m_pos.x, m_pos.y],
			"passed": pos_ok,
		})

	if task.require_min_delta_x:
		var m_pos: Vector2i = miner.grid_pos if miner else start_pos
		var delta_x: int = m_pos.x - start_pos.x
		var dx_ok: bool = miner != null and delta_x >= task.target_min_delta_x
		if not dx_ok:
			all_passed = false
		checks.append({
			"id": "min_delta_x",
			"label": "Avançar %d blocos à direita" % task.target_min_delta_x,
			"detail": "%d / %d" % [maxi(0, delta_x), task.target_min_delta_x],
			"passed": dx_ok,
		})

	if task.require_min_y:
		var cur_y: int = miner.grid_pos.y if miner else 0
		var min_y_ok: bool = miner != null and cur_y >= task.target_min_y
		if not min_y_ok:
			all_passed = false
		checks.append({
			"id": "min_y",
			"label": "Subir até Y ≥ %d" % task.target_min_y,
			"detail": "Y atual: %d" % cur_y,
			"passed": min_y_ok,
		})

	if task.require_max_y:
		var cur_y: int = miner.grid_pos.y if miner else 999
		var max_y_ok: bool = miner != null and cur_y <= task.target_max_y
		if not max_y_ok:
			all_passed = false
		checks.append({
			"id": "max_y",
			"label": "Descer até Y ≤ %d" % task.target_max_y,
			"detail": "Y atual: %d" % cur_y,
			"passed": max_y_ok,
		})

	if task.require_surface_reached:
		var cur_pos: Vector2i = miner.grid_pos if miner else Vector2i.ZERO
		var surf_y: int = VoxelWorld.BASE_SURFACE_Y
		if world != null and world.is_procedural_world:
			surf_y = world.get_surface_y(cur_pos.x)
		var target_surf_y: int = surf_y + 1
		var surf_ok: bool = miner != null and cur_pos.y >= target_surf_y
		if not surf_ok:
			all_passed = false
		checks.append({
			"id": "surface_reached",
			"label": "Alcançar a superfície",
			"detail": "Y atual: %d / Superfície: %d" % [cur_pos.y, target_surf_y],
			"passed": surf_ok,
		})

	for item_key: Variant in task.required_collected_items.keys():
		var item_name: String = str(item_key)
		var needed: int = int(task.required_collected_items[item_key])
		var start_qty: int = int(start_inv.get(item_name, 0))
		var end_qty: int = int(miner.inventory.get(item_name, 0)) if miner != null else 0
		var gained: int = maxi(0, end_qty - start_qty)
		var item_ok: bool = gained >= needed
		if not item_ok:
			all_passed = false
		var display_name: String = String(BLOCK_DISPLAY_NAMES.get(item_name, item_name.capitalize()))
		checks.append({
			"id": "collect_" + item_name,
			"label": "Coletar %s" % display_name,
			"detail": "%d / %d" % [mini(gained, needed), needed],
			"passed": item_ok,
		})

	if not task.required_placed_blocks.is_empty():
		var total_cells: int = 0
		var satisfied_cells: int = 0
		var single_target_label: String = ""
		for pos_key: Variant in task.required_placed_blocks.keys():
			if not (pos_key is Vector2i):
				continue
			total_cells += 1
			var pos: Vector2i = pos_key as Vector2i
			var expected: String = str(task.required_placed_blocks[pos_key]).strip_edges().to_lower()
			var actual: String = world.get_block(pos) if world != null else "air"
			var cell_ok: bool = false
			if expected == "any" or expected == "":
				cell_ok = world != null and world.is_solid(pos)
			else:
				cell_ok = actual == expected
			if cell_ok:
				satisfied_cells += 1
			else:
				unsatisfied_placed_cells.append(pos)
			if total_cells == 1:
				var exp_name: String = "qualquer bloco" if (expected == "any" or expected == "") else String(BLOCK_DISPLAY_NAMES.get(expected, expected))
				single_target_label = "Colocar %s em (%d, %d)" % [exp_name, pos.x, pos.y]

		if total_cells > 0:
			var placed_ok: bool = satisfied_cells == total_cells
			if not placed_ok:
				all_passed = false
			var lbl: String = single_target_label if total_cells == 1 else "Construir nos alvos marcados"
			checks.append({
				"id": "placed_blocks",
				"label": lbl,
				"detail": "%d / %d" % [satisfied_cells, total_cells],
				"passed": placed_ok,
			})

	if task.min_blocks_mined > 0:
		var mined_count: int = int(metrics.get("blocks_mined", 0))
		var mined_ok: bool = mined_count >= task.min_blocks_mined
		if not mined_ok:
			all_passed = false
		checks.append({
			"id": "min_blocks_mined",
			"label": "Minerar pelo menos %d blocos" % task.min_blocks_mined,
			"detail": "%d / %d" % [mini(mined_count, task.min_blocks_mined), task.min_blocks_mined],
			"passed": mined_ok,
		})

	if task.min_blocks_placed > 0:
		var placed_count: int = int(metrics.get("blocks_placed", 0))
		var p_ok: bool = placed_count >= task.min_blocks_placed
		if not p_ok:
			all_passed = false
		checks.append({
			"id": "min_blocks_placed",
			"label": "Posicionar pelo menos %d blocos" % task.min_blocks_placed,
			"detail": "%d / %d" % [mini(placed_count, task.min_blocks_placed), task.min_blocks_placed],
			"passed": p_ok,
		})

	if not task.required_constructs.is_empty():
		var used_constructs: Array = metrics.get("constructs_used", [])
		for req: String in task.required_constructs:
			var c_ok: bool = req in used_constructs
			if not c_ok:
				all_passed = false
			var c_name: String = MiniScriptLanguage.get_construct_display_name(req, code_language)
			checks.append({
				"id": "construct_" + req,
				"label": "Usar %s" % c_name,
				"detail": "OK" if c_ok else "Pendente",
				"passed": c_ok,
			})

	if not task.required_commands.is_empty():
		var used_cmds: Array = metrics.get("commands_used", [])
		for cmd: String in task.required_commands:
			var cmd_ok: bool = cmd in used_cmds
			if not cmd_ok:
				all_passed = false
			var cmd_display: String = MiniScriptLanguage.get_builtin_display_name(cmd, code_language)
			checks.append({
				"id": "cmd_" + cmd,
				"label": "Usar %s()" % cmd_display,
				"detail": "OK" if cmd_ok else "Pendente",
				"passed": cmd_ok,
			})

	return {
		"passed": all_passed,
		"checks": checks,
		"unsatisfied_placed_cells": unsatisfied_placed_cells,
		"target_pos_met": target_pos_met,
	}
