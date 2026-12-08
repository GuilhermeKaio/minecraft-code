extends Node3D

const TUTORIAL_SEQUENCE_PATH: String = "res://resources/tutorial/tutorial_sequence.tres"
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
const ICON_LOCKED: Texture2D = preload("res://assets/ui/icons/icon_locked.png")
const ICON_UNLOCKED: Texture2D = preload("res://assets/ui/icons/icon_unlocked.png")
const ICON_CHECK: Texture2D = preload("res://assets/ui/icons/icon_check.png")
const ICON_PLAY: Texture2D = preload("res://assets/ui/icons/icon_play.png")
const ICON_LOCK_CLOSED: Texture2D = preload("res://assets/ui/icons/icon_lock_closed.png")
const ICON_CHEVRON_UP: Texture2D = preload("res://assets/ui/icons/icon_chevron_up.png")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://assets/ui/icons/icon_chevron_down.png")
const CHAPTER_CARD_SCENE: PackedScene = preload("res://scenes/ui/tutorial_chapter_card.tscn")

@export var tutorial_sequence: TutorialSequence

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
var _camera_icon: TextureRect
var _lock_miner_btn: Button
var _zoom_btns: Array[Button] = []
var _active_zoom_idx: int = -1
const ZOOM_PRESET_VALUES: Array[float] = [14.0, 24.0, 56.0]

var _speed_btns: Array[Button] = []
var _active_speed_idx: int = 1
const SPEED_PRESET_VALUES: Array[float] = [0.5, 1.0, 2.0, 5.0, 10.0]
const SPEED_PRESET_LABELS: Array[String] = ["0.5X", "1X", "2X", "5X", "10X"]
var _body_container: VBoxContainer
var _toggle_btn: Button
var _preset_select: OptionButton
var _code_lang_btn: Button
var _tutorial_panel: TutorialTaskPanel
var _world_markers: TutorialWorldMarkers
var _chapter_modal_overlay: Control
var _chapter_modal_backdrop: ColorRect
var _chapter_modal_panel: PanelContainer
var _chapter_modal_title_icon: TextureRect
var _chapter_modal_title: Label
var _chapter_modal_subtitle: Label
var _chapter_modal_progress: Label
var _chapter_modal_reset_btn: Button
var _chapter_modal_close_btn: Button
var _chapter_modal_grid: GridContainer
var _reset_confirm_armed: bool = false
var _chapter_complete_popup: Control
var _chapter_complete_wrapper: Control
var _chapter_complete_seal: PanelContainer
var _chapter_complete_seal_label: Label
var _chapter_complete_header: Label
var _chapter_complete_title: Label
var _chapter_complete_summary_box: PanelContainer
var _chapter_complete_summary: Label
var _chapter_complete_replay_btn: Button
var _chapter_complete_next_btn: Button
var _chapter_complete_tween: Tween
var _pause_menu: PauseMenu
var _options_modal: OptionsModal
var _code_edit: MiniScriptCodeEdit
var _function_tooltip: FunctionTooltip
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
var _coords_panel: PanelContainer
var _coords_x_label: Label
var _coords_x_value: Label
var _coords_y_label: Label
var _coords_y_value: Label
var _inventory_btn: Button
var _inventory_popup: InventoryPopup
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
var _hover_tooltip: PanelContainer
var _tooltip_swatch: ColorRect
var _tooltip_name: Label
var _tooltip_coords: Label

var _is_running: bool = false
var _is_creative_mode: bool = false
var _code_language: int = MiniScriptLanguage.CodeLanguage.PT
var _last_auto_loaded_code: String = ""
var _active_creative_preset_idx: int = 0
var _is_collapsed: bool = false
var _is_dark_mode: bool = false
var _has_error_state: bool = false
var _run_session_id: int = 0
var _executing_lines: Array[int] = [] # 0-based line indices in CodeEdit
var _primary_executing_line: int = -1 # 0-based line index of current animated action
var _error_line: int = -1             # 0-based line index in CodeEdit
var _prev_inventory: Dictionary = {}
var _tutorial_sequence: TutorialSequence
var _progress_store: TutorialProgressStore
var _current_chapter_idx: int = 0
var _current_task_idx: int = 0
var _task_checkpoints: Dictionary = {}
var _task_start_context: Dictionary = {}
var _task_attempt_dirty: bool = false
var _current_task_passed: bool = false
var _completed_mid_run: bool = false
var _terrain_presets: Array[TerrainConfig] = []
var _active_terrain_preset_idx: int = 0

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

const PRESET_SCRIPTS: Array[Dictionary] = [
	{
		"title": "Minerar para Baixo",
		"code": """while(true):
	var bloco_direita = inspect_right()
	if bloco_direita not in ["grass", "stone", "cobblestone", "obsidian", "dirt", "air", "bedrock", "water", "lava"]:
		print("Encontrou a direita:", bloco_direita)
		mine_right()
	var bloco_esquerda = inspect_left()
	if bloco_esquerda not in ["grass", "stone", "cobblestone", "obsidian", "dirt", "air", "bedrock", "water", "lava"]:
		print("Encontrou a esquerda:", bloco_esquerda)
		mine_left()
	baixo = inspect_down()
	print("Bloco abaixo:", baixo)
	if baixo != "bedrock" and baixo != "lava":
		mine_down()
	else:
		break
""",
		"code_pt": """enquanto(verdadeiro):
	var bloco_direita = inspecionar_direita()
	se bloco_direita nao em ["grama", "pedra", "pedregulho", "obsidiana", "terra", "ar", "bedrock", "agua", "lava"]:
		imprimir("Encontrou a direita:", bloco_direita)
		minerar_direita()
	var bloco_esquerda = inspecionar_esquerda()
	se bloco_esquerda nao em ["grama", "pedra", "pedregulho", "obsidiana", "terra", "ar", "bedrock", "agua", "lava"]:
		imprimir("Encontrou a esquerda:", bloco_esquerda)
		minerar_esquerda()
	baixo = inspecionar_baixo()
	imprimir("Bloco abaixo:", baixo)
	se baixo != "bedrock" e baixo != "lava":
		minerar_baixo()
	senao:
		parar
"""
	},
	{
		"title": "Minerar padrão",
		"code": """unwanted_ores = ["grass", "stone", "cobblestone", "obsidian", "dirt", "air", "bedrock", "water", "lava"]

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
	if baixo != "bedrock" and baixo != "lava":
		mine_down()
		mine_ores()
		if inspect_right() not in ["air", "bedrock", "water", "lava"]:
			mine_right()
		if inspect_right() in ["air", "water"]:
			move_right()
		mine_ores()
	else:
		break
""",
		"code_pt": """unwanted_ores = ["grama", "pedra", "pedregulho", "obsidiana", "terra", "ar", "bedrock", "agua", "lava"]

funcao minerar_minerios():
	bloco_esq = inspecionar_esquerda()
	se bloco_esq nao em unwanted_ores:
		minerar_esquerda()
	bloco_dir = inspecionar_direita()
	se bloco_dir nao em unwanted_ores:
		minerar_direita()
	bloco_cima = inspecionar_cima()
	se bloco_cima nao em unwanted_ores:
		minerar_cima()
	bloco_baixo = inspecionar_baixo()
	se bloco_baixo nao em unwanted_ores:
		minerar_baixo()
		minerar_minerios()

enquanto(verdadeiro):
	baixo = inspecionar_baixo()
	se baixo != "bedrock" e baixo != "lava":
		minerar_baixo()
		minerar_minerios()
		se inspecionar_direita() nao em ["ar", "bedrock", "agua", "lava"]:
			minerar_direita()
		se inspecionar_direita() em ["ar", "agua"]:
			mover_direita()
		minerar_minerios()
	senao:
		parar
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
""",
		"code_pt": """# Sobe até a superfície cavando o teto e fazendo pilar abaixo dos pés
funcao voltar_superficie(altura_base):
	enquanto obter_pos().y < altura_base ou (obter_pos().y < 36 e inspecionar_cima() != "ar"):
		se inspecionar_cima() != "ar":
			se inspecionar_cima() == "bedrock":
				imprimir("Atingiu bedrock acima!")
				parar
			minerar_cima()
		se nao colocar_baixo("qualquer"):
			imprimir("Sem blocos no inventário ou teto bloqueado!")
			parar

voltar_superficie(29)
imprimir("Chegou na superfície em:", obter_pos())
"""
	},
	{
		"title": "Andar para Sempre",
		"code": """# Anda infinitamente para a direita para testar a geracao de chunks
while(true):
	if move_right():
		continue
	if inspect_right() in ["wood"]:
		mine_right()
		move_right()
		continue
	if inspect_up() not in ["air", "bedrock"]:
		mine_up()
	if place_down("any"):
		continue
	if inspect_right() not in ["air", "bedrock"]:
		mine_right()
	elif inspect_down() not in ["air", "bedrock"]:
		mine_down()
""",
		"code_pt": """# Anda infinitamente para a direita para testar a geração de chunks
enquanto(verdadeiro):
	se mover_direita():
		continuar
	se inspecionar_direita() em ["madeira"]:
		minerar_direita()
		mover_direita()
		continuar
	se inspecionar_cima() nao em ["ar", "bedrock"]:
		minerar_cima()
	se colocar_baixo("qualquer"):
		continuar
	se inspecionar_direita() nao em ["ar", "bedrock"]:
		minerar_direita()
	senao se inspecionar_baixo() nao em ["ar", "bedrock"]:
		minerar_baixo()
"""
	}
]


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	var session := get_node_or_null("/root/GameSession")
	_is_creative_mode = session != null and session.is_creative_mode()
	_code_language = int(session.code_language) if session != null else MiniScriptLanguage.CodeLanguage.PT
	_setup_typography()
	_setup_environment()
	_setup_world_and_miner()
	_setup_hover_cursor()
	_setup_tutorial()
	_setup_terrain_presets()
	_setup_ui()
	_apply_theme()
	if session != null:
		session.graphics_settings_changed.connect(_apply_graphics_settings)
		session.code_language_changed.connect(_on_code_language_changed)
	_apply_graphics_settings(false)

	interpreter = MiniScriptInterpreter.new()
	interpreter.code_language = _code_language
	interpreter.output_printed.connect(_on_script_output)
	interpreter.active_lines_changed.connect(_on_script_active_lines_changed)
	interpreter.action_completed.connect(_on_interpreter_action_completed)
	interpreter.runtime_error.connect(_on_script_error)

	if _is_creative_mode:
		var initial_seed: int = _terrain_presets[0].default_seed if not _terrain_presets.is_empty() else 1337
		_generate_creative_terrain(0, initial_seed)
		_load_preset(0)
	else:
		var resume_loc: Dictionary = _progress_store.get_resume_location(_tutorial_sequence)
		_start_chapter(int(resume_loc.get("chapter_idx", 0)), int(resume_loc.get("task_idx", 0)))
	_update_miner_info()


