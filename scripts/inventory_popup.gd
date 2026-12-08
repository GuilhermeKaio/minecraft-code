class_name InventoryPopup
extends PanelContainer
## Horizontal inventory bar docked beside CameraToolbar showing collected blocks as spinning 3D cubes.

const INVENTORY_SLOT_SCENE: PackedScene = preload("res://scenes/ui/inventory_slot.tscn")
const BLOCK_ORDER: Array[String] = ["grass", "dirt", "stone", "cobblestone", "wood", "leaves", "obsidian", "iron", "gold", "diamond"]
const BLOCK_DISPLAY_NAMES_PT: Dictionary = {
	"grass": "Grama",
	"dirt": "Terra",
	"stone": "Pedra",
	"cobblestone": "Pedregulho",
	"wood": "Madeira",
	"leaves": "Folhas",
	"obsidian": "Obsidiana",
	"iron": "Ferro",
	"gold": "Ouro",
	"diamond": "Diamante",
	"water": "Água",
	"lava": "Lava",
}

@onready var _title_label: Label = $ContentRow/HeaderBox/TitleLabel
@onready var _total_label: Label = $ContentRow/HeaderBox/TotalLabel
@onready var _empty_label: Label = $ContentRow/EmptyLabel
@onready var _slots_row: HBoxContainer = $ContentRow/SlotsRow

var _slots: Dictionary = {} # String block_id -> InventorySlot
var _slot_style: StyleBox = null
var _count_font: Font = null


## Applies panel, slot, and label theme styles to the pop-up.
func apply_theme_styles(
	palette: Dictionary,
	panel_box: StyleBox,
	slot_box: StyleBox,
	heading_font: Font,
	label_font: Font
) -> void:
	if panel_box != null:
		add_theme_stylebox_override("panel", panel_box)
	_slot_style = slot_box
	_count_font = heading_font

	if _title_label != null:
		if label_font != null:
			_title_label.add_theme_font_override("font", label_font)
		_title_label.add_theme_color_override("font_color", palette.get("text_secondary", Color.BLACK))
	if _total_label != null:
		if label_font != null:
			_total_label.add_theme_font_override("font", label_font)
		_total_label.add_theme_color_override("font_color", palette.get("text_secondary", Color.BLACK))
	if _empty_label != null:
		if label_font != null:
			_empty_label.add_theme_font_override("font", label_font)
		_empty_label.add_theme_color_override("font_color", palette.get("text_secondary", Color.BLACK))

	for slot: InventorySlot in _slots.values():
		if is_instance_valid(slot):
			slot.apply_theme(_slot_style, _count_font)


## Shows or hides the inventory bar and toggles 3D SubViewport rendering for all slots.
func set_popup_open(is_open: bool) -> void:
	visible = is_open
	for slot: InventorySlot in _slots.values():
		if is_instance_valid(slot):
			slot.set_rendering_active(is_open)
	_sync_dock_size.call_deferred()


## Syncs the slot grid to display only blocks present in `inventory` (count > 0).
func update_inventory(inventory: Dictionary, world: VoxelWorld) -> void:
	var active_ids: Array[String] = []
	var total_items: int = 0

	for block_id: String in BLOCK_ORDER:
		var qty: int = int(inventory.get(block_id, 0))
		if qty > 0:
			active_ids.append(block_id)
			total_items += qty

	var extra_ids: Array[String] = []
	for key_var: Variant in inventory.keys():
		var block_id: String = String(key_var)
		if block_id in BLOCK_ORDER:
			continue
		var qty: int = int(inventory.get(key_var, 0))
		if qty > 0:
			extra_ids.append(block_id)
			total_items += qty
	extra_ids.sort()
	active_ids.append_array(extra_ids)

	var existing_ids: Array = _slots.keys()
	for block_id_var: Variant in existing_ids:
		var block_id: String = String(block_id_var)
		if not (block_id in active_ids):
			var old_slot: InventorySlot = _slots[block_id]
			_slots.erase(block_id)
			if is_instance_valid(old_slot):
				old_slot.set_rendering_active(false)
				if old_slot.get_parent() == _slots_row:
					_slots_row.remove_child(old_slot)
				old_slot.queue_free()

	for order_idx: int in range(active_ids.size()):
		var block_id: String = active_ids[order_idx]
		var qty: int = int(inventory.get(block_id, 0))
		if _slots.has(block_id):
			var slot: InventorySlot = _slots[block_id]
			slot.set_count(qty, visible)
			if _slots_row != null and slot.get_index() != order_idx:
				_slots_row.move_child(slot, order_idx)
		else:
			var slot := INVENTORY_SLOT_SCENE.instantiate() as InventorySlot
			_slots[block_id] = slot
			if _slots_row != null:
				_slots_row.add_child(slot)
				_slots_row.move_child(slot, order_idx)
			var display_name: String = String(BLOCK_DISPLAY_NAMES_PT.get(block_id, block_id.capitalize()))
			var mat: Material = world.get_block_material(block_id) if world != null else null
			var col: Color = world.get_block_color(block_id) if world != null else Color(0.6, 0.6, 0.6)
			slot.setup(block_id, display_name, qty, mat, col, _slot_style, _count_font)
			slot.set_rendering_active(visible)

	if _total_label != null:
		if total_items == 0:
			_total_label.text = ""
			_total_label.visible = false
		elif total_items == 1:
			_total_label.text = "1 item"
			_total_label.visible = true
		else:
			_total_label.text = "%d itens" % total_items
			_total_label.visible = true

	var is_empty: bool = active_ids.is_empty()
	if _empty_label != null:
		_empty_label.visible = is_empty
	if _slots_row != null:
		_slots_row.visible = not is_empty

	_sync_dock_size.call_deferred()


func _sync_dock_size() -> void:
	reset_size()
	var parent_ctrl := get_parent() as Control
	if parent_ctrl != null:
		parent_ctrl.reset_size()


func get_slot_count() -> int:
	return _slots.size()


func get_slot(block_id: String) -> InventorySlot:
	return _slots.get(block_id, null)
