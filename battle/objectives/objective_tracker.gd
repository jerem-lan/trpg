class_name ObjectiveTracker
extends RefCounted
## Suit les objectifs d'une mission en cours. Évalué par le BattleManager (jamais par l'UI).
## Sans objectif défini, la mission a un objectif primaire par défaut : éliminer tous les hostiles.

signal changed()


class Entry:
	var data: ObjectiveData
	var done: bool = false
	var text: String = ""
	## KILL_TARGET : nombre de cibles présentes au départ.
	var target_total: int = 0


var entries: Array[Entry] = []

var _manager: BattleManager = null
var _last_lines: PackedStringArray = PackedStringArray()


func setup(manager: BattleManager, objectives: Array[ObjectiveData]) -> void:
	_manager = manager
	entries.clear()
	var list: Array[ObjectiveData] = []
	list.assign(objectives)
	if list.is_empty():
		var fallback: ObjectiveData = ObjectiveData.new()
		fallback.kind = ObjectiveData.Kind.ELIMINATE_ALL
		list.append(fallback)
	for data: ObjectiveData in list:
		if data == null:
			continue
		var entry: Entry = Entry.new()
		entry.data = data
		if data.kind == ObjectiveData.Kind.KILL_TARGET:
			entry.target_total = _count_targets(data.target_enemy_id)
		entries.append(entry)
	_last_lines = PackedStringArray()
	evaluate()


## Recalcule l'état de chaque objectif. Émet `changed` si l'affichage a bougé.
func evaluate() -> void:
	if _manager == null:
		return
	for entry: Entry in entries:
		_evaluate_entry(entry)
	var lines: PackedStringArray = get_lines()
	if lines != _last_lines:
		_last_lines = lines
		changed.emit()


## La mission est gagnée : tous les objectifs primaires sont remplis (il en faut au moins un).
func is_complete() -> bool:
	var has_primary: bool = false
	for entry: Entry in entries:
		if entry.data.primary:
			has_primary = true
			if not entry.done:
				return false
	return has_primary


func get_bonus_credits() -> int:
	var total: int = 0
	for entry: Entry in entries:
		if not entry.data.primary and entry.done:
			total += entry.data.bonus_credits
	return total


func get_bonus_materials() -> int:
	var total: int = 0
	for entry: Entry in entries:
		if not entry.data.primary and entry.done:
			total += entry.data.bonus_materials
	return total


## Une ligne par objectif, ex. "[x] Extraction : 4/4 soldats dans la zone".
func get_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for entry: Entry in entries:
		var line: String = ("[x] " if entry.done else "[ ] ") + entry.text
		if not entry.data.primary:
			line += " (facultatif"
			if entry.data.bonus_credits > 0 or entry.data.bonus_materials > 0:
				line += " : +%d de butin" % entry.data.bonus_credits
			line += ")"
		lines.append(line)
	return lines


func _evaluate_entry(entry: Entry) -> void:
	var data: ObjectiveData = entry.data
	var title: String = data.display_name
	match data.kind:
		ObjectiveData.Kind.ELIMINATE_ALL:
			entry.done = entry.done or _manager.enemy_units.is_empty()
			entry.text = title if title != "" else "Éliminer tous les hostiles"
		ObjectiveData.Kind.EXTRACT:
			var inside: int = 0
			var alive: int = _manager.player_units.size()
			for unit: BattleUnit in _manager.player_units:
				if _manager.map.is_extraction(unit.cell):
					inside += 1
			entry.done = entry.done or (alive > 0 and inside == alive)
			entry.text = "%s : %d/%d soldats dans la zone" % [
					title if title != "" else "Extraction", inside, alive]
		ObjectiveData.Kind.SURVIVE:
			entry.done = entry.done or _manager.turn_number > data.turns
			entry.text = "%s : tour %d/%d" % [
					title if title != "" else "Tenir la position",
					mini(_manager.turn_number, data.turns), data.turns]
		ObjectiveData.Kind.KILL_TARGET:
			entry.done = entry.done or (entry.target_total > 0 \
					and _count_targets(data.target_enemy_id) == 0)
			entry.text = title if title != "" else "Éliminer la cible"
		ObjectiveData.Kind.INTERACT:
			var required: int = data.interact_count
			if required <= 0:
				required = _manager.map.get_terminal_count()
			var used: int = _manager.map.get_used_terminal_count()
			entry.done = entry.done or (required > 0 and used >= required)
			entry.text = "%s : %d/%d" % [
					title if title != "" else "Analyser les objets", mini(used, required), required]


func _count_targets(enemy_id: StringName) -> int:
	var count: int = 0
	for enemy: BattleUnit in _manager.enemy_units:
		if enemy.enemy_data != null and enemy.enemy_data.id == enemy_id:
			count += 1
	return count
