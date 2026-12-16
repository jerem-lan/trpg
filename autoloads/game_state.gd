extends Node
## Autoload "GameState" : source de vérité unique de la partie.
## Aucune référence à l'UI ni aux scènes : l'UI écoute les signaux et appelle ces méthodes.

## Ressources, colons ou jour modifiés (une seule alerte pour tout l'état de la colonie).
signal colony_changed()
signal day_changed(new_day: int)
signal inventory_changed()
signal roster_changed()
signal unit_changed(unit_id: StringName)
signal tech_unlocked(tech_id: StringName)
signal mission_started(mission: MissionData)
signal mission_resolved(result: MissionResult)

## 3 emplacements de sauvegarde : user://save_slot_1.tres … save_slot_3.tres.
const SLOT_COUNT: int = 3
const SLOT_PATH_FORMAT: String = "user://save_slot_%d.tres"
## Ancienne sauvegarde unique (avant la Phase A) : migrée vers l'emplacement 1.
const LEGACY_SAVE_PATH: String = "user://savegame.tres"
const MAX_SQUAD_SIZE: int = 4

## --- Règle des PV : passer à true pour des PV persistants entre missions ---
const PERSIST_HP: bool = false
## Soin passif des unités restées à la caserne (si PERSIST_HP).
const PASSIVE_HEAL_PER_MISSION: int = 3
## Soin complet payant au Hub (si PERSIST_HP), en « points » (voir Economy.cost_from_points).
const HEAL_COST_CREDITS: int = 20

const STARTING_CLASSES: Array[StringName] = [&"assault", &"sniper", &"medic"]
const STARTING_INVENTORY: Dictionary = {
	&"rifle_basic": 2,
	&"sniper_rifle": 1,
	&"pistol": 2,
	&"medkit": 2,
}
const CALLSIGNS: Array[String] = [
	"Vega", "Rook", "Sable", "Onyx", "Echo", "Lynx", "Kestrel", "Nova", "Ash", "Cobalt",
]

## État persistant (sauvegardé).
var data: SaveData = SaveData.new()

## État de transit Hub -> Combat (non sauvegardé).
var current_mission: MissionData = null
var current_squad_ids: Array[StringName] = []
var last_result: MissionResult = null
## Butin converti en ressources du dernier combat (pour le rapport du Hub).
var last_loot: Dictionary = {}
## Événements des jours écoulés (guérisons, famine...), lus puis vidés par le Hub.
var day_events: PackedStringArray = PackedStringArray()

## Emplacement de la partie en cours (0 à SLOT_COUNT - 1), -1 si aucun.
var current_slot: int = -1


func _ready() -> void:
	_migrate_legacy_save()
	# Lancement direct d'une scène (F6) : on reprend la sauvegarde la plus récente.
	if not load_game(get_latest_slot()):
		new_game(0)


# ============================================================================
# Partie / sauvegarde (3 emplacements)
# ============================================================================

## Démarre une partie neuve dans l'emplacement donné (non écrite sur disque avant la 1re sauvegarde).
func new_game(slot: int = -1) -> void:
	if slot >= 0:
		current_slot = clampi(slot, 0, SLOT_COUNT - 1)
	data = SaveData.new()
	data.day = 1
	data.expedition_refresh_day = 1
	data.colonists = ColonyRules.STARTING_COLONISTS
	for resource_id: StringName in ColonyRules.STARTING_RESOURCES:
		data.resources[resource_id] = ColonyRules.STARTING_RESOURCES[resource_id]
	for equipment_id: StringName in STARTING_INVENTORY:
		data.inventory[equipment_id] = STARTING_INVENTORY[equipment_id]
	for class_id: StringName in STARTING_CLASSES:
		_create_unit(class_id)
	CampaignService.refill_expeditions(data)
	current_mission = null
	current_squad_ids.clear()
	last_result = null
	last_loot = {}
	day_events = PackedStringArray()
	_emit_all()


