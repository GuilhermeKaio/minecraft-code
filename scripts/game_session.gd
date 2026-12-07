extends Node
## Global session controller managing active game mode, top-level scene navigation, and video quality settings.

signal graphics_settings_changed
signal code_language_changed(language: int)

enum GameMode {
	TUTORIAL,
	CREATIVE,
}

enum QualityPreset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
	CUSTOM = 3,
}

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const GAMEPLAY_SCENE_PATH: String = "res://scenes/main.tscn"
const USER_SETTINGS_PATH: String = "user://user_settings.cfg"

const QUALITY_PRESETS: Dictionary = {
	QualityPreset.LOW: {
		"shadows_enabled": false,
		"bg_layer_count": 12,
		"render_scale_3d": 0.80,
		"chunk_load_radius": 3,
		"chunk_unload_radius": 5,
	},
	QualityPreset.MEDIUM: {
		"shadows_enabled": true,
		"bg_layer_count": 24,
		"render_scale_3d": 1.00,
		"chunk_load_radius": 4,
		"chunk_unload_radius": 6,
	},
	QualityPreset.HIGH: {
		"shadows_enabled": true,
		"bg_layer_count": 64,
		"render_scale_3d": 1.00,
		"chunk_load_radius": 5,
		"chunk_unload_radius": 7,
	},
}

var current_mode: GameMode = GameMode.CREATIVE
var code_language: int = MiniScriptLanguage.CodeLanguage.PT
var quality_preset: int = QualityPreset.MEDIUM
var shadows_enabled: bool = true
var bg_layer_count: int = 24
var render_scale_3d: float = 1.00
var chunk_load_radius: int = 4
var chunk_unload_radius: int = 6


func _ready() -> void:
	_load_user_settings()


## Returns true when Creative (sandbox) mode is active.
func is_creative_mode() -> bool:
	return current_mode == GameMode.CREATIVE


## Returns true when Tutorial (guided levels) mode is active.
func is_tutorial_mode() -> bool:
	return current_mode == GameMode.TUTORIAL


## Returns true when Portuguese is the active MiniScript code language.
func is_portuguese_code() -> bool:
	return code_language == MiniScriptLanguage.CodeLanguage.PT


## Updates the active MiniScript code language, persists it, and notifies listeners.
func set_code_language(lang: int, emit_sig: bool = true) -> void:
	var normalized: int = MiniScriptLanguage.CodeLanguage.EN if lang == MiniScriptLanguage.CodeLanguage.EN else MiniScriptLanguage.CodeLanguage.PT
	var changed: bool = (code_language != normalized)
	code_language = normalized
	_save_user_settings()
	if emit_sig and changed:
		code_language_changed.emit(code_language)


func _load_user_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(USER_SETTINGS_PATH) != OK:
		return
	var saved_lang: int = int(cfg.get_value("editor", "code_language", MiniScriptLanguage.CodeLanguage.PT))
	code_language = MiniScriptLanguage.CodeLanguage.EN if saved_lang == MiniScriptLanguage.CodeLanguage.EN else MiniScriptLanguage.CodeLanguage.PT


func _save_user_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(USER_SETTINGS_PATH)
	cfg.set_value("editor", "code_language", code_language)
	cfg.save(USER_SETTINGS_PATH)


## Applies a named video quality preset (`LOW`, `MEDIUM`, `HIGH`).
func apply_quality_preset(preset_idx: int, emit_sig: bool = true) -> void:
	if QUALITY_PRESETS.has(preset_idx):
		var cfg: Dictionary = QUALITY_PRESETS[preset_idx]
		quality_preset = preset_idx
		shadows_enabled = bool(cfg["shadows_enabled"])
		bg_layer_count = int(cfg["bg_layer_count"])
		render_scale_3d = float(cfg["render_scale_3d"])
		chunk_load_radius = int(cfg["chunk_load_radius"])
		chunk_unload_radius = int(cfg["chunk_unload_radius"])
	else:
		quality_preset = QualityPreset.CUSTOM
	if emit_sig:
		graphics_settings_changed.emit()


## Updates individual video settings and optionally notifies active scenes.
func set_graphics_settings(
	preset_idx: int,
	shadows: bool,
	bg_layers: int,
	scale_3d: float,
	emit_sig: bool = true
) -> void:
	quality_preset = preset_idx
	shadows_enabled = shadows
	bg_layer_count = clampi(bg_layers, 4, 64)
	render_scale_3d = clampf(scale_3d, 0.5, 1.0)
	if QUALITY_PRESETS.has(preset_idx):
		var cfg: Dictionary = QUALITY_PRESETS[preset_idx]
		chunk_load_radius = int(cfg["chunk_load_radius"])
		chunk_unload_radius = int(cfg["chunk_unload_radius"])
	elif bg_layer_count <= 14:
		chunk_load_radius = 3
		chunk_unload_radius = 5
	elif bg_layer_count <= 32:
		chunk_load_radius = 4
		chunk_unload_radius = 6
	else:
		chunk_load_radius = 5
		chunk_unload_radius = 7
	if emit_sig:
		graphics_settings_changed.emit()


## Applies 3D render scaling to the provided Viewport while keeping 2D UI crisp.
func apply_viewport_settings(vp: Viewport) -> void:
	if vp == null:
		return
	if render_scale_3d >= 0.999:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		vp.scaling_3d_scale = render_scale_3d


## Switches to Tutorial mode and loads the gameplay scene.
func start_tutorial() -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	current_mode = GameMode.TUTORIAL
	_change_scene(GAMEPLAY_SCENE_PATH)


## Switches to Creative mode and loads the gameplay scene.
func start_creative() -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	current_mode = GameMode.CREATIVE
	_change_scene(GAMEPLAY_SCENE_PATH)


## Returns to the main menu scene.
func return_to_main_menu() -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	_change_scene(MAIN_MENU_SCENE_PATH)


func _get_transition_manager() -> Node:
	return get_node_or_null("/root/TransitionManager")


func _change_scene(scene_path: String) -> void:
	var tm := _get_transition_manager()
	if tm != null:
		tm.change_scene(scene_path)
		return
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	tree.change_scene_to_file(scene_path)
