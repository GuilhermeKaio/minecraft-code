class_name MinerAgent
extends Node3D

signal state_changed
signal hazard_hit(hazard_type: String, pos: Vector2i)

const HEIGHT_BLOCKS: int = 2
const BASE_STEP_DURATION: float = 0.42
const MINE_HIT_INTERVAL_1X: float = 0.28

var world: VoxelWorld
var grid_pos: Vector2i = VoxelWorld.SPAWN_POS
var facing: int = 1 # 1 = Right (+X), -1 = Left (-X)
var inventory: Dictionary = {}
var step_duration: float = BASE_STEP_DURATION
var is_hazard_triggered: bool = false
var last_hazard_type: String = ""

var _visual_root: Node3D
var _character_model: Node3D
var _anim_player: AnimationPlayer
var _head_pivot: Node3D
var _tool_pivot: Node3D
var _active_tween: Tween
var _hit_tween: Tween
var _block_shake_tween: Tween
var _active_mining_target: Vector2i = Vector2i(-1, -1)
var _reset_token: int = 0


func _ready() -> void:
	_build_visual_mesh()
	reset_state(VoxelWorld.SPAWN_POS)


func _build_visual_mesh() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)

	if ResourceLoader.exists("res://assets/characters/character-b.glb"):
		var char_scene: PackedScene = load("res://assets/characters/character-b.glb") as PackedScene
		if char_scene != null:
			_character_model = char_scene.instantiate() as Node3D
			_character_model.name = "CharacterModel"
			# The Kenney character is ~2.0 units tall with feet at Y = 0.0.
			# Scale to 0.5 so it fits nicely with feet at the bottom of the cell (Y = -0.5).
			_character_model.scale = Vector3(0.5, 0.5, 0.5)
			_character_model.position = Vector3(0.0, -0.5, 0.0)
			_visual_root.add_child(_character_model)
			_anim_player = _find_animation_player(_character_model)
			_play_anim("idle")
			return

	# Fallback procedural whitebox mesh if model is missing
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.56, 0.50, 0.46)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.95, 0.45, 0.18) # Vibrant orange suit
	body_mat.roughness = 0.7
	var body_inst := MeshInstance3D.new()
	body_inst.mesh = body_mesh
	body_inst.material_override = body_mat
	body_inst.position = Vector3(0.0, -0.18, 0.0)
	_visual_root.add_child(body_inst)

	# Head pivot (rotates slightly toward facing direction)
	_head_pivot = Node3D.new()
	_head_pivot.position = Vector3(0.0, 0.24, 0.0)
	_visual_root.add_child(_head_pivot)

	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.50, 0.38, 0.48)
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.98, 0.80, 0.22) # Miner helmet yellow
	head_mat.roughness = 0.5
	var head_inst := MeshInstance3D.new()
	head_inst.mesh = head_mesh
	head_inst.material_override = head_mat
	_head_pivot.add_child(head_inst)

	# Visor / Eyes on the +X face of _head_pivot (flipped when facing = -1)
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.08, 0.14, 0.34)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.12, 0.16, 0.22)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.25, 0.85, 1.0)
	visor_mat.emission_energy_multiplier = 0.6
	var visor_inst := MeshInstance3D.new()
	visor_inst.mesh = visor_mesh
	visor_inst.material_override = visor_mat
	visor_inst.position = Vector3(0.24, -0.02, 0.0)
	_head_pivot.add_child(visor_inst)

	# Simple pickaxe/arm indicator
	_tool_pivot = Node3D.new()
	_tool_pivot.position = Vector3(0.0, -0.12, 0.28)
	_visual_root.add_child(_tool_pivot)

	var tool_mesh := BoxMesh.new()
	tool_mesh.size = Vector3(0.36, 0.10, 0.10)
	var tool_mat := StandardMaterial3D.new()
	tool_mat.albedo_color = Color(0.20, 0.86, 0.94)
	var tool_inst := MeshInstance3D.new()
	tool_inst.mesh = tool_mesh
	tool_inst.material_override = tool_mat
	tool_inst.position = Vector3(0.22, 0.0, 0.0)
	_tool_pivot.add_child(tool_inst)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null