func _setup_tutorial() -> void:
	_progress_store = TutorialProgressStore.new()
	if tutorial_sequence != null:
		_tutorial_sequence = tutorial_sequence
	elif ResourceLoader.exists(TUTORIAL_SEQUENCE_PATH):
		_tutorial_sequence = load(TUTORIAL_SEQUENCE_PATH) as TutorialSequence
	if _tutorial_sequence == null:
		_tutorial_sequence = TutorialSequence.new()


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
	world.fluid_speed_multiplier = SPEED_PRESET_VALUES[_active_speed_idx]
	add_child(world)
	world.origin_shifted.connect(_on_world_origin_shifted)
	world.chunks_changed.connect(_on_world_chunks_changed)
	world.world_changed.connect(_on_world_changed)

	miner = MinerAgent.new()
	miner.name = "MinerAgent"
	miner.world = world
	add_child(miner)
	miner.state_changed.connect(_update_miner_info)
	miner.hazard_hit.connect(_on_miner_hazard_hit)

	_world_markers = TutorialWorldMarkers.new()
	_world_markers.name = "TutorialWorldMarkers"
	_world_markers.world = world
	add_child(_world_markers)

	if camera:
		camera.world = world
		camera.follow_target = miner
		camera.lock_changed.connect(_on_camera_lock_changed)
		camera.manual_zoom_changed.connect(_on_camera_manual_zoom)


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
	if _world_markers:
		_world_markers.apply_origin_shift(delta_x)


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
			_start_chapter(_current_chapter_idx, _current_task_idx)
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

	_preset_select = header_row.get_node("PresetSelect") as OptionButton
	_preset_select.add_theme_icon_override("arrow", ImageTexture.new())
	_preset_select.item_selected.connect(_on_preset_selected)
	_attach_tactile_feedback(_preset_select)

	_code_lang_btn = header_row.get_node_or_null("CodeLangButton") as Button
	if _code_lang_btn:
		_code_lang_btn.text = MiniScriptLanguage.get_language_short_label(_code_language)
		_code_lang_btn.pressed.connect(_on_toggle_code_language_pressed)
		_attach_tactile_feedback(_code_lang_btn)

	_toggle_btn = header_row.get_node("ToggleButton") as Button
	_toggle_btn.pressed.connect(_on_toggle_collapse)
	_attach_tactile_feedback(_toggle_btn)

	_body_container = _floating_panel.get_node("RootVBox/BodyContainer") as VBoxContainer

	_code_edit = _body_container.get_node("CodeEditContainer/CodeEdit") as MiniScriptCodeEdit
	_code_edit.set_code_language(_code_language)
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_code_edit.add_theme_font_size_override("font_size", _editor_font_size)
	_code_edit.doc_symbol_hovered.connect(_on_code_symbol_hovered)
	_code_edit.doc_symbol_hover_ended.connect(_on_code_symbol_hover_ended)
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

	var speed_row := _floating_panel.get_node("RootVBox/SpeedRow") as HBoxContainer
	_run_btn = speed_row.get_node("RunButton") as Button
	_run_btn.pressed.connect(_on_run_pressed)
	_attach_tactile_feedback(_run_btn)

	_speed_btns.clear()
	for i in range(SPEED_PRESET_LABELS.size()):
		var sbtn := speed_row.get_node("SpeedBtn%d" % i) as Button
		var speed_idx: int = i
		sbtn.pressed.connect(func() -> void:
			_on_speed_preset_pressed(speed_idx)
		)
		_attach_tactile_feedback(sbtn)
		_speed_btns.append(sbtn)

	_status_panel = _body_container.get_node("StatusPanel") as PanelContainer
	_status_badge = _status_panel.get_node("StatusRow/StatusBadge") as Label
	_status_label = _status_panel.get_node("StatusRow/StatusLabel") as Label

	_miner_info_label = _body_container.get_node("MinerInfoLabel") as Label

	_coords_panel = _ui_root.get_node("CoordinatesPanel") as PanelContainer
	_coords_x_label = _coords_panel.get_node("HBoxContainer/XGroup/XLabel") as Label
	_coords_x_value = _coords_panel.get_node("HBoxContainer/XGroup/XValue") as Label
	_coords_y_label = _coords_panel.get_node("HBoxContainer/YGroup/YLabel") as Label
	_coords_y_value = _coords_panel.get_node("HBoxContainer/YGroup/YValue") as Label

	# 2. Top-Right Sandbox World Toolbar (instanced from res://scenes/ui/sandbox_toolbar.tscn)
	_sandbox_panel = _ui_root.get_node("SandboxToolbar") as PanelContainer
	var brush_lbl := _sandbox_panel.get_node("VBoxContainer/TopRow/BrushLabel") as Label
	_brush_select = _sandbox_panel.get_node("VBoxContainer/TopRow/BrushSelect") as OptionButton
	_brush_select.clear()
	for bt: String in ["stone", "cobblestone", "dirt", "grass", "wood", "leaves", "obsidian", "iron", "gold", "diamond", "water", "lava"]:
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
	_camera_panel = _ui_root.get_node("BottomLeftBar/CameraToolbar") as PanelContainer
	_camera_icon = _camera_panel.get_node_or_null("HBoxContainer/CameraIcon") as TextureRect
	_lock_miner_btn = _camera_panel.get_node("HBoxContainer/LockMinerBtn") as Button
	_lock_miner_btn.pressed.connect(_on_toggle_lock_miner)
	_attach_tactile_feedback(_lock_miner_btn)

	_zoom_btns.clear()
	for i in range(ZOOM_PRESET_VALUES.size()):
		var zbtn := _camera_panel.get_node("HBoxContainer/ZoomBtn%d" % i) as Button
		var preset_idx: int = i
		zbtn.pressed.connect(func() -> void:
			_on_zoom_preset_pressed(preset_idx)
		)
		_attach_tactile_feedback(zbtn)
		_zoom_btns.append(zbtn)

	_inventory_btn = _camera_panel.get_node("HBoxContainer/InventoryBtn") as Button
	_inventory_btn.pressed.connect(_on_toggle_inventory_popup)
	_attach_tactile_feedback(_inventory_btn)

	_inventory_popup = _ui_root.get_node_or_null("BottomLeftBar/InventoryPopup") as InventoryPopup

	# 4. Block Hover Tooltip (instanced from res://scenes/ui/block_hover_tooltip.tscn)
	_hover_tooltip = _ui_root.get_node("BlockHoverTooltip") as PanelContainer
	_tooltip_swatch = _hover_tooltip.get_node("HBoxContainer/Swatch") as ColorRect
	_tooltip_name = _hover_tooltip.get_node("HBoxContainer/BlockName") as Label
	_tooltip_coords = _hover_tooltip.get_node("HBoxContainer/CoordsLabel") as Label

	# 5. Tutorial Task Panel (top-right in Tutorial mode)
	_tutorial_panel = _ui_root.get_node_or_null("TutorialTaskPanel") as TutorialTaskPanel
	if _tutorial_panel:
		_tutorial_panel.set_code_language(_code_language)
		_tutorial_panel.next_task_requested.connect(_on_next_task_requested)
		_tutorial_panel.reset_task_requested.connect(_on_reset_task_requested)
		_tutorial_panel.restore_code_requested.connect(_on_restore_code_requested)
		_tutorial_panel.chapters_requested.connect(_open_chapter_modal)
		_tutorial_panel.symbol_hovered.connect(_on_code_symbol_hovered)
		_tutorial_panel.symbol_hover_ended.connect(_on_code_symbol_hover_ended)

	_function_tooltip = _ui_root.get_node_or_null("FunctionTooltip") as FunctionTooltip

	# 6. Tutorial Chapter Selection Modal (instanced from res://scenes/ui/tutorial_chapter_modal.tscn)
	_chapter_modal_overlay = _ui_root.get_node("TutorialChapterModal") as Control
	_chapter_modal_backdrop = _chapter_modal_overlay.get_node("Backdrop") as ColorRect
	_chapter_modal_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_chapter_modal()
	)
	_chapter_modal_panel = _chapter_modal_overlay.get_node("CenterContainer/ModalPanel") as PanelContainer
	_chapter_modal_title_icon = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/TitleVBox/TitleRow/TitleIcon") as TextureRect
	_chapter_modal_title = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/TitleVBox/TitleRow/TitleLabel") as Label
	_chapter_modal_subtitle = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/TitleVBox/SubtitleLabel") as Label
	_chapter_modal_progress = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/ProgressLabel") as Label
	_chapter_modal_reset_btn = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/ResetProgressButton") as Button
	_chapter_modal_reset_btn.pressed.connect(_on_reset_progress_pressed)
	_attach_tactile_feedback(_chapter_modal_reset_btn)
	_chapter_modal_close_btn = _chapter_modal_panel.get_node("ModalVBox/HeaderRow/CloseButton") as Button
	_chapter_modal_close_btn.pressed.connect(_close_chapter_modal)
	_attach_tactile_feedback(_chapter_modal_close_btn)
	_chapter_modal_grid = _chapter_modal_panel.get_node("ModalVBox/ChapterGrid") as GridContainer

	# 7. Chapter Complete Popup (instanced from res://scenes/ui/chapter_complete_popup.tscn)
	_setup_chapter_complete_popup()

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

	_section_labels = [brush_lbl, terrain_preset_lbl, layers_lbl, seed_lbl, _coords_x_label, _coords_y_label]
	_configure_mode_ui()


