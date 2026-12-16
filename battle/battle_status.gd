class_name BattleStatus
extends RefCounted
## Statuts temporaires d'une unité (identifiants, noms affichés, couleurs).
## Les effets sont appliqués par StatsComponent.tick_statuses() au début du tour de l'unité.

## Poison : BattleRules.POISON_DAMAGE PV perdus au début de chaque tour de l'unité.
const POISON: StringName = &"poison"
## Étourdissement : l'unité perd tous ses PA pendant son prochain tour.
const STUN: StringName = &"stun"

const LABELS: Dictionary = {
	&"poison": "Poison",
	&"stun": "Étourdi",
}
const COLORS: Dictionary = {
	&"poison": Color(0.55, 0.9, 0.3),
	&"stun": Color(1.0, 0.9, 0.35),
}


static func get_label(id: StringName) -> String:
	return LABELS.get(id, String(id))


static func get_color(id: StringName) -> Color:
	return COLORS.get(id, Color.WHITE)
