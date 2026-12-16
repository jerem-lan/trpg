extends Node
## Autoload "GameDatabase" : catalogue en lecture seule des définitions (.tres).
## À déclarer AVANT GameState dans la liste des autoloads.

const EQUIPMENT_DIR: String = "res://data/definitions/equipment"
const TECH_DIR: String = "res://data/definitions/techs"
const MISSION_DIR: String = "res://data/definitions/missions"
const CLASS_DIR: String = "res://data/definitions/classes"

var _equipment: Dictionary[StringName, EquipmentData] = {}
var _techs: Dictionary[StringName, TechData] = {}
var _missions: Dictionary[StringName, MissionData] = {}
var _classes: Dictionary[StringName, UnitClassData] = {}


func _ready() -> void:
	for res: Resource in _scan(EQUIPMENT_DIR):
		var eq: EquipmentData = res as EquipmentData
		if eq != null:
			_equipment[eq.id] = eq
	for res: Resource in _scan(TECH_DIR):
		var tech: TechData = res as TechData
		if tech != null:
			_techs[tech.id] = tech
	for res: Resource in _scan(MISSION_DIR):
		var mission: MissionData = res as MissionData
		if mission != null:
			_missions[mission.id] = mission
	for res: Resource in _scan(CLASS_DIR):
		var unit_class: UnitClassData = res as UnitClassData
		if unit_class != null:
			_classes[unit_class.id] = unit_class


func get_equipment(id: StringName) -> EquipmentData:
	return _equipment.get(id) as EquipmentData


func get_tech(id: StringName) -> TechData:
	return _techs.get(id) as TechData


func get_mission(id: StringName) -> MissionData:
	return _missions.get(id) as MissionData


func get_all_equipment() -> Array[EquipmentData]:
	var out: Array[EquipmentData] = []
	out.assign(_equipment.values())
	return out


func get_all_techs() -> Array[TechData]:
	var out: Array[TechData] = []
	out.assign(_techs.values())
	return out


func get_all_missions() -> Array[MissionData]:
	var out: Array[MissionData] = []
	out.assign(_missions.values())
	return out


## Charge tous les .tres d'un dossier.
## ResourceLoader.list_directory (4.4+) gère aussi les projets exportés (remaps).
func _scan(dir_path: String) -> Array[Resource]:
	var out: Array[Resource] = []
	var files: PackedStringArray = ResourceLoader.list_directory(dir_path)
	if files.is_empty():
		push_warning("GameDatabase : dossier vide ou introuvable : %s" % dir_path)
		return out
	for file_name: String in files:
		if file_name.ends_with("/") or not file_name.ends_with(".tres"):
			continue
		var res: Resource = load(dir_path.path_join(file_name))
		if res != null:
			out.append(res)
	return out

func get_unit_class(id: StringName) -> UnitClassData:
	return _classes.get(id) as UnitClassData


func get_all_unit_classes() -> Array[UnitClassData]:
	var out: Array[UnitClassData] = []
	out.assign(_classes.values())
	return out
