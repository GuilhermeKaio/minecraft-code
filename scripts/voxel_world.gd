class_name VoxelWorld
extends Node3D

signal world_changed
signal block_broken(pos: Vector2i, block_type: String)

const WORLD_WIDTH: int = 112
const WORLD_HEIGHT: int = 64
const BASE_SURFACE_Y: int = 28
const SPAWN_POS: Vector2i = Vector2i(int(WORLD_WIDTH * 0.5), BASE_SURFACE_Y + 1)

const BLOCK_CRACK_OVERLAY_SCENE: PackedScene = preload("res://scenes/effects/block_crack_overlay.tscn")
const BREAK_PARTICLE_POOL_SIZE: int = 4
const CHIP_PARTICLE_POOL_SIZE: int = 4
const DEFAULT_BLOCK_RESOURCE_PATHS: Array[String] = [
	"res://resources/blocks/bedrock.tres",
	"res://resources/blocks/dirt.tres",
	"res://resources/blocks/grass.tres",
	"res://resources/blocks/wood.tres",
	"res://resources/blocks/stone.tres",
	"res://resources/blocks/iron.tres",
	"res://resources/blocks/gold.tres",
	"res://resources/blocks/diamond.tres",
]

@export_range(1, 5) var bg_layer_count: int = 3
@export var block_definitions: Array[BlockDefinition] = []

const BLOCK_COLORS: Dictionary = {
	"bedrock": Color(0.14, 0.16, 0.20),
	"stone": Color(0.48, 0.52, 0.58),
	"dirt": Color(0.55, 0.36, 0.24),
	"grass": Color(0.32, 0.68, 0.34),
	"wood": Color(0.68, 0.45, 0.26),
	"iron": Color(0.84, 0.78, 0.72),
	"gold": Color(0.98, 0.82, 0.22),
	"diamond": Color(0.18, 0.82, 0.92),
}

# Interactive plane (Z = 0) and background wall planes (Z = -1, -2, ...)
var _fg_blocks: Dictionary = {}       # Vector2i -> String
var _bg_blocks: Dictionary = {}       # Vector3i -> String
var _fg_multimeshes: Dictionary = {}  # String -> MultiMeshInstance3D
var _bg_multimeshes: Dictionary = {}  # String ("layer:type") -> MultiMeshInstance3D
var _fg_instance_map: Dictionary = {} # Vector2i -> Dictionary {type, idx}
var _fg_tween_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D (on-demand for miner tweens)
var _crack_overlays: Dictionary = {}  # Vector2i -> BlockCrackOverlay
var _block_defs: Dictionary = {}      # String -> BlockDefinition
var _batch_building: bool = false

var _cube_mesh: BoxMesh
var _particle_mesh: BoxMesh
var _particle_mat: StandardMaterial3D
var _block_shader: Shader
var _fg_materials: Dictionary = {}
var _bg_materials: Dictionary = {}

var _fg_container: Node3D
var _bg_container: Node3D
var _effects_container: Node3D
var _break_particle_pool: Array[CPUParticles3D] = []
var _chip_particle_pool: Array[CPUParticles3D] = []
var _break_pool_index: int = 0
var _chip_pool_index: int = 0


func _ready() -> void:
	_setup_resources()
	_fg_container = Node3D.new()
	_fg_container.name = "ForegroundLayer"
	add_child(_fg_container)

	_bg_container = Node3D.new()
	_bg_container.name = "BackgroundLayer"
	add_child(_bg_container)

	_effects_container = Node3D.new()
	_effects_container.name = "EffectsLayer"
	add_child(_effects_container)
	_init_particle_pools()

	reset_world()


