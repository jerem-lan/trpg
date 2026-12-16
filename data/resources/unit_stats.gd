@tool
class_name UnitStats
extends Resource
## Bloc de statistiques entières, utilisé pour trois rôles :
## stats de base d'une unité, bonus d'un équipement, et stats effectives calculées.
## Toutes les valeurs valent 0 par défaut : un bonus vide n'a donc aucun effet.

enum Stat {
	MAX_HP,
	MOVE_RANGE,
	ATTACK_RANGE,
	DAMAGE,
	DEFENSE,
	ACCURACY,
	INITIATIVE,
	HEAL_POWER,
}

@export var max_hp: int = 0
@export var move_range: int = 0
@export var attack_range: int = 0
@export var damage: int = 0
@export var defense: int = 0
@export var accuracy: int = 0
@export var initiative: int = 0
@export var heal_power: int = 0


## Stats d'une nouvelle recrue (avant équipement et technologies).
static func make_recruit() -> UnitStats:
	var s: UnitStats = UnitStats.new()
	s.max_hp = 10
	s.move_range = 4
	s.attack_range = 1
	s.damage = 1
	s.accuracy = 70
	s.initiative = 5
	return s


static func get_stat_name(stat: Stat) -> String:
	return Stat.keys()[stat]


func get_stat(stat: Stat) -> int:
	match stat:
		Stat.MAX_HP: return max_hp
		Stat.MOVE_RANGE: return move_range
		Stat.ATTACK_RANGE: return attack_range
		Stat.DAMAGE: return damage
		Stat.DEFENSE: return defense
		Stat.ACCURACY: return accuracy
		Stat.INITIATIVE: return initiative
		Stat.HEAL_POWER: return heal_power
	return 0


func set_stat(stat: Stat, value: int) -> void:
	match stat:
		Stat.MAX_HP: max_hp = value
		Stat.MOVE_RANGE: move_range = value
		Stat.ATTACK_RANGE: attack_range = value
		Stat.DAMAGE: damage = value
		Stat.DEFENSE: defense = value
		Stat.ACCURACY: accuracy = value
		Stat.INITIATIVE: initiative = value
		Stat.HEAL_POWER: heal_power = value


func add_stat(stat: Stat, delta: int) -> void:
	set_stat(stat, get_stat(stat) + delta)


## Additionne toutes les stats de `other` à celles-ci.
func add_stats(other: UnitStats) -> void:
	if other == null:
		return
	for stat_value: int in Stat.values():
		var stat: Stat = stat_value as Stat
		add_stat(stat, other.get_stat(stat))


## Copie indépendante (évite de modifier la Resource d'origine).
func copy() -> UnitStats:
	var c: UnitStats = UnitStats.new()
	c.add_stats(self)
	return c
