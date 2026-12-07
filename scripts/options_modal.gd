class_name OptionsModal
extends Control

signal closed

const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_FLAT_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")
const BLUE_FLAT_TEX: Texture2D = preload("res://assets/ui/blue/button_rectangle_flat.png")
const SLIDER_TRACK_TEX: Texture2D = preload("res://assets/ui/grey/slide_horizontal_grey.png")
const SLIDER_FILL_TEX: Texture2D = preload("res://assets/ui/blue/slide_horizontal_color.png")
const SLIDER_GRABBER_TEX: Texture2D = preload("res://assets/ui/blue/slide_hangle.png")

@onready var _backdrop: ColorRect = $Backdrop
@onready var _wrapper: VBoxContainer = $CenterContainer/OptionsWrapper
@onready var _audio_tab: Button = $CenterContainer/OptionsWrapper/TabsRow/AudioTabBtn
@onready var _video_tab: Button = $CenterContainer/OptionsWrapper/TabsRow/VideoTabBtn
@onready var _code_tab: Button = $CenterContainer/OptionsWrapper/TabsRow/CodeTabBtn
@onready var _controls_tab: Button = $CenterContainer/OptionsWrapper/TabsRow/ControlsTabBtn
@onready var _main_card: PanelContainer = $CenterContainer/OptionsWrapper/MainCard
@onready var _header_panel: PanelContainer = $CenterContainer/OptionsWrapper/MainCard/CardVBox/HeaderPanel
@onready var _header_label: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/HeaderPanel/HeaderLabel
@onready var _audio_grid: GridContainer = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/AudioGrid
@onready var _master_slider: HSlider = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/AudioGrid/MasterSlider
@onready var _music_slider: HSlider = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/AudioGrid/MusicSlider
@onready var _sfx_slider: HSlider = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/AudioGrid/SfxSlider
@onready var _mute_check: CheckButton = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/AudioGrid/MuteBox/MuteCheck
@onready var _video_grid: GridContainer = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid
@onready var _quality_select: OptionButton = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/QualitySelect
@onready var _shadows_check: CheckButton = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/ShadowsBox/ShadowsCheck
@onready var _render_scale_slider: HSlider = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/RenderScaleBox/RenderScaleSlider
@onready var _render_scale_value_lbl: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/RenderScaleBox/RenderScaleValueLabel
@onready var _bg_layers_slider: HSlider = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/BgLayersBox/BgLayersSlider
@onready var _bg_layers_value_lbl: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/VideoGrid/BgLayersBox/BgLayersValueLabel
@onready var _code_grid: VBoxContainer = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/CodeGrid
@onready var _code_lang_label: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/CodeGrid/CodeLangRow/CodeLangLabel
@onready var _code_lang_select: OptionButton = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/CodeGrid/CodeLangRow/CodeLangSelect
@onready var _code_lang_hint_label: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/CodeGrid/CodeLangHintLabel
@onready var _placeholder_lbl: Label = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/PlaceholderLabel
@onready var _cancel_btn: Button = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/FooterRow/CancelButton
@onready var _apply_btn: Button = $CenterContainer/OptionsWrapper/MainCard/CardVBox/BodyMargin/BodyVBox/FooterRow/ApplyButton

var _snapshot: Dictionary = {}
var _active_tab: int = 0
var _syncing_video: bool = false
var _syncing_code: bool = false
var _dragging_bg_layers: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_setup_video_controls()
	_setup_code_controls()
	_apply_styles()

	_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_cancel_and_close()
	)
	_audio_tab.pressed.connect(func() -> void: _select_tab(0))
	_video_tab.pressed.connect(func() -> void: _select_tab(1))
	_code_tab.pressed.connect(func() -> void: _select_tab(2))
	_controls_tab.pressed.connect(func() -> void: _select_tab(3))

	_master_slider.value_changed.connect(func(v: float) -> void: _set_bus_linear("Master", v))
	_music_slider.value_changed.connect(func(v: float) -> void: _set_bus_linear("Music", v))
	_sfx_slider.value_changed.connect(func(v: float) -> void: _set_bus_linear("SFX", v))
	_mute_check.toggled.connect(func(m: bool) -> void: AudioServer.set_bus_mute(0, m))

	_quality_select.item_selected.connect(_on_quality_preset_selected)
	_code_lang_select.item_selected.connect(_on_code_lang_selected)
	_shadows_check.toggled.connect(func(_v: bool) -> void: _on_custom_video_changed())
	_render_scale_slider.value_changed.connect(func(v: float) -> void:
		_render_scale_value_lbl.text = "%d%%" % roundi(v * 100.0)
		_on_custom_video_changed()
	)
	_bg_layers_slider.drag_started.connect(func() -> void:
		_dragging_bg_layers = true
	)
	_bg_layers_slider.drag_ended.connect(func(value_changed: bool) -> void:
		_dragging_bg_layers = false
		if value_changed:
			_on_custom_video_changed()
	)
	_bg_layers_slider.value_changed.connect(_on_bg_layers_value_changed)

	_cancel_btn.pressed.connect(_cancel_and_close)
	_apply_btn.pressed.connect(_apply_and_close)


