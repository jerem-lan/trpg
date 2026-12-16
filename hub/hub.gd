extends Node
## Contrôleur du Hub : assemble l'interface, gère la navigation et le lancement du combat.
## Aucune règle de jeu ici : tout passe par GameState. Les vues, elles, ne changent jamais de scène.

const BATTLE_SCENE_PATH: String = "res://battle/battle.tscn"
const MENU_SCENE_PATH: String = "res://menu/main_menu.tscn"

@onready var _ui: CanvasLayer = $HubUI

var _status_label: Label
var _tabs: TabContainer
var _dialogue_player: DialoguePlayer
var _dialogue_check_queued: bool = false
var _info_dialog: AcceptDialog


func _ready() -> void:
	_build_ui()
	# Différé : les fenêtres de dialogue doivent être dans l'arbre avant de s'ouvrir.
	_show_last_result.call_deferred()
	GameState.day_changed.connect(_on_day_changed_for_dialogues)
	_queue_dialogue_check()


func _build_ui() -> void:
	var background: PanelContainer = PanelContainer.new()
	_ui.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	background.add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# --- Barre du haut : titre, ressources, sauvegarde ---
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 24)
	root.add_child(top_bar)

	var title: Label = Label.new()
	title.text = "QUARTIER GÉNÉRAL"
	top_bar.add_child(title)
	top_bar.add_child(ResourceBar.new())

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(spacer)

	var wait_button: Button = Button.new()
	wait_button.text = "Passer la journée"
	wait_button.pressed.connect(_on_wait_pressed)
	top_bar.add_child(wait_button)

	var save_button: Button = Button.new()
	save_button.text = "Sauvegarder"
	save_button.pressed.connect(_on_save_pressed)
	top_bar.add_child(save_button)

	var menu_button: Button = Button.new()
	menu_button.text = "Menu principal"
	menu_button.pressed.connect(_on_menu_pressed)
	top_bar.add_child(menu_button)

	# --- Onglets ---
	var tabs: TabContainer = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)

	_tabs = tabs
	var world: WorldMapView = WorldMapView.new()
	var base: BaseView = BaseView.new()
	var gather: GatherView = GatherView.new()
	var barracks: BarracksView = BarracksView.new()
	var arsenal: ArsenalView = ArsenalView.new()
	var research: ResearchView = ResearchView.new()
	for view: Control in [world, base, gather, barracks, arsenal, research]:
		tabs.add_child(view)
	tabs.set_tab_title(0, "Carte")
	tabs.set_tab_title(1, "Base")
	tabs.set_tab_title(2, "Récolte")
	tabs.set_tab_title(3, "Caserne")
	tabs.set_tab_title(4, "Arsenal")
	tabs.set_tab_title(5, "Recherche")
	world.launch_requested.connect(_on_launch_requested)
	world.colony_requested.connect(_on_colony_requested)

	# --- Ligne d'état ---
	_status_label = Label.new()
	_status_label.custom_minimum_size = Vector2(0.0, 22.0)
	root.add_child(_status_label)

	# --- Dialogues ---
	_info_dialog = AcceptDialog.new()
	_info_dialog.ok_button_text = "Fermer"
	_ui.add_child(_info_dialog)
	# Les bulles de dialogue passent par-dessus tout le reste ; elles attendent la fin des rapports.
	_dialogue_player = DialoguePlayer.new()
	_ui.add_child(_dialogue_player)
	_dialogue_player.finished.connect(_queue_dialogue_check)
	_info_dialog.visibility_changed.connect(_queue_dialogue_check)


# ============================================================================
# Actions
# ============================================================================

# ============================================================================
# Dialogues (bulles) : voir DialogueData et DialogueService
# ============================================================================

func _on_day_changed_for_dialogues(_day: int) -> void:
	_queue_dialogue_check()


## Vérifie, au prochain moment calme, si un dialogue doit s'afficher.
func _queue_dialogue_check() -> void:
	if _dialogue_check_queued:
		return
	_dialogue_check_queued = true
	_check_dialogues.call_deferred()


func _check_dialogues() -> void:
	_dialogue_check_queued = false
	if not is_inside_tree() or _dialogue_player.is_playing() or _info_dialog.visible:
		return
	var pending: Array[DialogueData] = DialogueService.get_pending(GameState.data)
	if pending.is_empty():
		return
	for dialogue: DialogueData in pending:
		DialogueService.mark_seen(GameState.data, dialogue)
	GameState.save_game()
	_dialogue_player.play(pending, GameState.data)


## Clic sur la colonie de la carte : ouvre la gestion de la base.
func _on_colony_requested() -> void:
	_tabs.current_tab = 1


func _on_launch_requested(mission: MissionData, squad_ids: Array[StringName]) -> void:
	if GameState.begin_mission(mission, squad_ids):
		get_tree().change_scene_to_file(BATTLE_SCENE_PATH)
	else:
		_notify("Impossible de lancer la mission : escouade invalide.")


func _on_save_pressed() -> void:
	if GameState.save_game() == OK:
		_notify("Partie sauvegardée.")
	else:
		_notify("Échec de la sauvegarde.")


## Retour au menu principal : la partie est sauvegardée avant de quitter le Hub.
func _on_menu_pressed() -> void:
	GameState.save_game()
	get_tree().change_scene_to_file(MENU_SCENE_PATH)


## Fait passer un jour à la base (soins, nourriture, nouvelles expéditions).
func _on_wait_pressed() -> void:
	GameState.advance_days(1)
	GameState.save_game()
	if GameState.day_events.is_empty():
		_notify("Jour %d." % GameState.data.day)
		return
	var lines: PackedStringArray = PackedStringArray(["Jour %d" % GameState.data.day, ""])
	lines.append_array(GameState.day_events)
	GameState.day_events = PackedStringArray()
	_info_dialog.title = "Nouveau jour"
	_info_dialog.dialog_text = "\n".join(lines)
	_info_dialog.popup_centered(Vector2i(440, 220))


## Rapport du dernier combat, affiché une seule fois au retour dans le Hub.
func _show_last_result() -> void:
	var result: MissionResult = GameState.last_result
	if result == null:
		return
	GameState.last_result = null

	var lines: PackedStringArray = PackedStringArray()
	lines.append("VICTOIRE" if result.victory else "DÉFAITE")
	lines.append("")
	lines.append("Butin : " + Economy.describe(GameState.last_loot))
	lines.append("")
	for unit_id: StringName in result.xp_by_unit:
		lines.append("%s : +%d XP" % [_unit_name(unit_id), result.xp_by_unit[unit_id]])
	for unit_id: StringName in result.killed_unit_ids:
		lines.append("%s est mort au combat." % _unit_name(unit_id))
	for unit_id: StringName in result.wounded_unit_ids:
		lines.append("%s est blessé." % _unit_name(unit_id))
	if not GameState.day_events.is_empty():
		lines.append("")
		lines.append("Pendant ce temps, à la base (jour %d) :" % GameState.data.day)
		lines.append_array(GameState.day_events)
		GameState.day_events = PackedStringArray()

	_info_dialog.title = "Rapport de mission"
	_info_dialog.dialog_text = "\n".join(lines)
	_info_dialog.popup_centered(Vector2i(480, 340))


func _unit_name(unit_id: StringName) -> String:
	var unit: UnitData = GameState.get_unit(unit_id)
	return unit.display_name if unit != null else String(unit_id)


func _notify(text: String) -> void:
	_status_label.text = text
	await get_tree().create_timer(3.0).timeout
	if is_inside_tree() and _status_label.text == text:
		_status_label.text = ""
