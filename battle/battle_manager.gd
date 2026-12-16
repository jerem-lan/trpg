class_name BattleManager
extends Node
## Machine à états du combat + règles d'arbitrage (actions, morts, victoire, rapport final).
## Ne connaît pas l'UI : celle-ci écoute les signaux et envoie des commandes (request_command).
## Flux : Deploy -> Select <-> Move / Action -> EnemyTurn -> Select … -> Result

signal state_changed(previous: StringName, current: StringName)
signal turn_started(team: BattleUnit.Team, turn: int)
signal selection_changed(unit: BattleUnit)
## Émis après chaque action qui change l'état du plateau (PV, PA, positions).
signal board_changed()
signal log_message(text: String)
## Une unité agit : la caméra peut suivre (focus_position = où regarder).
signal unit_acting(unit: BattleUnit, focus_position: Vector3)
## Données d'aperçu pour l'UI (vide = rien à afficher). Voir SelectState / ActionState.
signal preview_changed(info: Dictionary)
## Effet visuel à jouer (tir, impact, poussière...) : voir EffectsController.
signal effect_requested(kind: StringName, world_position: Vector3)
## Liste des objectifs (une ligne chacun) mise à jour pour l'UI.
signal objectives_changed(lines: PackedStringArray)
signal result_ready(result: MissionResult)
signal battle_finished(result: MissionResult)

const UNIT_SCENE_PATH: String = "res://battle/units/battle_unit.tscn"
const DEFAULT_ENEMY_COUNT: int = 3

const STATE_DEPLOY: StringName = &"Deploy"
const STATE_SELECT: StringName = &"Select"
const STATE_MOVE: StringName = &"Move"
const STATE_ACTION: StringName = &"Action"
const STATE_ENEMY_TURN: StringName = &"EnemyTurn"
const STATE_RESULT: StringName = &"Result"

## Touches du clavier -> commandes (indépendant de la disposition AZERTY / QWERTY).
const KEY_COMMANDS: Dictionary = {
	KEY_A: &"attack",
	KEY_H: &"heal",
	KEY_SPACE: &"end_unit",
	KEY_E: &"end_turn",
	KEY_I: &"interact",
	KEY_T: &"toggle_threat",
	KEY_TAB: &"next_unit",
	KEY_BACKSPACE: &"cancel",  # Échap ouvre le menu pause (PauseMenu)
	KEY_ENTER: &"confirm",
	KEY_KP_ENTER: &"confirm",
}

## Services partagés, lus par les états.
var grid: GridService
var highlights: HighlightController
var map: BattleMap

var player_units: Array[BattleUnit] = []
var enemy_units: Array[BattleUnit] = []
var selected_unit: BattleUnit = null
var turn_number: int = 0
## Affiche en permanence la zone de tir de tous les ennemis.
var show_threat: bool = false
var current_state: BattleState = null
## Objectifs de la mission (évalués ici, affichés par l'UI).
var objectives: ObjectiveTracker = ObjectiveTracker.new()

# Bilan de la mission (alimente le MissionResult).
var kills_by_unit: Dictionary[StringName, int] = {}
var bonus_xp_by_unit: Dictionary[StringName, int] = {}
var killed_player_ids: Array[StringName] = []
var loot_credits: int = 0
var loot_materials: int = 0

var _states: Dictionary[StringName, BattleState] = {}
var _unit_scene: PackedScene
var _final_result: MissionResult = null
var _next_enemy_index: int = 1
## Brouillard de guerre : ennemis actuellement repérés, dernière case où ils ont été vus,
## marqueurs « dernière position connue », et ennemis révélés par leur propre tir.
var _spotted: Dictionary[BattleUnit, bool] = {}
var _last_seen: Dictionary[BattleUnit, Vector2i] = {}
var _ghosts: Dictionary[BattleUnit, Node3D] = {}
var _revealed: Dictionary[BattleUnit, bool] = {}


