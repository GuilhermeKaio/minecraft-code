class_name OreTunerPanel
extends PanelContainer
## Temporary live calibration panel for OreDensityRule and CaveConfig parameters with .tres saving.

signal rules_modified
signal caves_modified
signal shading_modified

var _terrain_cfg: TerrainConfig = null
var _rules: Array[OreDensityRule] = []
var _cave_cfg: CaveConfig = null
var _selected_idx: int = 0
var _syncing: bool = false

@onready var _title_label: Label = $VBox/HeaderRow/TitleLabel
@onready var _ore_select: OptionButton = $VBox/HeaderRow/OreSelect
@onready var _ore_grid: GridContainer = $VBox/ParamsGrid
@onready var _cave_grid: GridContainer = $VBox/CaveParamsGrid
@onready var _shading_grid: GridContainer = $VBox/ShadingParamsGrid

# Ore controls
@onready var _freq_spin: SpinBox = $VBox/ParamsGrid/FrequencySpin
@onready var _threshold_spin: SpinBox = $VBox/ParamsGrid/ThresholdSpin
@onready var _chance_spin: SpinBox = $VBox/ParamsGrid/ChanceSpin
@onready var _exponent_spin: SpinBox = $VBox/ParamsGrid/ExponentSpin
@onready var _vein_min_spin: SpinBox = $VBox/ParamsGrid/VeinRangeRow/VeinMinSpin
@onready var _vein_max_spin: SpinBox = $VBox/ParamsGrid/VeinRangeRow/VeinMaxSpin
@onready var _spacing_spin: SpinBox = $VBox/ParamsGrid/SpacingSpin
@onready var _min_y_spin: SpinBox = $VBox/ParamsGrid/YRangeRow/MinYSpin
@onready var _max_y_spin: SpinBox = $VBox/ParamsGrid/YRangeRow/MaxYSpin
@onready var _surface_depth_spin: SpinBox = $VBox/ParamsGrid/SurfaceDepthSpin
@onready var _min_guaranteed_spin: SpinBox = $VBox/ParamsGrid/MinGuaranteedSpin

# Cave controls
@onready var _enable_caves_check: CheckBox = $VBox/CaveParamsGrid/EnableCavesCheck
@onready var _tunnel_freq_spin: SpinBox = $VBox/CaveParamsGrid/TunnelFreqSpin
@onready var _tunnel_thresh_spin: SpinBox = $VBox/CaveParamsGrid/TunnelThreshSpin
@onready var _vstretch_spin: SpinBox = $VBox/CaveParamsGrid/VStretchSpin
@onready var _zscale_spin: SpinBox = $VBox/CaveParamsGrid/ZScaleSpin
@onready var _enable_chambers_check: CheckBox = $VBox/CaveParamsGrid/EnableChambersCheck
@onready var _chamber_thresh_spin: SpinBox = $VBox/CaveParamsGrid/ChamberThreshSpin
@onready var _roof_cover_spin: SpinBox = $VBox/CaveParamsGrid/RoofCoverSpin
@onready var _bg_carve_spin: SpinBox = $VBox/CaveParamsGrid/BgCarveSpin
@onready var _ore_bonus_spin: SpinBox = $VBox/CaveParamsGrid/OreBonusSpin

# Shading & Fog controls
@onready var _cave_darken_near_spin: SpinBox = $VBox/ShadingParamsGrid/CaveDarkenNearSpin
@onready var _cave_darken_far_spin: SpinBox = $VBox/ShadingParamsGrid/CaveDarkenFarSpin
@onready var _bedrock_darken_spin: SpinBox = $VBox/ShadingParamsGrid/BedrockDarkenSpin
@onready var _cave_fog_spin: SpinBox = $VBox/ShadingParamsGrid/CaveFogSpin
@onready var _surface_fog_spin: SpinBox = $VBox/ShadingParamsGrid/SurfaceFogSpin
@onready var _transition_depth_spin: SpinBox = $VBox/ShadingParamsGrid/TransitionDepthSpin

@onready var _stats_label: Label = $VBox/StatsLabel
@onready var _save_btn: Button = $VBox/FooterRow/SaveBtn
@onready var _close_btn: Button = $VBox/FooterRow/CloseBtn


