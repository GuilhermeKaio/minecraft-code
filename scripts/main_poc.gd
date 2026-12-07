extends Node3D

const LEVEL_RESOURCE_PATHS: Array[String] = [
	"res://levels/level_01.tres",
	"res://levels/level_02.tres",
	"res://levels/level_03.tres",
	"res://levels/level_04.tres",
]
const TERRAIN_PRESET_PATHS: Array[String] = [
	"res://resources/terrain/rolling_hills.tres",
	"res://resources/terrain/alpine_peaks.tres",
	"res://resources/terrain/flat_plains.tres",
]

const LIGHT_THEME: Theme = preload("res://themes/light_theme.tres")
const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_BTN_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_LINE_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")
const RED_BTN_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_depth_flat.png")
const RED_FLAT_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_flat.png")
const YELLOW_LINE_TEX: Texture2D = preload("res://assets/ui/yellow/button_rectangle_line.png")
const YELLOW_ROUND_LINE_TEX: Texture2D = preload("res://assets/ui/yellow/button_round_depth_line.png")
const YELLOW_ROUND_LINE_FLAT_TEX: Texture2D = preload("res://assets/ui/yellow/button_round_line.png")
const YELLOW_ROUND_FLAT_TEX: Texture2D = preload("res://assets/ui/yellow/button_round_depth_flat.png")
const YELLOW_ROUND_FLAT_PRESSED_TEX: Texture2D = preload("res://assets/ui/yellow/button_round_flat.png")
const STAR_FILLED_TEX: Texture2D = preload("res://assets/ui/yellow/star.png")
const STAR_EMPTY_TEX: Texture2D = preload("res://assets/ui/grey/star_outline_depth.png")
const LEVEL_CARD_SCENE: PackedScene = preload("res://scenes/ui/level_card.tscn")

@export var levels: Array[LevelDefinition] = []

var world: VoxelWorld
var miner: MinerAgent
var camera: Camera25D
var interpreter: MiniScriptInterpreter
var _sun_light: DirectionalLight3D
var _ui_root: Control

# 3D Hover highlight cursor
var _hover_cursor: MeshInstance3D
var _hovered_grid: Vector2i = Vector2i(-1, -1)
var _selected_brush_block: String = "stone"

# Floating UI elements (preserving references for tests & runtime)
var _floating_panel: PanelContainer
var _sandbox_panel: PanelContainer
var _camera_panel: PanelContainer
var _center_miner_btn: Button
var _lock_miner_btn: Button
var _zoom_btns: Array[Button] = []
var _active_zoom_idx: int = 1
const ZOOM_PRESET_VALUES: Array[float] = [14.0, 24.0, 56.0]
const ZOOM_PRESET_LABELS: Array[String] = ["PERTO", "MÉDIO", "LONGE"]

var _speed_btns: Array[Button] = []
var _active_speed_idx: int = 1
const SPEED_PRESET_VALUES: Array[float] = [0.5, 1.0, 2.0, 5.0, 10.0]
const SPEED_PRESET_LABELS: Array[String] = ["0.5X", "1X", "2X", "5X", "10X"]
var _body_container: VBoxContainer
var _toggle_btn: Button
var _preset_select: OptionButton
var _preset_label: Label
var _level_select_btn: Button
var _level_select_overlay: Control
var _level_select_backdrop: ColorRect
var _level_select_panel: PanelContainer
var _level_select_title: Label
var _level_select_subtitle: Label
var _level_select_progress: Label
var _level_select_close_btn: Button
var _level_select_grid: GridContainer
var _level_complete_popup: Control
var _level_complete_wrapper: Control
var _level_complete_title: Label
var _level_complete_reward_title: Label
var _level_complete_score: Label
var _level_complete_stars: Array[TextureRect] = []
var _level_complete_retry_btn: Button
var _level_complete_next_btn: Button
var _level_complete_tween: Tween
var _pause_menu: PauseMenu
var _options_modal: OptionsModal
var _code_edit: CodeEdit
var _font_minus_btn: Button
var _font_plus_btn: Button
var _editor_font_size: int = 14
const MIN_EDITOR_FONT_SIZE: int = 10
const MAX_EDITOR_FONT_SIZE: int = 28
var _run_btn: Button
var _status_panel: PanelContainer
var _status_badge: Label
var _status_label: Label
var _miner_info_label: Label
var _pos_badge: Label
var _inventory_flow: HFlowContainer
var _brush_select: OptionButton
var _terrain_preset_select: OptionButton
var _layers_spin: SpinBox
var _seed_input: LineEdit
var _apply_seed_btn: Button
var _random_seed_btn: Button
var _ore_tuner_btn: Button
var _ore_tuner_panel: OreTunerPanel
var _syncing_terrain_ui: bool = false
var _section_labels: Array[Label] = []
var _hint_label: Label
var _resize_handle: Label
var _hover_tooltip: PanelContainer
var _tooltip_swatch: ColorRect
var _tooltip_name: Label
var _tooltip_coords: Label

var _is_running: bool = false
var _is_creative_mode: bool = false
var _is_collapsed: bool = false
var _is_dark_mode: bool = false
var _has_error_state: bool = false
var _run_session_id: int = 0
var _executing_lines: Array[int] = [] # 0-based line indices in CodeEdit
var _primary_executing_line: int = -1 # 0-based line index of current animated action
var _error_line: int = -1             # 0-based line index in CodeEdit
var _prev_inventory: Dictionary = {}
var _levels: Array[LevelDefinition] = []
var _current_level: LevelDefinition
var _terrain_presets: Array[TerrainConfig] = []
var _active_terrain_preset_idx: int = 0
var _run_start_inventory: Dictionary = {}
var _level_desc_label: Label
var _level_results: Dictionary = {} # level_id -> {"score": int, "stars": int}

# Floating window drag & resize state
const MIN_PANEL_SIZE: Vector2 = Vector2(360, 384)
const MAX_PANEL_SIZE: Vector2 = Vector2(1280, 960)
var _expanded_panel_size: Vector2 = Vector2(480, 560)
var _is_dragging_panel: bool = false
var _panel_drag_offset: Vector2 = Vector2.ZERO
var _resize_mode: int = 0 # 0 = none, 1 = right, 2 = bottom, 3 = bottom-right
var _resize_start_mouse: Vector2 = Vector2.ZERO
var _resize_start_size: Vector2 = Vector2.ZERO

# Fonts with explicit weights (Anti-Slop Rule #4)
var _font_heading: SystemFont
var _font_label: SystemFont
var _font_body: SystemFont
var _font_mono: SystemFont

# Unified Color Dictionaries per Theme (Anti-Slop Rule #6)
const PALETTES: Dictionary = {
	"dark": {
		"bg_deep": Color("#0A0A0A"),
		"card_bg": Color("#121212"),
		"surface_bg": Color("#181818"),
		"surface_hover": Color("#222424"),
		"surface_active": Color("#0E1010"),
		"border": Color("#2A2E2D"),
		"border_strong": Color("#3A4240"),
		"text_primary": Color("#EEEEEE"),
		"text_secondary": Color("#B8C4C0"),
		"accent": Color("#6FCF97"),
		"accent_strong": Color("#2FA084"),
		"accent_hover": Color("#38B496"),
		"accent_text": Color("#0A0A0A"),
		"danger": Color("#FF5252"),
		"danger_bg": Color("#2A1215"),
		"warning": Color("#F5B841"),
		"shadow": Color(0.0, 0.0, 0.0, 0.45),
	},
	"light": {
		"bg_deep": Color("#EEEEEE"),
		"card_bg": Color("#FFFFFF"),
		"surface_bg": Color("#F3F6F5"),
		"surface_hover": Color("#E6ECEA"),
		"surface_active": Color("#D9E2DF"),
		"border": Color("#CBD5D1"),
		"border_strong": Color("#9FB1AA"),
		"text_primary": Color("#1A1A1A"),
		"text_secondary": Color("#2E403B"),
		"accent": Color("#1F6F5F"),
		"accent_strong": Color("#1F6F5F"),
		"accent_hover": Color("#278572"),
		"accent_text": Color("#FFFFFF"),
		"danger": Color("#D93838"),
		"danger_bg": Color("#FDECEC"),
		"warning": Color("#B87400"),
		"shadow": Color(0.0, 0.0, 0.0, 0.10),
	}
}

const BLOCK_BADGE_COLORS: Dictionary = {
	"stone": Color("#8B95A1"),
	"dirt": Color("#B87B52"),
	"grass": Color("#6FCF97"),
	"wood": Color("#C88A51"),
	"iron": Color("#E2D6C8"),
	"gold": Color("#FFD54F"),
	"diamond": Color("#38D9EC"),
}

