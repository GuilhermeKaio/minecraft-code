class_name TutorialChapterModal
extends Control
## Reusable modal displaying Tutorial chapters and tasks with sequential unlock state and progress tracking.

signal task_selected(chapter_idx: int, task_idx: int)
signal progress_reset
signal closed

const GREY_PANEL_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_BTN_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_depth_flat.png")
const GREY_LINE_TEX: Texture2D = preload("res://assets/ui/grey/button_rectangle_flat.png")
const GREEN_BTN_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_depth_flat.png")
const GREEN_FLAT_TEX: Texture2D = preload("res://assets/ui/green/button_rectangle_flat.png")
const RED_BTN_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_depth_flat.png")
const RED_FLAT_TEX: Texture2D = preload("res://assets/ui/red/button_rectangle_flat.png")
const ICON_CHECK: Texture2D = preload("res://assets/ui/icons/icon_check.png")
const ICON_PLAY: Texture2D = preload("res://assets/ui/icons/icon_play.png")
const ICON_LOCK_CLOSED: Texture2D = preload("res://assets/ui/icons/icon_lock_closed.png")
const CHAPTER_CARD_SCENE: PackedScene = preload("res://scenes/ui/tutorial_chapter_card.tscn")

const PALETTES: Dictionary = {
	"dark": {
		"text_primary": Color("#EEEEEE"),
		"text_secondary": Color("#B8C4C0"),
		"accent": Color("#6FCF97"),
		"warning": Color("#F5B841"),
	},
	"light": {
		"text_primary": Color("#1A1A1A"),
		"text_secondary": Color("#2E403B"),
		"accent": Color("#1F6F5F"),
		"warning": Color("#B87400"),
	},
}

@onready var _backdrop: ColorRect = $Backdrop
@onready var _modal_panel: PanelContainer = $CenterContainer/ModalPanel
@onready var _title_icon: TextureRect = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/TitleVBox/TitleRow/TitleIcon
@onready var _title_label: Label = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/TitleVBox/TitleRow/TitleLabel
@onready var _subtitle_label: Label = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/TitleVBox/SubtitleLabel
@onready var _progress_label: Label = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/ProgressLabel
@onready var _reset_btn: Button = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/ResetProgressButton
@onready var _close_btn: Button = $CenterContainer/ModalPanel/ModalVBox/HeaderRow/CloseButton
@onready var _chapter_grid: GridContainer = $CenterContainer/ModalPanel/ModalVBox/ChapterGrid

var _sequence: TutorialSequence = null
var _progress_store: TutorialProgressStore = null
var _current_chapter_idx: int = -1
var _current_task_idx: int = -1
var _code_language: int = MiniScriptLanguage.CodeLanguage.PT
var _is_dark_mode: bool = false
var _reset_confirm_armed: bool = false
var _open_tween: Tween = null


func _ready() -> void:
	visible = false
	_backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close_modal()
	)
	_reset_btn.pressed.connect(_on_reset_progress_pressed)
	_attach_tactile_feedback(_reset_btn)
	_close_btn.pressed.connect(close_modal)
	_attach_tactile_feedback(_close_btn)
	apply_styles()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_modal()
		get_viewport().set_input_as_handled()