static func slot_path(slot: int) -> String:
	return SLOT_PATH_FORMAT % (slot + 1)


func has_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT and FileAccess.file_exists(slot_path(slot))


func has_any_save() -> bool:
	return get_latest_slot() >= 0


## Emplacement de la sauvegarde la plus récente, -1 s'il n'y en a aucune.
func get_latest_slot() -> int:
	var best: int = -1
	var best_time: int = -1
	for slot: int in SLOT_COUNT:
		var info: Dictionary = get_slot_info(slot)
		if info["exists"] and int(info["saved_unix"]) > best_time:
			best = slot
			best_time = int(info["saved_unix"])
	return best


## Résumé d'un emplacement pour les menus : exists, day, colonists, missions, units, saved_unix.
func get_slot_info(slot: int) -> Dictionary:
	var info: Dictionary = {
		"exists": false, "day": 1, "colonists": 0,
		"missions": 0, "units": 0, "saved_unix": 0,
	}
	if not has_slot(slot):
		return info
	var loaded: SaveData = _read_slot(slot)
	if loaded == null:
		return info
	info["exists"] = true
	info["day"] = loaded.day
	info["colonists"] = loaded.colonists
	info["missions"] = loaded.missions_completed
	info["units"] = loaded.roster.size()
	info["saved_unix"] = loaded.saved_unix
	return info


func delete_slot(slot: int) -> void:
	if has_slot(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path(slot)))


## Un .tres chargé peut contenir du script : acceptable pour une sauvegarde locale,
## mais n'importe jamais de sauvegardes de sources non fiables sans validation.
func save_game() -> Error:
	if current_slot < 0 or current_slot >= SLOT_COUNT:
		return ERR_UNCONFIGURED
	data.saved_unix = int(Time.get_unix_time_from_system())
	return ResourceSaver.save(data, slot_path(current_slot))


## Charge l'emplacement donné (par défaut : l'emplacement courant).
func load_game(slot: int = -1) -> bool:
	if slot < 0:
		slot = current_slot
	var loaded: SaveData = _read_slot(slot)
	if loaded == null:
		return false
	data = loaded
	CampaignService.refill_expeditions(data)  # anciennes sauvegardes : aucune expédition
	current_slot = slot
	current_mission = null
	current_squad_ids.clear()
	last_result = null
	last_loot = {}
	day_events = PackedStringArray()
	_emit_all()
	return true


func _read_slot(slot: int) -> SaveData:
	if not has_slot(slot):
		return null
	var loaded: SaveData = ResourceLoader.load(
			slot_path(slot), "", ResourceLoader.CACHE_MODE_IGNORE) as SaveData
	if loaded == null or loaded.version != SaveData.CURRENT_VERSION:
		push_warning("GameState : emplacement %d illisible ou obsolète." % (slot + 1))
		return null
	return loaded


## Reprend l'ancienne sauvegarde unique dans l'emplacement 1 (une seule fois).
func _migrate_legacy_save() -> void:
	if not FileAccess.file_exists(LEGACY_SAVE_PATH) or has_slot(0):
		return
	DirAccess.copy_absolute(
			ProjectSettings.globalize_path(LEGACY_SAVE_PATH),
			ProjectSettings.globalize_path(slot_path(0)))


## Abandon / retour au menu en plein combat : la mission en cours est oubliée.
func cancel_mission() -> void:
	current_mission = null
	current_squad_ids.clear()


func _emit_all() -> void:
	colony_changed.emit()
	inventory_changed.emit()
	roster_changed.emit()


# ============================================================================
# Ressources
# ============================================================================

func get_amount(resource_id: StringName) -> int:
	return int(data.resources.get(resource_id, 0))


func can_afford_cost(cost: Dictionary) -> bool:
	for resource_id: StringName in cost:
		if get_amount(resource_id) < int(cost[resource_id]):
			return false
	return true