func _init_particle_pools() -> void:
	for i: int in range(BREAK_PARTICLE_POOL_SIZE):
		var particles := CPUParticles3D.new()
		particles.name = "BreakParticles_%d" % i
		particles.mesh = _particle_mesh
		particles.material_override = _particle_mat
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.92
		particles.amount = 12
		particles.lifetime = 0.45
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		particles.emission_box_extents = Vector3(0.32, 0.32, 0.32)
		particles.direction = Vector3(0.0, 1.0, 0.35)
		particles.spread = 115.0
		particles.initial_velocity_min = 2.4
		particles.initial_velocity_max = 4.8
		particles.gravity = Vector3(0.0, -14.0, 0.0)
		particles.scale_amount_min = 0.65
		particles.scale_amount_max = 1.15
		_effects_container.add_child(particles)
		_break_particle_pool.append(particles)

	for i: int in range(CHIP_PARTICLE_POOL_SIZE):
		var particles := CPUParticles3D.new()
		particles.name = "ChipParticles_%d" % i
		particles.mesh = _particle_mesh
		particles.material_override = _particle_mat
		particles.one_shot = true
		particles.emitting = false
		particles.explosiveness = 0.9
		particles.amount = 4
		particles.lifetime = 0.28
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		particles.emission_box_extents = Vector3(0.18, 0.18, 0.18)
		particles.spread = 70.0
		particles.initial_velocity_min = 1.6
		particles.initial_velocity_max = 3.2
		particles.gravity = Vector3(0.0, -13.0, 0.0)
		particles.scale_amount_min = 0.35
		particles.scale_amount_max = 0.60
		_effects_container.add_child(particles)
		_chip_particle_pool.append(particles)


func _setup_resources() -> void:
	_cube_mesh = BoxMesh.new()
	_cube_mesh.size = Vector3(1.0, 1.0, 1.0)

	_particle_mesh = BoxMesh.new()
	_particle_mesh.size = Vector3(0.18, 0.18, 0.18)

	_particle_mat = StandardMaterial3D.new()
	_particle_mat.vertex_color_use_as_albedo = true
	_particle_mat.roughness = 0.85
	_particle_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	_block_shader = Shader.new()
	_block_shader.code = """
shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 border_color : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform float border_width : hint_range(0.0, 0.2) = 0.045;
uniform float top_highlight : hint_range(0.0, 0.5) = 0.0;
uniform bool use_texture = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float tex_brightness : hint_range(0.1, 1.5) = 1.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying float v_is_top;

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = abs(NORMAL);
	v_is_top = step(0.5, NORMAL.y);
}

void fragment() {
	// Project local_pos onto the 2 axes of the current cube face (each ranges -0.5 .. +0.5)
	vec2 face_uv;
	if (v_local_normal.z > 0.5) {
		face_uv = v_local_pos.xy;
	} else if (v_local_normal.x > 0.5) {
		face_uv = v_local_pos.zy;
	} else {
		face_uv = v_local_pos.xz;
	}

	float dist_to_edge = 0.5 - max(abs(face_uv.x), abs(face_uv.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float is_border = (border_width > 0.001) ? (1.0 - smoothstep(border_width - aa, border_width + aa, dist_to_edge)) : 0.0;

	vec3 col = base_color.rgb;
	if (use_texture) {
		vec2 tex_uv = clamp(vec2(face_uv.x + 0.5, 0.5 - face_uv.y), 0.0, 1.0);
		// Sub-pixel anti-aliased pixel-art sampling (prevents texel crawling/swimming during zoom)
		vec2 tex_size = vec2(textureSize(albedo_tex, 0));
		vec2 pix = tex_uv * tex_size;
		vec2 seam = floor(pix + 0.5);
		vec2 dudv = max(fwidth(pix), vec2(0.0001));
		pix = seam + clamp((pix - seam) / dudv, -0.5, 0.5);
		col = texture(albedo_tex, pix / tex_size).rgb * tex_brightness;
	}
	if (v_is_top > 0.5) {
		col = mix(col, vec3(1.0), top_highlight);
	}
	ALBEDO = mix(col, border_color.rgb, is_border);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
"""

	_load_block_definitions()

	for block_id: String in _block_defs.keys():
		var def: BlockDefinition = _block_defs[block_id]
		var col: Color = def.color
		var has_tex: bool = false

		var fg_mat := ShaderMaterial.new()
		fg_mat.shader = _block_shader
		fg_mat.set_shader_parameter("base_color", col)
		fg_mat.set_shader_parameter("border_color", col.darkened(0.62))
		fg_mat.set_shader_parameter("border_width", 0.045)
		fg_mat.set_shader_parameter("top_highlight", def.top_highlight)
		fg_mat.set_shader_parameter("use_texture", has_tex)
		fg_mat.set_shader_parameter("tex_brightness", 1.0)
		_fg_materials[block_id] = fg_mat

		_bg_materials[block_id] = {}