func _configure_mode_ui() -> void:
	if _preset_select == null:
		return
	_preset_select.clear()
	if _is_creative_mode:
		if _sandbox_panel:
			_sandbox_panel.visible = true
		if _tutorial_panel:
			_tutorial_panel.visible = false
		_preset_select.tooltip_text = "Selecionar exemplo de código"
		_preset_select.add_item("Livre (em branco)")
		for preset: Dictionary in PRESET_SCRIPTS:
			_preset_select.add_item(String(preset.get("title", "Exemplo")))
		if _pause_menu:
			_pause_menu.set_restart_button_text("Reiniciar mundo")
		if _world_markers:
			_world_markers.clear_markers()
	else:
		if _sandbox_panel:
			_sandbox_panel.visible = false
		if _tutorial_panel:
			_tutorial_panel.visible = true
		_preset_select.tooltip_text = "Selecionar etapa da fase atual"
		if _pause_menu:
			_pause_menu.set_restart_button_text("Reiniciar capítulo")


func _on_return_to_menu_pressed() -> void:
	if _is_transitioning():
		return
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
		var tm := _get_transition_manager()
		if tm != null:
			tm.change_scene("res://scenes/main_menu.tscn")
		else:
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

	var is_icon_only: bool = btn.icon != null and btn.text.is_empty()
	var pad_h: int = 4 if is_icon_only else 12
	var pad_top: int = 3 if is_icon_only else 8
	var pad_bottom: int = 7 if is_icon_only else 12
	var pad_pressed_top: int = 5 if is_icon_only else 10
	var pad_pressed_bottom: int = 5 if is_icon_only else 10
	var pad_disabled_top: int = 4 if is_icon_only else 8
	var pad_disabled_bottom: int = 6 if is_icon_only else 10

	var normal_box := _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_normal)
	var hover_box := _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_hover)
	var pressed_box := _make_tex_box(tex_pressed, pad_h, pad_pressed_top, pad_pressed_bottom, false, tint_pressed)
	var focus_box := _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_hover)
	var disabled_box := _make_tex_box(GREY_LINE_TEX, pad_h, pad_disabled_top, pad_disabled_bottom, false, Color(0.90, 0.90, 0.90, 0.85))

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

	btn.add_theme_color_override("icon_normal_color", txt_col)
	btn.add_theme_color_override("icon_hover_color", txt_col)
	btn.add_theme_color_override("icon_pressed_color", txt_col)
	btn.add_theme_color_override("icon_focus_color", txt_col)
	btn.add_theme_color_override("icon_disabled_color", p["text_secondary"])


func _apply_theme() -> void:
	if _ui_root:
		_ui_root.theme = LIGHT_THEME
	var p: Dictionary = _get_palette()

	if _tooltip_name:
		_tooltip_name.add_theme_color_override("font_color", p["text_primary"])
	if _tooltip_coords:
		_tooltip_coords.add_theme_color_override("font_color", p["text_secondary"])
	if _function_tooltip:
		var ft_panel_box := _make_kenney_panel_box(14, 12, 16)
		var ft_example_box := _make_box(p["surface_bg"], p["border"], 1, 6, 10, 6)
		_function_tooltip.apply_theme_styles(p, ft_panel_box, ft_example_box, _font_mono, _font_label)

	if _coords_panel:
		_coords_panel.add_theme_stylebox_override("panel", _make_kenney_panel_box(16, 12, 16))
	if _coords_x_label and _font_label:
		_coords_x_label.add_theme_font_override("font", _font_label)
	if _coords_y_label and _font_label:
		_coords_y_label.add_theme_font_override("font", _font_label)
	if _coords_x_value:
		if _font_mono:
			_coords_x_value.add_theme_font_override("font", _font_mono)
		_coords_x_value.add_theme_color_override("font_color", p["accent"])
	if _coords_y_value:
		if _font_mono:
			_coords_y_value.add_theme_font_override("font", _font_mono)
		_coords_y_value.add_theme_color_override("font_color", p["accent"])
	_hint_label.add_theme_color_override("font_color", p["text_secondary"])

	for lbl: Label in _section_labels:
		lbl.add_theme_color_override("font_color", p["text_secondary"])

	_update_collapse_button_visual()
	_style_button(_preset_select, false, false)
	if _code_lang_btn:
		_style_button(_code_lang_btn, false, false)
	if _tutorial_panel:
		var tpanel_box := _make_kenney_panel_box(16, 14, 18)
		var tcard_box := _make_tex_box(GREY_LINE_TEX, 10, 8, 8, false, Color.WHITE)
		_tutorial_panel.apply_theme_styles(p, tpanel_box, Callable(self, "_style_button"), tcard_box)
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
	if _camera_icon:
		_camera_icon.self_modulate = p["text_primary"]
	if _lock_miner_btn and camera:
		_on_camera_lock_changed(camera.is_locked_on_target)
	_update_zoom_buttons_style()
	if _inventory_btn:
		_style_button(_inventory_btn, _inventory_popup != null and _inventory_popup.visible, false)
	if _inventory_popup:
		var inv_panel_box := _make_kenney_panel_box(12, 10, 14)
		var inv_slot_box := _make_tex_box(GREY_LINE_TEX, 3, 3, 3, false, Color(0.95, 0.97, 0.98, 1.0))
		_inventory_popup.apply_theme_styles(p, inv_panel_box, inv_slot_box, _font_heading, _font_label)
	_update_speed_buttons_style()

	_apply_code_edit_styles()
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_apply_status_box_style()
	_style_chapter_modal_ui()
	_update_miner_info()


func _open_chapter_modal() -> void:
	if _chapter_modal_overlay == null:
		return
	_on_code_symbol_hover_ended()
	_reset_confirm_armed = false
	if _chapter_modal_reset_btn:
		_chapter_modal_reset_btn.text = "RESETAR PROGRESSO"
	_rebuild_chapter_modal_cards()
	_style_chapter_modal_ui()
	_chapter_modal_overlay.visible = true


func _close_chapter_modal() -> void:
	_reset_confirm_armed = false
	if _chapter_modal_overlay:
		_chapter_modal_overlay.visible = false


