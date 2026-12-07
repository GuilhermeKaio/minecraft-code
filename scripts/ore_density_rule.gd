class_name OreDensityRule
extends Resource
## Density-map configuration for procedural ore distribution (2D FastNoiseLite + depth Curve + veins).

@export_group("Identity")
@export var block_id: String = "iron"
@export var display_name: String = "Ferro"
@export var priority: int = 10
@export var seed_salt: int = 101

@export_group("Density Map (2D Noise)")
@export var density_noise: FastNoiseLite
@export_range(0.0, 1.0) var min_density_threshold: float = 0.42
@export_range(0.0, 1.0) var spawn_chance_at_peak: float = 0.16
@export_range(0.5, 4.0) var density_exponent: float = 1.5

@export_group("Depth Distribution (Curve)")
@export_range(1, 60) var min_y: int = 4
@export_range(1, 60) var max_y: int = 38
@export_range(1, 30) var min_depth_below_surface: int = 3
@export var depth_curve: Curve

@export_group("Vein Clusters & Guarantee")
@export_range(1, 12) var min_vein_size: int = 3
@export_range(1, 16) var max_vein_size: int = 6
@export_range(0, 10) var min_vein_spacing: int = 3
@export_range(0, 100) var min_guaranteed_blocks: int = 18


## Returns a duplicated FastNoiseLite seeded for this ore rule without mutating the .tres resource.
func create_density_noise(world_seed: int) -> FastNoiseLite:
	var noise: FastNoiseLite
	if density_noise != null:
		noise = density_noise.duplicate() as FastNoiseLite
	else:
		noise = FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
		noise.frequency = 0.055
	noise.seed = world_seed + seed_salt
	return noise


## Returns the maximum allowed Y coordinate for this ore given the column's `surface_y`.
func get_effective_max_y(surface_y: int) -> int:
	return mini(max_y, surface_y - min_depth_below_surface)


## Evaluates the depth weight in [0.0, 1.0] for coordinate `y` under `surface_y`.
func sample_depth_weight(y: int, surface_y: int) -> float:
	var effective_max_y: int = get_effective_max_y(surface_y)
	if y < min_y or y > effective_max_y or effective_max_y < min_y:
		return 0.0
	var t: float = 0.5
	if effective_max_y > min_y:
		t = clampf(inverse_lerp(float(min_y), float(effective_max_y), float(y)), 0.0, 1.0)
	if depth_curve != null:
		return clampf(depth_curve.sample_baked(t), 0.0, 1.0)
	return 1.0
