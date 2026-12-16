@tool
class_name UnitData
extends Resource
## Un soldat persistant du roster (donnée dynamique, sauvegardée).

enum Status { ACTIVE, WOUNDED, DEAD }

const MAX_LEVEL: int = 10
## Valeur de current_hp signifiant « PV pleins ».
const HP_UNSET: int = -1

@export var id: StringName = &""
@export var display_name: String = ""
@export var class_id: StringName = &""
@export var level: int = 1
@export var xp: int = 0
@export var base_stats: UnitStats = null
@export var weapon_id: StringName = &""
@export var gadget_id: StringName = &""
@export var status: Status = Status.ACTIVE
## Missions restantes avant guérison (si WOUNDED).
@export var recovery_missions: int = 0
## PV courants persistants. Ignoré tant que GameState.PERSIST_HP est false.
@export var current_hp: int = HP_UNSET
@export var kills: int = 0
@export var missions_done: int = 0


func is_deployable() -> bool:
	return status == Status.ACTIVE


func xp_for_next_level() -> int:
	return level * 100


## Ajoute de l'XP. `growth` = gains par niveau (fournis par la classe).
## Retourne le nombre de niveaux gagnés.
func add_xp(amount: int, growth: UnitStats) -> int:
	if amount <= 0 or level >= MAX_LEVEL:
		return 0
	xp += amount
	var gained: int = 0
	while level < MAX_LEVEL and xp >= xp_for_next_level():
		xp -= xp_for_next_level()
		level += 1
		gained += 1
		base_stats.add_stats(growth)
	return gained
