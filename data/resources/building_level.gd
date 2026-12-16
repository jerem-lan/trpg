@tool
class_name BuildingLevel
extends Resource
## Un niveau d'un bâtiment : ce qu'il coûte, le temps de travaux et ce qu'il apporte.

## Texte affiché pour chaque effet (%d = valeur). Pour créer un nouvel effet : l'ajouter ici
## puis le lire avec BaseService.get_effect(data, &"nom_de_l_effet").
const EFFECT_FORMATS: Dictionary = {
	&"housing": "Logements +%d",
	&"squad_size": "Escouade +%d soldat(s)",
	&"heal_days": "Convalescence -%d jour(s)",
	&"wood_per_day": "Bois +%d / jour",
	&"stone_per_day": "Pierre +%d / jour",
	&"food_per_day": "Nourriture +%d / jour",
}

## Coût en ressources : { &"wood": 40, &"stone": 10 } (ids de Economy).
@export var cost: Dictionary = {}
## Jours de travaux.
@export_range(1, 20) var build_days: int = 2
## Colons mobilisés pendant les travaux (indisponibles pour autre chose).
@export_range(0, 20) var workers: int = 2
## Effets une fois construit : { &"housing": 4 }. Valeur ABSOLUE du niveau (pas cumulée).
@export var effects: Dictionary = {}


func describe_effects() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for effect_id: StringName in effects:
		var format: String = EFFECT_FORMATS.get(effect_id, String(effect_id) + " %d")
		parts.append(format % int(effects[effect_id]))
	return ", ".join(parts)