func spend_cost(cost: Dictionary) -> bool:
	if not can_afford_cost(cost):
		return false
	for resource_id: StringName in cost:
		data.resources[resource_id] = get_amount(resource_id) - int(cost[resource_id])
	colony_changed.emit()
	return true


func add_amounts(amounts: Dictionary) -> void:
	for resource_id: StringName in amounts:
		data.resources[resource_id] = get_amount(resource_id) + int(amounts[resource_id])
	colony_changed.emit()


## Prix exprimé en « points » (anciens crédits) : converti en bois + pierre ; `rare` en plus.
func can_afford(points: int, rare: int = 0) -> bool:
	return can_afford_cost(Economy.cost_from_points(points, rare))


func spend(points: int, rare: int = 0) -> bool:
	return spend_cost(Economy.cost_from_points(points, rare))


## Jours de nourriture restants au rythme actuel (999 si personne à nourrir).
@warning_ignore("integer_division")
func get_food_days_left() -> int:
	var per_day: int = data.colonists * ColonyRules.FOOD_PER_COLONIST_PER_DAY
	if per_day <= 0:
		return 999
	return get_amount(Economy.FOOD) / per_day


# ============================================================================
# Base : bâtiments et leurs effets
# ============================================================================

## Soldats par mission : valeur de base + bonus de la Caserne.
func get_max_squad_size() -> int:
	return MAX_SQUAD_SIZE + BaseService.get_effect(data, &"squad_size")


## Population maximale : logements de base + Habitations.
func get_colonist_capacity() -> int:
	return ColonyRules.BASE_HOUSING + BaseService.get_effect(data, &"housing")


## Colons non mobilisés par des travaux.
func get_free_colonists() -> int:
	return BaseService.get_free_colonists(data)


## Jours de convalescence : durée de base réduite par l'Infirmerie (1 jour minimum).
func get_wound_recovery_days() -> int:
	return maxi(1, ColonyRules.WOUND_RECOVERY_DAYS - BaseService.get_effect(data, &"heal_days"))


func build(building_id: StringName, plot: int) -> bool:
	if not BaseService.start_build(data, building_id, plot):
		return false
	colony_changed.emit()
	return true


## Envoie des colons récolter dans un biome (voir GatherService).
func start_gathering(biome_id: StringName, colonists: int, days: int, focus: StringName) -> bool:
	if not GatherService.start(data, biome_id, colonists, days, focus):
		return false
	colony_changed.emit()
	return true


func upgrade_building(plot: int) -> bool:
	if not BaseService.start_upgrade(data, plot):
		return false
	colony_changed.emit()
	return true


# ============================================================================
# Temps
# ============================================================================

## Fait passer `count` jours : guérisons, nourriture, famine, renouvellement des expéditions.
## Les événements sont ajoutés à day_events pour être affichés par le Hub.
func advance_days(count: int) -> void:
	for i: int in maxi(count, 0):
		data.day += 1
		_run_daily_tick()
	var food_per_day: int = data.colonists * ColonyRules.FOOD_PER_COLONIST_PER_DAY
	if data.colonists > 0 and get_amount(Economy.FOOD) > 0 \
			and get_food_days_left() < ColonyRules.LOW_FOOD_WARNING_DAYS:
		day_events.append("Provisions basses : %d jour(s) de nourriture restant(s) (%d / jour)."
				% [get_food_days_left(), food_per_day])
	colony_changed.emit()
	roster_changed.emit()
	day_changed.emit(data.day)


