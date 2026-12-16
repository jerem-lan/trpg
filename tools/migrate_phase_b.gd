@tool
extends EditorScript
## Migration Phase B (à lancer UNE fois : Fichier -> Exécuter, Ctrl+Maj+X).
##  1. crée la bibliothèque d'ennemis res://data/definitions/enemies/ à partir des ennemis
##     déjà présents dans tes missions (en récupérant le modèle 3D / l'échelle / l'orientation
##     que tu avais réglés) ; les créatures de base manquantes sont créées ;
##  2. convertit chaque mission en « missions d'histoire » enchaînées (mission_01 -> 02 -> ...)
##     dont les ennemis pointent vers la bibliothèque ;
##  3. crée trois biomes (plaines, ruines, hauts plateaux) dans res://data/definitions/biomes/.
## Les fichiers déjà présents dans enemies/ et biomes/ ne sont JAMAIS écrasés : relancer le script
## ne détruit pas tes réglages.

const S := UnitStats.Stat
const MISSION_DIR: String = "res://data/definitions/missions"
const ENEMY_DIR: String = "res://data/definitions/enemies"
const BIOME_DIR: String = "res://data/definitions/biomes"

## Poids dans le budget des expéditions pour les créatures nouvellement créées.
const THREATS: Dictionary = {&"triceratops": 3, &"alpha_raptor": 3, &"brute": 2}

var _library: Dictionary = {}  # id -> EnemyData (copie en mémoire, avec chemin de fichier)
var _created: PackedStringArray = PackedStringArray()
var _created_ids: Dictionary = {}  # créatures dont le fichier a été créé pendant ce passage


func _run() -> void:
	for dir: String in [MISSION_DIR, ENEMY_DIR, BIOME_DIR]:
		DirAccess.make_dir_recursive_absolute(dir)

	var missions: Array[MissionData] = _load_missions()

	# --- 1. Bibliothèque d'ennemis ---
	_load_existing_library()
	for mission: MissionData in missions:
		for enemy: EnemyData in mission.enemies:
			_register(enemy)
	for default_id: StringName in [&"raptor", &"dilophosaur", &"triceratops"]:
		if not _library.has(default_id):
			_register(_make_default(default_id))
	EditorInterface.get_resource_filesystem().scan()

	# --- 2. Missions d'histoire ---
	var previous_id: StringName = &""
	var order: int = 0
	for mission: MissionData in missions:
		order += 1
		mission.kind = MissionData.Kind.STORY
		mission.story_order = order
		var requires: Array[StringName] = []
		if previous_id != &"":
			requires.append(previous_id)
		mission.unlock_requires = requires
		if mission.biome_id == &"":
			mission.biome_id = _biome_for_map(mission.map_scene_path)
		if not mission.enemies.is_empty():
			mission.enemy_spawns = _to_spawns(mission.enemies)
			mission.enemies = [] as Array[EnemyData]
		ResourceSaver.save(mission, "%s/%s.tres" % [MISSION_DIR, mission.id])
		previous_id = mission.id

	# --- 3. Biomes ---
	_make_biome(&"plains", "Plaines", "Une vaste clairière parsemée de rochers et de mares. Les prédateurs y chassent en meute.",
			"res://battle/maps/map_skirmish_01.tscn", [&"open", &"water"] as Array[StringName], 0,
			[[&"raptor", 3.0, 1, 0], [&"dilophosaur", 2.0, 1, 3], [&"triceratops", 1.0, 2, 2]],
			Color(1.0, 0.97, 0.88), 1.0, Color(0.78, 0.84, 0.92), Color(0.13, 0.16, 0.2))
	_make_biome(&"ruins", "Ruines anciennes", "Des murs effondrés d'une civilisation oubliée. Les couverts abondent, les angles morts aussi.",
			"res://battle/maps/map_ruins_01.tscn", [&"ruins", &"open"] as Array[StringName], 2,
			[[&"raptor", 3.0, 1, 0], [&"dilophosaur", 3.0, 1, 4]],
			Color(0.95, 0.88, 0.78), 0.9, Color(0.7, 0.68, 0.72), Color(0.1, 0.1, 0.13))
	_make_biome(&"highlands", "Hauts plateaux", "Falaises, crêtes et rampes. Celui qui tient les hauteurs domine le terrain.",
			"res://battle/maps/map_hill_01.tscn", [&"hill", &"open"] as Array[StringName], 4,
			[[&"raptor", 2.0, 1, 0], [&"triceratops", 2.0, 2, 3], [&"dilophosaur", 1.0, 1, 2]],
			Color(1.0, 0.93, 0.8), 1.1, Color(0.8, 0.85, 0.95), Color(0.14, 0.17, 0.22))

	EditorInterface.get_resource_filesystem().scan()
	print("Migration Phase B terminée.")
	var names: PackedStringArray = PackedStringArray()
	for key: StringName in _library:
		names.append(String(key))
	print("  Créatures de la bibliothèque : ", ", ".join(names))
	for line: String in _created:
		print("  + ", line)
	print("Pense à régler le modèle 3D de chaque créature dans res://data/definitions/enemies/.")


