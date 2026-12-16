@tool
extends EditorScript
## Génère un jeu de données minimal (classes, équipements, techs, mission avec ennemis).
## À lancer via Fichier -> Exécuter (Ctrl+Maj+X). Écrase les .tres d'exemple.

const S := UnitStats.Stat


func _run() -> void:
	for dir: String in ["equipment", "techs", "missions", "classes"]:
		DirAccess.make_dir_recursive_absolute("res://data/definitions/" + dir)

	# --- Équipements ---
	_save_equipment(&"pistol", "Pistolet", EquipmentData.Slot.WEAPON, 40, true,
			[] as Array[StringName], {S.DAMAGE: 3, S.ATTACK_RANGE: 4})
	_save_equipment(&"rifle_basic", "Fusil standard", EquipmentData.Slot.WEAPON, 80, true,
			[] as Array[StringName], {S.DAMAGE: 4, S.ATTACK_RANGE: 5})
	_save_equipment(&"sniper_rifle", "Fusil de précision", EquipmentData.Slot.WEAPON, 150, true,
			[&"sniper"] as Array[StringName], {S.DAMAGE: 6, S.ATTACK_RANGE: 8})
	_save_equipment(&"rifle_plasma", "Fusil à plasma", EquipmentData.Slot.WEAPON, 250, false,
			[] as Array[StringName], {S.DAMAGE: 7, S.ATTACK_RANGE: 5})
	_save_equipment(&"medkit", "Kit de soins", EquipmentData.Slot.GADGET, 30, true,
			[] as Array[StringName], {S.HEAL_POWER: 3})

	# --- Classes ---
	_save_class(&"assault", "Assaut", 60, &"rifle_basic",
			{S.MAX_HP: 12, S.MOVE_RANGE: 5, S.ACCURACY: 70, S.INITIATIVE: 5, S.DEFENSE: 1},
			{S.MAX_HP: 2, S.ACCURACY: 2})
	_save_class(&"sniper", "Tireur d'élite", 80, &"sniper_rifle",
			{S.MAX_HP: 8, S.MOVE_RANGE: 4, S.ACCURACY: 85, S.INITIATIVE: 6},
			{S.MAX_HP: 1, S.ACCURACY: 2, S.DAMAGE: 1})
	_save_class(&"medic", "Médic", 70, &"pistol",
			{S.MAX_HP: 9, S.MOVE_RANGE: 5, S.ACCURACY: 65, S.INITIATIVE: 7, S.HEAL_POWER: 2},
			{S.MAX_HP: 1, S.HEAL_POWER: 1})

	# --- Technologies ---
	_save_tech(&"optics", "Optiques améliorées", 100, 20, [] as Array[StringName],
			[TechEffect.make_stat_bonus(S.ATTACK_RANGE, 1)])
	_save_tech(&"kevlar", "Gilets en Kevlar", 80, 30, [] as Array[StringName],
			[TechEffect.make_stat_bonus(S.MAX_HP, 3)])
	_save_tech(&"plasma_weapons", "Armes à plasma", 200, 60, [&"optics"] as Array[StringName],
			[TechEffect.make_unlock(&"rifle_plasma")])
	_save_tech(&"field_medicine", "Médecine de terrain", 120, 25, [&"kevlar"] as Array[StringName],
			[TechEffect.make_stat_bonus(S.HEAL_POWER, 2)])

	# --- Mission (avec ses ennemis intégrés) ---
	var enemies: Array[EnemyData] = [
		_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 8, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 3,
				S.ACCURACY: 65, S.INITIATIVE: 4}),
		_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 8, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 3,
				S.ACCURACY: 65, S.INITIATIVE: 4}),
		_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
				{S.MAX_HP: 6, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 6, S.DAMAGE: 4,
				S.ACCURACY: 75, S.INITIATIVE: 6}),
	]
	var mission: MissionData = MissionData.new()
	mission.id = &"mission_01"
	mission.display_name = "Reconnaissance"
	mission.description = "Une zone à sécuriser. Des hostiles ont été repérés."
	mission.map_scene_path = "res://battle/maps/map_01.tscn"
	mission.enemies = enemies
	ResourceSaver.save(mission, "res://data/definitions/missions/mission_01.tres")

	# --- Mission 2 : plus dure, mieux payée (même carte pour l'instant) ---
	var hard_enemies: Array[EnemyData] = []
	for i: int in 3:
		hard_enemies.append(_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 10, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 4,
				S.ACCURACY: 70, S.INITIATIVE: 4}))
	hard_enemies.append(_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
			{S.MAX_HP: 7, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 6, S.DAMAGE: 5,
			S.ACCURACY: 80, S.INITIATIVE: 6}))
	for hard_enemy: EnemyData in hard_enemies:
		hard_enemy.aggro_range = 0  # embuscade : ils attaquent dès le début
	var mission_2: MissionData = MissionData.new()
	mission_2.id = &"mission_02"
	mission_2.display_name = "Embuscade"
	mission_2.description = "Un convoi ennemi bloque la route. Attention aux tireurs."
	mission_2.map_scene_path = "res://battle/maps/map_01.tscn"
	mission_2.difficulty = 2
	mission_2.enemies = hard_enemies
	mission_2.reward_credits = 180
	mission_2.reward_materials = 25
	mission_2.reward_xp = 80
	ResourceSaver.save(mission_2, "res://data/definitions/missions/mission_02.tres")

	# --- Mission 3 : escarmouche (carte 14x14, escouade de 4 max) ---
	var skirmish_enemies: Array[EnemyData] = []
	for i: int in 4:
		skirmish_enemies.append(_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 8, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 3,
				S.ACCURACY: 65, S.INITIATIVE: 4}, 7))
	skirmish_enemies.append(_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
			{S.MAX_HP: 6, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 6, S.DAMAGE: 4,
			S.ACCURACY: 75, S.INITIATIVE: 6}, 9))
	var mission_3: MissionData = MissionData.new()
	mission_3.id = &"mission_03"
	mission_3.display_name = "Escarmouche"
	mission_3.description = "Un groupe hostile tient la clairière. Ils sont dispersés : approchez avec prudence."
	mission_3.map_scene_path = "res://battle/maps/map_skirmish_01.tscn"
	mission_3.difficulty = 2
	mission_3.max_squad_size = 4
	mission_3.enemies = skirmish_enemies
	mission_3.reward_credits = 150
	mission_3.reward_materials = 20
	mission_3.reward_xp = 70
	ResourceSaver.save(mission_3, "res://data/definitions/missions/mission_03.tres")

	# --- Mission 4 : assaut du pont (carte 20x20, escouade de 6 max) ---
	var assault_enemies: Array[EnemyData] = []
	for i: int in 5:
		assault_enemies.append(_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 10, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 4,
				S.ACCURACY: 68, S.INITIATIVE: 4}, 8))
	for i: int in 2:
		assault_enemies.append(_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
				{S.MAX_HP: 7, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 7, S.DAMAGE: 5,
				S.ACCURACY: 78, S.INITIATIVE: 6}, 10))
	assault_enemies.append(_make_enemy(&"brute", "Brute", Color(0.6, 0.15, 0.15),
			{S.MAX_HP: 16, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 3, S.DAMAGE: 6,
			S.DEFENSE: 1, S.ACCURACY: 60, S.INITIATIVE: 3}, 6))
	var mission_4: MissionData = MissionData.new()
	mission_4.id = &"mission_04"
	mission_4.display_name = "Assaut du pont"
	mission_4.description = "Franchissez la rivière par les deux ponts. Des hostiles tiennent les deux rives, y compris derrière vous."
	mission_4.map_scene_path = "res://battle/maps/map_assault_01.tscn"
	mission_4.difficulty = 3
	mission_4.max_squad_size = 6
	mission_4.enemies = assault_enemies
	mission_4.reward_credits = 300
	mission_4.reward_materials = 45
	mission_4.reward_xp = 110
	ResourceSaver.save(mission_4, "res://data/definitions/missions/mission_04.tres")

	# --- Mission 5 : ruines (carte 12x12 à 3 niveaux, escouade de 4 max) ---
	var ruins_enemies: Array[EnemyData] = []
	for i: int in 3:
		ruins_enemies.append(_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 8, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 3,
				S.ACCURACY: 65, S.INITIATIVE: 4}, 7))
	ruins_enemies.append(_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
			{S.MAX_HP: 6, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 6, S.DAMAGE: 4,
			S.ACCURACY: 75, S.INITIATIVE: 6}, 9))
	var mission_5: MissionData = MissionData.new()
	mission_5.id = &"mission_05"
	mission_5.display_name = "Ruines"
	mission_5.description = "Une tour en ruine domine le secteur. Celui qui tient les hauteurs voit plus loin."
	mission_5.map_scene_path = "res://battle/maps/map_ruins_01.tscn"
	mission_5.difficulty = 2
	mission_5.max_squad_size = 4
	mission_5.enemies = ruins_enemies
	mission_5.reward_credits = 170
	mission_5.reward_materials = 22
	mission_5.reward_xp = 75
	ResourceSaver.save(mission_5, "res://data/definitions/missions/mission_05.tres")

	# --- Mission 6 : prise de la colline (carte 18x18 à 3 niveaux, escouade de 6 max) ---
	var hill_enemies: Array[EnemyData] = []
	for i: int in 4:
		hill_enemies.append(_make_enemy(&"grunt", "Hostile", Color(0.85, 0.25, 0.25),
				{S.MAX_HP: 10, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 4, S.DAMAGE: 4,
				S.ACCURACY: 68, S.INITIATIVE: 4}, 8))
	for i: int in 3:
		hill_enemies.append(_make_enemy(&"marksman", "Tireur hostile", Color(0.9, 0.5, 0.2),
				{S.MAX_HP: 7, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 7, S.DAMAGE: 5,
				S.ACCURACY: 78, S.INITIATIVE: 6}, 10))
	hill_enemies.append(_make_enemy(&"brute", "Brute", Color(0.6, 0.15, 0.15),
			{S.MAX_HP: 16, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 3, S.DAMAGE: 6,
			S.DEFENSE: 1, S.ACCURACY: 60, S.INITIATIVE: 3}, 6))
	var mission_6: MissionData = MissionData.new()
	mission_6.id = &"mission_06"
	mission_6.display_name = "Prise de la colline"
	mission_6.description = "L'ennemi tient le plateau. La falaise ouest est infranchissable : cherchez les rampes."
	mission_6.map_scene_path = "res://battle/maps/map_hill_01.tscn"
	mission_6.difficulty = 3
	mission_6.max_squad_size = 6
	mission_6.enemies = hill_enemies
	mission_6.reward_credits = 320
	mission_6.reward_materials = 50
	mission_6.reward_xp = 120
	ResourceSaver.save(mission_6, "res://data/definitions/missions/mission_06.tres")

	# --- Missions 7 à 9 : la faune de la planète ---
	var raptor_pack: Array[EnemyData] = []
	for i: int in 4:
		raptor_pack.append(_make_raptor(7))
	_save_mission(&"mission_07", "Premier contact",
			"Des empreintes de griffes partout. Une meute de vélociraptors rôde : ils bondissent par-dessus les obstacles.",
			"res://battle/maps/map_skirmish_01.tscn", 2, 4, raptor_pack, 150, 20, 70)

	var swamp: Array[EnemyData] = []
	for i: int in 2:
		swamp.append(_make_dilophosaur(9))
	for i: int in 2:
		swamp.append(_make_raptor(7))
	_save_mission(&"mission_08", "Crachats",
			"Les dilophosaures crachent un venin qui ronge ses victimes. Ne restez pas à découvert.",
			"res://battle/maps/map_ruins_01.tscn", 3, 4, swamp, 200, 28, 90)

	var herd: Array[EnemyData] = []
	for i: int in 2:
		herd.append(_make_triceratops())
	for i: int in 3:
		herd.append(_make_raptor(8))
	herd.append(_make_dilophosaur(9))
	_save_mission(&"mission_09", "Territoire des cornus",
			"Les tricératops ne bougent que si on s'approche trop près. Leur charge est terrible, mais une caisse bien placée peut leur coûter cher.",
			"res://battle/maps/map_hill_01.tscn", 4, 6, herd, 360, 55, 130)

	# --- Missions 10 à 13 : objectifs variés ---
	var extraction_enemies: Array[EnemyData] = []
	for i: int in 3:
		extraction_enemies.append(_make_raptor(7))
	extraction_enemies.append(_make_dilophosaur(9))
	_save_mission(&"mission_10", "Extraction",
			"Rejoignez la zone d'extraction (en haut à gauche) avec TOUTE l'escouade. Éliminer les hostiles est facultatif.",
			"res://battle/maps/map_extraction_01.tscn", 2, 4, extraction_enemies, 180, 25, 80,
			[_make_objective(ObjectiveData.Kind.EXTRACT, true),
			_make_objective(ObjectiveData.Kind.ELIMINATE_ALL, false, 60, 5)])

	var relay_enemies: Array[EnemyData] = []
	for i: int in 3:
		relay_enemies.append(_make_raptor(7))
	for i: int in 2:
		relay_enemies.append(_make_dilophosaur(9))
	relay_enemies.append(_make_triceratops())
	_save_mission(&"mission_11", "Relais abandonnés",
			"Trois terminaux d'une ancienne balise sont dispersés dans la zone. Approchez-vous (case voisine) et analysez-les [I].",
			"res://battle/maps/map_relay_01.tscn", 3, 6, relay_enemies, 300, 45, 120,
			[_make_objective(ObjectiveData.Kind.INTERACT, true, 0, 0, "Analyser les terminaux")])

	var siege_enemies: Array[EnemyData] = []
	for i: int in 5:
		siege_enemies.append(_make_raptor(0))
	siege_enemies.append(_make_dilophosaur(0))
	_save_mission(&"mission_12", "Tenir la position",
			"Les prédateurs vous ont repérés. Tenez 5 tours en attendant les secours.",
			"res://battle/maps/map_ruins_01.tscn", 3, 4, siege_enemies, 240, 30, 100,
			[_make_objective(ObjectiveData.Kind.SURVIVE, true, 0, 0, "Tenir la position", 5)])

	var alpha_hunt: Array[EnemyData] = []
	var alpha: EnemyData = _make_raptor(8)
	alpha.id = &"alpha_raptor"
	alpha.display_name = "Raptor alpha"
	alpha.color = Color(0.7, 0.2, 0.1)
	alpha.stats.max_hp = 16
	alpha.stats.damage = 4
	alpha.stats.defense = 1
	alpha.stats.move_range = 5
	alpha.xp_value = 80
	alpha_hunt.append(alpha)
	for i: int in 4:
		alpha_hunt.append(_make_raptor(8))
	for i: int in 2:
		alpha_hunt.append(_make_dilophosaur(9))
	_save_mission(&"mission_13", "Chasse à l'alpha",
			"Un raptor alpha mène la meute. L'abattre suffit à remporter la mission.",
			"res://battle/maps/map_hill_01.tscn", 4, 6, alpha_hunt, 380, 60, 140,
			[_make_objective(ObjectiveData.Kind.KILL_TARGET, true, 0, 0, "Abattre le raptor alpha", 0, &"alpha_raptor"),
			_make_objective(ObjectiveData.Kind.ELIMINATE_ALL, false, 80, 8)])

	EditorInterface.get_resource_filesystem().scan()
	print("Données d'exemple générées.")


