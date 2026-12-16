class_name StatText
extends RefCounted
## Textes français des statistiques, partagés par toutes les vues (aucune logique de jeu).


static func label(stat: UnitStats.Stat) -> String:
	match stat:
		UnitStats.Stat.MAX_HP: return "PV max"
		UnitStats.Stat.MOVE_RANGE: return "Déplacement"
		UnitStats.Stat.ATTACK_RANGE: return "Portée"
		UnitStats.Stat.DAMAGE: return "Dégâts"
		UnitStats.Stat.DEFENSE: return "Défense"
		UnitStats.Stat.ACCURACY: return "Précision"
		UnitStats.Stat.INITIATIVE: return "Initiative"
		UnitStats.Stat.HEAL_POWER: return "Soin"
	return UnitStats.get_stat_name(stat)


## "+4 Dégâts, +5 Portée" : uniquement les valeurs non nulles.
static func describe_bonus(stats: UnitStats) -> String:
	if stats == null:
		return "—"
	var parts: PackedStringArray = PackedStringArray()
	for stat_value: int in UnitStats.Stat.values():
		var stat: UnitStats.Stat = stat_value as UnitStats.Stat
		var value: int = stats.get_stat(stat)
		if value != 0:
			parts.append("%+d %s" % [value, label(stat)])
	return ", ".join(parts) if not parts.is_empty() else "—"


## Description d'un effet de technologie, en français.
static func describe_effect(effect: TechEffect) -> String:
	match effect.type:
		TechEffect.Type.STAT_BONUS:
			return "%+d %s (toutes les unités)" % [effect.value, label(effect.stat)]
		TechEffect.Type.UNLOCK_EQUIPMENT:
			var equipment: EquipmentData = GameDatabase.get_equipment(effect.equipment_id)
			var equipment_name: String = equipment.display_name if equipment != null \
					else String(effect.equipment_id)
			return "Débloque : %s" % equipment_name
	return ""
