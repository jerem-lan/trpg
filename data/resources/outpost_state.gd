@tool
class_name OutpostState
extends Resource
## Un avant-poste posé sur la carte du monde (sauvegardé).

@export var q: int = 0
@export var r: int = 0
## Jours de construction restants (0 = terminé et actif).
@export var days_left: int = 0


func get_hex() -> Vector2i:
	return Vector2i(q, r)


func is_active() -> bool:
	return days_left <= 0
