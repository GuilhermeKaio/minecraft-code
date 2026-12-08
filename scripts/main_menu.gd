class_name MainMenu
extends Node3D
## Dedicated main menu scene featuring a live Creative procedural 2.5D voxel world backdrop and mode selection.

const DEFAULT_BACKDROP_TERRAIN_PATH: String = "res://resources/terrain/rolling_hills.tres"
const TUTORIAL_SEQUENCE_PATH: String = "res://resources/tutorial/tutorial_sequence.tres"
const BACKDROP_CAMERA_Z: float = 56.0
const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_FLAT_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")

@export var backdrop_terrain_config: TerrainConfig
@export var tutorial_sequence: TutorialSequence
@export var randomize_backdrop_seed: bool = true

@onready var _menu_camera: Camera3D = $MenuCamera
@onready var _sun_light: DirectionalLight3D = $SunLight
@onready var _world: VoxelWorld = $VoxelWorld
@onready var _miner: MinerAgent = $MinerAgent
@onready var _menu_vbox: VBoxContainer = $UILayer/UIRoot/CenterContainer/MenuVBox
@onready var _title_label: Label = $UILayer/UIRoot/CenterContainer/MenuVBox/TitleLabel
@onready var _tutorial_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/ButtonsVBox/ModesRow/TutorialButton
@onready var _creative_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/ButtonsVBox/ModesRow/CreativeButton
@onready var _options_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/ButtonsVBox/UtilityRow/OptionsButton
@onready var _quit_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/ButtonsVBox/UtilityRow/QuitButton
@onready var _options_modal: OptionsModal = $UILayer/UIRoot/OptionsModal
@onready var _tutorial_modal: TutorialChapterModal = $UILayer/UIRoot/TutorialChapterModal

var _tutorial_sequence: TutorialSequence
var _progress_store: TutorialProgressStore


func _ready() -> void:
	get_tree().paused = false
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.graphics_settings_changed.connect(_on_graphics_settings_changed)
		session.code_language_changed.connect(_on_code_language_changed)

	_apply_graphics_settings(false)
	_setup_tutorial_catalog()
	_setup_creative_backdrop()
	_apply_styles()
	_connect_signals()
	_play_entrance_animation()


func _setup_creative_backdrop(seed_override: int = -1) -> void:
	if _world == null:
		return
	var cfg: TerrainConfig = _resolve_backdrop_terrain_config()
	var seed_value: int = seed_override
	if seed_value <= 0:
		seed_value = randi_range(1, 999999) if randomize_backdrop_seed else cfg.default_seed

	var spawn: Vector2i = _world.generate_procedural_world(cfg, seed_value, 0)
	if _miner:
		_miner.world = _world
		_miner.reset_state(spawn)
	_frame_camera_on_spawn(spawn)


func _resolve_backdrop_terrain_config() -> TerrainConfig:
	if backdrop_terrain_config != null:
		return backdrop_terrain_config
	if ResourceLoader.exists(DEFAULT_BACKDROP_TERRAIN_PATH):
		var loaded := load(DEFAULT_BACKDROP_TERRAIN_PATH) as TerrainConfig
		if loaded != null:
			return loaded
	return TerrainConfig.new()


func _frame_camera_on_spawn(spawn: Vector2i) -> void:
	if _menu_camera == null or _world == null:
		return
	var center_x: int = spawn.x + 8
	var center_surface_y: int = _world.get_surface_y(center_x)
	var focus_y: float = lerpf(float(spawn.y), float(center_surface_y + 1), 0.5)
	var cam_y: float = maxf(focus_y + 2.0, 24.0)
	_menu_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_menu_camera.fov = 38.0
	_menu_camera.far = 400.0
	_menu_camera.position = Vector3(float(center_x - _world.origin_offset_x), cam_y, BACKDROP_CAMERA_Z)
	_menu_camera.rotation_degrees = Vector3(-4.0, 0.0, 0.0)


func _connect_signals() -> void:
	_tutorial_btn.pressed.connect(_on_tutorial_pressed)
	_creative_btn.pressed.connect(_on_creative_pressed)
	_options_btn.pressed.connect(_open_options)
	_quit_btn.pressed.connect(_on_quit_pressed)

	if _options_modal:
		_options_modal.closed.connect(func() -> void:
			_options_btn.grab_focus()
		)
	if _tutorial_modal:
		_tutorial_modal.task_selected.connect(_on_tutorial_task_selected)
		_tutorial_modal.closed.connect(func() -> void:
			_tutorial_btn.grab_focus()
		)


func _setup_tutorial_catalog() -> void:
	_progress_store = TutorialProgressStore.new()
	if tutorial_sequence != null:
		_tutorial_sequence = tutorial_sequence
	elif ResourceLoader.exists(TUTORIAL_SEQUENCE_PATH):
		_tutorial_sequence = load(TUTORIAL_SEQUENCE_PATH) as TutorialSequence
	if _tutorial_sequence == null:
		_tutorial_sequence = TutorialSequence.new()


func _on_tutorial_pressed() -> void:
	var tm := get_node_or_null("/root/TransitionManager")
	if tm != null and tm.is_transitioning():
		return
	if _tutorial_modal != null:
		if _progress_store != null:
			_progress_store.load_progress()
		var session := get_node_or_null("/root/GameSession")
		var code_lang: int = int(session.code_language) if session != null else MiniScriptLanguage.CodeLanguage.PT
		_tutorial_modal.open_modal(_tutorial_sequence, _progress_store, -1, -1, code_lang, false)
		return
	_on_tutorial_task_selected(-1, -1)


