class_name BlockCrackOverlay
extends MeshInstance3D
## Renders 10 discrete Minecraft-style pixel crack stages over a block being mined.

const STAGE_COUNT: int = 10
const TEX_SIZE: int = 16
const CORE_COLOR := Color(0.03, 0.03, 0.04, 0.86)
const EDGE_COLOR := Color(0.06, 0.06, 0.08, 0.52)

# Each fracture arm is an ordered path of 16x16 pixels radiating outward from the center.
const FRACTURE_ARMS: Array = [
	# Arm 0: center to top-left (starts stage 0)
	[Vector2i(7, 7), Vector2i(6, 6), Vector2i(5, 6), Vector2i(5, 5), Vector2i(4, 4), Vector2i(3, 4), Vector2i(2, 3), Vector2i(1, 2), Vector2i(0, 1)],
	# Arm 1: center to bottom-right (starts stage 0)
	[Vector2i(8, 8), Vector2i(9, 8), Vector2i(9, 9), Vector2i(10, 10), Vector2i(11, 10), Vector2i(12, 11), Vector2i(13, 12), Vector2i(14, 13), Vector2i(15, 14)],
	# Arm 2: center to top-right (starts stage 1)
	[Vector2i(8, 7), Vector2i(9, 6), Vector2i(10, 6), Vector2i(11, 5), Vector2i(11, 4), Vector2i(12, 3), Vector2i(13, 2), Vector2i(14, 2), Vector2i(15, 1)],
	# Arm 3: center to bottom-left (starts stage 2)
	[Vector2i(7, 8), Vector2i(6, 9), Vector2i(5, 10), Vector2i(4, 10), Vector2i(3, 11), Vector2i(3, 12), Vector2i(2, 13), Vector2i(1, 14), Vector2i(0, 15)],
	# Arm 4: secondary up-branch (starts stage 3)
	[Vector2i(7, 6), Vector2i(7, 5), Vector2i(8, 4), Vector2i(8, 3), Vector2i(7, 2), Vector2i(7, 1), Vector2i(8, 0)],
	# Arm 5: secondary down-branch (starts stage 4)
	[Vector2i(8, 9), Vector2i(8, 10), Vector2i(7, 11), Vector2i(7, 12), Vector2i(8, 13), Vector2i(8, 14), Vector2i(7, 15)],
	# Arm 6: left fork (starts stage 5)
	[Vector2i(5, 7), Vector2i(4, 7), Vector2i(3, 8), Vector2i(2, 8), Vector2i(1, 7), Vector2i(0, 7)],
	# Arm 7: right fork (starts stage 5)
	[Vector2i(10, 8), Vector2i(11, 8), Vector2i(12, 7), Vector2i(13, 7), Vector2i(14, 8), Vector2i(15, 8)],
	# Arm 8: upper-left secondary fork (starts stage 6)
	[Vector2i(5, 5), Vector2i(4, 2), Vector2i(3, 2), Vector2i(2, 1), Vector2i(1, 0)],
	# Arm 9: lower-right secondary fork (starts stage 7)
	[Vector2i(11, 10), Vector2i(12, 13), Vector2i(13, 14), Vector2i(14, 15)],
]

const ARM_START_STAGES: Array[int] = [0, 0, 1, 2, 3, 4, 5, 5, 6, 7]

static var _stage_materials: Array[StandardMaterial3D] = []

var _current_stage: int = -1


func _ready() -> void:
	_ensure_stage_materials()
	visible = false


static func _ensure_stage_materials() -> void:
	if not _stage_materials.is_empty():
		return
	for stage: int in range(STAGE_COUNT):
		var tex: ImageTexture = _build_stage_texture(stage)
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.cull_mode = BaseMaterial3D.CULL_BACK
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3(0.5, 0.5, 0.5)
		mat.uv1_triplanar_sharpness = 150.0
		mat.render_priority = 1
		_stage_materials.append(mat)


static func _build_stage_texture(stage: int) -> ImageTexture:
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))

	var core_pixels: Dictionary = {}
	for arm_idx: int in range(FRACTURE_ARMS.size()):
		var start_stage: int = ARM_START_STAGES[arm_idx]
		if stage < start_stage:
			continue
		var arm: Array = FRACTURE_ARMS[arm_idx]
		var span: float = float(STAGE_COUNT - start_stage)
		var frac: float = clampf(float(stage - start_stage + 1) / maxf(span, 1.0), 0.0, 1.0)
		var count: int = maxi(1, int(ceil(frac * float(arm.size()))))
		for i: int in range(mini(count, arm.size())):
			var px: Vector2i = arm[i]
			core_pixels[px] = true
			# Thicken inner segments at higher crack stages
			if stage >= 6 and i < 4:
				var neighbor := Vector2i(clampi(px.x + (1 if (i % 2 == 0) else -1), 0, TEX_SIZE - 1), px.y)
				core_pixels[neighbor] = true

	# Shattered center core in late stages
	if stage >= 8:
		for cx: int in range(6, 10):
			for cy: int in range(6, 10):
				if stage == 9 or ((cx + cy) % 2 == 0):
					core_pixels[Vector2i(cx, cy)] = true

	# Soft edge shadow pixels adjacent to core fracture pixels
	for px: Vector2i in core_pixels.keys():
		for offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = px + offset
			if n.x >= 0 and n.x < TEX_SIZE and n.y >= 0 and n.y < TEX_SIZE:
				if not core_pixels.has(n):
					img.set_pixelv(n, EDGE_COLOR)

	# Paint core fracture pixels on top
	for px: Vector2i in core_pixels.keys():
		img.set_pixelv(px, CORE_COLOR)

	return ImageTexture.create_from_image(img)


## Updates the discrete crack stage (0..9) from normalized progress in [0.0, 1.0).
func set_progress(normalized_progress: float) -> void:
	_ensure_stage_materials()
	var clamped: float = clampf(normalized_progress, 0.0, 0.9999)
	var next_stage: int = clampi(int(floor(clamped * float(STAGE_COUNT))), 0, STAGE_COUNT - 1)
	if not visible:
		visible = true
	if next_stage != _current_stage:
		_current_stage = next_stage
		material_override = _stage_materials[_current_stage]


## Rotates the overlay in 90-degree increments so adjacent blocks vary visually.
func set_crack_seed(seed_value: float) -> void:
	rotation_degrees.z = float(posmod(int(seed_value), 4)) * 90.0


## Returns the currently active stage (0..9), or -1 if inactive.
func get_stage() -> int:
	return _current_stage


## Hides the overlay and resets the cached stage.
func reset_overlay() -> void:
	_current_stage = -1
	visible = false
