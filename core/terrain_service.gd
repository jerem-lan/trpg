class_name TerrainService
extends RefCounted
## Sol pixel art des biomes et cartes d'histoire générées. Tout est automatique : aucune
## configuration dans l'éditeur n'est nécessaire (les textures sont cherchées dans
## res://art/terrain/<biome>_a.png et <biome>_b.png si le biome n'en définit pas).

const TERRAIN_DIR: String = "res://art/terrain"
const DEFAULT_BIOME: StringName = &"plains"


## Donne à la carte le sol du biome (sauf si la carte a déjà ses propres textures).
static func apply_ground(map: BattleMap, biome_id: StringName) -> void:
	if map == null or map.ground_texture != null:
		return
	var id: StringName = biome_id if biome_id != &"" else DEFAULT_BIOME
	var biome: BiomeData = ContentLibrary.get_biome(id)
	var main_texture: Texture2D = biome.ground_texture if biome != null else null
	var alt_texture: Texture2D = biome.ground_texture_alt if biome != null else null
	if main_texture == null:
		main_texture = _load("%s/%s_a.png" % [TERRAIN_DIR, id])
		alt_texture = _load("%s/%s_b.png" % [TERRAIN_DIR, id])
	map.ground_texture = main_texture
	map.ground_texture_alt = alt_texture


## Réglages de carte générée pour une mission d'histoire qui n'en a pas (carte dessinée à la main
## trop petite). Graine fixe : toujours la même carte pour une mission. Null si biome inconnu.
static func make_story_params(mission: MissionData) -> MapGenParams:
	var id: StringName = mission.biome_id if mission.biome_id != &"" else DEFAULT_BIOME
	var biome: BiomeData = ContentLibrary.get_biome(id)
	if biome == null or biome.template_map == null:
		return null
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
	enemy_count += mission.enemies.size()
	var size: Vector2i = Vector2i(3, 3) if mission.story_order <= 2 else Vector2i(4, 3)
	var map_seed: int = absi(String(mission.id).hash()) % 900000 + 1
	return biome.make_map_params(size.x, size.y, extraction, terminals,
			maxi(12, enemy_count + 4), map_seed)


static func _load(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
