class_name GatherExpedition
extends Resource
## Une expédition de récolte : des colons partis chercher des ressources dans un biome (sauvegardé).

enum Status {
	OUT,       ## en route / en récolte
	ATTACKED,  ## attaquée : l'escouade doit aller la secourir avant la fin du délai
}

@export var id: StringName = &""
@export var biome_id: StringName = &""
@export var colonists: int = 1
## Ressource visée en priorité (&"" = équilibré).
@export var focus: StringName = &""
@export var status: Status = Status.OUT
## OUT : jours avant le retour. ATTACKED : jours avant que les colons soient perdus.
@export var days_left: int = 1
@export var duration_days: int = 2
## Rapport prévu (tiré au départ) : { id de ressource : quantité }.
@export var planned_yield: Dictionary = {}
## Tiré au départ : une rencontre se produira à l'arrivée.
@export var will_be_attacked: bool = false
## Mission de secours, créée au moment de l'attaque.
@export var rescue_mission: MissionData = null