func _play_anim(anim_name: String, custom_speed: float = 1.0, force_restart: bool = false) -> void:
	if _anim_player == null:
		return
	var resolved_name: String = ""
	if _anim_player.has_animation(anim_name):
		resolved_name = anim_name
	elif _anim_player.has_animation("default/" + anim_name):
		resolved_name = "default/" + anim_name
	if resolved_name == "":
		return
	if force_restart:
		_anim_player.play(resolved_name, 0.05, custom_speed)
		_anim_player.seek(0.0, true)
	elif _anim_player.current_animation != resolved_name or not _anim_player.is_playing():
		_anim_player.play(resolved_name, 0.1, custom_speed)


func _kill_active_tween() -> void:
	var tw: Tween = _active_tween
	_active_tween = null
	if tw and tw.is_valid():
		tw.finished.emit()
		if tw.is_valid():
			tw.kill()


func _kill_mining_tweens() -> void:
	if _hit_tween and _hit_tween.is_valid():
		_hit_tween.kill()
	_hit_tween = null
	if _block_shake_tween and _block_shake_tween.is_valid():
		_block_shake_tween.kill()
	_block_shake_tween = null


## Cancels any ongoing movement or progressive mining action and cleans up block crack overlays.
func cancel_active_action() -> void:
	_reset_token += 1
	_kill_active_tween()
	_kill_mining_tweens()
	if _active_mining_target != Vector2i(-1, -1):
		if world != null:
			world.clear_block_crack(_active_mining_target, true)
		_active_mining_target = Vector2i(-1, -1)
	if _visual_root:
		_visual_root.position = Vector3.ZERO
		_visual_root.scale = Vector3.ONE
	_play_anim("idle")


func reset_state(spawn_pos: Vector2i = VoxelWorld.SPAWN_POS, initial_inv: Dictionary = {}) -> void:
	cancel_active_action()
	grid_pos = spawn_pos
	facing = 1
	is_hazard_triggered = false
	last_hazard_type = ""
	if initial_inv.is_empty():
		inventory = {
			"dirt": 10,
			"stone": 10,
			"wood": 5,
			"iron": 0,
			"gold": 0,
			"diamond": 0,
		}
	else:
		inventory = initial_inv.duplicate(true)
	position = _grid_to_render_pos(grid_pos)
	_update_facing_visual()
	_play_anim("idle")
	_sync_world_streaming(true)
	state_changed.emit()


func _grid_to_render_pos(g: Vector2i) -> Vector3:
	if world != null:
		return world.grid_to_world(g, 0.0)
	return Vector3(float(g.x), float(g.y), 0.0)


## Returns true while a movement tween or progressive mining loop is actively running.
func is_animating_action() -> bool:
	if _active_mining_target != Vector2i(-1, -1):
		return true
	if _active_tween != null and _active_tween.is_valid() and _active_tween.is_running():
		return true
	return false


## Applies a Floating Origin horizontal shift to the miner's 3D render position.
func apply_origin_shift(delta_x: int) -> void:
	position.x -= float(delta_x)


func _sync_world_streaming(allow_origin_shift: bool = true) -> void:
	if world != null and world.is_infinite_world:
		world.update_streaming_focus(grid_pos.x, allow_origin_shift and not is_animating_action())


func _update_facing_visual() -> void:
	if _character_model:
		# Kenney GLB models face +Z by default; rotate +90 deg around Y to face +X (Right) and -90 deg to face -X (Left)
		_character_model.rotation_degrees.y = 90.0 if facing >= 0 else -90.0
	if _head_pivot:
		_head_pivot.scale.x = 1.0 if facing >= 0 else -1.0
	if _tool_pivot:
		_tool_pivot.scale.x = 1.0 if facing >= 0 else -1.0
		_tool_pivot.rotation = Vector3.ZERO


func occupies_cell(cell: Vector2i) -> bool:
	return cell == grid_pos or cell == grid_pos + Vector2i(0, 1)


func _can_occupy(foot_pos: Vector2i) -> bool:
	if world == null:
		return false
	return not world.is_solid(foot_pos) and not world.is_solid(foot_pos + Vector2i(0, 1))


## Returns true if the miner's feet or head currently occupy water.
func is_in_water() -> bool:
	if world == null:
		return false
	return world.get_block(grid_pos) == "water" or world.get_block(grid_pos + Vector2i(0, 1)) == "water"


## Returns true if the miner's feet or head currently touch a hazardous block (lava).
func is_in_lava() -> bool:
	if world == null:
		return false
	return world.is_hazardous(grid_pos) or world.is_hazardous(grid_pos + Vector2i(0, 1))


