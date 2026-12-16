@tool
class_name MissionResult
extends Resource
## Rapport de fin de combat : seul objet que le Combat renvoie au GameState.

@export var mission_id: StringName = &""
@export var victory: bool = false
@export var credits_looted: int = 0
@export var materials_looted: int = 0
@export var xp_by_unit: Dictionary[StringName, int] = {}
@export var kills_by_unit: Dictionary[StringName, int] = {}
## PV restants des survivants (utilisé seulement si GameState.PERSIST_HP).
@export var hp_by_unit: Dictionary[StringName, int] = {}
@export var killed_unit_ids: Array[StringName] = []
@export var wounded_unit_ids: Array[StringName] = []


func add_xp(unit_id: StringName, amount: int) -> void:
	xp_by_unit[unit_id] = xp_by_unit.get(unit_id, 0) + amount