const PRESET_SCRIPTS: Array[Dictionary] = [
	{
		"title": "Minerar para Baixo",
		"code": """while(true):
	var bloco_direita = inspect_right()
	if bloco_direita not in ["grass", "stone", "dirt", "air", "bedrock"]:
		print("Encontrou a direita:", bloco_direita)
		mine_right()
	var bloco_esquerda = inspect_left()
	if bloco_esquerda not in ["grass", "stone", "dirt", "air", "bedrock"]:
		print("Encontrou a esquerda:", bloco_esquerda)
		mine_left()
	baixo = inspect_down()
	print("Bloco abaixo:", baixo)
	if baixo != "bedrock":
		mine_down()
	else:
		break
"""
	},
	{
		"title": "Minerar padrão",
		"code": """unwanted_ores = ["grass", "stone", "dirt", "air", "bedrock"]

def mine_ores():
	block_left = inspect_left()
	if block_left not in unwanted_ores:
		mine_left()
	block_right = inspect_right()
	if block_right not in unwanted_ores:
		mine_right()
	block_up = inspect_up()
	if block_up not in unwanted_ores:
		mine_up()
	block_down = inspect_down()
	if block_down not in unwanted_ores:
		mine_down()
		mine_ores()

while(true):
	baixo = inspect_down()
	if baixo != "bedrock":
		mine_down()
		mine_ores()
		if inspect_right() not in ["air", "bedrock"]:
			mine_right()
		if inspect_right() == "air":
			move_right()
		mine_ores()
	else:
		break
"""
	},
	{
		"title": "Voltar para Superficie",
		"code": """# Sobe ate a superficie cavando o teto e fazendo pilar abaixo dos pes
func voltar_superficie(altura_base):
	while get_pos().y < altura_base or (get_pos().y < 36 and inspect_up() != "air"):
		if inspect_up() != "air":
			if inspect_up() == "bedrock":
				print("Atingiu bedrock acima!")
				break
			mine_up()
		if not place_down("any"):
			print("Sem blocos no inventario ou teto bloqueado!")
			break

voltar_superficie(29)
print("Chegou na superficie em:", get_pos())
"""
	},
	{
		"title": "Andar para Sempre",
		"code": """# Anda infinitamente para a direita para testar a geracao de chunks
while(true):
	if move_right():
		continue
	if inspect_up() not in ["air", "bedrock"]:
		mine_up()
	if place_down("any"):
		continue
	if inspect_right() not in ["air", "bedrock"]:
		mine_right()
	elif inspect_down() not in ["air", "bedrock"]:
		mine_down()
"""
	}
]


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var session := get_node_or_null("/root/GameSession")
	_is_creative_mode = session != null and session.is_creative_mode()
	_setup_typography()
	_setup_environment()
	_setup_world_and_miner()
	_setup_hover_cursor()
	_setup_levels()
	_setup_terrain_presets()
	_setup_ui()
	_apply_theme()
	if session != null:
		session.graphics_settings_changed.connect(_apply_graphics_settings)
	_apply_graphics_settings(false)

	interpreter = MiniScriptInterpreter.new()
	interpreter.output_printed.connect(_on_script_output)
	interpreter.active_lines_changed.connect(_on_script_active_lines_changed)
	interpreter.runtime_error.connect(_on_script_error)

	if _is_creative_mode:
		_current_level = null
		var initial_seed: int = _terrain_presets[0].default_seed if not _terrain_presets.is_empty() else 1337
		_generate_creative_terrain(0, initial_seed)
	_load_preset(0)
	_update_miner_info()


func _setup_levels() -> void:
	_levels.clear()
	if not levels.is_empty():
		for lvl: LevelDefinition in levels:
			if lvl != null:
				_levels.append(lvl)
		return

	for res_path: String in LEVEL_RESOURCE_PATHS:
		if ResourceLoader.exists(res_path):
			var loaded := load(res_path) as LevelDefinition
			if loaded != null:
				_levels.append(loaded)


func _setup_terrain_presets() -> void:
	_terrain_presets.clear()
	for res_path: String in TERRAIN_PRESET_PATHS:
		if ResourceLoader.exists(res_path):
			var loaded := load(res_path) as TerrainConfig
			if loaded != null:
				_terrain_presets.append(loaded)
	if _terrain_presets.is_empty():
		_terrain_presets.append(TerrainConfig.new())


func _setup_typography() -> void:
	var ui_families := PackedStringArray(["Inter", "Segoe UI", "Nunito", "Arial"])
	var mono_families := PackedStringArray(["JetBrains Mono", "Cascadia Code", "Consolas", "Courier New"])

	_font_heading = SystemFont.new()
	_font_heading.font_names = ui_families
	_font_heading.font_weight = 800

	_font_label = SystemFont.new()
	_font_label.font_names = ui_families
	_font_label.font_weight = 700

	_font_body = SystemFont.new()
	_font_body.font_names = ui_families
	_font_body.font_weight = 600

	_font_mono = SystemFont.new()
	_font_mono.font_names = mono_families
	_font_mono.font_weight = 600


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#78A7FF")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#B8C4D0")
	env.ambient_light_energy = 0.78

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	var dir_light := DirectionalLight3D.new()
	dir_light.name = "SunLight"
	dir_light.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	dir_light.light_energy = 1.15
	dir_light.shadow_enabled = true
	dir_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	dir_light.directional_shadow_max_distance = 70.0
	add_child(dir_light)
	_sun_light = dir_light

	camera = Camera25D.new()
	camera.name = "Camera25D"
	add_child(camera)


func _setup_world_and_miner() -> void:
	world = VoxelWorld.new()
	world.name = "VoxelWorld"
	add_child(world)
	world.origin_shifted.connect(_on_world_origin_shifted)
	world.chunks_changed.connect(_on_world_chunks_changed)

	miner = MinerAgent.new()
	miner.name = "MinerAgent"
	miner.world = world
	add_child(miner)
	miner.state_changed.connect(_update_miner_info)
	if camera:
		camera.world = world
		camera.follow_target = miner
		camera.lock_changed.connect(_on_camera_lock_changed)


func _process(_delta: float) -> void:
	if world != null and world.is_infinite_world and miner != null:
		world.update_streaming_focus(miner.grid_pos.x, not miner.is_animating_action())


func _on_world_origin_shifted(delta_x: int, _new_origin_offset_x: int) -> void:
	if miner:
		miner.apply_origin_shift(delta_x)
	if camera:
		camera.apply_origin_shift(delta_x)
	if _hover_cursor:
		_hover_cursor.position.x -= float(delta_x)


func _on_world_chunks_changed(telemetry: Dictionary) -> void:
	if _ore_tuner_panel and _ore_tuner_panel.visible and world != null:
		_ore_tuner_panel.update_stats(world.last_ore_counts, world.last_vein_counts, world.last_cave_stats, telemetry)


func _apply_graphics_settings(allow_world_regen: bool = true) -> void:
	var session := get_node_or_null("/root/GameSession")
	if session == null:
		return
	if is_inside_tree():
		session.apply_viewport_settings(get_viewport())
	var sh_enabled: bool = bool(session.shadows_enabled)
	if _sun_light != null:
		_sun_light.shadow_enabled = sh_enabled
	if world == null:
		return
	world.set_shadows_enabled(sh_enabled)
	var scfg: ChunkStreamConfig = world.get_chunk_stream_config()
	var target_load_r: int = int(session.chunk_load_radius)
	var target_unload_r: int = int(session.chunk_unload_radius)
	var radius_changed: bool = (scfg.load_radius != target_load_r or scfg.unload_radius != target_unload_r)
	scfg.load_radius = target_load_r
	scfg.unload_radius = target_unload_r

	var target_bg_layers: int = clampi(int(session.bg_layer_count), 1, VoxelWorld.MAX_BG_LAYER_COUNT)
	var bg_changed: bool = (world.bg_layer_count != target_bg_layers)
	world.bg_layer_count = target_bg_layers
	if _layers_spin != null and int(round(_layers_spin.value)) != target_bg_layers:
		_syncing_terrain_ui = true
		_layers_spin.value = float(target_bg_layers)
		_syncing_terrain_ui = false

	if allow_world_regen and world.is_infinite_world and bg_changed:
		if _is_creative_mode:
			_generate_creative_terrain(_active_terrain_preset_idx, world.current_seed)
		else:
			world.reset_world()
			if miner != null:
				miner.reset_state(world.get_spawn_pos())
			if camera != null:
				camera.center_on(world.get_spawn_pos(), true)
	elif radius_changed and world.is_infinite_world:
		world.refresh_streaming_window()


func _setup_hover_cursor() -> void:
	_hover_cursor = MeshInstance3D.new()
	_hover_cursor.name = "HoverCursor"
	var box := BoxMesh.new()
	box.size = Vector3(1.03, 1.03, 1.03)
	_hover_cursor.mesh = box

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.44, 0.81, 0.59, 0.28)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_cursor.material_override = mat
	_hover_cursor.visible = false
	add_child(_hover_cursor)