## Checks if the miner is touching an environmental hazard and triggers feedback/signals once.
func check_environmental_hazards() -> bool:
	if world == null:
		return false
	if is_in_lava():
		if not is_hazard_triggered:
			is_hazard_triggered = true
			last_hazard_type = "lava"
			world.spawn_break_particles(grid_pos, "lava")
			world.spawn_steam_particles(grid_pos)
			world.spawn_floating_text(grid_pos, "LAVA!", Color(1.0, 0.35, 0.1))
			_play_squash_stretch(Vector3(1.22, 0.78, 1.22), 0.18)
			hazard_hit.emit("lava", grid_pos)
			state_changed.emit()
		return true
	if is_hazard_triggered:
		is_hazard_triggered = false
		last_hazard_type = ""
	return false


func _get_move_duration(base_dur: float) -> float:
	if world != null and is_in_water():
		var drag: float = maxf(world.get_block_drag(grid_pos), 0.25)
		return base_dur / drag
	return base_dur


func move_left() -> bool:
	return await _move_horizontal(-1)


func move_right() -> bool:
	return await _move_horizontal(1)


func _move_horizontal(dx: int) -> bool:
	var token: int = _reset_token
	facing = -1 if dx < 0 else 1
	_update_facing_visual()

	if world == null:
		return false

	var target: Vector2i = grid_pos + Vector2i(dx, 0)
	# Require both foot level (target) and head level (target + (0, 1)) to be free
	if _can_occupy(target):
		grid_pos = target
		await _tween_to_grid(grid_pos, _get_move_duration(step_duration), token)
		if token != _reset_token:
			return false
		if check_environmental_hazards():
			_sync_world_streaming()
			state_changed.emit()
			return false
		await apply_gravity(token)
		if token != _reset_token:
			return false
		_sync_world_streaming()
		state_changed.emit()
		return not is_hazard_triggered

	# Auto step-up 1 block if target foot is solid, both cells of step_up_target are free, and space above current head is free
	var step_up_target: Vector2i = target + Vector2i(0, 1)
	var above_head: Vector2i = grid_pos + Vector2i(0, HEIGHT_BLOCKS)
	if world.is_solid(target) and _can_occupy(step_up_target) and not world.is_solid(above_head):
		grid_pos = step_up_target
		await _tween_step_up(grid_pos, _get_move_duration(step_duration * 1.2), token)
		if token != _reset_token:
			return false
		var hit_hazard: bool = check_environmental_hazards()
		_sync_world_streaming()
		state_changed.emit()
		return not hit_hazard

	# Blocked: bump animation
	await _tween_bump(Vector3(float(dx) * 0.18, 0.0, 0.0), token)
	state_changed.emit()
	return false


func jump() -> bool:
	var token: int = _reset_token
	if world == null:
		return false

	var above_head: Vector2i = grid_pos + Vector2i(0, HEIGHT_BLOCKS)
	if world.is_solid(above_head):
		await _tween_bump(Vector3(0.0, 0.15, 0.0), token)
		return false

	# Check if jumping onto a 1-block ledge in front (requires 2-block clearance on ledge)
	var front: Vector2i = grid_pos + Vector2i(facing, 0)
	var front_up: Vector2i = grid_pos + Vector2i(facing, 1)
	if world.is_solid(front) and _can_occupy(front_up):
		grid_pos = front_up
		await _tween_step_up(grid_pos, _get_move_duration(step_duration * 1.25), token)
		if token != _reset_token:
			return false
		var hit_hazard: bool = check_environmental_hazards()
		_sync_world_streaming()
		state_changed.emit()
		return not hit_hazard

	var started_in_water: bool = is_in_water()
	# Vertical hop / swim upward
	grid_pos = grid_pos + Vector2i(0, 1)
	await _tween_to_grid(grid_pos, _get_move_duration(step_duration), token)
	if token != _reset_token:
		return false
	if check_environmental_hazards():
		_sync_world_streaming()
		state_changed.emit()
		return false
	if not started_in_water or (not is_in_water() and world.get_block(grid_pos + Vector2i(0, -1)) != "water"):
		await apply_gravity(token)
		if token != _reset_token:
			return false
	_sync_world_streaming()
	state_changed.emit()
	return not is_hazard_triggered


func mine_left() -> bool:
	return await _mine_offset(Vector2i(-1, 0))


func mine_right() -> bool:
	return await _mine_offset(Vector2i(1, 0))


func mine_up() -> bool:
	return await _mine_offset(Vector2i(0, 1))


func mine_down() -> bool:
	return await _mine_offset(Vector2i(0, -1))