func _ready() -> void:
	_ore_select.item_selected.connect(_on_ore_selected)
	for sp: SpinBox in [
		_freq_spin, _threshold_spin, _chance_spin, _exponent_spin,
		_vein_min_spin, _vein_max_spin, _spacing_spin,
		_min_y_spin, _max_y_spin, _surface_depth_spin, _min_guaranteed_spin
	]:
		sp.value_changed.connect(_on_param_changed)

	_enable_caves_check.toggled.connect(_on_cave_toggle_changed)
	_enable_chambers_check.toggled.connect(_on_cave_toggle_changed)
	for csp: SpinBox in [
		_tunnel_freq_spin, _tunnel_thresh_spin, _vstretch_spin, _zscale_spin,
		_chamber_thresh_spin, _roof_cover_spin, _bg_carve_spin, _ore_bonus_spin
	]:
		csp.value_changed.connect(_on_cave_param_changed)

	for ssp: SpinBox in [
		_cave_darken_near_spin, _cave_darken_far_spin, _bedrock_darken_spin,
		_cave_fog_spin, _surface_fog_spin, _transition_depth_spin
	]:
		ssp.value_changed.connect(_on_shading_param_changed)

	_save_btn.pressed.connect(_on_save_pressed)
	_close_btn.pressed.connect(func() -> void: visible = false)


## Binds active ore density rules to the tuner UI (without a cave config).
func bind_rules(rules: Array[OreDensityRule]) -> void:
	bind_config(null, rules, null)


## Binds TerrainConfig, ore density rules, and CaveConfig to the tuner UI.
func bind_config(terrain_cfg: TerrainConfig, rules: Array[OreDensityRule], cave_cfg: CaveConfig) -> void:
	_terrain_cfg = terrain_cfg
	_rules = rules
	_cave_cfg = cave_cfg
	_syncing = true
	_ore_select.clear()
	for r: OreDensityRule in _rules:
		if r != null:
			_ore_select.add_item("%s (%s)" % [r.display_name, r.block_id])
	if _cave_cfg != null:
		_ore_select.add_item("Cavernas (3D)")
		_ore_select.add_item("Sombreamento / Fog")
	_selected_idx = clampi(_selected_idx, 0, maxi(0, _ore_select.item_count - 1))
	if _ore_select.item_count > 0:
		_ore_select.select(_selected_idx)
	_syncing = false
	_load_selected_entry_to_ui()


## Updates the live chunk telemetry, cave & ore block/vein count summary text.
func update_stats(
	ore_counts: Dictionary,
	vein_counts: Dictionary,
	cave_stats: Dictionary = {},
	chunk_telemetry: Dictionary = {}
) -> void:
	if _stats_label == null:
		return
	var parts: PackedStringArray = PackedStringArray()
	if bool(chunk_telemetry.get("is_infinite", false)):
		var loaded_cnt: int = int(chunk_telemetry.get("loaded_count", 0))
		var queued_cnt: int = int(chunk_telemetry.get("pending_count", 0)) + int(chunk_telemetry.get("queued_count", 0))
		var origin_x: int = int(chunk_telemetry.get("origin_offset_x", 0))
		parts.append("Chunks: %d (+%d fila) • OriginX: %d" % [loaded_cnt, queued_cnt, origin_x])
	if not cave_stats.is_empty():
		parts.append("Cavernas: %d FG / %d BG" % [
			int(cave_stats.get("fg_carved_count", 0)),
			int(cave_stats.get("bg_carved_count", 0)),
		])
	for r: OreDensityRule in _rules:
		if r == null:
			continue
		var cnt: int = int(ore_counts.get(r.block_id, 0))
		var vcnt: int = int(vein_counts.get(r.block_id, 0))
		parts.append("%s: %d (%dv)" % [r.display_name, cnt, vcnt])
	_stats_label.text = " • ".join(parts) if not parts.is_empty() else "Sem minérios gerados."


