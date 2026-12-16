class_name MissionSelectView
extends HBoxContainer
## Sélection de mission et composition de l'escouade.
## Ne lance rien elle-même : émet launch_requested, le Hub s'occupe de GameState et de la scène.

signal launch_requested(mission: MissionData, squad_ids: Array[StringName])

var _missions: Array[MissionData] = []
var _mission_list: ItemList
var _mission_label: Label
var _squad_box: VBoxContainer
var _squad_count_label: Label
var _warning_label: Label
var _launch_button: Button

var _selected_mission_id: StringName = &""
var _squad_ids: Array[StringName] = []
var _checks: Dictionary[StringName, CheckBox] = {}
var _squad_initialized: bool = false
var _refresh_queued: bool = false


func _ready() -> void:
	_build()
	GameState.roster_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 16)

	# --- Gauche : missions ---
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(320.0, 0.0)
	add_child(left)
	var missions_title: Label = Label.new()
	missions_title.text = "Missions"
	left.add_child(missions_title)
	_mission_list = ItemList.new()
	_mission_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mission_list.item_selected.connect(_on_mission_selected)
	left.add_child(_mission_list)

	# --- Milieu : détails ---
	_mission_label = Label.new()
	_mission_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mission_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_mission_label)

	# --- Droite : escouade ---
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size = Vector2(320.0, 0.0)
	add_child(right)
	_squad_count_label = Label.new()
	right.add_child(_squad_count_label)
	_squad_box = VBoxContainer.new()
	_squad_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_squad_box)
	_warning_label = Label.new()
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_warning_label)
	_launch_button = Button.new()
	_launch_button.text = "Lancer la mission"
	_launch_button.pressed.connect(_on_launch_pressed)
	right.add_child(_launch_button)


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false

	# Histoire (dans l'ordre du récit) puis expéditions. Les en-têtes valent null dans _missions.
	_missions.clear()
	_mission_list.clear()
	var selected_index: int = -1
	var first_available_index: int = -1

	# Secours urgents en premier : des colons attaqués attendent.
	var attacked: Array[GatherExpedition] = GatherService.get_attacked(GameState.data)
	if not attacked.is_empty():
		_add_header("— SECOURS URGENTS —")
		for gathering: GatherExpedition in attacked:
			var rescue: MissionData = gathering.rescue_mission
			var rescue_index: int = _add_mission(rescue, "%s (%d j restants)" % [
					rescue.display_name, gathering.days_left])
			_mission_list.set_item_custom_fg_color(rescue_index, Color(1.0, 0.5, 0.4))
			if first_available_index == -1:
				first_available_index = rescue_index

	_add_header("— HISTOIRE —")
	for mission: MissionData in CampaignService.get_story_missions():
		var state: String = ""
		if CampaignService.is_completed(GameState.data, mission.id):
			state = "  (terminée)"
		elif not CampaignService.is_unlocked(GameState.data, mission):
			state = "  (verrouillée)"
		var index: int = _add_mission(mission, "%s%s" % [mission.display_name, state])
		if CampaignService.get_block_reason(GameState.data, mission) != "":
			_mission_list.set_item_custom_fg_color(index, Color(0.55, 0.55, 0.55))
		elif first_available_index == -1:
			first_available_index = index

	_add_header("— EXPÉDITIONS —")
	for mission: MissionData in GameState.data.expeditions:
		var index: int = _add_mission(mission, "%s (difficulté %d)" % [mission.display_name, mission.difficulty])
		if first_available_index == -1:
			first_available_index = index

	for i: int in _missions.size():
		if _missions[i] != null and _missions[i].id == _selected_mission_id:
			selected_index = i
	if selected_index == -1:
		selected_index = first_available_index
	if selected_index == -1:  # tout est verrouillé ou terminé : première mission quelconque
		for i: int in _missions.size():
			if _missions[i] != null:
				selected_index = i
				break
	if selected_index >= 0:
		_selected_mission_id = _missions[selected_index].id
		_mission_list.select(selected_index)
	else:
		_selected_mission_id = &""

	_rebuild_squad_list()
	_update_mission_details()
	_update_squad_state()


func _add_header(text: String) -> void:
	_missions.append(null)
	var index: int = _mission_list.add_item(text)
	_mission_list.set_item_selectable(index, false)
	_mission_list.set_item_custom_fg_color(index, Color(0.95, 0.8, 0.45))


func _add_mission(mission: MissionData, label: String) -> int:
	_missions.append(mission)
	return _mission_list.add_item(label)


func _get_selected_mission() -> MissionData:
	for mission: MissionData in _missions:
		if mission != null and mission.id == _selected_mission_id:
			return mission
	return null


func _get_squad_limit() -> int:
	var mission: MissionData = _get_selected_mission()
	if mission == null:
		return 0
	return mini(mission.max_squad_size, GameState.get_max_squad_size())


