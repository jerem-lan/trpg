class_name DialogueService
extends RefCounted
## Cherche les dialogues à afficher. 100 % statique, aucune interface, aucun autoload.
##   res://data/definitions/dialogues/<id>.tres   (DialogueData)
## Pour ajouter un dialogue : déposer un fichier dans ce dossier. Les « déclencheurs » sont des états
## du jeu évalués par is_triggered().

const DIALOGUE_DIR: String = "res://data/definitions/dialogues"

static var _all: Array[DialogueData] = []
static var _loaded: bool = false


static func get_all() -> Array[DialogueData]:
	_ensure_loaded()
	return _all


## Relit le dossier (utile si tu ajoutes un dialogue pendant que le jeu tourne depuis l'éditeur).
static func reload() -> void:
	_loaded = false
	_ensure_loaded()


## Dialogues dont le déclencheur est vrai et qui n'ont pas encore été vus, dans l'ordre.
static func get_pending(data: SaveData) -> Array[DialogueData]:
	WorldService.ensure_initialized(data)
	var out: Array[DialogueData] = []
	for dialogue: DialogueData in get_all():
		if dialogue.id in data.seen_dialogue_ids:
			continue
		if is_triggered(data, dialogue):
			out.append(dialogue)
	return out


static func mark_seen(data: SaveData, dialogue: DialogueData) -> void:
	if not (dialogue.id in data.seen_dialogue_ids):
		data.seen_dialogue_ids.append(dialogue.id)


static func is_triggered(data: SaveData, dialogue: DialogueData) -> bool:
	if dialogue.requires_story != &"" and not (dialogue.requires_story in data.completed_story_ids):
		return false
	match dialogue.trigger:
		DialogueData.Trigger.GAME_START:
			return true
		DialogueData.Trigger.DAY_REACHED:
			return data.day >= dialogue.trigger_value
		DialogueData.Trigger.STORY_AVAILABLE:
			var active: MissionData = WorldService.get_active_story(data)
			return active != null and (dialogue.trigger_id == &"" or active.id == dialogue.trigger_id)
		DialogueData.Trigger.STORY_COMPLETED:
			return dialogue.trigger_id in data.completed_story_ids
		DialogueData.Trigger.AT_MISSION:
			var mission: MissionData = WorldService.get_pois(data).get(WorldService.party_hex(data)) as MissionData
			return mission != null and (dialogue.trigger_id == &"" or mission.id == dialogue.trigger_id)
		DialogueData.Trigger.BIOME_REACHED:
			if not WorldService.is_party_away(data):
				return false
			var terrain: int = WorldService.terrain_at(data.world_seed, WorldService.party_hex(data))
			return WorldService.BIOME_BY_TERRAIN.get(terrain, &"") == dialogue.trigger_id
		DialogueData.Trigger.OUTPOSTS_BUILT:
			var finished: int = 0
			for outpost: OutpostState in data.outposts:
				if outpost.is_active():
					finished += 1
			return finished >= dialogue.trigger_value
		DialogueData.Trigger.MISSIONS_DONE:
			return data.missions_completed >= dialogue.trigger_value
		DialogueData.Trigger.BUILDING_BUILT:
			for building: BuildingState in data.buildings:
				if building.building_id == dialogue.trigger_id and building.level > 0:
					return true
			return false
	return false


## Remplace les mots spéciaux d'une réplique.
static func format_text(text: String, data: SaveData) -> String:
	var chief_name: String = "le chef d'équipe"
	var party: Array[UnitData] = WorldService.get_party_units(data)
	if not party.is_empty():
		chief_name = party[0].display_name
	return text.replace("{chef}", chief_name).replace("{jour}", str(data.day))


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_all.clear()
	for file_name: String in ResourceLoader.list_directory(DIALOGUE_DIR):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var dialogue: DialogueData = load(DIALOGUE_DIR.path_join(clean)) as DialogueData
		if dialogue != null and dialogue.id != &"":
			_all.append(dialogue)
	_all.sort_custom(func(a: DialogueData, b: DialogueData) -> bool:
		if a.order != b.order:
			return a.order < b.order
		return String(a.id) < String(b.id))
