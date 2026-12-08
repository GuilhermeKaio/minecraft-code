class_name VoxelWorld
extends Node3D

signal world_changed
signal block_broken(pos: Vector2i, block_type: String)
signal fluid_reaction(pos: Vector2i, result_block: String)
signal origin_shifted(delta_x: int, new_origin_offset_x: int)
signal chunks_changed(telemetry: Dictionary)

const WORLD_WIDTH: int = 112
const WORLD_HEIGHT: int = 64
const BASE_SURFACE_Y: int = 28
const SPAWN_POS: Vector2i = Vector2i(int(WORLD_WIDTH * 0.5), BASE_SURFACE_Y + 1)

const BLOCK_CRACK_OVERLAY_SCENE: PackedScene = preload("res://scenes/effects/block_crack_overlay.tscn")
const VOXEL_TREE_SCENE: PackedScene = preload("res://scenes/world/voxel_tree.tscn")
const TREE_FELL_LAYER_INTERVAL_1X: float = 0.085
const DEFAULT_TERRAIN_CONFIG_PATH: String = "res://resources/terrain/rolling_hills.tres"
const DEFAULT_CHUNK_STREAM_CONFIG_PATH: String = "res://resources/world/default_chunk_stream.tres"
const DEFAULT_BG_LAYER_COUNT: int = 24
const MAX_BG_LAYER_COUNT: int = 256
const STATIC_SANDBOX_BG_LAYERS: int = 3
const BREAK_PARTICLE_POOL_SIZE: int = 16
const CHIP_PARTICLE_POOL_SIZE: int = 4
const STEAM_PARTICLE_POOL_SIZE: int = 12
const DEFAULT_BLOCK_RESOURCE_PATHS: Array[String] = [
	"res://resources/blocks/bedrock.tres",
	"res://resources/blocks/dirt.tres",
	"res://resources/blocks/grass.tres",
	"res://resources/blocks/wood.tres",
	"res://resources/blocks/leaves.tres",
	"res://resources/blocks/stone.tres",
	"res://resources/blocks/cobblestone.tres",
	"res://resources/blocks/obsidian.tres",
	"res://resources/blocks/iron.tres",
	"res://resources/blocks/gold.tres",
	"res://resources/blocks/diamond.tres",
	"res://resources/blocks/water.tres",
	"res://resources/blocks/lava.tres",
]

@export_range(1, 256) var bg_layer_count: int = DEFAULT_BG_LAYER_COUNT
@export var auto_generate_on_ready: bool = true
@export var block_definitions: Array[BlockDefinition] = []
@export var default_terrain_config: TerrainConfig
@export var chunk_stream_config: ChunkStreamConfig

const BLOCK_COLORS: Dictionary = {
	"bedrock": Color(0.14, 0.16, 0.20),
	"stone": Color(0.48, 0.52, 0.58),
	"cobblestone": Color(0.40, 0.42, 0.46),
	"obsidian": Color(0.14, 0.09, 0.24),
	"dirt": Color(0.55, 0.36, 0.24),
	"grass": Color(0.32, 0.68, 0.34),
	"wood": Color(0.68, 0.45, 0.26),
	"leaves": Color(0.18, 0.50, 0.22),
	"iron": Color(0.84, 0.78, 0.72),
	"gold": Color(0.98, 0.82, 0.22),
	"diamond": Color(0.18, 0.82, 0.92),
	"water": Color(0.14, 0.52, 0.92, 0.78),
	"lava": Color(0.98, 0.34, 0.05, 0.94),
}

# Interactive plane (Z = 0) and background wall planes (Z = -1, -2, ...)
var _fg_blocks: Dictionary = {}       # Vector2i -> String
var _fluid_states: Dictionary = {}    # Vector2i -> int (finite world)
var _bg_blocks: Dictionary = {}       # Vector3i -> String
var _fg_multimeshes: Dictionary = {}  # String -> MultiMeshInstance3D
var _bg_multimeshes: Dictionary = {}  # String ("layer:type") -> MultiMeshInstance3D
var _fg_instance_map: Dictionary = {} # Vector2i -> Dictionary {type, idx}
var _fg_tween_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D (on-demand for miner tweens)
var _crack_overlays: Dictionary = {}  # Vector2i -> BlockCrackOverlay
var _block_defs: Dictionary = {}      # String -> BlockDefinition
var _batch_building: bool = false
var _static_fluid_mesh_inst: MeshInstance3D
var _fluid_sim: FluidSimulator
var fluid_simulation_enabled: bool = true
var fluid_speed_multiplier: float = 1.0
var _fluid_batch_updating: bool = false
var _dirty_solid_chunks: Dictionary = {}
var _dirty_fluid_chunks: Dictionary = {}
var _dirty_static_fluid: bool = false
var _fluid_batch_mutated: bool = false

var current_seed: int = 1337
var active_terrain_config: TerrainConfig = null
var is_procedural_world: bool = false
var is_infinite_world: bool = false
var origin_offset_x: int = 0
var _active_bg_layer_count: int = DEFAULT_BG_LAYER_COUNT
var _surface_heights: PackedInt32Array = PackedInt32Array()
var _spawn_pos: Vector2i = SPAWN_POS
var _item_keys: Dictionary = {}       # Vector2i -> String deterministic item key
var _cave_cells: Dictionary = {}      # Vector2i -> true (carved foreground cave cells)
var last_ore_counts: Dictionary = {}
var last_vein_counts: Dictionary = {}
var last_cave_stats: Dictionary = {}

# Infinite chunk streaming & Floating Origin state
var _chunks_container: Node3D
var _loaded_chunks: Dictionary = {}        # int chunk_x -> VoxelChunk
var _pending_tasks: Dictionary = {}        # int chunk_x -> int WorkerThreadPool task_id
var _ready_chunk_queue: Array[Dictionary] = []
var _completed_chunk_xs: Array[int] = []
var _staged_ready_chunks: Array[Dictionary] = []
var _queue_mutex: Mutex = Mutex.new()
var _chunk_deltas: Dictionary = {}         # int chunk_x -> Dictionary { Vector2i: String }
var _chunk_fluid_deltas: Dictionary = {}   # int chunk_x -> Dictionary { Vector2i: int }
var _collected_item_keys: Dictionary = {}  # String item_key -> true
var _custom_level_blocks: Dictionary = {}  # int chunk_x -> Dictionary { Vector2i: String }
var _generation_id: int = 0
var _stream_context: Dictionary = {}
var _last_stream_center_chunk: int = 0
var _last_stream_focus_x: int = 0
var _stream_window_dirty: bool = true
var shadows_enabled: bool = true

var _cube_mesh: BoxMesh
var _particle_mesh: BoxMesh
var _particle_mat: StandardMaterial3D
var _block_shader: Shader
var _chunk_shader: Shader
var _water_shader: Shader
var _lava_shader: Shader
var _fg_chunk_material: ShaderMaterial
var _bg_chunk_material: ShaderMaterial
var _water_material: ShaderMaterial
var _lava_material: ShaderMaterial
var _block_palette: Dictionary = {}
var _fg_materials: Dictionary = {}
var _bg_materials: Dictionary = {}

var _fg_container: Node3D
var _bg_container: Node3D
var _trees_container: Node3D
var _effects_container: Node3D
var _active_trees: Dictionary = {}          # String tree_id -> VoxelTree
var _trunk_pos_to_tree_id: Dictionary = {}  # Vector2i -> String tree_id
var _leaf_pos_to_tree_id: Dictionary = {}   # Vector2i -> String tree_id
var _felled_tree_ids: Dictionary = {}       # String tree_id -> true
var _static_tree_roots: Array[Vector2i] = []
var _tree_felling_token: int = 0
var _break_particle_pool: Array[CPUParticles3D] = []
var _chip_particle_pool: Array[CPUParticles3D] = []
var _steam_particle_pool: Array[CPUParticles3D] = []
var _break_pool_index: int = 0
var _chip_pool_index: int = 0
var _steam_pool_index: int = 0


func _ready() -> void:
	_setup_resources()
	_fluid_sim = FluidSimulator.new(self)
	_fg_container = Node3D.new()
	_fg_container.name = "ForegroundLayer"
	add_child(_fg_container)

	_static_fluid_mesh_inst = MeshInstance3D.new()
	_static_fluid_mesh_inst.name = "StaticFluidMesh"
	_static_fluid_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fg_container.add_child(_static_fluid_mesh_inst)

	_bg_container = Node3D.new()
	_bg_container.name = "BackgroundLayer"
	add_child(_bg_container)

	_chunks_container = Node3D.new()
	_chunks_container.name = "ChunksLayer"
	add_child(_chunks_container)

	_trees_container = Node3D.new()
	_trees_container.name = "TreesLayer"
	add_child(_trees_container)

	_effects_container = Node3D.new()
	_effects_container.name = "EffectsLayer"
	add_child(_effects_container)
	_init_particle_pools()

	if auto_generate_on_ready:
		reset_world()


func _exit_tree() -> void:
	_wait_and_clear_pending_tasks()


