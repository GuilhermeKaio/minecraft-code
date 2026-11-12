extends Node3D

var world: VoxelWorld
var miner: MinerAgent
var camera: Camera25D
var interpreter: MiniScriptInterpreter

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
var _theme_btn: Button
var _preset_select: OptionButton
var _code_edit: CodeEdit
var _run_btn: Button
var _reset_btn: Button
var _status_panel: PanelContainer
var _status_badge: Label
var _status_label: Label
var _miner_info_label: Label
var _pos_badge: Label
var _inventory_flow: HFlowContainer
var _brush_select: OptionButton
var _title_label: Label
var _section_labels: Array[Label] = []
var _hint_label: Label
var _resize_handle: Label
var _hover_tooltip: PanelContainer
var _tooltip_swatch: ColorRect
var _tooltip_name: Label
var _tooltip_coords: Label

var _is_running: bool = false
var _is_collapsed: bool = false
var _is_dark_mode: bool = true
var _has_error_state: bool = false
var _run_session_id: int = 0
var _executing_line: int = -1 # 0-based line index in CodeEdit
var _error_line: int = -1     # 0-based line index in CodeEdit
var _prev_inventory: Dictionary = {}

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
		"title": "01 / Minerar para Baixo",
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
		"title": "02 / Minerar padrão",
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
		"title": "03 / Voltar para Superficie",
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
	}
]


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_setup_typography()
	_setup_environment()
	_setup_world_and_miner()
	_setup_hover_cursor()
	_setup_ui()
	_apply_theme()

	interpreter = MiniScriptInterpreter.new()
	interpreter.output_printed.connect(_on_script_output)
	interpreter.line_executed.connect(_on_script_line_executed)
	interpreter.runtime_error.connect(_on_script_error)

	_load_preset(0)
	_update_miner_info()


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
	add_child(dir_light)

	camera = Camera25D.new()
	camera.name = "Camera25D"
	add_child(camera)


