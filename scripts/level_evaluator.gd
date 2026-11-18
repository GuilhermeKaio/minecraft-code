class_name LevelEvaluator
extends RefCounted
## Avalia a solucao do jogador ao fim de uma fase com base em corretude, eficiencia e estrutura.


static func evaluate(
	level: LevelDefinition,
	world: VoxelWorld,
	miner: MinerAgent,
	exec_res: Dictionary,
	initial_inventory: Dictionary = {}
) -> Dictionary:
	var checks: Array[Dictionary] = []
	var metrics: Dictionary = exec_res.get("metrics", {})
	var base_inv: Dictionary = initial_inventory if not initial_inventory.is_empty() else level.get_initial_inventory_copy()

	# 1. Verifica se o script executou sem erros
	var exec_ok: bool = bool(exec_res.get("ok", false))
	if not exec_ok:
		var err_line: int = int(exec_res.get("line", -1))
		var err_msg: String = String(exec_res.get("error", "Erro de execucao."))
		checks.append({
			"label": "Execucao do Script",
			"passed": false,
			"detail": "Linha %d: %s" % [err_line, err_msg] if err_line > 0 else err_msg,
		})
		return _build_result(false, 0, 0, level, checks, metrics, 0, 0, 0)

	checks.append({
		"label": "Execucao do Script",
		"passed": true,
		"detail": "Concluido sem erros (%d acoes)." % int(metrics.get("action_count", 0)),
	})

	# 2. Corretude: objetivos da fase
	var all_goals_met: bool = true

	if level.require_target_pos and miner != null:
		var dist: int = absi(miner.grid_pos.x - level.target_pos.x) + absi(miner.grid_pos.y - level.target_pos.y)
		var pos_ok: bool = dist <= level.target_pos_tolerance
		if not pos_ok:
			all_goals_met = false
		checks.append({
			"label": "Posicao Alvo",
			"passed": pos_ok,
			"detail": "Atual (%d, %d) / Esperado (%d, %d)" % [miner.grid_pos.x, miner.grid_pos.y, level.target_pos.x, level.target_pos.y],
		})

	for item_key: Variant in level.required_collected_items.keys():
		var item_name: String = str(item_key)
		var needed: int = int(level.required_collected_items[item_key])
		var start_qty: int = int(base_inv.get(item_name, 0))
		var end_qty: int = int(miner.inventory.get(item_name, 0)) if miner != null else 0
		var gained: int = end_qty - start_qty
		var item_ok: bool = gained >= needed
		if not item_ok:
			all_goals_met = false
		checks.append({
			"label": "Coletar %s" % item_name.capitalize(),
			"passed": item_ok,
			"detail": "%d / %d coletado(s)" % [maxi(0, gained), needed],
		})

	for pos_key: Variant in level.required_placed_blocks.keys():
		if not (pos_key is Vector2i):
			continue
		var pos: Vector2i = pos_key as Vector2i
		var expected: String = str(level.required_placed_blocks[pos_key]).strip_edges().to_lower()
		var actual: String = world.get_block(pos) if world != null else "air"
		var block_ok: bool = false
		if expected == "any" or expected == "":
			block_ok = world != null and world.is_solid(pos)
		else:
			block_ok = actual == expected
		if not block_ok:
			all_goals_met = false
		checks.append({
			"label": "Bloco em (%d, %d)" % [pos.x, pos.y],
			"passed": block_ok,
			"detail": "Atual: %s / Esperado: %s" % [actual, expected if expected != "" else "any"],
		})

	if not all_goals_met:
		return _build_result(false, 0, 0, level, checks, metrics, 0, 0, 0)

	# 3. Pontuacao (somente quando todos os objetivos foram cumpridos)
	var correctness_pts: int = level.weight_correctness
	var efficiency_pts: int = _score_efficiency(level, metrics)
	var structure_pts: int = _score_structure(level, metrics, checks)

	var raw_total: int = correctness_pts + efficiency_pts + structure_pts
	var weight_sum: int = maxi(1, level.get_total_weight())
	var score: int = clampi(roundi(float(raw_total) * 100.0 / float(weight_sum)), 0, 100)
	var stars: int = _score_to_stars(score)

	return _build_result(true, score, stars, level, checks, metrics, correctness_pts, efficiency_pts, structure_pts)


static func _score_efficiency(level: LevelDefinition, metrics: Dictionary) -> int:
	var actions: int = int(metrics.get("action_count", 0))
	var max_pts: int = level.weight_efficiency
	if actions <= level.par_actions:
		return max_pts
	if actions >= level.max_actions:
		return 0
	var span: int = maxi(1, level.max_actions - level.par_actions)
	var ratio: float = 1.0 - float(actions - level.par_actions) / float(span)
	return clampi(roundi(float(max_pts) * ratio), 0, max_pts)


static func _score_structure(level: LevelDefinition, metrics: Dictionary, checks: Array[Dictionary]) -> int:
	var max_pts: int = level.weight_structure
	if max_pts <= 0:
		return 0

	var lines: int = int(metrics.get("effective_lines", 0))
	var used_constructs: Array = metrics.get("constructs_used", [])
	var req_constructs: Array[String] = level.required_constructs

	var has_req_constructs: bool = not req_constructs.is_empty()
	var line_weight: float = float(max_pts) * (0.6 if has_req_constructs else 1.0)
	var construct_weight: float = float(max_pts) - line_weight

	var line_ratio: float = 1.0
	if lines > level.par_lines:
		line_ratio = clampf(1.0 - float(lines - level.par_lines) / float(maxi(1, level.par_lines)), 0.0, 1.0)
	var line_pts: float = line_weight * line_ratio

	var construct_pts: float = construct_weight
	if has_req_constructs:
		var matched: int = 0
		var missing: PackedStringArray = PackedStringArray()
		for req: String in req_constructs:
			if req in used_constructs:
				matched += 1
			else:
				missing.append(req)
		construct_pts = construct_weight * (float(matched) / float(req_constructs.size()))
		checks.append({
			"label": "Estruturas de Codigo",
			"passed": missing.is_empty(),
			"detail": "Todas usadas (%s)" % ", ".join(req_constructs) if missing.is_empty() else "Faltou usar: %s" % ", ".join(missing),
		})

	return clampi(roundi(line_pts + construct_pts), 0, max_pts)


static func _score_to_stars(score: int) -> int:
	if score >= 90:
		return 3
	if score >= 70:
		return 2
	return 1


static func _build_result(
	passed: bool,
	score: int,
	stars: int,
	level: LevelDefinition,
	checks: Array[Dictionary],
	metrics: Dictionary,
	correctness_pts: int,
	efficiency_pts: int,
	structure_pts: int
) -> Dictionary:
	var summary: String = "Fase concluida! Nota %d/100 (%d estrela%s)." % [score, stars, "" if stars == 1 else "s"] if passed else "Objetivo nao atingido. Veja os detalhes abaixo."
	return {
		"passed": passed,
		"score": score,
		"stars": stars,
		"summary": summary,
		"metrics": metrics,
		"breakdown": {
			"correctness": correctness_pts,
			"max_correctness": level.weight_correctness,
			"efficiency": efficiency_pts,
			"max_efficiency": level.weight_efficiency,
			"structure": structure_pts,
			"max_structure": level.weight_structure,
		},
		"checks": checks,
	}
