class_name ActionState
extends BattleState
## Action : ciblage d'une attaque ou d'un soin. Les cibles valides sont en rouge vif,
## la zone de portée (avec ligne de vue) en rouge léger. Clic sur une cible pour valider,
## clic droit / Échap pour annuler. Si une cible est fournie dans le payload, l'action est
## exécutée immédiatement (clic direct sur un ennemi depuis la sélection).

const NO_CELL: Vector2i = Vector2i(-9999, -9999)

var _active: bool = false
var _busy: bool = false
var _unit: BattleUnit = null
var _mode: StringName = &"attack"
var _targets: Array[BattleUnit] = []
var _hover_cell: Vector2i = NO_CELL


func enter(payload: Dictionary = {}) -> void:
	_active = true
	_busy = false
	_hover_cell = NO_CELL
	_unit = payload.get("unit") as BattleUnit
	_mode = payload.get("mode", &"attack")

	var preset: BattleUnit = payload.get("target") as BattleUnit
	if preset != null:
		_resolve(preset)
		return

	if _mode == &"heal":
		_targets = manager.get_heal_targets(_unit)
	else:
		_targets = manager.get_targets_from(_unit, _unit.cell)
	if _targets.is_empty():
		manager.log_message.emit("Aucune cible à portée.")
		manager.transition_to(BattleManager.STATE_SELECT, {"unit": _unit})
		return
	_show_zone()


func exit() -> void:
	_active = false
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
			_update_preview()
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			var target: BattleUnit = manager.get_unit_at(manager.grid.mouse_to_cell())
			if target != null and target in _targets:
				_resolve(target)
		MOUSE_BUTTON_RIGHT:
			_cancel()


func handle_command(command: StringName) -> void:
	if command == &"cancel" and not _busy:
		_cancel()


func _cancel() -> void:
	manager.transition_to(BattleManager.STATE_SELECT, {"unit": _unit})


func _show_zone() -> void:
	var highlights: HighlightController = manager.highlights
	highlights.clear_all()
	if _mode == &"heal":
		highlights.show_cells(
				manager.grid.get_cells_in_range(_unit.cell, BattleRules.HEAL_RANGE, true),
				HighlightController.Kind.MOVE)
	else:
		highlights.show_cells(
				manager.grid.get_attackable_cells(_unit.cell, _unit.get_attack_range()),
				HighlightController.Kind.ATTACK)
	var target_cells: Array[Vector2i] = []
	for target: BattleUnit in _targets:
		target_cells.append(target.cell)
	highlights.show_cells(target_cells, HighlightController.Kind.TARGET)


func _update_preview() -> void:
	var hovered: BattleUnit = manager.get_unit_at(_hover_cell)
	if hovered == null or not (hovered in _targets):
		manager.preview_changed.emit({})
		return
	if _mode == &"heal":
		manager.preview_changed.emit({
			"kind": "heal",
			"name": hovered.display_name,
			"hp": hovered.stats.hp,
			"max_hp": hovered.stats.values.max_hp,
			"amount": mini(_unit.stats.values.heal_power,
					hovered.stats.values.max_hp - hovered.stats.hp),
		})
	else:
		manager.preview_changed.emit({
			"kind": "target",
			"name": hovered.display_name,
			"hp": hovered.stats.hp,
			"max_hp": hovered.stats.values.max_hp,
			"chance": _unit.attack.get_hit_chance(hovered),
			"cover": _unit.attack.get_cover_against(_unit.cell, hovered.cell),
			"damage": _unit.attack.get_damage_against(hovered),
			"distance": manager.grid.get_distance(_unit.cell, hovered.cell),
			"range": _unit.get_attack_range() + manager.grid.get_high_ground_bonus(_unit.cell, hovered.cell),
			"has_weapon": true,
			"line_of_sight": true,
		})


func _resolve(target: BattleUnit) -> void:
	if _busy:
		return
	_busy = true
	manager.highlights.clear_all()
	manager.preview_changed.emit({})

	if _mode == &"heal":
		await manager.perform_heal(_unit, target)
	else:
		await manager.perform_attack(_unit, target)

	if not _active:
		return
	if manager.check_battle_end():
		return
	if manager.all_player_ap_spent():
		manager.end_player_turn()
	else:
		manager.transition_to(BattleManager.STATE_SELECT, {"unit": _unit})
