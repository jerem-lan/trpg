class_name BarracksView
extends HBoxContainer
## Caserne : liste des soldats, fiche détaillée (stats effectives, XP), équipement et recrutement.
## Aucune règle ici : tout passe par GameState, la vue se rafraîchit sur ses signaux.

var _list: ItemList
var _recruit_box: VBoxContainer
var _detail_label: Label
var _weapon_option: OptionButton
var _gadget_option: OptionButton
var _heal_button: Button

var _selected_id: StringName = &""
var _unit_ids: Array[StringName] = []
var _refresh_queued: bool = false


func _ready() -> void:
	_build()
	GameState.roster_changed.connect(_queue_refresh)
	GameState.inventory_changed.connect(_queue_refresh)
	GameState.unit_changed.connect(_queue_refresh.unbind(1))
	GameState.colony_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 16)

	# --- Colonne gauche : roster + recrutement ---
	var left: VBoxContainer = VBoxContainer.new()
	left.custom_minimum_size = Vector2(300.0, 0.0)
	add_child(left)

	var roster_title: Label = Label.new()
	roster_title.text = "Soldats"
	left.add_child(roster_title)

	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_on_unit_selected)
	left.add_child(_list)

	var recruit_title: Label = Label.new()
	recruit_title.text = "Recruter"
	left.add_child(recruit_title)
	_recruit_box = VBoxContainer.new()
	left.add_child(_recruit_box)

	# --- Colonne droite : fiche de l'unité ---
	var right: VBoxContainer = VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(right)

	_detail_label = Label.new()
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_detail_label)

	right.add_child(HSeparator.new())

	_weapon_option = _add_equipment_row(right, "Arme", EquipmentData.Slot.WEAPON)
	_gadget_option = _add_equipment_row(right, "Objet", EquipmentData.Slot.GADGET)

	_heal_button = Button.new()
	_heal_button.pressed.connect(_on_heal_pressed)
	right.add_child(_heal_button)


func _add_equipment_row(parent: Control, title: String, slot: EquipmentData.Slot) -> OptionButton:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	var label: Label = Label.new()
	label.text = title
	label.custom_minimum_size = Vector2(70.0, 0.0)
	row.add_child(label)
	var option: OptionButton = OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.item_selected.connect(_on_equipment_selected.bind(option, slot))
	row.add_child(option)
	return option


# ============================================================================
# Rafraîchissement (regroupé : plusieurs signaux dans la même frame = un seul rebuild)
# ============================================================================

func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false

	_list.clear()
	_unit_ids.clear()
	for unit: UnitData in GameState.get_living_units():
		_unit_ids.append(unit.id)
		var suffix: String = " (blessé)" if unit.status == UnitData.Status.WOUNDED else ""
		_list.add_item("%s : %s niv. %d%s" % [
				unit.display_name, _class_name(unit), unit.level, suffix])

	var index: int = _unit_ids.find(_selected_id)
	if index == -1 and not _unit_ids.is_empty():
		index = 0
	if index >= 0:
		_selected_id = _unit_ids[index]
		_list.select(index)
	else:
		_selected_id = &""

	_refresh_recruit_buttons()
	_refresh_detail()


func _refresh_recruit_buttons() -> void:
	for child: Node in _recruit_box.get_children():
		child.queue_free()
	for unit_class: UnitClassData in GameDatabase.get_all_unit_classes():
		var button: Button = Button.new()
		var reason: String = GameState.get_recruit_block_reason(unit_class.id)
		button.text = "%s (%d colon, %s)" % [unit_class.display_name, ColonyRules.RECRUIT_COLONISTS,
				Economy.describe(GameState.get_recruit_cost(unit_class.id))]
		if reason != "":
			button.text += "  [%s]" % reason
		button.tooltip_text = unit_class.description
		button.disabled = reason != ""
		button.pressed.connect(_on_recruit_pressed.bind(unit_class.id))
		_recruit_box.add_child(button)


