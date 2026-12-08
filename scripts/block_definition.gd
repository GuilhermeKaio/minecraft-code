class_name BlockDefinition
extends Resource
## Defines visual and mining properties for a voxel block type.

@export var id: String = ""
@export var display_name: String = ""
@export var color: Color = Color(0.5, 0.5, 0.5, 1.0)
@export_range(0.0, 0.5) var top_highlight: float = 0.04
@export var mineable: bool = true
@export_range(0.0, 10.0, 0.05) var break_duration: float = 1.0

@export_group("Physics & Hazard")
@export var is_solid: bool = true
@export var is_hazardous: bool = false

@export_group("Fluid Properties")
@export var is_fluid: bool = false
@export_range(0, 15) var fluid_max_spread: int = 0
@export_range(0.05, 5.0, 0.05) var fluid_flow_interval: float = 0.25
@export_range(0.1, 1.5, 0.05) var fluid_drag: float = 1.0
@export_range(0.0, 4.0, 0.05) var emission_energy: float = 0.0
