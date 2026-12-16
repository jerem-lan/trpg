class_name WorldService
extends RefCounted
## Règles de la carte du monde : relief (généré depuis une graine), exploration, lieux de
## mission, trajets de l'équipe. Aucune interface ici ; GameState.data est la seule source de vérité.
##
## Le relief n'est PAS sauvegardé : il se recalcule depuis `data.world_seed`. On ne sauvegarde que
## les cases explorées et la position / composition de l'équipe.

enum Terrain { PLAINS, RUINS, HIGHLANDS, WATER }

## Rayon de la carte en cases (la colonie est au centre).
const RADIUS: int = 8
## Distance de vision de l'équipe (cases dévoilées autour d'elle).
const VISION: int = 2
const COLONY: Vector2i = Vector2i.ZERO
## Hors de la colonie, un blessé ne guérit qu'un jour sur N.
const FIELD_HEAL_EVERY_N_DAYS: int = 2
## Distances (en cases depuis la colonie) où apparaissent les expéditions et les secours.
const EXPEDITION_MIN_DISTANCE: int = 3
const EXPEDITION_MAX_DISTANCE: int = 6
const RESCUE_DISTANCE: int = 2

## --- Avant-postes ---
## Prix, durée de construction (jours) et nombre maximal.
const OUTPOST_COST: Dictionary = {Economy.WOOD: 40, Economy.STONE: 25}
const OUTPOST_BUILD_DAYS: int = 3
const OUTPOST_MAX: int = 4
## Un avant-poste doit être à cette distance maximale de la colonie ou d'un autre avant-poste actif
## (le réseau s'étend de proche en proche), et à 2 cases au moins d'un autre.
const OUTPOST_LINK_RANGE: int = 4
const OUTPOST_MIN_SPACING: int = 2
## Rayon dévoilé en permanence quand l'avant-poste est terminé.
const OUTPOST_VISION: int = 3
## Production par jour selon le terrain d'un avant-poste actif.
const OUTPOST_YIELD: Dictionary = {
	Terrain.PLAINS: {Economy.FOOD: 2},
	Terrain.HIGHLANDS: {Economy.STONE: 2},
	Terrain.RUINS: {Economy.RARE: 1},
}

const BIOME_BY_TERRAIN: Dictionary = {
	Terrain.PLAINS: &"plains",
	Terrain.RUINS: &"ruins",
	Terrain.HIGHLANDS: &"highlands",
}
const TERRAIN_NAMES: Dictionary = {
	Terrain.PLAINS: "Plaines",
	Terrain.RUINS: "Ruines",
	Terrain.HIGHLANDS: "Hauts plateaux",
	Terrain.WATER: "Eau (infranchissable)",
}

static var _cache_seed: int = -1
static var _terrain: Dictionary[Vector2i, int] = {}
static var _reachable: Dictionary[Vector2i, bool] = {}


# ============================================================================
# Initialisation
# ============================================================================

## À appeler avant toute lecture : crée la graine du monde et dévoile les abords de la colonie.
static func ensure_initialized(data: SaveData) -> void:
	if data.world_seed == 0:
		data.world_seed = randi() % 900000 + 1
		data.world_revealed = PackedInt32Array()
		data.party_q = 0
		data.party_r = 0
		# Première équipe : les premiers soldats disponibles (modifiable ensuite à la colonie).
		data.party_ids = []
		for unit: UnitData in GameState.get_deployable_units():
			if data.party_ids.size() >= GameState.get_max_squad_size():
				break
			data.party_ids.append(unit.id)
	if data.world_revealed.is_empty():
		reveal(data, COLONY, VISION + 1)
	_ensure_world(data.world_seed)


# ============================================================================
# Relief
# ============================================================================

static func terrain_at(world_seed: int, hex: Vector2i) -> int:
	_ensure_world(world_seed)
	return _terrain.get(hex, Terrain.WATER)


static func terrain_name(terrain: int) -> String:
	return TERRAIN_NAMES.get(terrain, "?")


static func is_on_map(hex: Vector2i) -> bool:
	return HexGrid.distance(hex, COLONY) <= RADIUS


static func is_passable(world_seed: int, hex: Vector2i) -> bool:
	return is_on_map(hex) and terrain_at(world_seed, hex) != Terrain.WATER