func _load_block_definitions() -> void:
	_block_defs.clear()
	var source_defs: Array[BlockDefinition] = block_definitions
	if source_defs.is_empty():
		for path: String in DEFAULT_BLOCK_RESOURCE_PATHS:
			if ResourceLoader.exists(path):
				var res: BlockDefinition = load(path) as BlockDefinition
				if res != null:
					source_defs.append(res)

	for def: BlockDefinition in source_defs:
		if def != null and def.id != "":
			_block_defs[def.id] = def

	# Fallback definitions if any expected block type was not loaded from .tres
	for block_id: String in BLOCK_COLORS.keys():
		if not _block_defs.has(block_id):
			var fallback := BlockDefinition.new()
			fallback.id = block_id
			fallback.display_name = block_id.capitalize()
			fallback.color = BLOCK_COLORS[block_id]
			fallback.top_highlight = 0.12 if block_id == "grass" else 0.04
			fallback.mineable = block_id != "bedrock"
			fallback.break_duration = 0.0 if block_id == "bedrock" else 1.0
			_block_defs[block_id] = fallback


## Returns the BlockDefinition resource for a given block ID, or null if unknown.
func get_block_definition(block_type: String) -> BlockDefinition:
	return _block_defs.get(block_type, null)


## Returns the base 1X break duration in seconds for the given block type.
func get_block_break_duration(block_type: String) -> float:
	var def: BlockDefinition = get_block_definition(block_type)
	if def != null:
		return def.break_duration
	return 1.0


## Returns the configured albedo color for the given block type.
func get_block_color(block_type: String) -> Color:
	var def: BlockDefinition = get_block_definition(block_type)
	if def != null:
		return def.color
	return BLOCK_COLORS.get(block_type, Color(0.6, 0.6, 0.6))


func _get_bg_material(block_type: String, layer: int) -> ShaderMaterial:
	var layer_map: Dictionary = _bg_materials[block_type]
	if layer_map.has(layer):
		return layer_map[layer]
	var col: Color = get_block_color(block_type)
	var darken_amt: float = clampf(0.50 + float(layer - 1) * 0.13, 0.45, 0.86)
	var bg_col: Color = col.darkened(darken_amt)
	var bg_mat := ShaderMaterial.new()
	bg_mat.shader = _block_shader
	bg_mat.set_shader_parameter("base_color", bg_col)
	bg_mat.set_shader_parameter("border_color", bg_col.darkened(0.45))
	bg_mat.set_shader_parameter("border_width", 0.04)
	bg_mat.set_shader_parameter("top_highlight", 0.0)
	bg_mat.set_shader_parameter("use_texture", false)
	bg_mat.set_shader_parameter("tex_brightness", 0.45)
	layer_map[layer] = bg_mat
	return bg_mat


func reset_world() -> void:
	_clear_all_blocks()
	_batch_building = true
	_build_static_sandbox()
	_batch_building = false
	_rebuild_all_multimeshes()
	world_changed.emit()


## Carrega o layout de uma LevelDefinition, mantendo o sandbox padrao se use_default_sandbox for true.
func load_level(level: LevelDefinition) -> void:
	if level == null:
		reset_world()
		return
	_clear_all_blocks()
	_batch_building = true
	if level.use_default_sandbox:
		_build_static_sandbox()
	else:
		for x in range(WORLD_WIDTH):
			set_block(Vector2i(x, 0), "bedrock", false)
		for y in range(WORLD_HEIGHT):
			set_block(Vector2i(0, y), "bedrock", false)
			set_block(Vector2i(WORLD_WIDTH - 1, y), "bedrock", false)
	for pos_key: Variant in level.custom_blocks.keys():
		if pos_key is Vector2i:
			set_block(pos_key as Vector2i, str(level.custom_blocks[pos_key]), false)
	_batch_building = false
	_rebuild_all_multimeshes()
	world_changed.emit()


