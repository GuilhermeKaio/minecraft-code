class_name TerrainConfig
extends Resource
## Configuration resource for noise-based procedural terrain (fBm, height curve, and strata bands).

@export_group("Identity")
@export var preset_id: String = "rolling_hills"
@export var display_name: String = "Colinas (Padrão)"

@export_group("Height Noise (fBm)")
@export var default_seed: int = 1337
@export var height_noise: FastNoiseLite
@export var height_curve: Curve
@export_range(6, 50) var min_surface_y: int = 18
@export_range(10, 56) var max_surface_y: int = 38

@export_group("Strata & Altitude Bands")
@export_range(1, 3) var bedrock_layers: int = 1
@export_range(0, 6) var min_dirt_depth: int = 1
@export_range(1, 10) var max_dirt_depth: int = 6
@export_range(0.01, 0.25) var dirt_depth_frequency: float = 0.055
## Reduces dirt thickness on steeper slopes for natural terrain variation.
@export_range(0.0, 3.0) var slope_dirt_thinning: float = 1.25
## Surfaces at or above this Y coordinate expose bare stone instead of grass/dirt.
@export_range(12, 60) var rocky_peak_y: int = 34

@export_group("Background Depth Layers")
@export_range(0.5, 6.0) var bg_layer_z_stride: float = 1.4
@export_range(0, 8) var bg_layer_height_step: int = 0

@export_group("Subsurface Ore Bands")
@export var enable_ore_bands: bool = true
@export var ore_rules: Array[OreDensityRule] = []

@export_group("Subsurface Caves (3D Noise)")
@export var enable_caves: bool = true
@export var cave_config: CaveConfig = null

@export_group("Surface Trees (3D Oak)")
@export var enable_trees: bool = true
@export_range(6, 32) var tree_cell_width: int = 12
@export_range(0.0, 1.0, 0.05) var tree_spawn_chance: float = 0.85
@export_range(0, 10) var tree_spawn_clear_radius: int = 3
@export var enable_bg_trees: bool = true
@export_range(3, 12) var bg_tree_min_layer: int = 5
@export_range(2, 10) var bg_tree_layer_step: int = 4
@export_range(6, 32) var bg_tree_cell_width: int = 14
@export_range(0.0, 1.0, 0.05) var bg_tree_spawn_chance: float = 0.60

@export_group("Fluids (Water & Lava)")
@export var enable_fluids: bool = false
@export_range(1, 16) var lava_lake_max_y: int = 5
@export_range(4, 30) var water_pool_min_y: int = 9
@export_range(8, 36) var water_pool_max_y: int = 20
@export_range(0.0, 1.0, 0.05) var water_pool_chance: float = 0.35
@export_range(0, 24) var fluid_spawn_clear_radius: int = 10


## Returns a duplicated FastNoiseLite instance configured with `seed_value`, never mutating the resource.
func create_height_noise(seed_value: int) -> FastNoiseLite:
	var noise: FastNoiseLite
	if height_noise != null:
		noise = height_noise.duplicate() as FastNoiseLite
	else:
		noise = FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 4
		noise.fractal_lacunarity = 2.0
		noise.fractal_gain = 0.5
		noise.frequency = 0.022
	noise.seed = seed_value
	return noise


## Evaluates the height Curve for a normalized noise sample in [0.0, 1.0].
func sample_height_factor(normalized_noise: float) -> float:
	var t: float = clampf(normalized_noise, 0.0, 1.0)
	if height_curve != null:
		return clampf(height_curve.sample_baked(t), 0.0, 1.0)
	return t


## Returns configured ore density rules or falls back to the default presets in resources/ores/.
func get_effective_ore_rules() -> Array[OreDensityRule]:
	if not ore_rules.is_empty():
		return ore_rules
	return OreDensityGenerator.load_default_rules()


## Returns configured CaveConfig or falls back to resources/caves/default_caves.tres.
func get_effective_cave_config() -> CaveConfig:
	if cave_config != null:
		return cave_config
	return CaveGenerator.load_default_config()
