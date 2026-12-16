class_name WorldMapView
extends HBoxContainer
## Onglet « Carte » du Hub : la carte hexagonale + un panneau (équipe, case choisie, actions).
## Ne change pas de scène : émet launch_requested (le Hub lance le combat) et colony_requested
## (un clic sur la colonie ouvre la gestion de la base).

signal launch_requested(mission: MissionData, squad_ids: Array[StringName])
signal colony_requested()

var _map: WorldMap
var _day_label: Label
var _party_title: Label
var _party_box: VBoxContainer
var _info_label: Label
var _go_button: Button
var _home_button: Button
var _camp_button: Button
var _launch_button: Button
var _outpost_button: Button
var _relay_button: Button
var _log_label: Label

var _selected: Vector2i = WorldService.NO_HEX
var _checks: Dictionary[StringName, CheckBox] = {}
var _refresh_queued: bool = false
var _pois: Dictionary[Vector2i, MissionData] = {}
## Composition en préparation à un avant-poste (appliquée par « Relever l'équipe »).
var _pending_ids: Array[StringName] = []
var _pending_hex: Vector2i = WorldService.NO_HEX


func _ready() -> void:
	_build()
	GameState.roster_changed.connect(_queue_refresh)
	GameState.colony_changed.connect(_queue_refresh)
	GameState.day_changed.connect(_on_day_changed)
	visibility_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 12)

	_map = WorldMap.new()
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.custom_minimum_size = Vector2(520.0, 380.0)
	_map.hex_clicked.connect(_on_hex_clicked)
	_map.hex_right_clicked.connect(_on_hex_right_clicked)
	add_child(_map)

	var panel: VBoxContainer = VBoxContainer.new()
	panel.custom_minimum_size = Vector2(340.0, 0.0)
	panel.add_theme_constant_override("separation", 6)
	add_child(panel)

	_day_label = Label.new()
	panel.add_child(_day_label)

	_party_title = Label.new()
	panel.add_child(_party_title)
	_party_box = VBoxContainer.new()
	panel.add_child(_party_box)
	_relay_button = Button.new()
	_relay_button.pressed.connect(_on_relay_pressed)
	panel.add_child(_relay_button)
	panel.add_child(HSeparator.new())

	_info_label = Label.new()
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_label.clip_text = true
	panel.add_child(_info_label)

	_go_button = Button.new()
	_go_button.pressed.connect(_on_go_pressed)
	panel.add_child(_go_button)
	_launch_button = Button.new()
	_launch_button.text = "Lancer la mission"
	_launch_button.pressed.connect(_on_launch_pressed)
	panel.add_child(_launch_button)
	_outpost_button = Button.new()
	_outpost_button.pressed.connect(_on_outpost_pressed)
	panel.add_child(_outpost_button)

	var row: HBoxContainer = HBoxContainer.new()
	panel.add_child(row)
	_camp_button = Button.new()
	_camp_button.text = "Camper (1 jour)"
	_camp_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camp_button.pressed.connect(_on_camp_pressed)
	row.add_child(_camp_button)
	_home_button = Button.new()
	_home_button.text = "Rentrer"
	_home_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_home_button.pressed.connect(_on_home_pressed)
	row.add_child(_home_button)

	_log_label = Label.new()
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.custom_minimum_size = Vector2(0.0, 60.0)
	_log_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	panel.add_child(_log_label)


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _on_day_changed(_day: int) -> void:
	_queue_refresh()


# ============================================================================
# Affichage
# ============================================================================

func _refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	var data: SaveData = GameState.data
	WorldService.ensure_initialized(data)
	WorldService.clean_party(data)
	_pois = WorldService.get_pois(data)

	_map.world_seed = data.world_seed
	_map.revealed = WorldService.revealed_set(data)
	_map.pois = _pois
	_map.outposts = WorldService.get_outposts_by_hex(data)
	_map.party_hex = WorldService.party_hex(data)
	_map.party_size = data.party_ids.size()
	_map.selected_hex = _selected
	_map.path = _current_path()
	_map.queue_redraw()

	var away: bool = WorldService.is_party_away(data)
	_day_label.text = "Jour %d" % data.day
	_rebuild_party_panel(away)
	_update_info_and_buttons(away)


