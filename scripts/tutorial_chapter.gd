class_name TutorialChapter
extends Resource
## Defines a Tutorial chapter with its shared world setup and ordered list of sequential TutorialTasks.

@export_group("Identity")
@export var chapter_id: String = "chapter_01"
@export var title: String = "01 / Capítulo"
@export_multiline var summary: String = ""
@export_multiline var summary_pt: String = ""

@export_group("World Setup")
@export var use_default_sandbox: bool = true
@export var use_procedural_terrain: bool = false
@export var terrain_config: TerrainConfig = null
## Seed used for procedural generation (0 picks a random seed on load).
@export var world_seed: int = 1337
@export var auto_spawn_on_surface: bool = true
## Extra or overridden foreground blocks in { Vector2i(x, y): "iron" } format.
@export var custom_blocks: Dictionary = {}
@export var spawn_pos: Vector2i = VoxelWorld.SPAWN_POS
@export var initial_inventory: Dictionary = {
	"dirt": 10,
	"stone": 10,
	"wood": 5,
	"iron": 0,
	"gold": 0,
	"diamond": 0,
}

@export_group("Tasks")
@export var tasks: Array[TutorialTask] = []


## Returns the localized chapter summary for `lang` (falling back to `summary`).
func get_summary(lang: int) -> String:
	if lang == MiniScriptLanguage.CodeLanguage.PT and not summary_pt.is_empty():
		return summary_pt
	return summary


## Returns a deep copy of initial_inventory so runtime mutations never alter the Resource.
func get_initial_inventory_copy() -> Dictionary:
	return initial_inventory.duplicate(true)


## Returns the number of valid tasks in this chapter.
func get_task_count() -> int:
	return tasks.size()


## Returns the task at task_idx, or null if out of bounds.
func get_task(task_idx: int) -> TutorialTask:
	if task_idx < 0 or task_idx >= tasks.size():
		return null
	return tasks[task_idx]