func _run_daily_tick() -> void:
	# Travaux puis production des bâtiments.
	day_events.append_array(BaseService.tick_construction(data))
	day_events.append_array(GatherService.tick_day(data))
	day_events.append_array(WorldService.tick_outposts(data))
	var production: Dictionary = BaseService.get_daily_production(data)
	for resource_id: StringName in production:
		data.resources[resource_id] = get_amount(resource_id) + int(production[resource_id])
	# Les blessés guérissent.
	for unit: UnitData in data.roster:
		if unit.status == UnitData.Status.WOUNDED:
			# Sur le terrain, la guérison est plus lente (la colonie a l'infirmerie).
			if WorldService.is_unit_in_field(data, unit.id) \
					and data.day % WorldService.FIELD_HEAL_EVERY_N_DAYS != 0:
				continue
			unit.recovery_missions -= 1  # ce compteur compte maintenant des JOURS
			if unit.recovery_missions <= 0:
				unit.recovery_missions = 0
				unit.status = UnitData.Status.ACTIVE
				day_events.append("%s est rétabli." % unit.display_name)
	# La colonie mange.
	var need: int = data.colonists * ColonyRules.FOOD_PER_COLONIST_PER_DAY
	var food: int = get_amount(Economy.FOOD)
	var starved: bool = food < need
	if not starved:
		data.resources[Economy.FOOD] = food - need
		# La colonie mange à sa faim : elle peut s'agrandir si elle a de la place.
		if data.colonists < get_colonist_capacity() and data.day % ColonyRules.COLONIST_GROWTH_DAYS == 0:
			data.colonists += 1
			day_events.append("Un nouveau colon rejoint la colonie.")
	else:
		data.resources[Economy.FOOD] = 0
		var lost: int = mini(ColonyRules.STARVATION_COLONIST_LOSS, data.colonists)
		if lost > 0:
			data.colonists -= lost
			day_events.append("Famine : %d colon(s) perdu(s) (jour %d)." % [lost, data.day])
	if CampaignService.on_day_passed(data):
		day_events.append("De nouvelles expéditions sont disponibles.")


# ============================================================================
# Roster
# ============================================================================

func get_unit(unit_id: StringName) -> UnitData:
	for unit: UnitData in data.roster:
		if unit.id == unit_id:
			return unit
	return null


## Unités vivantes (actives ou blessées), pour l'affichage de la caserne.
func get_living_units() -> Array[UnitData]:
	var out: Array[UnitData] = []
	for unit: UnitData in data.roster:
		if unit.status != UnitData.Status.DEAD:
			out.append(unit)
	return out


func get_deployable_units() -> Array[UnitData]:
	var out: Array[UnitData] = []
	for unit: UnitData in data.roster:
		if unit.is_deployable():
			out.append(unit)
	return out


## Coût de recrutement : un colon (voir ColonyRules.RECRUIT_COLONISTS) + ce matériau rare.
func get_recruit_cost(class_id: StringName) -> Dictionary:
	var unit_class: UnitClassData = GameDatabase.get_unit_class(class_id)
	if unit_class == null:
		return {}
	var rare: int = maxi(ColonyRules.RECRUIT_MIN_RARE,
			roundi(unit_class.recruit_cost * ColonyRules.RECRUIT_RARE_RATIO))
	return {Economy.RARE: rare}


## "" si le recrutement est possible, sinon la raison.
func get_recruit_block_reason(class_id: StringName) -> String:
	if GameDatabase.get_unit_class(class_id) == null:
		return "Classe inconnue."
	if not BaseService.has_building(data, &"barracks"):
		return "Construisez une Caserne."
	if get_free_colonists() < ColonyRules.RECRUIT_COLONISTS:
		return "Aucun colon libre."
	if not can_afford_cost(get_recruit_cost(class_id)):
		return "Matériau rare insuffisant."
	return ""


## Un colon devient soldat. Retourne null si le recrutement est impossible.
func recruit_unit(class_id: StringName) -> UnitData:
	if get_recruit_block_reason(class_id) != "":
		return null
	spend_cost(get_recruit_cost(class_id))
	data.colonists -= ColonyRules.RECRUIT_COLONISTS
	var unit: UnitData = _create_unit(class_id)
	colony_changed.emit()
	roster_changed.emit()
	return unit


