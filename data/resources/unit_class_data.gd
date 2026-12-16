@tool
class_name UnitClassData
extends Resource
## Définition d'une classe de soldat (donnée statique, fichier .tres).

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var recruit_cost: int = 50
## Arme équipée automatiquement au recrutement, si elle est en stock.
@export var default_weapon_id: StringName = &""
## Stats de départ d'une recrue de cette classe.
@export var base_stats: UnitStats = null
## Stats gagnées à chaque niveau.
@export var growth_per_level: UnitStats = null
@export var icon: Texture2D = null
