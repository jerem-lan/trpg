class_name AIComponent
extends Node
## IA ennemie, pilotée par les données de l'EnemyData (compétences + profil de comportement).
## Ordre de réflexion à chaque action :
##  0. profil "kiter" : trop près d'un soldat -> recule d'abord (en gardant un tir possible) ;
##  1. charge : un soldat en ligne droite et en vue -> charge ;
##  2. attaque depuis la case actuelle ;
##  3. se place pour attaquer (marche, ou bond) ;
##  4. se rapproche (marche, ou bond si ça rapproche davantage).

const BEHAVIOR_PACK: StringName = &"pack"
const BEHAVIOR_KITER: StringName = &"kiter"
## Un "kiter" recule quand un soldat est à cette distance ou moins.
const KITER_DANGER_DISTANCE: int = 2
## Coût de départage d'un bond face à un pas (les deux coûtent 1 PA).
const LEAP_CELL_COST: int = 15

@onready var _unit: BattleUnit = get_parent() as BattleUnit


## Joue tous les PA de l'unité. Coroutine : à utiliser avec `await`.
func play_turn(manager: BattleManager) -> void:
	var safety: int = BattleRules.AP_PER_TURN + 1
	while safety > 0 and _unit.is_alive() and _unit.stats.has_ap():
		safety -= 1
		var acted: bool = await _act_once(manager)
		if not acted or manager.is_battle_over():
			break
	_unit.stats.end_turn()


func _act_once(manager: BattleManager) -> bool:
	var targets: Array[BattleUnit] = manager.get_units(BattleUnit.Team.PLAYER)
	if targets.is_empty() or not _unit.attack.has_weapon():
		return false
	var data: EnemyData = _unit.enemy_data

	# 0. Tireur prudent : s'éloigne avant de tirer (il lui faut 2 PA : un pas, un tir).
	if data != null and data.behavior == BEHAVIOR_KITER and _unit.stats.has_ap(2) \
			and _nearest_distance(_unit.cell, targets) <= KITER_DANGER_DISTANCE:
		var retreat: Vector2i = _find_retreat_cell(targets)
		if retreat != _unit.cell:
			await manager.perform_move(_unit, _unit.grid.find_path(_unit.cell, retreat))
			return true

	# 1. Charge en ligne droite.
	var charge: Dictionary = _find_charge()
	if not charge.is_empty():
		await manager.perform_charge(_unit, charge["ability"], charge["direction"])
		return true

	# 2. Attaquer depuis la case actuelle.
	var attackable: Array[BattleUnit] = []
	for target: BattleUnit in targets:
		if _unit.attack.can_attack_from(_unit.cell, target):
			attackable.append(target)
	if not attackable.is_empty():
		await manager.perform_attack(_unit, _pick_target(attackable, manager))
		return true

	# 3. Se placer pour attaquer : cases atteignables à pied, plus cases de bond.
	var leap: AbilityData = _get_leap()
	var reachable: Dictionary[Vector2i, int] = _unit.movement.get_reachable_cells()
	var leap_cells: Array[Vector2i] = []
	if leap != null:
		leap_cells = AbilityService.get_leap_cells(_unit, leap)
	var candidates: Dictionary[Vector2i, int] = {}
	for cell: Vector2i in reachable:
		if cell != _unit.cell:
			candidates[cell] = reachable[cell] * 10
	for cell: Vector2i in leap_cells:
		if not candidates.has(cell):
			candidates[cell] = LEAP_CELL_COST

	var best_cell: Vector2i = _unit.cell
	var best_score: int = 1 << 30
	for cell: Vector2i in candidates:
		for target: BattleUnit in targets:
			if not _unit.attack.can_attack_from(cell, target):
				continue
			# Peu de pas, puis distance de tir maximale, puis hauteur, puis couvert et bon tir.
			var score: int = candidates[cell] - _unit.grid.get_distance(cell, target.cell) \
					- _unit.grid.get_height(cell) * 4 \
					- _unit.grid.get_cover(target.cell, cell) * 6 \
					- floori(_unit.attack.get_hit_chance_from(cell, target.cell) / 10.0)
			if score < best_score:
				best_score = score
				best_cell = cell
	if best_cell != _unit.cell:
		await _go_to(manager, best_cell, reachable, leap)
		return true

	# 4. Aucune attaque possible ce tour : se rapprocher.
	var walk_end: Vector2i = _unit.cell
	var approach: Array[Vector2i] = _find_approach_path(targets)
	var trimmed: Array[Vector2i] = []
	if approach.size() >= 2:
		var steps: int = mini(approach.size() - 1, _unit.get_move_range())
		trimmed.assign(approach.slice(0, steps + 1))
		walk_end = trimmed[trimmed.size() - 1]
	if leap != null:
		var leap_goal: Vector2i = _unit.cell
		var leap_distance: int = _nearest_distance(walk_end, targets)
		for cell: Vector2i in leap_cells:
			var distance: int = _nearest_distance(cell, targets)
			if distance < leap_distance:
				leap_distance = distance
				leap_goal = cell
		if leap_goal != _unit.cell:
			await manager.perform_leap(_unit, leap, leap_goal)
			return true
	if trimmed.size() < 2:
		return false
	await manager.perform_move(_unit, trimmed)
	return true


