class_name TutorialTaskPanel
extends PanelContainer
## Top-right collapsible panel showing sequential chapter progress, live objective checklist, hints, and commands.

signal next_task_requested
signal reset_task_requested
signal restore_code_requested
signal chapters_requested
signal symbol_hovered(doc: CodeSymbolDoc, global_mouse_pos: Vector2)
signal symbol_hover_ended

const ICON_CHEVRON_UP: Texture2D = preload("res://assets/ui/icons/icon_chevron_up.png")
const ICON_CHEVRON_DOWN: Texture2D = preload("res://assets/ui/icons/icon_chevron_down.png")
const ICON_CHECK: Texture2D = preload("res://assets/ui/icons/icon_check.png")
const ICON_STATUS_PENDING: Texture2D = preload("res://assets/ui/icons/icon_status_pending.png")
const ICON_STATUS_DONE: Texture2D = preload("res://assets/ui/icons/icon_status_done.png")
const ICON_STATUS_ERROR: Texture2D = preload("res://assets/ui/icons/icon_status_error.png")
const ICON_NEXT: Texture2D = preload("res://assets/ui/icons/icon_next.png")
const ICON_STAR: Texture2D = preload("res://assets/ui/icons/icon_star.png")

@onready var _chapter_icon: TextureRect = $RootVBox/HeaderRow/ChapterBadgeRow/ChapterIcon
@onready var _chapter_badge: Label = $RootVBox/HeaderRow/ChapterBadgeRow/ChapterBadge
@onready var _chapters_btn: Button = $RootVBox/HeaderRow/ChaptersBtn
@onready var _toggle_btn: Button = $RootVBox/HeaderRow/ToggleBtn
@onready var _body_vbox: VBoxContainer = $RootVBox/BodyVBox
@onready var _steps_row: HBoxContainer = $RootVBox/BodyVBox/StepsRow
@onready var _task_title_label: Label = $RootVBox/BodyVBox/TaskTitleLabel
@onready var _objective_label: RichTextLabel = $RootVBox/BodyVBox/ObjectiveLabel
@onready var _checklist_header_icon: TextureRect = $RootVBox/BodyVBox/ChecklistSection/ChecklistHeaderRow/ChecklistHeaderIcon
@onready var _checklist_header: Label = $RootVBox/BodyVBox/ChecklistSection/ChecklistHeaderRow/ChecklistHeader
@onready var _checklist_vbox: VBoxContainer = $RootVBox/BodyVBox/ChecklistSection/ChecklistVBox
@onready var _commands_section: VBoxContainer = $RootVBox/BodyVBox/CommandsSection
@onready var _commands_header_icon: TextureRect = $RootVBox/BodyVBox/CommandsSection/CommandsHeaderRow/CommandsHeaderIcon
@onready var _commands_header: Label = $RootVBox/BodyVBox/CommandsSection/CommandsHeaderRow/CommandsHeader
@onready var _commands_flow: HFlowContainer = $RootVBox/BodyVBox/CommandsSection/CommandsFlow
@onready var _hints_section: VBoxContainer = $RootVBox/BodyVBox/HintsSection
@onready var _hint_btn: Button = $RootVBox/BodyVBox/HintsSection/HintBtn
@onready var _hints_list_vbox: VBoxContainer = $RootVBox/BodyVBox/HintsSection/HintsListVBox
@onready var _completed_banner: PanelContainer = $RootVBox/BodyVBox/CompletedBanner
@onready var _banner_icon: TextureRect = $RootVBox/BodyVBox/CompletedBanner/BannerRow/BannerIcon
@onready var _banner_label: Label = $RootVBox/BodyVBox/CompletedBanner/BannerRow/BannerLabel
@onready var _reset_task_btn: Button = $RootVBox/FooterRow/ResetTaskBtn
@onready var _restore_code_btn: Button = $RootVBox/FooterRow/RestoreCodeBtn
@onready var _next_task_btn: Button = $RootVBox/FooterRow/NextTaskBtn

