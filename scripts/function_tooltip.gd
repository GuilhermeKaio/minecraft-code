class_name FunctionTooltip
extends PanelContainer
## Floating rich tooltip displaying native MiniScript function signatures, descriptions, returns, and examples.

const CATEGORY_COLORS: Dictionary = {
	"Movimento": Color("#1F6F5F"),
	"Mineração": Color("#B87400"),
	"Construção": Color("#C2591B"),
	"Sensores": Color("#0550AE"),
	"Utilitários": Color("#4A5568"),
	"Estrutura": Color("#B4232C"),
}

@onready var _signature_label: Label = $VBox/HeaderRow/SignatureLabel
@onready var _category_badge: PanelContainer = $VBox/HeaderRow/CategoryBadge
@onready var _category_label: Label = $VBox/HeaderRow/CategoryBadge/CategoryLabel
@onready var _description_label: Label = $VBox/DescriptionLabel
@onready var _return_label: Label = $VBox/ReturnLabel
@onready var _example_panel: PanelContainer = $VBox/ExamplePanel
@onready var _example_label: Label = $VBox/ExamplePanel/ExampleLabel

var _active_symbol: String = ""
var _palette: Dictionary = {}


## Applies theme palette, Kenney StyleBoxes, and typography.
func apply_theme_styles(
	palette: Dictionary,
	panel_box: StyleBox,
	example_box: StyleBox,
	mono_font: Font,
	bold_font: Font
) -> void:
	_palette = palette
	if panel_box != null:
		add_theme_stylebox_override("panel", panel_box)
	if example_box != null and _example_panel != null:
		_example_panel.add_theme_stylebox_override("panel", example_box)

	var primary_col: Color = _palette.get("text_primary", Color("#1A1A1A"))
	var secondary_col: Color = _palette.get("text_secondary", Color("#2E403B"))
	var accent_col: Color = _palette.get("accent", Color("#1F6F5F"))

	if _signature_label:
		if mono_font != null:
			_signature_label.add_theme_font_override("font", mono_font)
		_signature_label.add_theme_color_override("font_color", accent_col)
	if _category_label:
		if bold_font != null:
			_category_label.add_theme_font_override("font", bold_font)
		_category_label.add_theme_color_override("font_color", Color.WHITE)
	if _description_label:
		_description_label.add_theme_color_override("font_color", primary_col)
	if _return_label:
		_return_label.add_theme_color_override("font_color", secondary_col)
	if _example_label:
		if mono_font != null:
			_example_label.add_theme_font_override("font", mono_font)
		_example_label.add_theme_color_override("font_color", primary_col)


## Displays the tooltip populated for `doc` anchored near `global_anchor`.
func show_for_doc(doc: CodeSymbolDoc, global_anchor: Vector2) -> void:
	if doc == null:
		hide_tooltip()
		return

	_active_symbol = doc.symbol_name
	if _signature_label:
		_signature_label.text = doc.signature if not doc.signature.is_empty() else doc.symbol_name
	if _category_label:
		_category_label.text = doc.category.to_upper()
	if _category_badge:
		var badge_col: Color = CATEGORY_COLORS.get(doc.category, _palette.get("accent", Color("#1F6F5F")))
		var sb := StyleBoxFlat.new()
		sb.bg_color = badge_col
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 7.0
		sb.content_margin_right = 7.0
		sb.content_margin_top = 2.0
		sb.content_margin_bottom = 2.0
		_category_badge.add_theme_stylebox_override("panel", sb)

	if _description_label:
		_description_label.text = doc.description
	if _return_label:
		_return_label.visible = not doc.return_info.is_empty()
		_return_label.text = doc.return_info
	if _example_panel and _example_label:
		_example_panel.visible = not doc.example.is_empty()
		_example_label.text = doc.example

	visible = true
	reset_size()
	update_position(global_anchor)


## Repositions the tooltip near `global_anchor`, keeping it inside the viewport bounds.
func update_position(global_anchor: Vector2) -> void:
	if not visible:
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		position = global_anchor + Vector2(16.0, 18.0)
		return
	var vp_size: Vector2 = vp.get_visible_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		position = global_anchor + Vector2(16.0, 18.0)
		return

	var tt_size: Vector2 = size
	if tt_size.x <= 1.0 or tt_size.y <= 1.0:
		tt_size = get_combined_minimum_size()

	var x: float = global_anchor.x + 16.0
	if x + tt_size.x > vp_size.x - 8.0:
		x = global_anchor.x - tt_size.x - 14.0
	x = clampf(x, 8.0, maxf(8.0, vp_size.x - tt_size.x - 8.0))

	var y: float = global_anchor.y + 18.0
	if y + tt_size.y > vp_size.y - 8.0:
		y = global_anchor.y - tt_size.y - 12.0
	y = clampf(y, 8.0, maxf(8.0, vp_size.y - tt_size.y - 8.0))

	position = Vector2(x, y)


## Hides the tooltip and clears the active symbol.
func hide_tooltip() -> void:
	_active_symbol = ""
	visible = false


## Returns the symbol name currently shown, or an empty string if hidden.
func get_active_symbol() -> String:
	return _active_symbol if visible else ""