func _setup_world_and_miner() -> void:
	world = VoxelWorld.new()
	world.name = "VoxelWorld"
	add_child(world)

	miner = MinerAgent.new()
	miner.name = "MinerAgent"
	miner.world = world
	add_child(miner)
	miner.state_changed.connect(_update_miner_info)
	if camera:
		camera.follow_target = miner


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
	var canvas := CanvasLayer.new()
	canvas.name = "UILayer"
	add_child(canvas)

	var ui_root := Control.new()
	ui_root.name = "UIRoot"
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(ui_root)

	# 1. Floating Retractable, Draggable & Resizable Code Panel
	_floating_panel = PanelContainer.new()
	_floating_panel.name = "FloatingCodePanel"
	_floating_panel.position = Vector2(24, 24)
	_floating_panel.custom_minimum_size = Vector2(MIN_PANEL_SIZE.x, 0)
	_floating_panel.size = _expanded_panel_size
	_floating_panel.gui_input.connect(_on_floating_panel_gui_input)
	ui_root.add_child(_floating_panel)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12) # 12px compact rhythm
	_floating_panel.add_child(root_vbox)

	# Header Row (Drag Handle Area)
	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 8)
	root_vbox.add_child(header_hbox)

	var title_vbox := VBoxContainer.new()
	title_vbox.add_theme_constant_override("separation", 4)
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.mouse_filter = Control.MOUSE_FILTER_STOP
	title_vbox.mouse_default_cursor_shape = Control.CURSOR_MOVE
	title_vbox.gui_input.connect(_on_header_drag_gui_input)
	header_hbox.add_child(title_vbox)

	_title_label = Label.new()
	_title_label.text = "⠿ MINER SCRIPT STUDIO"
	_title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_title_label.add_theme_font_override("font", _font_heading)
	_title_label.add_theme_font_size_override("font_size", 16)
	title_vbox.add_child(_title_label)

	var subtitle_lbl := Label.new()
	subtitle_lbl.text = "Arraste o topo para mover • Canto inf. dir. para redimensionar"
	subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	subtitle_lbl.add_theme_font_override("font", _font_body)
	subtitle_lbl.add_theme_font_size_override("font_size", 11)
	_section_labels.append(subtitle_lbl)
	title_vbox.add_child(subtitle_lbl)

	_theme_btn = Button.new()
	_theme_btn.text = "LIGHT"
	_theme_btn.custom_minimum_size = Vector2(64, 32)
	_theme_btn.pressed.connect(_on_toggle_theme)
	_attach_tactile_feedback(_theme_btn)
	header_hbox.add_child(_theme_btn)

	_toggle_btn = Button.new()
	_toggle_btn.text = "MINIMIZAR"
	_toggle_btn.custom_minimum_size = Vector2(96, 32)
	_toggle_btn.pressed.connect(_on_toggle_collapse)
	_attach_tactile_feedback(_toggle_btn)
	header_hbox.add_child(_toggle_btn)

	# Collapsible Body Container
	_body_container = VBoxContainer.new()
	_body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_container.add_theme_constant_override("separation", 12)
	root_vbox.add_child(_body_container)

	# Preset Selector Row
	var preset_hbox := HBoxContainer.new()
	preset_hbox.add_theme_constant_override("separation", 8)
	_body_container.add_child(preset_hbox)

	var preset_lbl := Label.new()
	preset_lbl.text = "PRESET"
	preset_lbl.add_theme_font_override("font", _font_label)
	preset_lbl.add_theme_font_size_override("font_size", 12)
	_section_labels.append(preset_lbl)
	preset_hbox.add_child(preset_lbl)

	_preset_select = OptionButton.new()
	_preset_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_select.custom_minimum_size = Vector2(0, 32)
	_preset_select.add_theme_font_override("font", _font_body)
	_preset_select.add_theme_font_size_override("font_size", 13)
	for p: Dictionary in PRESET_SCRIPTS:
		_preset_select.add_item(p["title"])
	_preset_select.item_selected.connect(_load_preset)
	_attach_tactile_feedback(_preset_select)
	preset_hbox.add_child(_preset_select)

	# Code Editor Input Field (dynamically expands with panel resize)
	_code_edit = CodeEdit.new()
	_code_edit.custom_minimum_size = Vector2(320, 144)
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code_edit.gutters_draw_line_numbers = true
	_code_edit.gutters_draw_executing_lines = true
	_code_edit.indent_automatic = true
	_code_edit.auto_brace_completion_enabled = true
	_code_edit.add_theme_font_override("font", _font_mono)
	_code_edit.add_theme_font_size_override("font_size", 14)
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_code_edit.text_changed.connect(func() -> void:
		if _has_error_state or _error_line != -1:
			_has_error_state = false
			_clear_code_highlights()
			_apply_code_edit_styles()
	)
	_body_container.add_child(_code_edit)

	# Action Controls Row (40px height = 8px * 5, 12px gap)
	var btn_hbox := HBoxContainer.new()
	btn_hbox.add_theme_constant_override("separation", 12)
	_body_container.add_child(btn_hbox)

	_run_btn = Button.new()
	_run_btn.text = "▶ Run"
	_run_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_run_btn.custom_minimum_size = Vector2(0, 40)
	_run_btn.add_theme_font_override("font", _font_label)
	_run_btn.add_theme_font_size_override("font_size", 14)
	_run_btn.pressed.connect(_on_run_pressed)
	_attach_tactile_feedback(_run_btn)
	btn_hbox.add_child(_run_btn)

	_reset_btn = Button.new()
	_reset_btn.text = "RESETAR MAPA"
	_reset_btn.custom_minimum_size = Vector2(144, 40)
	_reset_btn.add_theme_font_override("font", _font_label)
	_reset_btn.add_theme_font_size_override("font_size", 13)
	_reset_btn.pressed.connect(_on_reset_pressed)
	_attach_tactile_feedback(_reset_btn)
	btn_hbox.add_child(_reset_btn)

	# Execution Speed Controller Row (32px height = 8px * 4, 8px gap)
	var speed_hbox := HBoxContainer.new()
	speed_hbox.add_theme_constant_override("separation", 8)
	_body_container.add_child(speed_hbox)

	var speed_lbl := Label.new()
	speed_lbl.text = "VELOCIDADE"
	speed_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_lbl.add_theme_font_override("font", _font_label)
	speed_lbl.add_theme_font_size_override("font_size", 11)
	_section_labels.append(speed_lbl)
	speed_hbox.add_child(speed_lbl)

	_speed_btns.clear()
	for i in range(SPEED_PRESET_LABELS.size()):
		var sbtn := Button.new()
		sbtn.text = SPEED_PRESET_LABELS[i]
		sbtn.custom_minimum_size = Vector2(56, 32)
		sbtn.add_theme_font_override("font", _font_label)
		sbtn.add_theme_font_size_override("font_size", 12)
		var speed_idx: int = i
		sbtn.pressed.connect(func() -> void:
			_on_speed_preset_pressed(speed_idx)
		)
		_attach_tactile_feedback(sbtn)
		speed_hbox.add_child(sbtn)
		_speed_btns.append(sbtn)

	# Status Feedback Box (Explicit validation & state feedback)
	_status_panel = PanelContainer.new()
	_body_container.add_child(_status_panel)

	var status_hbox := HBoxContainer.new()
	status_hbox.add_theme_constant_override("separation", 8)
	_status_panel.add_child(status_hbox)

	_status_badge = Label.new()
	_status_badge.text = "READY"
	_status_badge.add_theme_font_override("font", _font_label)
	_status_badge.add_theme_font_size_override("font_size", 11)
	status_hbox.add_child(_status_badge)

	_status_label = Label.new()
	_status_label.text = "Pronto para executar."
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_override("font", _font_body)
	_status_label.add_theme_font_size_override("font_size", 13)
	status_hbox.add_child(_status_label)

	# Telemetry & Inventory Badges Section
	var telemetry_vbox := VBoxContainer.new()
	telemetry_vbox.add_theme_constant_override("separation", 8)
	_body_container.add_child(telemetry_vbox)

	var telemetry_header := HBoxContainer.new()
	telemetry_header.add_theme_constant_override("separation", 8)
	telemetry_vbox.add_child(telemetry_header)

	var inv_title := Label.new()
	inv_title.text = "INVENTÁRIO & POSIÇÃO"
	inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_title.add_theme_font_override("font", _font_label)
	inv_title.add_theme_font_size_override("font_size", 11)
	_section_labels.append(inv_title)
	telemetry_header.add_child(inv_title)

	_pos_badge = Label.new()
	_pos_badge.text = "X: 3  Y: 29"
	_pos_badge.add_theme_font_override("font", _font_mono)
	_pos_badge.add_theme_font_size_override("font_size", 12)
	telemetry_header.add_child(_pos_badge)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	telemetry_vbox.add_child(bottom_row)

	_inventory_flow = HFlowContainer.new()
	_inventory_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inventory_flow.add_theme_constant_override("h_separation", 8)
	_inventory_flow.add_theme_constant_override("v_separation", 8)
	bottom_row.add_child(_inventory_flow)

	_resize_handle = Label.new()
	_resize_handle.text = "◢"
	_resize_handle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_resize_handle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_resize_handle.custom_minimum_size = Vector2(24, 24)
	_resize_handle.size_flags_vertical = Control.SIZE_SHRINK_END
	_resize_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	_resize_handle.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_resize_handle.add_theme_font_size_override("font_size", 16)
	_resize_handle.gui_input.connect(_on_resize_grip_gui_input)
	_section_labels.append(_resize_handle)
	bottom_row.add_child(_resize_handle)

	# Hidden compatibility label for external checks
	_miner_info_label = Label.new()
	_miner_info_label.visible = false
	_body_container.add_child(_miner_info_label)

	# 2. Top-Right Sandbox World Toolbar (24px margin, 8px rhythm, inward horizontal growth)
	_sandbox_panel = PanelContainer.new()
	_sandbox_panel.name = "SandboxToolbar"
	_sandbox_panel.anchor_left = 1.0
	_sandbox_panel.anchor_right = 1.0
	_sandbox_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_sandbox_panel.offset_left = -488
	_sandbox_panel.offset_top = 24
	_sandbox_panel.offset_right = -24
	_sandbox_panel.offset_bottom = 112
	ui_root.add_child(_sandbox_panel)

	var sb_vbox := VBoxContainer.new()
	sb_vbox.add_theme_constant_override("separation", 8)
	_sandbox_panel.add_child(sb_vbox)

	var sb_hbox := HBoxContainer.new()
	sb_hbox.add_theme_constant_override("separation", 8)
	sb_vbox.add_child(sb_hbox)

	var brush_lbl := Label.new()
	brush_lbl.text = "BLOCO DO PINCEL"
	brush_lbl.add_theme_font_override("font", _font_label)
	brush_lbl.add_theme_font_size_override("font_size", 12)
	_section_labels.append(brush_lbl)
	sb_hbox.add_child(brush_lbl)

	_brush_select = OptionButton.new()
	_brush_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_select.custom_minimum_size = Vector2(0, 32)
	_brush_select.add_theme_font_override("font", _font_body)
	_brush_select.add_theme_font_size_override("font_size", 13)
	var brush_types: Array[String] = ["stone", "dirt", "grass", "wood", "iron", "gold", "diamond"]
	for bt: String in brush_types:
		_brush_select.add_item(bt)
	_brush_select.item_selected.connect(func(idx: int) -> void:
		_selected_brush_block = _brush_select.get_item_text(idx)
	)
	_attach_tactile_feedback(_brush_select)
	sb_hbox.add_child(_brush_select)

	_hint_label = Label.new()
	_hint_label.text = "WASD / Botão Dir.: Câmera  •  Scroll: Zoom  •  Esq.: Editar  •  Meio: Copiar Bloco"
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_override("font", _font_body)
	_hint_label.add_theme_font_size_override("font_size", 12)
	sb_vbox.add_child(_hint_label)

	# 3. Bottom-Left Camera & Zoom Presets Bar (24px margin, 8px rhythm)
	_camera_panel = PanelContainer.new()
	_camera_panel.name = "CameraToolbar"
	_camera_panel.anchor_top = 1.0
	_camera_panel.anchor_bottom = 1.0
	_camera_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_camera_panel.offset_left = 24
	_camera_panel.offset_bottom = -24
	ui_root.add_child(_camera_panel)

	var cam_hbox := HBoxContainer.new()
	cam_hbox.add_theme_constant_override("separation", 8)
	_camera_panel.add_child(cam_hbox)

	_center_miner_btn = Button.new()
	_center_miner_btn.text = "CENTRALIZAR MINER"
	_center_miner_btn.custom_minimum_size = Vector2(152, 32)
	_center_miner_btn.add_theme_font_override("font", _font_label)
	_center_miner_btn.add_theme_font_size_override("font_size", 12)
	_center_miner_btn.pressed.connect(_on_center_miner_pressed)
	_attach_tactile_feedback(_center_miner_btn)
	cam_hbox.add_child(_center_miner_btn)

	_lock_miner_btn = Button.new()
	_lock_miner_btn.text = "TRAVAR NO MINER: OFF"
	_lock_miner_btn.custom_minimum_size = Vector2(168, 32)
	_lock_miner_btn.add_theme_font_override("font", _font_label)
	_lock_miner_btn.add_theme_font_size_override("font_size", 12)
	_lock_miner_btn.pressed.connect(_on_toggle_lock_miner)
	_attach_tactile_feedback(_lock_miner_btn)
	cam_hbox.add_child(_lock_miner_btn)

	var zoom_lbl := Label.new()
	zoom_lbl.text = "ZOOM"
	zoom_lbl.add_theme_font_override("font", _font_label)
	zoom_lbl.add_theme_font_size_override("font_size", 11)
	_section_labels.append(zoom_lbl)
	cam_hbox.add_child(zoom_lbl)

	_zoom_btns.clear()
	for i in range(ZOOM_PRESET_LABELS.size()):
		var zbtn := Button.new()
		zbtn.text = ZOOM_PRESET_LABELS[i]
		zbtn.custom_minimum_size = Vector2(72, 32)
		zbtn.add_theme_font_override("font", _font_label)
		zbtn.add_theme_font_size_override("font_size", 12)
		var preset_idx: int = i
		zbtn.pressed.connect(func() -> void:
			_on_zoom_preset_pressed(preset_idx)
		)
		_attach_tactile_feedback(zbtn)
		cam_hbox.add_child(zbtn)
		_zoom_btns.append(zbtn)

	# 4. Block Hover Tooltip (follows mouse over 3D world, never blocks input)
	_hover_tooltip = PanelContainer.new()
	_hover_tooltip.name = "BlockHoverTooltip"
	_hover_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_tooltip.visible = false
	ui_root.add_child(_hover_tooltip)

	var tt_hbox := HBoxContainer.new()
	tt_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_hbox.add_theme_constant_override("separation", 8)
	_hover_tooltip.add_child(tt_hbox)

	_tooltip_swatch = ColorRect.new()
	_tooltip_swatch.custom_minimum_size = Vector2(12, 12)
	_tooltip_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tooltip_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tt_hbox.add_child(_tooltip_swatch)

	_tooltip_name = Label.new()
	_tooltip_name.text = "STONE"
	_tooltip_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_name.add_theme_font_override("font", _font_label)
	_tooltip_name.add_theme_font_size_override("font_size", 12)
	tt_hbox.add_child(_tooltip_name)

	_tooltip_coords = Label.new()
	_tooltip_coords.text = "X: 0  Y: 0"
	_tooltip_coords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_coords.add_theme_font_override("font", _font_mono)
	_tooltip_coords.add_theme_font_size_override("font_size", 11)
	tt_hbox.add_child(_tooltip_coords)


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


