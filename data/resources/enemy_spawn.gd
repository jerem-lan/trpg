@tool
class_name EnemySpawn
extends Resource
## Une ligne de la composition ennemie d'une mission : « 4 vélociraptors ».
## Référence une créature de la bibliothèque (res://data/definitions/enemies/) : le modèle 3D,
## les stats et les compétences se règlent donc UNE fois, dans le fichier de la créature.

@export var enemy: EnemyData = null
@export_range(1, 12) var count: int = 1
## Portée d'alerte propre à cette mission. -1 = valeur de la créature, 0 = embuscade (alerte d'emblée).
@export var aggro_override: int = -1


## Les ennemis à placer (count entrées). Une copie légère n'est faite que si la portée d'alerte change.
func build() -> Array[EnemyData]:
	var out: Array[EnemyData] = []
	if enemy == null:
		return out
	var definition: EnemyData = enemy
	if aggro_override >= 0 and aggro_override != enemy.aggro_range:
		definition = enemy.duplicate() as EnemyData
		definition.aggro_range = aggro_override
	for i: int in count:
		out.append(definition)
	return out