## Applies palette and Kenney UI styles from main_poc.gd.
func apply_theme_styles(p: Dictionary, panel_box: StyleBox, style_btn_fn: Callable, line_normal: StyleBox, line_focus: StyleBox) -> void:
	add_theme_stylebox_override("panel", panel_box)
	_title_label.add_theme_color_override("font_color", p["text_primary"])
	_stats_label.add_theme_color_override("font_color", p["accent"])
	for grid: GridContainer in [_ore_grid, _cave_grid, _shading_grid]:
		for child: Node in grid.get_children():
			if child is Label:
				(child as Label).add_theme_color_override("font_color", p["text_secondary"])
			elif child is CheckBox:
				var cb := child as CheckBox
				cb.add_theme_color_override("font_color", p["text_primary"])
				cb.add_theme_color_override("font_hover_color", p["text_primary"])
				cb.add_theme_color_override("font_pressed_color", p["text_primary"])
				cb.add_theme_color_override("font_focus_color", p["text_primary"])
	style_btn_fn.call(_ore_select, false, false)
	style_btn_fn.call(_save_btn, true, false)
	style_btn_fn.call(_close_btn, false, false)
	for sp: SpinBox in [
		_freq_spin, _threshold_spin, _chance_spin, _exponent_spin,
		_vein_min_spin, _vein_max_spin, _spacing_spin,
		_min_y_spin, _max_y_spin, _surface_depth_spin, _min_guaranteed_spin,
		_tunnel_freq_spin, _tunnel_thresh_spin, _vstretch_spin, _zscale_spin,
		_chamber_thresh_spin, _roof_cover_spin, _bg_carve_spin, _ore_bonus_spin,
		_cave_darken_near_spin, _cave_darken_far_spin, _bedrock_darken_spin,
		_cave_fog_spin, _surface_fog_spin, _transition_depth_spin
	]:
		var le: LineEdit = sp.get_line_edit()
		if le != null:
			le.add_theme_stylebox_override("normal", line_normal)
			le.add_theme_stylebox_override("focus", line_focus)
			le.add_theme_color_override("font_color", p["text_primary"])
			le.add_theme_color_override("caret_color", p["accent"])


func _get_selected_mode() -> String:
	if _cave_cfg != null:
		if _selected_idx == _rules.size():
			return "cave"
		if _selected_idx == _rules.size() + 1:
			return "shading"
	return "ore"


func _is_cave_mode_selected() -> bool:
	return _get_selected_mode() == "cave"


func _get_current_rule() -> OreDensityRule:
	if _selected_idx >= 0 and _selected_idx < _rules.size():
		return _rules[_selected_idx]
	return null


func _load_selected_entry_to_ui() -> void:
	var mode: String = _get_selected_mode()
	_ore_grid.visible = (mode == "ore")
	_cave_grid.visible = (mode == "cave")
	_shading_grid.visible = (mode == "shading")

	if mode == "cave":
		_title_label.text = "CALIBRAR CAVERNAS (TEMP)"
		_load_cave_config_to_ui()
		return
	if mode == "shading":
		_title_label.text = "SOMBREAMENTO / FOG (TEMP)"
		_load_shading_config_to_ui()
		return
	_title_label.text = "CALIBRAR MINÉRIOS (TEMP)"

	var rule: OreDensityRule = _get_current_rule()
	if rule == null:
		return
	_syncing = true
	if rule.density_noise == null:
		rule.density_noise = rule.create_density_noise(0)
	_freq_spin.value = rule.density_noise.frequency
	_threshold_spin.value = rule.min_density_threshold
	_chance_spin.value = rule.spawn_chance_at_peak
	_exponent_spin.value = rule.density_exponent
	_vein_min_spin.value = float(rule.min_vein_size)
	_vein_max_spin.value = float(rule.max_vein_size)
	_spacing_spin.value = float(rule.min_vein_spacing)
	_min_y_spin.value = float(rule.min_y)
	_max_y_spin.value = float(rule.max_y)
	_surface_depth_spin.value = float(rule.min_depth_below_surface)
	_min_guaranteed_spin.value = float(rule.min_guaranteed_blocks)
	_syncing = false


func _load_cave_config_to_ui() -> void:
	if _cave_cfg == null:
		return
	_syncing = true
	if _cave_cfg.tunnel_noise == null:
		_cave_cfg.tunnel_noise = _cave_cfg.create_tunnel_noise(0)
	_enable_caves_check.button_pressed = _terrain_cfg.enable_caves if _terrain_cfg != null else true
	_tunnel_freq_spin.value = _cave_cfg.tunnel_noise.frequency
	_tunnel_thresh_spin.value = _cave_cfg.tunnel_threshold
	_vstretch_spin.value = _cave_cfg.vertical_stretch
	_zscale_spin.value = _cave_cfg.z_scale
	_enable_chambers_check.button_pressed = _cave_cfg.enable_chambers
	_chamber_thresh_spin.value = _cave_cfg.chamber_threshold
	_roof_cover_spin.value = float(_cave_cfg.min_surface_cover)
	_bg_carve_spin.value = float(_cave_cfg.carve_bg_layers)
	_ore_bonus_spin.value = _cave_cfg.cave_wall_ore_bonus
	_syncing = false


func _load_shading_config_to_ui() -> void:
	if _cave_cfg == null:
		return
	_syncing = true
	_cave_darken_near_spin.value = _cave_cfg.cave_darken_near
	_cave_darken_far_spin.value = _cave_cfg.cave_darken_far
	_bedrock_darken_spin.value = _cave_cfg.cave_bedrock_darken
	_cave_fog_spin.value = _cave_cfg.cave_fog_strength
	_surface_fog_spin.value = _cave_cfg.surface_fog_strength
	_transition_depth_spin.value = _cave_cfg.cave_transition_depth
	_syncing = false


