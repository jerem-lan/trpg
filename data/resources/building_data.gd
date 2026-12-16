@tool
class_name BuildingData
extends Resource
## Définition d'un bâtiment (fichiers dans res://data/definitions/buildings/).
## Un bâtiment a un ou plusieurs niveaux ; chacun a son coût, ses travaux et ses effets.

@export var id: StringName = &""
@export var display_name: String = "Bâtiment"
@export_multiline var description: String = ""
## Couleur de l'emplacement dans la vue de la base.
@export var color: Color = Color(0.5, 0.5, 0.5)
## Image du bâtiment dans la vue de la base (vide = dessin automatique du jeu).
@export var icon: Texture2D = null
## Nombre maximum d'exemplaires dans la colonie.
@export_range(1, 8) var max_count: int = 1
## Niveaux, du 1er au dernier.
@export var levels: Array[BuildingLevel] = []


func get_max_level() -> int:
	return levels.size()


## Niveau demandé (1 = premier), ou null s'il n'existe pas.
func get_level(level: int) -> BuildingLevel:
	if level < 1 or level > levels.size():
		return null
	return levels[level - 1]
