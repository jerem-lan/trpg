extends Node3D
## Racine de la scène de combat 3D : assemble carte, grille, surlignage, caméra, HUD et BattleManager.

const HUB_SCENE_PATH: String = "res://hub/hub.tscn"
const MENU_SCENE_PATH: String = "res://menu/main_menu.tscn"

## Carte utilisée quand on lance Battle.tscn seule (F6), sans passer par le Hub.
@export var fallback_map: PackedScene
## Idem, mais carte générée (prioritaire sur fallback_map si renseignée).
@export var fallback_generator: MapGenParams
## Combat lancé seul : par défaut les résultats (XP, morts, butin) ne sont PAS écrits
## dans la sauvegarde, pour ne pas la polluer pendant les tests.
@export var save_results_in_standalone: bool = false
## La caméra se recentre sur l'unité sélectionnée ou en action si elle sort de l'écran.
@export var follow_action: bool = true

@onready var _world: Node3D = $World
@onready var _grid: GridService = $GridService
@onready var _manager: BattleManager = $BattleManager
@onready var _camera_rig: BattleCamera = $CameraRig
@onready var _sun: DirectionalLight3D = $Sun
@onready var _hud: BattleHUD = $BattleUI

var _map: BattleMap
var _highlights: HighlightController
var _effects: EffectsController
var _pause: PauseMenu


func _ready() -> void:
	_map = _create_map()
	if _map == null:
		push_error("Battle : aucune carte valide (mission sans carte, sans carte générée et sans fallback).")
		return
	_world.add_child(_map)
	_grid.setup(_map)

	_highlights = HighlightController.new()
	_map.add_child(_highlights)
	_highlights.setup(_grid)

	_effects = EffectsController.new()
	_world.add_child(_effects)

	_manager.setup(_grid, _highlights, _map)
	_manager.effect_requested.connect(_on_effect_requested)
	_manager.battle_finished.connect(_on_battle_finished)
	_manager.selection_changed.connect(_on_selection_changed)
	_manager.unit_acting.connect(_on_unit_acting)
	_hud.bind(_manager)

	_pause = PauseMenu.new()
	add_child(_pause)
	_pause.abandon_confirmed.connect(_on_abandon_confirmed)
	_pause.quit_to_menu_confirmed.connect(_on_quit_to_menu_confirmed)
	_hud.menu_requested.connect(_pause.open)

	_sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	_sun.directional_shadow_max_distance = 120.0
	_apply_ambiance()
	_camera_rig.configure_for_map(_grid.get_center_world(),
			Vector2(_grid.get_bounds().size) * _grid.cell_size)

	_manager.start()
	if _map.has_meta("generation_seed"):
		_manager.log_message.emit("Carte générée (graine %d)." % int(_map.get_meta("generation_seed")))
	_camera_rig.focus_on(_get_squad_center())


## Ambiance lumineuse du biome de la mission (soleil, lumière ambiante, fond).
func _apply_ambiance() -> void:
	var mission: MissionData = GameState.current_mission
	if mission == null or mission.biome_id == &"":
		return
	var biome: BiomeData = ContentLibrary.get_biome(mission.biome_id)
	if biome == null:
		return
	_sun.light_color = biome.sun_color
	_sun.light_energy = biome.sun_energy
	var world_env: WorldEnvironment = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env != null and world_env.environment != null:
		# Copie : la ressource de la scène est partagée, on ne la modifie pas pour les combats suivants.
		var env: Environment = world_env.environment.duplicate() as Environment
		env.background_color = biome.background_color
		env.ambient_light_color = biome.ambient_color
		env.ambient_light_energy = biome.ambient_energy
		world_env.environment = env


## Carte de la mission : générée (generated_map) ou dessinée (map_scene_path).
func _create_map() -> BattleMap:
	var mission: MissionData = GameState.current_mission
	var params: MapGenParams = null
	if mission != null and mission.generated_map != null:
		params = mission.generated_map
	elif mission != null and mission.kind == MissionData.Kind.STORY:
		# Mission d'histoire sans carte générée : on en génère une plus grande, automatiquement.
		params = TerrainService.make_story_params(mission)
	elif mission == null and fallback_generator != null:
		params = fallback_generator
	var biome_id: StringName = mission.biome_id if mission != null else &""
	if params != null:
		var generated: BattleMap = MapGenerator.create_map(params)
		if generated != null:
			TerrainService.apply_ground(generated, biome_id)
			return generated
	var map_scene: PackedScene = _load_map_scene()
	if map_scene == null:
		return null
	var map: BattleMap = map_scene.instantiate() as BattleMap
	if map == null:
		push_error("Battle : la carte n'a pas le script BattleMap en racine.")
		return null
	# Carte dessinée à la main : elle reprend le sol pixel art du biome de la mission.
	TerrainService.apply_ground(map, biome_id)
	return map


func _load_map_scene() -> PackedScene:
	var mission: MissionData = GameState.current_mission
	if mission != null and mission.map_scene_path != "":
		return load(mission.map_scene_path) as PackedScene
	return fallback_map


## Point de départ de la caméra : le centre de l'escouade (et non de la carte).
func _get_squad_center() -> Vector3:
	if _manager.player_units.is_empty():
		return _grid.get_center_world()
	var sum: Vector3 = Vector3.ZERO
	for unit: BattleUnit in _manager.player_units:
		sum += unit.global_position
	return sum / float(_manager.player_units.size())


func _on_selection_changed(unit: BattleUnit) -> void:
	if not follow_action or not is_instance_valid(unit):
		return
	# Pendant le déploiement, on ne bouge pas la caméra à chaque clic.
	if _manager.current_state != null and _manager.current_state.name == BattleManager.STATE_DEPLOY:
		return
	_camera_rig.ensure_visible(unit.global_position)


func _on_effect_requested(kind: StringName, world_position: Vector3) -> void:
	_effects.play(kind, world_position)
	_camera_rig.shake(EffectsController.get_shake(kind))


func _on_unit_acting(_unit: BattleUnit, focus_position: Vector3) -> void:
	if follow_action:
		_camera_rig.ensure_visible(focus_position)


## Abandon : le combat compte comme une défaite, puis retour au Hub.
func _on_abandon_confirmed() -> void:
	_pause.close()
	_on_battle_finished(_manager.build_result(false))


## Quitter : retour au menu principal, la mission en cours est simplement oubliée.
func _on_quit_to_menu_confirmed() -> void:
	_pause.close()
	GameState.cancel_mission()
	get_tree().change_scene_to_file(MENU_SCENE_PATH)


func _on_battle_finished(result: MissionResult) -> void:
	var standalone: bool = GameState.current_mission == null
	if standalone and not save_results_in_standalone:
		print("Combat de test terminé (résultats non enregistrés). Victoire : ", result.victory)
		GameState.current_squad_ids.clear()
		get_tree().reload_current_scene()
		return
	GameState.apply_mission_result(result)
	if ResourceLoader.exists(HUB_SCENE_PATH):
		get_tree().change_scene_to_file(HUB_SCENE_PATH)
	else:
		get_tree().reload_current_scene()