func setup(p_grid: GridService, p_highlights: HighlightController, p_map: BattleMap) -> void:
	grid = p_grid
	highlights = p_highlights
	map = p_map
	_unit_scene = load(UNIT_SCENE_PATH) as PackedScene
	if not board_changed.is_connected(update_visibility):
		board_changed.connect(update_visibility)
		board_changed.connect(objectives.evaluate)
		objectives.changed.connect(_on_objectives_changed)
	_states.clear()
	for child: Node in get_children():
		var state: BattleState = child as BattleState
		if state != null:
			state.manager = self
			_states[state.name] = state


func has_state(state_name: StringName) -> bool:
	return _states.has(state_name)


## Fait apparaître les unités puis démarre par le déploiement.
func start() -> void:
	if not has_state(STATE_DEPLOY) or _unit_scene == null:
		push_error("BattleManager : états ou scène d'unité manquants.")
		return
	_spawn_player_units()
	_spawn_enemy_units()
	update_visibility()
	turn_number = 1
	var mission: MissionData = GameState.current_mission
	var mission_objectives: Array[ObjectiveData] = []
	if mission != null:
		mission_objectives.assign(mission.objectives)
	objectives.setup(self, mission_objectives)
	objectives_changed.emit(objectives.get_lines())
	transition_to(STATE_DEPLOY)


func transition_to(state_name: StringName, payload: Dictionary = {}) -> void:
	var next_state: BattleState = _states.get(state_name) as BattleState
	if next_state == null:
		push_error("BattleManager : état inconnu '%s'." % state_name)
		return
	var previous_name: StringName = &""
	if current_state != null:
		previous_name = current_state.name
		current_state.exit()
	current_state = next_state
	state_changed.emit(previous_name, state_name)
	current_state.enter(payload)


# ============================================================================
# Entrées : clavier -> commandes, souris -> état courant
# ============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if current_state == null:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null:
		if key.pressed and not key.echo and KEY_COMMANDS.has(key.keycode):
			request_command(KEY_COMMANDS[key.keycode])
			get_viewport().set_input_as_handled()
		return
	current_state.handle_input(event)


## Point d'entrée unique pour les commandes (clavier ET boutons de l'UI).
func request_command(command: StringName) -> void:
	if current_state != null:
		current_state.handle_command(command)


func _process(delta: float) -> void:
	if current_state != null:
		current_state.update(delta)


# ============================================================================
# Requêtes
# ============================================================================

func get_units(team: BattleUnit.Team) -> Array[BattleUnit]:
	var source: Array[BattleUnit] = player_units if team == BattleUnit.Team.PLAYER else enemy_units
	return source.duplicate()


## Unité présente sur la case, SAUF un ennemi que le joueur ne voit pas (brouillard).
func get_unit_at(cell: Vector2i) -> BattleUnit:
	var unit: BattleUnit = grid.get_occupant(cell) as BattleUnit
	if unit != null and not is_known(unit):
		return null
	return unit


## Le joueur connaît-il cette unité ? Toujours vrai pour ses soldats ; pour un ennemi,
## seulement s'il est actuellement repéré.
func is_known(unit: BattleUnit) -> bool:
	if unit.team == BattleUnit.Team.PLAYER or not BattleRules.FOG_OF_WAR:
		return true
	return _spotted.get(unit, false)


func is_battle_over() -> bool:
	objectives.evaluate()
	return player_units.is_empty() or objectives.is_complete()


func all_player_ap_spent() -> bool:
	for unit: BattleUnit in player_units:
		if unit.stats.has_ap():
			return false
	return true


## Ennemis que `unit` toucherait en se tenant sur `from_cell` (portée + ligne de vue).
func get_targets_from(unit: BattleUnit, from_cell: Vector2i) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	var opposing: BattleUnit.Team = BattleUnit.Team.ENEMY if unit.team == BattleUnit.Team.PLAYER \
			else BattleUnit.Team.PLAYER
	for candidate: BattleUnit in get_units(opposing):
		if unit.team == BattleUnit.Team.PLAYER and not is_known(candidate):
			continue  # on ne tire pas sur ce qu'on ne voit pas
		if unit.attack.can_attack_from(from_cell, candidate):
			out.append(candidate)
	return out


