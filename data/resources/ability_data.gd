@tool
class_name AbilityData
extends Resource
## Compétence spéciale d'une créature (donnée statique, référencée par EnemyData.abilities).
##  - LEAP   : bond par-dessus obstacles et unités jusqu'à une case libre (c'est un déplacement,
##             sans attaque automatique à l'atterrissage).
##  - CHARGE : course en ligne droite (4 directions) ; touche la première unité adverse rencontrée
##             (dégâts croissants avec la distance parcourue) ; si elle percute un obstacle,
##             la créature s'étourdit.

enum Kind { LEAP, CHARGE }

@export var id: StringName = &""
@export var display_name: String = "Compétence"
@export var kind: Kind = Kind.LEAP
@export var ap_cost: int = 1
## LEAP : distance maximale du bond. CHARGE : longueur maximale de la course (en cases).
@export var reach: int = 4
## CHARGE : dégâts de base, puis dégâts supplémentaires par case parcourue.
@export var damage: int = 3
@export var damage_per_cell: int = 1
## CHARGE : nombre de tours d'étourdissement si la charge percute un obstacle.
@export var self_stun_turns: int = 1


func get_description() -> String:
	match kind:
		Kind.LEAP:
			return "%s (bond jusqu'à %d cases)" % [display_name, reach]
		Kind.CHARGE:
			return "%s (course de %d cases max, %d dégâts +%d par case)" % [
					display_name, reach, damage, damage_per_cell]
	return display_name