func _mine_offset(offset: Vector2i) -> bool:
	var token: int = _reset_token
	if offset.x != 0:
		facing = -1 if offset.x < 0 else 1
		_update_facing_visual()

	if world == null:
		return false

	var target: Vector2i = grid_pos + (Vector2i(0, HEIGHT_BLOCKS) if offset == Vector2i(0, 1) else offset)
	if not world.is_mineable(target):
		await _tween_bump(Vector3(float(offset.x) * 0.15, float(offset.y) * 0.15, 0.0), token)
		return false

	var mined_type: String = world.get_block(target)
	var tree_id: String = world.get_tree_id_at_trunk(target) if mined_type == "wood" else ""
	var completed: bool = await _perform_progressive_mine(offset, target, mined_type, token)
	if not completed or token != _reset_token:
		return false

	world.set_block(target, "air")
	world.spawn_break_particles(target, mined_type)
	if tree_id != "":
		var is_instant: bool = step_duration <= 0.001 or not is_inside_tree()
		var fell_res: Dictionary = await world.fell_tree(
			tree_id,
			target,
			func() -> float: return get_speed_multiplier(),
			func() -> bool: return token != _reset_token or not is_inside_tree(),
			is_instant
		)
		if token != _reset_token:
			return false
		var total_wood: int = 1 + int(fell_res.get("extra_wood", 0))
		inventory["wood"] = int(inventory.get("wood", 0)) + total_wood
		var wood_col: Color = world.get_block_color("wood").lightened(0.25)
		world.spawn_floating_text(target, "+%d WOOD" % total_wood, wood_col)
	else:
		if mined_type in ["iron", "gold", "diamond", "wood", "obsidian"]:
			var txt_col: Color = world.get_block_color(mined_type).lightened(0.25)
			world.spawn_floating_text(target, "+1 " + mined_type.to_upper(), txt_col)
		inventory[mined_type] = int(inventory.get(mined_type, 0)) + 1

	await apply_gravity(token)
	_sync_world_streaming()
	state_changed.emit()
	return true


func place_left(block_type: String = "stone") -> bool:
	return await _place_offset(Vector2i(-1, 0), block_type)


func place_right(block_type: String = "stone") -> bool:
	return await _place_offset(Vector2i(1, 0), block_type)


func place_up(block_type: String = "stone") -> bool:
	return await _place_offset(Vector2i(0, 1), block_type)


func place_down(block_type: String = "stone") -> bool:
	return await _place_offset(Vector2i(0, -1), block_type)


func _place_offset(offset: Vector2i, requested_type: String) -> bool:
	var token: int = _reset_token
	if offset.x != 0:
		facing = -1 if offset.x < 0 else 1
		_update_facing_visual()

	if world == null:
		return false

	var btype: String = _resolve_place_block_type(requested_type)
	if btype == "":
		await _tween_bump(Vector3(0.0, 0.1, 0.0), token)
		return false

	var target: Vector2i = grid_pos + offset

	# Special Minecraft-style pillar-up behavior when calling place_down() while standing on ground
	if offset == Vector2i(0, -1) and world.is_solid(target):
		var above_head: Vector2i = grid_pos + Vector2i(0, HEIGHT_BLOCKS)
		if not world.is_solid(above_head):
			var old_pos: Vector2i = grid_pos
			grid_pos = grid_pos + Vector2i(0, 1)
			await _tween_to_grid(grid_pos, step_duration * 0.9, token)
			if token != _reset_token:
				return false
			world.set_block(old_pos, btype)
			inventory[btype] = int(inventory.get(btype, 1)) - 1
			state_changed.emit()
			return true
		return false

	if offset == Vector2i(0, 1):
		target = grid_pos + Vector2i(0, HEIGHT_BLOCKS)

	if world.is_solid(target) or occupies_cell(target):
		await _tween_bump(Vector3(float(offset.x) * 0.12, float(offset.y) * 0.12, 0.0), token)
		return false

	if not world.set_block(target, btype):
		return false

	inventory[btype] = int(inventory.get(btype, 1)) - 1
	await _tween_place_block(target, token)
	if token != _reset_token:
		return false

	await apply_gravity(token)
	_sync_world_streaming()
	state_changed.emit()
	return true


func _resolve_place_block_type(requested_type: String) -> String:
	var clean: String = requested_type.strip_edges().to_lower()
	if clean == "" or clean == "any":
		for candidate: String in ["stone", "cobblestone", "dirt", "wood", "leaves", "grass", "obsidian", "iron", "gold", "diamond"]:
			if int(inventory.get(candidate, 0)) > 0:
				return candidate
		return ""
	if not VoxelWorld.BLOCK_COLORS.has(clean) or clean == "bedrock":
		return ""
	if world != null and world.is_block_type_fluid(clean):
		return ""
	if int(inventory.get(clean, 0)) <= 0:
		return ""
	return clean