## Opens the modal populated with `sequence` and `progress_store`.
## Pass `current_chapter_idx = -1` when opening from outside an active level (e.g. Main Menu).
func open_modal(
	sequence: TutorialSequence,
	progress_store: TutorialProgressStore,
	current_chapter_idx: int = -1,
	current_task_idx: int = -1,
	code_language: int = MiniScriptLanguage.CodeLanguage.PT,
	is_dark_mode: bool = false
) -> void:
	_sequence = sequence
	_progress_store = progress_store
	_current_chapter_idx = current_chapter_idx
	_current_task_idx = current_task_idx
	_code_language = code_language
	_is_dark_mode = is_dark_mode
	_reset_confirm_armed = false
	if _reset_btn:
		_reset_btn.text = "RESETAR PROGRESSO"

	apply_styles()
	rebuild_cards()
	visible = true

	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	if _modal_panel:
		_modal_panel.pivot_offset = _modal_panel.size * 0.5
		_modal_panel.scale = Vector2(0.94, 0.94)
		_open_tween = _modal_panel.create_tween()
		_open_tween.tween_property(_modal_panel, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _close_btn:
		_close_btn.grab_focus()


## Closes the modal if currently open.
func close_modal() -> void:
	if not visible:
		return
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	_reset_confirm_armed = false
	visible = false
	closed.emit()


## Updates the modal light/dark palette and refreshes open cards if visible.
func set_theme_mode(is_dark_mode: bool) -> void:
	_is_dark_mode = is_dark_mode
	apply_styles()
	if visible:
		rebuild_cards()


## Updates the active code language for chapter summaries and task titles.
func set_code_language(lang: int) -> void:
	_code_language = lang
	if visible:
		rebuild_cards()


## Rebuilds modal cards and styling for the supplied active chapter/task indices.
func refresh(current_chapter_idx: int = -1, current_task_idx: int = -1) -> void:
	_current_chapter_idx = current_chapter_idx
	_current_task_idx = current_task_idx
	rebuild_cards()
	apply_styles()


## Applies Kenney panel styling and palette colors to the modal frame and header controls.
func apply_styles() -> void:
	var p: Dictionary = _get_palette()
	if _backdrop:
		_backdrop.color = Color(0.0, 0.0, 0.0, 0.68) if _is_dark_mode else Color(0.08, 0.10, 0.10, 0.48)
	if _modal_panel:
		_modal_panel.add_theme_stylebox_override("panel", _make_kenney_panel_box(24, 24, 28))
	if _title_icon:
		_title_icon.self_modulate = p["text_primary"]
	if _title_label:
		_title_label.add_theme_color_override("font_color", p["text_primary"])
	if _subtitle_label:
		_subtitle_label.add_theme_color_override("font_color", p["text_secondary"])
	if _progress_label:
		_progress_label.add_theme_color_override("font_color", p["accent"])
	if _reset_btn:
		_style_button(_reset_btn, false, _reset_confirm_armed)
	if _close_btn:
		_style_button(_close_btn, false, false)


## Rebuilds the chapter card grid from `_sequence` and `_progress_store`.
func rebuild_cards() -> void:
	if _chapter_grid == null or _sequence == null:
		return
	for child: Node in _chapter_grid.get_children():
		_chapter_grid.remove_child(child)
		child.queue_free()

	var p: Dictionary = _get_palette()
	var total_tasks: int = _sequence.get_total_task_count()
	var total_done: int = _progress_store.get_total_completed_tasks(_sequence) if _progress_store else 0

	for i in range(_sequence.get_chapter_count()):
		var ch: TutorialChapter = _sequence.get_chapter(i)
		if ch == null:
			continue
		var unlocked: bool = _progress_store.is_chapter_unlocked(_sequence, i) if _progress_store else (i == 0)
		var ch_done: bool = _progress_store.is_chapter_completed(ch.chapter_id) if _progress_store else false
		var done_in_ch: int = _progress_store.get_completed_task_count(ch) if _progress_store else 0
		var is_current: bool = (_current_chapter_idx >= 0 and i == _current_chapter_idx)

		var card := CHAPTER_CARD_SCENE.instantiate() as PanelContainer
		var card_tint: Color = Color(0.93, 0.98, 0.95, 1.0) if is_current else (Color.WHITE if unlocked else Color(0.92, 0.92, 0.93, 0.85))
		card.add_theme_stylebox_override("panel", _make_tex_box(GREY_LINE_TEX, 16, 16, 16, false, card_tint))
		_chapter_grid.add_child(card)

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
			task_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if t_unlocked else Control.CURSOR_ARROW
			task_btn.disabled = not t_unlocked
			_style_button(task_btn, t_active, false)
			var cap_idx: int = i
			var task_target_idx: int = t_idx
			task_btn.pressed.connect(func() -> void:
				close_modal()
				task_selected.emit(cap_idx, task_target_idx)
			)
			tasks_vbox.add_child(task_btn)

		var play_btn := card.get_node("VBoxContainer/PlayButton") as Button
		play_btn.disabled = not unlocked
		play_btn.icon = ICON_PLAY if unlocked else null
		play_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
		if not unlocked:
			play_btn.text = "CONCLUA O CAPÍTULO ANTERIOR"
		elif is_current:
			play_btn.text = "CONTINUAR (ETAPA %d/%d)" % [_current_task_idx + 1, ch.get_task_count()]
		elif ch_done:
			play_btn.text = "REVISITAR CAPÍTULO"
		elif done_in_ch > 0:
			play_btn.text = "CONTINUAR CAPÍTULO"
		else:
			play_btn.text = "JOGAR CAPÍTULO"
		_style_button(play_btn, unlocked and not is_current and not ch_done, false)
		var ch_target_idx: int = i
		play_btn.pressed.connect(func() -> void:
			close_modal()
			if is_current:
				return
			var target_task: int = 0
			for ti in range(ch.get_task_count()):
				var tt: TutorialTask = ch.get_task(ti)
				if tt != null and not (_progress_store and _progress_store.is_task_completed(tt.task_id)):
					target_task = ti
					break
			task_selected.emit(ch_target_idx, target_task)
		)
		_attach_tactile_feedback(play_btn)

	if _progress_label:
		_progress_label.text = "%d / %d TAREFAS CONCLUÍDAS" % [total_done, total_tasks]
	if _modal_panel:
		_modal_panel.reset_size()


func _on_reset_progress_pressed() -> void:
	if not _reset_confirm_armed:
		_reset_confirm_armed = true
		if _reset_btn:
			_reset_btn.text = "CONFIRMAR RESET?"
			_style_button(_reset_btn, false, true)
		return
	_reset_confirm_armed = false
	if _progress_store:
		_progress_store.reset_progress()
	if _reset_btn:
		_reset_btn.text = "RESETAR PROGRESSO"
		_style_button(_reset_btn, false, false)
	if _current_chapter_idx >= 0:
		_current_chapter_idx = 0
		_current_task_idx = 0
	progress_reset.emit()
	rebuild_cards()
	apply_styles()


func _get_palette() -> Dictionary:
	return PALETTES["dark" if _is_dark_mode else "light"]


func _make_tex_box(
	tex: Texture2D,
	pad_h: int = 12,
	pad_top: int = 8,
	pad_bottom: int = 10,
	has_depth: bool = true,
	tint: Color = Color.WHITE
) -> StyleBoxTexture:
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

	btn.add_theme_stylebox_override("normal", _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_normal))
	btn.add_theme_stylebox_override("hover", _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_hover))
	btn.add_theme_stylebox_override("pressed", _make_tex_box(tex_pressed, pad_h, pad_pressed_top, pad_pressed_bottom, false, tint_pressed))
	btn.add_theme_stylebox_override("focus", _make_tex_box(tex_normal, pad_h, pad_top, pad_bottom, true, tint_hover))
	btn.add_theme_stylebox_override("disabled", _make_tex_box(GREY_LINE_TEX, pad_h, pad_disabled_top, pad_disabled_bottom, false, Color(0.90, 0.90, 0.90, 0.85)))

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


func _attach_tactile_feedback(ctrl: Control) -> void:
	ctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if ctrl is BaseButton:
		var btn := ctrl as BaseButton
		btn.button_down.connect(func() -> void:
			if btn.disabled:
				return
			btn.pivot_offset = btn.size * 0.5
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2(0.98, 0.98), 0.05)
		)
		btn.button_up.connect(func() -> void:
			btn.pivot_offset = btn.size * 0.5
			var tw := create_tween()
			tw.tween_property(btn, "scale", Vector2.ONE, 0.08)
		)