func _on_reset_progress_pressed() -> void:
	if not _reset_confirm_armed:
		_reset_confirm_armed = true
		if _chapter_modal_reset_btn:
			_chapter_modal_reset_btn.text = "CONFIRMAR RESET?"
			_style_button(_chapter_modal_reset_btn, false, true)
		return
	_reset_confirm_armed = false
	if _progress_store:
		_progress_store.reset_progress()
	if _chapter_modal_reset_btn:
		_chapter_modal_reset_btn.text = "RESETAR PROGRESSO"
		_style_button(_chapter_modal_reset_btn, false, false)
	_start_chapter(0, 0)
	_rebuild_chapter_modal_cards()
	_style_chapter_modal_ui()


func _setup_chapter_complete_popup() -> void:
	_chapter_complete_popup = _ui_root.get_node_or_null("ChapterCompletePopup") as Control
	if _chapter_complete_popup == null:
		return
	var backdrop := _chapter_complete_popup.get_node("Backdrop") as ColorRect
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_close_chapter_complete_popup()
	)
	_chapter_complete_wrapper = _chapter_complete_popup.get_node("CenterContainer/PopupWrapper") as Control
	var card := _chapter_complete_wrapper.get_node("CardPanel") as PanelContainer
	card.add_theme_stylebox_override("panel", _make_kenney_panel_box(24, 22, 26))

	_chapter_complete_seal = card.get_node("CardVBox/SealCenter/SealBadge") as PanelContainer
	_chapter_complete_seal_label = _chapter_complete_seal.get_node("SealLabel") as Label
	_chapter_complete_header = card.get_node("CardVBox/HeaderLabel") as Label
	_chapter_complete_title = card.get_node("CardVBox/ChapterTitleLabel") as Label
	_chapter_complete_summary_box = card.get_node("CardVBox/SummaryBox") as PanelContainer
	_chapter_complete_summary = _chapter_complete_summary_box.get_node("SummaryLabel") as Label

	var p: Dictionary = _get_palette()
	_chapter_complete_seal.add_theme_stylebox_override("panel", _make_tex_box(GREEN_BTN_TEX, 8, 6, 10, true, Color.WHITE))
	_chapter_complete_seal_label.add_theme_color_override("font_color", Color.WHITE)
	_chapter_complete_header.add_theme_color_override("font_color", p["text_primary"])
	_chapter_complete_title.add_theme_color_override("font_color", p["accent"])
	_chapter_complete_summary_box.add_theme_stylebox_override("panel", _make_tex_box(GREY_LINE_TEX, 16, 12, 12, false, Color.WHITE))
	_chapter_complete_summary.add_theme_color_override("font_color", p["text_secondary"])

	_chapter_complete_replay_btn = card.get_node("CardVBox/ButtonsRow/ReplayButton") as Button
	_style_button(_chapter_complete_replay_btn, false, false)
	_chapter_complete_replay_btn.pressed.connect(func() -> void:
		_close_chapter_complete_popup()
		_transition_to_chapter(_current_chapter_idx, 0)
	)
	_attach_tactile_feedback(_chapter_complete_replay_btn)

	_chapter_complete_next_btn = card.get_node("CardVBox/ButtonsRow/NextChapterButton") as Button
	_style_button(_chapter_complete_next_btn, true, false)
	_chapter_complete_next_btn.pressed.connect(_on_chapter_complete_next_pressed)
	_attach_tactile_feedback(_chapter_complete_next_btn)


func _show_chapter_complete_popup(chapter: TutorialChapter, chapter_idx: int) -> void:
	if _chapter_complete_popup == null or chapter == null:
		return
	_on_code_symbol_hover_ended()
	if _chapter_complete_tween and _chapter_complete_tween.is_valid():
		_chapter_complete_tween.kill()

	var has_next_chapter: bool = (chapter_idx + 1 < _tutorial_sequence.get_chapter_count())
	_chapter_complete_header.text = "CAPÍTULO CONCLUÍDO!" if has_next_chapter else "TUTORIAL CONCLUÍDO!"
	_chapter_complete_title.text = chapter.title
	if has_next_chapter:
		_chapter_complete_summary.text = "Todas as %d tarefas deste capítulo foram concluídas. O próximo capítulo foi desbloqueado!" % chapter.get_task_count()
		_chapter_complete_next_btn.text = "PRÓXIMO CAPÍTULO →"
	else:
		_chapter_complete_summary.text = "Parabéns! Você concluiu todas as %d etapas da Trilha MineCode e está pronto para explorar livremente!" % _tutorial_sequence.get_total_task_count()
		_chapter_complete_next_btn.text = "VER TRILHA"

	_chapter_complete_popup.visible = true
	_chapter_complete_wrapper.pivot_offset = _chapter_complete_wrapper.custom_minimum_size * 0.5
	_chapter_complete_wrapper.scale = Vector2(0.86, 0.86)
	_chapter_complete_tween = _chapter_complete_wrapper.create_tween()
	_chapter_complete_tween.tween_property(_chapter_complete_wrapper, "scale", Vector2(1.03, 0.98), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_chapter_complete_tween.tween_property(_chapter_complete_wrapper, "scale", Vector2.ONE, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _close_chapter_complete_popup() -> void:
	if _chapter_complete_tween and _chapter_complete_tween.is_valid():
		_chapter_complete_tween.kill()
	if _chapter_complete_popup:
		_chapter_complete_popup.visible = false


func _on_chapter_complete_next_pressed() -> void:
	_close_chapter_complete_popup()
	if _current_chapter_idx + 1 < _tutorial_sequence.get_chapter_count():
		_transition_to_chapter(_current_chapter_idx + 1, 0)
	else:
		_open_chapter_modal()


func _style_chapter_modal_ui() -> void:
	if _chapter_modal_overlay == null:
		return
	var p: Dictionary = _get_palette()
	_chapter_modal_backdrop.color = Color(0.0, 0.0, 0.0, 0.68) if _is_dark_mode else Color(0.08, 0.10, 0.10, 0.48)
	_chapter_modal_panel.add_theme_stylebox_override("panel", _make_kenney_panel_box(24, 24, 28))
	if _chapter_modal_title_icon:
		_chapter_modal_title_icon.self_modulate = p["text_primary"]
	_chapter_modal_title.add_theme_color_override("font_color", p["text_primary"])
	_chapter_modal_subtitle.add_theme_color_override("font_color", p["text_secondary"])
	_chapter_modal_progress.add_theme_color_override("font_color", p["accent"])
	_style_button(_chapter_modal_reset_btn, false, _reset_confirm_armed)
	_style_button(_chapter_modal_close_btn, false, false)
	if _chapter_modal_overlay.visible:
		_rebuild_chapter_modal_cards()


func _rebuild_chapter_modal_cards() -> void:
	if _chapter_modal_grid == null or _tutorial_sequence == null:
		return
	for child: Node in _chapter_modal_grid.get_children():
		child.queue_free()

	var p: Dictionary = _get_palette()
	var total_tasks: int = _tutorial_sequence.get_total_task_count()
	var total_done: int = _progress_store.get_total_completed_tasks(_tutorial_sequence) if _progress_store else 0

	for i in range(_tutorial_sequence.get_chapter_count()):
		var ch: TutorialChapter = _tutorial_sequence.get_chapter(i)
		if ch == null:
			continue
		var unlocked: bool = _progress_store.is_chapter_unlocked(_tutorial_sequence, i) if _progress_store else (i == 0)
		var ch_done: bool = _progress_store.is_chapter_completed(ch.chapter_id) if _progress_store else false
		var done_in_ch: int = _progress_store.get_completed_task_count(ch) if _progress_store else 0
		var is_current: bool = (i == _current_chapter_idx)

		var card := CHAPTER_CARD_SCENE.instantiate() as PanelContainer
		var card_tint: Color = Color(0.93, 0.98, 0.95, 1.0) if is_current else (Color.WHITE if unlocked else Color(0.92, 0.92, 0.93, 0.85))
		card.add_theme_stylebox_override("panel", _make_tex_box(GREY_LINE_TEX, 16, 16, 16, false, card_tint))
		_chapter_modal_grid.add_child(card)

		var idx_lbl := card.get_node("VBoxContainer/TopRow/IndexLabel") as Label
		idx_lbl.text = "CAPÍTULO %02d" % (i + 1)
		idx_lbl.add_theme_color_override("font_color", p["accent"] if is_current else p["text_secondary"])

		var status_icon := card.get_node("VBoxContainer/TopRow/StatusRow/StatusIcon") as TextureRect
		var status_lbl := card.get_node("VBoxContainer/TopRow/StatusRow/StatusLabel") as Label
		if ch_done:
			status_lbl.text = "CONCLUÍDO"
			status_lbl.add_theme_color_override("font_color", p["accent"])
			status_icon.texture = ICON_CHECK
			status_icon.self_modulate = p["accent"]
			status_icon.visible = true
		elif unlocked:
			status_lbl.text = "%d / %d TAREFAS" % [done_in_ch, ch.get_task_count()]
			status_lbl.add_theme_color_override("font_color", p["warning"])
			status_icon.visible = false
		else:
			status_lbl.text = "BLOQUEADO"
			status_lbl.add_theme_color_override("font_color", p["text_secondary"])
			status_icon.texture = ICON_LOCK_CLOSED
			status_icon.self_modulate = p["text_secondary"]
			status_icon.visible = true

		var title_lbl := card.get_node("VBoxContainer/TitleLabel") as Label
		title_lbl.text = ch.title
		title_lbl.add_theme_color_override("font_color", p["text_primary"] if unlocked else p["text_secondary"])

		var summary_lbl := card.get_node("VBoxContainer/SummaryLabel") as Label
		summary_lbl.text = ch.get_summary(_code_language)
		summary_lbl.add_theme_color_override("font_color", p["text_secondary"])

		var tasks_vbox := card.get_node("VBoxContainer/TasksListVBox") as VBoxContainer
		for t_idx in range(ch.get_task_count()):
			var t: TutorialTask = ch.get_task(t_idx)
			if t == null:
				continue
			var t_done: bool = _progress_store.is_task_completed(t.task_id) if _progress_store else false
			var t_unlocked: bool = unlocked and (_progress_store.is_task_unlocked(ch, t_idx) if _progress_store else (t_idx == 0))
			var t_active: bool = is_current and (t_idx == _current_task_idx)

			var task_btn := Button.new()
			task_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			task_btn.add_theme_font_size_override("font_size", 11)
			task_btn.text = t.get_title(_code_language)
			task_btn.icon = ICON_CHECK if t_done else (ICON_PLAY if t_unlocked else ICON_LOCK_CLOSED)
			task_btn.expand_icon = true
			task_btn.add_theme_constant_override("icon_max_width", 14)
			task_btn.add_theme_constant_override("h_separation", 7)
			task_btn.disabled = not t_unlocked
			_style_button(task_btn, t_active, false)
			var cap_idx: int = i
			var task_target_idx: int = t_idx
			task_btn.pressed.connect(func() -> void:
				_close_chapter_modal()
				if cap_idx == _current_chapter_idx and _task_checkpoints.has(task_target_idx):
					_restore_task_checkpoint(task_target_idx)
					_activate_task(task_target_idx, false)
				elif cap_idx != _current_chapter_idx:
					_transition_to_chapter(cap_idx, task_target_idx)
				else:
					_start_chapter(cap_idx, task_target_idx)
			)
			tasks_vbox.add_child(task_btn)

		var play_btn := card.get_node("VBoxContainer/PlayButton") as Button
		play_btn.disabled = not unlocked
		play_btn.icon = ICON_PLAY if unlocked else null
		if not unlocked:
			play_btn.text = "CONCLUA O CAPÍTULO ANTERIOR"
		elif is_current:
			play_btn.text = "CONTINUAR (ETAPA %d/%d)" % [_current_task_idx + 1, ch.get_task_count()]
		elif ch_done:
			play_btn.text = "REVISITAR CAPÍTULO"
		else:
			play_btn.text = "JOGAR CAPÍTULO"
		_style_button(play_btn, unlocked and not is_current, false)
		var ch_target_idx: int = i
		play_btn.pressed.connect(func() -> void:
			_close_chapter_modal()
			if ch_target_idx == _current_chapter_idx:
				return
			var target_task: int = 0
			for ti in range(ch.get_task_count()):
				var tt: TutorialTask = ch.get_task(ti)
				if tt != null and not (_progress_store and _progress_store.is_task_completed(tt.task_id)):
					target_task = ti
					break
			_transition_to_chapter(ch_target_idx, target_task)
		)
		_attach_tactile_feedback(play_btn)

	if _chapter_modal_progress:
		_chapter_modal_progress.text = "%d / %d TAREFAS CONCLUÍDAS" % [total_done, total_tasks]
	if _chapter_modal_panel:
		_chapter_modal_panel.reset_size()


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

	# Native Godot CodeEdit completion popup theme overrides
	_code_edit.add_theme_color_override("completion_background_color", p["card_bg"])
	_code_edit.add_theme_color_override("completion_selected_color", Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.22))
	_code_edit.add_theme_color_override("completion_existing_color", Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.14))
	_code_edit.add_theme_color_override("completion_scroll_color", p["border_strong"])
	_code_edit.add_theme_color_override("completion_scroll_hovered_color", p["accent"])
	_code_edit.add_theme_color_override("completion_font_color", p["text_primary"])
	_code_edit.add_theme_color_override("completion_outline_color", p["border_strong"])
	_code_edit.add_theme_constant_override("completion_lines", 8)
	_code_edit.add_theme_constant_override("completion_max_width", 52)
	if _is_dark_mode:
		_code_edit.set_completion_palette(Color("#F5B841"), Color("#FF7B72"), Color("#56B6C2"))
	else:
		_code_edit.set_completion_palette(Color("#953800"), Color("#CF222E"), Color("#0550AE"))
	_refresh_line_highlights()


