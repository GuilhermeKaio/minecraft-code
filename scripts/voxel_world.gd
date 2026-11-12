class_name VoxelWorld
extends Node3D

signal world_changed
signal block_broken(pos: Vector2i, block_type: String)

const WORLD_WIDTH: int = 112
const WORLD_HEIGHT: int = 64
const BASE_SURFACE_Y: int = 28
const SPAWN_POS: Vector2i = Vector2i(WORLD_WIDTH / 2, BASE_SURFACE_Y + 1)

const BLOCK_COLORS: Dictionary = {
	"bedrock": Color(0.14, 0.16, 0.20),
	"stone": Color(0.48, 0.52, 0.58),
	"dirt": Color(0.55, 0.36, 0.24),
	"grass": Color(0.32, 0.68, 0.34),
	"wood": Color(0.68, 0.45, 0.26),
	"iron": Color(0.84, 0.78, 0.72),
	"gold": Color(0.98, 0.82, 0.22),
	"diamond": Color(0.18, 0.82, 0.92),
}

# Interactive plane (Z = 0) and background wall plane (Z = -1)
var _fg_blocks: Dictionary = {} # Vector2i -> String
var _bg_blocks: Dictionary = {} # Vector2i -> String
var _fg_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D
var _bg_nodes: Dictionary = {}  # Vector2i -> MeshInstance3D

var _cube_mesh: BoxMesh
var _particle_mesh: BoxMesh
var _particle_mat: StandardMaterial3D
var _block_shader: Shader
var _fg_materials: Dictionary = {}
var _bg_materials: Dictionary = {}

var _fg_container: Node3D
var _bg_container: Node3D


func _ready() -> void:
	_setup_resources()
	_fg_container = Node3D.new()
	_fg_container.name = "ForegroundLayer"
	add_child(_fg_container)

	_bg_container = Node3D.new()
	_bg_container.name = "BackgroundLayer"
	add_child(_bg_container)

	reset_world()


func _setup_resources() -> void:
	_cube_mesh = BoxMesh.new()
	_cube_mesh.size = Vector3(1.0, 1.0, 1.0)

	_particle_mesh = BoxMesh.new()
	_particle_mesh.size = Vector3(0.18, 0.18, 0.18)

	_particle_mat = StandardMaterial3D.new()
	_particle_mat.vertex_color_use_as_albedo = true
	_particle_mat.roughness = 0.85
	_particle_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	_block_shader = Shader.new()
	_block_shader.code = """
shader_type spatial;

uniform vec4 base_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform vec4 border_color : source_color = vec4(0.1, 0.1, 0.12, 1.0);
uniform float border_width : hint_range(0.0, 0.2) = 0.045;
uniform float top_highlight : hint_range(0.0, 0.5) = 0.0;
uniform bool use_texture = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float tex_brightness : hint_range(0.1, 1.5) = 1.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying float v_is_top;

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = abs(NORMAL);
	v_is_top = step(0.5, NORMAL.y);
}

void fragment() {
	// Project local_pos onto the 2 axes of the current cube face (each ranges -0.5 .. +0.5)
	vec2 face_uv;
	if (v_local_normal.z > 0.5) {
		face_uv = v_local_pos.xy;
	} else if (v_local_normal.x > 0.5) {
		face_uv = v_local_pos.zy;
	} else {
		face_uv = v_local_pos.xz;
	}

	float dist_to_edge = 0.5 - max(abs(face_uv.x), abs(face_uv.y));
	float aa = max(fwidth(dist_to_edge), 0.004);
	float is_border = (border_width > 0.001) ? (1.0 - smoothstep(border_width - aa, border_width + aa, dist_to_edge)) : 0.0;

	vec3 col = base_color.rgb;
	if (use_texture) {
		vec2 tex_uv = clamp(vec2(face_uv.x + 0.5, 0.5 - face_uv.y), 0.0, 1.0);
		// Sub-pixel anti-aliased pixel-art sampling (prevents texel crawling/swimming during zoom)
		vec2 tex_size = vec2(textureSize(albedo_tex, 0));
		vec2 pix = tex_uv * tex_size;
		vec2 seam = floor(pix + 0.5);
		vec2 dudv = max(fwidth(pix), vec2(0.0001));
		pix = seam + clamp((pix - seam) / dudv, -0.5, 0.5);
		col = texture(albedo_tex, pix / tex_size).rgb * tex_brightness;
	}
	if (v_is_top > 0.5) {
		col = mix(col, vec3(1.0), top_highlight);
	}
	ALBEDO = mix(col, border_color.rgb, is_border);
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
"""

	for block_type: String in BLOCK_COLORS.keys():
		var col: Color = BLOCK_COLORS[block_type]
		var has_tex: bool = false

		var fg_mat := ShaderMaterial.new()
		fg_mat.shader = _block_shader
		fg_mat.set_shader_parameter("base_color", col)
		fg_mat.set_shader_parameter("border_color", col.darkened(0.62))
		fg_mat.set_shader_parameter("border_width", 0.045)
		fg_mat.set_shader_parameter("top_highlight", 0.12 if block_type == "grass" else 0.04)
		fg_mat.set_shader_parameter("use_texture", has_tex)
		fg_mat.set_shader_parameter("tex_brightness", 1.0)
		_fg_materials[block_type] = fg_mat

		var bg_col: Color = col.darkened(0.55)
		var bg_mat := ShaderMaterial.new()
		bg_mat.shader = _block_shader
		bg_mat.set_shader_parameter("base_color", bg_col)
		bg_mat.set_shader_parameter("border_color", bg_col.darkened(0.45))
		bg_mat.set_shader_parameter("border_width", 0.04)
		bg_mat.set_shader_parameter("top_highlight", 0.0)
		bg_mat.set_shader_parameter("use_texture", has_tex)
		bg_mat.set_shader_parameter("tex_brightness", 0.45)
		_bg_materials[block_type] = bg_mat


