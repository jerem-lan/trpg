@tool
class_name BiomeData
extends Resource
## Un biome : sa carte modèle (décor 3D et couleurs du sol), les morceaux de carte utilisables,
## sa faune et son ambiance lumineuse. Fichiers dans res://data/definitions/biomes/.

@export var id: StringName = &""
@export var display_name: String = "Biome"
@export_multiline var description: String = ""

@export_group("Carte")
## Carte modèle : fournit les obstacles 3D et les couleurs du sol (son plan est ignoré).
@export var template_map: PackedScene = null
## Textures pixel art du sol : la principale, et une seconde mélangée en taches.
@export var ground_texture: Texture2D = null
@export var ground_texture_alt: Texture2D = null
@export_dir var chunk_dir: String = "res://data/definitions/chunks"
## Étiquettes des morceaux de carte de ce biome (vide = tous les morceaux).
@export var chunk_tags: Array[StringName] = []

@export_group("Faune")
@export var fauna: Array[FaunaEntry] = []

@export_group("Expéditions")
## Le biome n'apparaît dans les expéditions qu'après ce nombre de missions réussies.
@export var min_missions_completed: int = 0

@export_group("Butin")
## Répartition du butin de ce biome entre bois, pierre et nourriture (poids relatifs).
@export_range(0.0, 1.0, 0.05) var loot_wood: float = 0.4
@export_range(0.0, 1.0, 0.05) var loot_stone: float = 0.3
@export_range(0.0, 1.0, 0.05) var loot_food: float = 0.3

@export_group("Récolte")
## Danger pour les colons en récolte (multiplie le risque de rencontre ; 1 = normal).
@export_range(0.0, 3.0, 0.1) var gather_danger: float = 1.0

@export_group("Ambiance")
@export var sun_color: Color = Color(1.0, 1.0, 1.0)
@export var sun_energy: float = 1.0
@export var ambient_color: Color = Color(0.75, 0.8, 0.92)
@export var ambient_energy: float = 0.55
@export var background_color: Color = Color(0.11, 0.13, 0.17)
## Musique d'ambiance (pour plus tard : aucun lecteur audio ne l'utilise encore).
@export var music: AudioStream = null


func get_loot_weights() -> Dictionary:
	return {&"wood": loot_wood, &"stone": loot_stone, &"food": loot_food}


## Réglages de génération de carte pour ce biome.
func make_map_params(chunks_x: int, chunks_y: int, extraction_size: int = 0,
		terminal_count: int = 0, enemy_spawns: int = 12, seed_value: int = 0) -> MapGenParams:
	var params: MapGenParams = MapGenParams.new()
	params.template_map = template_map
	params.ground_texture = ground_texture
	params.ground_texture_alt = ground_texture_alt
	params.chunk_dir = chunk_dir
	params.tags = chunk_tags.duplicate()
	params.chunks_x = chunks_x
	params.chunks_y = chunks_y
	params.extraction_size = extraction_size
	params.terminal_count = terminal_count
	params.enemy_spawns = enemy_spawns
	params.seed_value = seed_value
	if chunks_x * chunks_y <= 4:  # petite carte : départs plus proches
		params.player_spawns = 6
		params.min_spawn_distance = 6
		params.hill_count = 1
	elif chunks_x * chunks_y >= 12:
		params.hill_count = 3
	return params