func _clear_all_blocks() -> void:
	for mm_inst: MultiMeshInstance3D in _fg_multimeshes.values():
		mm_inst.queue_free()
	for mm_inst: MultiMeshInstance3D in _bg_multimeshes.values():
		mm_inst.queue_free()
	for node: MeshInstance3D in _fg_tween_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	for overlay: BlockCrackOverlay in _crack_overlays.values():
		if is_instance_valid(overlay):
			overlay.queue_free()
	for p: CPUParticles3D in _break_particle_pool:
		if is_instance_valid(p):
			p.emitting = false
	for p: CPUParticles3D in _chip_particle_pool:
		if is_instance_valid(p):
			p.emitting = false
	_fg_multimeshes.clear()
	_bg_multimeshes.clear()
	_fg_instance_map.clear()
	_fg_tween_nodes.clear()
	_crack_overlays.clear()
	_fg_blocks.clear()
	_bg_blocks.clear()


func _build_static_sandbox() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var sy: int = BASE_SURFACE_Y # 28
	var sx: int = SPAWN_POS.x - 3 # Offset so SPAWN_POS.x aligns with local x = 3

	# 1. Background cave/earth walls (Z = -1 .. -bg_layer_count) for 2.5D depth
	var prev_tops: PackedInt32Array = PackedInt32Array()
	prev_tops.resize(WORLD_WIDTH)
	for layer in range(1, bg_layer_count + 1):
		for x in range(WORLD_WIDTH):
			var lx: int = x - sx
			var bg_top: int = sy + 1
			if layer == 1:
				if lx >= 1 and lx <= 10:
					bg_top = sy + 1
				elif lx >= 11 and lx <= 18:
					bg_top = sy + 3
				elif lx >= 19 and lx < 27:
					bg_top = sy + 2
				else:
					var wave: int = roundi(sin(float(x) * 0.14) * 4.0 + cos(float(x) * 0.06) * 3.0)
					bg_top = clampi(sy + 2 + wave, 12, WORLD_HEIGHT - 6)
			else:
				var phase: float = float(layer) * 1.7
				var wave_d: int = roundi(sin(float(x) * 0.11 + phase) * 4.5 + cos(float(x) * 0.05 - phase) * 3.5)
				bg_top = clampi(sy + 2 + (layer - 1) * 4 + wave_d, 14, WORLD_HEIGHT - 2)
			var y_start: int = 0 if layer == 1 else maxi(0, prev_tops[x] - 2)
			prev_tops[x] = bg_top
			for y in range(y_start, bg_top + 1):
				var bg_type: String = "stone"
				if y == 0:
					bg_type = "bedrock"
				elif y == bg_top:
					bg_type = "grass"
				elif y >= bg_top - 2:
					bg_type = "dirt"
				_set_bg_block(Vector2i(x, y), bg_type, layer)

	# 2. Bedrock frame (bottom floor and side walls)
	for x in range(WORLD_WIDTH):
		set_block(Vector2i(x, 0), "bedrock", false)
	for y in range(WORLD_HEIGHT):
		set_block(Vector2i(0, y), "bedrock", false)
		set_block(Vector2i(WORLD_WIDTH - 1, y), "bedrock", false)

	# 3. Main underground & surface terrain (Z = 0)
	for x in range(1, WORLD_WIDTH - 1):
		var lx: int = x - sx
		var surface_y: int = sy
		if lx >= 1 and lx <= 7:
			surface_y = sy
		elif lx >= 8 and lx <= 10:
			# Gap / pit to test bridge building (place_right / place_down) or falling
			surface_y = sy - 3
		elif lx == 11:
			surface_y = sy
		elif lx == 12:
			# 1-block step up
			surface_y = sy + 1
		elif lx >= 13 and lx <= 17:
			# Elevated plateau
			surface_y = sy + 1
		elif lx >= 18 and lx <= 26:
			surface_y = sy
		else:
			var hill: int = roundi(sin(float(x) * 0.12) * 3.5 + cos(float(x) * 0.05) * 2.5)
			surface_y = clampi(sy + hill, 16, WORLD_HEIGHT - 8)

		for y in range(1, surface_y + 1):
			var btype: String = "stone"
			if y == surface_y and surface_y >= sy - 1:
				btype = "grass"
			elif y >= surface_y - 2 and surface_y >= sy - 1:
				btype = "dirt"
			set_block(Vector2i(x, y), btype, false)

	# 4. Obstacles & test features near center spawn (lx = 1..26):
	# Small wooden pillar / tree trunk at lx = 6
	set_block(Vector2i(sx + 6, sy + 1), "wood", false)
	set_block(Vector2i(sx + 6, sy + 2), "wood", false)

	# Stone wall obstacle on the plateau at lx = 15 (2 blocks high, requires mining or jumping)
	set_block(Vector2i(sx + 15, sy + 2), "stone", false)
	set_block(Vector2i(sx + 15, sy + 3), "stone", false)

	# Floating overhead blocks to test inspect_up() / mine_up()
	set_block(Vector2i(sx + 4, sy + 3), "wood", false)
	set_block(Vector2i(sx + 5, sy + 3), "gold", false)
	set_block(Vector2i(sx + 7, sy + 4), "diamond", false)

	# 5. Ore veins near center spawn (underneath lx = 3..24):
	set_block(Vector2i(sx + 2, sy - 4), "iron", false)
	set_block(Vector2i(sx + 4, sy - 8), "gold", false)
	set_block(Vector2i(sx + 2, sy - 14), "gold", false)
	set_block(Vector2i(sx + 4, sy - 20), "diamond", false)
	set_block(Vector2i(sx + 2, sy - 24), "diamond", false)
	set_block(Vector2i(sx + 4, sy - 1), "iron", false)
	set_block(Vector2i(sx + 5, sy - 1), "gold", false)
	set_block(Vector2i(sx + 5, sy - 2), "gold", false)
	set_block(Vector2i(sx + 6, sy - 2), "iron", false)
	set_block(Vector2i(sx + 7, sy - 1), "iron", false)

	set_block(Vector2i(sx + 13, sy - 2), "iron", false)
	set_block(Vector2i(sx + 14, sy - 2), "gold", false)
	set_block(Vector2i(sx + 14, sy - 3), "gold", false)
	set_block(Vector2i(sx + 15, sy - 3), "diamond", false)
	set_block(Vector2i(sx + 16, sy - 3), "diamond", false)
	set_block(Vector2i(sx + 16, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 17, sy - 2), "gold", false)

	# Underground hollow cave chamber at lx = 20..24
	for cx in range(sx + 20, sx + 25):
		for cy in range(sy - 4, sy - 1):
			set_block(Vector2i(cx, cy), "air", false)
	set_block(Vector2i(sx + 21, sy - 4), "gold", false)
	set_block(Vector2i(sx + 22, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 23, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 24, sy - 3), "gold", false)

	# 6. Extended 4x world features on BOTH left and right sides of the map
	for tx in [10, 22, 36, 48, 84, 96, 105]:
		for ty in range(1, WORLD_HEIGHT - 4):
			if get_block(Vector2i(tx, ty)) == "grass":
				set_block(Vector2i(tx, ty + 1), "wood", false)
				set_block(Vector2i(tx, ty + 2), "wood", false)
				set_block(Vector2i(tx, ty + 3), "wood", false)
				break

	# Deep underground caverns and ore veins distributed across the 112x64 map
	for ox in range(6, WORLD_WIDTH - 4, 6):
		for oy in range(3, sy - 3, 5):
			var hash_val: int = (ox * 37 + oy * 17) % 10
			var ore_type: String = "iron"
			if oy < 10 and hash_val < 4:
				ore_type = "diamond"
			elif oy < 18 and hash_val < 6:
				ore_type = "gold"
			set_block(Vector2i(ox, oy), ore_type, false)
			set_block(Vector2i(ox + 1, oy), ore_type, false)
			if hash_val % 2 == 0:
				set_block(Vector2i(ox, oy + 1), ore_type, false)

	# Large underground cave pockets on both halves
	for cave_center: Vector2i in [
		Vector2i(18, 16), Vector2i(35, 12), Vector2i(46, 8),
		Vector2i(82, 16), Vector2i(96, 10), Vector2i(64, 7)
	]:
		for dx in range(-4, 5):
			for dy in range(-2, 3):
				if abs(dx) + abs(dy) <= 5:
					var cp := cave_center + Vector2i(dx, dy)
					if cp.x > 1 and cp.x < WORLD_WIDTH - 2 and cp.y > 1:
						set_block(cp, "air", false)
		set_block(cave_center + Vector2i(-1, -2), "diamond", false)
		set_block(cave_center + Vector2i(0, -2), "gold", false)
		set_block(cave_center + Vector2i(1, -2), "diamond", false)

	var build_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	print("[VoxelWorld Perf] bg_layers=%d | fg=%d | bg=%d | build_data=%.1f ms" % [
		bg_layer_count, _fg_blocks.size(), _bg_blocks.size(), build_ms
	])