# ============================================================================
# ANTI-SLOP UI CONSTRUCTION (Strict 8px Grid, Hierarchy, Tactile Micro-States)
# ============================================================================
func _setup_ui() -> void:
	_ui_root = $UILayer/UIRoot

	# 1. Floating Code Studio Panel (instanced from res://scenes/ui/code_studio_panel.tscn)
	_floating_panel = _ui_root.get_node("FloatingCodePanel") as PanelContainer
	_floating_panel.gui_input.connect(_on_floating_panel_gui_input)

	var header_row := _floating_panel.get_node("RootVBox/HeaderRow") as HBoxContainer
	var preset_lbl := header_row.get_node("PresetLabel") as Label
	_preset_label = preset_lbl

	_preset_select = header_row.get_node("PresetSelect") as OptionButton
	_preset_select.add_theme_icon_override("arrow", ImageTexture.new())
	_preset_select.item_selected.connect(_load_preset)
	_attach_tactile_feedback(_preset_select)

	_level_select_btn = header_row.get_node("LevelSelectButton") as Button
	_level_select_btn.pressed.connect(_open_level_select)
	_attach_tactile_feedback(_level_select_btn)

	_toggle_btn = header_row.get_node("ToggleButton") as Button
	_toggle_btn.pressed.connect(_on_toggle_collapse)
	_attach_tactile_feedback(_toggle_btn)

	_body_container = _floating_panel.get_node("RootVBox/BodyContainer") as VBoxContainer

	_level_desc_label = _body_container.get_node("LevelDescLabel") as Label

	_code_edit = _body_container.get_node("CodeEditContainer/CodeEdit") as CodeEdit
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_code_edit.add_theme_font_size_override("font_size", _editor_font_size)
	_code_edit.text_changed.connect(func() -> void:
		if _has_error_state or _error_line != -1:
			_has_error_state = false
			_clear_code_highlights()
			_apply_code_edit_styles()
	)

	_font_minus_btn = _body_container.get_node("CodeEditContainer/FontControls/FontMinusBtn") as Button
	_font_minus_btn.pressed.connect(func() -> void: _change_editor_font_size(-2))
	_attach_tactile_feedback(_font_minus_btn)

	_font_plus_btn = _body_container.get_node("CodeEditContainer/FontControls/FontPlusBtn") as Button
	_font_plus_btn.pressed.connect(func() -> void: _change_editor_font_size(2))
	_attach_tactile_feedback(_font_plus_btn)
	_change_editor_font_size(0)

	_run_btn = _body_container.get_node("SpeedRow/RunButton") as Button
	_run_btn.pressed.connect(_on_run_pressed)
	_attach_tactile_feedback(_run_btn)

	_speed_btns.clear()
	for i in range(SPEED_PRESET_LABELS.size()):
		var sbtn := _body_container.get_node("SpeedRow/SpeedBtn%d" % i) as Button
		var speed_idx: int = i
		sbtn.pressed.connect(func() -> void:
			_on_speed_preset_pressed(speed_idx)
		)
		_attach_tactile_feedback(sbtn)
		_speed_btns.append(sbtn)

	_status_panel = _body_container.get_node("StatusPanel") as PanelContainer
	_status_badge = _status_panel.get_node("StatusRow/StatusBadge") as Label
	_status_label = _status_panel.get_node("StatusRow/StatusLabel") as Label

	var inv_title := _body_container.get_node("TelemetryVBox/TelemetryHeader/InvTitle") as Label
	_pos_badge = _body_container.get_node("TelemetryVBox/TelemetryHeader/PosBadge") as Label
	_inventory_flow = _body_container.get_node("TelemetryVBox/BottomRow/InventoryFlow") as HFlowContainer
	_resize_handle = _body_container.get_node("TelemetryVBox/BottomRow/ResizeHandle") as Label
	_resize_handle.gui_input.connect(_on_resize_grip_gui_input)
	_miner_info_label = _body_container.get_node("MinerInfoLabel") as Label

	# 2. Top-Right Sandbox World Toolbar (instanced from res://scenes/ui/sandbox_toolbar.tscn)
	_sandbox_panel = _ui_root.get_node("SandboxToolbar") as PanelContainer
	var brush_lbl := _sandbox_panel.get_node("VBoxContainer/TopRow/BrushLabel") as Label
	_brush_select = _sandbox_panel.get_node("VBoxContainer/TopRow/BrushSelect") as OptionButton
	_brush_select.clear()
	for bt: String in ["stone", "dirt", "grass", "wood", "iron", "gold", "diamond"]:
		_brush_select.add_item(bt)
	_brush_select.item_selected.connect(func(idx: int) -> void:
		_selected_brush_block = _brush_select.get_item_text(idx)
	)
	_attach_tactile_feedback(_brush_select)

	_ore_tuner_btn = _sandbox_panel.get_node_or_null("VBoxContainer/TopRow/OreTunerBtn") as Button
	if _ore_tuner_btn:
		_ore_tuner_btn.pressed.connect(_on_toggle_ore_tuner)
		_attach_tactile_feedback(_ore_tuner_btn)

	var terrain_preset_lbl := _sandbox_panel.get_node("VBoxContainer/TerrainRow/TerrainPresetLabel") as Label
	_terrain_preset_select = _sandbox_panel.get_node("VBoxContainer/TerrainRow/TerrainPresetSelect") as OptionButton
	_terrain_preset_select.clear()
	for preset: TerrainConfig in _terrain_presets:
		_terrain_preset_select.add_item(preset.display_name)
	_terrain_preset_select.item_selected.connect(_on_terrain_preset_selected)
	_attach_tactile_feedback(_terrain_preset_select)

	var layers_lbl := _sandbox_panel.get_node("VBoxContainer/TerrainRow/LayersLabel") as Label
	_layers_spin = _sandbox_panel.get_node("VBoxContainer/TerrainRow/LayersSpin") as SpinBox
	if world:
		_layers_spin.value = float(world.bg_layer_count)
	_layers_spin.value_changed.connect(_on_layers_changed)

	var seed_lbl := _sandbox_panel.get_node("VBoxContainer/SeedRow/SeedLabel") as Label
	_seed_input = _sandbox_panel.get_node("VBoxContainer/SeedRow/SeedInput") as LineEdit
	_seed_input.text_submitted.connect(_on_seed_submitted)
	_apply_seed_btn = _sandbox_panel.get_node("VBoxContainer/SeedRow/ApplySeedBtn") as Button
	_apply_seed_btn.pressed.connect(_on_apply_seed_pressed)
	_attach_tactile_feedback(_apply_seed_btn)
	_random_seed_btn = _sandbox_panel.get_node("VBoxContainer/SeedRow/RandomSeedBtn") as Button
	_random_seed_btn.pressed.connect(_on_random_seed_pressed)
	_attach_tactile_feedback(_random_seed_btn)

	_hint_label = _sandbox_panel.get_node("VBoxContainer/HintLabel") as Label

	# 3. Bottom-Left Camera Toolbar (instanced from res://scenes/ui/camera_toolbar.tscn)
	_camera_panel = _ui_root.get_node("CameraToolbar") as PanelContainer
	_center_miner_btn = _camera_panel.get_node("HBoxContainer/CenterMinerBtn") as Button
	_center_miner_btn.pressed.connect(_on_center_miner_pressed)
	_attach_tactile_feedback(_center_miner_btn)

	_lock_miner_btn = _camera_panel.get_node("HBoxContainer/LockMinerBtn") as Button
	_lock_miner_btn.pressed.connect(_on_toggle_lock_miner)
	_attach_tactile_feedback(_lock_miner_btn)

	var zoom_lbl := _camera_panel.get_node("HBoxContainer/ZoomLabel") as Label
	_zoom_btns.clear()
	for i in range(ZOOM_PRESET_LABELS.size()):
		var zbtn := _camera_panel.get_node("HBoxContainer/ZoomBtn%d" % i) as Button
		var preset_idx: int = i
		zbtn.pressed.connect(func() -> void:
			_on_zoom_preset_pressed(preset_idx)
		)
		_attach_tactile_feedback(zbtn)
		_zoom_btns.append(zbtn)

	# 4. Block Hover Tooltip (instanced from res://scenes/ui/block_hover_tooltip.tscn)
	_hover_tooltip = _ui_root.get_node("BlockHoverTooltip") as PanelContainer
	_tooltip_swatch = _hover_tooltip.get_node("HBoxContainer/Swatch") as ColorRect
	_tooltip_name = _hover_tooltip.get_node("HBoxContainer/BlockName") as Label
	_tooltip_coords = _hover_tooltip.get_node("HBoxContainer/CoordsLabel") as Label

	# 5. Level Selection Modal (instanced from res://scenes/ui/level_select_modal.tscn)
	_level_select_overlay = _ui_root.get_node("LevelSelectOverlay") as Control
	_level_select_backdrop = _level_select_overlay.get_node("Backdrop") as ColorRect
	_level_select_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_level_select()
	)
	_level_select_panel = _level_select_overlay.get_node("CenterContainer/ModalPanel") as PanelContainer
	_level_select_title = _level_select_panel.get_node("ModalVBox/HeaderRow/TitleVBox/TitleLabel") as Label
	_level_select_subtitle = _level_select_panel.get_node("ModalVBox/HeaderRow/TitleVBox/SubtitleLabel") as Label
	_level_select_progress = _level_select_panel.get_node("ModalVBox/HeaderRow/ProgressLabel") as Label
	_level_select_close_btn = _level_select_panel.get_node("ModalVBox/HeaderRow/CloseButton") as Button
	_level_select_close_btn.pressed.connect(_close_level_select)
	_attach_tactile_feedback(_level_select_close_btn)
	_level_select_grid = _level_select_panel.get_node("ModalVBox/ScrollContainer/LevelGrid") as GridContainer

	# 6. Level Complete Popup (instanced from res://scenes/ui/level_complete_popup.tscn)
	_setup_level_complete_popup()

	# 7. Pause Menu & Options Modal
	_pause_menu = _ui_root.get_node_or_null("PauseMenu") as PauseMenu
	_options_modal = _ui_root.get_node_or_null("OptionsModal") as OptionsModal
	_ore_tuner_panel = _ui_root.get_node_or_null("OreTunerPanel") as OreTunerPanel
	if _ore_tuner_panel:
		_ore_tuner_panel.rules_modified.connect(_on_ore_tuner_modified)
		_ore_tuner_panel.caves_modified.connect(_on_caves_tuner_modified)
		_ore_tuner_panel.shading_modified.connect(_on_shading_tuner_modified)
	if _pause_menu:
		_pause_menu.restart_requested.connect(_on_reset_pressed)
		_pause_menu.menu_requested.connect(_on_return_to_menu_pressed)
		_pause_menu.options_requested.connect(func() -> void:
			if _options_modal:
				_pause_menu.visible = false
				_options_modal.open_options()
		)
	if _options_modal:
		_options_modal.closed.connect(func() -> void:
			if _pause_menu:
				_pause_menu.open_pause()
		)

	_section_labels = [preset_lbl, _level_desc_label, inv_title, _resize_handle, brush_lbl, terrain_preset_lbl, layers_lbl, seed_lbl, zoom_lbl]
	_configure_mode_ui()


func _configure_mode_ui() -> void:
	if _preset_select == null:
		return
	_preset_select.clear()
	if _is_creative_mode:
		if _sandbox_panel:
			_sandbox_panel.visible = true
		if _level_select_btn:
			_level_select_btn.visible = false
		if _preset_label:
			_preset_label.text = "EXEMPLO"
		_preset_select.add_item("Livre (em branco)")
		for preset: Dictionary in PRESET_SCRIPTS:
			_preset_select.add_item(String(preset.get("title", "Exemplo")))
		if _pause_menu:
			_pause_menu.set_restart_button_text("Reiniciar mundo")
	else:
		if _sandbox_panel:
			_sandbox_panel.visible = false
		if _level_select_btn:
			_level_select_btn.visible = true
		if _preset_label:
			_preset_label.text = "FASE"
		for lvl: LevelDefinition in _levels:
			_preset_select.add_item(lvl.title)
		if _pause_menu:
			_pause_menu.set_restart_button_text("Reiniciar fase")


func _on_return_to_menu_pressed() -> void:
	_run_session_id += 1
	if interpreter:
		interpreter.stop()
	if miner:
		miner.cancel_active_action()
	_is_running = false
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.return_to_main_menu()
	else:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _attach_tactile_feedback(ctrl: Control) -> void:
	ctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if ctrl is BaseButton:
		var btn := ctrl as BaseButton
		btn.button_down.connect(func() -> void:
			btn.pivot_offset = btn.size * 0.5
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2(0.98, 0.98), 0.05)
		)
		btn.button_up.connect(func() -> void:
			btn.pivot_offset = btn.size * 0.5
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2.ONE, 0.08)
		)


