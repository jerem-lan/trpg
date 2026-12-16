@tool
class_name EquipmentData
extends Resource
## Définition d'une arme ou d'un objet (donnée statique, fichier .tres).

enum Slot { WEAPON, GADGET }

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var slot: Slot = Slot.WEAPON
## Prix d'achat à l'unité.
@export var cost_credits: int = 0
## Achetable dès le début, sinon il faut une TechEffect UNLOCK_EQUIPMENT.
@export var unlocked_by_default: bool = true
## IDs des classes autorisées à l'équiper. Vide = toutes les classes.
@export var allowed_class_ids: Array[StringName] = []
## Bonus ajoutés aux stats de l'unité qui l'équipe.
@export var stat_bonus: UnitStats = null
@export var icon: Texture2D = null
