extends Node
## Menu principal : Continuer / Nouvelle partie / Charger / Options / Quitter.
## Scène de départ du jeu. Aucune règle de jeu : il choisit l'emplacement via GameState
## puis passe au Hub.

const HUB_SCENE_PATH: String = "res://hub/hub.tscn"
const GAME_TITLE: String = "NOUVEAU MONDE"  # titre provisoire : change-le ici

@onready var _ui: CanvasLayer = $MenuUI

var _menu_box: CenterContainer
var _overlay: CenterContainer
var _continue_button: Button


func _ready() -> void:
	GameSettings.ensure_loaded()
	_build_ui()


func _build_ui() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = Color(0.07, 0.09, 0.08)
	_ui.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_menu_box = CenterContainer.new()
	_ui.add_child(_menu_box)
	_menu_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_menu_box.add_child(column)

	var title: Label = Label.new()
	title.text = GAME_TITLE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	column.add_child(title)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 30.0)
	column.add_child(spacer)

	_continue_button = _add_button(column, "Continuer", _on_continue_pressed)
	_add_button(column, "Nouvelle partie", _on_new_game_pressed)
	_add_button(column, "Charger une partie", _on_load_pressed)
	_add_button(column, "Options", _on_options_pressed)
	_add_button(column, "Quitter", _on_quit_pressed)

	_overlay = CenterContainer.new()
	_overlay.visible = false
	_ui.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_refresh_buttons()


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(280.0, 46.0)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _refresh_buttons() -> void:
	_continue_button.disabled = not GameState.has_any_save()
	if not _continue_button.disabled:
		_continue_button.grab_focus()


# ============================================================================
# Actions
# ============================================================================

func _on_continue_pressed() -> void:
	var slot: int = GameState.get_latest_slot()
	if slot >= 0 and GameState.load_game(slot):
		_go_to_hub()


func _on_new_game_pressed() -> void:
	_open_picker(SlotPicker.Mode.NEW)


func _on_load_pressed() -> void:
	_open_picker(SlotPicker.Mode.LOAD)


func _on_options_pressed() -> void:
	var options: OptionsPanel = OptionsPanel.new()
	options.closed.connect(_close_overlay)
	_show_overlay(options)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _open_picker(mode: SlotPicker.Mode) -> void:
	var picker: SlotPicker = SlotPicker.new()
	picker.mode = mode
	picker.closed.connect(_close_overlay)
	picker.slot_chosen.connect(_on_slot_chosen)
	_show_overlay(picker)


func _on_slot_chosen(slot: int, is_new_game: bool) -> void:
	if is_new_game:
		GameState.new_game(slot)
		GameState.save_game()
		_go_to_hub()
	elif GameState.load_game(slot):
		_go_to_hub()


func _show_overlay(panel: Control) -> void:
	for child: Node in _overlay.get_children():
		child.queue_free()
	_overlay.add_child(panel)
	_overlay.visible = true
	_menu_box.visible = false


func _close_overlay() -> void:
	for child: Node in _overlay.get_children():
		child.queue_free()
	_overlay.visible = false
	_menu_box.visible = true
	_refresh_buttons()


func _go_to_hub() -> void:
	get_tree().change_scene_to_file(HUB_SCENE_PATH)