func _style_button(btn: Button, is_primary: bool = false, is_danger: bool = false) -> void:
	var p: Dictionary = _get_palette()
	var bg_normal: Color = p["surface_bg"]
	var bg_hover: Color = p["surface_hover"]
	var bg_pressed: Color = p["surface_active"]
	var border_col: Color = p["border_strong"]
	var txt_col: Color = p["text_primary"]

	if is_primary:
		bg_normal = p["accent_strong"]
		bg_hover = p["accent_hover"]
		bg_pressed = p["accent_strong"].darkened(0.15)
		border_col = p["accent"]
		txt_col = Color("#FFFFFF") if not _is_dark_mode else Color("#0A0A0A")
	elif is_danger:
		bg_normal = p["danger"]
		bg_hover = p["danger"].lightened(0.10)
		bg_pressed = p["danger"].darkened(0.15)
		border_col = p["danger"].lightened(0.25)
		txt_col = Color("#FFFFFF")

	var normal_box := _make_box(bg_normal, border_col, 1, 8, 12, 8)
	var hover_box := _make_box(bg_hover, p["accent"] if not is_danger else p["danger"], 1, 8, 12, 8)
	# Active state shifts vertical padding by 1px for tactile press feel
	var pressed_box := _make_box(bg_pressed, p["accent"], 1, 8, 12, 9)
	pressed_box.content_margin_bottom = 7
	var focus_box := _make_box(bg_hover, p["accent"], 2, 8, 12, 8)
	var disabled_box := _make_box(p["surface_bg"], p["border"], 1, 8, 12, 8)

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
	var p: Dictionary = _get_palette()

	var card_style := _make_box(p["card_bg"], p["border"], 1, 8, 16, 16, p["shadow"], 12)
	_floating_panel.add_theme_stylebox_override("panel", card_style)
	_sandbox_panel.add_theme_stylebox_override("panel", card_style)
	if _camera_panel:
		var compact_card := _make_box(p["card_bg"], p["border"], 1, 8, 12, 12, p["shadow"], 12)
		_camera_panel.add_theme_stylebox_override("panel", compact_card)
	if _hover_tooltip:
		_hover_tooltip.add_theme_stylebox_override("panel", _make_box(p["card_bg"], p["border"], 1, 4, 12, 8, p["shadow"], 8))
	if _tooltip_name:
		_tooltip_name.add_theme_color_override("font_color", p["text_primary"])
	if _tooltip_coords:
		_tooltip_coords.add_theme_color_override("font_color", p["text_secondary"])

	_title_label.add_theme_color_override("font_color", p["text_primary"])
	_pos_badge.add_theme_color_override("font_color", p["accent"])
	_hint_label.add_theme_color_override("font_color", p["text_secondary"])

	for lbl: Label in _section_labels:
		lbl.add_theme_color_override("font_color", p["text_secondary"])

	_theme_btn.text = "LIGHT" if _is_dark_mode else "DARK"
	_style_button(_theme_btn, false, false)
	_style_button(_toggle_btn, false, false)
	_style_button(_preset_select, false, false)
	_style_button(_brush_select, false, false)
	_style_button(_run_btn, not _is_running, _is_running)
	_style_button(_reset_btn, false, false)
	if _center_miner_btn:
		_style_button(_center_miner_btn, false, false)
	if _lock_miner_btn and camera:
		_style_button(_lock_miner_btn, camera.is_locked_on_target, false)
	_update_zoom_buttons_style()
	_update_speed_buttons_style()

	_apply_code_edit_styles()
	_code_edit.syntax_highlighter = _create_syntax_highlighter()
	_apply_status_box_style()
	_update_miner_info()