var _is_collapsed: bool = false
var _current_task: TutorialTask = null
var _revealed_hint_count: int = 0
var _palette: Dictionary = {}
var _card_box: StyleBox = null
var _style_btn_cb: Callable = Callable()
var _code_language: int = MiniScriptLanguage.CodeLanguage.PT
var _api_catalog: MiniScriptApiCatalog = null
var _active_meta_doc: CodeSymbolDoc = null


func _ready() -> void:
	_api_catalog = MiniScriptApiCatalog.get_for_language(_code_language)
	if _objective_label:
		_wire_rich_text_hover(_objective_label)
	_toggle_btn.pressed.connect(func() -> void:
		set_collapsed(not _is_collapsed)
	)
	_chapters_btn.pressed.connect(func() -> void:
		chapters_requested.emit()
	)
	_hint_btn.pressed.connect(_on_hint_pressed)
	_reset_task_btn.pressed.connect(func() -> void:
		reset_task_requested.emit()
	)
	_restore_code_btn.pressed.connect(func() -> void:
		restore_code_requested.emit()
	)
	_next_task_btn.pressed.connect(func() -> void:
		next_task_requested.emit()
	)
	_update_toggle_button_visual()


## Switches the tutorial panel's active code language (`PT` or `EN`) for command chips, hints, and tooltips.
func set_code_language(lang: int) -> void:
	_code_language = lang
	_api_catalog = MiniScriptApiCatalog.get_for_language(lang)
	_clear_symbol_hover()


## Applies theme palette and Kenney StyleBoxes matching main_poc.gd.
func apply_theme_styles(
	palette: Dictionary,
	panel_box: StyleBox,
	style_btn_cb: Callable,
	card_box: StyleBox
) -> void:
	_palette = palette
	_card_box = card_box
	_style_btn_cb = style_btn_cb
	add_theme_stylebox_override("panel", panel_box)

	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))
	var secondary_col: Color = _palette.get("text_secondary", Color("#2E403B"))

	if _chapter_icon:
		_chapter_icon.self_modulate = accent_col
	if _chapter_badge:
		_chapter_badge.add_theme_color_override("font_color", accent_col)
	if _task_title_label:
		_task_title_label.add_theme_color_override("font_color", _palette.get("text_primary", Color("#1A1A1A")))
	if _objective_label:
		_objective_label.add_theme_color_override("default_color", secondary_col)
	for hdr_icon: TextureRect in [_checklist_header_icon, _commands_header_icon]:
		if hdr_icon:
			hdr_icon.self_modulate = secondary_col
	for hdr: Label in [_checklist_header, _commands_header]:
		if hdr:
			hdr.add_theme_color_override("font_color", secondary_col)

	if _completed_banner and _card_box != null:
		var banner_sb := _card_box.duplicate() as StyleBoxTexture
		if banner_sb != null:
			banner_sb.modulate_color = Color(0.86, 0.98, 0.91, 1.0)
		_completed_banner.add_theme_stylebox_override("panel", banner_sb if banner_sb else _card_box)
	if _banner_icon:
		_banner_icon.self_modulate = accent_col
	if _banner_label:
		_banner_label.add_theme_color_override("font_color", accent_col)

	if _style_btn_cb.is_valid():
		_style_btn_cb.call(_chapters_btn, false, false)
		_style_btn_cb.call(_hint_btn, false, false)
		_style_btn_cb.call(_reset_task_btn, false, false)
		_style_btn_cb.call(_restore_code_btn, false, false)
		_style_btn_cb.call(_next_task_btn, not _next_task_btn.disabled, false)
	_update_toggle_button_visual()