# ============================================================================
# Bibliothèque
# ============================================================================

func _load_missions() -> Array[MissionData]:
	var out: Array[MissionData] = []
	for file_name: String in ResourceLoader.list_directory(MISSION_DIR):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var mission: MissionData = ResourceLoader.load(
				MISSION_DIR.path_join(clean), "", ResourceLoader.CACHE_MODE_IGNORE) as MissionData
		if mission != null:
			out.append(mission)
	out.sort_custom(func(a: MissionData, b: MissionData) -> bool: return String(a.id) < String(b.id))
	return out


func _load_existing_library() -> void:
	for file_name: String in ResourceLoader.list_directory(ENEMY_DIR):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var enemy: EnemyData = load(ENEMY_DIR.path_join(clean)) as EnemyData
		if enemy != null:
			_library[enemy.id] = enemy


## Ajoute la créature à la bibliothèque si elle n'y est pas (fichier neuf). Si elle y est déjà,
## ne touche à rien. Dans les deux cas, le premier modèle 3D rencontré n'est repris que pour
## un fichier créé par CE passage.
func _register(enemy: EnemyData) -> void:
	if enemy == null or enemy.id == &"":
		return
	if _library.has(enemy.id):
		var known: EnemyData = _library[enemy.id]
		# Fichier créé pendant ce passage et encore sans modèle : on récupère celui de la mission.
		if _created_ids.has(enemy.id) and known.model_scene == null and enemy.model_scene != null:
			known.model_scene = enemy.model_scene
			known.model_scale = enemy.model_scale
			known.model_yaw_degrees = enemy.model_yaw_degrees
			ResourceSaver.save(known, "%s/%s.tres" % [ENEMY_DIR, enemy.id])
		return
	var copy: EnemyData = _clone(enemy)
	copy.threat = THREATS.get(enemy.id, 1)
	var path: String = "%s/%s.tres" % [ENEMY_DIR, enemy.id]
	ResourceSaver.save(copy, path)
	_library[enemy.id] = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as EnemyData
	_created_ids[enemy.id] = true
	_created.append("%s.tres" % enemy.id)



## Copie indépendante (les sous-ressources embedded d'une mission ne doivent pas être partagées).
func _clone(enemy: EnemyData) -> EnemyData:
	var copy: EnemyData = enemy.duplicate() as EnemyData
	if enemy.stats != null:
		copy.stats = enemy.stats.copy()
	var abilities: Array[AbilityData] = []
	for ability: AbilityData in enemy.abilities:
		if ability != null:
			abilities.append(ability.duplicate() as AbilityData)
	copy.abilities = abilities
	return copy


func _to_spawns(enemies: Array[EnemyData]) -> Array[EnemySpawn]:
	var out: Array[EnemySpawn] = []
	var by_key: Dictionary = {}
	for enemy: EnemyData in enemies:
		var library_enemy: EnemyData = _library.get(enemy.id) as EnemyData
		if library_enemy == null:
			continue
		var aggro: int = -1 if enemy.aggro_range == library_enemy.aggro_range else enemy.aggro_range
		var key: String = "%s|%d" % [enemy.id, aggro]
		var spawn: EnemySpawn = by_key.get(key) as EnemySpawn
		if spawn == null:
			spawn = EnemySpawn.new()
			spawn.enemy = library_enemy
			spawn.count = 0
			spawn.aggro_override = aggro
			by_key[key] = spawn
			out.append(spawn)
		spawn.count += 1
	return out