func inspect_left() -> String:
	return _inspect_offset(Vector2i(-1, 0))


func inspect_right() -> String:
	return _inspect_offset(Vector2i(1, 0))


func inspect_up() -> String:
	return _inspect_offset(Vector2i(0, 1))


func inspect_down() -> String:
	return _inspect_offset(Vector2i(0, -1))


## Returns the block or fluid at the miner's feet cell (e.g. "water", "lava", or "air").
func inspect_here() -> String:
	if world == null:
		return "air"
	return world.get_block(grid_pos)


func _inspect_offset(offset: Vector2i) -> String:
	if world == null:
		return "air"
	var target: Vector2i = grid_pos + (Vector2i(0, HEIGHT_BLOCKS) if offset == Vector2i(0, 1) else offset)
	return world.get_block(target)


func get_pos_dict() -> Dictionary:
	return {"x": grid_pos.x, "y": grid_pos.y}


func get_inventory_dict() -> Dictionary:
	return inventory.duplicate()


func apply_gravity(token: int = -1) -> void:
	if token == -1:
		token = _reset_token
	if world == null:
		return
	var fell_blocks: int = 0
	var safety: int = 0
	while safety < VoxelWorld.WORLD_HEIGHT:
		if token != _reset_token:
			return
		var below: Vector2i = grid_pos + Vector2i(0, -1)
		if world.is_solid(below):
			break
		var in_fluid: bool = world.get_block(below) == "water" or is_in_water()
		var fall_dur: float = step_duration * (1.05 if in_fluid else 0.75)
		grid_pos = below
		fell_blocks += 1
		await _tween_to_grid(grid_pos, fall_dur, token)
		if check_environmental_hazards():
			break
		safety += 1
	if fell_blocks > 0 and token == _reset_token and not is_hazard_triggered:
		_play_squash_stretch(Vector3(1.16, 0.84, 1.16), 0.14)