func _apply_status_box_style() -> void:
	var tint: Color = Color(1.0, 0.91, 0.91, 1.0) if _has_error_state else Color.WHITE
	var sb := _make_tex_box(GREY_LINE_TEX, 12, 8, 8, false, tint)
	_status_panel.add_theme_stylebox_override("panel", sb)


func _create_syntax_highlighter() -> CodeHighlighter:
	var hl := CodeHighlighter.new()
	var catalog: MiniScriptApiCatalog = MiniScriptApiCatalog.get_for_language(_code_language)
	var kw_list: PackedStringArray = catalog.get_highlight_keywords() if catalog != null else PackedStringArray(["if", "elif", "else", "for", "in", "while", "func", "def", "return", "break", "continue", "pass", "var", "and", "or", "not", "true", "false"])
	var fn_list: PackedStringArray = catalog.get_function_names() if catalog != null else PackedStringArray([
		"move_left", "move_right", "jump",
		"mine_left", "mine_right", "mine_up", "mine_down",
		"place_left", "place_right", "place_up", "place_down",
		"inspect_left", "inspect_right", "inspect_up", "inspect_down", "inspect_here",
		"get_pos", "get_inventory", "print", "range", "len", "str", "int", "abs"
	])

	if _is_dark_mode:
		hl.number_color = Color("#6FCF97")
		hl.symbol_color = Color("#EEEEEE")
		hl.function_color = Color("#56B6C2")
		hl.member_variable_color = Color("#B8C4C0")
		for kw: String in kw_list:
			hl.add_keyword_color(kw, Color("#FF7B72"))
		for api_fn: String in fn_list:
			hl.add_keyword_color(api_fn, Color("#F5B841"))
		hl.add_color_region("#", "", Color("#7D8985"), true)
		hl.add_color_region("\"", "\"", Color("#A5D6FF"), false)
		hl.add_color_region("'", "'", Color("#A5D6FF"), false)
	else:
		hl.number_color = Color("#1F6F5F")
		hl.symbol_color = Color("#1A1A1A")
		hl.function_color = Color("#0550AE")
		hl.member_variable_color = Color("#2E403B")
		for kw: String in kw_list:
			hl.add_keyword_color(kw, Color("#CF222E"))
		for api_fn: String in fn_list:
			hl.add_keyword_color(api_fn, Color("#953800"))
		hl.add_color_region("#", "", Color("#57606A"), true)
		hl.add_color_region("\"", "\"", Color("#0A3069"), false)
		hl.add_color_region("'", "'", Color("#0A3069"), false)
	return hl


func _on_preset_selected(index: int) -> void:
	if _is_creative_mode:
		_load_preset(index)
		return
	var chapter: TutorialChapter = _get_current_chapter()
	if chapter == null:
		return
	if _progress_store and not _progress_store.is_task_unlocked(chapter, index):
		if _preset_select:
			_preset_select.select(_current_task_idx)
		return
	if index == _current_task_idx:
		return
	if _task_checkpoints.has(index):
		_restore_task_checkpoint(index)
		_activate_task(index, false)
	else:
		_start_chapter(_current_chapter_idx, index)


func _load_preset(index: int) -> void:
	if not _is_creative_mode:
		return
	_active_creative_preset_idx = index
	if _preset_select and _preset_select.selected != index:
		_preset_select.select(index)
	_has_error_state = false
	_clear_code_highlights()
	if index == 0:
		if _code_language == MiniScriptLanguage.CodeLanguage.PT:
			_code_edit.text = "# Modo Criativo: programe seu minerador livremente!\n"
		else:
			_code_edit.text = "# Creative Mode: program your miner freely!\n"
	elif index - 1 >= 0 and index - 1 < PRESET_SCRIPTS.size():
		var preset: Dictionary = PRESET_SCRIPTS[index - 1]
		var key: String = "code_pt" if (_code_language == MiniScriptLanguage.CodeLanguage.PT and preset.has("code_pt")) else "code"
		_code_edit.text = String(preset.get(key, ""))
	_last_auto_loaded_code = _code_edit.text
	_apply_code_edit_styles()
	_set_status("READY", "Modo Criativo pronto.", _get_palette()["text_primary"], false)
	_update_miner_info()