func _rebuild_party_panel(away: bool) -> void:
	for child: Node in _party_box.get_children():
		child.queue_free()
	_checks.clear()
	var data: SaveData = GameState.data
	var limit: int = GameState.get_max_squad_size()
	var here: Vector2i = WorldService.party_hex(data)
	var relay_mode: bool = away and WorldService.is_outpost_active(data, here)
	_relay_button.visible = false

	if away and not relay_mode:
		_party_title.text = "Équipe en expédition (%d)" % data.party_ids.size()
		for unit: UnitData in WorldService.get_party_units(data):
			var line: Label = Label.new()
			line.text = "  %s : niv. %d%s" % [unit.display_name, unit.level, _status_text(unit)]
			_party_box.add_child(line)
		return

	# À la colonie : composition immédiate. À un avant-poste actif : composition « en attente »,
	# appliquée par le bouton de relève (les renforts mettent des jours à arriver).
	var ids: Array[StringName] = data.party_ids
	if relay_mode:
		if _pending_hex != here:
			_pending_hex = here
			_pending_ids = data.party_ids.duplicate()
		ids = _pending_ids
		_party_title.text = "Avant-poste : relève de l'équipe %d / %d" % [ids.size(), limit]
	else:
		_pending_hex = WorldService.NO_HEX
		_party_title.text = "Équipe à composer : %d / %d" % [ids.size(), limit]
	for unit: UnitData in GameState.get_living_units():
		var check: CheckBox = CheckBox.new()
		check.text = "%s : %s niv. %d%s" % [unit.display_name, _class_label(unit), unit.level,
				_status_text(unit)]
		var selected: bool = unit.id in ids
		check.set_pressed_no_signal(selected)
		check.disabled = not selected and (not unit.is_deployable() or ids.size() >= limit)
		if not relay_mode and not unit.is_deployable():
			check.disabled = true
		check.toggled.connect(_on_party_toggled.bind(unit.id))
		_party_box.add_child(check)
		_checks[unit.id] = check
	if relay_mode:
		var changed: bool = _pending_ids != data.party_ids
		var any_deployable: bool = false
		for unit_id: StringName in _pending_ids:
			var pending_unit: UnitData = GameState.get_unit(unit_id)
			if pending_unit != null and pending_unit.is_deployable():
				any_deployable = true
		_relay_button.visible = true
		_relay_button.text = "Relever l'équipe (%d jour(s))" % WorldService.relay_days(data)
		_relay_button.disabled = not changed or not any_deployable


func _update_info_and_buttons(away: bool) -> void:
	var data: SaveData = GameState.data
	var here: Vector2i = WorldService.party_hex(data)
	var lines: PackedStringArray = PackedStringArray()

	# La case sous les pieds de l'équipe a la priorité si une mission s'y trouve.
	var focus: Vector2i = _selected if _selected != WorldService.NO_HEX else here
	lines.append(_describe_hex(focus))

	var path: Array[Vector2i] = _current_path()
	_go_button.visible = _selected != WorldService.NO_HEX and _selected != here \
			and _selected != WorldService.COLONY
	_go_button.disabled = path.is_empty() or WorldService.get_party_deployable(data).is_empty()
	_go_button.text = "Aller ici (%d jour(s))" % path.size() if not path.is_empty() else "Aller ici"
	if _go_button.visible and path.is_empty():
		lines.append("")
		lines.append("Inaccessible : case non explorée, eau, ou aucun chemin connu.")

	_home_button.visible = away
	_home_button.text = "Rentrer (%d j)" % HexGrid.distance(here, WorldService.COLONY)
	_camp_button.disabled = false

	# Mission sur place ?
	var mission: MissionData = _pois.get(here) as MissionData
	_launch_button.visible = mission != null
	if mission != null:
		var block: String = _launch_block_reason(mission)
		_launch_button.disabled = block != ""
		_launch_button.text = "Lancer : %s" % mission.display_name
		if block != "":
			lines.append("")
			lines.append(block)
		if focus != here:
			lines.append("")
			lines.append("L'équipe est sur : %s" % mission.display_name)

	# Fonder un avant-poste là où se trouve l'équipe.
	var can_found: bool = away and WorldService.get_outpost_at(data, here) == null and mission == null
	_outpost_button.visible = can_found
	if can_found:
		var reason: String = WorldService.get_build_block_reason(data, here, _pois)
		_outpost_button.disabled = reason != ""
		_outpost_button.text = "Fonder un avant-poste (%s, %d j)" % [
				Economy.describe(WorldService.OUTPOST_COST), WorldService.OUTPOST_BUILD_DAYS]
		if reason != "":
			lines.append("")
			lines.append("Avant-poste impossible ici : " + reason)
	_info_label.text = "\n".join(lines)


