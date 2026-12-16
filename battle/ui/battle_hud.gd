class_name BattleHUD
extends CanvasLayer
## Interface du combat. AUCUNE logique de jeu : elle écoute les signaux du BattleManager
## (état, sélection, journal, aperçu, résultat) et lui renvoie des commandes via
## request_command(). L'interface est construite par code : aucune scène à câbler.

## Demande l'ouverture du menu pause (le HUD ne le gère pas lui-même).
signal menu_requested

const LOG_MAX_LINES: int = 7

var _manager: BattleManager = null
var _state_name: StringName = &""

var _phase_label: Label
var _unit_label: Label
var _preview_label: Label
var _log_label: Label
var _result_panel: PanelContainer
var _result_label: Label
var _objective_label: Label
var _banner: Label
var _banner_tween: Tween = null
var _buttons: Dictionary[StringName, Button] = {}
var _log_lines: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_build_ui()


## À appeler une fois par Battle, avant manager.start().
func bind(manager: BattleManager) -> void:
	_manager = manager
	manager.state_changed.connect(_on_state_changed)
	manager.turn_started.connect(_on_turn_started)
	manager.selection_changed.connect(_on_selection_changed)
	manager.board_changed.connect(_refresh_panels)
	manager.log_message.connect(_add_log)
	manager.preview_changed.connect(_on_preview_changed)
	manager.result_ready.connect(_on_result_ready)
	manager.objectives_changed.connect(_on_objectives_changed)


# ============================================================================
# Construction
# ============================================================================

func _build_ui() -> void:
	var margin: MarginContainer = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)

	var root: VBoxContainer = VBoxContainer.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root)

	# --- Bandeau du haut : phase en cours ---
	var top_panel: PanelContainer = PanelContainer.new()
	top_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root.add_child(top_panel)
	_phase_label = Label.new()
	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	top_panel.add_child(top_row)
	top_row.add_child(_phase_label)
	var menu_button: Button = Button.new()
	menu_button.text = "Menu [Échap]"
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	top_row.add_child(menu_button)

	# --- Objectifs de la mission ---
	var objective_panel: PanelContainer = PanelContainer.new()
	objective_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root.add_child(objective_panel)
	_objective_label = Label.new()
	_objective_label.custom_minimum_size = Vector2(280.0, 0.0)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_panel.add_child(_objective_label)

	# --- Espace central (laisse la carte visible et cliquable) ---
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	# --- Bas : unité + boutons | aperçu | journal ---
	var bottom: HBoxContainer = HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 12)
	root.add_child(bottom)

	var unit_panel: PanelContainer = PanelContainer.new()
	unit_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(unit_panel)
	var unit_box: VBoxContainer = VBoxContainer.new()
	unit_panel.add_child(unit_box)
	_unit_label = Label.new()
	_unit_label.custom_minimum_size = Vector2(300.0, 0.0)
	unit_box.add_child(_unit_label)
	var button_row: HFlowContainer = HFlowContainer.new()
	button_row.custom_minimum_size = Vector2(300.0, 0.0)
	unit_box.add_child(button_row)
	_add_button(button_row, &"attack", "Attaque [A]")
	_add_button(button_row, &"heal", "Soin [H]")
	_add_button(button_row, &"interact", "Interagir [I]")
	_add_button(button_row, &"end_unit", "Fin d'unité [Espace]")
	_add_button(button_row, &"end_turn", "Fin du tour [E]")
	_add_button(button_row, &"toggle_threat", "Menaces [T]")
	_add_button(button_row, &"cancel", "Annuler [Clic droit]")
	_add_button(button_row, &"confirm", "Commencer [Entrée]")

	var preview_panel: PanelContainer = PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(preview_panel)
	_preview_label = Label.new()
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_label.custom_minimum_size = Vector2(260.0, 60.0)
	preview_panel.add_child(_preview_label)

	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(log_panel)
	_log_label = Label.new()
	_log_label.custom_minimum_size = Vector2(340.0, 0.0)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_panel.add_child(_log_label)

	# --- Écran de résultat (centré, masqué) ---
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_panel = PanelContainer.new()
	_result_panel.visible = false
	center.add_child(_result_panel)
	var result_box: VBoxContainer = VBoxContainer.new()
	_result_panel.add_child(result_box)
	_result_label = Label.new()
	_result_label.custom_minimum_size = Vector2(320.0, 0.0)
	result_box.add_child(_result_label)
	var continue_button: Button = Button.new()
	continue_button.text = "Continuer"
	continue_button.focus_mode = Control.FOCUS_NONE
	continue_button.pressed.connect(_on_continue_pressed)
	result_box.add_child(continue_button)

	# --- Bandeau de tour (apparaît puis s'efface) ---
	_banner = Label.new()
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_font_size_override("font_size", 42)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_top = 130.0
	_banner.offset_bottom = 240.0

	_update_buttons()