func _setup_video_controls() -> void:
	_quality_select.clear()
	_quality_select.add_item("Baixo (Mais FPS)")
	_quality_select.add_item("Médio (Padrão)")
	_quality_select.add_item("Alto")
	_quality_select.add_item("Personalizado")


func _setup_code_controls() -> void:
	_code_lang_select.clear()
	_code_lang_select.add_item("Português (PT-BR)")
	_code_lang_select.add_item("Inglês (EN)")


func _sync_code_ui_from_session() -> void:
	var session := get_node_or_null("/root/GameSession")
	_syncing_code = true
	if session != null:
		_code_lang_select.select(clampi(int(session.code_language), 0, 1))
	else:
		_code_lang_select.select(0)
	_syncing_code = false


func _on_code_lang_selected(idx: int) -> void:
	if _syncing_code:
		return
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.set_code_language(idx, true, false)


func _on_bg_layers_value_changed(v: float) -> void:
	_bg_layers_value_lbl.text = "%d" % roundi(v)
	if _syncing_video:
		return
	if _dragging_bg_layers:
		# Defer world regeneration until drag release while immediately reflecting Custom preset.
		_syncing_video = true
		_quality_select.select(3)
		_syncing_video = false
		return
	_on_custom_video_changed()


func _sync_video_ui_from_session() -> void:
	var session := get_node_or_null("/root/GameSession")
	_syncing_video = true
	if session != null:
		_quality_select.select(clampi(int(session.quality_preset), 0, 3))
		_shadows_check.set_pressed_no_signal(bool(session.shadows_enabled))
		_render_scale_slider.set_value_no_signal(float(session.render_scale_3d))
		_render_scale_value_lbl.text = "%d%%" % roundi(float(session.render_scale_3d) * 100.0)
		var min_layers: int = int(session.MIN_BG_LAYER_COUNT)
		var max_layers: int = int(session.MAX_BG_LAYER_COUNT)
		var layers: int = clampi(int(session.bg_layer_count), min_layers, max_layers)
		_bg_layers_slider.set_value_no_signal(float(layers))
		_bg_layers_value_lbl.text = "%d" % layers
	_syncing_video = false


func _on_quality_preset_selected(idx: int) -> void:
	if _syncing_video:
		return
	var session := get_node_or_null("/root/GameSession")
	if session == null:
		return
	if idx < 3:
		session.apply_quality_preset(idx, true, false)
		_sync_video_ui_from_session()
	else:
		_on_custom_video_changed()


func _on_custom_video_changed() -> void:
	if _syncing_video:
		return
	var session := get_node_or_null("/root/GameSession")
	if session == null:
		return
	_syncing_video = true
	_quality_select.select(3)
	_syncing_video = false
	session.set_graphics_settings(
		3,
		_shadows_check.button_pressed,
		roundi(_bg_layers_slider.value),
		_render_scale_slider.value,
		true,
		false
	)