func get_heal_targets(unit: BattleUnit) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	for ally: BattleUnit in get_units(unit.team):
		if unit.attack.can_heal(ally):
			out.append(ally)
	return out


## Unités adverses qui pourraient toucher `cell` depuis leur position actuelle.
func get_exposure(cell: Vector2i, team: BattleUnit.Team) -> Array[BattleUnit]:
	var out: Array[BattleUnit] = []
	var opposing: BattleUnit.Team = BattleUnit.Team.ENEMY if team == BattleUnit.Team.PLAYER \
			else BattleUnit.Team.PLAYER
	for hostile: BattleUnit in get_units(opposing):
		if not is_known(hostile):
			continue  # un ennemi caché n'apparaît pas dans les aperçus
		if hostile.attack.can_hit_cell(hostile.cell, cell):
			out.append(hostile)
	return out


## Union des zones de tir (portée + vue) de tous les ennemis, depuis leur position actuelle.
func get_threat_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for enemy: BattleUnit in enemy_units:
		if is_known(enemy) and enemy.attack.has_weapon():
			cells.append_array(grid.get_attackable_cells(enemy.cell, enemy.get_attack_range()))
		if is_known(enemy):
			cells.append_array(AbilityService.get_threat_cells(enemy))
	return cells


# ============================================================================
# Sélection
# ============================================================================

func select_unit(unit: BattleUnit) -> void:
	if is_instance_valid(selected_unit):
		selected_unit.selected = false
	selected_unit = unit
	if unit != null:
		unit.selected = true
	selection_changed.emit(unit)


## Sélectionne l'unité suivante qui a encore des PA (cycle).
func select_next_unit() -> void:
	var candidates: Array[BattleUnit] = []
	for unit: BattleUnit in player_units:
		if unit.stats.has_ap():
			candidates.append(unit)
	if candidates.is_empty():
		select_unit(null)
		return
	var index: int = candidates.find(selected_unit)
	select_unit(candidates[(index + 1) % candidates.size()])


# ============================================================================
# Tours
# ============================================================================

func start_player_turn() -> void:
	_revealed.clear()
	for unit: BattleUnit in player_units:
		unit.stats.refill_ap()
	_tick_statuses(BattleUnit.Team.PLAYER)
	turn_started.emit(BattleUnit.Team.PLAYER, turn_number)
	log_message.emit("--- Tour %d : à vous de jouer ---" % turn_number)
	board_changed.emit()


func end_player_turn() -> void:
	transition_to(STATE_ENEMY_TURN)


func start_enemy_turn() -> void:
	for unit: BattleUnit in enemy_units:
		unit.stats.refill_ap()
	_tick_statuses(BattleUnit.Team.ENEMY)
	turn_started.emit(BattleUnit.Team.ENEMY, turn_number)
	log_message.emit("--- Tour %d : les ennemis jouent ---" % turn_number)
	board_changed.emit()


## Si un camp est éliminé, passe à l'écran de résultat. Retourne true si le combat est terminé.
func check_battle_end() -> bool:
	if current_state != null and current_state.name == STATE_RESULT:
		return true
	objectives.evaluate()
	if player_units.is_empty():
		transition_to(STATE_RESULT, {"victory": false})
		return true
	if objectives.is_complete():
		transition_to(STATE_RESULT, {"victory": true})
		return true
	return false


# ============================================================================
# Actions (coroutines : à appeler avec `await`)
# ============================================================================

func perform_move(unit: BattleUnit, path: Array[Vector2i]) -> void:
	if path.size() < 2 or not unit.stats.spend_ap(BattleRules.MOVE_AP_COST):
		return
	path = _trim_path_at_discovery(unit, path)
	if is_known(unit):
		unit_acting.emit(unit, grid.cell_to_world(path[path.size() - 1]))
	await unit.movement.move_along(path)
	board_changed.emit()