func _get_palette() -> Dictionary:
	return PALETTES["dark" if _is_dark_mode else "light"]


func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 8, pad_h: int = 12, pad_v: int = 8, shadow_col: Color = Color.TRANSPARENT, shadow_sz: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if shadow_sz > 0:
		sb.shadow_color = shadow_col
		sb.shadow_size = shadow_sz
		sb.shadow_offset = Vector2(0, 4)
	return sb


func _make_tex_box(tex: Texture2D, pad_h: int = 12, pad_top: int = 8, pad_bottom: int = 10, has_depth: bool = true, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = 8.0
	sb.texture_margin_top = 8.0
	sb.texture_margin_right = 8.0
	sb.texture_margin_bottom = 12.0 if has_depth else 8.0
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_top)
	sb.content_margin_bottom = float(pad_bottom)
	sb.modulate_color = tint
	return sb


func _make_kenney_panel_box(pad_h: int = 16, pad_top: int = 16, pad_bottom: int = 20) -> StyleBoxTexture:
	return _make_tex_box(GREY_PANEL_TEX, pad_h, pad_top, pad_bottom, true, Color.WHITE)


func _style_button(btn: Button, is_primary: bool = false, is_danger: bool = false) -> void:
	var p: Dictionary = _get_palette()
	var tex_normal: Texture2D = GREY_BTN_TEX
	var tex_pressed: Texture2D = GREY_LINE_TEX
	var tint_normal: Color = Color.WHITE
	var tint_hover: Color = Color(0.94, 0.97, 0.95, 1.0)
	var tint_pressed: Color = Color(0.92, 0.94, 0.95, 1.0)
	var txt_col: Color = p["text_primary"]

	if is_primary:
		tex_normal = GREEN_BTN_TEX
		tex_pressed = GREEN_FLAT_TEX
		tint_hover = Color(1.06, 1.06, 1.06, 1.0)
		tint_pressed = Color(0.92, 0.92, 0.92, 1.0)
		txt_col = Color("#FFFFFF")
	elif is_danger:
		tex_normal = RED_BTN_TEX
		tex_pressed = RED_FLAT_TEX
		tint_hover = Color(1.06, 1.06, 1.06, 1.0)
		tint_pressed = Color(0.92, 0.92, 0.92, 1.0)
		txt_col = Color("#FFFFFF")

	var normal_box := _make_tex_box(tex_normal, 12, 8, 12, true, tint_normal)
	var hover_box := _make_tex_box(tex_normal, 12, 8, 12, true, tint_hover)
	var pressed_box := _make_tex_box(tex_pressed, 12, 10, 10, false, tint_pressed)
	var focus_box := _make_tex_box(tex_normal, 12, 8, 12, true, tint_hover)
	var disabled_box := _make_tex_box(GREY_LINE_TEX, 12, 8, 10, false, Color(0.90, 0.90, 0.90, 0.85))

	btn.add_theme_stylebox_override("normal", normal_box)
	btn.add_theme_stylebox_override("hover", hover_box)
	btn.add_theme_stylebox_override("pressed", pressed_box)
	btn.add_theme_stylebox_override("focus", focus_box)
	btn.add_theme_stylebox_override("disabled", disabled_box)

	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_focus_color", txt_col)
	btn.add_theme_color_override("font_disabled_color", p["text_secondary"])


func _apply_theme() -> void:
	if _ui_root:
		_ui_root.theme = LIGHT_THEME
	var p: Dictionary = _get_palette()

	if _tooltip_name:
		_tooltip_name.add_theme_color_override("font_color", p["text_primary"])
	if _tooltip_coords:
		_tooltip_coords.add_theme_color_override("font_color", p["text_secondary"])

	_pos_badge.add_theme_color_override("font_color", p["accent"])
	_hint_label.add_theme_color_override("font_color", p["text_secondary"])

	for lbl: Label in _section_labels:
		lbl.add_theme_color_override("font_color", p["text_secondary"])

	_style_button(_toggle_btn, false, false)
	_style_button(_preset_select, false, false)
	if _level_select_btn:
		_style_button(_level_select_btn, false, false)
	for font_btn: Button in [_font_minus_btn, _font_plus_btn]:
		if font_btn:
			_style_button(font_btn, false, false)
			for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
				var sb := font_btn.get_theme_stylebox(state)
				if sb:
					sb.content_margin_left = 4.0
					sb.content_margin_right = 4.0
					sb.content_margin_top = 4.0
					sb.content_margin_bottom = 6.0 if state == "pressed" else 8.0
	_style_button(_brush_select, false, false)
	if _ore_tuner_btn:
		_style_button(_ore_tuner_btn, false, false)
	if _ore_tuner_panel:
		var tuner_box := _make_kenney_panel_box(14, 14, 18)
		var tuner_line_normal := _make_tex_box(GREY_LINE_TEX, 8, 4, 4, false, Color.WHITE)
		var tuner_line_focus := _make_tex_box(GREY_LINE_TEX, 8, 4, 4, false, Color(0.95, 0.99, 0.97, 1.0))
		_ore_tuner_panel.apply_theme_styles(p, tuner_box, Callable(self, "_style_button"), tuner_line_normal, tuner_line_focus)
	if _terrain_preset_select:
		_style_button(_terrain_preset_select, false, false)
	if _apply_seed_btn:
		_style_button(_apply_seed_btn, false, false)
	if _random_seed_btn:
		_style_button(_random_seed_btn, true, false)
	if _seed_input:
		var input_normal := _make_tex_box(GREY_LINE_TEX, 10, 6, 6, false, Color.WHITE)
		var input_focus := _make_tex_box(GREY_LINE_TEX, 10, 6, 6, false, Color(0.95, 0.99, 0.97, 1.0))
		_seed_input.add_theme_stylebox_override("normal", input_normal)
		_seed_input.add_theme_stylebox_override("focus", input_focus)
		_seed_input.add_theme_color_override("font_color", p["text_primary"])
		_seed_input.add_theme_color_override("font_placeholder_color", p["text_secondary"])
		_seed_input.add_theme_color_override("caret_color", p["accent"])
	if _layers_spin:
		var spin_edit := _layers_spin.get_line_edit()
		if spin_edit:
			var spin_normal := _make_tex_box(GREY_LINE_TEX, 8, 6, 6, false, Color.WHITE)
			var spin_focus := _make_tex_box(GREY_LINE_TEX, 8, 6, 6, false, Color(0.95, 0.99, 0.97, 1.0))
			spin_edit.add_theme_stylebox_override("normal", spin_normal)
			spin_edit.add_theme_stylebox_override("focus", spin_focus)
			spin_edit.add_theme_color_override("font_color", p["text_primary"])
			spin_edit.add_theme_color_override("caret_color", p["accent"])
	_style_button(_run_btn, not _is_running, _is_running)
	if _center_miner_btn:
		_style_button(_center_miner_btn, false, false)
	if _lock_miner_btn and camera:
		_lock_miner_btn.text = "TRAVAR NO MINER: ON" if camera.is_locked_on_target else "TRAVAR NO MINER: OFF"
		_style_button(_lock_miner_btn, camera.is_locked_on_target, false)
	_update_zoom_buttons_style()
	_update_speed_buttons_style()

	_apply_code_edit_styles()
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_apply_status_box_style()
	_style_level_select_ui()
	_update_miner_info()


func _open_level_select() -> void:
	if _level_select_overlay == null:
		return
	_rebuild_level_select_cards()
	_style_level_select_ui()
	_level_select_overlay.visible = true


func _close_level_select() -> void:
	if _level_select_overlay:
		_level_select_overlay.visible = false


func _setup_level_complete_popup() -> void:
	_level_complete_popup = _ui_root.get_node_or_null("LevelCompletePopup") as Control
	if _level_complete_popup == null:
		return
	var backdrop := _level_complete_popup.get_node("Backdrop") as ColorRect
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_level_complete_popup()
	)
	_level_complete_wrapper = _level_complete_popup.get_node("CenterContainer/PopupWrapper") as Control
	var card := _level_complete_wrapper.get_node("CardPanel") as PanelContainer
	card.add_theme_stylebox_override("panel", _make_kenney_panel_box(20, 20, 24))

	_level_complete_title = card.get_node("CardVBox/LevelLabel") as Label
	var reward_box := card.get_node("CardVBox/RewardBox") as PanelContainer
	reward_box.add_theme_stylebox_override("panel", _make_tex_box(YELLOW_LINE_TEX, 16, 12, 12, false, Color.WHITE))
	_level_complete_reward_title = reward_box.get_node("RewardVBox/RewardTitle") as Label
	_level_complete_score = reward_box.get_node("RewardVBox/ScoreLabel") as Label

	var p: Dictionary = _get_palette()
	_level_complete_title.add_theme_color_override("font_color", p["text_primary"])
	_level_complete_reward_title.add_theme_color_override("font_color", p["text_secondary"])
	_level_complete_score.add_theme_color_override("font_color", p["text_primary"])

	_level_complete_stars.clear()
	for i in range(1, 4):
		_level_complete_stars.append(_level_complete_wrapper.get_node("StarsRow/Star%d" % i) as TextureRect)

	_level_complete_retry_btn = _level_complete_wrapper.get_node("ButtonsRow/RetryButton") as Button
	_style_round_button(_level_complete_retry_btn, YELLOW_ROUND_LINE_TEX, YELLOW_ROUND_LINE_FLAT_TEX, Color("#2A2A2A"))
	_level_complete_retry_btn.pressed.connect(func() -> void:
		_close_level_complete_popup()
		_on_reset_pressed()
	)
	_attach_tactile_feedback(_level_complete_retry_btn)

	_level_complete_next_btn = _level_complete_wrapper.get_node("ButtonsRow/NextButton") as Button
	_style_round_button(_level_complete_next_btn, YELLOW_ROUND_FLAT_TEX, YELLOW_ROUND_FLAT_PRESSED_TEX, Color("#2A2A2A"))
	_level_complete_next_btn.pressed.connect(_on_level_complete_next_pressed)
	_attach_tactile_feedback(_level_complete_next_btn)