func _add_button(parent: Control, command: StringName, label: String) -> void:
	var button: Button = Button.new()
	button.text = label
	# Pas de focus clavier : Espace / Entrée ne doivent pas "cliquer" un bouton par erreur.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_command_pressed.bind(command))
	parent.add_child(button)
	_buttons[command] = button


# ============================================================================
# Réactions aux signaux
# ============================================================================

func _on_command_pressed(command: StringName) -> void:
	if _manager != null:
		_manager.request_command(command)


func _on_continue_pressed() -> void:
	if _manager != null:
		_manager.confirm_result()


func _on_state_changed(_previous: StringName, current: StringName) -> void:
	_state_name = current
	_refresh_panels()


func _on_turn_started(team: BattleUnit.Team, turn: int) -> void:
	_refresh_panels()
	if team == BattleUnit.Team.PLAYER:
		_show_banner("TOUR %d\nÀ vous de jouer" % turn, Color(0.55, 0.8, 1.0))
	else:
		_show_banner("TOUR %d\nLes ennemis jouent" % turn, Color(1.0, 0.5, 0.42))


func _show_banner(text: String, color: Color) -> void:
	if _banner == null:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.text = text
	_banner.modulate = Color(color, 0.0)
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(0.9)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.45)


func _on_selection_changed(_unit: BattleUnit) -> void:
	_refresh_panels()


func _refresh_panels() -> void:
	_update_phase_label()
	_update_unit_label()
	_update_buttons()


func _update_phase_label() -> void:
	var turn: int = _manager.turn_number if _manager != null else 1
	match _state_name:
		BattleManager.STATE_DEPLOY:
			_phase_label.text = "Déploiement : placez vos soldats"
		BattleManager.STATE_SELECT, BattleManager.STATE_MOVE, BattleManager.STATE_ACTION:
			_phase_label.text = "Tour %d : joueur" % turn
		BattleManager.STATE_ENEMY_TURN:
			_phase_label.text = "Tour %d : ennemis" % turn
		BattleManager.STATE_RESULT:
			_phase_label.text = "Fin du combat"
		_:
			_phase_label.text = ""


func _get_selected_unit() -> BattleUnit:
	if _manager == null or not is_instance_valid(_manager.selected_unit):
		return null
	return _manager.selected_unit


func _update_unit_label() -> void:
	var unit: BattleUnit = _get_selected_unit()
	if unit == null:
		_unit_label.text = "Aucune unité sélectionnée"
		return
	var s: UnitStats = unit.stats.values
	_unit_label.text = "%s (%s)   altitude %d\nPV %d/%d   PA %d/%d\nDéplacement %d   Portée %d   Dégâts %d\nPrécision %d %%   Défense %d" % [
			unit.display_name, unit.class_label, _manager.grid.get_height(unit.cell), unit.stats.hp, s.max_hp,
			unit.stats.ap, BattleRules.AP_PER_TURN,
			s.move_range, s.attack_range, s.damage, s.accuracy, s.defense]


func _update_buttons() -> void:
	var player_phase: bool = _state_name in [
			BattleManager.STATE_SELECT, BattleManager.STATE_MOVE, BattleManager.STATE_ACTION]
	var interactive: bool = _state_name == BattleManager.STATE_SELECT
	var unit: BattleUnit = _get_selected_unit()
	var has_unit: bool = unit != null

	_set_button(&"attack", player_phase, not (interactive and has_unit \
			and unit.attack.has_weapon() and unit.stats.has_ap(BattleRules.ATTACK_AP_COST)))
	_set_button(&"heal", player_phase and has_unit and unit.stats.values.heal_power > 0,
			not (interactive and has_unit and unit.stats.has_ap(BattleRules.HEAL_AP_COST)))
	var has_terminals: bool = _manager != null and _manager.map != null \
			and _manager.map.get_terminal_count() > 0
	_set_button(&"interact", player_phase and has_terminals,
			not (interactive and has_unit and unit.stats.has_ap(BattleRules.INTERACT_AP_COST) \
			and not _manager.get_interaction_cells(unit).is_empty()))
	_set_button(&"end_unit", player_phase, not (interactive and has_unit))
	_set_button(&"end_turn", player_phase, not interactive)
	_set_button(&"toggle_threat", player_phase, not interactive)
	_set_button(&"cancel", _state_name == BattleManager.STATE_ACTION, false)
	_set_button(&"confirm", _state_name == BattleManager.STATE_DEPLOY, false)