func _process(delta: float) -> void:
	if is_infinite_world:
		pump_async_chunks()
	if fluid_simulation_enabled and _fluid_sim != null:
		if not is_inside_tree() or not get_tree().paused:
			_fluid_sim.process(delta, fluid_speed_multiplier)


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

	for i: int in range(STEAM_PARTICLE_POOL_SIZE):
		var steam := CPUParticles3D.new()
		steam.name = "SteamParticles_%d" % i
		steam.mesh = _particle_mesh
		steam.material_override = _particle_mat
		steam.one_shot = true
		steam.emitting = false
		steam.explosiveness = 0.72
		steam.amount = 14
		steam.lifetime = 0.65
		steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		steam.emission_box_extents = Vector3(0.32, 0.16, 0.32)
		steam.direction = Vector3(0.0, 1.0, 0.20)
		steam.spread = 52.0
		steam.initial_velocity_min = 0.8
		steam.initial_velocity_max = 1.8
		steam.gravity = Vector3(0.0, 2.6, 0.0)
		steam.scale_amount_min = 0.55
		steam.scale_amount_max = 1.25
		_effects_container.add_child(steam)
		_steam_particle_pool.append(steam)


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
uniform bool is_background = false;
uniform float bg_max_layers = 64.0;
uniform vec4 bg_fog_color : source_color = vec4(0.471, 0.655, 1.0, 1.0);
uniform float bg_fog_strength : hint_range(0.0, 1.0) = 0.58;
uniform vec4 cave_fog_color : source_color = vec4(0.016, 0.020, 0.032, 1.0);
uniform float cave_darken_near : hint_range(0.0, 0.98) = 0.64;
uniform float cave_darken_far : hint_range(0.0, 0.99) = 0.92;
uniform float cave_bedrock_darken : hint_range(0.0, 0.50) = 0.22;
uniform float cave_fog_strength : hint_range(0.0, 1.0) = 0.78;
uniform float cave_transition_depth : hint_range(1.0, 8.0) = 3.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying float v_is_top;
varying float v_bg_depth;
varying float v_underground;
varying float v_bedrock_depth;

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = abs(NORMAL);
	v_is_top = step(0.5, NORMAL.y);
	v_bg_depth = is_background ? max(1.0, -(MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z) : 0.0;
	v_underground = is_background ? INSTANCE_CUSTOM.r : 0.0;
	v_bedrock_depth = is_background ? INSTANCE_CUSTOM.g : 0.0;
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

	float depth_t = is_background ? clamp((v_bg_depth - 1.0) / max(bg_max_layers - 1.0, 1.0), 0.0, 1.0) : 0.0;
	float underground_t = is_background ? clamp((v_underground * 10.0 - 1.0) / max(cave_transition_depth, 0.5), 0.0, 1.0) : 0.0;
	float eff_border_width = is_background ? border_width * (1.0 - depth_t * 0.65 * (1.0 - underground_t)) : border_width;
	float dist_to_edge = 0.5 - max(abs(face_uv.x), abs(face_uv.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float is_border = (eff_border_width > 0.001) ? (1.0 - smoothstep(eff_border_width - aa, eff_border_width + aa, dist_to_edge)) : 0.0;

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
	float eff_top_hi = is_background ? top_highlight * (1.0 - depth_t * 0.85) * (1.0 - underground_t) : top_highlight;
	if (v_is_top > 0.5) {
		col = mix(col, vec3(1.0), eff_top_hi);
	}
	if (is_background) {
		float surface_darken = mix(0.14, 0.40, pow(depth_t, 0.75));
		float sky_fog_amt = pow(depth_t, 1.25) * bg_fog_strength * (1.0 - underground_t);

		float cave_layer_t = clamp((v_bg_depth - 1.0) / 2.0, 0.0, 1.0);
		float cave_darken = clamp(mix(cave_darken_near, cave_darken_far, cave_layer_t) + v_bedrock_depth * cave_bedrock_darken, 0.0, 0.98);
		float cave_fog_amt = underground_t * clamp((0.25 + cave_layer_t * 0.55 + v_bedrock_depth * 0.25) * cave_fog_strength, 0.0, 0.95);

		float darken = mix(surface_darken, cave_darken, underground_t);
		col *= (1.0 - darken);
		vec3 bcol = border_color.rgb * (1.0 - darken);
		vec3 shaded = mix(col, bcol, is_border);
		shaded = mix(shaded, bg_fog_color.rgb, sky_fog_amt);
		ALBEDO = mix(shaded, cave_fog_color.rgb, cave_fog_amt);
	} else {
		ALBEDO = mix(col, border_color.rgb, is_border);
	}
	ROUGHNESS = 0.85;
	SPECULAR = is_background ? mix(0.15, 0.02, underground_t) : 0.15;
}
"""

	_chunk_shader = Shader.new()
	_chunk_shader.code = """
shader_type spatial;

uniform float border_width : hint_range(0.0, 0.2) = 0.045;
uniform float border_darken_mult : hint_range(0.0, 1.0) = 0.38;
uniform bool is_background = false;
uniform float bg_max_layers = 24.0;
uniform vec4 bg_fog_color : source_color = vec4(0.471, 0.655, 1.0, 1.0);
uniform float bg_fog_strength : hint_range(0.0, 1.0) = 0.58;
uniform vec4 cave_fog_color : source_color = vec4(0.016, 0.020, 0.032, 1.0);
uniform float cave_darken_near : hint_range(0.0, 0.98) = 0.64;
uniform float cave_darken_far : hint_range(0.0, 0.99) = 0.92;
uniform float cave_bedrock_darken : hint_range(0.0, 0.50) = 0.22;
uniform float cave_fog_strength : hint_range(0.0, 1.0) = 0.78;
uniform float cave_transition_depth : hint_range(1.0, 8.0) = 3.0;

varying vec3 v_col;
varying float v_top_hi;
varying float v_is_top;
varying float v_bg_depth;
varying float v_underground;
varying float v_bedrock_depth;

void vertex() {
	v_col = COLOR.rgb;
	v_top_hi = COLOR.a;
	v_is_top = step(0.5, NORMAL.y);
	v_bg_depth = is_background ? max(1.0, -VERTEX.z + 0.5) : 0.0;
	v_underground = is_background ? UV2.x : 0.0;
	v_bedrock_depth = is_background ? UV2.y : 0.0;
}

void fragment() {
	float depth_t = is_background ? clamp((v_bg_depth - 1.0) / max(bg_max_layers - 1.0, 1.0), 0.0, 1.0) : 0.0;
	float underground_t = is_background ? clamp((v_underground * 10.0 - 1.0) / max(cave_transition_depth, 0.5), 0.0, 1.0) : 0.0;

	float eff_border_width = is_background ? border_width * (1.0 - depth_t * 0.65 * (1.0 - underground_t)) : border_width;
	float dist_to_edge = 0.5 - max(abs(UV.x), abs(UV.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float is_border = (eff_border_width > 0.001) ? (1.0 - smoothstep(eff_border_width - aa, eff_border_width + aa, dist_to_edge)) : 0.0;

	vec3 col = v_col;
	float eff_top_hi = is_background ? v_top_hi * (1.0 - depth_t * 0.85) * (1.0 - underground_t) : v_top_hi;
	if (v_is_top > 0.5) {
		col = mix(col, vec3(1.0), eff_top_hi);
	}
	if (is_background) {
		float curve_a = depth_t * (1.35 - 0.35 * depth_t);
		float curve_b = depth_t * (0.70 + 0.30 * depth_t);
		float surface_darken = mix(0.14, 0.40, curve_a);
		float sky_fog_amt = curve_b * bg_fog_strength * (1.0 - underground_t);

		float cave_layer_t = clamp((v_bg_depth - 1.0) * 0.5, 0.0, 1.0);
		float cave_darken = clamp(mix(cave_darken_near, cave_darken_far, cave_layer_t) + v_bedrock_depth * cave_bedrock_darken, 0.0, 0.98);
		float cave_fog_amt = underground_t * clamp((0.25 + cave_layer_t * 0.55 + v_bedrock_depth * 0.25) * cave_fog_strength, 0.0, 0.95);

		float darken = mix(surface_darken, cave_darken, underground_t);
		col *= (1.0 - darken);
		vec3 bcol = col * border_darken_mult;
		vec3 shaded = mix(col, bcol, is_border);
		shaded = mix(shaded, bg_fog_color.rgb, sky_fog_amt);
		ALBEDO = mix(shaded, cave_fog_color.rgb, cave_fog_amt);
	} else {
		vec3 bcol = col * border_darken_mult;
		ALBEDO = mix(col, bcol, is_border);
	}
	ROUGHNESS = 0.85;
	SPECULAR = is_background ? mix(0.15, 0.02, underground_t) : 0.15;
}
"""

	_load_block_definitions()
	_block_palette.clear()

	_water_shader = load("res://shaders/fluid_water.gdshader") as Shader
	_lava_shader = load("res://shaders/fluid_lava.gdshader") as Shader

	_water_material = ShaderMaterial.new()
	if _water_shader != null:
		_water_material.shader = _water_shader

	_lava_material = ShaderMaterial.new()
	if _lava_shader != null:
		_lava_material.shader = _lava_shader
	var lava_def: BlockDefinition = get_block_definition("lava")
	if lava_def != null:
		_lava_material.set_shader_parameter("emission_energy", lava_def.emission_energy)

	for block_id: String in _block_defs.keys():
		var def: BlockDefinition = _block_defs[block_id]
		var col: Color = def.color
		var has_tex: bool = false
		_block_palette[block_id] = {
			"color": col.srgb_to_linear(),
			"top_highlight": def.top_highlight,
			"is_fluid": def.is_fluid,
		}

		if def.is_fluid:
			_fg_materials[block_id] = _water_material if block_id == "water" else _lava_material
			continue

		var fg_mat := ShaderMaterial.new()
		fg_mat.shader = _block_shader
		fg_mat.set_shader_parameter("base_color", col)
		fg_mat.set_shader_parameter("border_color", col.darkened(0.62))
		fg_mat.set_shader_parameter("border_width", 0.045)
		fg_mat.set_shader_parameter("top_highlight", def.top_highlight)
		fg_mat.set_shader_parameter("use_texture", has_tex)
		fg_mat.set_shader_parameter("tex_brightness", 1.0)
		fg_mat.set_shader_parameter("is_background", false)
		_fg_materials[block_id] = fg_mat

	_fg_chunk_material = ShaderMaterial.new()
	_fg_chunk_material.shader = _chunk_shader
	_fg_chunk_material.set_shader_parameter("border_width", 0.045)
	_fg_chunk_material.set_shader_parameter("border_darken_mult", 0.38)
	_fg_chunk_material.set_shader_parameter("is_background", false)

	_bg_chunk_material = ShaderMaterial.new()
	_bg_chunk_material.shader = _chunk_shader
	_bg_chunk_material.set_shader_parameter("border_width", 0.04)
	_bg_chunk_material.set_shader_parameter("border_darken_mult", 0.45)
	_bg_chunk_material.set_shader_parameter("is_background", true)
	_bg_chunk_material.set_shader_parameter("bg_max_layers", float(maxi(2, _active_bg_layer_count)))
	_bg_chunk_material.set_shader_parameter("bg_fog_color", Color("#78A7FF"))
	_bg_chunk_material.set_shader_parameter("cave_fog_color", Color("#040508"))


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
			if block_id == "grass":
				fallback.top_highlight = 0.12
			elif block_id == "leaves":
				fallback.top_highlight = 0.08
			else:
				fallback.top_highlight = 0.04
			fallback.mineable = (block_id != "bedrock" and block_id != "water" and block_id != "lava")
			fallback.is_solid = (block_id != "water" and block_id != "lava")
			fallback.is_hazardous = (block_id == "lava")
			fallback.is_fluid = (block_id == "water" or block_id == "lava")
			if block_id == "water":
				fallback.fluid_max_spread = 7
				fallback.fluid_flow_interval = 0.25
				fallback.fluid_drag = 0.68
				fallback.top_highlight = 0.14
			elif block_id == "lava":
				fallback.fluid_max_spread = 3
				fallback.fluid_flow_interval = 0.75
				fallback.fluid_drag = 0.50
				fallback.emission_energy = 1.25
				fallback.top_highlight = 0.10
			if block_id == "bedrock" or fallback.is_fluid:
				fallback.break_duration = 0.0
			elif block_id == "leaves":
				fallback.break_duration = 0.35
			elif block_id == "cobblestone":
				fallback.break_duration = 1.4
			elif block_id == "obsidian":
				fallback.break_duration = 3.2
			else:
				fallback.break_duration = 1.0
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


## Returns the foreground ShaderMaterial for a given block type, or null if unavailable.
func get_block_material(block_type: String) -> Material:
	return _fg_materials.get(block_type, null)


func _resolve_active_cave_config(cave_cfg: CaveConfig = null) -> CaveConfig:
	if cave_cfg != null:
		return cave_cfg
	if active_terrain_config != null:
		return active_terrain_config.get_effective_cave_config()
	return CaveGenerator.load_default_config()


func _apply_shading_to_bg_material(bg_mat: ShaderMaterial, cave_cfg: CaveConfig) -> void:
	if bg_mat == null or cave_cfg == null:
		return
	bg_mat.set_shader_parameter("cave_darken_near", cave_cfg.cave_darken_near)
	bg_mat.set_shader_parameter("cave_darken_far", cave_cfg.cave_darken_far)
	bg_mat.set_shader_parameter("cave_bedrock_darken", cave_cfg.cave_bedrock_darken)
	bg_mat.set_shader_parameter("cave_fog_strength", cave_cfg.cave_fog_strength)
	bg_mat.set_shader_parameter("bg_fog_strength", cave_cfg.surface_fog_strength)
	bg_mat.set_shader_parameter("cave_transition_depth", cave_cfg.cave_transition_depth)


## Updates background cave darkening and fog shader uniforms in real time without rebuilding meshes.
func apply_cave_shading_from_config(cave_cfg: CaveConfig = null) -> void:
	var resolved_cave: CaveConfig = _resolve_active_cave_config(cave_cfg)
	if _bg_chunk_material != null:
		_bg_chunk_material.set_shader_parameter("bg_max_layers", float(maxi(2, _active_bg_layer_count)))
		_apply_shading_to_bg_material(_bg_chunk_material, resolved_cave)
	for mat_val: Variant in _bg_materials.values():
		if mat_val is ShaderMaterial:
			_apply_shading_to_bg_material(mat_val as ShaderMaterial, resolved_cave)


## Toggles shadow casting on foreground world geometry and 3D tree canopies in real time.
func set_shadows_enabled(enabled: bool) -> void:
	shadows_enabled = enabled
	for chunk: VoxelChunk in _loaded_chunks.values():
		chunk.set_shadows_enabled(enabled)
	for tree: VoxelTree in _active_trees.values():
		if is_instance_valid(tree):
			tree.set_shadows_enabled(enabled)
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mm_inst: MultiMeshInstance3D in _fg_multimeshes.values():
		if is_instance_valid(mm_inst):
			mm_inst.cast_shadow = mode


func _get_bg_material(block_type: String) -> ShaderMaterial:
	var bg_mat: ShaderMaterial
	if _bg_materials.has(block_type):
		bg_mat = _bg_materials[block_type]
	else:
		var col: Color = get_block_color(block_type)
		var def: BlockDefinition = get_block_definition(block_type)
		var base_top_hi: float = def.top_highlight if def != null else 0.0
		bg_mat = ShaderMaterial.new()
		bg_mat.shader = _block_shader
		bg_mat.set_shader_parameter("base_color", col)
		bg_mat.set_shader_parameter("border_color", col.darkened(0.55))
		bg_mat.set_shader_parameter("border_width", 0.04)
		bg_mat.set_shader_parameter("top_highlight", base_top_hi)
		bg_mat.set_shader_parameter("use_texture", false)
		bg_mat.set_shader_parameter("tex_brightness", 1.0)
		bg_mat.set_shader_parameter("is_background", true)
		bg_mat.set_shader_parameter("bg_fog_color", Color("#78A7FF"))
		bg_mat.set_shader_parameter("cave_fog_color", Color("#040508"))
		_bg_materials[block_type] = bg_mat
	bg_mat.set_shader_parameter("bg_max_layers", float(maxi(2, _active_bg_layer_count)))
	_apply_shading_to_bg_material(bg_mat, _resolve_active_cave_config())
	return bg_mat


func reset_world() -> void:
	if is_procedural_world:
		generate_procedural_world(active_terrain_config, current_seed)
		return
	is_infinite_world = false
	origin_offset_x = 0
	_felled_tree_ids.clear()
	_clear_all_blocks()
	_surface_heights.clear()
	_spawn_pos = SPAWN_POS
	_batch_building = true
	_build_static_sandbox()
	_batch_building = false
	_rebuild_all_multimeshes()
	_rebuild_static_fluid_mesh()
	_spawn_static_trees()
	if _fluid_sim != null:
		_fluid_sim.enqueue_unsettled_in_cells(_fg_blocks)
	world_changed.emit()


## Returns the active ChunkStreamConfig resource (or loads the default preset).
func get_chunk_stream_config() -> ChunkStreamConfig:
	if chunk_stream_config != null:
		return chunk_stream_config
	if ResourceLoader.exists(DEFAULT_CHUNK_STREAM_CONFIG_PATH):
		var loaded := load(DEFAULT_CHUNK_STREAM_CONFIG_PATH) as ChunkStreamConfig
		if loaded != null:
			chunk_stream_config = loaded
			return chunk_stream_config
	chunk_stream_config = ChunkStreamConfig.new()
	return chunk_stream_config


## Generates an infinite chunked procedural world from a TerrainConfig and seed, returning the resolved spawn position.
func generate_procedural_world(config: TerrainConfig = null, seed_value: int = -1, spawn_x: int = 0) -> Vector2i:
	var resolved_config: TerrainConfig = _resolve_terrain_config(config)
	var resolved_seed: int = seed_value if seed_value >= 0 else current_seed
	if resolved_seed <= 0:
		resolved_seed = resolved_config.default_seed

	_active_bg_layer_count = clampi(bg_layer_count, 1, MAX_BG_LAYER_COUNT)
	_felled_tree_ids.clear()
	_clear_all_blocks()
	_chunk_deltas.clear()
	_chunk_fluid_deltas.clear()
	_collected_item_keys.clear()
	_custom_level_blocks.clear()

	active_terrain_config = resolved_config
	current_seed = resolved_seed
	is_procedural_world = true
	is_infinite_world = true
	origin_offset_x = 0

	var scfg: ChunkStreamConfig = get_chunk_stream_config()
	_generation_id += 1
	_stream_context = TerrainGenerator.build_thread_safe_context(
		resolved_config,
		resolved_seed,
		WORLD_HEIGHT,
		_active_bg_layer_count,
		scfg,
		_collected_item_keys,
		_generation_id,
		_block_palette,
		spawn_x,
		_felled_tree_ids
	)

	var center_chunk: int = scfg.world_x_to_chunk_x(spawn_x)
	_last_stream_center_chunk = center_chunk
	_last_stream_focus_x = spawn_x
	_stream_window_dirty = false
	for offset: int in range(-scfg.load_radius, scfg.load_radius + 1):
		_ensure_chunk_loaded_sync(center_chunk + offset)

	var surface_y: int = get_surface_y(spawn_x)
	var resolved_spawn_y: int = clampi(surface_y + 1, 2, WORLD_HEIGHT - 2)
	_spawn_pos = Vector2i(spawn_x, resolved_spawn_y)
	set_block(_spawn_pos, "air", false)
	set_block(_spawn_pos + Vector2i(0, 1), "air", false)

	_recompute_infinite_stats()
	apply_cave_shading_from_config(resolved_config.get_effective_cave_config())
	world_changed.emit()
	chunks_changed.emit(get_chunk_telemetry())
	return _spawn_pos


func _resolve_terrain_config(config: TerrainConfig) -> TerrainConfig:
	if config != null:
		return config
	if active_terrain_config != null:
		return active_terrain_config
	if default_terrain_config != null:
		return default_terrain_config
	if ResourceLoader.exists(DEFAULT_TERRAIN_CONFIG_PATH):
		var loaded := load(DEFAULT_TERRAIN_CONFIG_PATH) as TerrainConfig
		if loaded != null:
			return loaded
	return TerrainConfig.new()


## Re-populates subsurface ore veins in-place without rebuilding background layers.
func regenerate_ores_only() -> Dictionary:
	if not is_procedural_world:
		return {}
	var cfg: TerrainConfig = _resolve_terrain_config(active_terrain_config)

	if is_infinite_world:
		_wait_and_clear_pending_tasks()
		_collected_item_keys.clear()
		_generation_id += 1
		_stream_context = TerrainGenerator.build_thread_safe_context(
			cfg,
			current_seed,
			WORLD_HEIGHT,
			_active_bg_layer_count,
			get_chunk_stream_config(),
			_collected_item_keys,
			_generation_id,
			_block_palette,
			_spawn_pos.x,
			_felled_tree_ids
		)
		for cx: int in _loaded_chunks.keys():
			var chunk: VoxelChunk = _loaded_chunks[cx]
			var data: Dictionary = TerrainGenerator.generate_chunk(_stream_context, cx)
			var custom_map: Dictionary = _custom_level_blocks.get(cx, {})
			var delta_map: Dictionary = _chunk_deltas.get(cx, {})
			var fluid_delta_map: Dictionary = _chunk_fluid_deltas.get(cx, {})
			chunk.apply_regenerated_fg_data(data, Callable(self, "_is_valid_block_type"), delta_map, custom_map, fluid_delta_map)
			if _fluid_sim != null:
				_fluid_sim.enqueue_unsettled_in_cells(chunk.fg_blocks)
		_recompute_infinite_stats()
		world_changed.emit()
		chunks_changed.emit(get_chunk_telemetry())
		return {"ore_counts": last_ore_counts, "vein_counts": last_vein_counts}

	if _surface_heights.size() != WORLD_WIDTH:
		return {}
	var rules: Array[OreDensityRule] = cfg.get_effective_ore_rules()
	var ore_ids: Dictionary = {"iron": true, "gold": true, "diamond": true}
	for rule: OreDensityRule in rules:
		if rule != null and rule.block_id != "":
			ore_ids[rule.block_id] = true

	for pos: Vector2i in _fg_blocks.keys():
		if ore_ids.has(_fg_blocks[pos]):
			_fg_blocks[pos] = "stone"

	_item_keys.clear()
	_cave_cells.clear()
	last_ore_counts.clear()
	last_vein_counts.clear()
	last_cave_stats.clear()
	_clear_fg_multimeshes()

	if cfg.enable_ore_bands:
		var cave_bonus: float = cfg.get_effective_cave_config().cave_wall_ore_bonus if cfg.enable_caves else 0.0
		var ore_result: Dictionary = OreDensityGenerator.populate_ores(
			_fg_blocks,
			_surface_heights,
			rules,
			current_seed,
			WORLD_WIDTH,
			WORLD_HEIGHT,
			{},
			_cave_cells,
			cave_bonus
		)
		_item_keys = ore_result.get("item_keys", {})
		last_ore_counts = ore_result.get("ore_counts", {})
		last_vein_counts = ore_result.get("vein_counts", {})

	_rebuild_fg_multimeshes()
	world_changed.emit()
	return {"ore_counts": last_ore_counts, "vein_counts": last_vein_counts}


## Returns the resolved spawn position for the active world or level.
func get_spawn_pos() -> Vector2i:
	return _spawn_pos


## Returns the highest non-air block Y coordinate at column `x`.
func get_surface_y(x: int) -> int:
	if is_infinite_world:
		var scfg: ChunkStreamConfig = get_chunk_stream_config()
		var cx: int = scfg.world_x_to_chunk_x(x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk == null:
			chunk = _ensure_chunk_loaded_sync(cx)
		if chunk != null:
			return chunk.get_surface_y(x, WORLD_HEIGHT)
		return 0
	if x >= 0 and x < _surface_heights.size() and not _surface_heights.is_empty():
		return _surface_heights[x]
	for y: int in range(WORLD_HEIGHT - 1, -1, -1):
		if is_solid(Vector2i(x, y)):
			return y
	return 0


## Returns the deterministic item key at `pos`, or an empty string if none.
func get_item_key(pos: Vector2i) -> String:
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk != null:
			return chunk.item_keys.get(pos, "")
		return ""
	return _item_keys.get(pos, "")


## Returns a shallow copy of all deterministic item keys for the active world.
func get_all_item_keys() -> Dictionary:
	if is_infinite_world:
		var merged: Dictionary = {}
		for chunk: VoxelChunk in _loaded_chunks.values():
			merged.merge(chunk.item_keys, true)
		return merged
	return _item_keys.duplicate()


## Samples the normalized ore density in [0.0, 1.0] for `block_id` at `pos` under the active seed.
func sample_ore_density(pos: Vector2i, block_id: String) -> float:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return 0.0
	if not is_infinite_world and (pos.x < 0 or pos.x >= WORLD_WIDTH):
		return 0.0
	var cfg: TerrainConfig = _resolve_terrain_config(active_terrain_config)
	var rules: Array[OreDensityRule] = cfg.get_effective_ore_rules()
	for rule: OreDensityRule in rules:
		if rule != null and rule.block_id == block_id:
			var noise: FastNoiseLite = rule.create_density_noise(current_seed)
			return OreDensityGenerator.sample_density(rule, noise, pos.x, pos.y, get_surface_y(pos.x))
	return 0.0


## Returns true if `pos` lies within valid world/loaded-chunk coordinates.
func is_pos_in_bounds(pos: Vector2i) -> bool:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return false
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		return _loaded_chunks.has(cx)
	return pos.x >= 0 and pos.x < WORLD_WIDTH


## Returns true if `pos` is an editable grid cell (excluding bottom floor bedrock and finite side walls).
func is_pos_editable(pos: Vector2i) -> bool:
	if pos.y < 1 or pos.y >= WORLD_HEIGHT:
		return false
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		return _loaded_chunks.has(cx)
	return pos.x >= 1 and pos.x < WORLD_WIDTH - 1


## Returns the contiguous loaded horizontal world-grid bounds `[min_x, max_x]` around the stream center.
func get_loaded_world_x_bounds() -> Vector2:
	if not is_infinite_world:
		return Vector2(1.0, float(WORLD_WIDTH - 2))
	var scfg: ChunkStreamConfig = get_chunk_stream_config()
	if _loaded_chunks.is_empty():
		return Vector2(float(-scfg.chunk_width), float(scfg.chunk_width - 1))
	var center_cx: int = _last_stream_center_chunk
	if not _loaded_chunks.has(center_cx):
		var keys: Array = _loaded_chunks.keys()
		keys.sort()
		center_cx = int(keys[keys.size() >> 1])
	var min_cx: int = center_cx
	while _loaded_chunks.has(min_cx - 1):
		min_cx -= 1
	var max_cx: int = center_cx
	while _loaded_chunks.has(max_cx + 1):
		max_cx += 1
	return Vector2(
		float(min_cx * scfg.chunk_width),
		float((max_cx + 1) * scfg.chunk_width - 1)
	)


## Returns runtime chunk streaming and Floating Origin telemetry for debug overlays and tests.
func get_chunk_telemetry() -> Dictionary:
	var scfg: ChunkStreamConfig = get_chunk_stream_config()
	return {
		"is_infinite": is_infinite_world,
		"loaded_count": _loaded_chunks.size(),
		"pending_count": _pending_tasks.size(),
		"queued_count": _staged_ready_chunks.size() + _ready_chunk_queue.size(),
		"delta_chunks": _chunk_deltas.size(),
		"origin_offset_x": origin_offset_x,
		"center_chunk": _last_stream_center_chunk,
		"chunk_width": scfg.chunk_width,
	}


## Loads the world layout defined by a TutorialChapter, supporting static sandbox or procedural terrain.
func load_chapter(chapter: TutorialChapter) -> void:
	if chapter == null:
		reset_world()
		return
	if chapter.use_procedural_terrain:
		var chapter_seed: int = chapter.world_seed
		if chapter_seed <= 0:
			if is_procedural_world and active_terrain_config == chapter.terrain_config and current_seed > 0:
				chapter_seed = current_seed
			else:
				chapter_seed = randi_range(1, 999999)
		var spawn_x: int = 0
		if not chapter.auto_spawn_on_surface or chapter.spawn_pos != SPAWN_POS:
			spawn_x = chapter.spawn_pos.x
		generate_procedural_world(chapter.terrain_config, chapter_seed, spawn_x)
		if not chapter.custom_blocks.is_empty():
			var scfg: ChunkStreamConfig = get_chunk_stream_config()
			for pos_key: Variant in chapter.custom_blocks.keys():
				if pos_key is Vector2i:
					var cpos: Vector2i = pos_key as Vector2i
					var btype: String = str(chapter.custom_blocks[pos_key])
					var cx: int = scfg.world_x_to_chunk_x(cpos.x)
					if not _custom_level_blocks.has(cx):
						_custom_level_blocks[cx] = {}
					_custom_level_blocks[cx][cpos] = btype
					if _loaded_chunks.has(cx):
						set_block(cpos, btype, false)
						if _chunk_deltas.has(cx):
							_chunk_deltas[cx].erase(cpos)
							if _chunk_deltas[cx].is_empty():
								_chunk_deltas.erase(cx)
		if not chapter.auto_spawn_on_surface:
			_spawn_pos = chapter.spawn_pos
		world_changed.emit()
		return

	is_procedural_world = false
	is_infinite_world = false
	origin_offset_x = 0
	_surface_heights.clear()
	_spawn_pos = chapter.spawn_pos
	_felled_tree_ids.clear()
	_clear_all_blocks()
	_batch_building = true
	if chapter.use_default_sandbox:
		_build_static_sandbox()
	else:
		for x in range(WORLD_WIDTH):
			set_block(Vector2i(x, 0), "bedrock", false)
		for y in range(WORLD_HEIGHT):
			set_block(Vector2i(0, y), "bedrock", false)
			set_block(Vector2i(WORLD_WIDTH - 1, y), "bedrock", false)
	for pos_key: Variant in chapter.custom_blocks.keys():
		if pos_key is Vector2i:
			set_block(pos_key as Vector2i, str(chapter.custom_blocks[pos_key]), false)
	_batch_building = false
	_rebuild_all_multimeshes()
	_rebuild_static_fluid_mesh()
	_spawn_static_trees()
	if _fluid_sim != null:
		_fluid_sim.enqueue_unsettled_in_cells(_fg_blocks)
	world_changed.emit()


## Captures a lightweight snapshot of the current foreground world state for per-task checkpoints.
func capture_snapshot() -> Dictionary:
	if is_infinite_world:
		return {
			"is_infinite": true,
			"seed": current_seed,
			"terrain_config": active_terrain_config,
			"spawn_pos": _spawn_pos,
			"chunk_deltas": _chunk_deltas.duplicate(true),
			"chunk_fluid_deltas": _chunk_fluid_deltas.duplicate(true),
			"collected_item_keys": _collected_item_keys.duplicate(true),
			"custom_level_blocks": _custom_level_blocks.duplicate(true),
			"felled_tree_ids": _felled_tree_ids.duplicate(true),
		}
	return {
		"is_infinite": false,
		"spawn_pos": _spawn_pos,
		"fg_blocks": _fg_blocks.duplicate(true),
		"fluid_states": _fluid_states.duplicate(true),
		"felled_tree_ids": _felled_tree_ids.duplicate(true),
		"static_tree_roots": _static_tree_roots.duplicate(),
	}


## Restores a previously captured foreground world snapshot without resetting background geometry when possible.
func restore_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	if bool(snapshot.get("is_infinite", false)):
		var resolved_config: TerrainConfig = _resolve_terrain_config(snapshot.get("terrain_config") as TerrainConfig)
		var resolved_seed: int = int(snapshot.get("seed", current_seed))
		var saved_spawn: Vector2i = snapshot.get("spawn_pos", SPAWN_POS) as Vector2i
		_active_bg_layer_count = clampi(bg_layer_count, 1, MAX_BG_LAYER_COUNT)
		_clear_all_blocks()
		_chunk_deltas = (snapshot.get("chunk_deltas", {}) as Dictionary).duplicate(true)
		_chunk_fluid_deltas = (snapshot.get("chunk_fluid_deltas", {}) as Dictionary).duplicate(true)
		_collected_item_keys = (snapshot.get("collected_item_keys", {}) as Dictionary).duplicate(true)
		_custom_level_blocks = (snapshot.get("custom_level_blocks", {}) as Dictionary).duplicate(true)
		_felled_tree_ids = (snapshot.get("felled_tree_ids", {}) as Dictionary).duplicate(true)

		active_terrain_config = resolved_config
		current_seed = resolved_seed
		is_procedural_world = true
		is_infinite_world = true
		origin_offset_x = 0

		var scfg: ChunkStreamConfig = get_chunk_stream_config()
		_generation_id += 1
		_stream_context = TerrainGenerator.build_thread_safe_context(
			resolved_config,
			resolved_seed,
			WORLD_HEIGHT,
			_active_bg_layer_count,
			scfg,
			_collected_item_keys,
			_generation_id,
			_block_palette,
			saved_spawn.x,
			_felled_tree_ids
		)

		var center_chunk: int = scfg.world_x_to_chunk_x(saved_spawn.x)
		_last_stream_center_chunk = center_chunk
		_last_stream_focus_x = saved_spawn.x
		_stream_window_dirty = false
		for offset: int in range(-scfg.load_radius, scfg.load_radius + 1):
			_ensure_chunk_loaded_sync(center_chunk + offset)

		_spawn_pos = saved_spawn
		_recompute_infinite_stats()
		apply_cave_shading_from_config(resolved_config.get_effective_cave_config())
		world_changed.emit()
		chunks_changed.emit(get_chunk_telemetry())
		return

	_tree_felling_token += 1
	_clear_fg_multimeshes()
	_clear_static_tree_nodes()
	if _fluid_sim != null:
		_fluid_sim.reset()
	_fg_blocks = (snapshot.get("fg_blocks", {}) as Dictionary).duplicate(true)
	_fluid_states = (snapshot.get("fluid_states", {}) as Dictionary).duplicate(true)
	_spawn_pos = snapshot.get("spawn_pos", SPAWN_POS) as Vector2i
	_felled_tree_ids = (snapshot.get("felled_tree_ids", {}) as Dictionary).duplicate(true)
	_static_tree_roots.clear()
	for r_var: Variant in (snapshot.get("static_tree_roots", []) as Array):
		if r_var is Vector2i:
			_static_tree_roots.append(r_var as Vector2i)
	_rebuild_fg_multimeshes()
	_rebuild_static_fluid_mesh()
	_spawn_static_trees()
	if _fluid_sim != null:
		_fluid_sim.enqueue_unsettled_in_cells(_fg_blocks)
	world_changed.emit()


func _clear_fg_multimeshes() -> void:
	for mm_inst: MultiMeshInstance3D in _fg_multimeshes.values():
		mm_inst.queue_free()
	for node: MeshInstance3D in _fg_tween_nodes.values():
		if is_instance_valid(node):
			node.queue_free()
	for overlay: BlockCrackOverlay in _crack_overlays.values():
		if is_instance_valid(overlay):
			overlay.queue_free()
	_fg_multimeshes.clear()
	_fg_instance_map.clear()
	_fg_tween_nodes.clear()
	_crack_overlays.clear()
	if _static_fluid_mesh_inst != null and is_instance_valid(_static_fluid_mesh_inst):
		_static_fluid_mesh_inst.mesh = null


func _wait_and_clear_pending_tasks() -> void:
	_generation_id += 1
	var task_ids: Array = _pending_tasks.values()
	for tid_var: Variant in task_ids:
		WorkerThreadPool.wait_for_task_completion(int(tid_var))
	_pending_tasks.clear()
	_staged_ready_chunks.clear()
	_queue_mutex.lock()
	_ready_chunk_queue.clear()
	_completed_chunk_xs.clear()
	_queue_mutex.unlock()


func _clear_infinite_chunks() -> void:
	_tree_felling_token += 1
	_wait_and_clear_pending_tasks()
	for chunk: VoxelChunk in _loaded_chunks.values():
		if is_instance_valid(chunk):
			_unregister_chunk_trees(chunk)
			chunk.queue_free()
	_loaded_chunks.clear()
	_stream_context.clear()


func _clear_static_tree_nodes() -> void:
	_active_trees.clear()
	_trunk_pos_to_tree_id.clear()
	_leaf_pos_to_tree_id.clear()
	if _trees_container != null and is_instance_valid(_trees_container):
		for child: Node in _trees_container.get_children():
			child.queue_free()


func _clear_all_blocks() -> void:
	_tree_felling_token += 1
	_clear_infinite_chunks()
	_clear_fg_multimeshes()
	_clear_static_tree_nodes()
	_static_tree_roots.clear()
	for mm_inst: MultiMeshInstance3D in _bg_multimeshes.values():
		mm_inst.queue_free()
	for p: CPUParticles3D in _break_particle_pool:
		if is_instance_valid(p):
			p.emitting = false
	for p: CPUParticles3D in _chip_particle_pool:
		if is_instance_valid(p):
			p.emitting = false
	for p: CPUParticles3D in _steam_particle_pool:
		if is_instance_valid(p):
			p.emitting = false
	_bg_multimeshes.clear()
	_fg_blocks.clear()
	_fluid_states.clear()
	_bg_blocks.clear()
	if _fluid_sim != null:
		_fluid_sim.reset()
	_dirty_solid_chunks.clear()
	_dirty_fluid_chunks.clear()
	_dirty_static_fluid = false
	_fluid_batch_updating = false
	_item_keys.clear()
	_cave_cells.clear()
	last_ore_counts.clear()
	last_vein_counts.clear()
	last_cave_stats.clear()


func _build_static_sandbox() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var sy: int = BASE_SURFACE_Y # 28
	var sx: int = SPAWN_POS.x - 3 # Offset so SPAWN_POS.x aligns with local x = 3

	# 1. Background cave/earth walls (Z = -1 .. -static_layers) for 2.5D depth
	var static_layers: int = mini(bg_layer_count, STATIC_SANDBOX_BG_LAYERS)
	_active_bg_layer_count = static_layers
	var prev_tops: PackedInt32Array = PackedInt32Array()
	prev_tops.resize(WORLD_WIDTH)
	for layer in range(1, static_layers + 1):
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

	# 6. Extended 4x world features on BOTH left and right sides of the map (3D Oak trees)
	var oak_tmpl: Dictionary = VoxelTree.get_oak_template()
	for tx in [10, 22, 36, 48, 84, 96, 105]:
		for ty in range(1, WORLD_HEIGHT - VoxelTree.TREE_CLEAR_HEIGHT - 1):
			if get_block(Vector2i(tx, ty)) == "grass":
				var root_pos := Vector2i(tx, ty)
				var trunk_offsets: Array[Vector2i] = oak_tmpl["trunk_offsets"]
				for t_off: Vector2i in trunk_offsets:
					set_block(root_pos + t_off, "wood", false)
				var leaf_offsets: Array[Vector2i] = oak_tmpl["fg_leaf_offsets"]
				for l_off: Vector2i in leaf_offsets:
					var lpos: Vector2i = root_pos + l_off
					if not _fg_blocks.has(lpos):
						set_block(lpos, "leaves", false)
				_static_tree_roots.append(root_pos)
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
		_active_bg_layer_count, _fg_blocks.size(), _bg_blocks.size(), build_ms
	])


func _ensure_chunk_loaded_sync(chunk_x: int) -> VoxelChunk:
	if _loaded_chunks.has(chunk_x):
		return _loaded_chunks[chunk_x]
	if _stream_context.is_empty():
		return null
	for i: int in range(_staged_ready_chunks.size()):
		var staged: Dictionary = _staged_ready_chunks[i]
		if int(staged["chunk_x"]) == chunk_x and int(staged.get("generation_id", -1)) == _generation_id:
			_staged_ready_chunks.remove_at(i)
			return _commit_chunk_data(staged)
	var data: Dictionary = TerrainGenerator.generate_chunk(_stream_context, chunk_x)
	return _commit_chunk_data(data)


func _is_fg_solid_loaded(pos: Vector2i) -> bool:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return true
	var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
	var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
	if chunk == null:
		return false
	if not chunk.fg_blocks.has(pos) or chunk._hidden_fg_cells.has(pos):
		return false
	return is_block_type_solid(String(chunk.fg_blocks[pos]))


func _commit_chunk_data(data: Dictionary) -> VoxelChunk:
	if int(data.get("generation_id", -1)) != _generation_id:
		return null
	var cx: int = int(data["chunk_x"])
	if _loaded_chunks.has(cx):
		return _loaded_chunks[cx]
	var water_def: BlockDefinition = get_block_definition("water")
	var lava_def: BlockDefinition = get_block_definition("lava")
	var w_spread: int = water_def.fluid_max_spread if water_def != null else 7
	var l_spread: int = lava_def.fluid_max_spread if lava_def != null else 3
	var chunk := VoxelChunk.new()
	chunk.setup_from_data(
		data,
		_cube_mesh,
		_fg_chunk_material,
		_bg_chunk_material,
		_block_palette,
		origin_offset_x,
		Callable(self, "_is_valid_block_type"),
		shadows_enabled,
		Callable(self, "_is_fg_solid_loaded"),
		_chunk_deltas.get(cx, {}),
		_custom_level_blocks.get(cx, {}),
		_water_material,
		_lava_material,
		w_spread,
		l_spread,
		Callable(self, "_get_fluid_neighbor_info"),
		_chunk_fluid_deltas.get(cx, {})
	)
	_chunks_container.add_child(chunk)
	_loaded_chunks[cx] = chunk
	_spawn_chunk_trees(chunk)
	if _fluid_sim != null:
		_fluid_sim.enqueue_unsettled_in_cells(chunk.fg_blocks)
	return chunk


func _recompute_infinite_stats() -> void:
	var ore_totals: Dictionary = {}
	var vein_totals: Dictionary = {}
	var fg_carved_total: int = 0
	var bg_carved_total: int = 0
	var eligible_total: int = 0
	for chunk: VoxelChunk in _loaded_chunks.values():
		for bid: Variant in chunk.ore_counts.keys():
			ore_totals[bid] = int(ore_totals.get(bid, 0)) + int(chunk.ore_counts[bid])
		for bid: Variant in chunk.vein_counts.keys():
			vein_totals[bid] = int(vein_totals.get(bid, 0)) + int(chunk.vein_counts[bid])
		if not chunk.cave_stats.is_empty():
			fg_carved_total += int(chunk.cave_stats.get("fg_carved_count", 0))
			bg_carved_total += int(chunk.cave_stats.get("bg_carved_count", 0))
			eligible_total += int(chunk.cave_stats.get("eligible_stone_count", 0))
	last_ore_counts = ore_totals
	last_vein_counts = vein_totals
	last_cave_stats = {
		"fg_carved_count": fg_carved_total,
		"bg_carved_count": bg_carved_total,
		"eligible_stone_count": eligible_total,
	}


func _is_chunk_staged(chunk_x: int) -> bool:
	for entry: Dictionary in _staged_ready_chunks:
		if int(entry["chunk_x"]) == chunk_x and int(entry.get("generation_id", -1)) == _generation_id:
			return true
	return false


## Forces a re-evaluation of the active chunk streaming window (e.g. after quality radius changes).
func refresh_streaming_window() -> void:
	if not is_infinite_world:
		return
	_stream_window_dirty = true
	update_streaming_focus(_last_stream_focus_x, false)


## Updates async chunk streaming window around `world_x` and optionally triggers Floating Origin recentering.
func update_streaming_focus(world_x: int, allow_origin_shift: bool = true) -> void:
	if not is_infinite_world or _stream_context.is_empty():
		return
	var scfg: ChunkStreamConfig = get_chunk_stream_config()
	var center_chunk: int = scfg.world_x_to_chunk_x(world_x)
	_last_stream_focus_x = world_x

	if _stream_window_dirty or center_chunk != _last_stream_center_chunk:
		_stream_window_dirty = false
		_last_stream_center_chunk = center_chunk

		var needed_cxs: Array[int] = []
		for cx: int in range(center_chunk - scfg.load_radius, center_chunk + scfg.load_radius + 1):
			if not _loaded_chunks.has(cx) and not _pending_tasks.has(cx) and not _is_chunk_staged(cx):
				needed_cxs.append(cx)

		needed_cxs.sort_custom(func(a: int, b: int) -> bool:
			return absi(a - center_chunk) < absi(b - center_chunk)
		)

		var ctx_snapshot: Dictionary = _stream_context
		var gen_id: int = _generation_id
		for cx: int in needed_cxs:
			var target_cx: int = cx
			var tid: int = WorkerThreadPool.add_task(func() -> void:
				var data: Dictionary = TerrainGenerator.generate_chunk(ctx_snapshot, target_cx)
				data["generation_id"] = gen_id
				_queue_mutex.lock()
				_ready_chunk_queue.append(data)
				_completed_chunk_xs.append(target_cx)
				_queue_mutex.unlock()
			)
			_pending_tasks[target_cx] = tid

		var unload_r: int = scfg.get_effective_unload_radius()
		var unloaded_any: bool = false
		for cx_var: Variant in _loaded_chunks.keys():
			var cx: int = int(cx_var)
			if absi(cx - center_chunk) > unload_r:
				var chunk: VoxelChunk = _loaded_chunks[cx]
				_loaded_chunks.erase(cx)
				if _fluid_sim != null:
					var x0: int = cx * scfg.chunk_width
					_fluid_sim.purge_x_range(x0, x0 + scfg.chunk_width - 1)
				if is_instance_valid(chunk):
					_unregister_chunk_trees(chunk)
					chunk.queue_free()
				unloaded_any = true

		if unloaded_any:
			_recompute_infinite_stats()
			chunks_changed.emit(get_chunk_telemetry())

	if allow_origin_shift and absi(world_x - origin_offset_x) >= scfg.floating_origin_threshold:
		var new_origin: int = center_chunk * scfg.chunk_width
		var delta_x: int = new_origin - origin_offset_x
		if delta_x != 0:
			_apply_floating_origin_shift(delta_x, new_origin)


## Reaps completed worker tasks and commits up to `max_commits_per_frame` chunks on the main thread.
func pump_async_chunks() -> void:
	if not is_infinite_world:
		return
	var scfg: ChunkStreamConfig = get_chunk_stream_config()

	_queue_mutex.lock()
	var finished_cxs: Array[int] = _completed_chunk_xs.duplicate()
	_completed_chunk_xs.clear()
	var newly_ready: Array[Dictionary] = _ready_chunk_queue.duplicate()
	_ready_chunk_queue.clear()
	_queue_mutex.unlock()

	for cx: int in finished_cxs:
		if _pending_tasks.has(cx):
			var tid: int = int(_pending_tasks[cx])
			WorkerThreadPool.wait_for_task_completion(tid)
			_pending_tasks.erase(cx)

	for data: Dictionary in newly_ready:
		if int(data.get("generation_id", -1)) == _generation_id:
			_staged_ready_chunks.append(data)

	if _staged_ready_chunks.is_empty():
		return

	var unload_r: int = scfg.get_effective_unload_radius()
	var filtered: Array[Dictionary] = []
	for data: Dictionary in _staged_ready_chunks:
		var cx: int = int(data["chunk_x"])
		if int(data.get("generation_id", -1)) != _generation_id:
			continue
		if _loaded_chunks.has(cx) or absi(cx - _last_stream_center_chunk) > unload_r:
			continue
		filtered.append(data)
	_staged_ready_chunks = filtered

	if _staged_ready_chunks.is_empty():
		return

	_staged_ready_chunks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return absi(int(a["chunk_x"]) - _last_stream_center_chunk) < absi(int(b["chunk_x"]) - _last_stream_center_chunk)
	)

	var commits: int = mini(scfg.max_commits_per_frame, _staged_ready_chunks.size())
	var committed_any: bool = false
	for _i: int in range(commits):
		var data: Dictionary = _staged_ready_chunks[0]
		_staged_ready_chunks.remove_at(0)
		if _commit_chunk_data(data) != null:
			committed_any = true

	if committed_any:
		_recompute_infinite_stats()
		chunks_changed.emit(get_chunk_telemetry())


func _apply_floating_origin_shift(delta_x: int, new_origin: int) -> void:
	origin_offset_x = new_origin
	for chunk: VoxelChunk in _loaded_chunks.values():
		chunk.update_origin_offset(origin_offset_x)
	for p: CPUParticles3D in _break_particle_pool:
		if is_instance_valid(p) and p.emitting:
			p.position.x -= float(delta_x)
	for p: CPUParticles3D in _chip_particle_pool:
		if is_instance_valid(p) and p.emitting:
			p.position.x -= float(delta_x)
	for p: CPUParticles3D in _steam_particle_pool:
		if is_instance_valid(p) and p.emitting:
			p.position.x -= float(delta_x)
	for child: Node in get_children():
		if child is Label3D:
			(child as Label3D).position.x -= float(delta_x)
	origin_shifted.emit(delta_x, origin_offset_x)
	chunks_changed.emit(get_chunk_telemetry())


func get_block(pos: Vector2i) -> String:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return "bedrock"
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk == null:
			chunk = _ensure_chunk_loaded_sync(cx)
		return chunk.get_block(pos) if chunk != null else "air"
	if pos.x < 0 or pos.x >= WORLD_WIDTH:
		return "bedrock"
	return _fg_blocks.get(pos, "air")


func is_block_type_solid(block_type: String) -> bool:
	if block_type == "air" or block_type == "":
		return false
	var def: BlockDefinition = get_block_definition(block_type)
	if def != null:
		return def.is_solid
	return block_type != "water" and block_type != "lava"


func is_block_type_fluid(block_type: String) -> bool:
	if block_type == "water" or block_type == "lava":
		return true
	var def: BlockDefinition = get_block_definition(block_type)
	return def != null and def.is_fluid


func is_solid(pos: Vector2i) -> bool:
	return is_block_type_solid(get_block(pos))


func is_fluid(pos: Vector2i) -> bool:
	return is_block_type_fluid(get_block(pos))


func is_fluid_source(pos: Vector2i) -> bool:
	return is_fluid(pos) and get_fluid_state(pos) == FluidSimulator.STATE_SOURCE


func get_fluid_state(pos: Vector2i) -> int:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return FluidSimulator.STATE_SOURCE
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk == null:
			chunk = _ensure_chunk_loaded_sync(cx)
		return chunk.get_fluid_state(pos) if chunk != null else FluidSimulator.STATE_SOURCE
	return int(_fluid_states.get(pos, FluidSimulator.STATE_SOURCE))


func get_fluid_level(pos: Vector2i) -> int:
	return FluidSimulator.get_effective_level(get_fluid_state(pos))


func is_hazardous(pos: Vector2i) -> bool:
	var b: String = get_block(pos)
	if b == "air":
		return false
	var def: BlockDefinition = get_block_definition(b)
	return def != null and def.is_hazardous


func get_block_drag(pos: Vector2i) -> float:
	var b: String = get_block(pos)
	if b == "air":
		return 1.0
	var def: BlockDefinition = get_block_definition(b)
	if def != null and def.is_fluid:
		return def.fluid_drag
	return 1.0


## Non-loading foreground block query safe for fluid simulation ticks.
func get_block_no_load(pos: Vector2i) -> String:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return "bedrock"
	if not is_infinite_world and (pos.x < 0 or pos.x >= WORLD_WIDTH):
		return "bedrock"
	return _get_fg_block_no_load(pos)


## Non-loading fluid state query safe for fluid simulation ticks.
func get_fluid_state_no_load(pos: Vector2i) -> int:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return FluidSimulator.STATE_SOURCE
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		return chunk.get_fluid_state(pos) if chunk != null else FluidSimulator.STATE_SOURCE
	return int(_fluid_states.get(pos, FluidSimulator.STATE_SOURCE))


func _get_fluid_neighbor_info(pos: Vector2i) -> Dictionary:
	return {
		"type": get_block_no_load(pos),
		"state": get_fluid_state_no_load(pos),
	}


func is_mineable(pos: Vector2i) -> bool:
	var b: String = get_block(pos)
	var def: BlockDefinition = get_block_definition(b)
	return def != null and def.mineable


func _is_valid_block_type(block_type: String) -> bool:
	return _block_defs.has(block_type) or BLOCK_COLORS.has(block_type)


## Places or updates a fluid cell with an explicit state bitfield (0 = source, 1..15 = flowing, 16 = falling).
func set_fluid_cell(pos: Vector2i, fluid_type: String, state: int = FluidSimulator.STATE_SOURCE, emit_sig: bool = true) -> bool:
	if not is_block_type_fluid(fluid_type):
		return set_block(pos, fluid_type, emit_sig)
	return _set_cell_internal(pos, fluid_type, state, emit_sig, true, true)


## Begins a batched fluid simulation update so chunk meshes rebuild once per tick.
func begin_fluid_batch() -> void:
	_fluid_batch_updating = true
	_dirty_solid_chunks.clear()
	_dirty_fluid_chunks.clear()
	_dirty_static_fluid = false
	_fluid_batch_mutated = false


## Sets a fluid cell from FluidSimulator without immediate mesh rebuild.
func set_fluid_cell_from_sim(pos: Vector2i, fluid_type: String, state: int) -> void:
	if _set_cell_internal(pos, fluid_type, state, false, false, true):
		_fluid_batch_mutated = true


## Sets a solid or air cell from FluidSimulator (e.g., draining or water+lava solidification) without immediate mesh rebuild.
func set_block_from_fluid(pos: Vector2i, block_type: String) -> void:
	if _set_cell_internal(pos, block_type, FluidSimulator.STATE_SOURCE, false, false, true):
		_fluid_batch_mutated = true


## Emits reaction feedback (steam particles and fluid_reaction signal) when water meets lava.
func emit_fluid_reaction(pos: Vector2i, result_block: String) -> void:
	spawn_steam_particles(pos)
	fluid_reaction.emit(pos, result_block)


## Flushes pending solid and fluid mesh rebuilds from a simulation tick and emits `world_changed` if mutated.
func end_fluid_batch() -> bool:
	_fluid_batch_updating = false
	var mutated: bool = _fluid_batch_mutated
	if is_infinite_world:
		for cx_var: Variant in _dirty_solid_chunks.keys():
			var chunk: VoxelChunk = _loaded_chunks.get(int(cx_var), null)
			if chunk != null and is_instance_valid(chunk):
				chunk.rebuild_fg_mesh()
		for cx_var: Variant in _dirty_fluid_chunks.keys():
			var chunk: VoxelChunk = _loaded_chunks.get(int(cx_var), null)
			if chunk != null and is_instance_valid(chunk):
				chunk.rebuild_fluid_mesh()
	else:
		if _dirty_static_fluid:
			_rebuild_static_fluid_mesh()
	_dirty_solid_chunks.clear()
	_dirty_fluid_chunks.clear()
	_dirty_static_fluid = false
	_fluid_batch_mutated = false
	if mutated:
		world_changed.emit()
	return mutated


## Advances one deterministic simulation tick for `fluid_type` (useful for tests and step debugging).
func step_fluid_tick(fluid_type: String) -> bool:
	if _fluid_sim == null:
		return false
	return _fluid_sim.step_fluid(fluid_type)


## Advances both water and lava simulations deterministically for `ticks` cycles.
func step_all_fluids(ticks: int = 1) -> void:
	if _fluid_sim == null:
		return
	for _i: int in range(maxi(1, ticks)):
		_fluid_sim.step_fluid("water")
		_fluid_sim.step_fluid("lava")


func set_block(pos: Vector2i, block_type: String, emit_sig: bool = true) -> bool:
	return _set_cell_internal(pos, block_type, FluidSimulator.STATE_SOURCE, emit_sig, true, true)


func _set_cell_internal(
	pos: Vector2i,
	block_type: String,
	fluid_state: int,
	emit_sig: bool,
	notify_sim: bool,
	record_delta: bool
) -> bool:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return false

	var is_new_fluid: bool = is_block_type_fluid(block_type)

	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk == null:
			if not notify_sim:
				return false
			chunk = _ensure_chunk_loaded_sync(cx)
		if chunk == null:
			return false
		var old_type: String = chunk.get_block(pos)
		var old_state: int = chunk.get_fluid_state(pos)
		if old_type == block_type and (not is_new_fluid or old_state == fluid_state):
			return false
		var existing_key: String = chunk.item_keys.get(pos, "")
		if existing_key != "" and block_type == "air":
			_collected_item_keys[existing_key] = true
			if not _stream_context.is_empty():
				(_stream_context["collected_keys"] as Dictionary)[existing_key] = true

		if _fluid_batch_updating:
			var dirty_mask: int = chunk.set_block_data_only(pos, block_type, fluid_state, Callable(self, "_is_valid_block_type"))
			if (dirty_mask & 1) != 0:
				_dirty_solid_chunks[cx] = true
			if (dirty_mask & 2) != 0:
				_dirty_fluid_chunks[cx] = true
			if pos.x == chunk.world_x_start and _loaded_chunks.has(cx - 1):
				if (dirty_mask & 1) != 0:
					_dirty_solid_chunks[cx - 1] = true
				_dirty_fluid_chunks[cx - 1] = true
			elif pos.x == chunk.world_x_start + chunk.chunk_width - 1 and _loaded_chunks.has(cx + 1):
				if (dirty_mask & 1) != 0:
					_dirty_solid_chunks[cx + 1] = true
				_dirty_fluid_chunks[cx + 1] = true
		else:
			chunk.set_block(pos, block_type, Callable(self, "_is_valid_block_type"), fluid_state)
			if pos.x == chunk.world_x_start and _loaded_chunks.has(cx - 1):
				var left_chunk: VoxelChunk = _loaded_chunks[cx - 1]
				left_chunk.rebuild_fg_mesh()
				left_chunk.rebuild_fluid_mesh()
			elif pos.x == chunk.world_x_start + chunk.chunk_width - 1 and _loaded_chunks.has(cx + 1):
				var right_chunk: VoxelChunk = _loaded_chunks[cx + 1]
				right_chunk.rebuild_fg_mesh()
				right_chunk.rebuild_fluid_mesh()

		if block_type == "air":
			_notify_tree_leaf_cleared(pos)
		if record_delta:
			if not _chunk_deltas.has(cx):
				_chunk_deltas[cx] = {}
			_chunk_deltas[cx][pos] = block_type
			if is_new_fluid:
				if not _chunk_fluid_deltas.has(cx):
					_chunk_fluid_deltas[cx] = {}
				_chunk_fluid_deltas[cx][pos] = fluid_state
			elif _chunk_fluid_deltas.has(cx):
				(_chunk_fluid_deltas[cx] as Dictionary).erase(pos)
				if (_chunk_fluid_deltas[cx] as Dictionary).is_empty():
					_chunk_fluid_deltas.erase(cx)
		if notify_sim and _fluid_sim != null:
			_fluid_sim.notify_cell_changed(pos)
		if emit_sig:
			world_changed.emit()
		return true

	if pos.x < 0 or pos.x >= WORLD_WIDTH:
		return false

	if _batch_building:
		if block_type != "air" and _is_valid_block_type(block_type):
			_fg_blocks[pos] = block_type
			if is_new_fluid:
				_fluid_states[pos] = fluid_state
			else:
				_fluid_states.erase(pos)
		else:
			_fg_blocks.erase(pos)
			_fluid_states.erase(pos)
		return true

	var old_finite_type: String = _fg_blocks.get(pos, "air")
	var old_finite_state: int = int(_fluid_states.get(pos, FluidSimulator.STATE_SOURCE))
	if old_finite_type == block_type and (not is_new_fluid or old_finite_state == fluid_state):
		return false
	var old_was_fluid: bool = is_block_type_fluid(old_finite_type)

	clear_block_crack(pos, false)
	_item_keys.erase(pos)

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
		if is_new_fluid:
			_fluid_states[pos] = fluid_state
		else:
			_fluid_states.erase(pos)
			var mm_inst: MultiMeshInstance3D = _get_or_create_fg_multimesh(block_type)
			var mm: MultiMesh = mm_inst.multimesh
			var idx: int = mm.visible_instance_count
			if idx >= mm.instance_count:
				_grow_multimesh(mm, mm.instance_count + 64)
			mm.visible_instance_count = idx + 1
			mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY, grid_to_world(pos, 0.0)))
			_fg_instance_map[pos] = {"type": block_type, "idx": idx}
	else:
		_fg_blocks.erase(pos)
		_fluid_states.erase(pos)
		if block_type == "air":
			_notify_tree_leaf_cleared(pos)

	var touches_fluid: bool = old_was_fluid or is_new_fluid or not _fluid_states.is_empty()
	if touches_fluid:
		if _fluid_batch_updating:
			_dirty_static_fluid = true
		else:
			_rebuild_static_fluid_mesh()

	if notify_sim and _fluid_sim != null:
		_fluid_sim.notify_cell_changed(pos)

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


func _rebuild_fg_multimeshes() -> void:
	var fg_groups: Dictionary = {}
	for pos: Vector2i in _fg_blocks.keys():
		var btype: String = _fg_blocks[pos]
		if is_block_type_fluid(btype):
			continue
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


func _rebuild_static_fluid_mesh() -> void:
	if _static_fluid_mesh_inst == null or not is_instance_valid(_static_fluid_mesh_inst):
		return
	var has_fluid: bool = not _fluid_states.is_empty()
	if not has_fluid:
		for b_var: Variant in _fg_blocks.values():
			if is_block_type_fluid(String(b_var)):
				has_fluid = true
				break
	if not has_fluid:
		_static_fluid_mesh_inst.mesh = null
		return

	var water_def: BlockDefinition = get_block_definition("water")
	var lava_def: BlockDefinition = get_block_definition("lava")
	var w_spread: int = water_def.fluid_max_spread if water_def != null else 7
	var l_spread: int = lava_def.fluid_max_spread if lava_def != null else 3

	var lava_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		_fg_blocks,
		_fluid_states,
		"lava",
		l_spread,
		0,
		WORLD_WIDTH,
		_block_palette
	)
	var water_arrays: Array = VoxelMeshBuilder.build_fluid_mesh_arrays(
		_fg_blocks,
		_fluid_states,
		"water",
		w_spread,
		0,
		WORLD_WIDTH,
		_block_palette
	)
	if water_arrays.is_empty() and lava_arrays.is_empty():
		_static_fluid_mesh_inst.mesh = null
		return
	var arr_mesh := ArrayMesh.new()
	var surf_idx: int = 0
	if not lava_arrays.is_empty():
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lava_arrays)
		if _lava_material != null:
			arr_mesh.surface_set_material(surf_idx, _lava_material)
		surf_idx += 1
	if not water_arrays.is_empty():
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water_arrays)
		if _water_material != null:
			arr_mesh.surface_set_material(surf_idx, _water_material)
	_static_fluid_mesh_inst.mesh = arr_mesh


func _is_in_cave_footprint(x: int, y: int) -> bool:
	if _cave_cells.is_empty():
		return false
	var pos := Vector2i(x, y)
	return (
		_cave_cells.has(pos)
		or _cave_cells.has(pos + Vector2i(1, 0))
		or _cave_cells.has(pos + Vector2i(-1, 0))
		or _cave_cells.has(pos + Vector2i(0, 1))
		or _cave_cells.has(pos + Vector2i(0, -1))
	)


func _rebuild_bg_multimeshes() -> void:
	var fg_tops := PackedInt32Array()
	fg_tops.resize(WORLD_WIDTH)
	var has_surface_cache: bool = (_surface_heights.size() == WORLD_WIDTH)
	for x: int in range(WORLD_WIDTH):
		fg_tops[x] = _surface_heights[x] if has_surface_cache else get_surface_y(x)

	# Group BG positions by block_type only (single MultiMesh draw call per block type across all depth layers)
	var bg_groups: Dictionary = {}
	var bg_layer_tops: Dictionary = {} # Vector2i(x, layer) -> max_y
	for key: Vector3i in _bg_blocks.keys():
		var btype: String = _bg_blocks[key]
		if not bg_groups.has(btype):
			bg_groups[btype] = []
		bg_groups[btype].append(key)
		var col_key := Vector2i(key.x, key.z)
		var prev_top: int = int(bg_layer_tops.get(col_key, -1))
		if key.y > prev_top:
			bg_layer_tops[col_key] = key.y

	for btype: String in bg_groups.keys():
		var keys_arr: Array = bg_groups[btype]
		# Sort front-to-back (smaller Z layer first) for Early-Z rejection on integrated GPUs
		keys_arr.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
			return a.z < b.z
		)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _cube_mesh
		mm.instance_count = keys_arr.size()
		mm.visible_instance_count = keys_arr.size()
		for i in range(keys_arr.size()):
			var k: Vector3i = keys_arr[i]
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(float(k.x), float(k.y), -float(k.z))))
			var fg_top: int = fg_tops[clampi(k.x, 0, WORLD_WIDTH - 1)]
			var col_top: int = int(bg_layer_tops.get(Vector2i(k.x, k.z), k.y))
			var depth_below_fg: float = maxf(0.0, float(fg_top - k.y))
			var depth_below_layer: float = maxf(0.0, float(col_top - k.y))
			var effective_depth: float = minf(depth_below_fg, depth_below_layer)
			if k.z <= 3 and _is_in_cave_footprint(k.x, k.y):
				effective_depth = maxf(effective_depth, depth_below_fg)
			var raw_depth_norm: float = clampf(effective_depth / 10.0, 0.0, 1.0)
			var bedrock_t: float = clampf(1.0 - float(k.y) / 16.0, 0.0, 1.0)
			mm.set_instance_custom_data(i, Color(raw_depth_norm, bedrock_t, 0.0, 1.0))
		var mm_inst := MultiMeshInstance3D.new()
		mm_inst.name = "BG_%s" % btype
		mm_inst.multimesh = mm
		mm_inst.material_override = _get_bg_material(btype)
		mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bg_container.add_child(mm_inst)
		_bg_multimeshes[btype] = mm_inst


func _rebuild_all_multimeshes() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	_rebuild_fg_multimeshes()
	_rebuild_bg_multimeshes()
	var mm_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	print("[VoxelWorld MultiMesh] fg_batches=%d | bg_batches=%d | total_draw_batches=%d | rebuild=%.1f ms" % [
		_fg_multimeshes.size(), _bg_multimeshes.size(), _fg_multimeshes.size() + _bg_multimeshes.size(), mm_ms
	])


func get_block_node(pos: Vector2i) -> MeshInstance3D:
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk != null:
			return chunk.get_block_node(pos, _fg_materials)
		return null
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
	return Vector3(float(pos.x - origin_offset_x), float(pos.y), z)


func world_to_grid(world_pos: Vector3) -> Vector2i:
	return Vector2i(roundi(world_pos.x) + origin_offset_x, roundi(world_pos.y))


## Shows or updates the progressive crack overlay on the block at `pos`.
func set_block_crack_progress(pos: Vector2i, normalized_progress: float) -> BlockCrackOverlay:
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk != null:
			return chunk.set_block_crack_progress(pos, normalized_progress, _fg_materials)
		return null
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
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk != null:
			chunk.clear_block_crack(pos, restore_multimesh)
		return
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
	spawn_break_particles_3d(grid_to_world(pos, 0.1), block_type)


## Spawns pooled break particles at any 3D render-space position (including Z != 0 canopy layers).
func spawn_break_particles_3d(world_pos: Vector3, block_type: String) -> void:
	if not is_inside_tree() or block_type == "air":
		return
	if _break_particle_pool.is_empty():
		return
	var particles: CPUParticles3D = _break_particle_pool[_break_pool_index]
	_break_pool_index = (_break_pool_index + 1) % _break_particle_pool.size()
	if not is_instance_valid(particles):
		return
	particles.position = world_pos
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


## Spawns pooled steam puff particles when water meets lava or the miner hits lava.
func spawn_steam_particles(pos: Vector2i) -> void:
	if not is_inside_tree():
		return
	if _steam_particle_pool.is_empty():
		return
	var steam: CPUParticles3D = _steam_particle_pool[_steam_pool_index]
	_steam_pool_index = (_steam_pool_index + 1) % _steam_particle_pool.size()
	if not is_instance_valid(steam):
		return
	steam.position = grid_to_world(pos, 0.25)
	steam.color = Color(0.92, 0.94, 0.97, 0.85)
	steam.restart()
	steam.emitting = true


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


func _is_fg_cell_solid_for_tree(pos: Vector2i) -> bool:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return false
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		if chunk == null or not chunk.fg_blocks.has(pos):
			return false
		return is_block_type_solid(String(chunk.fg_blocks[pos]))
	if not _fg_blocks.has(pos):
		return false
	return is_block_type_solid(String(_fg_blocks[pos]))


func _register_tree_instance(tree_id: String, root_pos: Vector2i, tree: VoxelTree) -> void:
	_active_trees[tree_id] = tree
	var tmpl: Dictionary = VoxelTree.get_oak_template()
	var trunk_offsets: Array[Vector2i] = tmpl["trunk_offsets"]
	for t_off: Vector2i in trunk_offsets:
		var tpos: Vector2i = root_pos + t_off
		if _get_fg_block_no_load(tpos) == "wood":
			_trunk_pos_to_tree_id[tpos] = tree_id
	var leaf_offsets: Array[Vector2i] = tmpl["fg_leaf_offsets"]
	for l_off: Vector2i in leaf_offsets:
		var lpos: Vector2i = root_pos + l_off
		if _get_fg_block_no_load(lpos) == "leaves":
			_leaf_pos_to_tree_id[lpos] = tree_id


func _get_fg_block_no_load(pos: Vector2i) -> String:
	if pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return "air"
	if is_infinite_world:
		var cx: int = get_chunk_stream_config().world_x_to_chunk_x(pos.x)
		var chunk: VoxelChunk = _loaded_chunks.get(cx, null)
		return chunk.get_block(pos) if chunk != null else "air"
	return _fg_blocks.get(pos, "air")


func _has_intact_tree_trunk(root_pos: Vector2i, chunk: VoxelChunk = null) -> bool:
	var tmpl: Dictionary = VoxelTree.get_oak_template()
	var trunk_offsets: Array[Vector2i] = tmpl["trunk_offsets"]
	for t_off: Vector2i in trunk_offsets:
		var tpos: Vector2i = root_pos + t_off
		if chunk != null:
			if chunk.get_block(tpos) == "wood":
				return true
		elif _fg_blocks.get(tpos, "air") == "wood":
			return true
	return false


func _spawn_static_trees() -> void:
	if _trees_container == null or _static_tree_roots.is_empty():
		return
	for root_pos: Vector2i in _static_tree_roots:
		var tree_id: String = VoxelTree.make_tree_id(root_pos)
		if _felled_tree_ids.has(tree_id) or _active_trees.has(tree_id):
			continue
		if not _has_intact_tree_trunk(root_pos):
			continue
		var tree := VOXEL_TREE_SCENE.instantiate() as VoxelTree
		if tree == null:
			continue
		tree.position = grid_to_world(root_pos, 0.0)
		_trees_container.add_child(tree)
		tree.setup(
			tree_id,
			root_pos,
			_fg_chunk_material,
			_block_palette,
			shadows_enabled,
			Callable(self, "_is_fg_cell_solid_for_tree")
		)
		_register_tree_instance(tree_id, root_pos, tree)


func _spawn_chunk_trees(chunk: VoxelChunk) -> void:
	if chunk == null or chunk.tree_roots.is_empty():
		return
	for root_pos: Vector2i in chunk.tree_roots:
		var tree_id: String = VoxelTree.make_tree_id(root_pos)
		if _felled_tree_ids.has(tree_id) or _active_trees.has(tree_id):
			continue
		if not _has_intact_tree_trunk(root_pos, chunk):
			continue
		var tree := VOXEL_TREE_SCENE.instantiate() as VoxelTree
		if tree == null:
			continue
		tree.position = Vector3(float(root_pos.x - chunk.world_x_start), float(root_pos.y), 0.0)
		chunk.add_child(tree)
		chunk.add_tree_node(tree_id, tree)
		tree.setup(
			tree_id,
			root_pos,
			_fg_chunk_material,
			_block_palette,
			shadows_enabled,
			Callable(self, "_is_fg_cell_solid_for_tree")
		)
		_register_tree_instance(tree_id, root_pos, tree)


func _unregister_chunk_trees(chunk: VoxelChunk) -> void:
	if chunk == null or chunk.tree_nodes.is_empty():
		return
	var tmpl: Dictionary = VoxelTree.get_oak_template()
	var trunk_offsets: Array[Vector2i] = tmpl["trunk_offsets"]
	var leaf_offsets: Array[Vector2i] = tmpl["fg_leaf_offsets"]
	for tid_var: Variant in chunk.tree_nodes.keys():
		var tid: String = String(tid_var)
		var tree: VoxelTree = chunk.tree_nodes[tid]
		if is_instance_valid(tree):
			for t_off: Vector2i in trunk_offsets:
				var tpos: Vector2i = tree.root_pos + t_off
				if _trunk_pos_to_tree_id.get(tpos, "") == tid:
					_trunk_pos_to_tree_id.erase(tpos)
			for l_off: Vector2i in leaf_offsets:
				var lpos: Vector2i = tree.root_pos + l_off
				if _leaf_pos_to_tree_id.get(lpos, "") == tid:
					_leaf_pos_to_tree_id.erase(lpos)
		_active_trees.erase(tid)
	chunk.tree_nodes.clear()


func _notify_tree_leaf_cleared(pos: Vector2i) -> void:
	if not _leaf_pos_to_tree_id.has(pos):
		return
	var leaf_tid: String = _leaf_pos_to_tree_id[pos]
	_leaf_pos_to_tree_id.erase(pos)
	var leaf_tree: VoxelTree = _active_trees.get(leaf_tid, null)
	if is_instance_valid(leaf_tree) and not leaf_tree.is_felling:
		leaf_tree.rebuild_canopy_mesh(Callable(self, "_is_fg_cell_solid_for_tree"))


## Returns the owning tree_id if `pos` is an intact trunk wood block of an active 3D tree, or "" otherwise.
func get_tree_id_at_trunk(pos: Vector2i) -> String:
	var tid: String = String(_trunk_pos_to_tree_id.get(pos, ""))
	if tid == "":
		return ""
	var tree: VoxelTree = _active_trees.get(tid, null)
	if not is_instance_valid(tree) or tree.is_felling:
		return ""
	return tid


## Synchronously clears an active 3D tree (trunk, foreground leaves, and 3D canopy) and marks it felled.
func clear_tree_instant(tree_id: String) -> void:
	var tree: VoxelTree = _active_trees.get(tree_id, null)
	if not is_instance_valid(tree):
		return

	tree.is_felling = true
	_felled_tree_ids[tree_id] = true
	if not _stream_context.is_empty() and _stream_context.has("felled_tree_ids"):
		(_stream_context["felled_tree_ids"] as Dictionary)[tree_id] = true

	var root_pos: Vector2i = tree.root_pos
	var tmpl: Dictionary = VoxelTree.get_oak_template()
	var trunk_offsets: Array[Vector2i] = tmpl["trunk_offsets"]
	var leaf_offsets: Array[Vector2i] = tmpl["fg_leaf_offsets"]

	for t_off: Vector2i in trunk_offsets:
		var tpos: Vector2i = root_pos + t_off
		if _trunk_pos_to_tree_id.get(tpos, "") == tree_id:
			_trunk_pos_to_tree_id.erase(tpos)
		if get_block(tpos) == "wood":
			set_block(tpos, "air", false)

	for l_off: Vector2i in leaf_offsets:
		var lpos: Vector2i = root_pos + l_off
		var owns_leaf: bool = _leaf_pos_to_tree_id.get(lpos, "") == tree_id
		if owns_leaf:
			_leaf_pos_to_tree_id.erase(lpos)
		if (owns_leaf or not _leaf_pos_to_tree_id.has(lpos)) and get_block(lpos) == "leaves":
			set_block(lpos, "air", false)

	_active_trees.erase(tree_id)
	if tree.get_parent() is VoxelChunk:
		(tree.get_parent() as VoxelChunk).remove_tree_node(tree_id)
	tree.queue_free()


## Performs bottom-to-top cascading tree felling (remaining trunk + 3D canopy) and returns {"felled": bool, "extra_wood": int}.
func fell_tree(
	tree_id: String,
	broken_pos: Vector2i,
	speed_mult_fn: Callable = Callable(),
	cancel_check_fn: Callable = Callable(),
	instant: bool = false
) -> Dictionary:
	var tree: VoxelTree = _active_trees.get(tree_id, null)
	if not is_instance_valid(tree) or tree.is_felling:
		return {"felled": false, "extra_wood": 0}

	tree.is_felling = true
	_felled_tree_ids[tree_id] = true
	if not _stream_context.is_empty() and _stream_context.has("felled_tree_ids"):
		(_stream_context["felled_tree_ids"] as Dictionary)[tree_id] = true

	var root_pos: Vector2i = tree.root_pos
	var tmpl: Dictionary = VoxelTree.get_oak_template()
	var trunk_offsets: Array[Vector2i] = tmpl["trunk_offsets"]
	var leaf_offsets: Array[Vector2i] = tmpl["fg_leaf_offsets"]

	var trunk_by_dy: Dictionary = {} # int dy -> Vector2i
	var leaves_by_dy: Dictionary = {} # int dy -> Array[Vector2i]
	var extra_wood: int = 0

	for t_off: Vector2i in trunk_offsets:
		var tpos: Vector2i = root_pos + t_off
		if _trunk_pos_to_tree_id.get(tpos, "") == tree_id:
			_trunk_pos_to_tree_id.erase(tpos)
		if tpos != broken_pos and get_block(tpos) == "wood":
			trunk_by_dy[t_off.y] = tpos
			extra_wood += 1

	for l_off: Vector2i in leaf_offsets:
		var lpos: Vector2i = root_pos + l_off
		var owns_leaf: bool = _leaf_pos_to_tree_id.get(lpos, "") == tree_id
		if owns_leaf:
			_leaf_pos_to_tree_id.erase(lpos)
		if (owns_leaf or not _leaf_pos_to_tree_id.has(lpos)) and get_block(lpos) == "leaves":
			if not leaves_by_dy.has(l_off.y):
				leaves_by_dy[l_off.y] = []
			(leaves_by_dy[l_off.y] as Array).append(lpos)

	var my_token: int = _tree_felling_token
	for dy: int in range(1, VoxelTree.CANOPY_MAX_DY + 1):
		var has_trunk: bool = trunk_by_dy.has(dy)
		var fg_leaf_list: Array = leaves_by_dy.get(dy, [])
		var has_fg_leaves: bool = not fg_leaf_list.is_empty()
		var has_ext: bool = false
		if is_instance_valid(tree):
			for ext_var: Variant in tree._remaining_ext_leaves.keys():
				if (ext_var as Vector3i).y == dy:
					has_ext = true
					break
		if not has_trunk and not has_fg_leaves and not has_ext:
			continue

		if not instant and is_inside_tree():
			var elapsed_1x: float = 0.0
			while elapsed_1x < TREE_FELL_LAYER_INTERVAL_1X:
				if _tree_felling_token != my_token or not is_inside_tree():
					return {"felled": false, "extra_wood": 0, "aborted": true}
				if cancel_check_fn.is_valid() and bool(cancel_check_fn.call()):
					instant = true
					break
				if not get_tree().paused:
					var sm: float = 1.0
					if speed_mult_fn.is_valid():
						sm = maxf(float(speed_mult_fn.call()), 0.05)
					elapsed_1x += minf(get_process_delta_time(), 0.05) * sm
				await get_tree().process_frame
			if _tree_felling_token != my_token:
				return {"felled": false, "extra_wood": 0, "aborted": true}

		if has_trunk:
			var tpos: Vector2i = trunk_by_dy[dy] as Vector2i
			if get_block(tpos) == "wood":
				set_block(tpos, "air", false)
				if not instant:
					spawn_break_particles(tpos, "wood")

		if has_fg_leaves:
			for idx: int in range(fg_leaf_list.size()):
				var lpos: Vector2i = fg_leaf_list[idx] as Vector2i
				if get_block(lpos) == "leaves":
					set_block(lpos, "air", false)
					if not instant and (idx == 0 or idx == fg_leaf_list.size() - 1):
						spawn_break_particles(lpos, "leaves")

		if is_instance_valid(tree) and has_ext:
			var removed_ext: Array[Vector3i] = tree.remove_canopy_y_layer(dy, Callable(self, "_is_fg_cell_solid_for_tree"))
			if not instant and is_inside_tree() and not removed_ext.is_empty():
				var spawned_front: bool = false
				var spawned_back: bool = false
				for off: Vector3i in removed_ext:
					if off.z > 0 and not spawned_front:
						spawn_break_particles_3d(grid_to_world(root_pos + Vector2i(off.x, off.y), float(off.z)), "leaves")
						spawned_front = true
					elif off.z < 0 and not spawned_back:
						spawn_break_particles_3d(grid_to_world(root_pos + Vector2i(off.x, off.y), float(off.z)), "leaves")
						spawned_back = true
					if spawned_front and spawned_back:
						break

		world_changed.emit()

	_active_trees.erase(tree_id)
	if is_instance_valid(tree):
		if tree.get_parent() is VoxelChunk:
			(tree.get_parent() as VoxelChunk).remove_tree_node(tree_id)
		tree.queue_free()

	return {"felled": true, "extra_wood": extra_wood}
