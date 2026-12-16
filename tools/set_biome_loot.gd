@tool
extends EditorScript
## Donne une identité de butin à chaque biome (à lancer une fois : Fichier -> Exécuter).
## Règle aussi le danger de la récolte (plaines 0,8 / ruines 1,0 / hauts plateaux 1,3).
## Plaines : beaucoup de nourriture (gibier). Ruines : de la pierre. Hauts plateaux : surtout de la pierre.
## Tu peux ensuite ajuster loot_wood / loot_stone / loot_food dans chaque fichier de biome.

const BIOME_DIR: String = "res://data/definitions/biomes"
const WEIGHTS: Dictionary = {
	&"plains": [0.3, 0.2, 0.5, 0.8],
	&"ruins": [0.25, 0.5, 0.25, 1.0],
	&"highlands": [0.2, 0.6, 0.2, 1.3],
}


func _run() -> void:
	for id: StringName in WEIGHTS:
		var path: String = "%s/%s.tres" % [BIOME_DIR, id]
		var biome: BiomeData = load(path) as BiomeData
		if biome == null:
			push_warning("Biome introuvable : %s" % path)
			continue
		var row: Array = WEIGHTS[id]
		biome.loot_wood = row[0]
		biome.loot_stone = row[1]
		biome.loot_food = row[2]
		biome.gather_danger = row[3]
		ResourceSaver.save(biome, path)
		print("Butin réglé pour ", id)
