class_name BaseView
extends HBoxContainer
## Vue de la base : les emplacements vus de dessus (à gauche), le détail de l'emplacement
## choisi (à droite) : construire, améliorer, voir les travaux en cours.
## Aucune règle ici : tout passe par GameState / BaseService.

var _map: BaseMap
var _info_label: Label
var _detail_box: VBoxContainer
var _selected_plot: int = 0
var _refresh_queued: bool = false


func _ready() -> void:
	_build()
	GameState.colony_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 16)

	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	_info_label = Label.new()
	left.add_child(_info_label)

	# La carte de la base (dessinée par BaseMap).
	_map = BaseMap.new()
	_map.plot_selected.connect(_on_plot_pressed)
	left.add_child(_map)

	var right: ScrollContainer = ScrollContainer.new()
	right.custom_minimum_size = Vector2(400.0, 0.0)
	right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(right)
	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 8)
	right.add_child(_detail_box)


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	_info_label.text = "Colons libres : %d / %d    |    Production par jour : %s" % [
			GameState.get_free_colonists(), GameState.data.colonists,
			Economy.describe(BaseService.get_daily_production(GameState.data))]
	_refresh_plots()
	_refresh_detail()


func _refresh_plots() -> void:
	_map.set_selected(_selected_plot)


func _refresh_detail() -> void:
	for child: Node in _detail_box.get_children():
		child.queue_free()
	var title: Label = Label.new()
	title.text = "EMPLACEMENT %d" % (_selected_plot + 1)
	title.add_theme_font_size_override("font_size", 20)
	_detail_box.add_child(title)

	var state: BuildingState = BaseService.get_state_at(GameState.data, _selected_plot)
	if state == null:
		_build_catalog()
	else:
		_build_building_detail(state)


## Emplacement libre : liste des bâtiments constructibles.
func _build_catalog() -> void:
	_add_label("Choisir un bâtiment à construire :")
	for building: BuildingData in ContentLibrary.get_all_buildings():
		var level: BuildingLevel = building.get_level(1)
		if level == null:
			continue
		var panel: PanelContainer = PanelContainer.new()
		var box: VBoxContainer = VBoxContainer.new()
		panel.add_child(box)
		var name_label: Label = Label.new()
		name_label.text = building.display_name
		name_label.modulate = building.color.lightened(0.4)
		box.add_child(name_label)
		_add_label(building.description, box, Color(0.8, 0.8, 0.8))
		_add_label(_describe_level(level, "Effet"), box)
		var reason: String = BaseService.get_build_block_reason(GameState.data, building.id, _selected_plot)
		_add_action(box, "Construire", reason, _on_build_pressed.bind(building.id))
		_detail_box.add_child(panel)
	if ContentLibrary.get_all_buildings().is_empty():
		_add_label("Aucun bâtiment défini. Lance tools/generate_buildings.gd (Fichier -> Exécuter).")


func _build_building_detail(state: BuildingState) -> void:
	var building: BuildingData = ContentLibrary.get_building(state.building_id)
	if building == null:
		_add_label("Bâtiment inconnu : %s" % state.building_id)
		return
	var name_label: Label = Label.new()
	name_label.text = "%s (niveau %d / %d)" % [building.display_name, state.level, building.get_max_level()]
	name_label.modulate = building.color.lightened(0.4)
	_detail_box.add_child(name_label)
	_add_label(building.description, _detail_box, Color(0.8, 0.8, 0.8))

	if state.is_under_construction():
		var target: BuildingLevel = building.get_level(state.target_level)
		_add_label("Travaux en cours : encore %d jour(s)." % state.days_left)
		if target != null:
			_add_label("%d colon(s) mobilisé(s)." % target.workers)
			_add_label(_describe_effect_line("À la fin", target))
		return

	var current: BuildingLevel = building.get_level(state.level)
	if current != null:
		_add_label(_describe_effect_line("Effet actuel", current))
	var next_level: BuildingLevel = building.get_level(state.level + 1)
	if next_level == null:
		_add_label("Niveau maximum atteint.")
		return
	_add_label("")
	_add_label("Niveau suivant : " + _describe_effect_line("", next_level).strip_edges())
	_add_label(_describe_cost(next_level))
	var reason: String = BaseService.get_upgrade_block_reason(GameState.data, _selected_plot)
	_add_action(_detail_box, "Améliorer", reason, _on_upgrade_pressed)


func _describe_level(level: BuildingLevel, effect_label: String) -> String:
	return _describe_effect_line(effect_label, level) + "\n" + _describe_cost(level)


func _describe_effect_line(prefix: String, level: BuildingLevel) -> String:
	var effects: String = level.describe_effects()
	if effects == "":
		effects = "aucun"
	return "%s : %s" % [prefix, effects] if prefix != "" else effects


func _describe_cost(level: BuildingLevel) -> String:
	return "Coût : %s  |  %d jour(s)  |  %d colon(s)" % [
			Economy.describe(level.cost), level.build_days, level.workers]


func _add_label(text: String, parent: Control = null, color: Color = Color.WHITE) -> void:
	if text == "":
		return
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(360.0, 0.0)
	label.modulate = color
	(parent if parent != null else _detail_box).add_child(label)


## Bouton d'action ; s'il est bloqué, la raison s'affiche en rouge dessous.
func _add_action(parent: Control, text: String, block_reason: String, callback: Callable) -> void:
	var button: Button = Button.new()
	button.text = text
	button.disabled = block_reason != ""
	button.pressed.connect(callback)
	parent.add_child(button)
	if block_reason != "":
		_add_label(block_reason, parent, Color(1.0, 0.5, 0.4))


func _on_plot_pressed(plot: int) -> void:
	_selected_plot = plot
	_refresh_plots()
	_refresh_detail()


func _on_build_pressed(building_id: StringName) -> void:
	GameState.build(building_id, _selected_plot)


func _on_upgrade_pressed() -> void:
	GameState.upgrade_building(_selected_plot)