func open_options() -> void:
	_dragging_bg_layers = false
	var session := get_node_or_null("/root/GameSession")
	_snapshot = {
		"master": _get_bus_linear("Master"),
		"music": _get_bus_linear("Music"),
		"sfx": _get_bus_linear("SFX"),
		"mute": AudioServer.is_bus_mute(0),
		"quality_preset": int(session.quality_preset) if session != null else 1,
		"shadows_enabled": bool(session.shadows_enabled) if session != null else true,
		"bg_layer_count": int(session.bg_layer_count) if session != null else 24,
		"render_scale_3d": float(session.render_scale_3d) if session != null else 1.0,
		"code_language": int(session.code_language) if session != null else MiniScriptLanguage.CodeLanguage.PT,
	}
	_master_slider.set_value_no_signal(_snapshot["master"])
	_music_slider.set_value_no_signal(_snapshot["music"])
	_sfx_slider.set_value_no_signal(_snapshot["sfx"])
	_mute_check.set_pressed_no_signal(_snapshot["mute"])
	_sync_video_ui_from_session()
	_sync_code_ui_from_session()
	_select_tab(0)
	visible = true
	_wrapper.pivot_offset = _wrapper.size * 0.5
	_wrapper.scale = Vector2(0.92, 0.92)
	var tw := _wrapper.create_tween()
	tw.tween_property(_wrapper, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_apply_btn.grab_focus()


func _cancel_and_close() -> void:
	if not visible:
		return
	_dragging_bg_layers = false
	if not _snapshot.is_empty():
		_set_bus_linear("Master", _snapshot["master"])
		_set_bus_linear("Music", _snapshot["music"])
		_set_bus_linear("SFX", _snapshot["sfx"])
		AudioServer.set_bus_mute(0, _snapshot["mute"])
		var session := get_node_or_null("/root/GameSession")
		if session != null:
			session.set_graphics_settings(
				int(_snapshot["quality_preset"]),
				bool(_snapshot["shadows_enabled"]),
				int(_snapshot["bg_layer_count"]),
				float(_snapshot["render_scale_3d"]),
				true,
				false
			)
			session.set_code_language(int(_snapshot.get("code_language", MiniScriptLanguage.CodeLanguage.PT)), true, false)
	visible = false
	closed.emit()


func _apply_and_close() -> void:
	if not visible:
		return
	if _dragging_bg_layers:
		_dragging_bg_layers = false
		_on_custom_video_changed()
	var session := get_node_or_null("/root/GameSession")
	if session != null:
		session.save_user_settings()
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_cancel_and_close()
		get_viewport().set_input_as_handled()


func _select_tab(idx: int) -> void:
	_active_tab = idx
	_audio_grid.visible = (idx == 0)
	_video_grid.visible = (idx == 1)
	_code_grid.visible = (idx == 2)
	_placeholder_lbl.visible = (idx == 3)
	_style_tab(_audio_tab, idx == 0)
	_style_tab(_video_tab, idx == 1)
	_style_tab(_code_tab, idx == 2)
	_style_tab(_controls_tab, idx == 3)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		var idx: int = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


func _get_bus_linear(bus_name: String) -> float:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return 1.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func _set_bus_linear(bus_name: String, val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx != -1:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(val, 0.0001)))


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


func _style_tab(btn: Button, active: bool) -> void:
	var tex: Texture2D = BLUE_FLAT_TEX if active else GREY_FLAT_TEX
	var txt_col: Color = Color.WHITE if active else Color("#1A1A1A")
	btn.add_theme_stylebox_override("normal", _make_tex(tex, 16, 8, 8, false, Color.WHITE))
	btn.add_theme_stylebox_override("hover", _make_tex(tex, 16, 8, 8, false, Color(1.04, 1.04, 1.04, 1.0)))
	btn.add_theme_stylebox_override("pressed", _make_tex(tex, 16, 8, 8, false, Color.WHITE))
	btn.add_theme_stylebox_override("focus", _make_tex(tex, 16, 8, 8, false, Color.WHITE))
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_focus_color", txt_col)


func _style_action_btn(btn: Button, is_green: bool) -> void:
	var tex_n: Texture2D = GREEN_BTN_TEX if is_green else GREY_PANEL_TEX
	var tex_p: Texture2D = GREEN_FLAT_TEX if is_green else GREY_FLAT_TEX
	var txt_col: Color = Color.WHITE if is_green else Color("#1A1A1A")
	btn.add_theme_stylebox_override("normal", _make_tex(tex_n, 18, 10, 14, true, Color.WHITE))
	btn.add_theme_stylebox_override("hover", _make_tex(tex_n, 18, 10, 14, true, Color(1.05, 1.05, 1.05, 1.0)))
	btn.add_theme_stylebox_override("pressed", _make_tex(tex_p, 18, 12, 12, false, Color(0.93, 0.93, 0.93, 1.0)))
	btn.add_theme_stylebox_override("focus", _make_tex(tex_n, 18, 10, 14, true, Color.WHITE))
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.add_theme_color_override("font_focus_color", txt_col)