func _style_round_button(btn: Button, normal_tex: Texture2D, pressed_tex: Texture2D, font_col: Color) -> void:
	var make_round_box := func(tex: Texture2D, pad_top: int, pad_bottom: int, tint: Color) -> StyleBoxTexture:
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = float(pad_top)
		sb.content_margin_bottom = float(pad_bottom)
		sb.modulate_color = tint
		return sb

	btn.add_theme_stylebox_override("normal", make_round_box.call(normal_tex, 8, 10, Color.WHITE))
	btn.add_theme_stylebox_override("hover", make_round_box.call(normal_tex, 8, 10, Color(1.05, 1.05, 1.05, 1.0)))
	btn.add_theme_stylebox_override("pressed", make_round_box.call(pressed_tex, 10, 8, Color(0.94, 0.94, 0.94, 1.0)))
	btn.add_theme_stylebox_override("focus", make_round_box.call(normal_tex, 8, 10, Color.WHITE))
	btn.add_theme_stylebox_override("disabled", make_round_box.call(pressed_tex, 10, 8, Color(0.70, 0.70, 0.70, 0.75)))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", font_col)
	btn.add_theme_color_override("font_pressed_color", font_col)
	btn.add_theme_color_override("font_focus_color", font_col)
	btn.add_theme_color_override("font_disabled_color", Color(font_col.r, font_col.g, font_col.b, 0.5))