func _apply_code_edit_styles() -> void:
	var p: Dictionary = _get_palette()
	var border_col: Color = p["danger"] if _has_error_state else p["border_strong"]
	var border_w: int = 2 if _has_error_state else 1
	var normal_box := _make_box(p["bg_deep"], border_col, border_w, 8, 12, 12)
	var focus_col: Color = p["danger"] if _has_error_state else p["accent"]
	var focus_box := _make_box(p["bg_deep"], focus_col, 2, 8, 12, 12)

	_code_edit.add_theme_stylebox_override("normal", normal_box)
	_code_edit.add_theme_stylebox_override("focus", focus_box)
	_code_edit.add_theme_color_override("font_color", p["text_primary"])
	_code_edit.add_theme_color_override("line_number_color", p["text_secondary"])
	_code_edit.add_theme_color_override("caret_color", p["accent"])
	_code_edit.add_theme_color_override("executing_line_color", p["accent"])
	_code_edit.add_theme_color_override("selection_color", Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.25))
	_refresh_line_highlights()


func _apply_status_box_style() -> void:
	var p: Dictionary = _get_palette()
	var bg: Color = p["danger_bg"] if _has_error_state else p["surface_bg"]
	var border: Color = p["danger"] if _has_error_state else p["border"]
	var sb := _make_box(bg, border, 1, 8, 12, 8)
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
	if index >= 0 and index < PRESET_SCRIPTS.size():
		_has_error_state = false
		_clear_code_highlights()
		_code_edit.text = PRESET_SCRIPTS[index]["code"]
		_apply_code_edit_styles()


