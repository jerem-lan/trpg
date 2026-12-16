class_name DialoguePlayer
extends Control
## Affiche des dialogues en bulles, par-dessus le Hub. Clic, Espace ou Entrée : réplique suivante
## (la 1re pression affiche tout le texte d'un coup). « Passer » ferme tout.

signal finished()

const CHARS_PER_SECOND: float = 60.0
## Couleurs imposées à certains personnages (les autres reçoivent une couleur stable calculée).
const SPEAKER_COLORS: Dictionary = {
	"Commandant": Color(0.9, 0.7, 0.3),
}

var _queue: Array[Dictionary] = []
var _playing: bool = false
var _shown_chars: float = 0.0

var _portrait: Portrait
var _name_label: Label
var _text_label: Label
var _hint_label: Label


## Petit portrait : un disque coloré avec l'initiale (en attendant de vrais portraits).
class Portrait extends Control:
	var initial: String = ""
	var color: Color = Color.GRAY

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		draw_circle(center, minf(size.x, size.y) * 0.5, color.darkened(0.45))
		draw_arc(center, minf(size.x, size.y) * 0.5 - 1.0, 0.0, TAU, 32, color, 3.0)
		var font: Font = ThemeDB.fallback_font
		var font_size: int = int(size.y * 0.55)
		var text_size: Vector2 = font.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, center + Vector2(-text_size.x * 0.5, text_size.y * 0.3), initial,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func _build() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.4)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel: PanelContainer = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_left = 0.08
	panel.anchor_right = 0.92
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_top = -220.0
	panel.offset_bottom = -30.0
	add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 18)
	margin.add_child(row)

	_portrait = Portrait.new()
	_portrait.custom_minimum_size = Vector2(96.0, 96.0)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_portrait)

	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)

	var top: HBoxContainer = HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	_name_label = Label.new()
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.add_theme_font_size_override("font_size", 20)
	top.add_child(_name_label)
	var skip_button: Button = Button.new()
	skip_button.text = "Passer"
	skip_button.pressed.connect(_close)
	top.add_child(skip_button)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("font_size", 18)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_text_label)

	_hint_label = Label.new()
	_hint_label.text = "Clic / Espace : suite"
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_hint_label)


func is_playing() -> bool:
	return _playing


## Joue ces dialogues l'un après l'autre.
func play(dialogues: Array[DialogueData], data: SaveData) -> void:
	for dialogue: DialogueData in dialogues:
		for line: Dictionary in dialogue.get_lines():
			_queue.append({
				"speaker": DialogueService.format_text(line["speaker"], data),
				"text": DialogueService.format_text(line["text"], data),
			})
	if _queue.is_empty() or _playing:
		return
	_playing = true
	visible = true
	_show_next_line()


func _show_next_line() -> void:
	if _queue.is_empty():
		_close()
		return
	var line: Dictionary = _queue.pop_front()
	var speaker: String = line["speaker"]
	_name_label.text = speaker
	_portrait.visible = speaker != ""
	if speaker != "":
		_portrait.initial = speaker.substr(0, 1).to_upper()
		_portrait.color = _color_for(speaker)
		_portrait.queue_redraw()
		_name_label.add_theme_color_override("font_color", _portrait.color)
		_text_label.remove_theme_color_override("font_color")
	else:
		_text_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.95))
	_text_label.text = line["text"]
	_text_label.visible_characters = 0
	_shown_chars = 0.0


func _process(delta: float) -> void:
	if not _playing:
		return
	var total: int = _text_label.text.length()
	if _text_label.visible_characters >= total:
		return
	_shown_chars += delta * CHARS_PER_SECOND
	_text_label.visible_characters = mini(int(_shown_chars), total)


func _advance() -> void:
	if _text_label.visible_characters < _text_label.text.length():
		_text_label.visible_characters = _text_label.text.length()  # affiche tout le texte
	else:
		_show_next_line()


func _close() -> void:
	_queue.clear()
	_playing = false
	visible = false
	finished.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			_advance()
			accept_event()


func _input(event: InputEvent) -> void:
	if not _playing:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		_advance()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


static func _color_for(speaker: String) -> Color:
	if SPEAKER_COLORS.has(speaker):
		return SPEAKER_COLORS[speaker]
	return Color.from_hsv((absi(speaker.hash()) % 360) / 360.0, 0.45, 0.85)
