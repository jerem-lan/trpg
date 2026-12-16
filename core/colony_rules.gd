class_name ColonyRules
extends RefCounted
## Règles de la colonie : temps, nourriture, démarrage. UN SEUL endroit pour équilibrer
## (et plus tard pour les modes de difficulté : il suffira de remplacer ces valeurs).

## --- Départ d'une nouvelle partie ---
const STARTING_COLONISTS: int = 6
const STARTING_RESOURCES: Dictionary = {
	&"wood": 150,
	&"stone": 100,
	&"food": 40,
	&"rare": 20,
}

## --- Nourriture ---
const FOOD_PER_COLONIST_PER_DAY: int = 1
## Famine (nourriture à 0) : colons perdus par jour. Les soldats ne sont jamais touchés.
const STARVATION_COLONIST_LOSS: int = 1
## Une alerte s'affiche quand il reste moins de jours de nourriture que cette valeur.
const LOW_FOOD_WARNING_DAYS: int = 3

## --- Base ---
## Nombre d'emplacements de bâtiments.
const BASE_PLOT_COUNT: int = 8
## Logements sans aucune habitation (la population ne grandit pas au-delà).
const BASE_HOUSING: int = 6
## Tous les N jours, un colon arrive si la colonie mange à sa faim et qu'il reste de la place.
const COLONIST_GROWTH_DAYS: int = 3
## Effet de bâtiment -> ressource produite chaque jour.
const PRODUCTION_EFFECTS: Dictionary = {
	&"wood_per_day": &"wood",
	&"stone_per_day": &"stone",
	&"food_per_day": &"food",
}

## --- Recrutement d'un soldat : il vient de la population ---
const RECRUIT_COLONISTS: int = 1
## Matériau rare demandé = prix de la classe (en points) x ce ratio, au moins RECRUIT_MIN_RARE.
const RECRUIT_RARE_RATIO: float = 0.1
const RECRUIT_MIN_RARE: int = 3

## --- Expéditions de récolte (colons) ---
const MAX_GATHER_EXPEDITIONS: int = 3
const GATHER_DURATIONS: Array[int] = [2, 3, 4]
## Ressources rapportées par colon et par jour (avant tirage de ±15 %).
const GATHER_POINTS_PER_COLONIST_DAY: int = 5
## Le biome ou le choix « priorité » multiplie le poids de la ressource visée.
const GATHER_FOCUS_MULTIPLIER: float = 3.0
## Probabilité de rencontre = base x jours x danger du biome, plafonnée.
const GATHER_ATTACK_BASE_CHANCE: float = 0.12
const GATHER_ATTACK_MAX_CHANCE: float = 0.7
## Jours dont dispose le joueur pour envoyer l'escouade au secours des colons.
const RESCUE_DEADLINE_DAYS: int = 2
## Part des colons perdue (et du rapport) si le secours échoue ou arrive trop tard.
const RESCUE_LOSS_RATIO: float = 0.5

## --- Temps ---
## Jours de convalescence d'un soldat blessé.
const WOUND_RECOVERY_DAYS: int = 3
## Toutes les N jours, la plus ancienne expédition proposée est remplacée.
const EXPEDITION_REFRESH_DAYS: int = 5

## --- Conversion des anciens « points » (crédits) en ressources ---
## Un prix de P points se paie en bois (part ci-dessous) et en pierre (le reste).
const COST_WOOD_SHARE: float = 0.55
## Répartition par défaut d'un butin de P points (si le biome n'en définit pas).
const DEFAULT_LOOT_WEIGHTS: Dictionary = {&"wood": 0.4, &"stone": 0.3, &"food": 0.3}
