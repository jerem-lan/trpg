class_name ArsenalView
extends VBoxContainer
## Arsenal : stock d'équipement (possédé / libre) et achats contre des crédits.
## Seuls les équipements débloqués (par défaut ou par la R&D) sont proposés.

var _grid: GridContainer
var _refresh_queued: bool = false


func _ready() -> void:
	var title: Label = Label.new()
	title.text = "Arsenal : achetez de l'équipement, puis équipez-le depuis la caserne."
	add_child(title)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.columns = 6
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 8)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

	GameState.inventory_changed.connect(_queue_refresh)
	GameState.roster_changed.connect(_queue_refresh)
	GameState.colony_changed.connect(_queue_refresh)
	GameState.tech_unlocked.connect(_queue_refresh.unbind(1))
	_refresh()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	for child: Node in _grid.get_children():
		child.queue_free()

	for header: String in ["Équipement", "Emplacement", "Bonus", "Stock", "Prix", ""]:
		var header_label: Label = Label.new()
		header_label.text = header
		_grid.add_child(header_label)

	for slot_value: int in EquipmentData.Slot.values():
		var slot: EquipmentData.Slot = slot_value as EquipmentData.Slot
		for equipment: EquipmentData in GameState.get_unlocked_equipment(slot):
			_add_row(equipment)


func _add_row(equipment: EquipmentData) -> void:
	var name_label: Label = Label.new()
	name_label.text = equipment.display_name
	name_label.tooltip_text = equipment.description
	_grid.add_child(name_label)

	var slot_label: Label = Label.new()
	slot_label.text = "Arme" if equipment.slot == EquipmentData.Slot.WEAPON else "Objet"
	_grid.add_child(slot_label)

	var bonus_label: Label = Label.new()
	var bonus_text: String = StatText.describe_bonus(equipment.stat_bonus)
	if not equipment.allowed_class_ids.is_empty():
		bonus_text += "   [réservé : %s]" % ", ".join(_class_names(equipment.allowed_class_ids))
	bonus_label.text = bonus_text
	_grid.add_child(bonus_label)

	var stock_label: Label = Label.new()
	stock_label.text = "%d (libres : %d)" % [
			GameState.get_owned_count(equipment.id), GameState.get_free_count(equipment.id)]
	_grid.add_child(stock_label)

	var price_label: Label = Label.new()
	price_label.text = Economy.describe(Economy.cost_from_points(equipment.cost_credits))
	_grid.add_child(price_label)

	var buy_button: Button = Button.new()
	buy_button.text = "Acheter"
	buy_button.disabled = not GameState.can_afford(equipment.cost_credits)
	buy_button.pressed.connect(_on_buy_pressed.bind(equipment.id))
	_grid.add_child(buy_button)


func _class_names(class_ids: Array[StringName]) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for class_id: StringName in class_ids:
		var unit_class: UnitClassData = GameDatabase.get_unit_class(class_id)
		names.append(unit_class.display_name if unit_class != null else String(class_id))
	return names


func _on_buy_pressed(equipment_id: StringName) -> void:
	GameState.buy_equipment(equipment_id)