func get_block(pos: Vector2i) -> String:
	if pos.x < 0 or pos.x >= WORLD_WIDTH or pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return "bedrock"
	return _fg_blocks.get(pos, "air")


func is_solid(pos: Vector2i) -> bool:
	return get_block(pos) != "air"


func is_mineable(pos: Vector2i) -> bool:
	var b: String = get_block(pos)
	var def: BlockDefinition = get_block_definition(b)
	return def != null and def.mineable


func _is_valid_block_type(block_type: String) -> bool:
	return _block_defs.has(block_type) or BLOCK_COLORS.has(block_type)


func set_block(pos: Vector2i, block_type: String, emit_sig: bool = true) -> bool:
	if pos.x < 0 or pos.x >= WORLD_WIDTH or pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return false

	if _batch_building:
		if block_type != "air" and _is_valid_block_type(block_type):
			_fg_blocks[pos] = block_type
		else:
			_fg_blocks.erase(pos)
		return true

	clear_block_crack(pos, false)

	# Remove any on-demand tween node at this position
	if _fg_tween_nodes.has(pos):
		var old_tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(old_tween_node):
			old_tween_node.queue_free()
		_fg_tween_nodes.erase(pos)

	# Hide existing MultiMesh instance if present
	if _fg_instance_map.has(pos):
		var info: Dictionary = _fg_instance_map[pos]
		var old_mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
		if old_mm_inst and old_mm_inst.multimesh:
			old_mm_inst.multimesh.set_instance_transform(int(info["idx"]), Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0)))
		_fg_instance_map.erase(pos)
		_fg_blocks.erase(pos)

	if block_type != "air" and _is_valid_block_type(block_type):
		_fg_blocks[pos] = block_type
		var mm_inst: MultiMeshInstance3D = _get_or_create_fg_multimesh(block_type)
		var mm: MultiMesh = mm_inst.multimesh
		var idx: int = mm.visible_instance_count
		if idx >= mm.instance_count:
			_grow_multimesh(mm, mm.instance_count + 64)
		mm.visible_instance_count = idx + 1
		mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, grid_to_world(pos, 0.0)))
		_fg_instance_map[pos] = {"type": block_type, "idx": idx}

	if emit_sig:
		world_changed.emit()
	return true


