class_name BuildingState
extends Resource
## Un bâtiment posé sur un emplacement de la base (sauvegardé).

@export var building_id: StringName = &""
@export var plot: int = 0
## Niveau terminé (0 = première construction pas encore finie).
@export var level: int = 0
## Niveau en cours de construction (= level quand il n'y a pas de travaux).
@export var target_level: int = 1
@export var days_left: int = 0


func is_under_construction() -> bool:
	return days_left > 0