static func _ensure_world(world_seed: int) -> void:
	if world_seed == _cache_seed:
		return
	_cache_seed = world_seed
	_terrain.clear()
	_reachable.clear()
	var elevation: FastNoiseLite = _make_noise(world_seed, 0.17)
	var wetness: FastNoiseLite = _make_noise(world_seed + 101, 0.2)
	var ruin: FastNoiseLite = _make_noise(world_seed + 202, 0.23)
	for hex: Vector2i in HexGrid.within(COLONY, RADIUS):
		var point: Vector2 = Vector2(hex.x + hex.y * 0.5, hex.y * 0.866)
		var terrain: int = Terrain.PLAINS
		if HexGrid.distance(hex, COLONY) > 1:  # les abords de la colonie restent des plaines
			if wetness.get_noise_2d(point.x, point.y) < -0.42:
				terrain = Terrain.WATER
			elif elevation.get_noise_2d(point.x, point.y) > 0.25:
				terrain = Terrain.HIGHLANDS
			elif ruin.get_noise_2d(point.x, point.y) > 0.28:
				terrain = Terrain.RUINS
		_terrain[hex] = terrain
	# Cases atteignables à pied depuis la colonie (les lacs peuvent isoler des îlots).
	var queue: Array[Vector2i] = [COLONY]
	_reachable[COLONY] = true
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for neighbor: Vector2i in HexGrid.neighbors(current):
			if _reachable.has(neighbor) or not _terrain.has(neighbor):
				continue
			if _terrain[neighbor] == Terrain.WATER:
				continue
			_reachable[neighbor] = true
			queue.append(neighbor)


static func _make_noise(noise_seed: int, frequency: float) -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = noise_seed
	noise.frequency = frequency
	return noise


# ============================================================================
# Exploration
# ============================================================================

static func revealed_set(data: SaveData) -> Dictionary[Vector2i, bool]:
	var out: Dictionary[Vector2i, bool] = {}
	for key: int in data.world_revealed:
		out[HexGrid.from_key(key)] = true
	return out


static func is_revealed(data: SaveData, hex: Vector2i) -> bool:
	return HexGrid.to_key(hex) in data.world_revealed


## Dévoile les cases à `radius` pas de `center`.
static func reveal(data: SaveData, center: Vector2i, radius: int) -> void:
	var known: Dictionary[Vector2i, bool] = revealed_set(data)
	for hex: Vector2i in HexGrid.within(center, radius):
		if is_on_map(hex) and not known.has(hex):
			data.world_revealed.append(HexGrid.to_key(hex))


# ============================================================================
# Équipe
# ============================================================================

static func party_hex(data: SaveData) -> Vector2i:
	return Vector2i(data.party_q, data.party_r)


static func is_party_away(data: SaveData) -> bool:
	return party_hex(data) != COLONY


## Vrai si ce soldat est dans l'équipe ET que l'équipe est hors de la colonie.
static func is_unit_in_field(data: SaveData, unit_id: StringName) -> bool:
	# À l'avant-poste, on se repose comme à la colonie.
	return is_party_away(data) and unit_id in data.party_ids \
			and not is_outpost_active(data, party_hex(data))


## Retire de l'équipe les soldats morts.
static func clean_party(data: SaveData) -> void:
	var kept: Array[StringName] = []
	for unit_id: StringName in data.party_ids:
		var unit: UnitData = GameState.get_unit(unit_id)
		if unit != null and unit.status != UnitData.Status.DEAD:
			kept.append(unit_id)
	data.party_ids = kept


static func get_party_units(data: SaveData) -> Array[UnitData]:
	var out: Array[UnitData] = []
	for unit_id: StringName in data.party_ids:
		var unit: UnitData = GameState.get_unit(unit_id)
		if unit != null:
			out.append(unit)
	return out


## Les soldats de l'équipe en état de combattre.
static func get_party_deployable(data: SaveData) -> Array[UnitData]:
	var out: Array[UnitData] = []
	for unit: UnitData in get_party_units(data):
		if unit.is_deployable():
			out.append(unit)
	return out


# ============================================================================
# Trajets
# ============================================================================