func _make_slider_grabber_tex() -> ImageTexture:
	var w: int = 16
	var h: int = 24
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fill_col := Color("#1B9CE2")
	var border_col := Color("#0D6E9E")
	var r: float = 6.0
	for y in range(h):
		for x in range(w):
			var px: float = float(x) + 0.5
			var py: float = float(y) + 0.5
			var cx: float = clampf(px, r + 1.0, float(w) - r - 1.0)
			var cy: float = clampf(py, r + 1.0, float(h) - r - 1.0)
			var dist: float = Vector2(px - cx, py - cy).length()
			if dist <= r - 1.2:
				img.set_pixel(x, y, fill_col)
			elif dist <= r:
				img.set_pixel(x, y, border_col)
			elif dist <= r + 0.8:
				var alpha: float = clampf(1.0 - (dist - r) / 0.8, 0.0, 1.0)
				img.set_pixel(x, y, Color(border_col.r, border_col.g, border_col.b, alpha))
	return ImageTexture.create_from_image(img)


func _style_slider(slider: HSlider) -> void:
	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#F2F4F8")
	track_sb.border_color = Color("#8E96A4")
	track_sb.set_border_width_all(1)
	track_sb.set_corner_radius_all(4)
	track_sb.content_margin_top = 4.0
	track_sb.content_margin_bottom = 4.0

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color("#1B9CE2")
	fill_sb.border_color = Color("#0D6E9E")
	fill_sb.set_border_width_all(1)
	fill_sb.set_corner_radius_all(4)
	fill_sb.content_margin_top = 4.0
	fill_sb.content_margin_bottom = 4.0

	var grabber_tex := _make_slider_grabber_tex()
	slider.add_theme_stylebox_override("slider", track_sb)
	slider.add_theme_stylebox_override("grabber_area", fill_sb)
	slider.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	slider.add_theme_icon_override("grabber", grabber_tex)
	slider.add_theme_icon_override("grabber_highlight", grabber_tex)


func _apply_styles() -> void:
	_main_card.add_theme_stylebox_override("panel", _make_tex(GREY_PANEL_TEX, 4, 4, 8, true, Color.WHITE))
	_header_panel.add_theme_stylebox_override("panel", _make_tex(GREEN_FLAT_TEX, 16, 12, 12, false, Color.WHITE))
	_header_label.add_theme_color_override("font_color", Color.WHITE)
	_style_action_btn(_cancel_btn, false)
	_style_action_btn(_apply_btn, true)
	_style_slider(_master_slider)
	_style_slider(_music_slider)
	_style_slider(_sfx_slider)
	_style_slider(_render_scale_slider)
	_style_slider(_bg_layers_slider)
	_mute_check.add_theme_color_override("font_color", Color("#1A1A1A"))
	_shadows_check.add_theme_color_override("font_color", Color("#1A1A1A"))
	_render_scale_value_lbl.add_theme_color_override("font_color", Color("#1A1A1A"))
	_bg_layers_value_lbl.add_theme_color_override("font_color", Color("#1A1A1A"))
	for child: Node in _video_grid.get_children():
		if child is Label:
			(child as Label).add_theme_color_override("font_color", Color("#1A1A1A"))
	_quality_select.add_theme_stylebox_override("normal", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color.WHITE))
	_quality_select.add_theme_stylebox_override("hover", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color(0.95, 0.98, 0.97, 1.0)))
	_quality_select.add_theme_stylebox_override("pressed", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color(0.92, 0.94, 0.95, 1.0)))
	_quality_select.add_theme_color_override("font_color", Color("#1A1A1A"))
	_quality_select.add_theme_color_override("font_hover_color", Color("#1A1A1A"))
	_code_lang_label.add_theme_color_override("font_color", Color("#1A1A1A"))
	_code_lang_hint_label.add_theme_color_override("font_color", Color("#2E403B"))
	_code_lang_select.add_theme_stylebox_override("normal", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color.WHITE))
	_code_lang_select.add_theme_stylebox_override("hover", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color(0.95, 0.98, 0.97, 1.0)))
	_code_lang_select.add_theme_stylebox_override("pressed", _make_tex(GREY_FLAT_TEX, 12, 6, 6, false, Color(0.92, 0.94, 0.95, 1.0)))
	_code_lang_select.add_theme_color_override("font_color", Color("#1A1A1A"))
	_code_lang_select.add_theme_color_override("font_hover_color", Color("#1A1A1A"))
	_placeholder_lbl.add_theme_color_override("font_color", Color("#2E403B"))
