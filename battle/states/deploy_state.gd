class_name DeployState
extends BattleState
## Déploiement : le joueur replace ses soldats dans la zone de spawn (cases bleues).
## Clic sur un soldat = le sélectionner ; clic sur une case libre = l'y placer ;
## clic sur un autre soldat = échange. Entrée (ou bouton) pour commencer.

var _selected: BattleUnit = null
var _zone: Array[Vector2i] = []


func enter(_payload: Dictionary = {}) -> void:
	_selected = null
	_zone = _compute_zone()
	manager.select_unit(null)
	manager.preview_changed.emit({})
	manager.log_message.emit(
			"Déploiement : cliquez un soldat puis une case bleue. Entrée pour commencer.")
	_refresh()


func exit() -> void:
	manager.highlights.clear_all()
	manager.select_unit(null)


func handle_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			_on_left_click(manager.grid.mouse_to_cell())
		MOUSE_BUTTON_RIGHT:
			_set_selected(null)


func handle_command(command: StringName) -> void:
	match command:
		&"confirm":
			manager.transition_to(BattleManager.STATE_SELECT, {"new_turn": true})
		&"cancel":
			_set_selected(null)


func _compute_zone() -> Array[Vector2i]:
	var zone: Array[Vector2i] = []
	for cell: Vector2i in manager.map.player_spawn_cells:
		if manager.grid.is_walkable(cell):
			zone.append(cell)
	for unit: BattleUnit in manager.player_units:
		if not (unit.cell in zone):
			zone.append(unit.cell)
	return zone


func _on_left_click(cell: Vector2i) -> void:
	var occupant: BattleUnit = manager.get_unit_at(cell)
	if occupant != null:
		if occupant.team != BattleUnit.Team.PLAYER:
			return
		if _selected == null:
			_set_selected(occupant)
		elif _selected == occupant:
			_set_selected(null)
		else:
			manager.swap_or_place(_selected, cell)
			_refresh()
		return
	if _selected != null and cell in _zone:
		manager.swap_or_place(_selected, cell)
		_refresh()


func _set_selected(unit: BattleUnit) -> void:
	_selected = unit
	manager.select_unit(unit)
	_refresh()


func _refresh() -> void:
	manager.highlights.clear_all()
	manager.highlights.show_cells(_zone, HighlightController.Kind.MOVE)
	if _selected != null:
		manager.highlights.show_cells([_selected.cell] as Array[Vector2i],
				HighlightController.Kind.HOVER)