## Plus court chemin (cases explorées et praticables uniquement), sans la case de départ.
## Vide si la destination est inaccessible.
static func find_path(data: SaveData, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if from == to or not is_passable(data.world_seed, to) or not is_revealed(data, to):
		return path
	var known: Dictionary[Vector2i, bool] = revealed_set(data)
	var came_from: Dictionary[Vector2i, Vector2i] = {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == to:
			break
		for neighbor: Vector2i in HexGrid.neighbors(current):
			if came_from.has(neighbor) or not known.has(neighbor):
				continue
			if not is_passable(data.world_seed, neighbor):
				continue
			came_from[neighbor] = current
			queue.append(neighbor)
	if not came_from.has(to):
		return path
	var step: Vector2i = to
	while step != from:
		path.push_front(step)
		step = came_from[step]
	return path


## Fait marcher l'équipe : un jour par case, avec dévoilement à chaque pas. Les événements de la
## colonie (production, nourriture...) s'accumulent dans GameState.day_events. Retourne les jours écoulés.
static func travel(data: SaveData, path: Array[Vector2i]) -> int:
	var days: int = 0
	for hex: Vector2i in path:
		data.party_q = hex.x
		data.party_r = hex.y
		reveal(data, hex, VISION)
		GameState.advance_days(1)
		days += 1
	return days


# ============================================================================
# Avant-postes
# ============================================================================

static func get_outpost_at(data: SaveData, hex: Vector2i) -> OutpostState:
	for outpost: OutpostState in data.outposts:
		if outpost.get_hex() == hex:
			return outpost
	return null


## Avant-poste terminé (donc utilisable) sur cette case ?
static func is_outpost_active(data: SaveData, hex: Vector2i) -> bool:
	var outpost: OutpostState = get_outpost_at(data, hex)
	return outpost != null and outpost.is_active()


static func get_outposts_by_hex(data: SaveData) -> Dictionary[Vector2i, OutpostState]:
	var out: Dictionary[Vector2i, OutpostState] = {}
	for outpost: OutpostState in data.outposts:
		out[outpost.get_hex()] = outpost
	return out


## Raison pour laquelle on ne peut pas fonder d'avant-poste ici ("" si c'est possible).
## `pois` : les lieux de mission (on ne construit pas dessus).
static func get_build_block_reason(data: SaveData, hex: Vector2i,
		pois: Dictionary[Vector2i, MissionData]) -> String:
	if hex == COLONY:
		return "La colonie est déjà la base."
	if not is_passable(data.world_seed, hex):
		return "Terrain impraticable."
	if get_outpost_at(data, hex) != null:
		return "Il y a déjà un avant-poste ici."
	if pois.has(hex):
		return "Un lieu de mission occupe cette case."
	if data.outposts.size() >= OUTPOST_MAX:
		return "Nombre maximal d'avant-postes atteint (%d)." % OUTPOST_MAX
	var linked: bool = HexGrid.distance(hex, COLONY) <= OUTPOST_LINK_RANGE
	for outpost: OutpostState in data.outposts:
		var gap: int = HexGrid.distance(hex, outpost.get_hex())
		if gap < OUTPOST_MIN_SPACING:
			return "Trop proche d'un autre avant-poste."
		if outpost.is_active() and gap <= OUTPOST_LINK_RANGE:
			linked = true
	if not linked:
		return "Trop loin : un avant-poste doit être à %d cases au plus de la colonie ou d'un avant-poste actif." % OUTPOST_LINK_RANGE
	if not GameState.can_afford_cost(OUTPOST_COST):
		return "Ressources insuffisantes (%s)." % Economy.describe(OUTPOST_COST)
	return ""


static func build_outpost(data: SaveData, hex: Vector2i, pois: Dictionary[Vector2i, MissionData]) -> bool:
	if get_build_block_reason(data, hex, pois) != "" or not GameState.spend_cost(OUTPOST_COST):
		return false
	var outpost: OutpostState = OutpostState.new()
	outpost.q = hex.x
	outpost.r = hex.y
	outpost.days_left = OUTPOST_BUILD_DAYS
	data.outposts.append(outpost)
	return true


## Chaque jour : travaux, puis production. Retourne les événements à afficher.
static func tick_outposts(data: SaveData) -> PackedStringArray:
	var events: PackedStringArray = PackedStringArray()
	for outpost: OutpostState in data.outposts:
		if outpost.days_left > 0:
			outpost.days_left -= 1
			if outpost.days_left == 0:
				reveal(data, outpost.get_hex(), OUTPOST_VISION)
				events.append("L'avant-poste (%s) est terminé." % terrain_name(
						terrain_at(data.world_seed, outpost.get_hex())))
			continue
		var gains: Dictionary = OUTPOST_YIELD.get(terrain_at(data.world_seed, outpost.get_hex()), {})
		for resource_id: StringName in gains:
			data.resources[resource_id] = int(data.resources.get(resource_id, 0)) + int(gains[resource_id])
	return events


## Jours qu'il faut aux renforts pour rejoindre un avant-poste (la moitié du trajet, au moins 1).
static func relay_days(data: SaveData) -> int:
	return maxi(1, ceili(HexGrid.distance(party_hex(data), COLONY) / 2.0))


## Relève à l'avant-poste : l'équipe devient `new_ids`, et les jours de marche des renforts passent.
static func relay_party(data: SaveData, new_ids: Array[StringName]) -> int:
	var days: int = relay_days(data)
	data.party_ids = new_ids.duplicate()
	GameState.advance_days(days)
	return days


# ============================================================================
# Lieux de mission
# ============================================================================

## Mission d'histoire en cours : la première débloquée et non terminée. Null s'il n'y en a plus.
static func get_active_story(data: SaveData) -> MissionData:
	for mission: MissionData in CampaignService.get_story_missions():
		if CampaignService.get_block_reason(data, mission) == "":
			return mission
	return null


## Où se trouve chaque mission en cours : histoire (repère toujours visible), secours urgents et
## expéditions proposées. Les emplacements sont déterministes (graine du monde + id de la mission).
static func get_pois(data: SaveData) -> Dictionary[Vector2i, MissionData]:
	_ensure_world(data.world_seed)
	var out: Dictionary[Vector2i, MissionData] = {}
	var taken: Dictionary[Vector2i, bool] = {COLONY: true}

	var story: MissionData = get_active_story(data)
	if story != null:
		var index: int = CampaignService.get_story_missions().find(story)
		var distance: int = clampi(3 + 2 * maxi(index, 0), 3, RADIUS - 1)
		var hex: Vector2i = _pick_hex(data.world_seed, story, distance, distance, taken)
		if hex != NO_HEX:
			out[hex] = story
			taken[hex] = true

	for gathering: GatherExpedition in GatherService.get_attacked(data):
		var rescue: MissionData = gathering.rescue_mission
		if rescue == null:
			continue
		var hex: Vector2i = _pick_hex(data.world_seed, rescue, RESCUE_DISTANCE, RESCUE_DISTANCE + 1, taken)
		if hex != NO_HEX:
			out[hex] = rescue
			taken[hex] = true

	for expedition: MissionData in data.expeditions:
		var hex: Vector2i = _pick_hex(data.world_seed, expedition,
				EXPEDITION_MIN_DISTANCE, EXPEDITION_MAX_DISTANCE, taken)
		if hex != NO_HEX:
			out[hex] = expedition
			taken[hex] = true
	return out


const NO_HEX: Vector2i = Vector2i(9999, 9999)


## Choisit (toujours de la même façon) une case atteignable à la bonne distance, de préférence du
## biome de la mission. Élargit la recherche si rien ne convient.
static func _pick_hex(world_seed: int, mission: MissionData, min_distance: int, max_distance: int,
		taken: Dictionary[Vector2i, bool]) -> Vector2i:
	var ranges: Array[Vector2i] = [
		Vector2i(min_distance, max_distance),
		Vector2i(maxi(min_distance - 1, 2), max_distance + 1),
		Vector2i(2, RADIUS)]
	for distance_range: Vector2i in ranges:
		var all_candidates: Array[Vector2i] = []
		var matching: Array[Vector2i] = []
		for hex: Vector2i in _reachable:
			var distance: int = HexGrid.distance(hex, COLONY)
			if distance < distance_range.x or distance > distance_range.y or taken.has(hex):
				continue
			all_candidates.append(hex)
			if BIOME_BY_TERRAIN.get(_terrain[hex], &"") == mission.biome_id:
				matching.append(hex)
		var pool: Array[Vector2i] = matching if not matching.is_empty() else all_candidates
		if pool.is_empty():
			continue
		pool.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return a.x < b.x or (a.x == b.x and a.y < b.y))
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = hash("%d_%s" % [world_seed, String(mission.id)])
		return pool[rng.randi_range(0, pool.size() - 1)]
	return NO_HEX