func perform_attack(attacker: BattleUnit, target: BattleUnit) -> void:
	if not attacker.stats.spend_ap(BattleRules.ATTACK_AP_COST):
		return
	if attacker.team == BattleUnit.Team.ENEMY:
		_reveal(attacker)  # un ennemi qui tire se trahit
	unit_acting.emit(attacker, target.global_position)
	attacker.face_cell(target.cell)
	attacker.play_attack_motion()
	_fx(&"muzzle", attacker)
	var outcome: Dictionary = attacker.attack.resolve_attack(target)
	var hit: bool = outcome["hit"]
	var damage: int = outcome["damage"]
	if hit:
		target.show_popup("-%d" % damage, Color(1.0, 0.35, 0.3))
		target.play_hit()
		_fx(&"impact", target)
		if target.is_alive() and target.team == BattleUnit.Team.ENEMY:
			alert_enemy(target)
		log_message.emit("%s touche %s : %d dégâts." % [
				attacker.display_name, target.display_name, damage])
		_apply_on_hit_status(attacker, target)
		if not target.is_alive():
			_register_kill(attacker, target)
	else:
		target.show_popup("Raté", Color(0.85, 0.85, 0.85))
		_fx(&"miss", target)
		log_message.emit("%s rate %s." % [attacker.display_name, target.display_name])
	board_changed.emit()
	await get_tree().create_timer(BattleRules.ACTION_PAUSE).timeout


## Bond : déplacement spécial (1 PA par défaut), sans attaque automatique.
func perform_leap(unit: BattleUnit, ability: AbilityData, destination: Vector2i) -> void:
	if not unit.stats.spend_ap(ability.ap_cost):
		return
	if is_known(unit) or can_player_see_cell(destination):
		unit_acting.emit(unit, grid.cell_to_world(destination))
	_fx(&"dust", unit, 0.1)
	await unit.movement.leap_to(destination)
	_fx(&"dust", unit, 0.1)
	board_changed.emit()


## Charge en ligne droite. Touche la première unité adverse (dégâts selon la distance parcourue,
## sans jet de dés) ou, si elle percute un obstacle, étourdit son auteur.
func perform_charge(unit: BattleUnit, ability: AbilityData, direction: Vector2i) -> void:
	if not unit.stats.spend_ap(ability.ap_cost):
		return
	var plan: Dictionary = AbilityService.plan_charge(unit, ability, direction)
	var path: Array[Vector2i] = []
	path.assign(plan["path"])
	var distance: int = path.size() - 1
	if unit.team == BattleUnit.Team.ENEMY:
		_reveal(unit)  # une charge ne passe pas inaperçue
	unit_acting.emit(unit, grid.cell_to_world(path[path.size() - 1]))
	log_message.emit("%s charge !" % unit.display_name)
	_fx(&"dust", unit, 0.1)
	if distance >= 1:
		await unit.movement.move_along(path, MovementComponent.CHARGE_STEP_DURATION)
	var victim: BattleUnit = plan["victim"] as BattleUnit
	if victim != null:
		unit.face_cell(victim.cell)
		var damage: int = maxi(1, AbilityService.get_charge_damage(ability, distance) \
				- victim.stats.values.defense)
		var dealt: int = victim.stats.take_damage(damage)
		victim.show_popup("-%d" % dealt, Color(1.0, 0.35, 0.3))
		victim.play_hit()
		_fx(&"impact", victim)
		log_message.emit("%s est percuté par %s : %d dégâts." % [
				victim.display_name, unit.display_name, dealt])
		_register_kill(unit, victim)
	elif plan["crashed"]:
		unit.stats.add_status(BattleStatus.STUN, ability.self_stun_turns)
		unit.show_popup("Étourdi", BattleStatus.get_color(BattleStatus.STUN), 0.5)
		unit.play_hit()
		_fx(&"crash", unit)
		log_message.emit("%s percute un obstacle et s'étourdit !" % unit.display_name)
	board_changed.emit()
	await get_tree().create_timer(BattleRules.ACTION_PAUSE).timeout


## Terminaux (objets non analysés) sur les 4 cases voisines de `unit`.
func get_interaction_cells(unit: BattleUnit) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for direction: Vector2i in GridService.NEIGHBORS:
		var cell: Vector2i = unit.cell + direction
		if map.is_terminal(cell) and not map.is_terminal_used(cell):
			cells.append(cell)
	return cells


