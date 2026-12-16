@tool
extends EditorScript
## Crée les bâtiments de départ dans res://data/definitions/buildings/ (Fichier -> Exécuter).
## Les fichiers déjà présents ne sont PAS écrasés (passe OVERWRITE à true pour les régénérer).
## Pour ajouter un bâtiment : duplique un fichier .tres, change id, nom, couleur, niveaux.

const DIR: String = "res://data/definitions/buildings"
const OVERWRITE: bool = false


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)

	_save(&"housing", "Habitations", "Logements pour les colons : la population peut grandir si elle mange à sa faim.",
			Color(0.75, 0.55, 0.35), 3, [
		_level({&"wood": 60, &"stone": 20}, 2, 2, {&"housing": 4}),
		_level({&"wood": 110, &"stone": 50}, 3, 2, {&"housing": 8}),
		_level({&"wood": 180, &"stone": 90}, 4, 3, {&"housing": 12}),
	])
	_save(&"barracks", "Caserne", "Entraînement et équipement : plus de soldats peuvent partir en mission.",
			Color(0.35, 0.5, 0.75), 1, [
		_level({&"wood": 80, &"stone": 60}, 4, 3, {&"squad_size": 1}),
		_level({&"wood": 160, &"stone": 120}, 5, 3, {&"squad_size": 2}),
	])
	_save(&"infirmary", "Infirmerie", "Les blessés guérissent plus vite.",
			Color(0.85, 0.85, 0.9), 1, [
		_level({&"wood": 50, &"stone": 40}, 3, 2, {&"heal_days": 1}),
		_level({&"wood": 100, &"stone": 80}, 4, 2, {&"heal_days": 2}),
	])
	_save(&"farm", "Ferme", "Cultures et élevage : produit de la nourriture chaque jour.",
			Color(0.6, 0.75, 0.3), 2, [
		_level({&"wood": 40, &"stone": 10}, 2, 2, {&"food_per_day": 4}),
		_level({&"wood": 80, &"stone": 40}, 3, 2, {&"food_per_day": 8}),
	])
	_save(&"sawmill", "Scierie", "Des bûcherons abattent les arbres alentour : du bois chaque jour.",
			Color(0.55, 0.4, 0.25), 2, [
		_level({&"wood": 30, &"stone": 20}, 2, 2, {&"wood_per_day": 6}),
		_level({&"wood": 70, &"stone": 50}, 3, 2, {&"wood_per_day": 12}),
	])
	_save(&"quarry", "Carrière", "On extrait la pierre du sol : de la pierre chaque jour.",
			Color(0.5, 0.5, 0.55), 2, [
		_level({&"wood": 40, &"stone": 10}, 2, 2, {&"stone_per_day": 5}),
		_level({&"wood": 80, &"stone": 40}, 3, 2, {&"stone_per_day": 10}),
	])

	EditorInterface.get_resource_filesystem().scan()
	print("Bâtiments générés dans ", DIR)


func _level(cost: Dictionary, days: int, workers: int, effects: Dictionary) -> BuildingLevel:
	var level: BuildingLevel = BuildingLevel.new()
	level.cost = cost
	level.build_days = days
	level.workers = workers
	level.effects = effects
	return level


func _save(id: StringName, label: String, description: String, color: Color, max_count: int,
		levels: Array[BuildingLevel]) -> void:
	var path: String = "%s/%s.tres" % [DIR, id]
	if FileAccess.file_exists(path) and not OVERWRITE:
		return
	var building: BuildingData = BuildingData.new()
	building.id = id
	building.display_name = label
	building.description = description
	building.color = color
	building.max_count = max_count
	building.levels = levels
	ResourceSaver.save(building, path)
