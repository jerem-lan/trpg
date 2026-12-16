class_name BattleRules
extends RefCounted
## Constantes de règles du combat : un seul endroit pour équilibrer le jeu.

## Points d'action (PA) par unité et par tour, façon XCOM.
const AP_PER_TURN: int = 2
const MOVE_AP_COST: int = 1
const ATTACK_AP_COST: int = 1
const HEAL_AP_COST: int = 1
## Interaction avec un objet (terminal...), au contact.
const INTERACT_AP_COST: int = 1

## Portée du soin (distance de Manhattan, 0 = soi-même).
const HEAL_RANGE: int = 2
## Couvert : malus de précision de l'attaquant quand la cible est protégée.
## Couvert partiel = caisse/rocher (on tire par-dessus), total = mur.
const COVER_PARTIAL_PENALTY: int = 20
const COVER_TOTAL_PENALTY: int = 40
const MIN_HIT_CHANCE: int = 5
const MAX_HIT_CHANCE: int = 95

## Un survivant dont les PV sont <= à ce ratio de ses PV max sort blessé de la mission.
const WOUNDED_HP_RATIO: float = 0.25
## Part de l'XP de mission accordée en cas de défaite.
const DEFEAT_XP_RATIO: float = 0.25

## Poison : PV perdus au début de chaque tour de l'unité empoisonnée.
const POISON_DAMAGE: int = 2

## Brouillard de guerre : les ennemis (et plus tard les objets) restent cachés tant qu'aucun
## soldat ne les voit. Vision = distance (cases) + ligne de vue. false = tout est visible.
const FOG_OF_WAR: bool = true
const VISION_RANGE: int = 9

## Pause (secondes) après une action, pour laisser lire le résultat.
const ACTION_PAUSE: float = 0.35

## Silhouette translucide visible à travers le relief (0 = désactivée).
const XRAY_ALPHA: float = 0.25

const DEFAULT_PLAYER_COLOR: Color = Color(0.35, 0.6, 1.0)
const CLASS_COLORS: Dictionary = {
	&"assault": Color(0.35, 0.6, 1.0),
	&"sniper": Color(0.4, 0.85, 0.45),
	&"medic": Color(0.95, 0.95, 0.95),
}


static func get_cover_penalty(cover: int) -> int:
	match cover:
		GridService.Cover.PARTIAL:
			return COVER_PARTIAL_PENALTY
		GridService.Cover.TOTAL:
			return COVER_TOTAL_PENALTY
	return 0


static func get_class_color(class_id: StringName) -> Color:
	return CLASS_COLORS.get(class_id, DEFAULT_PLAYER_COLOR)