func _save_mission(id: StringName, label: String, description: String, map_path: String,
		difficulty: int, max_squad: int, enemies: Array[EnemyData], credits: int, materials: int,
		xp: int, objectives: Array[ObjectiveData] = []) -> void:
	var mission: MissionData = MissionData.new()
	mission.id = id
	mission.display_name = label
	mission.description = description
	mission.map_scene_path = map_path
	mission.difficulty = difficulty
	mission.max_squad_size = max_squad
	mission.enemies = enemies
	mission.reward_credits = credits
	mission.reward_materials = materials
	mission.reward_xp = xp
	mission.objectives = objectives
	ResourceSaver.save(mission, "res://data/definitions/missions/%s.tres" % id)


func _make_objective(kind: ObjectiveData.Kind, primary: bool, bonus_credits: int = 0,
		bonus_materials: int = 0, label: String = "", turns: int = 5,
		target_id: StringName = &"") -> ObjectiveData:
	var objective: ObjectiveData = ObjectiveData.new()
	objective.kind = kind
	objective.primary = primary
	objective.bonus_credits = bonus_credits
	objective.bonus_materials = bonus_materials
	objective.display_name = label
	objective.turns = turns
	objective.target_enemy_id = target_id
	return objective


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


## Vélociraptor : rapide, fragile, griffes au contact, bondit par-dessus obstacles et unités.
func _make_raptor(aggro: int) -> EnemyData:
	var enemy: EnemyData = _make_enemy(&"raptor", "Vélociraptor", Color(0.85, 0.5, 0.15),
			{S.MAX_HP: 7, S.MOVE_RANGE: 4, S.ATTACK_RANGE: 1, S.DAMAGE: 3,
			S.ACCURACY: 75, S.INITIATIVE: 8}, aggro)
	enemy.behavior = &"pack"
	enemy.abilities.append(_make_ability(&"leap", "Bond", AbilityData.Kind.LEAP, 1, 4))
	return enemy


