class_name EnemyTurnState
extends BattleState
## Tour de l'IA : chaque ennemi joue ses PA l'un après l'autre (par initiative décroissante),
## puis le tour du joueur recommence.

var _active: bool = false


func enter(_payload: Dictionary = {}) -> void:
	_active = true
	manager.highlights.clear_all()
	manager.select_unit(null)
	manager.preview_changed.emit({})
	manager.start_enemy_turn()
	manager.update_alerts()
	await get_tree().create_timer(0.5).timeout

	var order: Array[BattleUnit] = manager.get_units(BattleUnit.Team.ENEMY)
	order.sort_custom(func(a: BattleUnit, b: BattleUnit) -> bool:
		return a.stats.values.initiative > b.stats.values.initiative)

	for enemy: BattleUnit in order:
		if not _active:
			return
		if not is_instance_valid(enemy) or not enemy.is_alive():
			continue
		manager.update_alerts()  # un déplacement précédent a pu en réveiller d'autres
		if not enemy.alerted:
			continue  # en veille : il ne bouge pas et on ne perd pas de temps
		await enemy.ai.play_turn(manager)
		if not _active or manager.check_battle_end():
			return
		await get_tree().create_timer(0.25).timeout

	if not _active:
		return
	manager.turn_number += 1
	if manager.check_battle_end():
		return  # ex. objectif « tenir N tours » atteint
	manager.transition_to(BattleManager.STATE_SELECT, {"new_turn": true})


func exit() -> void:
	_active = false
