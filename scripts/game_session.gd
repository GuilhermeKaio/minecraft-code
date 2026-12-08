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
const MIN_BG_LAYER_COUNT: int = 4
const MAX_BG_LAYER_COUNT: int = 256
const MIN_RENDER_SCALE_3D: float = 0.5
const MAX_RENDER_SCALE_3D: float = 1.0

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
var user_settings_path: String = USER_SETTINGS_PATH
var pending_tutorial_chapter_idx: int = -1
var pending_tutorial_task_idx: int = -1


func _ready() -> void:
	load_user_settings()


## Returns true when Creative (sandbox) mode is active.
func is_creative_mode() -> bool:
	return current_mode == GameMode.CREATIVE


## Returns true when Tutorial (guided levels) mode is active.
func is_tutorial_mode() -> bool:
	return current_mode == GameMode.TUTORIAL


## Returns true when Portuguese is the active MiniScript code language.
func is_portuguese_code() -> bool:
	return code_language == MiniScriptLanguage.CodeLanguage.PT


## Updates the active MiniScript code language, optionally persists it, and notifies listeners.
func set_code_language(lang: int, emit_sig: bool = true, persist: bool = true) -> void:
	var normalized: int = MiniScriptLanguage.CodeLanguage.EN if lang == MiniScriptLanguage.CodeLanguage.EN else MiniScriptLanguage.CodeLanguage.PT
	var changed: bool = (code_language != normalized)
	code_language = normalized
	if persist:
		save_user_settings()
	if emit_sig and changed:
		code_language_changed.emit(code_language)


## Loads persisted editor and video settings from disk.
func load_user_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(user_settings_path) != OK:
		return
	var saved_lang: int = int(cfg.get_value("editor", "code_language", MiniScriptLanguage.CodeLanguage.PT))
	code_language = MiniScriptLanguage.CodeLanguage.EN if saved_lang == MiniScriptLanguage.CodeLanguage.EN else MiniScriptLanguage.CodeLanguage.PT

	if cfg.has_section("video"):
		var saved_preset: int = clampi(
			int(cfg.get_value("video", "quality_preset", QualityPreset.MEDIUM)),
			QualityPreset.LOW,
			QualityPreset.CUSTOM
		)
		if QUALITY_PRESETS.has(saved_preset):
			apply_quality_preset(saved_preset, false, false)
		else:
			var saved_shadows: bool = bool(cfg.get_value("video", "shadows_enabled", true))
			var saved_bg_layers: int = int(cfg.get_value("video", "bg_layer_count", 24))
			var saved_scale: float = float(cfg.get_value("video", "render_scale_3d", 1.0))
			set_graphics_settings(QualityPreset.CUSTOM, saved_shadows, saved_bg_layers, saved_scale, false, false)
	else:
		apply_quality_preset(QualityPreset.MEDIUM, false, false)


## Saves editor and video settings to disk while preserving unrelated sections.
func save_user_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(user_settings_path)
	cfg.set_value("editor", "code_language", code_language)
	cfg.set_value("video", "quality_preset", quality_preset)
	cfg.set_value("video", "shadows_enabled", shadows_enabled)
	cfg.set_value("video", "bg_layer_count", bg_layer_count)
	cfg.set_value("video", "render_scale_3d", render_scale_3d)
	cfg.save(user_settings_path)


## Applies a named video quality preset (`LOW`, `MEDIUM`, `HIGH`).
func apply_quality_preset(preset_idx: int, emit_sig: bool = true, persist: bool = true) -> void:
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
	if persist:
		save_user_settings()
	if emit_sig:
		graphics_settings_changed.emit()


## Updates individual video settings and optionally persists and notifies active scenes.
func set_graphics_settings(
	preset_idx: int,
	shadows: bool,
	bg_layers: int,
	scale_3d: float,
	emit_sig: bool = true,
	persist: bool = true
) -> void:
	quality_preset = clampi(preset_idx, QualityPreset.LOW, QualityPreset.CUSTOM)
	shadows_enabled = shadows
	bg_layer_count = clampi(bg_layers, MIN_BG_LAYER_COUNT, MAX_BG_LAYER_COUNT)
	render_scale_3d = clampf(scale_3d, MIN_RENDER_SCALE_3D, MAX_RENDER_SCALE_3D)
	if QUALITY_PRESETS.has(quality_preset):
		var cfg: Dictionary = QUALITY_PRESETS[quality_preset]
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
	if persist:
		save_user_settings()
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


## Switches to Tutorial mode (optionally targeting a specific chapter/task) and loads the gameplay scene.
func start_tutorial(chapter_idx: int = -1, task_idx: int = -1) -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	current_mode = GameMode.TUTORIAL
	pending_tutorial_chapter_idx = chapter_idx
	pending_tutorial_task_idx = task_idx
	_change_scene(GAMEPLAY_SCENE_PATH)


## Returns and clears any pending Tutorial chapter/task target selected from the Main Menu.
func consume_pending_tutorial_target() -> Dictionary:
	if pending_tutorial_chapter_idx < 0:
		return {}
	var target: Dictionary = {
		"chapter_idx": pending_tutorial_chapter_idx,
		"task_idx": maxi(0, pending_tutorial_task_idx),
	}
	pending_tutorial_chapter_idx = -1
	pending_tutorial_task_idx = -1
	return target


## Switches to Creative mode and loads the gameplay scene.
func start_creative() -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	pending_tutorial_chapter_idx = -1
	pending_tutorial_task_idx = -1
	current_mode = GameMode.CREATIVE
	_change_scene(GAMEPLAY_SCENE_PATH)


## Returns to the main menu scene.
func return_to_main_menu() -> void:
	var tm := _get_transition_manager()
	if tm != null and tm.is_transitioning():
		return
	pending_tutorial_chapter_idx = -1
	pending_tutorial_task_idx = -1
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
