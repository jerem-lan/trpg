class_name StatsComponent
extends Node
## PV, points d'action et stats effectives d'une unité en combat.
## Travaille sur une COPIE des stats : le combat ne modifie jamais les données du Hub.

signal hp_changed(hp: int, max_hp: int)
signal ap_changed(ap: int)
signal died()
## Émis quand la liste des statuts change (affichage du nom de l'unité).
signal statuses_changed()

var values: UnitStats = UnitStats.new()
var hp: int = 1
var ap: int = 0
## Statuts actifs : identifiant (voir BattleStatus) -> tours restants.
var statuses: Dictionary[StringName, int] = {}


func setup(effective: UnitStats, starting_hp: int) -> void:
	values = effective
	hp = clampi(starting_hp, 1, maxi(values.max_hp, 1))
	ap = 0
	statuses.clear()
	hp_changed.emit(hp, values.max_hp)
	ap_changed.emit(ap)


func is_alive() -> bool:
	return hp > 0


func has_ap(cost: int = 1) -> bool:
	return ap >= cost


func refill_ap() -> void:
	ap = BattleRules.AP_PER_TURN
	ap_changed.emit(ap)


func spend_ap(cost: int) -> bool:
	if ap < cost:
		return false
	ap -= cost
	ap_changed.emit(ap)
	return true


func add_status(id: StringName, turns: int) -> void:
	statuses[id] = maxi(int(statuses.get(id, 0)), turns)
	statuses_changed.emit()


func has_status(id: StringName) -> bool:
	return statuses.has(id)


## Texte des statuts actifs, ex. "[Poison 2] [Étourdi 1]" (vide si aucun).
func get_status_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for id: StringName in statuses:
		parts.append("[%s %d]" % [BattleStatus.get_label(id), statuses[id]])
	return " ".join(parts)


## À appeler au début du tour de l'unité, APRÈS la recharge des PA : applique poison et
## étourdissement puis décompte les durées. Retourne {"poison_damage": int, "stunned": bool}.
func tick_statuses() -> Dictionary:
	var report: Dictionary = {"poison_damage": 0, "stunned": false}
	if statuses.is_empty():
		return report
	if statuses.has(BattleStatus.POISON):
		report["poison_damage"] = take_damage(BattleRules.POISON_DAMAGE)
	if statuses.has(BattleStatus.STUN):
		ap = 0
		ap_changed.emit(ap)
		report["stunned"] = true
	for id: StringName in statuses.keys():
		statuses[id] -= 1
		if statuses[id] <= 0:
			statuses.erase(id)
	statuses_changed.emit()
	return report


## Termine le tour de l'unité (PA à zéro).
func end_turn() -> void:
	ap = 0
	ap_changed.emit(ap)


## Retourne les dégâts réellement subis.
func take_damage(amount: int) -> int:
	var dealt: int = mini(maxi(amount, 0), hp)
	hp -= dealt
	hp_changed.emit(hp, values.max_hp)
	if hp <= 0:
		died.emit()
	return dealt


## Retourne les PV réellement rendus.
func heal(amount: int) -> int:
	var healed: int = mini(maxi(amount, 0), values.max_hp - hp)
	if healed <= 0:
		return 0
	hp += healed
	hp_changed.emit(hp, values.max_hp)
	return healed