## Analyse d'un terminal voisin (1 PA).
func perform_interact(unit: BattleUnit, cell: Vector2i) -> void:
	if not (cell in get_interaction_cells(unit)) \
			or not unit.stats.spend_ap(BattleRules.INTERACT_AP_COST):
		return
	unit_acting.emit(unit, grid.cell_to_world(cell))
	unit.face_cell(cell)
	unit.play_attack_motion()
	map.use_terminal(cell)
	unit.show_popup("Analysé", Color(0.4, 1.0, 0.55))
	log_message.emit("%s analyse le terminal." % unit.display_name)
	board_changed.emit()
	await get_tree().create_timer(BattleRules.ACTION_PAUSE).timeout


func perform_heal(healer: BattleUnit, target: BattleUnit) -> void:
	if not healer.attack.can_heal(target) or not healer.stats.spend_ap(BattleRules.HEAL_AP_COST):
		return
	healer.face_cell(target.cell)
	healer.play_attack_motion()
	var amount: int = healer.attack.resolve_heal(target)
	target.show_popup("+%d" % amount, Color(0.4, 1.0, 0.5))
	_fx(&"heal", target)
	log_message.emit("%s soigne %s (+%d PV)." % [
			healer.display_name, target.display_name, amount])
	board_changed.emit()
	await get_tree().create_timer(BattleRules.ACTION_PAUSE).timeout


# ============================================================================
# Déploiement
# ============================================================================

## Place `unit` sur `cell`, ou échange sa place avec l'allié qui s'y trouve.
func swap_or_place(unit: BattleUnit, cell: Vector2i) -> void:
	var other: BattleUnit = get_unit_at(cell)
	if other == unit:
		return
	if other == null:
		grid.clear_occupant(unit.cell)
		unit.place(cell)
	elif other.team == unit.team:
		var old_cell: Vector2i = unit.cell
		grid.clear_occupant(old_cell)
		grid.clear_occupant(cell)
		unit.place(cell)
		other.place(old_cell)
	board_changed.emit()


# ============================================================================
# Fin de combat
# ============================================================================

func confirm_result() -> void:
	if _final_result != null:
		battle_finished.emit(_final_result)


## Construit le rapport renvoyé au GameState (butin, XP, PV, morts, blessés).
func build_result(victory: bool) -> MissionResult:
	var mission: MissionData = GameState.current_mission
	if mission == null:
		mission = MissionData.new()  # valeurs de récompense par défaut (combat de test)
	var result: MissionResult = MissionResult.new()
	result.mission_id = mission.id
	result.victory = victory
	result.credits_looted = loot_credits + (mission.reward_credits if victory else 0)
	result.materials_looted = loot_materials + (mission.reward_materials if victory else 0)
	if victory:  # bonus des objectifs facultatifs remplis
		result.credits_looted += objectives.get_bonus_credits()
		result.materials_looted += objectives.get_bonus_materials()

	var base_xp: int = mission.reward_xp if victory \
			else int(mission.reward_xp * BattleRules.DEFEAT_XP_RATIO)
	for unit: BattleUnit in player_units:
		result.add_xp(unit.unit_id, base_xp + bonus_xp_by_unit.get(unit.unit_id, 0))
		result.hp_by_unit[unit.unit_id] = unit.stats.hp
		var max_hp: int = maxi(unit.stats.values.max_hp, 1)
		if float(unit.stats.hp) / float(max_hp) <= BattleRules.WOUNDED_HP_RATIO:
			result.wounded_unit_ids.append(unit.unit_id)
	for unit_id: StringName in kills_by_unit:
		result.kills_by_unit[unit_id] = kills_by_unit[unit_id]
	for unit_id: StringName in killed_player_ids:
		result.killed_unit_ids.append(unit_id)

	_final_result = result
	return result


# ============================================================================
# Interne
# ============================================================================