func _refresh_detail() -> void:
	var unit: UnitData = GameState.get_unit(_selected_id)
	var has_unit: bool = unit != null
	_weapon_option.disabled = not has_unit
	_gadget_option.disabled = not has_unit
	_heal_button.visible = false

	if unit == null:
		_detail_label.text = "Aucun soldat."
		_weapon_option.clear()
		_gadget_option.clear()
		return

	var stats: UnitStats = GameState.get_effective_stats(unit)
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%s : %s, niveau %d" % [unit.display_name, _class_name(unit), unit.level])
	lines.append("XP : %d / %d" % [unit.xp, unit.xp_for_next_level()] \
			if unit.level < UnitData.MAX_LEVEL else "XP : niveau maximum")
	lines.append("Statut : %s" % _status_text(unit))
	if GameState.PERSIST_HP:
		lines.append("PV : %d / %d" % [GameState.get_starting_hp(unit), stats.max_hp])
	lines.append("")
	lines.append("Statistiques effectives (base + équipement + technologies) :")
	lines.append("  PV max %d     Déplacement %d     Portée %d" % [
			stats.max_hp, stats.move_range, stats.attack_range])
	lines.append("  Dégâts %d     Défense %d     Précision %d %%" % [
			stats.damage, stats.defense, stats.accuracy])
	lines.append("  Initiative %d     Soin %d" % [stats.initiative, stats.heal_power])
	lines.append("")
	lines.append("Missions : %d     Éliminations : %d" % [unit.missions_done, unit.kills])
	_detail_label.text = "\n".join(lines)

	_fill_option(_weapon_option, unit, EquipmentData.Slot.WEAPON, unit.weapon_id)
	_fill_option(_gadget_option, unit, EquipmentData.Slot.GADGET, unit.gadget_id)

	if GameState.PERSIST_HP and unit.current_hp != UnitData.HP_UNSET:
		_heal_button.visible = true
		_heal_button.text = "Soigner (%s)" % Economy.describe(
				Economy.cost_from_points(GameState.HEAL_COST_CREDITS))
		_heal_button.disabled = not GameState.can_afford(GameState.HEAL_COST_CREDITS)


## Remplit la liste d'un slot : (aucun) + équipements débloqués, autorisés pour la classe,
## en stock libre, ou déjà portés par cette unité.
func _fill_option(option: OptionButton, unit: UnitData, slot: EquipmentData.Slot,
		current_id: StringName) -> void:
	option.clear()
	option.add_item("(aucun)")
	option.set_item_metadata(0, &"")
	var selected_index: int = 0
	for equipment: EquipmentData in GameState.get_unlocked_equipment(slot):
		if not GameState.can_equip(unit, equipment):
			continue
		var free: int = GameState.get_free_count(equipment.id)
		if free <= 0 and equipment.id != current_id:
			continue
		var index: int = option.item_count
		option.add_item("%s   (libres : %d)   %s" % [
				equipment.display_name, free, StatText.describe_bonus(equipment.stat_bonus)])
		option.set_item_metadata(index, equipment.id)
		if equipment.id == current_id:
			selected_index = index
	option.select(selected_index)


# ============================================================================
# Actions de l'utilisateur
# ============================================================================

func _on_unit_selected(index: int) -> void:
	if index >= 0 and index < _unit_ids.size():
		_selected_id = _unit_ids[index]
		_refresh_detail()


func _on_recruit_pressed(class_id: StringName) -> void:
	var unit: UnitData = GameState.recruit_unit(class_id)
	if unit != null:
		_selected_id = unit.id


func _on_equipment_selected(index: int, option: OptionButton, slot: EquipmentData.Slot) -> void:
	var equipment_id: StringName = StringName(str(option.get_item_metadata(index)))
	if equipment_id == &"":
		GameState.unequip(_selected_id, slot)
	else:
		GameState.equip(_selected_id, equipment_id)
	# Remet la liste d'équerre, y compris si l'équipement a été refusé.
	_queue_refresh()


func _on_heal_pressed() -> void:
	GameState.heal_unit(_selected_id)


# ============================================================================
# Textes
# ============================================================================

func _class_name(unit: UnitData) -> String:
	var unit_class: UnitClassData = GameDatabase.get_unit_class(unit.class_id)
	return unit_class.display_name if unit_class != null else "Recrue"


func _status_text(unit: UnitData) -> String:
	match unit.status:
		UnitData.Status.ACTIVE:
			return "Apte au combat"
		UnitData.Status.WOUNDED:
			return "Blessé (encore %d jour(s) de convalescence)" % unit.recovery_missions
		UnitData.Status.DEAD:
			return "Mort au combat"
	return ""
