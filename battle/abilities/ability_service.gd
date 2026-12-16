class_name AbilityService
extends RefCounted
## Géométrie des compétences (bond, charge) : cases valides, trajectoire, zone de menace.
## Pure logique de grille, sans animation : utilisée par l'IA, l'aperçu de menace et le BattleManager.


## Cases où `unit` peut atterrir avec un bond : libres, à 2 cases ou plus (1 case = simple pas),
## écart d'altitude franchissable. Les obstacles et unités survolés ne comptent pas.
static func get_leap_cells(unit: BattleUnit, ability: AbilityData) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var grid: GridService = unit.grid
	for cell: Vector2i in grid.get_cells_in_range(unit.cell, ability.reach):
		if grid.get_distance(unit.cell, cell) < 2 or not grid.is_free(cell):
			continue
		if absi(grid.get_height(cell) - grid.get_height(unit.cell)) > GridService.MAX_STEP_HEIGHT:
			continue
		out.append(cell)
	return out


## Simule une charge dans une direction (une des 4 de GridService.NEIGHBORS).
## Retourne {"path": Array[Vector2i] (case de départ incluse), "victim": BattleUnit ou null,
## "crashed": bool}. La course s'arrête devant la première unité (adverse = touchée, alliée =
## simple blocage), devant un trou ou le bord de la carte (sans dégât), et percute un obstacle
## (couvert bas, mur, falaise) en s'étourdissant.
static func plan_charge(unit: BattleUnit, ability: AbilityData, direction: Vector2i) -> Dictionary:
	var grid: GridService = unit.grid
	var path: Array[Vector2i] = [unit.cell]
	var victim: BattleUnit = null
	var crashed: bool = false
	var current: Vector2i = unit.cell
	for i: int in ability.reach:
		var next: Vector2i = current + direction
		if not grid.is_in_bounds(next):
			break
		var occupant: BattleUnit = grid.get_occupant(next) as BattleUnit
		if occupant != null:
			if occupant.team != unit.team:
				victim = occupant
			break
		if grid.is_obstacle(next) or (not grid.is_hole(next) and not grid.can_step(current, next)):
			crashed = true
			break
		if grid.is_hole(next):
			break
		path.append(next)
		current = next
	return {"path": path, "victim": victim, "crashed": crashed}


## Dégâts d'une charge ayant parcouru `distance` cases, avant défense.
static func get_charge_damage(ability: AbilityData, distance: int) -> int:
	return ability.damage + ability.damage_per_cell * distance


## Zone dangereuse due aux compétences de `unit` (pour l'aperçu de menace du joueur).
static func get_threat_cells(unit: BattleUnit) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if unit.enemy_data == null:
		return cells
	var grid: GridService = unit.grid
	var leap: AbilityData = unit.enemy_data.get_ability(AbilityData.Kind.LEAP)
	if leap != null:
		var reach: int = leap.reach + maxi(unit.get_attack_range(), 1)
		for cell: Vector2i in grid.get_cells_in_range(unit.cell, reach):
			if grid.is_walkable(cell):
				cells.append(cell)
	var charge: AbilityData = unit.enemy_data.get_ability(AbilityData.Kind.CHARGE)
	if charge != null:
		for direction: Vector2i in GridService.NEIGHBORS:
			var cell: Vector2i = unit.cell
			for i: int in charge.reach + 1:
				cell += direction
				if not grid.is_in_bounds(cell) or grid.blocks_sight(cell):
					break
				if grid.is_walkable(cell):
					cells.append(cell)
	return cells
