class_name PauseMenu
extends CanvasLayer
## Menu pause du combat : Reprendre / Options / Abandonner la mission / Quitter.
## Ouvert avec Échap (ou le bouton "Menu"). Tant qu'il est ouvert, il avale tout le clavier
## et la souris : le combat derrière ne reçoit plus aucune commande.
## Il n'agit pas lui-même : il émet des signaux, c'est Battle qui change de scène.

signal abandon_confirmed
signal quit_to_menu_confirmed

var _dim: ColorRect
var _center: CenterContainer
var _main_box: PanelContainer
var _options_holder: CenterContainer
var _confirm: ConfirmationDialog
var _pending: StringName = &""


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_set_open(false)


func is_open() -> bool:
	return _dim.visible


func open() -> void:
	_show_main()
	_set_open(true)


func close() -> void:
	_set_open(false)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		if is_open() and key != null:
			get_viewport().set_input_as_handled()
		return
	if key.keycode == KEY_ESCAPE:
		if not is_open():
			open()
		elif _options_holder.visible:
			_close_options()
		else:
			close()
		get_viewport().set_input_as_handled()
	elif is_open():
		get_viewport().set_input_as_handled()


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_center = CenterContainer.new()
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.add_child(_center)
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_main_box = PanelContainer.new()
	_center.add_child(_main_box)
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	_main_box.add_child(margin)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title: Label = Label.new()
	title.text = "PAUSE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)

	_add_button(column, "Reprendre", close)
	_add_button(column, "Options", _open_options)
	_add_button(column, "Abandonner la mission", _ask.bind(&"abandon"))
	_add_button(column, "Quitter (menu principal)", _ask.bind(&"quit"))

	_options_holder = CenterContainer.new()
	_options_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.add_child(_options_holder)
	_options_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_confirm = ConfirmationDialog.new()
	_confirm.cancel_button_text = "Annuler"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)


func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300.0, 42.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	parent.add_child(button)


func _set_open(value: bool) -> void:
	_dim.visible = value


func _show_main() -> void:
	_center.visible = true
	_options_holder.visible = false


func _open_options() -> void:
	for child: Node in _options_holder.get_children():
		child.queue_free()
	var options: OptionsPanel = OptionsPanel.new()
	options.closed.connect(_close_options)
	_options_holder.add_child(options)
	_center.visible = false
	_options_holder.visible = true


func _close_options() -> void:
	for child: Node in _options_holder.get_children():
		child.queue_free()
	GameSettings.save()
	_show_main()


func _ask(action: StringName) -> void:
	_pending = action
	if action == &"abandon":
		_confirm.title = "Abandonner la mission ?"
		_confirm.dialog_text = "Le combat compte comme une défaite : butin et expérience réduits, blessés possibles."
		_confirm.ok_button_text = "Abandonner"
	else:
		_confirm.title = "Retourner au menu principal ?"
		_confirm.dialog_text = "Le combat en cours sera perdu (sans pénalité). Ta dernière sauvegarde reste intacte."
		_confirm.ok_button_text = "Quitter"
	_confirm.popup_centered()


func _on_confirmed() -> void:
	if _pending == &"abandon":
		abandon_confirmed.emit()
	elif _pending == &"quit":
		quit_to_menu_confirmed.emit()
