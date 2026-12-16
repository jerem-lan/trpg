@tool
class_name TechData
extends Resource
## Définition d'une technologie de l'arbre R&D (donnée statique).

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var cost_credits: int = 0
@export var cost_materials: int = 0
## IDs des techs à posséder avant de pouvoir rechercher celle-ci.
@export var prerequisites: Array[StringName] = []
@export var effects: Array[TechEffect] = []
## Position dans la vue de l'arbre (utilisée plus tard par l'UI uniquement).
@export var tree_position: Vector2 = Vector2.ZERO
@export var icon: Texture2D = null