func _on_toggle_code_language_pressed() -> void:
	var target_lang: int = MiniScriptLanguage.CodeLanguage.EN if _code_language == MiniScriptLanguage.CodeLanguage.PT else MiniScriptLanguage.CodeLanguage.PT
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.set_code_language(target_lang, true)
	else:
		_on_code_language_changed(target_lang)


func _on_code_language_changed(lang: int) -> void:
	_code_language = lang
	if _code_lang_btn:
		_code_lang_btn.text = MiniScriptLanguage.get_language_short_label(lang)
	if interpreter:
		interpreter.code_language = lang
	if _code_edit:
		var is_unmodified: bool = (_code_edit.text == _last_auto_loaded_code)
		_code_edit.set_code_language(lang)
		_code_edit.syntax_highlighter = _create_syntax_highlighter()
		if _is_creative_mode:
			if is_unmodified:
				_load_preset(_active_creative_preset_idx)
		else:
			var chapter: TutorialChapter = _get_current_chapter()
			var task: TutorialTask = _get_current_task()
			if is_unmodified and task != null:
				_code_edit.text = task.get_starter_code(_code_language)
				_last_auto_loaded_code = _code_edit.text
			if _tutorial_panel:
				_tutorial_panel.set_code_language(lang)
			if chapter != null and task != null:
				var live_eval: Dictionary = TutorialEvaluator.evaluate_task(task, world, miner, _task_start_context, {}, {}, _code_language)
				var is_done: bool = _current_task_passed or (_progress_store != null and _progress_store.is_task_completed(task.task_id))
				var is_last: bool = (_current_task_idx >= chapter.get_task_count() - 1)
				if _tutorial_panel:
					_tutorial_panel.bind_task(chapter, _current_chapter_idx, _current_task_idx, _progress_store)
					_tutorial_panel.update_evaluation(live_eval, is_done, is_last)
				_rebuild_tutorial_task_dropdown()
				if _chapter_modal_overlay and _chapter_modal_overlay.visible:
					_rebuild_chapter_modal_cards()
		_apply_code_edit_styles()
	elif _tutorial_panel:
		_tutorial_panel.set_code_language(lang)


func _get_current_chapter() -> TutorialChapter:
	if _tutorial_sequence == null:
		return null
	return _tutorial_sequence.get_chapter(_current_chapter_idx)


func _get_current_task() -> TutorialTask:
	var ch: TutorialChapter = _get_current_chapter()
	if ch == null:
		return null
	return ch.get_task(_current_task_idx)


func _stop_execution_silent() -> void:
	_run_session_id += 1
	if interpreter:
		interpreter.stop()
	if miner:
		miner.cancel_active_action()
	_is_running = false
	_has_error_state = false
	_clear_code_highlights()
	if _run_btn:
		_run_btn.text = "▶ Run"
		_style_button(_run_btn, true, false)
	_apply_code_edit_styles()


func _get_transition_manager() -> Node:
	return get_node_or_null("/root/TransitionManager")


func _is_transitioning() -> bool:
	var tm := _get_transition_manager()
	return tm != null and tm.is_transitioning()


func _transition_to_chapter(chapter_idx: int, task_idx: int = 0) -> void:
	if _is_transitioning():
		return
	_stop_execution_silent()
	_hide_hover_feedback()
	_on_code_symbol_hover_ended()
	var tm := _get_transition_manager()
	if tm != null:
		tm.transition_action(func() -> void:
			_start_chapter(chapter_idx, task_idx)
		, tm.CHAPTER_TRANSITION_DURATION)
	else:
		_start_chapter(chapter_idx, task_idx)


func _start_chapter(chapter_idx: int, task_idx: int = 0) -> void:
	if _tutorial_sequence == null or _tutorial_sequence.get_chapter_count() == 0:
		return
	_stop_execution_silent()

	var safe_ch_idx: int = clampi(chapter_idx, 0, _tutorial_sequence.get_chapter_count() - 1)
	var chapter: TutorialChapter = _tutorial_sequence.get_chapter(safe_ch_idx)
	if chapter == null:
		return

	_current_chapter_idx = safe_ch_idx
	var safe_task_idx: int = clampi(task_idx, 0, maxi(0, chapter.get_task_count() - 1))
	_task_checkpoints.clear()

	if world:
		world.load_chapter(chapter)

	var resolved_spawn: Vector2i = world.get_spawn_pos() if world else chapter.spawn_pos
	var task: TutorialTask = chapter.get_task(safe_task_idx)
	if safe_task_idx > 0 and task != null and task.use_revisit_spawn:
		if world:
			for pos_key: Variant in task.revisit_world_blocks.keys():
				if pos_key is Vector2i:
					var rpos: Vector2i = pos_key as Vector2i
					var rbtype: String = str(task.revisit_world_blocks[pos_key])
					if rbtype == "air":
						var tid: String = world.get_tree_id_at_trunk(rpos)
						if tid != "":
							world.clear_tree_instant(tid)
					world.set_block(rpos, rbtype, false)
			if not task.revisit_world_blocks.is_empty():
				world.world_changed.emit()
		resolved_spawn = task.revisit_spawn_pos

	if miner:
		miner.reset_state(resolved_spawn, chapter.get_initial_inventory_copy())
	if camera:
		camera.center_on(resolved_spawn, true)

	_prev_inventory = {}
	_capture_task_checkpoint(safe_task_idx)
	_activate_task(safe_task_idx, false)
	_update_miner_info()


func _capture_task_checkpoint(task_idx: int) -> void:
	if world == null or miner == null:
		return
	_task_checkpoints[task_idx] = {
		"world": world.capture_snapshot(),
		"miner_pos": miner.grid_pos,
		"miner_facing": miner.facing,
		"miner_inv": miner.inventory.duplicate(true),
	}


func _restore_task_checkpoint(task_idx: int) -> void:
	if not _task_checkpoints.has(task_idx) or world == null or miner == null:
		return
	var cp: Dictionary = _task_checkpoints[task_idx]
	world.restore_snapshot(cp.get("world", {}))
	var saved_pos: Vector2i = cp.get("miner_pos", world.get_spawn_pos()) as Vector2i
	var saved_inv: Dictionary = (cp.get("miner_inv", {}) as Dictionary).duplicate(true)
	miner.reset_state(saved_pos, saved_inv)
	miner.facing = int(cp.get("miner_facing", 1))
	miner._update_facing_visual()
	if camera:
		camera.center_on(miner.grid_pos, true)
	_prev_inventory = {}
	_update_miner_info()


func _activate_task(task_idx: int, preserve_code_if_configured: bool = true) -> void:
	var chapter: TutorialChapter = _get_current_chapter()
	if chapter == null:
		return
	_current_task_idx = clampi(task_idx, 0, maxi(0, chapter.get_task_count() - 1))
	var task: TutorialTask = chapter.get_task(_current_task_idx)
	_task_attempt_dirty = false
	_completed_mid_run = false
	_has_error_state = false
	_clear_code_highlights()

	_task_start_context = {
		"start_pos": miner.grid_pos if miner else Vector2i.ZERO,
		"start_inventory": miner.inventory.duplicate(true) if miner else {},
	}

	if task != null and _code_edit:
		if not preserve_code_if_configured or not task.keep_previous_code:
			_code_edit.text = task.get_starter_code(_code_language)
			_last_auto_loaded_code = _code_edit.text

	_rebuild_tutorial_task_dropdown()

	var init_eval: Dictionary = TutorialEvaluator.evaluate_task(task, world, miner, _task_start_context, {}, {}, _code_language)
	var already_completed: bool = task != null and _progress_store != null and _progress_store.is_task_completed(task.task_id)
	_current_task_passed = bool(init_eval.get("passed", false)) or already_completed
	var is_last_task: bool = (_current_task_idx >= chapter.get_task_count() - 1)

	if _tutorial_panel:
		_tutorial_panel.bind_task(chapter, _current_chapter_idx, _current_task_idx, _progress_store)
		_tutorial_panel.update_evaluation(init_eval, _current_task_passed, is_last_task)

	if _world_markers:
		_world_markers.configure_for_task(
			task,
			bool(init_eval.get("target_pos_met", true)),
			init_eval.get("unsatisfied_placed_cells", [])
		)

	if _progress_store:
		_progress_store.set_last_location(chapter.chapter_id, _current_task_idx)

	_apply_code_edit_styles()
	_set_status(
		"READY",
		"Etapa %d/%d — %s" % [_current_task_idx + 1, chapter.get_task_count(), task.get_title(_code_language) if task else ""],
		_get_palette()["text_primary"],
		false
	)


