class_name SelectState
extends BattleState
## Tour du joueur : sélection d'une unité, aperçu des déplacements (avec cibles et exposition
## de la case visée), déplacement par clic, lancement d'une action (attaque / soin).
##
## Aperçu au survol d'une case atteignable :
##  - chemin en vert, cibles touchables DEPUIS cette case en rouge vif ;
##  - la case devient orange si un ennemi peut y toucher votre unité (exposée), blanche sinon.

const NO_CELL: Vector2i = Vector2i(-9999, -9999)

var _hover_cell: Vector2i = NO_CELL
var _reachable: Dictionary[Vector2i, int] = {}
var _busy: bool = false


func enter(payload: Dictionary = {}) -> void:
	_busy = false
	var is_new_turn: bool = payload.get("new_turn", false)
	if is_new_turn:
		manager.start_player_turn()
		if manager.check_battle_end():
			return  # le poison a pu tuer le dernier soldat
		if manager.all_player_ap_spent():
			manager.log_message.emit("Toute l'escouade est hors d'état d'agir.")
			manager.end_player_turn()
			return
	var keep: BattleUnit = null
	var candidate: Variant = payload.get("unit")
	if is_instance_valid(candidate):
		keep = candidate as BattleUnit
	if keep != null and (not keep.is_alive() or not keep.stats.has_ap()):
		keep = null
	manager.select_unit(keep)
	if keep == null and is_new_turn:
		manager.select_next_unit()
	_hover_cell = NO_CELL
	_refresh()


func exit() -> void:
	manager.highlights.clear_all()
	manager.preview_changed.emit({})


func handle_input(event: InputEvent) -> void:
	if _busy:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		var cell: Vector2i = manager.grid.mouse_to_cell()
		if cell != _hover_cell:
			_hover_cell = cell
			_refresh()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			_on_left_click(manager.grid.mouse_to_cell())
		MOUSE_BUTTON_RIGHT:
			manager.select_unit(null)
			_refresh()


func handle_command(command: StringName) -> void:
	if _busy:
		return
	match command:
		&"interact":
			_interact()
		&"attack":
			_start_action(&"attack")
		&"heal":
			_start_action(&"heal")
		&"end_unit":
			var unit: BattleUnit = manager.selected_unit
			if unit != null:
				unit.stats.end_turn()
				manager.board_changed.emit()
				if manager.all_player_ap_spent():
					manager.end_player_turn()
				else:
					manager.select_next_unit()
					_refresh()
		&"end_turn":
			manager.end_player_turn()
		&"toggle_threat":
			manager.show_threat = not manager.show_threat
			_refresh()
		&"next_unit":
			manager.select_next_unit()
			_refresh()
		&"cancel":
			manager.select_unit(null)
			_refresh()


func _on_left_click(cell: Vector2i) -> void:
	var unit: BattleUnit = manager.selected_unit
	var occupant: BattleUnit = manager.get_unit_at(cell)

	if occupant != null and occupant.team == BattleUnit.Team.PLAYER:
		if occupant.stats.has_ap():
			manager.select_unit(occupant)
			_refresh()
		else:
			manager.log_message.emit("%s n'a plus de points d'action." % occupant.display_name)
		return
	if unit == null:
		return

	if occupant != null:  # ennemi : attaque directe si possible depuis la case actuelle
		if unit.stats.has_ap(BattleRules.ATTACK_AP_COST) \
				and unit.attack.can_attack_from(unit.cell, occupant):
			manager.transition_to(BattleManager.STATE_ACTION,
					{"unit": unit, "mode": &"attack", "target": occupant})
		else:
			manager.log_message.emit(
					"%s est hors de portée ou hors de vue." % occupant.display_name)
		return

	if cell != unit.cell and _reachable.has(cell):
		manager.transition_to(BattleManager.STATE_MOVE,
				{"unit": unit, "path": manager.grid.find_path(unit.cell, cell)})


## Analyse du premier terminal voisin de l'unité sélectionnée.
func _interact() -> void:
	var unit: BattleUnit = manager.selected_unit
	if unit == null:
		return
	if not unit.stats.has_ap(BattleRules.INTERACT_AP_COST):
		manager.log_message.emit("Pas assez de points d'action.")
		return
	var cells: Array[Vector2i] = manager.get_interaction_cells(unit)
	if cells.is_empty():
		manager.log_message.emit("Aucun objet à analyser à côté de cette unité.")
		return
	_busy = true
	manager.highlights.clear_all()
	await manager.perform_interact(unit, cells[0])
	_busy = false
	if manager.check_battle_end():
		return
	if manager.all_player_ap_spent():
		manager.end_player_turn()
		return
	manager.select_unit(unit if unit.stats.has_ap() else null)
	if manager.selected_unit == null:
		manager.select_next_unit()
	_refresh()


func _start_action(mode: StringName) -> void:
	var unit: BattleUnit = manager.selected_unit
	if unit == null:
		return
	var cost: int = BattleRules.HEAL_AP_COST if mode == &"heal" else BattleRules.ATTACK_AP_COST
	if not unit.stats.has_ap(cost):
		manager.log_message.emit("Pas assez de points d'action.")
		return
	var targets: Array[BattleUnit] = []
	if mode == &"heal":
		targets = manager.get_heal_targets(unit)
	else:
		targets = manager.get_targets_from(unit, unit.cell)
	if targets.is_empty():
		manager.log_message.emit("Aucune cible à portée.")
		return
	manager.transition_to(BattleManager.STATE_ACTION, {"unit": unit, "mode": mode})