## Dilophosaure : tireur de venin, garde ses distances. Ses crachats empoisonnent.
func _make_dilophosaur(aggro: int) -> EnemyData:
	var enemy: EnemyData = _make_enemy(&"dilophosaur", "Dilophosaure", Color(0.5, 0.8, 0.25),
			{S.MAX_HP: 6, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 5, S.DAMAGE: 2,
			S.ACCURACY: 70, S.INITIATIVE: 5}, aggro)
	enemy.behavior = &"kiter"
	enemy.on_hit_status = &"poison"
	enemy.on_hit_status_turns = 3
	return enemy


## Tricératops : massif, territorial (ne réagit qu'à moins de 3 cases ou s'il est touché),
## charge en ligne droite (2 PA), s'étourdit s'il percute un obstacle.
func _make_triceratops() -> EnemyData:
	var enemy: EnemyData = _make_enemy(&"triceratops", "Tricératops", Color(0.55, 0.5, 0.4),
			{S.MAX_HP: 22, S.MOVE_RANGE: 3, S.ATTACK_RANGE: 1, S.DAMAGE: 4, S.DEFENSE: 2,
			S.ACCURACY: 65, S.INITIATIVE: 2}, 3)
	enemy.abilities.append(_make_ability(&"charge", "Charge", AbilityData.Kind.CHARGE, 2, 6, 3, 1))
	enemy.xp_value = 50
	enemy.loot_materials = 3
	return enemy