func _get_squad() -> Array[UnitData]:
	var squad: Array[UnitData] = GameState.get_current_squad()
	if squad.is_empty():
		# Combat lancé seul (F6), sans passer par le Hub : on prend les premières unités.
		var candidates: Array[UnitData] = GameState.get_deployable_units()
		for i: int in mini(GameState.MAX_SQUAD_SIZE, candidates.size()):
			squad.append(candidates[i])
			GameState.current_squad_ids.append(candidates[i].id)
	return squad


func _spawn_player_units() -> void:
	var squad: Array[UnitData] = _get_squad()
	var cells: Array[Vector2i] = _pick_spawn_cells(map.player_spawn_cells, squad.size(), false)
	for i: int in mini(squad.size(), cells.size()):
		var data: UnitData = squad[i]
		var unit: BattleUnit = _create_unit()
		unit.setup_player(data, GameState.get_effective_stats(data),
				GameState.get_starting_hp(data), grid, cells[i])
		player_units.append(unit)


func _spawn_enemy_units() -> void:
	var definitions: Array[EnemyData] = []
	var mission: MissionData = GameState.current_mission
	var listed: Array[EnemyData] = mission.build_enemy_list() if mission != null else []
	if not listed.is_empty():
		definitions.assign(listed)
	else:
		for i: int in DEFAULT_ENEMY_COUNT:
			definitions.append(EnemyData.make_grunt(i + 1))
	var cells: Array[Vector2i] = _pick_spawn_cells(map.enemy_spawn_cells, definitions.size(), true)
	for i: int in mini(definitions.size(), cells.size()):
		var unit: BattleUnit = _create_unit()
		unit.setup_enemy(definitions[i], _next_enemy_index, grid, cells[i])
		_next_enemy_index += 1
		enemy_units.append(unit)


func _create_unit() -> BattleUnit:
	var unit: BattleUnit = _unit_scene.instantiate() as BattleUnit
	# Frère des calques de la carte : le Y-sort trie unités et obstacles ensemble.
	map.add_child(unit)
	unit.died.connect(_on_unit_died)
	return unit


## Choisit `count` cases de départ. Les cases préférées (P / E du plan de la carte) passent
## d'abord ; avec `randomize_choice`, on en tire au hasard (embuscades différentes à chaque partie).
## S'il en manque, on complète avec les cases libres les plus proches du groupe.
func _pick_spawn_cells(preferred: Array[Vector2i], count: int,
		randomize_choice: bool) -> Array[Vector2i]:
	var pool: Array[Vector2i] = []
	for cell: Vector2i in preferred:
		if grid.is_free(cell):
			pool.append(cell)
	if randomize_choice:
		pool.shuffle()
	var cells: Array[Vector2i] = []
	cells.assign(pool.slice(0, mini(count, pool.size())))
	if cells.size() >= count:
		return cells

	var reference: Array[Vector2i] = cells if not cells.is_empty() else preferred
	var anchor: Vector2 = Vector2.ZERO
	if not reference.is_empty():
		for cell: Vector2i in reference:
			anchor += Vector2(cell)
		anchor /= float(reference.size())
	var candidates: Array[Vector2i] = []
	var bounds: Rect2i = grid.get_bounds()
	for x: int in range(bounds.position.x, bounds.end.x):
		for y: int in range(bounds.position.y, bounds.end.y):
			var cell: Vector2i = Vector2i(x, y)
			if grid.is_free(cell) and not (cell in cells):
				candidates.append(cell)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_squared_to(anchor) < Vector2(b).distance_squared_to(anchor))
	for cell: Vector2i in candidates:
		if cells.size() >= count:
			break
		cells.append(cell)
	return cells


# ============================================================================
# Alerte des ennemis (veille tant qu'aucun soldat n'est dans leur rayon de détection)
# ============================================================================

## Rayon (en cases) dans lequel un ennemi alerté ou touché réveille ses alliés.
const ALERT_PROPAGATION_RADIUS: int = 5


## Passe en alerte tous les ennemis en veille qui détectent un soldat.
func update_alerts() -> void:
	for enemy: BattleUnit in get_units(BattleUnit.Team.ENEMY):
		if not enemy.alerted and _detects_player(enemy):
			alert_enemy(enemy)