func _create_unit(class_id: StringName) -> UnitData:
	var index: int = data.next_unit_id
	data.next_unit_id += 1
	var unit: UnitData = UnitData.new()
	unit.id = StringName("unit_%d" % data.next_unit_id)
	unit.display_name = _make_callsign(index)
	unit.class_id = class_id

	var unit_class: UnitClassData = GameDatabase.get_unit_class(class_id)
	if unit_class != null and unit_class.base_stats != null:
		unit.base_stats = unit_class.base_stats.copy()
	else:
		push_warning("GameState : classe inconnue '%s', stats par défaut." % class_id)
		unit.base_stats = UnitStats.make_recruit()

	data.roster.append(unit)
	if unit_class != null:
		equip(unit.id, unit_class.default_weapon_id)  # sans effet si plus de stock
	return unit


func _make_callsign(index: int) -> String:
	var callsign: String = CALLSIGNS[index % CALLSIGNS.size()]
	@warning_ignore("integer_division")
	var cycle: int = index / CALLSIGNS.size()
	return callsign if cycle == 0 else "%s-%d" % [callsign, cycle + 1]


func _get_growth(unit: UnitData) -> UnitStats:
	var unit_class: UnitClassData = GameDatabase.get_unit_class(unit.class_id)
	if unit_class != null and unit_class.growth_per_level != null:
		return unit_class.growth_per_level
	return UnitStats.new()


# ============================================================================
# Inventaire & équipement
# ============================================================================

## Un équipement est débloqué s'il l'est par défaut ou si une tech le débloque.
func is_equipment_unlocked(equipment: EquipmentData) -> bool:
	if equipment.unlocked_by_default:
		return true
	for tech_id: StringName in data.unlocked_tech_ids:
		var tech: TechData = GameDatabase.get_tech(tech_id)
		if tech == null:
			continue
		for effect: TechEffect in tech.effects:
			if effect.type == TechEffect.Type.UNLOCK_EQUIPMENT \
					and effect.equipment_id == equipment.id:
				return true
	return false


func get_unlocked_equipment(slot: EquipmentData.Slot) -> Array[EquipmentData]:
	var out: Array[EquipmentData] = []
	for equipment: EquipmentData in GameDatabase.get_all_equipment():
		if equipment.slot == slot and is_equipment_unlocked(equipment):
			out.append(equipment)
	return out


## Quantité totale possédée (portée + en réserve).
func get_owned_count(equipment_id: StringName) -> int:
	return data.inventory.get(equipment_id, 0)


## Quantité actuellement portée par des unités vivantes.
func get_equipped_count(equipment_id: StringName) -> int:
	var count: int = 0
	for unit: UnitData in data.roster:
		if unit.status == UnitData.Status.DEAD:
			continue
		if unit.weapon_id == equipment_id:
			count += 1
		if unit.gadget_id == equipment_id:
			count += 1
	return count


## Quantité disponible en réserve (équipable).
func get_free_count(equipment_id: StringName) -> int:
	return get_owned_count(equipment_id) - get_equipped_count(equipment_id)


func add_equipment(equipment_id: StringName, quantity: int = 1) -> void:
	data.inventory[equipment_id] = get_owned_count(equipment_id) + quantity
	inventory_changed.emit()


func buy_equipment(equipment_id: StringName, quantity: int = 1) -> bool:
	var equipment: EquipmentData = GameDatabase.get_equipment(equipment_id)
	if equipment == null or quantity <= 0 or not is_equipment_unlocked(equipment):
		return false
	if not spend(equipment.cost_credits * quantity):
		return false
	add_equipment(equipment_id, quantity)
	return true


func can_equip(unit: UnitData, equipment: EquipmentData) -> bool:
	if unit == null or equipment == null or unit.status == UnitData.Status.DEAD:
		return false
	if not is_equipment_unlocked(equipment):
		return false
	if not equipment.allowed_class_ids.is_empty() \
			and not (unit.class_id in equipment.allowed_class_ids):
		return false
	return true


