@tool
extends EditorScript
## Terrain pixel art (à lancer UNE fois : Fichier -> Exécuter, Ctrl+Maj+X), après avoir copié
## le zip et laissé Godot importer les PNG.
##  1. assigne les textures de sol (res://art/terrain/<biome>_a.png / _b.png) aux biomes
##     plains, ruins et highlands ;
##  2. remplace la petite carte dessinée à la main de chaque mission d'histoire par une carte
##     GÉNÉRÉE plus grande (graine fixe : c'est toujours la même carte pour une mission).
##     Mission 1-2 : 3x3 morceaux (18x18 cases), ensuite 4x3 (24x18).
## Relancer ne détruit rien : les missions déjà passées en carte générée sont ignorées.
## Pour changer la taille d'une mission : ouvre son .tres -> Generated Map -> Chunks X / Y.

const BIOME_DIR: String = "res://data/definitions/biomes"
const MISSION_DIR: String = "res://data/definitions/missions"
const TERRAIN_DIR: String = "res://art/terrain"
const BIOME_IDS: Array[StringName] = [&"plains", &"ruins", &"highlands"]


func _run() -> void:
	var biomes: Dictionary[StringName, BiomeData] = {}
	for id: StringName in BIOME_IDS:
		var path: String = "%s/%s.tres" % [BIOME_DIR, id]
		var biome: BiomeData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as BiomeData
		if biome == null:
			push_warning("Biome introuvable : %s (lance d'abord tools/migrate_phase_b.gd)." % path)
			continue
		biome.ground_texture = _load_texture("%s/%s_a.png" % [TERRAIN_DIR, id])
		biome.ground_texture_alt = _load_texture("%s/%s_b.png" % [TERRAIN_DIR, id])
		ResourceSaver.save(biome, path)
		biomes[id] = biome
		print("Biome %s : texture de sol assignée." % id)

	for file_name: String in ResourceLoader.list_directory(MISSION_DIR):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var path: String = MISSION_DIR.path_join(clean)
		var mission: MissionData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as MissionData
		if mission == null or mission.kind != MissionData.Kind.STORY or mission.generated_map != null:
			continue
		var biome: BiomeData = biomes.get(mission.biome_id) as BiomeData
		if biome == null or biome.template_map == null:
			push_warning("Mission %s ignorée : biome '%s' introuvable." % [mission.id, mission.biome_id])
			continue
		var extraction: int = 0
		var terminals: int = 0
		for objective: ObjectiveData in mission.objectives:
			if objective.kind == ObjectiveData.Kind.EXTRACT:
				extraction = ExpeditionGenerator.EXTRACTION_SIZE
			elif objective.kind == ObjectiveData.Kind.INTERACT:
				terminals = ExpeditionGenerator.TERMINAL_COUNT
		var enemy_count: int = 0
		for spawn: EnemySpawn in mission.enemy_spawns:
			if spawn != null:
				enemy_count += spawn.count
		var size: Vector2i = Vector2i(3, 3) if mission.story_order <= 2 else Vector2i(4, 3)
		var map_seed: int = absi(String(mission.id).hash()) % 900000 + 1
		mission.generated_map = biome.make_map_params(size.x, size.y, extraction, terminals,
				maxi(12, enemy_count + 4), map_seed)
		ResourceSaver.save(mission, path)
		print("Mission %s : carte générée %dx%d morceaux (graine %d)." % [mission.id, size.x, size.y, map_seed])

	EditorInterface.get_resource_filesystem().scan()
	print("Terrain pixel art : terminé.")


func _load_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