## Alerte un ennemi et ses voisins directs (la chaîne ne se propage pas plus loin).
func alert_enemy(enemy: BattleUnit) -> void:
	if enemy.alerted:
		return
	_set_alerted(enemy)
	for ally: BattleUnit in get_units(BattleUnit.Team.ENEMY):
		if not ally.alerted and grid.get_distance(ally.cell, enemy.cell) <= ALERT_PROPAGATION_RADIUS:
			_set_alerted(ally)


func _set_alerted(enemy: BattleUnit) -> void:
	enemy.alerted = true
	enemy.show_popup("!", Color(1.0, 0.85, 0.2), 0.5)


func _detects_player(enemy: BattleUnit) -> bool:
	var detection: int = enemy.get_aggro_range()
	if detection <= 0:
		return true
	for unit: BattleUnit in player_units:
		if grid.get_distance(enemy.cell, unit.cell) <= detection:
			return true
	return false


func _on_unit_died(unit: BattleUnit) -> void:
	_fx(&"death", unit)
	_remove_ghost(unit)
	_spotted.erase(unit)
	_last_seen.erase(unit)
	_revealed.erase(unit)
	grid.clear_occupant(unit.cell)
	if unit.team == BattleUnit.Team.PLAYER:
		player_units.erase(unit)
		killed_player_ids.append(unit.unit_id)
	else:
		enemy_units.erase(unit)
	if selected_unit == unit:
		select_unit(null)
	log_message.emit("%s est hors de combat." % unit.display_name)


func _register_kill(attacker: BattleUnit, victim: BattleUnit) -> void:
	if victim.team != BattleUnit.Team.ENEMY or victim.enemy_data == null:
		return
	loot_credits += victim.enemy_data.loot_credits
	loot_materials += victim.enemy_data.loot_materials
	if attacker.team == BattleUnit.Team.PLAYER:
		kills_by_unit[attacker.unit_id] = kills_by_unit.get(attacker.unit_id, 0) + 1
		bonus_xp_by_unit[attacker.unit_id] = \
				bonus_xp_by_unit.get(attacker.unit_id, 0) + victim.enemy_data.xp_value


# ============================================================================
# Brouillard de guerre (les ennemis n'existent pour le joueur que s'ils sont vus)
# ============================================================================

## Un soldat voit une case s'il est assez près ET en ligne de vue.
func can_player_see_cell(cell: Vector2i) -> bool:
	for unit: BattleUnit in player_units:
		if _can_see(unit.cell, cell):
			return true
	return false


