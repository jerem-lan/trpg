@tool
class_name MapGenParams
extends Resource
## Réglages de génération d'une carte par assemblage de morceaux (voir MapGenerator).
## À placer dans MissionData.generated_map : la carte est alors générée à chaque mission.

## Carte modèle : fournit les modèles 3D d'obstacles et les couleurs du sol (son plan est ignoré).
@export var template_map: PackedScene
## Textures pixel art du sol (voir BattleMap.ground_texture). Vide = celles de la carte modèle.
@export var ground_texture: Texture2D = null
@export var ground_texture_alt: Texture2D = null
## Dossier des morceaux (MapChunkData).
@export_dir var chunk_dir: String = "res://data/definitions/chunks"
## Taille en morceaux de 6x6 cases : 3x3 = carte de 18x18.
@export_range(2, 5) var chunks_x: int = 3
@export_range(2, 5) var chunks_y: int = 3
## Ne garde que les morceaux ayant au moins une de ces étiquettes (vide = tous). Les morceaux
## de départ (étiquette start) sont toujours utilisables.
@export var tags: Array[StringName] = []
## Graine : 0 = nouvelle carte à chaque mission ; une valeur fixe rejoue toujours la même carte
## (le journal du combat affiche la graine de la carte générée).
@export var seed_value: int = 0
## Probabilité qu'une case libre reçoive un couvert bas en plus des morceaux (0 à 0,2).
@export_range(0.0, 0.2, 0.005) var extra_cover: float = 0.04
## Nombre de collines ajoutées par-dessus (relief doux).
@export_range(0, 6) var hill_count: int = 2
## Cases de départ joueur et ennemi proposées (il en faut au moins autant que d'unités).
@export var player_spawns: int = 8
@export var enemy_spawns: int = 12
@export var min_spawn_distance: int = 10
## Objectif EXTRACT : nombre de cases de la zone d'extraction (0 = aucune), placée dans le coin opposé.
@export var extraction_size: int = 0
## Objectif INTERACT : nombre de terminaux placés sur la carte.
@export var terminal_count: int = 0