func _describe_hex(hex: Vector2i) -> String:
	var data: SaveData = GameState.data
	var lines: PackedStringArray = PackedStringArray()
	if hex == WorldService.COLONY:
		return "La colonie.\n\nClic gauche sur la colonie : ouvre la base (bâtiments, caserne, arsenal...)."
	var mission: MissionData = _pois.get(hex) as MissionData
	var known: bool = WorldService.is_revealed(data, hex)
	if not known:
		if mission != null and mission.kind == MissionData.Kind.STORY:
			lines.append("Territoire inexploré.")
			lines.append("")
			lines.append("Un repère indique la suite de l'histoire : %s." % mission.display_name)
			lines.append("Explorez dans cette direction.")
			return "\n".join(lines)
		return "Territoire inexploré.\n\nDéplacez l'équipe pour dévoiler la carte."
	lines.append(WorldService.terrain_name(WorldService.terrain_at(data.world_seed, hex)))
	lines.append("Distance de la colonie : %d" % HexGrid.distance(hex, WorldService.COLONY))
	var outpost: OutpostState = WorldService.get_outpost_at(data, hex)
	if outpost != null:
		lines.append("")
		if outpost.is_active():
			lines.append("AVANT-POSTE actif : soins normaux, relève de l'équipe possible.")
			var gains: Dictionary = WorldService.OUTPOST_YIELD.get(
					WorldService.terrain_at(data.world_seed, hex), {})
			if not gains.is_empty():
				lines.append("Produit par jour : " + Economy.describe(gains))
		else:
			lines.append("AVANT-POSTE en construction : encore %d jour(s)." % outpost.days_left)
	if mission != null:
		lines.append("")
		lines.append_array(_describe_mission(mission))
	return "\n".join(lines)


func _describe_mission(mission: MissionData) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var type_label: String = "Histoire"
	if mission.is_expedition():
		type_label = "Expédition"
	elif mission.is_rescue():
		type_label = "SECOURS URGENT"
	lines.append("%s : %s" % [type_label, mission.display_name])
	if mission.description != "":
		lines.append(mission.description)
	lines.append("Difficulté : %d, durée : %d jour(s)" % [mission.difficulty, mission.duration_days])
	lines.append("Objectifs :")
	for objective_line: String in mission.get_objective_lines():
		lines.append("  - " + objective_line)
	var summary: String = mission.get_enemy_summary()
	if summary != "":
		lines.append("Hostiles repérés : " + summary)
	var biome: BiomeData = ContentLibrary.get_biome(mission.biome_id)
	var reward: Dictionary = Economy.loot_from_points(mission.reward_credits, mission.reward_materials, biome)
	lines.append("Récompense : %s, %d XP" % [Economy.describe(reward), mission.reward_xp])
	return lines


func _launch_block_reason(mission: MissionData) -> String:
	var data: SaveData = GameState.data
	var reason: String = CampaignService.get_block_reason(data, mission)
	if reason != "":
		return reason
	if WorldService.get_party_deployable(data).is_empty():
		return "Aucun soldat de l'équipe n'est en état de combattre."
	if mission.generated_map != null and mission.generated_map.template_map == null:
		return "Carte générée sans carte modèle."
	return ""


func _current_path() -> Array[Vector2i]:
	var data: SaveData = GameState.data
	if _selected == WorldService.NO_HEX:
		var none: Array[Vector2i] = []
		return none
	return WorldService.find_path(data, WorldService.party_hex(data), _selected)


