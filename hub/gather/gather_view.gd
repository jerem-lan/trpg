class_name GatherView
extends HBoxContainer
## Onglet « Récolte » : envoyer des colons chercher des ressources dans un biome, suivre les
## expéditions en cours. Une rencontre avec des dinosaures peut survenir : le combat de secours
## apparaît alors dans l'onglet Missions. Aucune règle ici : tout passe par GatherService.

var _biomes: Array[BiomeData] = []
var _selected_biome_id: StringName = &""

var _list_box: VBoxContainer
var _biome_option: OptionButton
var _colonists_spin: SpinBox
var _days_option: OptionButton
var _focus_option: OptionButton
var _preview_label: Label
var _reason_label: Label
var _start_button: Button
var _refresh_queued: bool = false

const FOCUS_IDS: Array[StringName] = [&"", Economy.WOOD, Economy.STONE, Economy.FOOD]


func _ready() -> void:
	_build()
	GameState.colony_changed.connect(_queue_refresh)
	_refresh()


func _build() -> void:
	add_theme_constant_override("separation", 20)

	# --- Gauche : expéditions en cours ---
	var left: VBoxContainer = VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	add_child(left)
	var left_title: Label = Label.new()
	left_title.text = "EXPÉDITIONS EN COURS"
	left_title.add_theme_font_size_override("font_size", 20)
	left.add_child(left_title)
	_list_box = VBoxContainer.new()
	_list_box.add_theme_constant_override("separation", 6)
	left.add_child(_list_box)

	# --- Droite : nouvelle expédition ---
	var right: VBoxContainer = VBoxContainer.new()
	right.custom_minimum_size = Vector2(420.0, 0.0)
	right.add_theme_constant_override("separation", 8)
	add_child(right)
	var right_title: Label = Label.new()
	right_title.text = "NOUVELLE EXPÉDITION DE RÉCOLTE"
	right_title.add_theme_font_size_override("font_size", 20)
	right.add_child(right_title)

	_biome_option = _add_row(right, "Destination", OptionButton.new()) as OptionButton
	_biome_option.item_selected.connect(_on_biome_selected)

	_colonists_spin = _add_row(right, "Colons envoyés", SpinBox.new()) as SpinBox
	_colonists_spin.min_value = 1
	_colonists_spin.max_value = 1
	_colonists_spin.value_changed.connect(_on_form_changed.unbind(1))

	_days_option = _add_row(right, "Durée", OptionButton.new()) as OptionButton
	for days: int in ColonyRules.GATHER_DURATIONS:
		_days_option.add_item("%d jours" % days)
	_days_option.item_selected.connect(_on_form_changed.unbind(1))

	_focus_option = _add_row(right, "Priorité", OptionButton.new()) as OptionButton
	_focus_option.add_item("Équilibré")
	for resource_id: StringName in [Economy.WOOD, Economy.STONE, Economy.FOOD]:
		_focus_option.add_item(Economy.label(resource_id))
	_focus_option.item_selected.connect(_on_form_changed.unbind(1))

	_preview_label = Label.new()
	_preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_preview_label)

	_start_button = Button.new()
	_start_button.text = "Envoyer l'expédition"
	_start_button.pressed.connect(_on_start_pressed)
	right.add_child(_start_button)

	_reason_label = Label.new()
	_reason_label.modulate = Color(1.0, 0.5, 0.4)
	_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_reason_label)


func _add_row(parent: Control, label_text: String, control: Control) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label: Label = Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(130.0, 0.0)
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return control


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	_refresh_list()
	_refresh_biomes()
	var free: int = GameState.get_free_colonists()
	_colonists_spin.max_value = maxi(free, 1)
	_colonists_spin.value = clampf(_colonists_spin.value, 1.0, _colonists_spin.max_value)
	_update_preview()


func _refresh_list() -> void:
	for child: Node in _list_box.get_children():
		child.queue_free()
	if GameState.data.gatherings.is_empty():
		var empty: Label = Label.new()
		empty.text = "Aucune expédition en cours."
		empty.modulate = Color(0.7, 0.7, 0.7)
		_list_box.add_child(empty)
		return
	for gathering: GatherExpedition in GameState.data.gatherings:
		var label: Label = Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var biome: BiomeData = ContentLibrary.get_biome(gathering.biome_id)
		var biome_name: String = biome.display_name if biome != null else String(gathering.biome_id)
		if gathering.status == GatherExpedition.Status.ATTACKED:
			label.text = "%s : %d colons ATTAQUÉS ! Secours (onglet Missions) : encore %d jour(s)." % [
					biome_name, gathering.colonists, gathering.days_left]
			label.modulate = Color(1.0, 0.5, 0.4)
		else:
			label.text = "%s : %d colon(s), retour dans %d jour(s)." % [
					biome_name, gathering.colonists, gathering.days_left]
		_list_box.add_child(label)


## Recharge la liste des destinations (le progrès débloque des biomes), en gardant le choix.
func _refresh_biomes() -> void:
	var available: Array[BiomeData] = ContentLibrary.get_biomes_for_progress(GameState.data.missions_completed)
	var same: bool = available.size() == _biomes.size()
	if same:
		for i: int in available.size():
			if available[i].id != _biomes[i].id:
				same = false
				break
	if same:
		return
	_biomes = available
	_biome_option.clear()
	var selected: int = 0
	for i: int in _biomes.size():
		_biome_option.add_item(_biomes[i].display_name)
		if _biomes[i].id == _selected_biome_id:
			selected = i
	if not _biomes.is_empty():
		_biome_option.select(selected)
		_selected_biome_id = _biomes[selected].id


func _get_biome() -> BiomeData:
	var index: int = _biome_option.selected
	if index < 0 or index >= _biomes.size():
		return null
	return _biomes[index]


func _get_days() -> int:
	var index: int = _days_option.selected
	return ColonyRules.GATHER_DURATIONS[clampi(index, 0, ColonyRules.GATHER_DURATIONS.size() - 1)]


func _get_focus() -> StringName:
	return FOCUS_IDS[clampi(_focus_option.selected, 0, FOCUS_IDS.size() - 1)]


func _update_preview() -> void:
	var biome: BiomeData = _get_biome()
	var colonists: int = int(_colonists_spin.value)
	var days: int = _get_days()
	if biome == null:
		_preview_label.text = "Aucune destination disponible."
		_start_button.disabled = true
		return
	var expected: Dictionary = GatherService.get_expected_yield(biome, colonists, days, _get_focus())
	var chance: float = GatherService.get_attack_chance(biome, days)
	var risk: String = "faible"
	if chance >= 0.4:
		risk = "élevé"
	elif chance >= 0.2:
		risk = "moyen"
	_preview_label.text = "Rapport estimé : %s\nRisque de rencontre : %s (%d %%)\nLes colons seront absents %d jour(s) et continuent de manger à la base." % [
			Economy.describe(expected), risk, roundi(chance * 100.0), days]
	var reason: String = GatherService.get_start_block_reason(GameState.data, biome.id, colonists)
	_start_button.disabled = reason != ""
	_reason_label.text = reason


func _on_biome_selected(index: int) -> void:
	if index >= 0 and index < _biomes.size():
		_selected_biome_id = _biomes[index].id
	_update_preview()


func _on_form_changed() -> void:
	_update_preview()


func _on_start_pressed() -> void:
	var biome: BiomeData = _get_biome()
	if biome != null:
		GameState.start_gathering(biome.id, int(_colonists_spin.value), _get_days(), _get_focus())
