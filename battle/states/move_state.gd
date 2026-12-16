class_name MoveState
extends BattleState
## Déplacement : anime le mouvement (entrées bloquées), débite les PA, puis
## repasse à la sélection (ou au tour ennemi si plus personne n'a de PA).

var _active: bool = false


func enter(payload: Dictionary = {}) -> void:
	_active = true
	var unit: BattleUnit = payload.get("unit") as BattleUnit
	var path: Array[Vector2i] = []
	path.assign(payload.get("path", []))
	manager.highlights.clear_all()
	manager.preview_changed.emit({})

	await manager.perform_move(unit, path)

	if not _active:
		return
	if manager.check_battle_end():
		return  # ex. extraction réussie
	if manager.all_player_ap_spent():
		manager.end_player_turn()
	else:
		manager.transition_to(BattleManager.STATE_SELECT, {"unit": unit})


func exit() -> void:
	_active = false
