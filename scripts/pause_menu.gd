class_name PauseMenu
extends Control

signal resumed
signal restart_requested
signal options_requested
signal menu_requested

const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_FLAT_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")

@onready var _backdrop: ColorRect = $Backdrop
@onready var _card: PanelContainer = $CenterContainer/PauseCard
@onready var _header_panel: PanelContainer = $CenterContainer/PauseCard/CardVBox/HeaderPanel
@onready var _header_label: Label = $CenterContainer/PauseCard/CardVBox/HeaderPanel/HeaderLabel
@onready var _resume_btn: Button = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/ResumeButton
@onready var _restart_btn: Button = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/RestartButton
@onready var _options_btn: Button = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/OptionsButton
@onready var _menu_btn: Button = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/MenuButton
@onready var _esc_badge: PanelContainer = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/HintRow/EscBadge
@onready var _esc_label: Label = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/HintRow/EscBadge/EscLabel
@onready var _hint_label: Label = $CenterContainer/PauseCard/CardVBox/BodyMargin/MenuVBox/HintRow/HintLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_apply_styles()

	_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close_pause()
	)
	_resume_btn.pressed.connect(close_pause)
	_restart_btn.pressed.connect(func() -> void:
		close_pause()
		restart_requested.emit()
	)
	_options_btn.pressed.connect(func() -> void:
		options_requested.emit()
	)
	_menu_btn.pressed.connect(func() -> void:
		close_pause()
		menu_requested.emit()
	)


func set_restart_button_text(label_text: String) -> void:
	if _restart_btn:
		_restart_btn.text = label_text


func open_pause() -> void:
	visible = true
	get_tree().paused = true
	_card.pivot_offset = _card.size * 0.5
	_card.scale = Vector2(0.92, 0.92)
	var tw := _card.create_tween()
	tw.tween_property(_card, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_resume_btn.grab_focus()


func close_pause() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	resumed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_pause()
		get_viewport().set_input_as_handled()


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


func _style_btn(btn: Button, is_green: bool) -> void:
	var tex_n: Texture2D = GREEN_BTN_TEX if is_green else GREY_PANEL_TEX
	var tex_p: Texture2D = GREEN_FLAT_TEX if is_green else GREY_FLAT_TEX
	var txt_col: Color = Color.WHITE if is_green else Color("#1A1A1A")
	var hover_tint: Color = Color(1.06, 1.06, 1.06, 1.0) if is_green else Color(0.96, 0.98, 0.97, 1.0)
	btn.add_theme_stylebox_override("normal", _make_tex(tex_n, 16, 10, 14, true, Color.WHITE))
	btn.add_theme_stylebox_override("hover", _make_tex(tex_n, 16, 10, 14, true, hover_tint))
	btn.add_theme_stylebox_override("pressed", _make_tex(tex_p, 16, 12, 12, false, Color(0.93, 0.93, 0.93, 1.0)))
	btn.add_theme_stylebox_override("focus", _make_tex(tex_n, 16, 10, 14, true, hover_tint))
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_focus_color", txt_col)


func _apply_styles() -> void:
	_card.add_theme_stylebox_override("panel", _make_tex(GREY_PANEL_TEX, 4, 4, 8, true, Color.WHITE))
	_header_panel.add_theme_stylebox_override("panel", _make_tex(GREEN_FLAT_TEX, 16, 12, 12, false, Color.WHITE))
	_header_label.add_theme_color_override("font_color", Color.WHITE)
	_style_btn(_resume_btn, true)
	_style_btn(_restart_btn, false)
	_style_btn(_options_btn, false)
	_style_btn(_menu_btn, false)
	_esc_badge.add_theme_stylebox_override("panel", _make_tex(GREY_FLAT_TEX, 8, 3, 3, false, Color.WHITE))
	_esc_label.add_theme_color_override("font_color", Color("#2E403B"))
	_hint_label.add_theme_color_override("font_color", Color("#2E403B"))
