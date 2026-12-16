@tool
class_name TechEffect
extends Resource
## Un effet atomique d'une technologie. Une TechData peut en contenir plusieurs.

enum Type {
	STAT_BONUS,        ## +value sur une stat, pour toutes les unités
	UNLOCK_EQUIPMENT,  ## rend un équipement disponible
}

@export var type: Type = Type.STAT_BONUS
@export var stat: UnitStats.Stat = UnitStats.Stat.ATTACK_RANGE
@export var value: int = 1
@export var equipment_id: StringName = &""


static func make_stat_bonus(p_stat: UnitStats.Stat, p_value: int) -> TechEffect:
	var e: TechEffect = TechEffect.new()
	e.type = Type.STAT_BONUS
	e.stat = p_stat
	e.value = p_value
	return e


static func make_unlock(p_equipment_id: StringName) -> TechEffect:
	var e: TechEffect = TechEffect.new()
	e.type = Type.UNLOCK_EQUIPMENT
	e.equipment_id = p_equipment_id
	return e


## Texte descriptif brut, que l'UI pourra afficher telle quelle.
func describe() -> String:
	match type:
		Type.STAT_BONUS:
			return "%+d %s" % [value, UnitStats.get_stat_name(stat)]
		Type.UNLOCK_EQUIPMENT:
			return "Débloque : %s" % equipment_id
	return ""