## Équipe un objet depuis la réserve. L'ancien objet du slot retourne en réserve.
func equip(unit_id: StringName, equipment_id: StringName) -> bool:
	var unit: UnitData = get_unit(unit_id)
	var equipment: EquipmentData = GameDatabase.get_equipment(equipment_id)
	if not can_equip(unit, equipment):
		return false
	if _get_equipped_id(unit, equipment.slot) == equipment_id:
		return true  # déjà équipé
	if get_free_count(equipment_id) <= 0:
		return false
	_set_equipped_id(unit, equipment.slot, equipment_id)
	unit_changed.emit(unit_id)
	inventory_changed.emit()
	return true


func unequip(unit_id: StringName, slot: EquipmentData.Slot) -> void:
	var unit: UnitData = get_unit(unit_id)
	if unit == null:
		return
	_set_equipped_id(unit, slot, &"")
	unit_changed.emit(unit_id)
	inventory_changed.emit()


func _get_equipped_id(unit: UnitData, slot: EquipmentData.Slot) -> StringName:
	return unit.weapon_id if slot == EquipmentData.Slot.WEAPON else unit.gadget_id


func _set_equipped_id(unit: UnitData, slot: EquipmentData.Slot, equipment_id: StringName) -> void:
	match slot:
		EquipmentData.Slot.WEAPON:
			unit.weapon_id = equipment_id
		EquipmentData.Slot.GADGET:
			unit.gadget_id = equipment_id


## Équipement perdu à la mort de l'unité : retiré du stock.
func _lose_equipment(unit: UnitData) -> void:
	for equipment_id: StringName in [unit.weapon_id, unit.gadget_id]:
		if equipment_id != &"":
			data.inventory[equipment_id] = maxi(get_owned_count(equipment_id) - 1, 0)
	unit.weapon_id = &""
	unit.gadget_id = &""


# ============================================================================
# R&D
# ============================================================================

func has_tech(tech_id: StringName) -> bool:
	return tech_id in data.unlocked_tech_ids


func can_research(tech: TechData) -> bool:
	if tech == null or has_tech(tech.id):
		return false
	for prerequisite: StringName in tech.prerequisites:
		if not has_tech(prerequisite):
			return false
	return can_afford(tech.cost_credits, tech.cost_materials)


func research(tech_id: StringName) -> bool:
	var tech: TechData = GameDatabase.get_tech(tech_id)
	if not can_research(tech):
		return false
	spend(tech.cost_credits, tech.cost_materials)
	data.unlocked_tech_ids.append(tech_id)
	tech_unlocked.emit(tech_id)
	roster_changed.emit()  # les stats effectives de toutes les unités ont changé
	return true


# ============================================================================
# Stats effectives & PV (le pont entre Hub et Combat)
# ============================================================================

## Stats finales en combat = base + équipement + bonus de toutes les techs.
## Retourne une COPIE : la modifier n'affecte ni l'unité ni les définitions.
func get_effective_stats(unit: UnitData) -> UnitStats:
	var result: UnitStats = unit.base_stats.copy()

	for equipment_id: StringName in [unit.weapon_id, unit.gadget_id]:
		if equipment_id == &"":
			continue
		var equipment: EquipmentData = GameDatabase.get_equipment(equipment_id)
		if equipment != null:
			result.add_stats(equipment.stat_bonus)

	for tech_id: StringName in data.unlocked_tech_ids:
		var tech: TechData = GameDatabase.get_tech(tech_id)
		if tech == null:
			continue
		for effect: TechEffect in tech.effects:
			if effect.type == TechEffect.Type.STAT_BONUS:
				result.add_stat(effect.stat, effect.value)

	return result


## PV de départ d'une unité en combat (lu par le BattleManager).
func get_starting_hp(unit: UnitData) -> int:
	var max_hp: int = get_effective_stats(unit).max_hp
	if not PERSIST_HP or unit.current_hp == UnitData.HP_UNSET:
		return max_hp
	return clampi(unit.current_hp, 1, max_hp)