# ============================================================================
# Actions
# ============================================================================

func _on_hex_clicked(hex: Vector2i) -> void:
	_selected = hex
	_refresh()
	if hex == WorldService.COLONY:
		colony_requested.emit()


## Clic droit : raccourci « aller ici ».
func _on_hex_right_clicked(hex: Vector2i) -> void:
	_selected = hex
	_refresh()
	_on_go_pressed()


func _on_party_toggled(pressed: bool, unit_id: StringName) -> void:
	var data: SaveData = GameState.data
	var here: Vector2i = WorldService.party_hex(data)
	if WorldService.is_party_away(data):
		if not WorldService.is_outpost_active(data, here):
			return
		if pressed and not (unit_id in _pending_ids):
			_pending_ids.append(unit_id)
		elif not pressed:
			_pending_ids.erase(unit_id)
		_refresh()
		return
	if pressed and not (unit_id in data.party_ids):
		data.party_ids.append(unit_id)
	elif not pressed:
		data.party_ids.erase(unit_id)
	_refresh()


func _on_relay_pressed() -> void:
	var data: SaveData = GameState.data
	if not WorldService.is_outpost_active(data, WorldService.party_hex(data)):
		return
	var days: int = WorldService.relay_party(data, _pending_ids)
	_pending_hex = WorldService.NO_HEX
	GameState.save_game()
	_report_days("Relève effectuée : les renforts arrivent après %d jour(s)." % days)


func _on_outpost_pressed() -> void:
	var data: SaveData = GameState.data
	var here: Vector2i = WorldService.party_hex(data)
	if WorldService.build_outpost(data, here, _pois):
		GameState.save_game()
		_set_log("Construction de l'avant-poste lancée (%d jours)." % WorldService.OUTPOST_BUILD_DAYS)
		_refresh()


func _on_go_pressed() -> void:
	var data: SaveData = GameState.data
	if WorldService.get_party_deployable(data).is_empty():
		_set_log("Aucun soldat valide dans l'équipe.")
		return
	_travel(_current_path())


func _on_home_pressed() -> void:
	var data: SaveData = GameState.data
	_travel(WorldService.find_path(data, WorldService.party_hex(data), WorldService.COLONY))


func _on_camp_pressed() -> void:
	GameState.advance_days(1)
	GameState.save_game()
	_report_days("L'équipe campe : un jour passe.")


func _travel(path: Array[Vector2i]) -> void:
	if path.is_empty():
		_set_log("Aucun chemin.")
		return
	var days: int = WorldService.travel(GameState.data, path)
	GameState.save_game()
	var destination: Vector2i = path[path.size() - 1]
	_selected = WorldService.NO_HEX if destination == WorldService.COLONY else destination
	_report_days("%d jour(s) de marche." % days)


## Affiche et vide les événements de la colonie survenus pendant que l'équipe voyageait.
func _report_days(headline: String) -> void:
	var lines: PackedStringArray = PackedStringArray([headline])
	lines.append_array(GameState.day_events)
	GameState.day_events = PackedStringArray()
	_set_log("\n".join(lines))
	_refresh()


func _on_launch_pressed() -> void:
	var data: SaveData = GameState.data
	var mission: MissionData = _pois.get(WorldService.party_hex(data)) as MissionData
	if mission == null:
		return
	var squad: Array[StringName] = []
	var limit: int = mini(mission.max_squad_size, GameState.get_max_squad_size())
	for unit: UnitData in WorldService.get_party_deployable(data):
		if squad.size() >= limit:
			break
		squad.append(unit.id)
	launch_requested.emit(mission, squad)


func _set_log(text: String) -> void:
	_log_label.text = text


# ============================================================================
# Libellés
# ============================================================================

func _status_text(unit: UnitData) -> String:
	if unit.status == UnitData.Status.WOUNDED:
		return " (blessé : %d jour(s))" % unit.recovery_missions
	return ""


func _class_label(unit: UnitData) -> String:
	var unit_class: UnitClassData = GameDatabase.get_unit_class(unit.class_id)
	return unit_class.display_name if unit_class != null else "Recrue"