func _make_stats(values: Dictionary) -> UnitStats:
	var stats: UnitStats = UnitStats.new()
	for stat: UnitStats.Stat in values:
		stats.set_stat(stat, values[stat])
	return stats


func _make_enemy(id: StringName, label: String, color: Color, stats: Dictionary,
		aggro: int = 8) -> EnemyData:
	var enemy: EnemyData = EnemyData.new()
	enemy.aggro_range = aggro
	enemy.id = id
	enemy.display_name = label
	enemy.color = color
	enemy.stats = _make_stats(stats)
	return enemy


func _save_equipment(id: StringName, label: String, slot: EquipmentData.Slot, cost: int,
		by_default: bool, classes: Array[StringName], bonus: Dictionary) -> void:
	var eq: EquipmentData = EquipmentData.new()
	eq.id = id
	eq.display_name = label
	eq.slot = slot
	eq.cost_credits = cost
	eq.unlocked_by_default = by_default
	eq.allowed_class_ids = classes
	eq.stat_bonus = _make_stats(bonus)
	ResourceSaver.save(eq, "res://data/definitions/equipment/%s.tres" % id)


func _save_class(id: StringName, label: String, cost: int, weapon_id: StringName,
		base: Dictionary, growth: Dictionary) -> void:
	var c: UnitClassData = UnitClassData.new()
	c.id = id
	c.display_name = label
	c.recruit_cost = cost
	c.default_weapon_id = weapon_id
	c.base_stats = _make_stats(base)
	c.growth_per_level = _make_stats(growth)
	ResourceSaver.save(c, "res://data/definitions/classes/%s.tres" % id)


func _save_tech(id: StringName, label: String, credits: int, materials: int,
		prerequisites: Array[StringName], effects: Array[TechEffect]) -> void:
	var tech: TechData = TechData.new()
	tech.id = id
	tech.display_name = label
	tech.cost_credits = credits
	tech.cost_materials = materials
	tech.prerequisites = prerequisites
	tech.effects = effects
	ResourceSaver.save(tech, "res://data/definitions/techs/%s.tres" % id)
