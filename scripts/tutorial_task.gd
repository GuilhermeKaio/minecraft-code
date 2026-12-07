class_name TutorialTask
extends Resource
## Defines a single sequential task within a TutorialChapter, including editor defaults, hints, and validation goals.

@export_group("Identity")
@export var task_id: String = "ch01_t01"
@export var title: String = "Tarefa 01"
@export_multiline var objective_text: String = ""

@export_group("Editor & Guidance")
## When true, advancing to this task keeps the player's current script instead of loading starter_code.
@export var keep_previous_code: bool = false
@export_multiline var starter_code: String = ""
## Progressive on-demand hints shown one at a time (e.g., concept -> clue -> code example).
@export var hints: PackedStringArray = PackedStringArray()
## Commands highlighted in the task cheat-sheet (e.g., ["move_right()", "mine_right()"]).
@export var highlighted_commands: PackedStringArray = PackedStringArray()
## When true, gracefully stops an active script (such as while loops) as soon as all goals pass.
@export var complete_immediately_on_goals: bool = true

@export_group("Revisit Fallback")
## Optional spawn position used if jumping directly to this unlocked task without a prior runtime checkpoint.
@export var use_revisit_spawn: bool = false
@export var revisit_spawn_pos: Vector2i = VoxelWorld.SPAWN_POS
## Optional world block overrides applied on direct revisit ({ Vector2i(x, y): "air" }).
@export var revisit_world_blocks: Dictionary = {}

@export_group("Objectives")
@export var require_target_pos: bool = false
@export var target_pos: Vector2i = Vector2i.ZERO
## Maximum Manhattan distance (in blocks) accepted for target_pos. 0 requires exact match.
@export_range(0, 20) var target_pos_tolerance: int = 0

@export var require_min_delta_x: bool = false
## Minimum horizontal displacement relative to the miner's position at task start.
@export var target_min_delta_x: int = 0

@export var require_min_y: bool = false
@export var target_min_y: int = 0

@export var require_max_y: bool = false
@export var target_max_y: int = 0

## When true, passes once the miner's feet are at or above the surface height at the miner's current X.
@export var require_surface_reached: bool = false

## Additional items collected relative to the task checkpoint inventory (e.g., {"iron": 1}).
@export var required_collected_items: Dictionary = {}

## Expected blocks in specific coordinates ({ Vector2i(61, 28): "any" }). "any" accepts any solid block.
@export var required_placed_blocks: Dictionary = {}

@export_range(0, 500) var min_blocks_mined: int = 0
@export_range(0, 500) var min_blocks_placed: int = 0

## Required AST constructs ("for", "while", "if", "func_def").
@export var required_constructs: Array[String] = []
## Required built-in command names (e.g., ["move_right"], ["inspect_down"], ["place_down"]).
@export var required_commands: Array[String] = []