## Marche jusqu'à la case si elle est atteignable à pied, sinon bondit.
func _go_to(manager: BattleManager, cell: Vector2i, reachable: Dictionary[Vector2i, int],
		leap: AbilityData) -> void:
	if reachable.has(cell) or leap == null:
		await manager.perform_move(_unit, _unit.grid.find_path(_unit.cell, cell))
	else:
		await manager.perform_leap(_unit, leap, cell)


func _get_leap() -> AbilityData:
	var data: EnemyData = _unit.enemy_data
	if data == null:
		return null
	var leap: AbilityData = data.get_ability(AbilityData.Kind.LEAP)
	if leap != null and _unit.stats.has_ap(leap.ap_cost):
		return leap
	return null


## Cherche une direction où charger : un soldat en ligne droite, à distance 2 ou plus, VU depuis
## la case actuelle (un couvert bas ne cache pas la vue : la bête peut donc s'y fracasser).
## Retourne {"ability": AbilityData, "direction": Vector2i} ou {}.
func _find_charge() -> Dictionary:
	var data: EnemyData = _unit.enemy_data
	if data == null:
		return {}
	var ability: AbilityData = data.get_ability(AbilityData.Kind.CHARGE)
	if ability == null or not _unit.stats.has_ap(ability.ap_cost):
		return {}
	var grid: GridService = _unit.grid
	for direction: Vector2i in GridService.NEIGHBORS:
		var cell: Vector2i = _unit.cell
		for step: int in range(1, ability.reach + 2):
			cell += direction
			if not grid.is_in_bounds(cell):
				break
			var occupant: BattleUnit = grid.get_occupant(cell) as BattleUnit
			if occupant == null:
				if grid.blocks_sight(cell):
					break
				continue
			if occupant.team != BattleUnit.Team.PLAYER or step < 2:
				break
			if grid.has_line_of_sight(_unit.cell, cell):
				var plan: Dictionary = AbilityService.plan_charge(_unit, ability, direction)
				if plan["victim"] != null or plan["crashed"]:
					return {"ability": ability, "direction": direction}
			break
	return {}


## Case atteignable la plus éloignée des soldats d'où un tir reste possible ("kiter").
func _find_retreat_cell(targets: Array[BattleUnit]) -> Vector2i:
	var reachable: Dictionary[Vector2i, int] = _unit.movement.get_reachable_cells()
	var best_cell: Vector2i = _unit.cell
	var best_score: int = _nearest_distance(_unit.cell, targets) * 10
	for cell: Vector2i in reachable:
		if cell == _unit.cell:
			continue
		var can_shoot: bool = false
		for target: BattleUnit in targets:
			if _unit.attack.can_attack_from(cell, target):
				can_shoot = true
				break
		if not can_shoot:
			continue
		var score: int = _nearest_distance(cell, targets) * 10 \
				+ _unit.grid.get_height(cell) * 2
		for target: BattleUnit in targets:
			score += _unit.grid.get_cover(target.cell, cell) * 3
		if score > best_score:
			best_score = score
			best_cell = cell
	return best_cell


func _nearest_distance(from_cell: Vector2i, targets: Array[BattleUnit]) -> int:
	var best: int = 1 << 20
	for target: BattleUnit in targets:
		best = mini(best, _unit.grid.get_distance(from_cell, target.cell))
	return best


## Cible la plus "rentable" : part des PV retirée, pondérée par la chance de toucher.
## Profil "pack" : la meute se concentre sur le soldat déjà entouré de ses congénères.
func _pick_target(candidates: Array[BattleUnit], manager: BattleManager) -> BattleUnit:
	var focus_pack: bool = _unit.enemy_data != null and _unit.enemy_data.behavior == BEHAVIOR_PACK
	var best: BattleUnit = candidates[0]
	var best_score: float = -1.0
	for candidate: BattleUnit in candidates:
		var damage: int = _unit.attack.get_damage_against(candidate)
		var score: float = float(damage) / float(maxi(candidate.stats.hp, 1)) \
				* float(_unit.attack.get_hit_chance(candidate))
		if focus_pack:
			var allies_near: int = 0
			for ally: BattleUnit in manager.get_units(BattleUnit.Team.ENEMY):
				if ally != _unit and _unit.grid.get_distance(ally.cell, candidate.cell) <= 2:
					allies_near += 1
			score *= 1.0 + 0.3 * float(allies_near)
		if score > best_score:
			best_score = score
			best = candidate
	return best


## Plus court chemin vers une case libre adjacente à une cible (les unités bloquent le passage).
func _find_approach_path(targets: Array[BattleUnit]) -> Array[Vector2i]:
	var best: Array[Vector2i] = []
	for target: BattleUnit in targets:
		for direction: Vector2i in GridService.NEIGHBORS:
			var goal: Vector2i = target.cell + direction
			if not _unit.grid.is_free(goal):
				continue
			var path: Array[Vector2i] = _unit.grid.find_path(_unit.cell, goal)
			if path.size() < 2:
				continue
			if best.is_empty() or path.size() < best.size():
				best = path
	return best
