@tool
class_name ObjectiveData
extends Resource
## Objectif de mission (donnée statique, référencée par MissionData.objectives).
## Un objectif PRIMAIRE est obligatoire : la mission est gagnée quand tous sont remplis.
## Un objectif SECONDAIRE (primary = false) est facultatif et rapporte un bonus si la mission
## est gagnée en l'ayant rempli.

enum Kind {
	ELIMINATE_ALL,  ## éliminer tous les hostiles
	EXTRACT,        ## tous les soldats vivants sur les cases d'extraction (X de la carte)
	SURVIVE,        ## tenir un nombre de tours
	KILL_TARGET,    ## éliminer une créature précise (identifiant EnemyData)
	INTERACT,       ## analyser des objets (terminaux T de la carte), au contact, pour 1 PA
}

@export var kind: Kind = Kind.ELIMINATE_ALL
## Texte affiché (vide = texte par défaut selon le type).
@export var display_name: String = ""
@export var primary: bool = true
## SURVIVE : nombre de tours à tenir.
@export var turns: int = 5
## KILL_TARGET : identifiant (EnemyData.id) de la créature à éliminer.
@export var target_enemy_id: StringName = &""
## INTERACT : nombre d'objets à analyser (0 = tous ceux de la carte).
@export var interact_count: int = 0
## Bonus accordé (objectif secondaire rempli, mission gagnée).
@export var bonus_credits: int = 0
@export var bonus_materials: int = 0