func _on_toggle_theme() -> void:
	_is_dark_mode = not _is_dark_mode
	_apply_theme()


func _on_center_miner_pressed() -> void:
	if camera and miner:
		camera.center_on(miner.grid_pos)


func _on_toggle_lock_miner() -> void:
	if camera == null or _lock_miner_btn == null:
		return
	camera.is_locked_on_target = not camera.is_locked_on_target
	_lock_miner_btn.text = "TRAVAR NO MINER: ON" if camera.is_locked_on_target else "TRAVAR NO MINER: OFF"
	_style_button(_lock_miner_btn, camera.is_locked_on_target, false)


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
		_toggle_btn.text = "EXPANDIR"
		_floating_panel.size = Vector2(_expanded_panel_size.x, 0)
		_floating_panel.reset_size()
	else:
		_is_collapsed = false
		_body_container.visible = true
		_toggle_btn.text = "MINIMIZAR"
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
		if _is_dragging_panel:
			_floating_panel.position = _clamp_panel_pos(mm.global_position - _panel_drag_offset)
			get_viewport().set_input_as_handled()
			return
		if _resize_mode != 0:
			_apply_panel_resize(mm.global_position)
			get_viewport().set_input_as_handled()
			return

		# Update border hover cursor for edge/corner resizing when expanded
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
				_floating_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE
		else:
			_floating_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				_is_dragging_panel = false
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
			else:
				_is_dragging_panel = true
				_panel_drag_offset = mb.global_position - _floating_panel.global_position
			get_viewport().set_input_as_handled()


