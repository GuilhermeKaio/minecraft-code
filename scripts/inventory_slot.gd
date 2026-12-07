class_name InventorySlot
extends PanelContainer
## Displays a spinning 3D voxel block inside a SubViewport with a bottom-right item count badge.

@export var rotation_speed: float = 1.15

@onready var _viewport: SubViewport = $ViewportContainer/BlockViewport
@onready var _camera: Camera3D = $ViewportContainer/BlockViewport/PreviewCamera
@onready var _key_light: DirectionalLight3D = $ViewportContainer/BlockViewport/KeyLight
@onready var _fill_light: DirectionalLight3D = $ViewportContainer/BlockViewport/FillLight
@onready var _block_mesh: MeshInstance3D = $ViewportContainer/BlockViewport/BlockMesh
@onready var _count_label: Label = $CountMargin/CountLabel

var block_id: String = ""
var display_name: String = ""
var count: int = 0
var _rendering_active: bool = false


func _ready() -> void:
	if _camera != null:
		_camera.position = Vector3(0.0, 1.44, 3.24)
		_camera.look_at(Vector3.ZERO, Vector3.UP)
	if _key_light != null:
		_key_light.rotation_degrees = Vector3(-35.0, 32.0, 0.0)
	if _fill_light != null:
		_fill_light.rotation_degrees = Vector3(-15.0, -135.0, 0.0)
	if _block_mesh != null:
		_block_mesh.rotation_degrees = Vector3(0.0, 32.0, 0.0)
	set_rendering_active(_rendering_active)


func _process(delta: float) -> void:
	if _rendering_active and _block_mesh != null:
		_block_mesh.rotate_y(delta * rotation_speed)


## Initializes the slot visuals, material, and initial quantity.
func setup(
	p_block_id: String,
	p_display_name: String,
	p_count: int,
	material: Material,
	fallback_color: Color,
	slot_style: StyleBox,
	count_font: Font = null
) -> void:
	block_id = p_block_id
	display_name = p_display_name
	apply_theme(slot_style, count_font)

	if _block_mesh != null:
		if material != null:
			_block_mesh.material_override = material
		else:
			var fallback_mat := StandardMaterial3D.new()
			fallback_mat.albedo_color = fallback_color
			fallback_mat.roughness = 0.85
			_block_mesh.material_override = fallback_mat

	set_count(p_count, false)


## Applies theme overrides for the slot frame and quantity label.
func apply_theme(slot_style: StyleBox, count_font: Font = null) -> void:
	if slot_style != null:
		add_theme_stylebox_override("panel", slot_style)
	if count_font != null and _count_label != null:
		_count_label.add_theme_font_override("font", count_font)


## Updates the displayed block quantity and tooltip, playing a pop tween on increase.
func set_count(new_count: int, animate_increase: bool = true) -> void:
	var increased: bool = animate_increase and new_count > count
	count = new_count
	if _count_label != null:
		_count_label.text = str(count)
	tooltip_text = "%s\nQuantidade: %d" % [display_name, count]

	if increased and is_inside_tree() and _count_label != null:
		_count_label.pivot_offset = _count_label.size * 0.5
		_count_label.scale = Vector2(1.28, 1.28)
		var tw := _count_label.create_tween()
		tw.tween_property(_count_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Enables or disables SubViewport rendering and spin animation for performance.
func set_rendering_active(active: bool) -> void:
	_rendering_active = active
	set_process(active)
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