func reset_world() -> void:
	_clear_all_blocks()
	_build_static_sandbox()
	world_changed.emit()


func _clear_all_blocks() -> void:
	for node: MeshInstance3D in _fg_nodes.values():
		node.queue_free()
	for node: MeshInstance3D in _bg_nodes.values():
		node.queue_free()
	_fg_nodes.clear()
	_bg_nodes.clear()
	_fg_blocks.clear()
	_bg_blocks.clear()


func _build_static_sandbox() -> void:
	var sy: int = BASE_SURFACE_Y # 28
	var sx: int = SPAWN_POS.x - 3 # Offset so SPAWN_POS.x aligns with local x = 3

	# 1. Background cave/earth wall (Z = -1) for 2.5D cross-section look
	for x in range(WORLD_WIDTH):
		var lx: int = x - sx
		var bg_top: int = sy + 1
		if lx >= 1 and lx <= 10:
			bg_top = sy + 1
		elif lx >= 11 and lx <= 18:
			bg_top = sy + 3
		elif lx >= 19 and lx < 27:
			bg_top = sy + 2
		else:
			var wave: int = roundi(sin(float(x) * 0.14) * 4.0 + cos(float(x) * 0.06) * 3.0)
			bg_top = clampi(sy + 2 + wave, 12, WORLD_HEIGHT - 6)
		for y in range(bg_top + 1):
			var bg_type: String = "stone"
			if y == 0:
				bg_type = "bedrock"
			elif y == bg_top:
				bg_type = "grass"
			elif y >= bg_top - 2:
				bg_type = "dirt"
			_set_bg_block(Vector2i(x, y), bg_type)

	# 2. Bedrock frame (bottom floor and side walls)
	for x in range(WORLD_WIDTH):
		set_block(Vector2i(x, 0), "bedrock", false)
	for y in range(WORLD_HEIGHT):
		set_block(Vector2i(0, y), "bedrock", false)
		set_block(Vector2i(WORLD_WIDTH - 1, y), "bedrock", false)

	# 3. Main underground & surface terrain (Z = 0)
	for x in range(1, WORLD_WIDTH - 1):
		var lx: int = x - sx
		var surface_y: int = sy
		if lx >= 1 and lx <= 7:
			surface_y = sy
		elif lx >= 8 and lx <= 10:
			# Gap / pit to test bridge building (place_right / place_down) or falling
			surface_y = sy - 3
		elif lx == 11:
			surface_y = sy
		elif lx == 12:
			# 1-block step up
			surface_y = sy + 1
		elif lx >= 13 and lx <= 17:
			# Elevated plateau
			surface_y = sy + 1
		elif lx >= 18 and lx <= 26:
			surface_y = sy
		else:
			var hill: int = roundi(sin(float(x) * 0.12) * 3.5 + cos(float(x) * 0.05) * 2.5)
			surface_y = clampi(sy + hill, 16, WORLD_HEIGHT - 8)

		for y in range(1, surface_y + 1):
			var btype: String = "stone"
			if y == surface_y and surface_y >= sy - 1:
				btype = "grass"
			elif y >= surface_y - 2 and surface_y >= sy - 1:
				btype = "dirt"
			set_block(Vector2i(x, y), btype, false)

	# 4. Obstacles & test features near center spawn (lx = 1..26):
	# Small wooden pillar / tree trunk at lx = 6
	set_block(Vector2i(sx + 6, sy + 1), "wood", false)
	set_block(Vector2i(sx + 6, sy + 2), "wood", false)

	# Stone wall obstacle on the plateau at lx = 15 (2 blocks high, requires mining or jumping)
	set_block(Vector2i(sx + 15, sy + 2), "stone", false)
	set_block(Vector2i(sx + 15, sy + 3), "stone", false)

	# Floating overhead blocks to test inspect_up() / mine_up()
	set_block(Vector2i(sx + 4, sy + 3), "wood", false)
	set_block(Vector2i(sx + 5, sy + 3), "gold", false)
	set_block(Vector2i(sx + 7, sy + 4), "diamond", false)

	# 5. Ore veins near center spawn (underneath lx = 3..24):
	set_block(Vector2i(sx + 2, sy - 4), "iron", false)
	set_block(Vector2i(sx + 4, sy - 8), "gold", false)
	set_block(Vector2i(sx + 2, sy - 14), "gold", false)
	set_block(Vector2i(sx + 4, sy - 20), "diamond", false)
	set_block(Vector2i(sx + 2, sy - 24), "diamond", false)
	set_block(Vector2i(sx + 4, sy - 1), "iron", false)
	set_block(Vector2i(sx + 5, sy - 1), "gold", false)
	set_block(Vector2i(sx + 5, sy - 2), "gold", false)
	set_block(Vector2i(sx + 6, sy - 2), "iron", false)
	set_block(Vector2i(sx + 7, sy - 1), "iron", false)

	set_block(Vector2i(sx + 13, sy - 2), "iron", false)
	set_block(Vector2i(sx + 14, sy - 2), "gold", false)
	set_block(Vector2i(sx + 14, sy - 3), "gold", false)
	set_block(Vector2i(sx + 15, sy - 3), "diamond", false)
	set_block(Vector2i(sx + 16, sy - 3), "diamond", false)
	set_block(Vector2i(sx + 16, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 17, sy - 2), "gold", false)

	# Underground hollow cave chamber at lx = 20..24
	for cx in range(sx + 20, sx + 25):
		for cy in range(sy - 4, sy - 1):
			set_block(Vector2i(cx, cy), "air", false)
	set_block(Vector2i(sx + 21, sy - 4), "gold", false)
	set_block(Vector2i(sx + 22, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 23, sy - 4), "diamond", false)
	set_block(Vector2i(sx + 24, sy - 3), "gold", false)

	# 6. Extended 4x world features on BOTH left and right sides of the map
	for tx in [10, 22, 36, 48, 84, 96, 105]:
		for ty in range(1, WORLD_HEIGHT - 4):
			if get_block(Vector2i(tx, ty)) == "grass":
				set_block(Vector2i(tx, ty + 1), "wood", false)
				set_block(Vector2i(tx, ty + 2), "wood", false)
				set_block(Vector2i(tx, ty + 3), "wood", false)
				break

	# Deep underground caverns and ore veins distributed across the 112x64 map
	for ox in range(6, WORLD_WIDTH - 4, 6):
		for oy in range(3, sy - 3, 5):
			var hash_val: int = (ox * 37 + oy * 17) % 10
			var ore_type: String = "iron"
			if oy < 10 and hash_val < 4:
				ore_type = "diamond"
			elif oy < 18 and hash_val < 6:
				ore_type = "gold"
			set_block(Vector2i(ox, oy), ore_type, false)
			set_block(Vector2i(ox + 1, oy), ore_type, false)
			if hash_val % 2 == 0:
				set_block(Vector2i(ox, oy + 1), ore_type, false)

	# Large underground cave pockets on both halves
	for cave_center: Vector2i in [
		Vector2i(18, 16), Vector2i(35, 12), Vector2i(46, 8),
		Vector2i(82, 16), Vector2i(96, 10), Vector2i(64, 7)
	]:
		for dx in range(-4, 5):
			for dy in range(-2, 3):
				if abs(dx) + abs(dy) <= 5:
					var cp := cave_center + Vector2i(dx, dy)
					if cp.x > 1 and cp.x < WORLD_WIDTH - 2 and cp.y > 1:
						set_block(cp, "air", false)
		set_block(cave_center + Vector2i(-1, -2), "diamond", false)
		set_block(cave_center + Vector2i(0, -2), "gold", false)
		set_block(cave_center + Vector2i(1, -2), "diamond", false)


