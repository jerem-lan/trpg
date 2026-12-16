class_name ResourceBar
extends HBoxContainer
## Barre d'état de la colonie : jour, colons, bois, pierre, nourriture, matériau rare.
## Lecture seule : s'abonne au signal colony_changed de GameState.

const WARNING_COLOR: Color = Color(1.0, 0.45, 0.35)

var _day_label: Label
var _colonists_label: Label
var _resource_labels: Dictionary[StringName, Label] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 22)
	_day_label = Label.new()
	add_child(_day_label)
	_colonists_label = Label.new()
	add_child(_colonists_label)
	for resource_id: StringName in Economy.ORDER:
		var label: Label = Label.new()
		add_child(label)
		_resource_labels[resource_id] = label
	GameState.colony_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	_day_label.text = "Jour %d" % GameState.data.day
	_colonists_label.text = "Colons : %d / %d (libres %d)" % [
			GameState.data.colonists, GameState.get_colonist_capacity(), GameState.get_free_colonists()]
	for resource_id: StringName in Economy.ORDER:
		var label: Label = _resource_labels[resource_id]
		label.text = "%s : %d" % [Economy.label(resource_id), GameState.get_amount(resource_id)]
		label.modulate = Color.WHITE
	# Nourriture : jours restants, en rouge quand c'est bas.
	var food_label: Label = _resource_labels[Economy.FOOD]
	var days_left: int = GameState.get_food_days_left()
	if days_left < 999:
		food_label.text += " (%d j)" % days_left
		if days_left < ColonyRules.LOW_FOOD_WARNING_DAYS:
			food_label.modulate = WARNING_COLOR