func _rebuild_tutorial_task_dropdown() -> void:
	if _preset_select == null or _is_creative_mode:
		return
	var chapter: TutorialChapter = _get_current_chapter()
	if chapter == null:
		return
	_preset_select.clear()
	for i in range(chapter.get_task_count()):
		var t: TutorialTask = chapter.get_task(i)
		var unlocked: bool = _progress_store.is_task_unlocked(chapter, i) if _progress_store else (i == 0)
		var done: bool = t != null and _progress_store != null and _progress_store.is_task_completed(t.task_id)
		var prefix: String = "✓ " if done else ("" if unlocked else "🔒 ")
		_preset_select.add_item("%s%s" % [prefix, t.get_title(_code_language) if t else ("Etapa %d" % (i + 1))])
		_preset_select.set_item_disabled(i, not unlocked)
	if _current_task_idx >= 0 and _current_task_idx < _preset_select.item_count:
		_preset_select.select(_current_task_idx)


func _on_next_task_requested() -> void:
	if _is_creative_mode or _is_running:
		return
	var chapter: TutorialChapter = _get_current_chapter()
	if chapter == null:
		return
	if _current_task_idx + 1 < chapter.get_task_count():
		_current_task_idx += 1
		_capture_task_checkpoint(_current_task_idx)
		_activate_task(_current_task_idx, true)
	else:
		_show_chapter_complete_popup(chapter, _current_chapter_idx)


func _on_reset_task_requested() -> void:
	if _is_creative_mode:
		return
	_stop_execution_silent()
	if _task_checkpoints.has(_current_task_idx):
		_restore_task_checkpoint(_current_task_idx)
		_activate_task(_current_task_idx, true)
		_set_status("READY", "Tarefa restaurada para o ponto inicial.", _get_palette()["text_primary"], false)
	else:
		_start_chapter(_current_chapter_idx, _current_task_idx)


func _on_restore_code_requested() -> void:
	if _is_creative_mode or _code_edit == null:
		return
	var task: TutorialTask = _get_current_task()
	if task == null:
		return
	_has_error_state = false
	_clear_code_highlights()
	_code_edit.text = task.get_starter_code(_code_language)
	_last_auto_loaded_code = _code_edit.text
	_apply_code_edit_styles()
	_set_status("READY", "Código inicial restaurado.", _get_palette()["text_primary"], false)


func _on_toggle_lock_miner() -> void:
	if camera == null or _lock_miner_btn == null:
		return
	camera.is_locked_on_target = not camera.is_locked_on_target
	_on_camera_lock_changed(camera.is_locked_on_target)


func _on_camera_lock_changed(is_locked: bool) -> void:
	if _lock_miner_btn == null:
		return
	_lock_miner_btn.text = ""
	_lock_miner_btn.icon = ICON_LOCKED if is_locked else ICON_UNLOCKED
	_lock_miner_btn.tooltip_text = (
		"Travar câmera no Miner (Ativado)\nA câmera acompanha o Miner automaticamente. Clique para destravar."
		if is_locked else
		"Travar câmera no Miner (Desativado)\nClique para a câmera acompanhar o Miner automaticamente."
	)
	_style_button(_lock_miner_btn, is_locked, false)


func _on_zoom_preset_pressed(index: int) -> void:
	if index >= 0 and index < ZOOM_PRESET_VALUES.size() and camera:
		_active_zoom_idx = index
		camera.set_zoom_preset(ZOOM_PRESET_VALUES[index])
		_update_zoom_buttons_style()


func _on_camera_manual_zoom() -> void:
	if _active_zoom_idx == -1:
		return
	_active_zoom_idx = -1
	_update_zoom_buttons_style()


func _update_zoom_buttons_style() -> void:
	for i in range(_zoom_btns.size()):
		_style_button(_zoom_btns[i], i == _active_zoom_idx, false)


func _on_toggle_inventory_popup() -> void:
	if _inventory_popup == null:
		return
	var next_open: bool = not _inventory_popup.visible
	_inventory_popup.set_popup_open(next_open)
	if _inventory_btn:
		_style_button(_inventory_btn, next_open, false)


func _on_speed_preset_pressed(index: int) -> void:
	if index >= 0 and index < SPEED_PRESET_VALUES.size() and miner:
		_active_speed_idx = index
		miner.step_duration = MinerAgent.BASE_STEP_DURATION / SPEED_PRESET_VALUES[index]
		if world:
			world.fluid_speed_multiplier = SPEED_PRESET_VALUES[index]
		_update_speed_buttons_style()


func _update_speed_buttons_style() -> void:
	for i in range(_speed_btns.size()):
		_style_button(_speed_btns[i], i == _active_speed_idx, false)


func _on_toggle_collapse() -> void:
	_set_collapsed(not _is_collapsed)


func _set_collapsed(collapsed: bool) -> void:
	if _floating_panel == null or _body_container == null or _is_collapsed == collapsed:
		return
	if collapsed:
		_expanded_panel_size = _floating_panel.size
		_is_collapsed = true
		_body_container.visible = false
		_update_collapse_button_visual()
		_floating_panel.reset_size()
		_floating_panel.size = Vector2(_expanded_panel_size.x, _floating_panel.size.y)
	else:
		_is_collapsed = false
		_body_container.visible = true
		_update_collapse_button_visual()
		_floating_panel.size = _expanded_panel_size


func _update_collapse_button_visual() -> void:
	if _toggle_btn == null:
		return
	_toggle_btn.text = ""
	_toggle_btn.icon = ICON_CHEVRON_DOWN if _is_collapsed else ICON_CHEVRON_UP
	_toggle_btn.tooltip_text = "Expandir editor de código" if _is_collapsed else "Recolher editor de código"
	_style_button(_toggle_btn, false, false)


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
	_on_code_symbol_hover_ended()
	if miner != null:
		miner.check_environmental_hazards()
	if not _is_creative_mode and _task_attempt_dirty:
		_restore_task_checkpoint(_current_task_idx)
		_task_start_context = {
			"start_pos": miner.grid_pos if miner else Vector2i.ZERO,
			"start_inventory": miner.inventory.duplicate(true) if miner else {},
		}

	_run_session_id += 1
	var my_session: int = _run_session_id
	_is_running = true
	_has_error_state = false
	_completed_mid_run = false
	if not _is_creative_mode:
		_task_attempt_dirty = true
	_clear_code_highlights()
	_apply_code_edit_styles()
	_run_btn.text = "PARAR"
	_style_button(_run_btn, false, true)
	_set_status("RUNNING", "Executando script no Miner...", _get_palette()["accent"], false)

	if not _is_creative_mode and _tutorial_panel:
		var t_cur: TutorialTask = _get_current_task()
		var ch_cur: TutorialChapter = _get_current_chapter()
		var pre_eval: Dictionary = TutorialEvaluator.evaluate_task(t_cur, world, miner, _task_start_context, {}, {}, _code_language)
		var is_last: bool = ch_cur != null and (_current_task_idx >= ch_cur.get_task_count() - 1)
		_tutorial_panel.update_evaluation(pre_eval, bool(pre_eval.get("passed", false)), is_last)
		if _world_markers:
			_world_markers.configure_for_task(
				t_cur,
				bool(pre_eval.get("target_pos_met", true)),
				pre_eval.get("unsatisfied_placed_cells", [])
			)

	var res: Dictionary = await interpreter.execute(_code_edit.text, miner)
	if my_session != _run_session_id:
		return

	_is_running = false
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)

	if _is_creative_mode:
		if res["ok"]:
			_clear_code_highlights()
			if not interpreter.stop_requested:
				_set_status("DONE", "Execução concluída com sucesso.", _get_palette()["accent"], false)
		else:
			_set_error_line(int(res["line"]))
			_set_status("ERROR L%d" % int(res["line"]), String(res["error"]), _get_palette()["danger"], true)
	else:
		if _completed_mid_run or (res["ok"] and not interpreter.stop_requested):
			_clear_code_highlights()
			_evaluate_tutorial_run_end(res)
		elif not res["ok"]:
			_set_error_line(int(res["line"]))
			_set_status("ERROR L%d" % int(res["line"]), String(res["error"]), _get_palette()["danger"], true)
			var t_err: TutorialTask = _get_current_task()
			var ch_err: TutorialChapter = _get_current_chapter()
			if _tutorial_panel and t_err != null and ch_err != null:
				var err_eval: Dictionary = TutorialEvaluator.evaluate_task(t_err, world, miner, _task_start_context, interpreter.get_last_metrics(), res, _code_language)
				_tutorial_panel.update_evaluation(err_eval, false, _current_task_idx >= ch_err.get_task_count() - 1)
	_update_miner_info()


