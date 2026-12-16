class_name ExpeditionGenerator
extends RefCounted
## Fabrique une expédition : biome, objectif, taille de carte, ennemis et récompense sont tirés
## selon la progression (nombre de missions réussies). Résultat : un MissionData ordinaire,
## donc le combat ne sait pas qu'il est généré.
##
## Réglages d'équilibrage : constantes ci-dessous et poids dans les fichiers de biome.

const MAX_TIER: int = 5
## Budget d'ennemis = (BUDGET_BASE + difficulté * BUDGET_PER_DIFFICULTY) * racine(surface / 9).
const BUDGET_BASE: float = 3.0
const BUDGET_PER_DIFFICULTY: float = 1.2
const EXTRACTION_SIZE: int = 6
const TERMINAL_COUNT: int = 3

const NAMES: Dictionary = {
	ObjectiveData.Kind.ELIMINATE_ALL: "Battue",
	ObjectiveData.Kind.EXTRACT: "Reconnaissance",
	ObjectiveData.Kind.INTERACT: "Relevé de balises",
	ObjectiveData.Kind.SURVIVE: "Position à tenir",
	ObjectiveData.Kind.KILL_TARGET: "Chasse à l'alpha",
}


## Palier de difficulté de base selon la progression (1 à MAX_TIER).
static func tier_for(missions_completed: int) -> int:
	return clampi(1 + floori(missions_completed / 3.0), 1, MAX_TIER)


## Retourne null si aucun biome n'est disponible (bibliothèque vide).
static func generate(missions_completed: int, serial: int,
		avoid_biome_ids: Array[StringName] = []) -> MissionData:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()

	var biomes: Array[BiomeData] = ContentLibrary.get_biomes_for_progress(missions_completed)
	if biomes.is_empty():
		return null
	var fresh: Array[BiomeData] = []
	for candidate: BiomeData in biomes:
		if not (candidate.id in avoid_biome_ids):
			fresh.append(candidate)
	var pool: Array[BiomeData] = fresh if not fresh.is_empty() else biomes
	var biome: BiomeData = pool[rng.randi() % pool.size()]

	var difficulty: int = clampi(tier_for(missions_completed) + rng.randi_range(-1, 1), 1, MAX_TIER)
	var kind: ObjectiveData.Kind = _pick_objective(difficulty, rng)
	var size: Vector2i = _pick_size(difficulty, kind, rng)
	var area: int = size.x * size.y

	# --- Ennemis ---
	var budget: int = roundi((BUDGET_BASE + difficulty * BUDGET_PER_DIFFICULTY) * sqrt(area / 9.0))
	var picked: Array[EnemyData] = []
	var alpha: EnemyData = null
	if kind == ObjectiveData.Kind.KILL_TARGET:
		var base_entry: FaunaEntry = _pick_fauna(biome, difficulty, 99, {}, rng)
		if base_entry != null:
			alpha = _make_alpha(base_entry.enemy)
			picked.append(alpha)
			budget -= alpha.threat
	_fill_with_fauna(biome, difficulty, budget, picked, rng)
	if picked.is_empty() and not biome.fauna.is_empty() and biome.fauna[0].enemy != null:
		picked.append(biome.fauna[0].enemy)

	var spawns: Array[EnemySpawn] = _group(picked)
	var threat_total: int = 0
	for enemy: EnemyData in picked:
		threat_total += enemy.threat
	if kind == ObjectiveData.Kind.SURVIVE:
		for spawn: EnemySpawn in spawns:
			spawn.aggro_override = 0  # ils vous ont repérés

	# --- Objectifs ---
	var objectives: Array[ObjectiveData] = []
	var turns: int = 4 + floori(difficulty / 2.0)
	var description: String = ""
	match kind:
		ObjectiveData.Kind.ELIMINATE_ALL:
			objectives.append(_objective(kind, true))
			description = "Une zone grouillante de prédateurs. Éliminez toute menace."
		ObjectiveData.Kind.EXTRACT:
			objectives.append(_objective(kind, true))
			objectives.append(_objective(ObjectiveData.Kind.ELIMINATE_ALL, false, 40 + difficulty * 10, 4))
			description = "Rejoignez la zone d'extraction avec TOUTE l'escouade. Éliminer les hostiles est facultatif."
		ObjectiveData.Kind.INTERACT:
			objectives.append(_objective(kind, true))
			description = "Des balises anciennes sont dispersées dans le secteur : approchez-vous et analysez-les [I]."
		ObjectiveData.Kind.SURVIVE:
			var survive: ObjectiveData = _objective(kind, true)
			survive.turns = turns
			objectives.append(survive)
			description = "Les prédateurs vous ont repérés. Tenez %d tours en attendant les secours." % turns
		ObjectiveData.Kind.KILL_TARGET:
			var hunt: ObjectiveData = _objective(kind, true)
			hunt.target_enemy_id = alpha.id if alpha != null else &""
			hunt.display_name = "Abattre : %s" % (alpha.display_name if alpha != null else "la cible")
			objectives.append(hunt)
			objectives.append(_objective(ObjectiveData.Kind.ELIMINATE_ALL, false, 40 + difficulty * 10, 4))
			description = "Un spécimen alpha mène les prédateurs. L'abattre suffit à remporter la mission."

	# --- Carte ---
	var enemy_spawn_cells: int = maxi(12 if area > 4 else 8, picked.size() + 4)
	var params: MapGenParams = biome.make_map_params(size.x, size.y,
			EXTRACTION_SIZE if kind == ObjectiveData.Kind.EXTRACT else 0,
			TERMINAL_COUNT if kind == ObjectiveData.Kind.INTERACT else 0,
			enemy_spawn_cells, rng.randi_range(1, 999999))  # graine fixe : la même carte si on retente

	var mission: MissionData = MissionData.new()
	mission.kind = MissionData.Kind.EXPEDITION
	mission.id = StringName("expedition_%d" % serial)
	mission.display_name = "%s : %s" % [NAMES[kind], biome.display_name]
	mission.description = description + ("\n\n" + biome.description if biome.description != "" else "")
	mission.difficulty = difficulty
	mission.biome_id = biome.id
	mission.max_squad_size = 4 if area <= 4 else (5 if area <= 9 else 6)
	# Une grande carte ou une difficulté élevée prend plus de jours (1 à 3).
	mission.duration_days = 1 + (1 if area >= 12 else 0) + (1 if difficulty >= 4 else 0)
	mission.generated_map = params
	mission.enemy_spawns = spawns
	mission.objectives = objectives
	mission.reward_credits = _round5(rng.randf_range(0.9, 1.1) * (70 + difficulty * 45 + threat_total * 8))
	mission.reward_materials = _round5(rng.randf_range(0.9, 1.1) * (8 + difficulty * 7 + threat_total))
	mission.reward_xp = 40 + difficulty * 15
	return mission


