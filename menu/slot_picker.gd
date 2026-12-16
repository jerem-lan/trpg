class_name SlotPicker
extends PanelContainer
## Choix d'un emplacement de sauvegarde. Deux modes :
##  - LOAD : charger une partie existante (les emplacements vides sont grisés) ;
##  - NEW  : commencer une partie (un emplacement occupé demande confirmation d'écrasement).
## Ne touche pas aux scènes : il émet seulement slot_chosen / closed.

signal slot_chosen(slot: int, is_new_game: bool)
signal closed

enum Mode { LOAD, NEW }

var mode: Mode = Mode.LOAD

var _list: VBoxContainer
var _confirm: ConfirmationDialog
var _pending_slot: int = -1
var _pending_delete: bool = false


func _ready() -> void:
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size = Vector2(560.0, 0.0)
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)

	var title: Label = Label.new()
	title.text = "CHARGER UNE PARTIE" if mode == Mode.LOAD else "NOUVELLE PARTIE : CHOISIR UN EMPLACEMENT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)

	var back: Button = Button.new()
	back.text = "Retour"
	back.pressed.connect(func() -> void: closed.emit())
	box.add_child(back)

	_confirm = ConfirmationDialog.new()
	_confirm.cancel_button_text = "Annuler"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)

	_refresh()


func _refresh() -> void:
	for child: Node in _list.get_children():
		child.queue_free()
	for slot: int in GameState.SLOT_COUNT:
		_list.add_child(_make_row(slot))


func _make_row(slot: int) -> Control:
	var info: Dictionary = GameState.get_slot_info(slot)
	var exists: bool = info["exists"]

	var panel: PanelContainer = PanelContainer.new()
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var label: Label = Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if exists:
		label.text = "Emplacement %d\n%s" % [slot + 1, _describe(info)]
	else:
		label.text = "Emplacement %d\n(vide)" % (slot + 1)
	row.add_child(label)

	var play: Button = Button.new()
	play.text = "Charger" if mode == Mode.LOAD else ("Écraser" if exists else "Commencer")
	play.disabled = mode == Mode.LOAD and not exists
	play.pressed.connect(_on_slot_pressed.bind(slot, exists))
	row.add_child(play)

	var delete: Button = Button.new()
	delete.text = "Supprimer"
	delete.disabled = not exists
	delete.pressed.connect(_on_delete_pressed.bind(slot))
	row.add_child(delete)
	return panel


func _describe(info: Dictionary) -> String:
	var stamp: String = Time.get_datetime_string_from_unix_time(int(info["saved_unix"]), true) \
			if int(info["saved_unix"]) > 0 else "date inconnue"
	return "Jour %d  |  Colons : %d  |  Soldats : %d  |  Missions réussies : %d\n%s" % [
		info["day"], info["colonists"], info["units"], info["missions"], stamp]


func _on_slot_pressed(slot: int, exists: bool) -> void:
	if mode == Mode.NEW and exists:
		_pending_slot = slot
		_pending_delete = false
		_confirm.title = "Écraser la sauvegarde ?"
		_confirm.dialog_text = "L'emplacement %d contient déjà une partie. Elle sera perdue." % (slot + 1)
		_confirm.ok_button_text = "Écraser"
		_confirm.popup_centered()
		return
	slot_chosen.emit(slot, mode == Mode.NEW)


func _on_delete_pressed(slot: int) -> void:
	_pending_slot = slot
	_pending_delete = true
	_confirm.title = "Supprimer la sauvegarde ?"
	_confirm.dialog_text = "Supprimer définitivement l'emplacement %d ?" % (slot + 1)
	_confirm.ok_button_text = "Supprimer"
	_confirm.popup_centered()


func _on_confirmed() -> void:
	if _pending_delete:
		GameState.delete_slot(_pending_slot)
		_refresh()
	else:
		slot_chosen.emit(_pending_slot, true)