## Populates the panel for a specific chapter and sequential task index.
func bind_task(
	chapter: TutorialChapter,
	chapter_idx: int,
	task_idx: int,
	progress_store: TutorialProgressStore
) -> void:
	if chapter == null:
		return
	var task: TutorialTask = chapter.get_task(task_idx)
	_current_task = task
	_revealed_hint_count = 0
	_clear_symbol_hover()

	var total_tasks: int = chapter.get_task_count()
	_chapter_badge.text = "CAPÍTULO %02d • ETAPA %d/%d" % [chapter_idx + 1, task_idx + 1, total_tasks]

	if task != null:
		_task_title_label.text = task.get_title(_code_language)
		_objective_label.text = _format_tooltip_bbcode(task.get_objective_text(_code_language))
	else:
		_task_title_label.text = ""
		_objective_label.text = ""

	_rebuild_step_pills(chapter, task_idx, progress_store)
	_rebuild_command_chips(task)
	_rebuild_hints_ui()


## Updates the live checklist, completion banner, and next-step button state.
func update_evaluation(
	eval_res: Dictionary,
	is_task_completed: bool,
	is_last_task_in_chapter: bool
) -> void:
	_rebuild_checklist(eval_res.get("checks", []))

	if _completed_banner:
		_completed_banner.visible = is_task_completed
	if _next_task_btn:
		_next_task_btn.disabled = not is_task_completed
		_next_task_btn.text = "Concluir Capítulo" if is_last_task_in_chapter else "Próxima Tarefa"
		_next_task_btn.icon = ICON_STAR if is_last_task_in_chapter else ICON_NEXT
		if _style_btn_cb.is_valid():
			_style_btn_cb.call(_next_task_btn, is_task_completed, false)


## Collapses or expands the panel body while keeping the header and footer controls visible.
func set_collapsed(collapsed: bool) -> void:
	var prev_width: float = maxf(size.x, custom_minimum_size.x)
	var right_offset: float = offset_right
	_is_collapsed = collapsed
	if collapsed:
		_clear_symbol_hover()
	if _body_vbox:
		_body_vbox.visible = not collapsed
	_update_toggle_button_visual()
	reset_size()
	offset_right = right_offset
	offset_left = right_offset - prev_width


func _update_toggle_button_visual() -> void:
	if _toggle_btn == null:
		return
	_toggle_btn.text = ""
	_toggle_btn.icon = ICON_CHEVRON_DOWN if _is_collapsed else ICON_CHEVRON_UP
	_toggle_btn.tooltip_text = "Expandir painel de tarefas" if _is_collapsed else "Recolher painel de tarefas"
	if _style_btn_cb.is_valid():
		_style_btn_cb.call(_toggle_btn, false, false)


func _rebuild_step_pills(
	chapter: TutorialChapter,
	active_task_idx: int,
	progress_store: TutorialProgressStore
) -> void:
	if _steps_row == null:
		return
	for child: Node in _steps_row.get_children():
		child.queue_free()

	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))
	var muted_col: Color = _palette.get("border", Color("#CBD5D1"))
	var text_col: Color = _palette.get("text_primary", Color("#1A1A1A"))

	for i in range(chapter.get_task_count()):
		var t: TutorialTask = chapter.get_task(i)
		var done: bool = t != null and progress_store != null and progress_store.is_task_completed(t.task_id)
		var is_active: bool = (i == active_task_idx)

		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 6.0
		sb.content_margin_right = 6.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		if done:
			sb.bg_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.22)
			sb.border_color = accent_col
			sb.set_border_width_all(1)
		elif is_active:
			sb.bg_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.10)
			sb.border_color = accent_col
			sb.set_border_width_all(2)
		else:
			sb.bg_color = Color(muted_col.r, muted_col.g, muted_col.b, 0.35)
			sb.border_color = muted_col
			sb.set_border_width_all(1)
		pill.add_theme_stylebox_override("panel", sb)

		var pill_row := HBoxContainer.new()
		pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
		pill_row.add_theme_constant_override("separation", 4)
		if done:
			pill_row.add_child(_make_icon_rect(ICON_CHECK, 13.0, accent_col))

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.text = "%d" % (i + 1)
		lbl.add_theme_color_override("font_color", accent_col if (done or is_active) else text_col)
		pill_row.add_child(lbl)
		pill.add_child(pill_row)
		_steps_row.add_child(pill)