func _biome_for_map(map_path: String) -> StringName:
	if "ruins" in map_path:
		return &"ruins"
	if "hill" in map_path:
		return &"highlands"
	if "skirmish" in map_path:
		return &"plains"
	return &""


# ============================================================================
# Biomes
# ============================================================================

## fauna : liste de [id de créature, poids, difficulté min, max d'exemplaires].
func _make_biome(id: StringName, label: String, description: String, template_path: String,
		tags: Array[StringName], min_missions: int, fauna: Array, sun_color: Color,
		sun_energy: float, ambient: Color, background: Color) -> void:
	var path: String = "%s/%s.tres" % [BIOME_DIR, id]
	if FileAccess.file_exists(path):
		return
	var biome: BiomeData = BiomeData.new()
	biome.id = id
	biome.display_name = label
	biome.description = description
	if ResourceLoader.exists(template_path):
		biome.template_map = load(template_path) as PackedScene
	else:
		push_warning("Biome %s : carte modèle introuvable (%s)." % [id, template_path])
	biome.chunk_tags = tags
	biome.min_missions_completed = min_missions
	biome.sun_color = sun_color
	biome.sun_energy = sun_energy
	biome.ambient_color = ambient
	biome.background_color = background
	for row: Array in fauna:
		var enemy: EnemyData = _library.get(row[0]) as EnemyData
		if enemy == null:
			continue
		var entry: FaunaEntry = FaunaEntry.new()
		entry.enemy = enemy
		entry.weight = row[1]
		entry.min_difficulty = row[2]
		entry.max_count = row[3]
		biome.fauna.append(entry)
	ResourceSaver.save(biome, path)
	_created.append("biome %s.tres" % id)


# ============================================================================
# Créatures de base (utilisées seulement si absentes de tes missions)
# ============================================================================

func _make_default(id: StringName) -> EnemyData:
	match id:
		&"raptor":
			var raptor: EnemyData = _make_enemy(&"raptor", "Vélociraptor", Color(0.85, 0.5, 0.15),
					{S.MAX_HP: 7, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 1, S.DAMAGE: 3,
					S.ACCURACY: 75, S.INITIATIVE: 8}, 7)
			raptor.behavior = &"pack"
			raptor.abilities.append(_make_ability(&"leap", "Bond", AbilityData.Kind.LEAP, 1, 4))
			return raptor
		&"dilophosaur":
			var dilo: EnemyData = _make_enemy(&"dilophosaur", "Dilophosaure", Color(0.5, 0.8, 0.25),
					{S.MAX_HP: 6, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 5, S.DAMAGE: 2,
					S.ACCURACY: 70, S.INITIATIVE: 5}, 9)
			dilo.behavior = &"kiter"
			dilo.on_hit_status = &"poison"
			dilo.on_hit_status_turns = 3
			return dilo
		_:
			var trike: EnemyData = _make_enemy(&"triceratops", "Tricératops", Color(0.55, 0.5, 0.4),
					{S.MAX_HP: 22, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 1, S.DAMAGE: 4, S.DEFENSE: 2,
					S.ACCURACY: 65, S.INITIATIVE: 2}, 3)
			trike.abilities.append(_make_ability(&"charge", "Charge", AbilityData.Kind.CHARGE, 2, 6, 3, 1))
			trike.xp_value = 50
			trike.loot_materials = 3
			return trike


func _make_enemy(id: StringName, label: String, color: Color, stats: Dictionary,
		aggro: int) -> EnemyData:
	var enemy: EnemyData = EnemyData.new()
	enemy.id = id
	enemy.display_name = label
	enemy.color = color
	enemy.aggro_range = aggro
	var unit_stats: UnitStats = UnitStats.new()
	for stat: UnitStats.Stat in stats:
		unit_stats.set_stat(stat, stats[stat])
	enemy.stats = unit_stats
	return enemy


func _make_ability(id: StringName, label: String, kind: AbilityData.Kind, ap_cost: int,
		reach: int, damage: int = 0, damage_per_cell: int = 0) -> AbilityData:
	var ability: AbilityData = AbilityData.new()
	ability.id = id
	ability.display_name = label
	ability.kind = kind
	ability.ap_cost = ap_cost
	ability.reach = reach
	ability.damage = damage
	ability.damage_per_cell = damage_per_cell
	return ability