func get_block(pos: Vector2i) -> String:
	if pos.x < 0 or pos.x >= WORLD_WIDTH or pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return "bedrock"
	return _fg_blocks.get(pos, "air")


func is_solid(pos: Vector2i) -> bool:
	return get_block(pos) != "air"


func is_mineable(pos: Vector2i) -> bool:
	var b: String = get_block(pos)
	return b != "air" and b != "bedrock"


func set_block(pos: Vector2i, block_type: String, emit_sig: bool = true) -> bool:
	if pos.x < 0 or pos.x >= WORLD_WIDTH or pos.y < 0 or pos.y >= WORLD_HEIGHT:
		return false

	if _fg_nodes.has(pos):
		var old_node: MeshInstance3D = _fg_nodes[pos]
		old_node.queue_free()
		_fg_nodes.erase(pos)
		_fg_blocks.erase(pos)

	if block_type != "air" and BLOCK_COLORS.has(block_type):
		_fg_blocks[pos] = block_type
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _cube_mesh
		mesh_inst.material_override = _fg_materials[block_type]
		mesh_inst.position = grid_to_world(pos, 0.0)
		_fg_container.add_child(mesh_inst)
		_fg_nodes[pos] = mesh_inst

	if emit_sig:
		world_changed.emit()
	return true


