class_name CaveConfig
extends Resource
## Configuration resource for 3D noise procedural caves (spaghetti tunnels + chambers).

@export_group("Identity")
@export var preset_id: String = "default_caves"
@export var display_name: String = "Cavernas 3D"
@export var seed_salt: int = 505

@export_group("Spaghetti Tunnels (3D Noise)")
@export var tunnel_noise: FastNoiseLite
## Carves where abs(tunnel_noise.get_noise_3d(...)) < tunnel_threshold.
@export_range(0.0, 0.35) var tunnel_threshold: float = 0.085
@export_range(0.4, 2.5) var vertical_stretch: float = 1.35
@export_range(0.2, 3.0) var z_scale: float = 1.1

@export_group("Chambers (Secondary 3D Noise)")
@export var enable_chambers: bool = true
@export var chamber_noise: FastNoiseLite
## Carves wider underground rooms where normalized 3D chamber noise > chamber_threshold.
@export_range(0.45, 0.98) var chamber_threshold: float = 0.74

@export_group("Bounds & 3D Depth")
@export_range(1, 20) var min_y: int = 2
## Minimum solid roof blocks below surface_y (keeps caves 100% underground).
@export_range(3, 15) var min_surface_cover: int = 4
## How many background layers behind Z = 0 can recede before hitting a solid cave wall.
@export_range(0, 4) var carve_bg_layers: int = 2
@export_range(1, 24) var min_pocket_size: int = 6

@export_group("Ore Synergy")
## Density bonus added to stone blocks orthogonally adjacent to a cave cell.
@export_range(0.0, 0.5) var cave_wall_ore_bonus: float = 0.18

@export_group("Cave Shading & Fog")
@export_range(0.0, 0.98) var cave_darken_near: float = 0.64
@export_range(0.0, 0.99) var cave_darken_far: float = 0.92
@export_range(0.0, 0.50) var cave_bedrock_darken: float = 0.22
@export_range(0.0, 1.00) var cave_fog_strength: float = 0.78
@export_range(0.0, 1.00) var surface_fog_strength: float = 0.58
@export_range(1.0, 8.0) var cave_transition_depth: float = 3.0


## Returns a duplicated 3D tunnel FastNoiseLite instance without mutating the resource.
func create_tunnel_noise(world_seed: int) -> FastNoiseLite:
	var noise: FastNoiseLite
	if tunnel_noise != null:
		noise = tunnel_noise.duplicate() as FastNoiseLite
	else:
		noise = FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 2
		noise.frequency = 0.048
	noise.seed = world_seed + seed_salt
	return noise


## Returns a duplicated 3D chamber FastNoiseLite instance without mutating the resource.
func create_chamber_noise(world_seed: int) -> FastNoiseLite:
	var noise: FastNoiseLite
	if chamber_noise != null:
		noise = chamber_noise.duplicate() as FastNoiseLite
	else:
		noise = FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 2
		noise.frequency = 0.042
	noise.seed = world_seed + seed_salt + 173
	return noise
