class_name MainMenu
extends Node3D
## Dedicated main menu scene featuring a static 2.5D voxel world backdrop and mode selection.

const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_FLAT_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")
const RED_BTN_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_depth_flat.png")
const RED_FLAT_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_flat.png")

@onready var _menu_camera: Camera3D = $MenuCamera
@onready var _world: VoxelWorld = $VoxelWorld
@onready var _miner: MinerAgent = $MinerAgent
@onready var _menu_vbox: VBoxContainer = $UILayer/UIRoot/CenterContainer/MenuVBox
@onready var _title_label: Label = $UILayer/UIRoot/CenterContainer/MenuVBox/TitleLabel
@onready var _menu_card: PanelContainer = $UILayer/UIRoot/CenterContainer/MenuVBox/MenuCard
@onready var _tutorial_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/MenuCard/BodyMargin/ButtonsVBox/ModesRow/TutorialButton
@onready var _creative_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/MenuCard/BodyMargin/ButtonsVBox/ModesRow/CreativeButton
@onready var _options_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/MenuCard/BodyMargin/ButtonsVBox/UtilityRow/OptionsButton
@onready var _quit_btn: Button = $UILayer/UIRoot/CenterContainer/MenuVBox/MenuCard/BodyMargin/ButtonsVBox/UtilityRow/QuitButton
@onready var _options_modal: OptionsModal = $UILayer/UIRoot/OptionsModal


func _ready() -> void:
	get_tree().paused = false
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.apply_viewport_settings(get_viewport())
		session.graphics_settings_changed.connect(_on_graphics_settings_changed)

	if _miner and _world:
		_miner.world = _world
		_miner.reset_state(VoxelWorld.SPAWN_POS)

	if _menu_camera:
		_menu_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_menu_camera.fov = 38.0
		_menu_camera.position = Vector3(float(VoxelWorld.SPAWN_POS.x) + 4.0, float(VoxelWorld.BASE_SURFACE_Y) + 0.5, 24.0)
		_menu_camera.rotation_degrees = Vector3(-4.0, 0.0, 0.0)

	_apply_styles()
	_connect_signals()
	_play_entrance_animation()


func _connect_signals() -> void:
	_tutorial_btn.pressed.connect(_on_tutorial_pressed)
	_creative_btn.pressed.connect(_on_creative_pressed)
	_options_btn.pressed.connect(_open_options)
	_quit_btn.pressed.connect(_on_quit_pressed)

	if _options_modal:
		_options_modal.closed.connect(func() -> void:
			_options_btn.grab_focus()
		)


func _on_tutorial_pressed() -> void:
	var tm := get_node_or_null("/root/TransitionManager")
	if tm != null and tm.is_transitioning():
		return
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.start_tutorial()
	elif tm != null:
		tm.change_scene("res://scenes/main.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/main.tscn")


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
	var session := get_node_or_null("/root/GameSession")
	if session != null and is_inside_tree():
		session.apply_viewport_settings(get_viewport())


func _on_quit_pressed() -> void:
	get_tree().quit()


func _play_entrance_animation() -> void:
	_menu_vbox.modulate.a = 0.0
	_menu_vbox.pivot_offset = _menu_vbox.size * 0.5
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

	_menu_card.add_theme_stylebox_override("panel", _make_tex(GREY_PANEL_TEX, 8, 8, 12, true, Color.WHITE))

	_tutorial_btn.add_theme_font_override("font", heading_font)
	_tutorial_btn.add_theme_font_size_override("font_size", 30)
	_creative_btn.add_theme_font_override("font", heading_font)
	_creative_btn.add_theme_font_size_override("font_size", 30)

	_style_kenney_btn(_tutorial_btn, GREEN_BTN_TEX, GREEN_FLAT_TEX, Color.WHITE, Color.WHITE, Color(1.06, 1.06, 1.06, 1.0), Color(0.92, 0.96, 0.94, 1.0), 18, 14, 18)
	_style_kenney_btn(_creative_btn, GREY_PANEL_TEX, GREY_FLAT_TEX, Color.WHITE, Color("#2DA8E8"), Color("#3CB5F5"), Color("#248EC7"), 18, 14, 18)
	_style_kenney_btn(_options_btn, GREY_PANEL_TEX, GREY_FLAT_TEX, Color("#1A1A1A"), Color.WHITE, Color(0.96, 0.98, 0.97, 1.0), Color(0.93, 0.93, 0.93, 1.0), 16, 10, 14)
	_style_kenney_btn(_quit_btn, RED_BTN_TEX, RED_FLAT_TEX, Color.WHITE, Color.WHITE, Color(1.06, 1.06, 1.06, 1.0), Color(0.93, 0.93, 0.93, 1.0), 16, 10, 14)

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