func _set_bg_block(pos: Vector2i, block_type: String, layer: int = 1) -> void:
	var key := Vector3i(pos.x, pos.y, layer)
	if block_type != "air" and _is_valid_block_type(block_type):
		_bg_blocks[key] = block_type
	else:
		_bg_blocks.erase(key)


func _get_or_create_fg_multimesh(block_type: String, initial_capacity: int = 64) -> MultiMeshInstance3D:
	if _fg_multimeshes.has(block_type):
		return _fg_multimeshes[block_type]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _cube_mesh
	mm.instance_count = maxi(1, initial_capacity)
	mm.visible_instance_count = 0
	var mm_inst := MultiMeshInstance3D.new()
	mm_inst.name = "FG_%s" % block_type
	mm_inst.multimesh = mm
	mm_inst.material_override = _fg_materials[block_type]
	_fg_container.add_child(mm_inst)
	_fg_multimeshes[block_type] = mm_inst
	return mm_inst


func _grow_multimesh(mm: MultiMesh, new_capacity: int) -> void:
	var old_count: int = mm.visible_instance_count
	var transforms: Array[Transform3D] = []
	transforms.resize(old_count)
	for i in range(old_count):
		transforms[i] = mm.get_instance_transform(i)
	mm.instance_count = new_capacity
	mm.visible_instance_count = old_count
	for i in range(old_count):
		mm.set_instance_transform(i, transforms[i])