## Soin complet payant au Hub (utile seulement si PERSIST_HP).
func heal_unit(unit_id: StringName) -> bool:
	var unit: UnitData = get_unit(unit_id)
	if unit == null or unit.current_hp == UnitData.HP_UNSET:
		return false
	if not spend(HEAL_COST_CREDITS):
		return false
	unit.current_hp = UnitData.HP_UNSET
	unit_changed.emit(unit_id)
	return true


# ============================================================================
# Missions : transit Hub -> Combat -> Hub
# ============================================================================

## Valide l'escouade et prépare le transit. Le changement de scène reste côté Hub.
func begin_mission(mission: MissionData, squad_ids: Array[StringName]) -> bool:
	if mission == null or squad_ids.is_empty():
		return false
	if squad_ids.size() > mini(mission.max_squad_size, get_max_squad_size()):
		return false
	for unit_id: StringName in squad_ids:
		var unit: UnitData = get_unit(unit_id)
		if unit == null or not unit.is_deployable():
			return false
	current_mission = mission
	current_squad_ids = squad_ids.duplicate()
	last_result = null
	mission_started.emit(mission)
	return true


func get_current_squad() -> Array[UnitData]:
	var out: Array[UnitData] = []
	for unit_id: StringName in current_squad_ids:
		var unit: UnitData = get_unit(unit_id)
		if unit != null:
			out.append(unit)
	return out


## Applique le rapport de combat : butin, XP, PV, pertes, blessures, puis sauvegarde auto.
func apply_mission_result(result: MissionResult) -> void:
	last_result = result
	var finished_mission: MissionData = current_mission

	# Mission de secours : on règle le sort des colons AVANT que les jours (et le délai) ne passent.
	if finished_mission != null and finished_mission.kind == MissionData.Kind.RESCUE:
		day_events.append_array(GatherService.resolve_rescue(data, finished_mission, result.victory))

	# Les jours de la mission passent d'abord (guérisons, nourriture), puis les nouvelles blessures.
	advance_days(finished_mission.duration_days if finished_mission != null else 1)

	for unit: UnitData in data.roster:
		# Soin passif des unités restées à la caserne.
		if PERSIST_HP and unit.current_hp != UnitData.HP_UNSET \
				and not (unit.id in current_squad_ids):
			unit.current_hp += PASSIVE_HEAL_PER_MISSION
			if unit.current_hp >= get_effective_stats(unit).max_hp:
				unit.current_hp = UnitData.HP_UNSET

	last_loot = Economy.loot_for(result, finished_mission)
	add_amounts(last_loot)

	for unit_id: StringName in result.xp_by_unit:
		var unit: UnitData = get_unit(unit_id)
		if unit != null:
			unit.add_xp(result.xp_by_unit[unit_id], _get_growth(unit))
			unit.missions_done += 1
	for unit_id: StringName in result.kills_by_unit:
		var unit: UnitData = get_unit(unit_id)
		if unit != null:
			unit.kills += result.kills_by_unit[unit_id]

	if PERSIST_HP:
		for unit_id: StringName in result.hp_by_unit:
			var unit: UnitData = get_unit(unit_id)
			if unit != null:
				unit.current_hp = result.hp_by_unit[unit_id]

	for unit_id: StringName in result.wounded_unit_ids:
		var unit: UnitData = get_unit(unit_id)
		if unit != null and unit.status == UnitData.Status.ACTIVE:
			unit.status = UnitData.Status.WOUNDED
			unit.recovery_missions = get_wound_recovery_days()  # en jours
	for unit_id: StringName in result.killed_unit_ids:
		var unit: UnitData = get_unit(unit_id)
		if unit != null:
			_lose_equipment(unit)
			unit.status = UnitData.Status.DEAD

	if result.victory:
		data.missions_completed += 1

	# Progression : mission d'histoire accomplie, expédition consommée, nouvelles expéditions.
	CampaignService.on_mission_resolved(data, finished_mission, result)

	current_mission = null
	current_squad_ids.clear()

	inventory_changed.emit()
	roster_changed.emit()
	mission_resolved.emit(result)
	save_game()
