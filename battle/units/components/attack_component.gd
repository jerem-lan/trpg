class_name AttackComponent
extends Node
## Attaque et soin : portée, ligne de vue, probabilité de toucher, dégâts.
## Ne modifie que la cible (via son StatsComponent) ; les PA sont gérés par le BattleManager.

@onready var _unit: BattleUnit = get_parent() as BattleUnit


## Une unité sans arme (dégâts ou portée à 0) ne peut pas attaquer.
func has_weapon() -> bool:
	var s: UnitStats = _unit.stats.values
	return s.damage > 0 and s.attack_range > 0


## Portée + ligne de vue entre deux cases, indépendamment de qui s'y trouve.
func can_hit_cell(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not has_weapon():
		return false
	var distance: int = _unit.grid.get_distance(from_cell, to_cell)
	return distance >= 1 \
			and distance <= _unit.stats.values.attack_range \
					+ _unit.grid.get_high_ground_bonus(from_cell, to_cell) \
			and _unit.grid.has_line_of_sight(from_cell, to_cell)


## L'unité pourrait-elle toucher `target` si elle se tenait sur `from_cell` ?
func can_attack_from(from_cell: Vector2i, target: BattleUnit) -> bool:
	if target == null or not target.is_alive() or target.team == _unit.team:
		return false
	return can_hit_cell(from_cell, target.cell)


## Couvert dont bénéficie la case `to_cell` face à un tir parti de `from_cell`.
func get_cover_against(from_cell: Vector2i, to_cell: Vector2i) -> int:
	return _unit.grid.get_cover(from_cell, to_cell)


## Chance de toucher (%) d'un tir de `from_cell` sur `to_cell`, couvert de la cible compris.
func get_hit_chance_from(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var penalty: int = BattleRules.get_cover_penalty(get_cover_against(from_cell, to_cell))
	return clampi(_unit.stats.values.accuracy - penalty,
			BattleRules.MIN_HIT_CHANCE, BattleRules.MAX_HIT_CHANCE)


## Chance de toucher `target` depuis la position actuelle de l'unité.
func get_hit_chance(target: BattleUnit) -> int:
	return get_hit_chance_from(_unit.cell, target.cell)


func get_damage_against(target: BattleUnit) -> int:
	return maxi(1, _unit.stats.values.damage - target.stats.values.defense)


## Jette les dés et applique les dégâts. Retourne {"hit": bool, "damage": int}.
func resolve_attack(target: BattleUnit) -> Dictionary:
	var hit: bool = randi_range(1, 100) <= get_hit_chance(target)
	var dealt: int = 0
	if hit:
		dealt = target.stats.take_damage(get_damage_against(target))
	return {"hit": hit, "damage": dealt}


func can_heal(target: BattleUnit) -> bool:
	if target == null or not target.is_alive() or target.team != _unit.team:
		return false
	if _unit.stats.values.heal_power <= 0:
		return false
	if target.stats.hp >= target.stats.values.max_hp:
		return false
	return _unit.grid.get_distance(_unit.cell, target.cell) <= BattleRules.HEAL_RANGE


## Retourne les PV réellement rendus.
func resolve_heal(target: BattleUnit) -> int:
	return target.stats.heal(_unit.stats.values.heal_power)