func _apply_panel_resize(global_mouse: Vector2) -> void:
	var delta: Vector2 = global_mouse - _resize_start_mouse
	var new_size: Vector2 = _resize_start_size
	if (_resize_mode & 1) != 0:
		new_size.x = clampf(_resize_start_size.x + delta.x, MIN_PANEL_SIZE.x, MAX_PANEL_SIZE.x)
	if (_resize_mode & 2) != 0:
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
		miner._kill_active_tween()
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

	var res: Dictionary = await interpreter.execute(_code_edit.text, miner)
	if my_session != _run_session_id:
		return

	_is_running = false
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)

	if res["ok"]:
		_clear_code_highlights()
		if not interpreter.stop_requested:
			_set_status("DONE", "Execução concluída com sucesso.", _get_palette()["accent"], false)
	else:
		_set_error_line(int(res["line"]))
		_set_status("ERROR L%d" % int(res["line"]), String(res["error"]), _get_palette()["danger"], true)
	_update_miner_info()


func _on_reset_pressed() -> void:
	_run_session_id += 1
	interpreter.stop()
	_is_running = false
	_has_error_state = false
	_clear_code_highlights()
	_run_btn.text = "▶ Run"
	_style_button(_run_btn, true, false)
	_apply_code_edit_styles()
	world.reset_world()
	miner.reset_state(VoxelWorld.SPAWN_POS)
	_prev_inventory = {}
	_set_status("READY", "Mapa e Miner restaurados para o estado inicial.", _get_palette()["text_primary"], false)
	_update_miner_info()


