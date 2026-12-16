@tool
class_name MissionData
extends Resource
## Définition d'une mission sélectionnable depuis le Hub.
## Deux familles : missions d'HISTOIRE (fichiers fixes, enchaînées par unlock_requires) et
## EXPÉDITIONS (générées par ExpeditionGenerator selon la progression, stockées dans la sauvegarde).

enum Kind {
	STORY,       ## mission d'histoire, fixe
	EXPEDITION,  ## mission générée
	RESCUE,      ## secours de colons attaqués pendant une récolte (générée)
}

@export var id: StringName = &""
@export var kind: Kind = Kind.STORY
## HISTOIRE : identifiants des missions à avoir réussies pour débloquer celle-ci (vide = libre).
@export var unlock_requires: Array[StringName] = []
## HISTOIRE : ordre d'affichage dans la liste.
@export var story_order: int = 0
## HISTOIRE : peut être rejouée après réussite ? (non = elle n'est faisable qu'une fois)
@export var repeatable: bool = false
## SECOURS : identifiant de l'expédition de récolte à sauver.
@export var source_id: StringName = &""
## Biome (BiomeData.id) : ambiance lumineuse du combat. Vide = ambiance par défaut.
@export var biome_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Scène de carte (contient les TileMapLayer) chargée par Battle.
@export_file("*.tscn") var map_scene_path: String = ""
@export var max_squad_size: int = 4
## Jours qui passent à la base quand la mission est terminée.
@export_range(1, 10) var duration_days: int = 1
@export var difficulty: int = 1
## Carte GÉNÉRÉE à chaque mission (assemblage de morceaux, voir MapGenParams).
## Si renseigné, il remplace map_scene_path.
@export var generated_map: MapGenParams = null
## Composition ennemie : des créatures de la bibliothèque (res://data/definitions/enemies/)
## avec un nombre d'exemplaires. C'est la méthode recommandée.
@export var enemy_spawns: Array[EnemySpawn] = []
## Ennemis ajoutés tels quels (ancienne méthode, conservée pour compatibilité).
## Si enemy_spawns et enemies sont vides : 3 ennemis de base générés par le BattleManager.
@export var enemies: Array[EnemyData] = []
## Objectifs de la mission (voir ObjectiveData). Vide = éliminer tous les hostiles.
@export var objectives: Array[ObjectiveData] = []
## Récompenses de victoire (le butin des ennemis éliminés s'y ajoute).
@export var reward_credits: int = 100
@export var reward_materials: int = 10
@export var reward_xp: int = 50


func is_expedition() -> bool:
	return kind == Kind.EXPEDITION


func is_rescue() -> bool:
	return kind == Kind.RESCUE


## Liste complète des ennemis à faire apparaître (une entrée par individu).
func build_enemy_list() -> Array[EnemyData]:
	var out: Array[EnemyData] = []
	for spawn: EnemySpawn in enemy_spawns:
		if spawn != null:
			out.append_array(spawn.build())
	for enemy: EnemyData in enemies:
		if enemy != null:
			out.append(enemy)
	return out


## Ex. : "4 x Vélociraptor, 1 x Tricératops".
func get_enemy_summary() -> String:
	var counts: Dictionary = {}
	var order: Array[String] = []
	for enemy: EnemyData in build_enemy_list():
		if not counts.has(enemy.display_name):
			order.append(enemy.display_name)
		counts[enemy.display_name] = int(counts.get(enemy.display_name, 0)) + 1
	var parts: PackedStringArray = PackedStringArray()
	for label: String in order:
		parts.append("%d x %s" % [counts[label], label])
	return ", ".join(parts)


## Une ligne par objectif ("(facultatif)" pour les secondaires).
func get_objective_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if objectives.is_empty():
		lines.append("Éliminer tous les hostiles")
		return lines
	for objective: ObjectiveData in objectives:
		if objective == null:
			continue
		var text: String = objective.display_name
		if text == "":
			match objective.kind:
				ObjectiveData.Kind.ELIMINATE_ALL:
					text = "Éliminer tous les hostiles"
				ObjectiveData.Kind.EXTRACT:
					text = "Rejoindre la zone d'extraction"
				ObjectiveData.Kind.SURVIVE:
					text = "Tenir %d tours" % objective.turns
				ObjectiveData.Kind.KILL_TARGET:
					text = "Éliminer la cible"
				ObjectiveData.Kind.INTERACT:
					text = "Analyser les terminaux"
		lines.append(text if objective.primary else text + " (facultatif)")
	return lines
