class_name GatherService
extends RefCounted
## Expéditions de récolte : départ, retour, rencontres avec des dinosaures, secours.
## Travaille sur un SaveData (aucune UI) ; GameState l'appelle.


static func get_attack_chance(biome: BiomeData, days: int) -> float:
	var danger: float = biome.gather_danger if biome != null else 1.0
	return clampf(ColonyRules.GATHER_ATTACK_BASE_CHANCE * days * danger, 0.0,
			ColonyRules.GATHER_ATTACK_MAX_CHANCE)


## Poids de répartition du rapport : ceux du biome, la ressource prioritaire pesant plus.
static func get_weights(biome: BiomeData, focus: StringName) -> Dictionary:
	var weights: Dictionary = biome.get_loot_weights() if biome != null \
			else ColonyRules.DEFAULT_LOOT_WEIGHTS.duplicate()
	if weights.has(focus):
		weights[focus] = float(weights[focus]) * ColonyRules.GATHER_FOCUS_MULTIPLIER
	return weights


## Rapport moyen d'une expédition (sans tirage), pour l'aperçu.
static func get_expected_yield(biome: BiomeData, colonists: int, days: int, focus: StringName) -> Dictionary:
	var points: int = colonists * days * ColonyRules.GATHER_POINTS_PER_COLONIST_DAY
	return Economy.split_points(points, get_weights(biome, focus))


static func get_attacked(data: SaveData) -> Array[GatherExpedition]:
	var out: Array[GatherExpedition] = []
	for gathering: GatherExpedition in data.gatherings:
		if gathering.status == GatherExpedition.Status.ATTACKED and gathering.rescue_mission != null:
			out.append(gathering)
	return out


## "" si l'expédition peut partir, sinon la raison.
static func get_start_block_reason(data: SaveData, biome_id: StringName, colonists: int) -> String:
	var biome: BiomeData = ContentLibrary.get_biome(biome_id)
	if biome == null:
		return "Aucun biome disponible."
	if data.missions_completed < biome.min_missions_completed:
		return "Biome pas encore accessible."
	if data.gatherings.size() >= ColonyRules.MAX_GATHER_EXPEDITIONS:
		return "Déjà %d expéditions en cours." % ColonyRules.MAX_GATHER_EXPEDITIONS
	if colonists < 1:
		return "Envoyez au moins un colon."
	if BaseService.get_free_colonists(data) < colonists:
		return "Pas assez de colons libres."
	return ""


static func start(data: SaveData, biome_id: StringName, colonists: int, days: int,
		focus: StringName) -> bool:
	if get_start_block_reason(data, biome_id, colonists) != "":
		return false
	var biome: BiomeData = ContentLibrary.get_biome(biome_id)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var points: int = roundi(colonists * days * ColonyRules.GATHER_POINTS_PER_COLONIST_DAY
			* rng.randf_range(0.85, 1.15))
	var gathering: GatherExpedition = GatherExpedition.new()
	data.gather_serial += 1
	gathering.id = StringName("gather_%d" % data.gather_serial)
	gathering.biome_id = biome_id
	gathering.colonists = colonists
	gathering.focus = focus
	gathering.duration_days = days
	gathering.days_left = days
	gathering.planned_yield = Economy.split_points(points, get_weights(biome, focus))
	gathering.will_be_attacked = rng.randf() < get_attack_chance(biome, days)
	data.gatherings.append(gathering)
	return true


## Un jour de plus. Retourne les événements (retours, attaques, pertes).
static func tick_day(data: SaveData) -> PackedStringArray:
	var events: PackedStringArray = PackedStringArray()
	for gathering: GatherExpedition in data.gatherings.duplicate():
		gathering.days_left -= 1
		if gathering.days_left > 0:
			continue
		if gathering.status == GatherExpedition.Status.OUT:
			if gathering.will_be_attacked and _begin_attack(data, gathering, events):
				continue
			_succeed(data, gathering, events, "Les colons reviennent")
		else:
			events.append("Le secours est arrivé trop tard.")
			_fail(data, gathering, events)
	return events


## Résultat du combat de secours.
static func resolve_rescue(data: SaveData, mission: MissionData, victory: bool) -> PackedStringArray:
	var events: PackedStringArray = PackedStringArray()
	for gathering: GatherExpedition in data.gatherings.duplicate():
		if gathering.rescue_mission != null and gathering.rescue_mission.id == mission.id:
			if victory:
				_succeed(data, gathering, events, "Les colons sont sauvés")
			else:
				_fail(data, gathering, events)
	return events


static func _begin_attack(data: SaveData, gathering: GatherExpedition,
		events: PackedStringArray) -> bool:
	var biome: BiomeData = ContentLibrary.get_biome(gathering.biome_id)
	var mission: MissionData = ExpeditionGenerator.generate_rescue(
			data.missions_completed, gathering.id, biome, gathering.colonists,
			ColonyRules.RESCUE_DEADLINE_DAYS)
	if mission == null:
		return false
	gathering.status = GatherExpedition.Status.ATTACKED
	gathering.days_left = ColonyRules.RESCUE_DEADLINE_DAYS
	gathering.rescue_mission = mission
	events.append("ALERTE : les %d colons partis en récolte sont attaqués ! Envoyez l'escouade (onglet Missions) : %d jour(s) restant(s)."
			% [gathering.colonists, gathering.days_left])
	return true


static func _succeed(data: SaveData, gathering: GatherExpedition, events: PackedStringArray,
		message: String) -> void:
	_add(data, gathering.planned_yield, 1.0)
	data.gatherings.erase(gathering)
	events.append("%s (%s) : %s." % [message, _biome_name(gathering.biome_id),
			Economy.describe(gathering.planned_yield)])


static func _fail(data: SaveData, gathering: GatherExpedition, events: PackedStringArray) -> void:
	var lost: int = mini(ceili(gathering.colonists * ColonyRules.RESCUE_LOSS_RATIO), data.colonists)
	data.colonists -= lost
	_add(data, gathering.planned_yield, 1.0 - ColonyRules.RESCUE_LOSS_RATIO)
	data.gatherings.erase(gathering)
	events.append("Les colons n'ont pas tous survécu (%s) : %d perdu(s), %d rescapé(s) reviennent avec une partie du butin."
			% [_biome_name(gathering.biome_id), lost, gathering.colonists - lost])


static func _add(data: SaveData, amounts: Dictionary, factor: float) -> void:
	for resource_id: StringName in amounts:
		data.resources[resource_id] = int(data.resources.get(resource_id, 0)) \
				+ floori(int(amounts[resource_id]) * factor)


static func _biome_name(biome_id: StringName) -> String:
	var biome: BiomeData = ContentLibrary.get_biome(biome_id)
	return biome.display_name if biome != null else String(biome_id)