func _can_see(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	return grid.get_distance(from_cell, to_cell) <= BattleRules.VISION_RANGE \
			and grid.has_line_of_sight(from_cell, to_cell)


## Recalcule les ennemis visibles, affiche/masque leurs modèles, gère les marqueurs de
## « dernière position connue ». Appelé après chaque action (signal board_changed).
func update_visibility() -> void:
	if grid == null:
		return
	for enemy: BattleUnit in enemy_units:
		var seen: bool = not BattleRules.FOG_OF_WAR or _revealed.has(enemy) \
				or can_player_see_cell(enemy.cell)
		var was_seen: bool = _spotted.get(enemy, false)
		_spotted[enemy] = seen
		enemy.visible = seen
		if seen:
			_last_seen[enemy] = enemy.cell
			_remove_ghost(enemy)
			if not was_seen:
				log_message.emit("%s repéré !" % enemy.display_name)
		elif was_seen:
			_place_ghost(enemy, _last_seen.get(enemy, enemy.cell))
	# Une case de nouveau visible et vide : la trace est périmée.
	for enemy: BattleUnit in _ghosts.keys():
		if can_player_see_cell(_last_seen.get(enemy, enemy.cell)):
			_remove_ghost(enemy)


func _reveal(enemy: BattleUnit) -> void:
	_revealed[enemy] = true
	if not _spotted.get(enemy, false):
		_spotted[enemy] = true
		enemy.visible = true
		_last_seen[enemy] = enemy.cell
		_remove_ghost(enemy)
		log_message.emit("%s ouvre le feu !" % enemy.display_name)


## Raccourcit un déplacement du joueur à la première case d'où un nouvel ennemi est repéré.
func _trim_path_at_discovery(unit: BattleUnit, path: Array[Vector2i]) -> Array[Vector2i]:
	if not BattleRules.FOG_OF_WAR or unit.team != BattleUnit.Team.PLAYER:
		return path
	for i: int in range(1, path.size()):
		for enemy: BattleUnit in enemy_units:
			if not _spotted.get(enemy, false) and _can_see(path[i], enemy.cell):
				var trimmed: Array[Vector2i] = []
				trimmed.assign(path.slice(0, i + 1))
				return trimmed
	return path


func _place_ghost(enemy: BattleUnit, cell: Vector2i) -> void:
	_remove_ghost(enemy)
	if can_player_see_cell(cell):
		return  # la case est visible et l'ennemi n'y est plus : rien à mémoriser
	var marker: Node3D = Node3D.new()
	marker.name = "LastKnown_%s" % enemy.display_name
	var disc: MeshInstance3D = MeshInstance3D.new()
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = 0.32
	mesh.bottom_radius = 0.32
	mesh.height = 0.04
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.9, 0.3, 0.25, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	disc.mesh = mesh
	disc.position = Vector3(0.0, 0.05, 0.0)
	marker.add_child(disc)
	var label: Label3D = Label3D.new()
	label.text = "?"
	label.font_size = 64
	label.pixel_size = 0.01
	label.modulate = Color(1.0, 0.55, 0.45)
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, 0.9, 0.0)
	marker.add_child(label)
	map.add_child(marker)
	marker.global_position = grid.cell_to_world(cell)
	_ghosts[enemy] = marker


func _remove_ghost(enemy: BattleUnit) -> void:
	var marker: Node3D = _ghosts.get(enemy) as Node3D
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	_ghosts.erase(enemy)


# ============================================================================
# Statuts (poison, étourdissement)
# ============================================================================

## Début de tour d'un camp : applique les statuts de ses unités et annonce les effets visibles.
func _tick_statuses(team: BattleUnit.Team) -> void:
	for unit: BattleUnit in get_units(team):
		if not unit.is_alive():
			continue
		var report: Dictionary = unit.stats.tick_statuses()
		if not is_known(unit):
			continue
		var poison_damage: int = report["poison_damage"]
		if poison_damage > 0:
			unit.show_popup("-%d" % poison_damage, BattleStatus.get_color(BattleStatus.POISON))
			_fx(&"poison", unit)
			log_message.emit("%s souffre du poison (-%d PV)." % [unit.display_name, poison_damage])
		if report["stunned"]:
			unit.show_popup("Étourdi", BattleStatus.get_color(BattleStatus.STUN))
			log_message.emit("%s est étourdi : il passe son tour." % unit.display_name)


## Statut infligé par certaines créatures à chaque coup au but (ex. venin du dilophosaure).
func _apply_on_hit_status(attacker: BattleUnit, target: BattleUnit) -> void:
	var data: EnemyData = attacker.enemy_data
	if data == null or data.on_hit_status == &"" or not target.is_alive():
		return
	target.stats.add_status(data.on_hit_status, data.on_hit_status_turns)
	target.show_popup(BattleStatus.get_label(data.on_hit_status),
			BattleStatus.get_color(data.on_hit_status), 0.5)
	log_message.emit("%s subit : %s." % [target.display_name, BattleStatus.get_label(data.on_hit_status)])


func _on_objectives_changed() -> void:
	objectives_changed.emit(objectives.get_lines())


## Demande un effet visuel sur une unité, sauf si le joueur ne la voit pas (brouillard de guerre).
func _fx(kind: StringName, unit: BattleUnit, height: float = 0.7) -> void:
	if is_instance_valid(unit) and is_known(unit):
		effect_requested.emit(kind, unit.global_position + Vector3(0.0, height, 0.0))