func _set_bg_block(pos: Vector2i, block_type: String) -> void:
	if _bg_nodes.has(pos):
		_bg_nodes[pos].queue_free()
		_bg_nodes.erase(pos)
		_bg_blocks.erase(pos)

	if block_type != "air" and BLOCK_COLORS.has(block_type):
		_bg_blocks[pos] = block_type
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _cube_mesh
		mesh_inst.material_override = _bg_materials[block_type]
		mesh_inst.position = grid_to_world(pos, -1.0)
		_bg_container.add_child(mesh_inst)
		_bg_nodes[pos] = mesh_inst


func get_block_node(pos: Vector2i) -> MeshInstance3D:
	return _fg_nodes.get(pos, null)


func grid_to_world(pos: Vector2i, z: float = 0.0) -> Vector3:
	return Vector3(float(pos.x), float(pos.y), z)


func world_to_grid(world_pos: Vector3) -> Vector2i:
	return Vector2i(roundi(world_pos.x), roundi(world_pos.y))


func spawn_break_particles(pos: Vector2i, block_type: String) -> void:
	if not is_inside_tree() or block_type == "air":
		return
	block_broken.emit(pos, block_type)
	var col: Color = BLOCK_COLORS.get(block_type, Color(0.6, 0.6, 0.6))
	var particles := CPUParticles3D.new()
	particles.mesh = _particle_mesh
	particles.material_override = _particle_mat
	particles.position = grid_to_world(pos, 0.1)
	particles.one_shot = true
	particles.explosiveness = 0.92
	particles.amount = 12
	particles.lifetime = 0.45
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(0.32, 0.32, 0.32)
	particles.direction = Vector3(0.0, 1.0, 0.35)
	particles.spread = 115.0
	particles.initial_velocity_min = 2.4
	particles.initial_velocity_max = 4.8
	particles.gravity = Vector3(0.0, -14.0, 0.0)
	particles.scale_amount_min = 0.65
	particles.scale_amount_max = 1.15
	particles.color = col
	add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)


func spawn_floating_text(pos: Vector2i, text_str: String, col: Color) -> void:
	if not is_inside_tree():
		return
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.position = grid_to_world(pos, 0.65)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 44
	lbl.pixel_size = 0.0085
	lbl.outline_size = 10
	lbl.modulate = col
	lbl.outline_modulate = Color(0.05, 0.06, 0.08, 1.0)
	add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.95, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(lbl, "outline_modulate:a", 0.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)
