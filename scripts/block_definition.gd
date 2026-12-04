class_name BlockDefinition
extends Resource
## Defines visual and mining properties for a voxel block type.

@export var id: String = ""
@export var display_name: String = ""
@export var color: Color = Color(0.5, 0.5, 0.5, 1.0)
@export_range(0.0, 0.5) var top_highlight: float = 0.04
@export var mineable: bool = true
@export_range(0.0, 10.0, 0.05) var break_duration: float = 1.0