func _on_tutorial_task_selected(chapter_idx: int, task_idx: int) -> void:
	var tm := get_node_or_null("/root/TransitionManager")
	if tm != null and tm.is_transitioning():
		return
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.start_tutorial(chapter_idx, task_idx)
	elif tm != null:
		tm.change_scene("res://scenes/main.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_code_language_changed(lang: int) -> void:
	if _tutorial_modal != null:
		_tutorial_modal.set_code_language(lang)


func _on_creative_pressed() -> void:
	var tm := get_node_or_null("/root/TransitionManager")
	if tm != null and tm.is_transitioning():
		return
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.start_creative()
	elif tm != null:
		tm.change_scene("res://scenes/main.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


func _open_options() -> void:
	if _options_modal:
		_options_modal.open_options()


func _on_graphics_settings_changed() -> void:
	_apply_graphics_settings(true)


func _apply_graphics_settings(allow_world_regen: bool = true) -> void:
	var session := get_node_or_null("/root/GameSession")
	if session == null:
		return
	if is_inside_tree():
		session.apply_viewport_settings(get_viewport())
	var sh_enabled: bool = bool(session.shadows_enabled)
	if _sun_light != null:
		_sun_light.shadow_enabled = sh_enabled
	if _world == null:
		return
	_world.set_shadows_enabled(sh_enabled)
	var scfg: ChunkStreamConfig = _world.get_chunk_stream_config()
	var target_load_r: int = int(session.chunk_load_radius)
	var target_unload_r: int = int(session.chunk_unload_radius)
	var radius_changed: bool = (scfg.load_radius != target_load_r or scfg.unload_radius != target_unload_r)
	scfg.load_radius = target_load_r
	scfg.unload_radius = target_unload_r

	var target_bg_layers: int = clampi(int(session.bg_layer_count), 1, VoxelWorld.MAX_BG_LAYER_COUNT)
	var bg_changed: bool = (_world.bg_layer_count != target_bg_layers)
	_world.bg_layer_count = target_bg_layers

	if allow_world_regen and _world.is_infinite_world and bg_changed:
		_setup_creative_backdrop(_world.current_seed)
	elif radius_changed and _world.is_infinite_world:
		_world.refresh_streaming_window()


func _on_quit_pressed() -> void:
	get_tree().quit()


func _play_entrance_animation() -> void:
	_menu_vbox.modulate.a = 0.0
	_menu_vbox.pivot_offset = _menu_vbox.get_combined_minimum_size() * 0.5
	_menu_vbox.scale = Vector2(0.94, 0.94)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_menu_vbox, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_menu_vbox, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tutorial_btn.grab_focus()


func _apply_styles() -> void:
	var heading_font := SystemFont.new()
	heading_font.font_names = PackedStringArray(["Inter", "Segoe UI", "Nunito", "Arial"])
	heading_font.font_weight = 800

	_title_label.text = "MineCode"
	_title_label.add_theme_font_override("font", heading_font)
	_title_label.add_theme_font_size_override("font_size", 92)
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	_title_label.add_theme_color_override("font_outline_color", Color("#1A2633"))
	_title_label.add_theme_constant_override("outline_size", 16)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.35))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 7)

	_tutorial_btn.add_theme_font_override("font", heading_font)
	_tutorial_btn.add_theme_font_size_override("font_size", 30)
	_creative_btn.add_theme_font_override("font", heading_font)
	_creative_btn.add_theme_font_size_override("font_size", 30)

	_style_kenney_btn(_tutorial_btn, GREEN_BTN_TEX, GREEN_FLAT_TEX, Color.WHITE, Color.WHITE, Color(1.06, 1.06, 1.06, 1.0), Color(0.92, 0.96, 0.94, 1.0), 18, 14, 18)
	_style_kenney_btn(_creative_btn, GREEN_BTN_TEX, GREEN_FLAT_TEX, Color.WHITE, Color.WHITE, Color(1.06, 1.06, 1.06, 1.0), Color(0.92, 0.96, 0.94, 1.0), 18, 14, 18)
	_style_kenney_btn(_options_btn, GREY_PANEL_TEX, GREY_FLAT_TEX, Color("#1A1A1A"), Color.WHITE, Color(0.96, 0.98, 0.97, 1.0), Color(0.93, 0.93, 0.93, 1.0), 16, 10, 14)
	_style_kenney_btn(_quit_btn, GREY_PANEL_TEX, GREY_FLAT_TEX, Color("#1A1A1A"), Color.WHITE, Color(0.96, 0.98, 0.97, 1.0), Color(0.93, 0.93, 0.93, 1.0), 16, 10, 14)

	for btn: Button in [_tutorial_btn, _creative_btn, _options_btn, _quit_btn]:
		_attach_tactile_feedback(btn)


func _make_tex(tex: Texture2D, pad_h: int, pad_top: int, pad_bottom: int, has_depth: bool, tint: Color = Color.WHITE) -> StyleBoxTexture:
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


func _style_kenney_btn(
	btn: Button,
	tex_normal: Texture2D,
	tex_pressed: Texture2D,
	txt_col: Color,
	normal_tint: Color,
	hover_tint: Color,
	pressed_tint: Color,
	pad_h: int,
	pad_top: int,
	pad_bottom: int
) -> void:
	btn.add_theme_stylebox_override("normal", _make_tex(tex_normal, pad_h, pad_top, pad_bottom, true, normal_tint))
	btn.add_theme_stylebox_override("hover", _make_tex(tex_normal, pad_h, pad_top, pad_bottom, true, hover_tint))
	btn.add_theme_stylebox_override("pressed", _make_tex(tex_pressed, pad_h, pad_top + 2, pad_bottom - 2, false, pressed_tint))
	btn.add_theme_stylebox_override("focus", _make_tex(tex_normal, pad_h, pad_top, pad_bottom, true, hover_tint))
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_focus_color", txt_col)


func _attach_tactile_feedback(btn: BaseButton) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
