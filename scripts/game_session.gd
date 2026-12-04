extends Node
## Global session controller managing active game mode and top-level scene navigation.

enum GameMode {
	TUTORIAL,
	CREATIVE,
}

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const GAMEPLAY_SCENE_PATH: String = "res://scenes/main.tscn"

var current_mode: GameMode = GameMode.CREATIVE


## Returns true when Creative (sandbox) mode is active.
func is_creative_mode() -> bool:
	return current_mode == GameMode.CREATIVE


## Returns true when Tutorial (guided levels) mode is active.
func is_tutorial_mode() -> bool:
	return current_mode == GameMode.TUTORIAL


## Switches to Tutorial mode and loads the gameplay scene.
func start_tutorial() -> void:
	current_mode = GameMode.TUTORIAL
	_change_scene(GAMEPLAY_SCENE_PATH)


## Switches to Creative mode and loads the gameplay scene.
func start_creative() -> void:
	current_mode = GameMode.CREATIVE
	_change_scene(GAMEPLAY_SCENE_PATH)


## Returns to the main menu scene.
func return_to_main_menu() -> void:
	_change_scene(MAIN_MENU_SCENE_PATH)


func _change_scene(scene_path: String) -> void:
	var tree := get_tree()
	if tree == null:
		return
	tree.paused = false
	tree.change_scene_to_file(scene_path)