func _on_script_output(message: String) -> void:
	_set_status("OUTPUT", message, _get_palette()["accent"], false)


func _on_script_line_executed(line_number: int) -> void:
	if _code_edit == null:
		return
	var line_idx: int = line_number - 1
	if line_idx < 0 or line_idx >= _code_edit.get_line_count():
		return
	_executing_line = line_idx
	_error_line = -1
	_refresh_line_highlights()
	_scroll_code_edit_to_line(line_idx)


func _on_script_error(message: String, line_number: int) -> void:
	_set_error_line(line_number)
	_set_status("ERROR L%d" % line_number, message, _get_palette()["danger"], true)


func _set_error_line(line_number: int) -> void:
	if _code_edit == null:
		return
	var line_idx: int = line_number - 1
	_executing_line = -1
	if line_idx >= 0 and line_idx < _code_edit.get_line_count():
		_error_line = line_idx
		_scroll_code_edit_to_line(line_idx)
	else:
		_error_line = -1
	_refresh_line_highlights()


func _clear_code_highlights() -> void:
	_executing_line = -1
	_error_line = -1
	_refresh_line_highlights()


func _refresh_line_highlights() -> void:
	if _code_edit == null:
		return
	var line_count: int = _code_edit.get_line_count()
	var p: Dictionary = _get_palette()
	var exec_bg := Color(p["accent"].r, p["accent"].g, p["accent"].b, 0.22 if _is_dark_mode else 0.18)
	var err_bg := Color(p["danger"].r, p["danger"].g, p["danger"].b, 0.24 if _is_dark_mode else 0.18)

	for i in range(line_count):
		_code_edit.set_line_as_executing(i, i == _executing_line)
		if i == _error_line:
			_code_edit.set_line_background_color(i, err_bg)
		elif i == _executing_line:
			_code_edit.set_line_background_color(i, exec_bg)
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
		var border_col: Color = item_col if count > 0 else p["border"]
		var bg_col: Color = p["surface_bg"]
		badge_panel.add_theme_stylebox_override("panel", _make_box(bg_col, border_col, 1, 4, 8, 4))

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


