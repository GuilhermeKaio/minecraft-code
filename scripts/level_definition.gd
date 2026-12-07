class_name LevelDefinition
extends Resource
## Definicao configuravel de uma fase, seus objetivos e criterios de avaliacao.

@export_group("Identidade")
@export var level_id: String = "level_01"
@export var title: String = "Fase 01"
@export_multiline var description: String = ""
@export_multiline var starter_code: String = ""

@export_group("Mundo e Miner")
## Se true, usa o mapa padrao de VoxelWorld e aplica custom_blocks por cima.
@export var use_default_sandbox: bool = true
## Se true, gera o terreno proceduralmente usando TerrainConfig e world_seed.
@export var use_procedural_terrain: bool = false
@export var terrain_config: TerrainConfig = null
## Seed usada na geracao procedural (0 = sorteia uma seed aleatoria ao carregar).
@export var world_seed: int = 0
## Se true, posiciona o minerador automaticamente na superficie real da seed.
@export var auto_spawn_on_surface: bool = true
## Blocos extras ou sobrescritos no formato { Vector2i(x, y): "gold" }.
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

@export_group("Objetivos")
@export var require_target_pos: bool = false
@export var target_pos: Vector2i = Vector2i.ZERO
## Distancia maxima aceita (em blocos) ate target_pos. 0 exige posicao exata.
@export_range(0, 20) var target_pos_tolerance: int = 0
## Quantidade minima adicional de itens que o jogador deve coletar na fase (ex: {"gold": 2}).
@export var required_collected_items: Dictionary = {}
## Blocos esperados em coordenadas especificas ao fim da fase (ex: { Vector2i(61, 28): "any" }).
## Use "any" para aceitar qualquer bloco solido, ou o nome exato do bloco (ex: "stone").
@export var required_placed_blocks: Dictionary = {}

@export_group("Avaliacao e Nota")
## Numero ideal de acoes (move, jump, mine, place) para pontuacao maxima de eficiencia.
@export_range(1, 500) var par_actions: int = 20
## Numero maximo de acoes antes de zerar os pontos de eficiencia.
@export_range(1, 1000) var max_actions: int = 60
## Numero ideal de linhas de codigo (sem contar linhas em branco e comentarios).
@export_range(1, 200) var par_lines: int = 15
## Estruturas esperadas na AST: "for", "while", "if", "func_def".
@export var required_constructs: Array[String] = []

@export_subgroup("Pesos da Nota (Soma recomendada = 100)")
@export_range(0, 100) var weight_correctness: int = 60
@export_range(0, 100) var weight_efficiency: int = 25
@export_range(0, 100) var weight_structure: int = 15


## Retorna uma copia do inventario inicial para evitar mutacao no Resource em tempo de execucao.
func get_initial_inventory_copy() -> Dictionary:
	return initial_inventory.duplicate(true)


## Retorna a soma configurada dos pesos de avaliacao.
func get_total_weight() -> int:
	return weight_correctness + weight_efficiency + weight_structure
