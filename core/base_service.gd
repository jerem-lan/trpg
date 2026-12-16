class_name BaseService
extends RefCounted
## Règles de la base : construction, amélioration, effets des bâtiments, production.
## Travaille sur un SaveData (aucune UI) ; GameState l'appelle et émet les signaux.


static func get_state_at(data: SaveData, plot: int) -> BuildingState:
	for state: BuildingState in data.buildings:
		if state.plot == plot:
			return state
	return null


static func count_of(data: SaveData, building_id: StringName) -> int:
	var count: int = 0
	for state: BuildingState in data.buildings:
		if state.building_id == building_id:
			count += 1
	return count


## Somme d'un effet sur tous les bâtiments terminés (au niveau atteint).
static func get_effect(data: SaveData, effect_id: StringName) -> int:
	var total: int = 0
	for state: BuildingState in data.buildings:
		if state.level <= 0:
			continue
		var building: BuildingData = ContentLibrary.get_building(state.building_id)
		var level: BuildingLevel = building.get_level(state.level) if building != null else null
		if level != null:
			total += int(level.effects.get(effect_id, 0))
	return total


## Colons mobilisés (travaux en cours et expéditions de récolte).
static func get_busy_workers(data: SaveData) -> int:
	var busy: int = 0
	for state: BuildingState in data.buildings:
		if not state.is_under_construction():
			continue
		var building: BuildingData = ContentLibrary.get_building(state.building_id)
		var level: BuildingLevel = building.get_level(state.target_level) if building != null else null
		if level != null:
			busy += level.workers
	for gathering: GatherExpedition in data.gatherings:
		busy += gathering.colonists  # colons partis en récolte
	return busy


static func get_free_colonists(data: SaveData) -> int:
	return maxi(data.colonists - get_busy_workers(data), 0)


## Vrai si au moins un exemplaire du bâtiment est terminé.
static func has_building(data: SaveData, building_id: StringName) -> bool:
	for state: BuildingState in data.buildings:
		if state.building_id == building_id and state.level >= 1:
			return true
	return false


## Production quotidienne : { id de ressource : quantité }.
static func get_daily_production(data: SaveData) -> Dictionary:
	var out: Dictionary = {}
	for effect_id: StringName in ColonyRules.PRODUCTION_EFFECTS:
		var amount: int = get_effect(data, effect_id)
		if amount > 0:
			out[ColonyRules.PRODUCTION_EFFECTS[effect_id]] = amount
	return out


# ============================================================================
# Construire / améliorer
# ============================================================================

## "" si on peut construire `building_id` sur `plot`, sinon la raison.
static func get_build_block_reason(data: SaveData, building_id: StringName, plot: int) -> String:
	var building: BuildingData = ContentLibrary.get_building(building_id)
	if building == null or building.get_level(1) == null:
		return "Bâtiment inconnu."
	if plot < 0 or plot >= ColonyRules.BASE_PLOT_COUNT:
		return "Emplacement invalide."
	if get_state_at(data, plot) != null:
		return "Emplacement occupé."
	if count_of(data, building_id) >= building.max_count:
		return "Nombre maximum atteint (%d)." % building.max_count
	return _get_cost_block_reason(data, building.get_level(1))


## "" si on peut améliorer le bâtiment de `plot`, sinon la raison.
static func get_upgrade_block_reason(data: SaveData, plot: int) -> String:
	var state: BuildingState = get_state_at(data, plot)
	if state == null:
		return "Aucun bâtiment."
	if state.is_under_construction():
		return "Travaux en cours."
	var building: BuildingData = ContentLibrary.get_building(state.building_id)
	if building == null:
		return "Bâtiment inconnu."
	var next_level: BuildingLevel = building.get_level(state.level + 1)
	if next_level == null:
		return "Niveau maximum."
	return _get_cost_block_reason(data, next_level)


static func start_build(data: SaveData, building_id: StringName, plot: int) -> bool:
	if get_build_block_reason(data, building_id, plot) != "":
		return false
	var level: BuildingLevel = ContentLibrary.get_building(building_id).get_level(1)
	_pay(data, level)
	var state: BuildingState = BuildingState.new()
	state.building_id = building_id
	state.plot = plot
	state.level = 0
	state.target_level = 1
	state.days_left = level.build_days
	data.buildings.append(state)
	return true


static func start_upgrade(data: SaveData, plot: int) -> bool:
	if get_upgrade_block_reason(data, plot) != "":
		return false
	var state: BuildingState = get_state_at(data, plot)
	var level: BuildingLevel = ContentLibrary.get_building(state.building_id).get_level(state.level + 1)
	_pay(data, level)
	state.target_level = state.level + 1
	state.days_left = level.build_days
	return true


## Un jour de travaux. Retourne les événements (« Ferme (niveau 1) est terminé. »).
static func tick_construction(data: SaveData) -> PackedStringArray:
	var events: PackedStringArray = PackedStringArray()
	for state: BuildingState in data.buildings:
		if not state.is_under_construction():
			continue
		state.days_left -= 1
		if state.days_left <= 0:
			state.days_left = 0
			state.level = state.target_level
			var building: BuildingData = ContentLibrary.get_building(state.building_id)
			var label: String = building.display_name if building != null else String(state.building_id)
			events.append("%s (niveau %d) est terminé." % [label, state.level])
	return events


static func _get_cost_block_reason(data: SaveData, level: BuildingLevel) -> String:
	for resource_id: StringName in level.cost:
		if int(data.resources.get(resource_id, 0)) < int(level.cost[resource_id]):
			return "Ressources insuffisantes."
	if get_free_colonists(data) < level.workers:
		return "Pas assez de colons libres (%d requis)." % level.workers
	return ""


static func _pay(data: SaveData, level: BuildingLevel) -> void:
	for resource_id: StringName in level.cost:
		data.resources[resource_id] = int(data.resources.get(resource_id, 0)) - int(level.cost[resource_id])
