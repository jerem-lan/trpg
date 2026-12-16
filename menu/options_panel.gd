class_name OptionsPanel
extends PanelContainer
## Écran d'options réutilisable (menu principal et menu pause) : plein écran, volumes,
## rappel des touches. Les réglages sont appliqués en direct et enregistrés à la fermeture.

signal closed

const KEYS_HELP: String = """COMBAT
Clic gauche : sélectionner / déplacer / valider
Clic droit ou Retour arrière : annuler
A : attaque        H : soin        I : interagir
Espace : fin d'unité        E : fin du tour
Tab : unité suivante        T : afficher les menaces
Entrée : valider / commencer le combat
Échap : menu pause

CAMÉRA
Flèches gauche / droite : tourner la caméra (90°)
Molette : zoom        Clic milieu maintenu : déplacer"""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameSettings.ensure_loaded()
	_build()


func _build() -> void:
	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)

	var box: VBoxContainer = VBoxContainer.new()
	box.custom_minimum_size = Vector2(480.0, 0.0)
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	var title: Label = Label.new()
	title.text = "OPTIONS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	box.add_child(title)

	var fullscreen_box: CheckBox = CheckBox.new()
	fullscreen_box.text = "Plein écran"
	fullscreen_box.button_pressed = GameSettings.fullscreen
	fullscreen_box.toggled.connect(GameSettings.set_fullscreen)
	box.add_child(fullscreen_box)

	_add_volume_row(box, "Volume général", GameSettings.BUS_MASTER)
	_add_volume_row(box, "Musique", GameSettings.BUS_MUSIC)
	_add_volume_row(box, "Effets sonores", GameSettings.BUS_SFX)

	var keys_title: Label = Label.new()
	keys_title.text = "Rappel des touches"
	box.add_child(keys_title)
	var keys: Label = Label.new()
	keys.text = KEYS_HELP
	keys.modulate = Color(0.85, 0.85, 0.85)
	box.add_child(keys)

	var back: Button = Button.new()
	back.text = "Retour"
	back.pressed.connect(_on_back_pressed)
	box.add_child(back)


func _add_volume_row(parent: Control, label_text: String, bus: StringName) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label: Label = Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(140.0, 0.0)
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = GameSettings.get_volume(bus)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var value_label: Label = Label.new()
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	value_label.text = "%d %%" % roundi(slider.value * 100.0)
	row.add_child(value_label)
	slider.value_changed.connect(func(value: float) -> void:
		GameSettings.set_volume(bus, value)
		value_label.text = "%d %%" % roundi(value * 100.0))


func _on_back_pressed() -> void:
	GameSettings.save()
	closed.emit()