func _rebuild_checklist(checks: Array) -> void:
	if _checklist_vbox == null:
		return
	for child: Node in _checklist_vbox.get_children():
		child.queue_free()

	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))
	var primary_col: Color = _palette.get("text_primary", Color("#1A1A1A"))
	var secondary_col: Color = _palette.get("text_secondary", Color("#2E403B"))
	var danger_col: Color = _palette.get("danger", Color("#D93838"))

	for chk_var: Variant in checks:
		if typeof(chk_var) != TYPE_DICTIONARY:
			continue
		var chk: Dictionary = chk_var as Dictionary
		var passed: bool = bool(chk.get("passed", false))
		var is_err: bool = String(chk.get("id", "")) == "script_error"

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)

		var status_tex: Texture2D = ICON_STATUS_ERROR if is_err else (ICON_STATUS_DONE if passed else ICON_STATUS_PENDING)
		var status_col: Color = danger_col if is_err else (accent_col if passed else secondary_col)
		row.add_child(_make_icon_rect(status_tex, 16.0, status_col))

		var text_lbl := RichTextLabel.new()
		text_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_lbl.bbcode_enabled = true
		text_lbl.fit_content = true
		text_lbl.scroll_active = false
		text_lbl.meta_underlined = true
		text_lbl.selection_enabled = false
		text_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		text_lbl.add_theme_font_size_override("normal_font_size", 15)
		var detail: String = String(chk.get("detail", ""))
		var raw_txt: String = "%s (%s)" % [String(chk.get("label", "")), detail] if not detail.is_empty() else String(chk.get("label", ""))
		text_lbl.text = _format_tooltip_bbcode(raw_txt)
		text_lbl.add_theme_color_override("default_color", danger_col if is_err else (accent_col if passed else primary_col))
		_wire_rich_text_hover(text_lbl)
		row.add_child(text_lbl)

		_checklist_vbox.add_child(row)


func _rebuild_command_chips(task: TutorialTask) -> void:
	if _commands_section == null or _commands_flow == null:
		return
	for child: Node in _commands_flow.get_children():
		child.queue_free()

	var cmds: PackedStringArray = task.get_highlighted_commands(_code_language) if task != null else PackedStringArray()
	_commands_section.visible = not cmds.is_empty()
	if cmds.is_empty():
		return

	var primary_col: Color = _palette.get("text_primary", Color("#1A1A1A"))
	var border_col: Color = _palette.get("border_strong", Color("#9FB1AA"))
	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))
	var surf_col: Color = _palette.get("surface_bg", Color("#F3F6F5"))
	var catalog: MiniScriptApiCatalog = _get_catalog()

	for cmd_text: String in cmds:
		var chip := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = surf_col
		sb.border_color = border_col
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 8.0
		sb.content_margin_right = 8.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		chip.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		lbl.text = cmd_text
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", primary_col)
		chip.add_child(lbl)

		var doc: CodeSymbolDoc = catalog.extract_symbol_from_snippet(cmd_text) if catalog != null else null
		if doc != null:
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			chip.mouse_default_cursor_shape = Control.CURSOR_HELP
			chip.mouse_entered.connect(func() -> void:
				sb.border_color = accent_col
				symbol_hovered.emit(doc, chip.get_global_mouse_position())
			)
			chip.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseMotion:
					symbol_hovered.emit(doc, chip.get_global_mouse_position())
			)
			chip.mouse_exited.connect(func() -> void:
				sb.border_color = border_col
				symbol_hover_ended.emit()
			)

		_commands_flow.add_child(chip)