func _rebuild_all_multimeshes() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	# Group FG positions by block_type
	var fg_groups: Dictionary = {}
	for pos: Vector2i in _fg_blocks.keys():
		var btype: String = _fg_blocks[pos]
		if not fg_groups.has(btype):
			fg_groups[btype] = []
		fg_groups[btype].append(pos)

	for btype: String in fg_groups.keys():
		var positions: Array = fg_groups[btype]
		var mm_inst := _get_or_create_fg_multimesh(btype, positions.size() + 32)
		var mm: MultiMesh = mm_inst.multimesh
		mm.visible_instance_count = positions.size()
		for i in range(positions.size()):
			var p: Vector2i = positions[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, grid_to_world(p, 0.0)))
			_fg_instance_map[p] = {"type": btype, "idx": i}

	# Group BG positions by "layer:block_type"
	var bg_groups: Dictionary = {}
	for key: Vector3i in _bg_blocks.keys():
		var btype: String = _bg_blocks[key]
		var gkey := "%d:%s" % [key.z, btype]
		if not bg_groups.has(gkey):
			bg_groups[gkey] = []
		bg_groups[gkey].append(key)

	for gkey: String in bg_groups.keys():
		var parts: PackedStringArray = gkey.split(":")
		var layer: int = int(parts[0])
		var btype: String = parts[1]
		var keys_arr: Array = bg_groups[gkey]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _cube_mesh
		mm.instance_count = keys_arr.size()
		mm.visible_instance_count = keys_arr.size()
		for i in range(keys_arr.size()):
			var k: Vector3i = keys_arr[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(float(k.x), float(k.y), -float(k.z))))
		var mm_inst := MultiMeshInstance3D.new()
		mm_inst.name = "BG_%s_L%d" % [btype, layer]
		mm_inst.multimesh = mm
		mm_inst.material_override = _get_bg_material(btype, layer)
		mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bg_container.add_child(mm_inst)
		_bg_multimeshes[gkey] = mm_inst

	var mm_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	print("[VoxelWorld MultiMesh] fg_batches=%d | bg_batches=%d | total_draw_batches=%d | rebuild=%.1f ms" % [
		_fg_multimeshes.size(), _bg_multimeshes.size(), _fg_multimeshes.size() + _bg_multimeshes.size(), mm_ms
	])


func get_block_node(pos: Vector2i) -> MeshInstance3D:
	if _fg_tween_nodes.has(pos) and is_instance_valid(_fg_tween_nodes[pos]):
		return _fg_tween_nodes[pos]
	if not _fg_blocks.has(pos):
		return null
	var btype: String = _fg_blocks[pos]
	# Hide the static MultiMesh instance and return an on-demand MeshInstance3D for miner tweens
	if _fg_instance_map.has(pos):
		var info: Dictionary = _fg_instance_map[pos]
		var mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
		if mm_inst and mm_inst.multimesh:
			mm_inst.multimesh.set_instance_transform(int(info["idx"]), Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -1000.0, 0.0)))
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = _cube_mesh
	mesh_inst.material_override = _fg_materials[btype]
	mesh_inst.position = grid_to_world(pos, 0.0)
	_fg_container.add_child(mesh_inst)
	_fg_tween_nodes[pos] = mesh_inst
	return mesh_inst


func grid_to_world(pos: Vector2i, z: float = 0.0) -> Vector3:
	return Vector3(float(pos.x), float(pos.y), z)