func _unhandled_input(event: InputEvent) -> void:
	if camera == null or world == null:
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if get_viewport().gui_get_hovered_control() != null:
			_hover_cursor.visible = false
			if _hover_tooltip:
				_hover_tooltip.visible = false
		else:
			_hovered_grid = camera.screen_to_grid(mm.position)
			if _hovered_grid.x >= 0 and _hovered_grid.x < VoxelWorld.WORLD_WIDTH and _hovered_grid.y >= 0 and _hovered_grid.y < VoxelWorld.WORLD_HEIGHT:
				var in_editable_bounds: bool = _hovered_grid.x >= 1 and _hovered_grid.x < VoxelWorld.WORLD_WIDTH - 1 and _hovered_grid.y >= 1
				_hover_cursor.visible = in_editable_bounds
				_hover_cursor.position = world.grid_to_world(_hovered_grid, 0.0)
				_update_hover_tooltip(_hovered_grid, mm.position)
			else:
				_hover_cursor.visible = false
				if _hover_tooltip:
					_hover_tooltip.visible = false

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var focus_owner: Control = get_viewport().gui_get_focus_owner()
			if focus_owner:
				focus_owner.release_focus()

			var click_grid: Vector2i = camera.screen_to_grid(mb.position)
			if click_grid.x >= 1 and click_grid.x < VoxelWorld.WORLD_WIDTH - 1 and click_grid.y >= 1 and click_grid.y < VoxelWorld.WORLD_HEIGHT:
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
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
			var pick_grid: Vector2i = camera.screen_to_grid(mb.position)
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
	var border_col: Color = BLOCK_BADGE_COLORS.get(btype, p["border_strong"])
	if btype == "air":
		border_col = p["border"]

	_tooltip_swatch.color = swatch_col
	_tooltip_name.text = btype.to_upper()
	_tooltip_coords.text = "X:%d  Y:%d" % [grid_pos.x, grid_pos.y]
	_hover_tooltip.add_theme_stylebox_override("panel", _make_box(p["card_bg"], border_col, 1, 4, 12, 8, p["shadow"], 8))
	_hover_tooltip.visible = true
	_hover_tooltip.reset_size()

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var tt_size: Vector2 = _hover_tooltip.size
	var tx: float = clampf(mouse_pos.x + 16.0, 8.0, maxf(8.0, vp_size.x - tt_size.x - 16.0))
	var ty: float = clampf(mouse_pos.y + 16.0, 8.0, maxf(8.0, vp_size.y - tt_size.y - 16.0))
	_hover_tooltip.position = Vector2(tx, ty)