func _rebuild_squad_list() -> void:
	for child: Node in _squad_box.get_children():
		child.queue_free()
	_checks.clear()

	# Retire de l'escouade les soldats devenus indisponibles (blessés, morts).
	var still_valid: Array[StringName] = []
	for unit_id: StringName in _squad_ids:
		var unit: UnitData = GameState.get_unit(unit_id)
		if unit != null and unit.is_deployable():
			still_valid.append(unit_id)
	_squad_ids = still_valid

	var deployable_count: int = 0
	for unit: UnitData in GameState.get_living_units():
		var check: CheckBox = CheckBox.new()
		check.text = "%s : %s niv. %d" % [unit.display_name, _class_name(unit), unit.level]
		if not unit.is_deployable():
			check.text += " (blessé : %d jour(s))" % unit.recovery_missions
		else:
			deployable_count += 1
		check.set_pressed_no_signal(unit.id in _squad_ids)
		check.toggled.connect(_on_squad_toggled.bind(unit.id))
		_squad_box.add_child(check)
		_checks[unit.id] = check

	# Première ouverture : pré-sélectionne les premiers soldats disponibles.
	if not _squad_initialized and deployable_count > 0:
		_squad_initialized = true
		for unit: UnitData in GameState.get_deployable_units():
			if _squad_ids.size() >= _get_squad_limit():
				break
			_squad_ids.append(unit.id)
			_checks[unit.id].set_pressed_no_signal(true)


func _update_mission_details() -> void:
	var mission: MissionData = _get_selected_mission()
	if mission == null:
		_mission_label.text = "Aucune mission disponible."
		return
	var lines: PackedStringArray = PackedStringArray()
	lines.append(mission.display_name)
	lines.append("")
	if mission.description != "":
		lines.append(mission.description)
		lines.append("")
	var type_label: String = "Histoire"
	if mission.is_expedition():
		type_label = "Expédition"
	elif mission.is_rescue():
		type_label = "Secours"
	lines.append("Type : %s" % type_label)
	var biome: BiomeData = ContentLibrary.get_biome(mission.biome_id)
	if biome != null:
		lines.append("Biome : %s" % biome.display_name)
	lines.append("Difficulté : %d" % mission.difficulty)
	lines.append("Durée : %d jour(s)" % mission.duration_days)
	lines.append("Escouade : %d soldat(s) maximum" % _get_squad_limit())
	lines.append("")
	lines.append("Objectifs :")
	for objective_line: String in mission.get_objective_lines():
		lines.append("  - " + objective_line)
	var summary: String = mission.get_enemy_summary()
	if summary != "":
		lines.append("")
		lines.append("Hostiles repérés : " + summary)
	lines.append("")
	lines.append("Récompense de victoire :")
	var reward: Dictionary = Economy.loot_from_points(
			mission.reward_credits, mission.reward_materials, biome)
	lines.append("  %s, %d XP par soldat" % [Economy.describe(reward), mission.reward_xp])
	lines.append("  (+ butin des ennemis éliminés)")
	_mission_label.text = "\n".join(lines)


func _update_squad_state() -> void:
	var mission: MissionData = _get_selected_mission()
	var limit: int = _get_squad_limit()

	# Si la nouvelle mission autorise moins de soldats, on tronque.
	while _squad_ids.size() > limit:
		_squad_ids.pop_back()

	for unit_id: StringName in _checks:
		var check: CheckBox = _checks[unit_id]
		var unit: UnitData = GameState.get_unit(unit_id)
		var selected: bool = unit_id in _squad_ids
		check.set_pressed_no_signal(selected)
		check.disabled = unit == null or not unit.is_deployable() \
				or (not selected and _squad_ids.size() >= limit)

	_squad_count_label.text = "Escouade : %d / %d" % [_squad_ids.size(), limit]

	var warning: String = ""
	if mission == null:
		warning = "Aucune mission sélectionnée."
	elif CampaignService.get_block_reason(GameState.data, mission) != "":
		warning = CampaignService.get_block_reason(GameState.data, mission)
	elif mission.generated_map != null and mission.generated_map.template_map == null:
		warning = "Carte générée sans carte modèle."
	elif mission.generated_map == null and not ResourceLoader.exists(mission.map_scene_path):
		warning = "Carte introuvable : %s" % mission.map_scene_path
	elif _squad_ids.is_empty():
		warning = "Choisissez au moins un soldat."
	_warning_label.text = warning
	_launch_button.disabled = warning != ""


# ============================================================================
# Actions de l'utilisateur
# ============================================================================

func _on_mission_selected(index: int) -> void:
	if index >= 0 and index < _missions.size() and _missions[index] != null:
		_selected_mission_id = _missions[index].id
		_update_mission_details()
		_update_squad_state()


func _on_squad_toggled(pressed: bool, unit_id: StringName) -> void:
	if pressed and not (unit_id in _squad_ids):
		_squad_ids.append(unit_id)
	elif not pressed:
		_squad_ids.erase(unit_id)
	_update_squad_state()


func _on_launch_pressed() -> void:
	var mission: MissionData = _get_selected_mission()
	if mission != null:
		launch_requested.emit(mission, _squad_ids.duplicate())


func _class_name(unit: UnitData) -> String:
	var unit_class: UnitClassData = GameDatabase.get_unit_class(unit.class_id)
	return unit_class.display_name if unit_class != null else "Recrue"