func _on_hint_pressed() -> void:
	if _current_task == null:
		return
	var active_hints: PackedStringArray = _current_task.get_hints(_code_language)
	if active_hints.is_empty():
		return
	if _revealed_hint_count < active_hints.size():
		_revealed_hint_count += 1
		_rebuild_hints_ui()


func _rebuild_hints_ui() -> void:
	if _hints_section == null or _hints_list_vbox == null or _hint_btn == null:
		return
	for child: Node in _hints_list_vbox.get_children():
		child.queue_free()

	var active_hints: PackedStringArray = _current_task.get_hints(_code_language) if _current_task != null else PackedStringArray()
	var total_hints: int = active_hints.size()
	_hints_section.visible = total_hints > 0
	if total_hints == 0:
		return

	if _revealed_hint_count >= total_hints:
		_hint_btn.text = "Todas as dicas exibidas (%d/%d)" % [total_hints, total_hints]
		_hint_btn.disabled = true
	elif _revealed_hint_count == 0:
		_hint_btn.text = "Ver Dica (0/%d)" % total_hints
		_hint_btn.disabled = false
	else:
		_hint_btn.text = "Próxima Dica (%d/%d)" % [_revealed_hint_count, total_hints]
		_hint_btn.disabled = false

	_hints_list_vbox.visible = _revealed_hint_count > 0
	var primary_col: Color = _palette.get("text_primary", Color("#1A1A1A"))
	for i in range(_revealed_hint_count):
		var hint_card := PanelContainer.new()
		if _card_box != null:
			hint_card.add_theme_stylebox_override("panel", _card_box)
		var lbl := RichTextLabel.new()
		lbl.bbcode_enabled = true
		lbl.fit_content = true
		lbl.scroll_active = false
		lbl.meta_underlined = true
		lbl.selection_enabled = false
		lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		lbl.add_theme_font_size_override("normal_font_size", 14)
		lbl.add_theme_color_override("default_color", primary_col)
		lbl.text = _format_tooltip_bbcode("%d. %s" % [i + 1, active_hints[i]])
		_wire_rich_text_hover(lbl)
		hint_card.add_child(lbl)
		_hints_list_vbox.add_child(hint_card)


func _get_catalog() -> MiniScriptApiCatalog:
	if _api_catalog == null:
		_api_catalog = MiniScriptApiCatalog.get_for_language(_code_language)
	return _api_catalog


func _format_tooltip_bbcode(raw_text: String) -> String:
	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))
	var catalog: MiniScriptApiCatalog = _get_catalog()
	if catalog == null:
		return raw_text.replace("[", "[lb]")
	return catalog.format_bbcode_with_tooltips(raw_text, accent_col.to_html(false))


func _wire_rich_text_hover(rtl: RichTextLabel) -> void:
	rtl.meta_hover_started.connect(func(meta: Variant) -> void:
		var catalog: MiniScriptApiCatalog = _get_catalog()
		var doc: CodeSymbolDoc = catalog.get_doc(str(meta)) if catalog != null else null
		if doc != null:
			_active_meta_doc = doc
			symbol_hovered.emit(doc, rtl.get_global_mouse_position())
	)
	rtl.gui_input.connect(func(event: InputEvent) -> void:
		if _active_meta_doc != null and event is InputEventMouseMotion:
			symbol_hovered.emit(_active_meta_doc, rtl.get_global_mouse_position())
	)
	rtl.meta_hover_ended.connect(func(_meta: Variant) -> void:
		_clear_symbol_hover()
	)
	rtl.mouse_exited.connect(_clear_symbol_hover)


func _make_icon_rect(tex: Texture2D, size_px: float, tint: Color) -> TextureRect:
	var icon_rect := TextureRect.new()
	icon_rect.texture = tex
	icon_rect.custom_minimum_size = Vector2(size_px, size_px)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.self_modulate = tint
	return icon_rect


func _clear_symbol_hover() -> void:
	_active_meta_doc = null
	symbol_hover_ended.emit()