func _set_button(command: StringName, shown: bool, disabled: bool) -> void:
	var button: Button = _buttons.get(command) as Button
	if button == null:
		return
	button.visible = shown
	button.disabled = disabled


func _add_log(text: String) -> void:
	_log_lines.append(text)
	while _log_lines.size() > LOG_MAX_LINES:
		_log_lines.remove_at(0)
	_log_label.text = "\n".join(_log_lines)


func _on_preview_changed(info: Dictionary) -> void:
	if info.is_empty():
		_preview_label.text = ""
		return
	var lines: PackedStringArray = PackedStringArray()
	var kind: String = info.get("kind", "")
	match kind:
		"move":
			var cell: Vector2i = info.get("cell", Vector2i.ZERO)
			lines.append("Destination (%d, %d)" % [cell.x, cell.y])
			var targets: Array = info.get("targets", [])
			if not info.get("can_attack_after", false):
				lines.append("Pas assez de PA pour attaquer après ce déplacement.")
			elif targets.is_empty():
				lines.append("Aucune cible depuis cette case.")
			else:
				lines.append("Cibles depuis cette case :")
				for entry: Dictionary in targets:
					lines.append("  - %s : %d %% de toucher, %d dégâts%s" % [
							entry["name"], entry["chance"], entry["damage"],
							_cover_suffix(entry.get("cover", 0))])
			var exposed: Array = info.get("exposed_to", [])
			if exposed.is_empty():
				lines.append("Aucun ennemi ne peut tirer sur cette case.")
			else:
				var names: PackedStringArray = PackedStringArray()
				for exposed_name: Variant in exposed:
					names.append(str(exposed_name))
				lines.append("ATTENTION, exposé au tir de : %s" % ", ".join(names))
				lines.append("Protection de la case : %s" % _cover_name(info.get("cover_here", 0)))
		"target":
			lines.append("%s (PV %d/%d)" % [info["name"], info["hp"], info["max_hp"]])
			for trait_line: Variant in info.get("traits", []):
				lines.append("  " + str(trait_line))
			if not info.get("has_weapon", true):
				lines.append("Cette unité n'a pas d'arme.")
			elif info["distance"] > info["range"]:
				lines.append("Hors de portée (distance %d, portée %d)." % [
						info["distance"], info["range"]])
			elif not info.get("line_of_sight", true):
				lines.append("Pas de ligne de vue.")
			else:
				lines.append("%d %% de toucher, %d dégâts.%s" % [
						info["chance"], info["damage"], _cover_suffix(info.get("cover", 0))])
		"heal":
			lines.append("%s (PV %d/%d)" % [info["name"], info["hp"], info["max_hp"]])
			lines.append("Soin : +%d PV." % info["amount"])
	_preview_label.text = "\n".join(lines)


func _cover_name(cover: int) -> String:
	match cover:
		GridService.Cover.PARTIAL:
			return "couvert partiel"
		GridService.Cover.TOTAL:
			return "couvert total"
	return "à découvert"


func _cover_suffix(cover: int) -> String:
	if cover == GridService.Cover.NONE:
		return ""
	return " (cible en %s, -%d %%)" % [_cover_name(cover), BattleRules.get_cover_penalty(cover)]


func _on_objectives_changed(lines: PackedStringArray) -> void:
	_objective_label.text = "OBJECTIFS\n" + "\n".join(lines)


func _on_result_ready(result: MissionResult) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("VICTOIRE" if result.victory else "DÉFAITE")
	lines.append("")
	lines.append_array(_manager.objectives.get_lines())
	lines.append("")
	lines.append("Butin : " + Economy.describe(Economy.loot_for(result, GameState.current_mission)))
	for unit_id: StringName in result.xp_by_unit:
		lines.append("%s : +%d XP" % [_unit_name(unit_id), result.xp_by_unit[unit_id]])
	for unit_id: StringName in result.killed_unit_ids:
		lines.append("%s est mort au combat." % _unit_name(unit_id))
	for unit_id: StringName in result.wounded_unit_ids:
		lines.append("%s est blessé." % _unit_name(unit_id))
	_result_label.text = "\n".join(lines)
	_result_panel.visible = true


func _unit_name(unit_id: StringName) -> String:
	var unit: UnitData = GameState.get_unit(unit_id)
	return unit.display_name if unit != null else String(unit_id)
