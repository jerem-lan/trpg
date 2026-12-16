class_name CampaignService
extends RefCounted
## Règles de progression : déblocage des missions d'histoire et renouvellement des expéditions.
## Travaille sur un SaveData (aucune UI, aucune scène) ; GameState l'appelle.

## Nombre d'expéditions proposées en permanence.
const EXPEDITION_SLOTS: int = 3


## Missions d'histoire, dans l'ordre du récit.
static func get_story_missions() -> Array[MissionData]:
	var out: Array[MissionData] = []
	for mission: MissionData in GameDatabase.get_all_missions():
		if mission.kind == MissionData.Kind.STORY:
			out.append(mission)
	out.sort_custom(func(a: MissionData, b: MissionData) -> bool:
		if a.story_order != b.story_order:
			return a.story_order < b.story_order
		return String(a.id) < String(b.id))
	return out


static func is_completed(data: SaveData, mission_id: StringName) -> bool:
	return mission_id in data.completed_story_ids


static func is_unlocked(data: SaveData, mission: MissionData) -> bool:
	if mission.kind == MissionData.Kind.EXPEDITION:
		return true
	for required_id: StringName in mission.unlock_requires:
		if not (required_id in data.completed_story_ids):
			return false
	return true


## Raison pour laquelle une mission ne peut pas être lancée, "" si elle le peut.
static func get_block_reason(data: SaveData, mission: MissionData) -> String:
	if not is_unlocked(data, mission):
		var names: PackedStringArray = PackedStringArray()
		for required_id: StringName in mission.unlock_requires:
			if not (required_id in data.completed_story_ids):
				names.append(_mission_label(required_id))
		return "Verrouillée : terminez d'abord « %s »." % "», «".join(names)
	if mission.kind == MissionData.Kind.STORY and not mission.repeatable \
			and is_completed(data, mission.id):
		return "Mission déjà accomplie."
	return ""


## À appeler en fin de combat, AVANT l'effacement de la mission courante.
static func on_mission_resolved(data: SaveData, mission: MissionData, result: MissionResult) -> void:
	if mission != null and result.victory:
		if mission.kind == MissionData.Kind.STORY:
			if not (mission.id in data.completed_story_ids):
				data.completed_story_ids.append(mission.id)
		elif mission.kind == MissionData.Kind.EXPEDITION:
			for i: int in range(data.expeditions.size() - 1, -1, -1):
				if data.expeditions[i].id == mission.id:
					data.expeditions.remove_at(i)
	refill_expeditions(data)


## À appeler à chaque jour qui passe. Retourne true si les expéditions ont été renouvelées.
static func on_day_passed(data: SaveData) -> bool:
	if data.day - data.expedition_refresh_day < ColonyRules.EXPEDITION_REFRESH_DAYS:
		return false
	data.expedition_refresh_day = data.day
	if not data.expeditions.is_empty():
		data.expeditions.remove_at(0)  # la plus ancienne disparaît
	refill_expeditions(data)
	return true


## Complète la liste des expéditions jusqu'à EXPEDITION_SLOTS.
static func refill_expeditions(data: SaveData) -> void:
	var guard: int = 0
	while data.expeditions.size() < EXPEDITION_SLOTS and guard < EXPEDITION_SLOTS * 3:
		guard += 1
		var used_biomes: Array[StringName] = []
		for existing: MissionData in data.expeditions:
			used_biomes.append(existing.biome_id)
		data.expedition_serial += 1
		var expedition: MissionData = ExpeditionGenerator.generate(
				data.missions_completed, data.expedition_serial, used_biomes)
		if expedition == null:
			return  # aucun biome disponible
		data.expeditions.append(expedition)


static func _mission_label(mission_id: StringName) -> String:
	for mission: MissionData in GameDatabase.get_all_missions():
		if mission.id == mission_id:
			return mission.display_name
	return String(mission_id)