func _show_level_complete_popup(stars: int, score: int, passed: bool = true) -> void:
	if _level_complete_popup == null:
		return
	if _level_complete_tween and _level_complete_tween.is_valid():
		_level_complete_tween.kill()

	var lvl_idx: int = _levels.find(_current_level)
	_level_complete_title.text = "FASE %02d" % (lvl_idx + 1) if lvl_idx >= 0 else (_current_level.title if _current_level else "FASE")
	_level_complete_reward_title.text = "Sua nota"
	_level_complete_score.text = "%d PTS" % score
	_level_complete_score.modulate.a = 0.0
	_level_complete_score.scale = Vector2(0.65, 0.65)
	if _level_complete_next_btn:
		_level_complete_next_btn.disabled = not passed
		_level_complete_next_btn.modulate.a = 1.0 if passed else 0.65

	for i in range(_level_complete_stars.size()):
		var star: TextureRect = _level_complete_stars[i]
		star.texture = STAR_FILLED_TEX if i < stars else STAR_EMPTY_TEX
		var base_col: Color = Color.WHITE if i < stars else Color(0.45, 0.48, 0.54, 1.0)
		star.modulate = Color(base_col.r, base_col.g, base_col.b, 0.0)
		star.pivot_offset = star.size * 0.5
		star.scale = Vector2.ZERO

	_level_complete_popup.visible = true
	_level_complete_wrapper.pivot_offset = _level_complete_wrapper.custom_minimum_size * 0.5
	_level_complete_wrapper.scale = Vector2(0.86, 0.86)
	_level_complete_score.pivot_offset = _level_complete_score.size * 0.5

	_level_complete_tween = _level_complete_wrapper.create_tween()
	_level_complete_tween.tween_property(_level_complete_wrapper, "scale", Vector2(1.03, 0.98), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_level_complete_tween.tween_property(_level_complete_wrapper, "scale", Vector2.ONE, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	for i in range(_level_complete_stars.size()):
		var star: TextureRect = _level_complete_stars[i]
		_level_complete_tween.tween_interval(0.05)
		_level_complete_tween.tween_property(star, "modulate:a", 1.0, 0.05)
		if i < stars:
			_level_complete_tween.parallel().tween_property(star, "scale", Vector2(1.30, 0.76), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_level_complete_tween.tween_property(star, "scale", Vector2(0.86, 1.18), 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_level_complete_tween.tween_property(star, "scale", Vector2(1.06, 0.96), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			_level_complete_tween.tween_property(star, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_level_complete_tween.parallel().tween_property(star, "scale", Vector2(1.10, 0.92), 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_level_complete_tween.tween_property(star, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	_level_complete_tween.tween_interval(0.06)
	_level_complete_tween.tween_property(_level_complete_score, "modulate:a", 1.0, 0.08)
	_level_complete_tween.parallel().tween_property(_level_complete_score, "scale", Vector2(1.18, 0.86), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_level_complete_tween.tween_property(_level_complete_score, "scale", Vector2(0.95, 1.06), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_level_complete_tween.tween_property(_level_complete_score, "scale", Vector2.ONE, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _close_level_complete_popup() -> void:
	if _level_complete_tween and _level_complete_tween.is_valid():
		_level_complete_tween.kill()
	if _level_complete_popup:
		_level_complete_popup.visible = false


func _on_level_complete_next_pressed() -> void:
	_close_level_complete_popup()
	var idx: int = _levels.find(_current_level)
	if idx >= 0 and idx + 1 < _levels.size():
		_load_preset(idx + 1)
	else:
		_open_level_select()


func _style_level_select_ui() -> void:
	if _level_select_overlay == null:
		return
	var p: Dictionary = _get_palette()
	_level_select_backdrop.color = Color(0.0, 0.0, 0.0, 0.68) if _is_dark_mode else Color(0.08, 0.10, 0.10, 0.48)
	_level_select_panel.add_theme_stylebox_override("panel", _make_kenney_panel_box(24, 24, 28))
	_level_select_title.add_theme_color_override("font_color", p["text_primary"])
	_level_select_subtitle.add_theme_color_override("font_color", p["text_secondary"])
	_level_select_progress.add_theme_color_override("font_color", p["accent"])
	_style_button(_level_select_close_btn, false, false)
	if _level_select_overlay.visible:
		_rebuild_level_select_cards()


func _rebuild_level_select_cards() -> void:
	if _level_select_grid == null:
		return
	for child: Node in _level_select_grid.get_children():
		child.queue_free()

	var p: Dictionary = _get_palette()
	var completed_count: int = 0
	var total_stars: int = 0
	var max_stars: int = _levels.size() * 3

	for i in range(_levels.size()):
		var lvl: LevelDefinition = _levels[i]
		var res_info: Dictionary = _level_results.get(lvl.level_id, {})
		var best_stars: int = int(res_info.get("stars", 0))
		var best_score: int = int(res_info.get("score", -1))
		if best_score >= 0:
			completed_count += 1
			total_stars += best_stars

		var is_current: bool = (_current_level == lvl)
		var card := LEVEL_CARD_SCENE.instantiate() as PanelContainer
		var card_tint: Color = Color(0.93, 0.98, 0.95, 1.0) if is_current else Color.WHITE
		card.add_theme_stylebox_override("panel", _make_tex_box(GREY_LINE_TEX, 16, 16, 16, false, card_tint))
		_level_select_grid.add_child(card)

		var idx_lbl := card.get_node("VBoxContainer/TopRow/IndexLabel") as Label
		idx_lbl.text = "FASE %02d" % (i + 1)
		idx_lbl.add_theme_color_override("font_color", p["accent"] if is_current else p["text_secondary"])

		var score_lbl := card.get_node("VBoxContainer/TopRow/ScoreLabel") as Label
		if best_score >= 0:
			score_lbl.text = "%s %d/100" % ["★".repeat(best_stars) + "☆".repeat(3 - best_stars), best_score]
			score_lbl.add_theme_color_override("font_color", p["warning"] if best_stars < 3 else p["accent"])
		else:
			score_lbl.text = "☆☆☆ PENDENTE"
			score_lbl.add_theme_color_override("font_color", p["text_secondary"])

		var title_lbl := card.get_node("VBoxContainer/TitleLabel") as Label
		title_lbl.text = lvl.title
		title_lbl.add_theme_color_override("font_color", p["text_primary"])

		var desc_lbl := card.get_node("VBoxContainer/DescLabel") as Label
		desc_lbl.text = lvl.description
		desc_lbl.add_theme_color_override("font_color", p["text_secondary"])

		var meta_lbl := card.get_node("VBoxContainer/MetaLabel") as Label
		var constructs_txt: String = ", ".join(lvl.required_constructs) if not lvl.required_constructs.is_empty() else "livre"
		meta_lbl.text = "Meta: <= %d ações  •  Estruturas: %s" % [lvl.par_actions, constructs_txt]
		meta_lbl.add_theme_color_override("font_color", p["text_secondary"])

		var play_btn := card.get_node("VBoxContainer/PlayButton") as Button
		play_btn.text = "SELECIONADA • REINICIAR" if is_current else "JOGAR FASE"
		_style_button(play_btn, not is_current, false)
		var level_idx: int = i
		play_btn.pressed.connect(func() -> void:
			_load_preset(level_idx)
			_close_level_select()
		)
		_attach_tactile_feedback(play_btn)

	if _level_select_progress:
		_level_select_progress.text = "%d / %d CONCLUÍDAS  •  ★ %d / %d" % [completed_count, _levels.size(), total_stars, max_stars]


func _apply_code_edit_styles() -> void:
	var p: Dictionary = _get_palette()
	var normal_tint: Color = Color(1.0, 0.93, 0.93, 1.0) if _has_error_state else Color.WHITE
	var normal_box := _make_tex_box(GREY_LINE_TEX, 12, 12, 12, false, normal_tint)
	var focus_tint: Color = Color(1.0, 0.90, 0.90, 1.0) if _has_error_state else Color(0.97, 0.99, 0.98, 1.0)
	var focus_box := _make_tex_box(GREY_LINE_TEX, 12, 12, 12, false, focus_tint)

	_code_edit.add_theme_stylebox_override("normal", normal_box)
	_code_edit.add_theme_stylebox_override("focus", focus_box)
	_code_edit.add_theme_color_override("font_color", p["text_primary"])
	_code_edit.add_theme_color_override("line_number_color", p["text_secondary"])
	_code_edit.add_theme_color_override("caret_color", p["accent"])
	_code_edit.add_theme_color_override("executing_line_color", p["accent"])
	_code_edit.add_theme_color_override("selection_color", Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.25))
	_refresh_line_highlights()


func _apply_status_box_style() -> void:
	var tint: Color = Color(1.0, 0.91, 0.91, 1.0) if _has_error_state else Color.WHITE
	var sb := _make_tex_box(GREY_LINE_TEX, 12, 8, 8, false, tint)
	_status_panel.add_theme_stylebox_override("panel", sb)


func _create_syntax_highlighter() -> CodeHighlighter:
	var hl := CodeHighlighter.new()
	if _is_dark_mode:
		hl.number_color = Color("#6FCF97")
		hl.symbol_color = Color("#EEEEEE")
		hl.function_color = Color("#56B6C2")
		hl.member_variable_color = Color("#B8C4C0")
		for kw: String in ["if", "elif", "else", "for", "in", "while", "func", "def", "return", "break", "continue", "pass", "var", "and", "or", "not", "true", "false"]:
			hl.add_keyword_color(kw, Color("#FF7B72"))
		for api_fn: String in [
			"move_left", "move_right", "jump",
			"mine_left", "mine_right", "mine_up", "mine_down",
			"place_left", "place_right", "place_up", "place_down",
			"inspect_left", "inspect_right", "inspect_up", "inspect_down",
			"get_pos", "get_inventory", "print", "range"
		]:
			hl.add_keyword_color(api_fn, Color("#F5B841"))
		hl.add_color_region("#", "", Color("#7D8985"), true)
		hl.add_color_region("\"", "\"", Color("#A5D6FF"), false)
		hl.add_color_region("'", "'", Color("#A5D6FF"), false)
	else:
		hl.number_color = Color("#1F6F5F")
		hl.symbol_color = Color("#1A1A1A")
		hl.function_color = Color("#0550AE")
		hl.member_variable_color = Color("#2E403B")
		for kw: String in ["if", "elif", "else", "for", "in", "while", "func", "def", "return", "break", "continue", "pass", "var", "and", "or", "not", "true", "false"]:
			hl.add_keyword_color(kw, Color("#CF222E"))
		for api_fn: String in [
			"move_left", "move_right", "jump",
			"mine_left", "mine_right", "mine_up", "mine_down",
			"place_left", "place_right", "place_up", "place_down",
			"inspect_left", "inspect_right", "inspect_up", "inspect_down",
			"get_pos", "get_inventory", "print", "range"
		]:
			hl.add_keyword_color(api_fn, Color("#953800"))
		hl.add_color_region("#", "", Color("#57606A"), true)
		hl.add_color_region("\"", "\"", Color("#0A3069"), false)
		hl.add_color_region("'", "'", Color("#0A3069"), false)
	return hl


func _load_preset(index: int) -> void:
	if _is_creative_mode:
		_current_level = null
		if _preset_select and _preset_select.selected != index:
			_preset_select.select(index)
		_has_error_state = false
		_clear_code_highlights()
		if index == 0:
			_code_edit.text = "# Modo Criativo: programe seu minerador livremente!\n"
		elif index - 1 >= 0 and index - 1 < PRESET_SCRIPTS.size():
			_code_edit.text = String(PRESET_SCRIPTS[index - 1].get("code", ""))
		if _level_desc_label:
			_level_desc_label.text = "Modo Criativo — Edite blocos clicando no mundo e programe livremente."
		_apply_code_edit_styles()
		_set_status("READY", "Modo Criativo pronto.", _get_palette()["text_primary"], false)
		_update_miner_info()
		return

	if index >= 0 and index < _levels.size():
		_current_level = _levels[index]
		if _preset_select and _preset_select.selected != index:
			_preset_select.select(index)
		_has_error_state = false
		_clear_code_highlights()
		_code_edit.text = _current_level.starter_code
		if _level_desc_label:
			_level_desc_label.text = _current_level.description
		if world:
			world.load_level(_current_level)
		if miner:
			var resolved_spawn: Vector2i = world.get_spawn_pos() if world else _current_level.spawn_pos
			miner.reset_state(resolved_spawn, _current_level.get_initial_inventory_copy())
		if camera and _current_level.use_procedural_terrain and world:
			camera.center_on(world.get_spawn_pos(), true)
		_prev_inventory = {}
		_apply_code_edit_styles()
		_set_status("READY", "Pronto para executar a fase.", _get_palette()["text_primary"], false)
		_update_miner_info()


func _on_center_miner_pressed() -> void:
	if camera and miner:
		camera.center_on(miner.grid_pos)


func _on_toggle_lock_miner() -> void:
	if camera == null or _lock_miner_btn == null:
		return
	camera.is_locked_on_target = not camera.is_locked_on_target
	_on_camera_lock_changed(camera.is_locked_on_target)


func _on_camera_lock_changed(is_locked: bool) -> void:
	if _lock_miner_btn == null:
		return
	_lock_miner_btn.text = "TRAVAR NO MINER: ON" if is_locked else "TRAVAR NO MINER: OFF"
	_style_button(_lock_miner_btn, is_locked, false)


func _on_zoom_preset_pressed(index: int) -> void:
	if index >= 0 and index < ZOOM_PRESET_VALUES.size() and camera:
		_active_zoom_idx = index
		camera.set_zoom_preset(ZOOM_PRESET_VALUES[index])
		_update_zoom_buttons_style()


func _update_zoom_buttons_style() -> void:
	for i in range(_zoom_btns.size()):
		_style_button(_zoom_btns[i], i == _active_zoom_idx, false)


func _on_speed_preset_pressed(index: int) -> void:
	if index >= 0 and index < SPEED_PRESET_VALUES.size() and miner:
		_active_speed_idx = index
		miner.step_duration = MinerAgent.BASE_STEP_DURATION / SPEED_PRESET_VALUES[index]
		_update_speed_buttons_style()


func _update_speed_buttons_style() -> void:
	for i in range(_speed_btns.size()):
		_style_button(_speed_btns[i], i == _active_speed_idx, false)


func _on_toggle_collapse() -> void:
	if not _is_collapsed:
		_expanded_panel_size = _floating_panel.size
		_is_collapsed = true
		_body_container.visible = false
		_toggle_btn.text = "+"
		_floating_panel.size = Vector2(_expanded_panel_size.x, 0)
		_floating_panel.reset_size()
	else:
		_is_collapsed = false
		_body_container.visible = true
		_toggle_btn.text = "-"
		_floating_panel.size = _expanded_panel_size


func _on_header_drag_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_is_dragging_panel = mb.pressed
			if mb.pressed:
				_panel_drag_offset = mb.global_position - _floating_panel.global_position
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _is_dragging_panel:
		var mm := event as InputEventMouseMotion
		_floating_panel.position = _clamp_panel_pos(mm.global_position - _panel_drag_offset)
		get_viewport().set_input_as_handled()


func _on_resize_grip_gui_input(event: InputEvent) -> void:
	if _is_collapsed:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_resize_mode = 3 if mb.pressed else 0
			_resize_start_mouse = mb.global_position
			_resize_start_size = _floating_panel.size
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _resize_mode != 0:
		var mm := event as InputEventMouseMotion
		_apply_panel_resize(mm.global_position)
		get_viewport().set_input_as_handled()


func _on_floating_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _resize_mode != 0:
			_apply_panel_resize(mm.global_position)
			get_viewport().set_input_as_handled()
			return

		# Update border hover cursor for edge/corner resizing when expanded (moving disabled)
		if not _is_collapsed:
			var local_pos: Vector2 = mm.position
			var sz: Vector2 = _floating_panel.size
			var near_right: bool = local_pos.x >= sz.x - 10.0
			var near_bottom: bool = local_pos.y >= sz.y - 10.0
			if near_right and near_bottom:
				_floating_panel.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
			elif near_right:
				_floating_panel.mouse_default_cursor_shape = Control.CURSOR_HSIZE
			elif near_bottom:
				_floating_panel.mouse_default_cursor_shape = Control.CURSOR_VSIZE
			else:
				_floating_panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
		else:
			_floating_panel.mouse_default_cursor_shape = Control.CURSOR_ARROW

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				_resize_mode = 0
				return
			var local_pos: Vector2 = mb.position
			var sz: Vector2 = _floating_panel.size
			var near_right: bool = not _is_collapsed and local_pos.x >= sz.x - 12.0
			var near_bottom: bool = not _is_collapsed and local_pos.y >= sz.y - 12.0
			if near_right or near_bottom:
				_resize_mode = (1 if near_right else 0) | (2 if near_bottom else 0)
				_resize_start_mouse = mb.global_position
				_resize_start_size = _floating_panel.size
				get_viewport().set_input_as_handled()


func _apply_panel_resize(global_mouse: Vector2) -> void:
	var delta: Vector2 = global_mouse - _resize_start_mouse
	var new_size: Vector2 = _resize_start_size
	if (_resize_mode & 1) != 0:
		new_size.x = clampf(_resize_start_size.x + delta.x, MIN_PANEL_SIZE.x, MAX_PANEL_SIZE.x)
	if (_resize_mode & 2) != 0:
		_floating_panel.anchor_bottom = 0.0
		new_size.y = clampf(_resize_start_size.y + delta.y, MIN_PANEL_SIZE.y, MAX_PANEL_SIZE.y)
	_floating_panel.size = new_size
	_expanded_panel_size = new_size


func _clamp_panel_pos(pos: Vector2) -> Vector2:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 0 or vp_size.y <= 0:
		return pos
	return Vector2(
		clampf(pos.x, 8.0, maxf(8.0, vp_size.x - 120.0)),
		clampf(pos.y, 8.0, maxf(8.0, vp_size.y - 64.0))
	)


func _on_run_pressed() -> void:
	if _is_running:
		_run_session_id += 1
		interpreter.stop()
		miner.cancel_active_action()
		_is_running = false
		_clear_code_highlights()
		_run_btn.text = "▶ Run"
		_style_button(_run_btn, true, false)
		_set_status("STOPPED", "Execução interrompida pelo usuário.", _get_palette()["warning"], false)
		return

	_code_edit.release_focus()
	_run_session_id += 1
	var my_session: int = _run_session_id
	_is_running = true
	_has_error_state = false
	_clear_code_highlights()
	_apply_code_edit_styles()
	_run_btn.text = "PARAR"
	_style_button(_run_btn, false, true)
	_set_status("RUNNING", "Executando script no Miner...", _get_palette()["accent"], false)
	_run_start_inventory = miner.inventory.duplicate(true) if miner else {}

	var res: Dictionary = await interpreter.execute(_code_edit.text, miner)
	if my_session != _run_session_id:
		return

	_is_running = false
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)

	if res["ok"]:
		_clear_code_highlights()
		if not interpreter.stop_requested:
			_show_level_evaluation(res)
	else:
		_set_error_line(int(res["line"]))
		_set_status("ERROR L%d" % int(res["line"]), String(res["error"]), _get_palette()["danger"], true)
	_update_miner_info()


func _show_level_evaluation(exec_res: Dictionary) -> void:
	if _current_level == null:
		_set_status("DONE", "Execução concluída com sucesso.", _get_palette()["accent"], false)
		return
	var eval_res: Dictionary = LevelEvaluator.evaluate(_current_level, world, miner, exec_res, _run_start_inventory)
	var p: Dictionary = _get_palette()
	if eval_res["passed"]:
		var stars: int = int(eval_res["stars"])
		var score: int = int(eval_res["score"])
		var prev: Dictionary = _level_results.get(_current_level.level_id, {})
		if score > int(prev.get("score", -1)):
			_level_results[_current_level.level_id] = {"score": score, "stars": stars}
		var star_txt: String = "★".repeat(stars) + "☆".repeat(3 - stars)
		var bd: Dictionary = eval_res["breakdown"]
		var metrics: Dictionary = eval_res["metrics"]
		var msg: String = "Nota %d/100 (%d acoes, %d linhas) • Obj %d/%d | Efic %d/%d | Cod %d/%d" % [
			int(eval_res["score"]),
			int(metrics.get("action_count", 0)),
			int(metrics.get("effective_lines", 0)),
			int(bd["correctness"]), int(bd["max_correctness"]),
			int(bd["efficiency"]), int(bd["max_efficiency"]),
			int(bd["structure"]), int(bd["max_structure"]),
		]
		_set_status("%s %d" % [star_txt, int(eval_res["score"])], msg, p["accent"], false)
		_show_level_complete_popup(stars, score, true)
	else:
		var failed_details: PackedStringArray = PackedStringArray()
		for chk: Dictionary in eval_res["checks"]:
			if not chk["passed"]:
				failed_details.append("%s (%s)" % [chk["label"], chk["detail"]])
		var detail_txt: String = "; ".join(failed_details) if not failed_details.is_empty() else String(eval_res["summary"])
		_set_status("FALHOU", detail_txt, p["warning"], false)
		_show_level_complete_popup(int(eval_res["stars"]), int(eval_res["score"]), false)


func _commit_layers_spin_if_editing() -> void:
	if _layers_spin == null:
		return
	var line: LineEdit = _layers_spin.get_line_edit()
	if line != null and line.has_focus():
		var prev_sync: bool = _syncing_terrain_ui
		_syncing_terrain_ui = true
		_layers_spin.apply()
		_syncing_terrain_ui = prev_sync


func _on_terrain_preset_selected(index: int) -> void:
	if _syncing_terrain_ui or not _is_creative_mode or index < 0 or index >= _terrain_presets.size():
		return
	_commit_layers_spin_if_editing()
	var seed_val: int = _parse_seed_input(_seed_input.text) if _seed_input else world.current_seed
	_generate_creative_terrain(index, seed_val)


func _on_layers_changed(new_value: float) -> void:
	if _syncing_terrain_ui or not _is_creative_mode or world == null:
		return
	world.bg_layer_count = clampi(int(round(new_value)), 1, VoxelWorld.MAX_BG_LAYER_COUNT)
	var seed_val: int = _parse_seed_input(_seed_input.text) if _seed_input else world.current_seed
	_generate_creative_terrain(_active_terrain_preset_idx, seed_val)


func _on_seed_submitted(_new_text: String) -> void:
	_on_apply_seed_pressed()


func _on_apply_seed_pressed() -> void:
	if not _is_creative_mode:
		return
	_commit_layers_spin_if_editing()
	var seed_val: int = _parse_seed_input(_seed_input.text) if _seed_input else world.current_seed
	_generate_creative_terrain(_active_terrain_preset_idx, seed_val)


func _on_random_seed_pressed() -> void:
	if not _is_creative_mode:
		return
	_commit_layers_spin_if_editing()
	var new_seed: int = randi_range(1, 999999)
	_generate_creative_terrain(_active_terrain_preset_idx, new_seed)


func _parse_seed_input(raw_text: String) -> int:
	var trimmed: String = raw_text.strip_edges()
	if trimmed.is_empty():
		return world.current_seed if world else 1337
	if trimmed.is_valid_int():
		var parsed: int = absi(trimmed.to_int())
		return parsed if parsed > 0 else 1
	return (absi(trimmed.hash()) % 999999) + 1


func _generate_creative_terrain(preset_idx: int, seed_value: int) -> void:
	if world == null or miner == null or _terrain_presets.is_empty():
		return
	var safe_idx: int = clampi(preset_idx, 0, _terrain_presets.size() - 1)
	_active_terrain_preset_idx = safe_idx
	var preset: TerrainConfig = _terrain_presets[safe_idx]

	_run_session_id += 1
	if interpreter:
		interpreter.stop()
	_is_running = false
	_has_error_state = false
	_clear_code_highlights()
	if _run_btn:
		_run_btn.text = "▶ Run"
		_style_button(_run_btn, true, false)
	_apply_code_edit_styles()

	if _layers_spin:
		world.bg_layer_count = clampi(int(round(_layers_spin.value)), 1, VoxelWorld.MAX_BG_LAYER_COUNT)

	var spawn: Vector2i = world.generate_procedural_world(preset, seed_value)
	miner.reset_state(spawn)
	if camera:
		camera.center_on(spawn, true)
	_syncing_terrain_ui = true
	if _seed_input:
		_seed_input.text = str(world.current_seed)
	if _terrain_preset_select and _terrain_preset_select.selected != safe_idx:
		_terrain_preset_select.select(safe_idx)
	if _layers_spin and int(round(_layers_spin.value)) != world.bg_layer_count:
		_layers_spin.value = float(world.bg_layer_count)
	_syncing_terrain_ui = false
	if _ore_tuner_panel and _ore_tuner_panel.visible:
		if preset.ore_rules.is_empty():
			preset.ore_rules = preset.get_effective_ore_rules()
		if preset.cave_config == null:
			preset.cave_config = preset.get_effective_cave_config()
		_ore_tuner_panel.bind_config(preset, preset.ore_rules, preset.cave_config)
		_ore_tuner_panel.update_stats(world.last_ore_counts, world.last_vein_counts, world.last_cave_stats, world.get_chunk_telemetry())
	_prev_inventory = {}
	_update_miner_info()
	_set_status("READY", "Terreno gerado: %s (Seed %d • %d camadas)." % [preset.display_name, world.current_seed, world.bg_layer_count], _get_palette()["text_primary"], false)


func _on_toggle_ore_tuner() -> void:
	if not _is_creative_mode or _ore_tuner_panel == null or world == null:
		return
	_ore_tuner_panel.visible = not _ore_tuner_panel.visible
	if _ore_tuner_panel.visible:
		var cfg: TerrainConfig = world.active_terrain_config
		if cfg == null and not _terrain_presets.is_empty():
			cfg = _terrain_presets[_active_terrain_preset_idx]
		if cfg != null:
			if cfg.ore_rules.is_empty():
				cfg.ore_rules = cfg.get_effective_ore_rules()
			if cfg.cave_config == null:
				cfg.cave_config = cfg.get_effective_cave_config()
			_ore_tuner_panel.bind_config(cfg, cfg.ore_rules, cfg.cave_config)
		_ore_tuner_panel.update_stats(world.last_ore_counts, world.last_vein_counts, world.last_cave_stats, world.get_chunk_telemetry())


func _on_ore_tuner_modified() -> void:
	if not _is_creative_mode or world == null:
		return
	world.regenerate_ores_only()
	if _ore_tuner_panel != null:
		_ore_tuner_panel.update_stats(world.last_ore_counts, world.last_vein_counts, world.last_cave_stats, world.get_chunk_telemetry())


func _on_caves_tuner_modified() -> void:
	if not _is_creative_mode or world == null:
		return
	world.reset_world()
	if miner != null:
		miner.reset_state(world.get_spawn_pos())
	if camera != null and world.is_procedural_world:
		camera.center_on(world.get_spawn_pos(), true)
	if _ore_tuner_panel != null:
		_ore_tuner_panel.update_stats(world.last_ore_counts, world.last_vein_counts, world.last_cave_stats, world.get_chunk_telemetry())


func _on_shading_tuner_modified() -> void:
	if not _is_creative_mode or world == null:
		return
	var cfg: TerrainConfig = world.active_terrain_config
	var cave_cfg: CaveConfig = cfg.cave_config if cfg != null else null
	world.apply_cave_shading_from_config(cave_cfg)


func _on_reset_pressed() -> void:
	_run_session_id += 1
	interpreter.stop()
	_is_running = false
	_has_error_state = false
	_clear_code_highlights()
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)
	_apply_code_edit_styles()
	if _current_level != null:
		world.load_level(_current_level)
		miner.reset_state(world.get_spawn_pos(), _current_level.get_initial_inventory_copy())
	else:
		world.reset_world()
		miner.reset_state(world.get_spawn_pos())
	if camera and world.is_procedural_world:
		camera.center_on(world.get_spawn_pos(), true)
	_prev_inventory = {}
	_set_status("READY", "Mapa e Miner restaurados para o estado inicial.", _get_palette()["text_primary"], false)
	_update_miner_info()


func _on_script_output(message: String) -> void:
	_set_status("OUTPUT", message, _get_palette()["accent"], false)


func _on_script_active_lines_changed(context_lines: Array[int], action_line: int) -> void:
	if _code_edit == null:
		return
	var line_count: int = _code_edit.get_line_count()
	_executing_lines.clear()
	for ln: int in context_lines:
		var idx: int = ln - 1
		if idx >= 0 and idx < line_count and not (idx in _executing_lines):
			_executing_lines.append(idx)
	var action_idx: int = action_line - 1
	_primary_executing_line = action_idx if (action_idx >= 0 and action_idx < line_count) else -1
	_error_line = -1
	_refresh_line_highlights()
	if _primary_executing_line >= 0:
		_scroll_code_edit_to_line(_primary_executing_line)


func _on_script_error(message: String, line_number: int) -> void:
	_set_error_line(line_number)
	_set_status("ERROR L%d" % line_number, message, _get_palette()["danger"], true)


func _set_error_line(line_number: int) -> void:
	if _code_edit == null:
		return
	var line_idx: int = line_number - 1
	_executing_lines.clear()
	_primary_executing_line = -1
	if line_idx >= 0 and line_idx < _code_edit.get_line_count():
		_error_line = line_idx
		_scroll_code_edit_to_line(line_idx)
	else:
		_error_line = -1
	_refresh_line_highlights()


func _clear_code_highlights() -> void:
	_executing_lines.clear()
	_primary_executing_line = -1
	_error_line = -1
	_refresh_line_highlights()


func _refresh_line_highlights() -> void:
	if _code_edit == null:
		return
	var line_count: int = _code_edit.get_line_count()
	var p: Dictionary = _get_palette()
	var primary_bg := Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.26 if _is_dark_mode else 0.20)
	var context_bg := Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.12 if _is_dark_mode else 0.10)
	var err_bg := Color(p["danger"].r, p["danger"].g, p["danger"].b, 0.24 if _is_dark_mode else 0.18)

	for i in range(line_count):
		_code_edit.set_line_as_executing(i, i == _primary_executing_line)
		if i == _error_line:
			_code_edit.set_line_background_color(i, err_bg)
		elif i == _primary_executing_line:
			_code_edit.set_line_background_color(i, primary_bg)
		elif i in _executing_lines:
			_code_edit.set_line_background_color(i, context_bg)
		else:
			_code_edit.set_line_background_color(i, Color(0, 0, 0, 0))


func _scroll_code_edit_to_line(line_idx: int) -> void:
	if _code_edit == null:
		return
	var first_vis: int = _code_edit.get_first_visible_line()
	var last_vis: int = _code_edit.get_last_full_visible_line()
	if line_idx < first_vis or line_idx > last_vis:
		_code_edit.scroll_vertical = maxf(0.0, float(line_idx) - 2.0)


func _set_status(badge_txt: String, text: String, col: Color, is_error: bool = false) -> void:
	_has_error_state = is_error
	_apply_code_edit_styles()
	_apply_status_box_style()
	if _status_badge:
		_status_badge.text = badge_txt
		_status_badge.add_theme_color_override("font_color", col)
	if _status_label:
		_status_label.text = text
		_status_label.add_theme_color_override("font_color", _get_palette()["text_primary"])


func _update_miner_info() -> void:
	if miner == null:
		return
	if _pos_badge:
		_pos_badge.text = "X: %d   Y: %d" % [miner.grid_pos.x, miner.grid_pos.y]

	var inv_parts: PackedStringArray = PackedStringArray()
	for k: String in ["stone", "dirt", "wood", "iron", "gold", "diamond"]:
		var count: int = int(miner.inventory.get(k, 0))
		if count > 0:
			inv_parts.append("%s:%d" % [k, count])
	var inv_str: String = ", ".join(inv_parts) if not inv_parts.is_empty() else "vazio"
	if _miner_info_label:
		_miner_info_label.text = "Miner Pos: (%d, %d) | Inv: [%s]" % [miner.grid_pos.x, miner.grid_pos.y, inv_str]

	if _inventory_flow == null:
		return
	for child: Node in _inventory_flow.get_children():
		child.queue_free()

	var p: Dictionary = _get_palette()
	for k: String in ["stone", "dirt", "wood", "iron", "gold", "diamond"]:
		var count: int = int(miner.inventory.get(k, 0))
		var prev_count: int = int(_prev_inventory.get(k, 0))
		var badge_panel := PanelContainer.new()
		var item_col: Color = BLOCK_BADGE_COLORS.get(k, p["border_strong"])
		var badge_tint: Color = item_col.lerp(Color.WHITE, 0.72) if count > 0 else Color.WHITE
		badge_panel.add_theme_stylebox_override("panel", _make_tex_box(GREY_BTN_TEX, 10, 5, 8, true, badge_tint))

		var lbl := Label.new()
		lbl.text = "%s  %d" % [k.to_upper(), count]
		lbl.add_theme_font_override("font", _font_label)
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", p["text_primary"] if count > 0 else p["text_secondary"])
		badge_panel.add_child(lbl)
		_inventory_flow.add_child(badge_panel)

		if count > prev_count:
			badge_panel.pivot_offset = badge_panel.get_combined_minimum_size() * 0.5
			badge_panel.scale = Vector2(1.22, 1.22)
			var tw := badge_panel.create_tween()
			tw.tween_property(badge_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_prev_inventory = miner.inventory.duplicate()


func _hide_hover_feedback() -> void:
	if _hover_cursor:
		_hover_cursor.visible = false
	if _hover_tooltip:
		_hover_tooltip.visible = false


func _change_editor_font_size(delta: int) -> void:
	_editor_font_size = clampi(_editor_font_size + delta, MIN_EDITOR_FONT_SIZE, MAX_EDITOR_FONT_SIZE)
	if _code_edit:
		_code_edit.add_theme_font_size_override("font_size", _editor_font_size)
	if _font_minus_btn:
		_font_minus_btn.disabled = (_editor_font_size <= MIN_EDITOR_FONT_SIZE)
	if _font_plus_btn:
		_font_plus_btn.disabled = (_editor_font_size >= MAX_EDITOR_FONT_SIZE)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _level_complete_popup and _level_complete_popup.visible:
			_close_level_complete_popup()
			get_viewport().set_input_as_handled()
			return
		if _level_select_overlay and _level_select_overlay.visible:
			_close_level_select()
			get_viewport().set_input_as_handled()
			return
		if _options_modal and _options_modal.visible:
			return
		if _pause_menu and not _pause_menu.visible:
			_hide_hover_feedback()
			_pause_menu.open_pause()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		if get_viewport().gui_get_hovered_control() != null:
			_hide_hover_feedback()
	elif event is InputEventKey and event.pressed and event.is_command_or_control_pressed():
		var k: Key = event.keycode
		if k == KEY_PLUS or k == KEY_EQUAL or k == KEY_KP_ADD:
			_change_editor_font_size(2)
			get_viewport().set_input_as_handled()
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			_change_editor_font_size(-2)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		if _is_creative_mode:
			_on_toggle_ore_tuner()
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _level_select_overlay and _level_select_overlay.visible:
		_hide_hover_feedback()
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_close_level_select()
			get_viewport().set_input_as_handled()
		return

	if camera == null or world == null:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if get_viewport().gui_get_hovered_control() != null:
			_hide_hover_feedback()
		else:
			_hovered_grid = camera.screen_to_grid(mm.position)
			if world.is_pos_in_bounds(_hovered_grid):
				var in_editable_bounds: bool = world.is_pos_editable(_hovered_grid)
				_hover_cursor.visible = _is_creative_mode and in_editable_bounds
				_hover_cursor.position = world.grid_to_world(_hovered_grid, 0.0)
				_update_hover_tooltip(_hovered_grid, mm.position)
			else:
				_hide_hover_feedback()

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if focus_owner:
				focus_owner.release_focus()

			if _is_creative_mode:
				var click_grid: Vector2i = camera.screen_to_grid(mb.position)
				if world.is_pos_editable(click_grid):
					if not miner.occupies_cell(click_grid):
						var existing: String = world.get_block(click_grid)
						if existing == "air":
							world.set_block(click_grid, _selected_brush_block)
						elif existing != "bedrock":
							world.set_block(click_grid, "air")
							world.spawn_break_particles(click_grid, existing)
							if not _is_running:
								miner.apply_gravity()
						_update_miner_info()
						_update_hover_tooltip(click_grid, mb.position)
		elif _is_creative_mode and mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
			var pick_grid: Vector2i = camera.screen_to_grid(mb.position)
			if world.is_pos_in_bounds(pick_grid):
				var picked_block: String = world.get_block(pick_grid)
				if picked_block != "air" and picked_block != "bedrock":
					_select_brush_block(picked_block)

	camera.handle_world_input(event)


func _select_brush_block(block_type: String) -> void:
	_selected_brush_block = block_type
	if _brush_select:
		for i in range(_brush_select.item_count):
			if _brush_select.get_item_text(i) == block_type:
				_brush_select.select(i)
				break
	_set_status("PICK", "Bloco copiado para o pincel: " + block_type.to_upper(), _get_palette()["accent"], false)


func _update_hover_tooltip(grid_pos: Vector2i, mouse_pos: Vector2) -> void:
	if _hover_tooltip == null or world == null:
		return
	var btype: String = world.get_block(grid_pos)
	var p: Dictionary = _get_palette()
	var swatch_col: Color = VoxelWorld.BLOCK_COLORS.get(btype, p["border_strong"])
	if btype == "air":
		swatch_col = Color("#78A7FF")

	_tooltip_swatch.color = swatch_col
	_tooltip_name.text = btype.to_upper()
	_tooltip_coords.text = "X:%d  Y:%d" % [grid_pos.x, grid_pos.y]
	_hover_tooltip.add_theme_stylebox_override("panel", _make_kenney_panel_box(12, 8, 12))
	_hover_tooltip.visible = true
	_hover_tooltip.reset_size()

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var tt_size: Vector2 = _hover_tooltip.size
	var tx: float = clampf(mouse_pos.x + 16.0, 8.0, maxf(8.0, vp_size.x - tt_size.x - 16.0))
	var ty: float = clampf(mouse_pos.y + 16.0, 8.0, maxf(8.0, vp_size.y - tt_size.y - 16.0))
	_hover_tooltip.position = Vector2(tx, ty)
