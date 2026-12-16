class_name ContentLibrary
extends RefCounted
## Accès à la bibliothèque de contenu : créatures et biomes, un fichier .tres chacun.
##   res://data/definitions/enemies/<id>.tres   (EnemyData)
##   res://data/definitions/biomes/<id>.tres    (BiomeData)
## Pour ajouter une créature ou un biome : déposer le fichier dans le dossier, rien d'autre.
## 100 % statique : aucun autoload à ajouter.

const ENEMY_DIR: String = "res://data/definitions/enemies"
const BIOME_DIR: String = "res://data/definitions/biomes"
const BUILDING_DIR: String = "res://data/definitions/buildings"

static var _enemies: Dictionary[StringName, EnemyData] = {}
static var _biomes: Dictionary[StringName, BiomeData] = {}
static var _buildings: Dictionary[StringName, BuildingData] = {}
static var _loaded: bool = false


static func get_enemy(id: StringName) -> EnemyData:
	_ensure_loaded()
	return _enemies.get(id) as EnemyData


static func get_all_enemies() -> Array[EnemyData]:
	_ensure_loaded()
	var out: Array[EnemyData] = []
	out.assign(_enemies.values())
	return out


static func get_biome(id: StringName) -> BiomeData:
	_ensure_loaded()
	return _biomes.get(id) as BiomeData


static func get_all_biomes() -> Array[BiomeData]:
	_ensure_loaded()
	var out: Array[BiomeData] = []
	out.assign(_biomes.values())
	return out


static func get_building(id: StringName) -> BuildingData:
	_ensure_loaded()
	return _buildings.get(id) as BuildingData


static func get_all_buildings() -> Array[BuildingData]:
	_ensure_loaded()
	var out: Array[BuildingData] = []
	out.assign(_buildings.values())
	out.sort_custom(func(a: BuildingData, b: BuildingData) -> bool:
		return a.display_name < b.display_name)
	return out


## Biomes accessibles aux expéditions pour ce nombre de missions réussies.
static func get_biomes_for_progress(missions_completed: int) -> Array[BiomeData]:
	var out: Array[BiomeData] = []
	for biome: BiomeData in get_all_biomes():
		if biome.template_map != null and missions_completed >= biome.min_missions_completed:
			out.append(biome)
	return out


## Force une relecture des dossiers (utile aux outils de l'éditeur).
static func reload() -> void:
	_loaded = false
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_enemies.clear()
	_biomes.clear()
	_buildings.clear()
	for res: Resource in _scan(ENEMY_DIR):
		var enemy: EnemyData = res as EnemyData
		if enemy != null and enemy.id != &"":
			_enemies[enemy.id] = enemy
	for res: Resource in _scan(BUILDING_DIR):
		var building: BuildingData = res as BuildingData
		if building != null and building.id != &"":
			_buildings[building.id] = building
	for res: Resource in _scan(BIOME_DIR):
		var biome: BiomeData = res as BiomeData
		if biome != null and biome.id != &"":
			_biomes[biome.id] = biome


static func _scan(dir: String) -> Array[Resource]:
	var out: Array[Resource] = []
	for file_name: String in ResourceLoader.list_directory(dir):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var res: Resource = load(dir.path_join(clean))
		if res != null:
			out.append(res)
	return out