func _on_interpreter_action_completed(_action_name: String, _success: bool) -> void:
	if not _is_running or _is_creative_mode or _completed_mid_run:
		return
	var chapter: TutorialChapter = _get_current_chapter()
	var task: TutorialTask = _get_current_task()
	if chapter == null or task == null:
		return
	var eval_res: Dictionary = TutorialEvaluator.evaluate_task(
		task, world, miner, _task_start_context, interpreter.get_last_metrics(), {}, _code_language
	)
	var passed: bool = bool(eval_res.get("passed", false))
	var is_last: bool = (_current_task_idx >= chapter.get_task_count() - 1)
	if _tutorial_panel:
		_tutorial_panel.update_evaluation(eval_res, passed, is_last)
	if _world_markers:
		_world_markers.update_status(
			bool(eval_res.get("target_pos_met", true)),
			eval_res.get("unsatisfied_placed_cells", [])
		)
	if passed and task.complete_immediately_on_goals:
		_completed_mid_run = true
		interpreter.stop()
		if miner:
			miner.cancel_active_action()


func _evaluate_tutorial_run_end(exec_res: Dictionary) -> void:
	var chapter: TutorialChapter = _get_current_chapter()
	var task: TutorialTask = _get_current_task()
	if chapter == null or task == null:
		_set_status("DONE", "Execução concluída com sucesso.", _get_palette()["accent"], false)
		return
	var metrics: Dictionary = exec_res.get("metrics", interpreter.get_last_metrics())
	var eval_res: Dictionary = TutorialEvaluator.evaluate_task(task, world, miner, _task_start_context, metrics, {}, _code_language)
	var passed: bool = bool(eval_res.get("passed", false))
	var is_last: bool = (_current_task_idx >= chapter.get_task_count() - 1)
	var p: Dictionary = _get_palette()

	if _tutorial_panel:
		var btn_enabled: bool = passed or (_progress_store != null and _progress_store.is_task_completed(task.task_id))
		_tutorial_panel.update_evaluation(eval_res, btn_enabled, is_last)
	if _world_markers:
		_world_markers.update_status(
			bool(eval_res.get("target_pos_met", true)),
			eval_res.get("unsatisfied_placed_cells", [])
		)

	if passed:
		_current_task_passed = true
		_task_attempt_dirty = false
		if _progress_store:
			_progress_store.mark_task_completed(chapter, task)
		_rebuild_tutorial_task_dropdown()
		var next_label: String = "Concluir Capítulo" if is_last else "Próxima Tarefa"
		_set_status("CONCLUÍDO", "Tarefa concluída! Clique em '%s' para continuar." % next_label, p["accent"], false)
		if is_last:
			_show_chapter_complete_popup(chapter, _current_chapter_idx)
	else:
		var failed_details: PackedStringArray = PackedStringArray()
		for chk: Dictionary in eval_res.get("checks", []):
			if not bool(chk.get("passed", false)):
				var detail: String = String(chk.get("detail", ""))
				failed_details.append("%s (%s)" % [chk["label"], detail] if not detail.is_empty() else String(chk["label"]))
		var detail_txt: String = "; ".join(failed_details) if not failed_details.is_empty() else "Objetivos ainda não atingidos."
		_set_status("PENDENTE", detail_txt, p["warning"], false)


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
	if not _is_creative_mode:
		_transition_to_chapter(_current_chapter_idx, 0)
		return
	_run_session_id += 1
	interpreter.stop()
	_is_running = false
	_has_error_state = false
	_clear_code_highlights()
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)
	_apply_code_edit_styles()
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
	if is_error and _is_collapsed:
		_set_collapsed(false)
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
	if _coords_x_value:
		_coords_x_value.text = str(miner.grid_pos.x)
	if _coords_y_value:
		_coords_y_value.text = str(miner.grid_pos.y)

	var inv_parts: PackedStringArray = PackedStringArray()
	var gained_item: bool = false
	for k: String in ["grass", "dirt", "stone", "cobblestone", "wood", "leaves", "obsidian", "iron", "gold", "diamond"]:
		var count: int = int(miner.inventory.get(k, 0))
		var prev_count: int = int(_prev_inventory.get(k, 0))
		if count > prev_count:
			gained_item = true
		if count > 0:
			inv_parts.append("%s:%d" % [k, count])
	var inv_str: String = ", ".join(inv_parts) if not inv_parts.is_empty() else "vazio"
	if _miner_info_label:
		_miner_info_label.text = "Miner Pos: (%d, %d) | Inv: [%s]" % [miner.grid_pos.x, miner.grid_pos.y, inv_str]

	if _inventory_popup != null:
		_inventory_popup.update_inventory(miner.inventory, world)

	if gained_item and _inventory_btn != null and (_inventory_popup == null or not _inventory_popup.visible):
		_inventory_btn.pivot_offset = _inventory_btn.size * 0.5
		_inventory_btn.scale = Vector2(1.16, 1.16)
		var tw := _inventory_btn.create_tween()
		tw.tween_property(_inventory_btn, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_prev_inventory = miner.inventory.duplicate()


func _hide_hover_feedback() -> void:
	if _hover_cursor:
		_hover_cursor.visible = false
	if _hover_tooltip:
		_hover_tooltip.visible = false


func _on_code_symbol_hovered(doc: CodeSymbolDoc, global_mouse_pos: Vector2) -> void:
	if _function_tooltip == null or doc == null:
		return
	if (_chapter_modal_overlay and _chapter_modal_overlay.visible) or (_chapter_complete_popup and _chapter_complete_popup.visible) or (_pause_menu and _pause_menu.visible):
		_function_tooltip.hide_tooltip()
		return
	_function_tooltip.show_for_doc(doc, global_mouse_pos)


func _on_code_symbol_hover_ended() -> void:
	if _function_tooltip:
		_function_tooltip.hide_tooltip()


func _change_editor_font_size(delta: int) -> void:
	_editor_font_size = clampi(_editor_font_size + delta, MIN_EDITOR_FONT_SIZE, MAX_EDITOR_FONT_SIZE)
	if _code_edit:
		_code_edit.add_theme_font_size_override("font_size", _editor_font_size)
	if _font_minus_btn:
		_font_minus_btn.disabled = (_editor_font_size <= MIN_EDITOR_FONT_SIZE)
	if _font_plus_btn:
		_font_plus_btn.disabled = (_editor_font_size >= MAX_EDITOR_FONT_SIZE)


func _input(event: InputEvent) -> void:
	if _is_transitioning():
		return
	if event.is_action_pressed("ui_cancel"):
		if _inventory_popup and _inventory_popup.visible:
			_inventory_popup.set_popup_open(false)
			if _inventory_btn:
				_style_button(_inventory_btn, false, false)
			get_viewport().set_input_as_handled()
			return
		if _chapter_complete_popup and _chapter_complete_popup.visible:
			_close_chapter_complete_popup()
			get_viewport().set_input_as_handled()
			return
		if _chapter_modal_overlay and _chapter_modal_overlay.visible:
			_close_chapter_modal()
			get_viewport().set_input_as_handled()
			return
		if _options_modal and _options_modal.visible:
			return
		if _pause_menu and not _pause_menu.visible:
			_hide_hover_feedback()
			_on_code_symbol_hover_ended()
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
	if _is_transitioning():
		return
	if _chapter_modal_overlay and _chapter_modal_overlay.visible:
		_hide_hover_feedback()
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_close_chapter_modal()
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
						elif world.is_block_type_fluid(existing):
							if _selected_brush_block == existing and world.is_fluid_source(click_grid):
								world.set_block(click_grid, "air")
							else:
								world.set_block(click_grid, _selected_brush_block)
							if not _is_running:
								miner.apply_gravity()
						elif existing != "bedrock":
							var tree_id: String = world.get_tree_id_at_trunk(click_grid) if existing == "wood" else ""
							world.set_block(click_grid, "air")
							world.spawn_break_particles(click_grid, existing)
							if tree_id != "":
								world.fell_tree(tree_id, click_grid)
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


func _on_world_changed() -> void:
	if miner != null:
		miner.check_environmental_hazards()


func _on_miner_hazard_hit(hazard_type: String, pos: Vector2i) -> void:
	if not _is_running and hazard_type == "lava":
		_set_status("PERIGO", "O Minerador entrou na lava em (%d, %d)!" % [pos.x, pos.y], _get_palette()["danger"], true)


func _update_hover_tooltip(grid_pos: Vector2i, mouse_pos: Vector2) -> void:
	if _hover_tooltip == null or world == null:
		return
	var btype: String = world.get_block(grid_pos)
	var p: Dictionary = _get_palette()
	var swatch_col: Color = world.get_block_color(btype)
	if btype == "air":
		swatch_col = Color("#78A7FF")

	_tooltip_swatch.color = swatch_col
	if world.is_block_type_fluid(btype):
		var fluid_tag: String = "FONTE" if world.is_fluid_source(grid_pos) else ("NV %d" % world.get_fluid_level(grid_pos))
		_tooltip_name.text = "%s (%s)" % [btype.to_upper(), fluid_tag]
	else:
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