func _on_ore_selected(idx: int) -> void:
	if _syncing:
		return
	_selected_idx = idx
	_load_selected_entry_to_ui()


func _on_param_changed(_val: float) -> void:
	if _syncing or _get_selected_mode() != "ore":
		return
	var rule: OreDensityRule = _get_current_rule()
	if rule == null:
		return
	if rule.density_noise == null:
		rule.density_noise = rule.create_density_noise(0)

	rule.density_noise.frequency = float(_freq_spin.value)
	rule.min_density_threshold = float(_threshold_spin.value)
	rule.spawn_chance_at_peak = float(_chance_spin.value)
	rule.density_exponent = float(_exponent_spin.value)

	var v_min: int = int(round(_vein_min_spin.value))
	var v_max: int = maxi(v_min, int(round(_vein_max_spin.value)))
	var y_min: int = int(round(_min_y_spin.value))
	var y_max: int = maxi(y_min, int(round(_max_y_spin.value)))
	if v_max != int(round(_vein_max_spin.value)) or y_max != int(round(_max_y_spin.value)):
		_syncing = true
		_vein_max_spin.value = float(v_max)
		_max_y_spin.value = float(y_max)
		_syncing = false

	rule.min_vein_size = v_min
	rule.max_vein_size = v_max
	rule.min_vein_spacing = int(round(_spacing_spin.value))
	rule.min_y = y_min
	rule.max_y = y_max
	rule.min_depth_below_surface = int(round(_surface_depth_spin.value))
	rule.min_guaranteed_blocks = int(round(_min_guaranteed_spin.value))

	rules_modified.emit()


func _on_cave_toggle_changed(_pressed: bool) -> void:
	_on_cave_param_changed(0.0)


func _on_cave_param_changed(_val: float) -> void:
	if _syncing or _cave_cfg == null or _get_selected_mode() != "cave":
		return
	if _cave_cfg.tunnel_noise == null:
		_cave_cfg.tunnel_noise = _cave_cfg.create_tunnel_noise(0)
	if _terrain_cfg != null:
		_terrain_cfg.enable_caves = _enable_caves_check.button_pressed
	_cave_cfg.tunnel_noise.frequency = float(_tunnel_freq_spin.value)
	_cave_cfg.tunnel_threshold = float(_tunnel_thresh_spin.value)
	_cave_cfg.vertical_stretch = float(_vstretch_spin.value)
	_cave_cfg.z_scale = float(_zscale_spin.value)
	_cave_cfg.enable_chambers = _enable_chambers_check.button_pressed
	_cave_cfg.chamber_threshold = float(_chamber_thresh_spin.value)
	_cave_cfg.min_surface_cover = int(round(_roof_cover_spin.value))
	_cave_cfg.carve_bg_layers = int(round(_bg_carve_spin.value))
	_cave_cfg.cave_wall_ore_bonus = float(_ore_bonus_spin.value)
	caves_modified.emit()


func _on_shading_param_changed(_val: float) -> void:
	if _syncing or _cave_cfg == null or _get_selected_mode() != "shading":
		return
	_cave_cfg.cave_darken_near = float(_cave_darken_near_spin.value)
	_cave_cfg.cave_darken_far = float(_cave_darken_far_spin.value)
	_cave_cfg.cave_bedrock_darken = float(_bedrock_darken_spin.value)
	_cave_cfg.cave_fog_strength = float(_cave_fog_spin.value)
	_cave_cfg.surface_fog_strength = float(_surface_fog_spin.value)
	_cave_cfg.cave_transition_depth = float(_transition_depth_spin.value)
	shading_modified.emit()


func _on_save_pressed() -> void:
	var saved_ores: int = 0
	for r: OreDensityRule in _rules:
		if r == null:
			continue
		var path: String = r.resource_path
		if path.is_empty():
			path = "res://resources/ores/%s_density.tres" % r.block_id
		if ResourceSaver.save(r, path) == OK:
			saved_ores += 1
	var saved_cave: bool = false
	if _cave_cfg != null:
		var cpath: String = _cave_cfg.resource_path
		if cpath.is_empty():
			cpath = CaveGenerator.DEFAULT_CAVE_CONFIG_PATH
		saved_cave = (ResourceSaver.save(_cave_cfg, cpath) == OK)
	_stats_label.text = "Salvo %d minério(s)%s!" % [
		saved_ores,
		" + Cavernas 3D" if saved_cave else ""
	]