## Mission de secours : des colons en récolte sont attaqués (embuscade sur petite carte).
## Retourne null si le biome est inconnu.
static func generate_rescue(missions_completed: int, gather_id: StringName, biome: BiomeData,
		colonists: int, deadline_days: int) -> MissionData:
	if biome == null or biome.fauna.is_empty():
		return null
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var difficulty: int = clampi(tier_for(missions_completed) + rng.randi_range(0, 1), 1, MAX_TIER)
	var size: Vector2i = Vector2i(2, 2) if difficulty <= 2 else Vector2i(3, 3)
	var area: int = size.x * size.y
	var budget: int = roundi((BUDGET_BASE + difficulty * BUDGET_PER_DIFFICULTY) * sqrt(area / 9.0))
	var picked: Array[EnemyData] = []
	_fill_with_fauna(biome, difficulty, budget, picked, rng)
	if picked.is_empty() and biome.fauna[0].enemy != null:
		picked.append(biome.fauna[0].enemy)
	var spawns: Array[EnemySpawn] = _group(picked)
	for spawn: EnemySpawn in spawns:
		spawn.aggro_override = 0  # embuscade

	var rescue_objective: ObjectiveData = _objective(ObjectiveData.Kind.ELIMINATE_ALL, true)
	rescue_objective.display_name = "Sauver les colons : éliminer les prédateurs"

	var mission: MissionData = MissionData.new()
	mission.kind = MissionData.Kind.RESCUE
	mission.id = StringName("rescue_%s" % gather_id)
	mission.source_id = gather_id
	mission.display_name = "Secours : %s" % biome.display_name
	mission.description = "Vos %d colons sont encerclés par des prédateurs. Vous avez %d jour(s) pour les sauver." \
			% [colonists, deadline_days]
	mission.difficulty = difficulty
	mission.biome_id = biome.id
	mission.max_squad_size = 4 if area <= 4 else 5
	mission.duration_days = 1
	mission.generated_map = biome.make_map_params(size.x, size.y, 0, 0,
			maxi(8, picked.size() + 3), rng.randi_range(1, 999999))
	mission.enemy_spawns = spawns
	mission.objectives = [rescue_objective] as Array[ObjectiveData]
	mission.reward_credits = _round5(30 + difficulty * 20)
	mission.reward_materials = 0
	mission.reward_xp = 40 + difficulty * 15
	return mission


# ============================================================================
# Tirages
# ============================================================================

static func _pick_objective(difficulty: int, rng: RandomNumberGenerator) -> ObjectiveData.Kind:
	var kinds: Array[ObjectiveData.Kind] = [ObjectiveData.Kind.ELIMINATE_ALL, ObjectiveData.Kind.EXTRACT]
	var weights: Array[float] = [3.0, 2.0]
	if difficulty >= 2:
		kinds.append(ObjectiveData.Kind.INTERACT)
		weights.append(2.0)
		kinds.append(ObjectiveData.Kind.SURVIVE)
		weights.append(2.0)
	if difficulty >= 3:
		kinds.append(ObjectiveData.Kind.KILL_TARGET)
		weights.append(2.0)
	return kinds[_weighted_index(weights, rng)]


