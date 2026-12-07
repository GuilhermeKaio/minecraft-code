class_name ChunkStreamConfig
extends Resource
## Configuration resource for horizontal infinite chunk streaming, Floating Origin, and camera leash bounds.

@export_group("Chunks")
@export_range(8, 64) var chunk_width: int = 16
@export_range(2, 12) var load_radius: int = 4
@export_range(3, 16) var unload_radius: int = 6
@export_range(1, 8) var max_commits_per_frame: int = 1

@export_group("Cross-Chunk Halo & Spawn")
@export_range(0, 12) var cave_halo_columns: int = 6
@export_range(0, 8) var ore_halo_columns: int = 4
@export_range(0, 8) var spawn_guarantee_radius_chunks: int = 2

@export_group("Floating Origin & Camera Leash")
@export_range(64, 2048) var floating_origin_threshold: int = 256
@export_range(4.0, 64.0) var camera_leash_x: float = 24.0
@export_range(24.0, 95.0) var max_camera_z: float = 56.0
@export_range(0.0, 16.0) var camera_frustum_margin: float = 2.0


## Converts a world grid X coordinate to its owning chunk X index (supporting negative coordinates).
func world_x_to_chunk_x(world_x: int) -> int:
	return floori(float(world_x) / float(maxi(1, chunk_width)))


## Returns the inclusive starting world grid X coordinate of `chunk_x`.
func chunk_x_to_world_start(chunk_x: int) -> int:
	return chunk_x * maxi(1, chunk_width)


## Returns the effective unload radius, guaranteeing at least 1 chunk of hysteresis beyond `load_radius`.
func get_effective_unload_radius() -> int:
	return maxi(unload_radius, load_radius + 1)