func _refresh() -> void:
	var highlights: HighlightController = manager.highlights
	highlights.clear_all()
	if manager.show_threat:
		highlights.show_cells(manager.get_threat_cells(), HighlightController.Kind.THREAT)

	var unit: BattleUnit = manager.selected_unit
	if unit == null:
		manager.preview_changed.emit({})
		return

	_reachable = {}
	if unit.stats.has_ap(BattleRules.MOVE_AP_COST):
		_reachable = unit.movement.get_reachable_cells()
	var move_cells: Array[Vector2i] = []
	for cell: Vector2i in _reachable:
		if cell != unit.cell:
			move_cells.append(cell)
	highlights.show_cells(move_cells, HighlightController.Kind.MOVE)

	var previewing: bool = _hover_cell != unit.cell and _reachable.has(_hover_cell)

	# Case actuelle : orange si un ennemi peut déjà y toucher l'unité.
	var current_exposed: bool = not manager.get_exposure(unit.cell, unit.team).is_empty()
	highlights.show_cells([unit.cell] as Array[Vector2i],
			HighlightController.Kind.DANGER if current_exposed else HighlightController.Kind.HOVER)

	if previewing:
		_show_move_preview(unit)
		return

	# Pas d'aperçu de déplacement : cibles touchables depuis la case actuelle.
	if unit.stats.has_ap(BattleRules.ATTACK_AP_COST):
		var target_cells: Array[Vector2i] = []
		for target: BattleUnit in manager.get_targets_from(unit, unit.cell):
			target_cells.append(target.cell)
		highlights.show_cells(target_cells, HighlightController.Kind.TARGET)

	var hovered: BattleUnit = manager.get_unit_at(_hover_cell)
	if hovered != null and hovered.team != unit.team:
		manager.preview_changed.emit(_describe_target(unit, hovered))
	else:
		manager.preview_changed.emit({})


func _show_move_preview(unit: BattleUnit) -> void:
	var highlights: HighlightController = manager.highlights
	highlights.show_cells(manager.grid.find_path(unit.cell, _hover_cell),
			HighlightController.Kind.PATH)

	var target_cells: Array[Vector2i] = []
	var target_infos: Array[Dictionary] = []
	if unit.stats.has_ap(BattleRules.MOVE_AP_COST + BattleRules.ATTACK_AP_COST):
		for target: BattleUnit in manager.get_targets_from(unit, _hover_cell):
			target_cells.append(target.cell)
			target_infos.append({
				"name": target.display_name,
				"chance": unit.attack.get_hit_chance_from(_hover_cell, target.cell),
				"cover": unit.attack.get_cover_against(_hover_cell, target.cell),
				"damage": unit.attack.get_damage_against(target),
			})
	highlights.show_cells(target_cells, HighlightController.Kind.TARGET)

	var exposed_names: Array[String] = []
	for hostile: BattleUnit in manager.get_exposure(_hover_cell, unit.team):
		exposed_names.append("%s (%d %%)" % [hostile.display_name,
				hostile.attack.get_hit_chance_from(hostile.cell, _hover_cell)])
	highlights.show_cells([_hover_cell] as Array[Vector2i],
			HighlightController.Kind.DANGER if not exposed_names.is_empty() \
			else HighlightController.Kind.HOVER)

	manager.preview_changed.emit({
		"kind": "move",
		"cell": _hover_cell,
		"can_attack_after": unit.stats.has_ap(
				BattleRules.MOVE_AP_COST + BattleRules.ATTACK_AP_COST),
		"targets": target_infos,
		"exposed_to": exposed_names,
		"cover_here": _best_cover_here(unit),
	})


## Pire couvert (pour l'ennemi) dont la case survolée bénéficie : la meilleure protection
## parmi les ennemis qui pourraient y tirer ; sinon, celle face à l'ennemi le plus proche.
func _best_cover_here(unit: BattleUnit) -> int:
	var best: int = GridService.Cover.NONE
	for hostile: BattleUnit in manager.get_units(
			BattleUnit.Team.ENEMY if unit.team == BattleUnit.Team.PLAYER else BattleUnit.Team.PLAYER):
		if hostile.attack.can_hit_cell(hostile.cell, _hover_cell):
			best = maxi(best, manager.grid.get_cover(hostile.cell, _hover_cell))
	return best


func _describe_target(unit: BattleUnit, target: BattleUnit) -> Dictionary:
	var distance: int = manager.grid.get_distance(unit.cell, target.cell)
	return {
		"kind": "target",
		"name": target.display_name,
		"hp": target.stats.hp,
		"max_hp": target.stats.values.max_hp,
		"chance": unit.attack.get_hit_chance(target),
		"cover": unit.attack.get_cover_against(unit.cell, target.cell),
		"damage": unit.attack.get_damage_against(target),
		"distance": distance,
		"range": unit.get_attack_range() + manager.grid.get_high_ground_bonus(unit.cell, target.cell),
		"has_weapon": unit.attack.has_weapon(),
		"line_of_sight": manager.grid.has_line_of_sight(unit.cell, target.cell),
		"traits": _describe_traits(target),
	}


## Compétences, venin et statuts d'une unité, en clair (affichés dans l'aperçu de survol).
func _describe_traits(target: BattleUnit) -> Array[String]:
	var lines: Array[String] = []
	var data: EnemyData = target.enemy_data
	if data != null:
		for ability: AbilityData in data.abilities:
			if ability != null:
				lines.append(ability.get_description())
		if data.on_hit_status != &"":
			lines.append("Ses coups infligent : %s (%d tours)" % [
					BattleStatus.get_label(data.on_hit_status), data.on_hit_status_turns])
	var status_text: String = target.stats.get_status_text()
	if status_text != "":
		lines.append("Statuts : " + status_text)
	return lines
