class_name ResultState
extends BattleState
## Fin de combat : construit le MissionResult et le présente à l'UI.
## Le renvoi vers le GameState se fait quand le joueur confirme (manager.confirm_result()).


func enter(payload: Dictionary = {}) -> void:
	manager.highlights.clear_all()
	manager.select_unit(null)
	manager.preview_changed.emit({})
	var victory: bool = payload.get("victory", false)
	manager.result_ready.emit(manager.build_result(victory))