## Taille en morceaux de 6x6. L'extraction et les terminaux demandent au moins 3x3.
static func _pick_size(difficulty: int, kind: ObjectiveData.Kind,
		rng: RandomNumberGenerator) -> Vector2i:
	var size: Vector2i
	match difficulty:
		1:
			size = Vector2i(2, 2)
		2:
			size = Vector2i(2, 2) if rng.randf() < 0.5 else Vector2i(3, 3)
		3:
			size = Vector2i(3, 3)
		4:
			size = Vector2i(3, 3) if rng.randf() < 0.5 else Vector2i(4, 3)
		_:
			size = Vector2i(4, 3) if rng.randf() < 0.5 else Vector2i(4, 4)
	var needs_room: bool = kind == ObjectiveData.Kind.EXTRACT or kind == ObjectiveData.Kind.INTERACT
	if needs_room and size.x * size.y < 9:
		size = Vector2i(3, 3)
	return size


static func _fill_with_fauna(biome: BiomeData, difficulty: int, budget: int,
		picked: Array[EnemyData], rng: RandomNumberGenerator) -> void:
	var counts: Dictionary = {}
	for enemy: EnemyData in picked:
		counts[enemy.id] = int(counts.get(enemy.id, 0)) + 1
	while budget > 0:
		var entry: FaunaEntry = _pick_fauna(biome, difficulty, budget, counts, rng)
		if entry == null:
			break
		picked.append(entry.enemy)
		counts[entry.enemy.id] = int(counts.get(entry.enemy.id, 0)) + 1
		budget -= entry.enemy.threat


## Tire une créature de la faune compatible avec la difficulté, le budget restant et les maxima.
static func _pick_fauna(biome: BiomeData, difficulty: int, budget: int, counts: Dictionary,
		rng: RandomNumberGenerator) -> FaunaEntry:
	var candidates: Array[FaunaEntry] = []
	var weights: Array[float] = []
	for entry: FaunaEntry in biome.fauna:
		if entry == null or entry.enemy == null:
			continue
		if entry.min_difficulty > difficulty or entry.enemy.threat > budget:
			continue
		if entry.max_count > 0 and int(counts.get(entry.enemy.id, 0)) >= entry.max_count:
			continue
		candidates.append(entry)
		weights.append(maxf(entry.weight, 0.01))
	if candidates.is_empty():
		return null
	return candidates[_weighted_index(weights, rng)]


static func _weighted_index(weights: Array[float], rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for weight: float in weights:
		total += weight
	var roll: float = rng.randf() * total
	for i: int in weights.size():
		roll -= weights[i]
		if roll <= 0.0:
			return i
	return weights.size() - 1


# ============================================================================
# Fabrication
# ============================================================================

## Spécimen alpha : plus résistant et plus dangereux, même modèle un peu plus grand.
static func _make_alpha(base: EnemyData) -> EnemyData:
	var alpha: EnemyData = base.duplicate() as EnemyData
	if base.stats != null:
		alpha.stats = base.stats.copy()
		alpha.stats.max_hp = ceili(alpha.stats.max_hp * 1.6) + 2
		alpha.stats.damage += 1
		alpha.stats.defense += 1
	alpha.id = StringName("alpha_%s" % base.id)
	alpha.display_name = "%s alpha" % base.display_name
	alpha.color = base.color.darkened(0.25)
	alpha.model_scale = base.model_scale * 1.2
	alpha.xp_value = base.xp_value * 3
	alpha.loot_credits = base.loot_credits * 3
	alpha.threat = base.threat + 2
	return alpha


## Regroupe les individus identiques : « 3 x raptor ».
static func _group(enemies: Array[EnemyData]) -> Array[EnemySpawn]:
	var by_id: Dictionary = {}
	var out: Array[EnemySpawn] = []
	for enemy: EnemyData in enemies:
		var spawn: EnemySpawn = by_id.get(enemy.id) as EnemySpawn
		if spawn == null:
			spawn = EnemySpawn.new()
			spawn.enemy = enemy
			spawn.count = 0
			by_id[enemy.id] = spawn
			out.append(spawn)
		spawn.count += 1
	return out


static func _objective(kind: ObjectiveData.Kind, primary: bool, bonus_credits: int = 0,
		bonus_materials: int = 0) -> ObjectiveData:
	var objective: ObjectiveData = ObjectiveData.new()
	objective.kind = kind
	objective.primary = primary
	objective.bonus_credits = bonus_credits
	objective.bonus_materials = bonus_materials
	return objective


static func _round5(value: float) -> int:
	return int(roundf(value / 5.0)) * 5
