@tool
class_name FaunaEntry
extends Resource
## Une créature de la faune d'un biome, avec sa fréquence dans les expéditions générées.

@export var enemy: EnemyData = null
## Poids de tirage (2 = deux fois plus fréquent qu'un poids 1).
@export var weight: float = 1.0
## Difficulté minimale de l'expédition pour que la créature apparaisse (1 à 5).
@export_range(1, 5) var min_difficulty: int = 1
## Nombre maximum d'exemplaires dans une même expédition (0 = illimité).
@export_range(0, 12) var max_count: int = 0