func _play_squash_stretch(target_scale: Vector3, duration: float) -> void:
	if step_duration <= 0.001 or not is_inside_tree() or _visual_root == null:
		return
	var tw := create_tween()
	tw.tween_property(_visual_root, "scale", target_scale, duration * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_visual_root, "scale", Vector3.ONE, duration * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Returns the current simulation speed multiplier relative to BASE_STEP_DURATION.
func get_speed_multiplier() -> float:
	return BASE_STEP_DURATION / maxf(step_duration, 0.001)


func _get_anim_speed(base_mult: float = 1.0) -> float:
	return clampf(get_speed_multiplier() * base_mult, 0.4, 3.5)


func _tween_to_grid(target_grid: Vector2i, duration: float, token: int) -> void:
	var target_world: Vector3 = _grid_to_render_pos(target_grid)
	if duration <= 0.001 or not is_inside_tree():
		position = target_world
		return
	_play_anim("walk", _get_anim_speed(1.0))
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", target_world, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	if token == _reset_token:
		_active_tween = null
		position = _grid_to_render_pos(target_grid)
		_play_anim("idle")


func _tween_step_up(target_grid: Vector2i, duration: float, token: int) -> void:
	var target_world: Vector3 = _grid_to_render_pos(target_grid)
	if duration <= 0.001 or not is_inside_tree():
		position = target_world
		return
	_play_anim("walk", _get_anim_speed(1.0))
	var mid_world := Vector3(position.x, float(target_grid.y) + 0.15, 0.0)
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(self, "position", mid_world, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "position", target_world, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await _active_tween.finished
	if token == _reset_token:
		_active_tween = null
		position = _grid_to_render_pos(target_grid)
		_play_anim("idle")


func _tween_bump(bump_vec: Vector3, token: int) -> void:
	if step_duration <= 0.001 or not is_inside_tree() or _visual_root == null:
		return
	_play_anim("emote-no", _get_anim_speed(1.0))
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_visual_root, "position", bump_vec, step_duration * 0.45)
	_active_tween.tween_property(_visual_root, "position", Vector3.ZERO, step_duration * 0.45)
	await _active_tween.finished
	if token == _reset_token and _visual_root:
		_active_tween = null
		_visual_root.position = Vector3.ZERO
		_play_anim("idle")


func _perform_progressive_mine(offset: Vector2i, target: Vector2i, block_type: String, token: int) -> bool:
	if step_duration <= 0.001 or not is_inside_tree():
		return true

	var base_duration: float = maxf(world.get_block_break_duration(block_type), 0.1)
	_active_mining_target = target
	var block_node: MeshInstance3D = world.get_block_node(target)
	var block_base_pos: Vector3 = block_node.position if is_instance_valid(block_node) else world.grid_to_world(target, 0.0)

	var elapsed_1x: float = 0.0
	var next_hit_1x: float = 0.0
	var hit_index: int = 0
	var is_first_frame: bool = true

	while elapsed_1x < base_duration:
		if token != _reset_token or not is_inside_tree() or world == null:
			_kill_mining_tweens()
			if _active_mining_target == target:
				_active_mining_target = Vector2i(-1, -1)
			return false
		if not get_tree().paused:
			if step_duration <= 0.001:
				break
			if is_first_frame:
				is_first_frame = false
			else:
				var frame_dt: float = minf(get_process_delta_time(), 0.05)
				elapsed_1x += frame_dt * get_speed_multiplier()
				if elapsed_1x >= base_duration:
					break
			var speed_mult: float = get_speed_multiplier()
			var progress: float = clampf(elapsed_1x / base_duration, 0.0, 0.9999)
			world.set_block_crack_progress(target, progress)
			if elapsed_1x >= next_hit_1x:
				_trigger_mine_hit(offset, target, block_type, block_node, block_base_pos, speed_mult, hit_index)
				hit_index += 1
				next_hit_1x += MINE_HIT_INTERVAL_1X
		await get_tree().process_frame

	_kill_mining_tweens()
	if _active_mining_target == target:
		_active_mining_target = Vector2i(-1, -1)
	if token == _reset_token:
		if _visual_root:
			_visual_root.position = Vector3.ZERO
		_play_anim("idle")
		return true
	return false


func _trigger_mine_hit(
	offset: Vector2i,
	target: Vector2i,
	block_type: String,
	block_node: MeshInstance3D,
	block_base_pos: Vector3,
	speed_mult: float,
	hit_index: int
) -> void:
	_play_anim("attack-melee-right", clampf(speed_mult * 1.35, 0.6, 5.0), true)

	var hit_duration: float = clampf((MINE_HIT_INTERVAL_1X * 0.8) / maxf(speed_mult, 0.1), 0.03, 0.35)
	if _visual_root:
		if _hit_tween and _hit_tween.is_valid():
			_hit_tween.kill()
		var lunge := Vector3(float(offset.x) * 0.16, float(offset.y) * 0.16, 0.0)
		_hit_tween = create_tween()
		_hit_tween.tween_property(_visual_root, "position", lunge, hit_duration * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_hit_tween.tween_property(_visual_root, "position", Vector3.ZERO, hit_duration * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)

	if world != null:
		world.spawn_mine_chip_particles(target, block_type, offset)

	if is_instance_valid(block_node):
		if _block_shake_tween and _block_shake_tween.is_valid():
			_block_shake_tween.kill()
		var jitter_dir: float = 1.0 if hit_index % 2 == 0 else -1.0
		var shake_pos: Vector3 = block_base_pos + Vector3(jitter_dir * 0.028, 0.018, 0.0)
		var pulse_scale := Vector3(1.035, 0.965, 1.035)
		_block_shake_tween = create_tween()
		_block_shake_tween.set_parallel(true)
		_block_shake_tween.tween_property(block_node, "position", shake_pos, hit_duration * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_block_shake_tween.tween_property(block_node, "scale", pulse_scale, hit_duration * 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_block_shake_tween.chain().set_parallel(true)
		_block_shake_tween.tween_property(block_node, "position", block_base_pos, hit_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		_block_shake_tween.tween_property(block_node, "scale", Vector3.ONE, hit_duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


func _tween_place_block(target: Vector2i, token: int) -> void:
	if step_duration <= 0.001 or not is_inside_tree() or world == null:
		return
	var block_node: MeshInstance3D = world.get_block_node(target)
	if block_node == null:
		return
	_play_anim("interact-right", _get_anim_speed(1.1))
	block_node.scale = Vector3(0.2, 0.2, 0.2)
	_kill_active_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(block_node, "scale", Vector3.ONE, step_duration * 0.85).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	if token == _reset_token and is_instance_valid(block_node):
		_active_tween = null
		block_node.scale = Vector3.ONE
		_play_anim("idle")