func world_to_grid(world_pos: Vector3) -> Vector2i:
	return Vector2i(roundi(world_pos.x), roundi(world_pos.y))


## Shows or updates the progressive crack overlay on the block at `pos`.
func set_block_crack_progress(pos: Vector2i, normalized_progress: float) -> BlockCrackOverlay:
	if not _fg_blocks.has(pos):
		return null
	var block_node: MeshInstance3D = get_block_node(pos)
	if block_node == null:
		return null

	var overlay: BlockCrackOverlay = _crack_overlays.get(pos, null)
	if overlay == null or not is_instance_valid(overlay):
		overlay = BLOCK_CRACK_OVERLAY_SCENE.instantiate() as BlockCrackOverlay
		overlay.name = "CrackOverlay"
		block_node.add_child(overlay)
		overlay.set_crack_seed(float(pos.x * 31 + pos.y * 17))
		_crack_overlays[pos] = overlay
	overlay.set_progress(normalized_progress)
	return overlay


## Removes any crack overlay at `pos` and optionally restores the static MultiMesh instance.
func clear_block_crack(pos: Vector2i, restore_multimesh: bool = true) -> void:
	if _crack_overlays.has(pos):
		var overlay: BlockCrackOverlay = _crack_overlays[pos]
		if is_instance_valid(overlay):
			overlay.queue_free()
		_crack_overlays.erase(pos)

	if restore_multimesh and _fg_tween_nodes.has(pos):
		var tween_node: MeshInstance3D = _fg_tween_nodes[pos]
		if is_instance_valid(tween_node):
			tween_node.queue_free()
		_fg_tween_nodes.erase(pos)
		if _fg_blocks.has(pos) and _fg_instance_map.has(pos):
			var info: Dictionary = _fg_instance_map[pos]
			var mm_inst: MultiMeshInstance3D = _fg_multimeshes.get(info["type"], null)
			if mm_inst and mm_inst.multimesh:
				mm_inst.multimesh.set_instance_transform(
					int(info["idx"]),
					Transform3D(Basis.IDENTITY, grid_to_world(pos, 0.0))
				)


func spawn_break_particles(pos: Vector2i, block_type: String) -> void:
	if not is_inside_tree() or block_type == "air":
		return
	block_broken.emit(pos, block_type)
	if _break_particle_pool.is_empty():
		return
	var particles: CPUParticles3D = _break_particle_pool[_break_pool_index]
	_break_pool_index = (_break_pool_index + 1) % _break_particle_pool.size()
	if not is_instance_valid(particles):
		return
	particles.position = grid_to_world(pos, 0.1)
	particles.color = get_block_color(block_type)
	particles.restart()
	particles.emitting = true


## Spawns small chip particles from a block face on each mining strike.
func spawn_mine_chip_particles(pos: Vector2i, block_type: String, strike_offset: Vector2i = Vector2i.ZERO) -> void:
	if not is_inside_tree() or block_type == "air":
		return
	if _chip_particle_pool.is_empty():
		return
	var particles: CPUParticles3D = _chip_particle_pool[_chip_pool_index]
	_chip_pool_index = (_chip_pool_index + 1) % _chip_particle_pool.size()
	if not is_instance_valid(particles):
		return
	particles.position = grid_to_world(pos, 0.22) - Vector3(float(strike_offset.x) * 0.35, float(strike_offset.y) * 0.35, 0.0)
	var outward := Vector3(-float(strike_offset.x) * 0.8, 0.9 - float(strike_offset.y) * 0.4, 0.45)
	particles.direction = outward.normalized() if outward.length_squared() > 0.001 else Vector3(0.0, 1.0, 0.4)
	particles.color = get_block_color(block_type)
	particles.restart()
	particles.emitting = true


func spawn_floating_text(pos: Vector2i, text_str: String, col: Color) -> void:
	if not is_inside_tree():
		return
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.position = grid_to_world(pos, 0.65)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 44
	lbl.pixel_size = 0.0085
	lbl.outline_size = 10
	lbl.modulate = col
	lbl.outline_modulate = Color(0.05, 0.06, 0.08, 1.0)
	add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.95, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)
