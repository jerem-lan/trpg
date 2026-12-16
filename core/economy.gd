class_name Economy
extends RefCounted
## Les ressources de la colonie et les conversions de prix / butins.
## Une « quantité » est un Dictionary { id de ressource : montant }.
##
## Les données existantes (coût d'un équipement, récompense d'une mission) sont encore écrites
## en « points » : cost_from_points / loot_from_points les convertissent en bois, pierre,
## nourriture. Plus tard, on pourra donner de vraies listes de coûts sans toucher aux appelants.

const WOOD: StringName = &"wood"
const STONE: StringName = &"stone"
const FOOD: StringName = &"food"
const RARE: StringName = &"rare"

const ORDER: Array[StringName] = [WOOD, STONE, FOOD, RARE]
const LABELS: Dictionary = {
	WOOD: "Bois",
	STONE: "Pierre",
	FOOD: "Nourriture",
	RARE: "Matériau rare",
}


static func label(id: StringName) -> String:
	return LABELS.get(id, String(id))


## Prix payé en bois et en pierre ; `rare` = matériaux rares en plus.
static func cost_from_points(points: int, rare: int = 0) -> Dictionary:
	var cost: Dictionary = {}
	var wood: int = roundi(points * ColonyRules.COST_WOOD_SHARE)
	if wood > 0:
		cost[WOOD] = wood
	if points - wood > 0:
		cost[STONE] = points - wood
	if rare > 0:
		cost[RARE] = rare
	return cost


## Butin de `points` répartis selon les poids du biome (bois / pierre / nourriture).
static func loot_from_points(points: int, rare: int, biome: BiomeData) -> Dictionary:
	var weights: Dictionary = biome.get_loot_weights() if biome != null \
			else ColonyRules.DEFAULT_LOOT_WEIGHTS
	var loot: Dictionary = split_points(points, weights)
	if rare > 0:
		loot[RARE] = rare
	return loot


## Répartit `points` selon des poids { id : poids } (le reste va au plus gros poids).
static func split_points(points: int, weights: Dictionary) -> Dictionary:
	var total_weight: float = 0.0
	for id: StringName in weights:
		total_weight += float(weights[id])
	var loot: Dictionary = {}
	if points <= 0 or total_weight <= 0.0:
		return loot
	var given: int = 0
	var best_id: StringName = &""
	var best_weight: float = -1.0
	for id: StringName in weights:
		var share: int = floori(points * float(weights[id]) / total_weight)
		loot[id] = share
		given += share
		if float(weights[id]) > best_weight:
			best_weight = float(weights[id])
			best_id = id
	loot[best_id] = int(loot.get(best_id, 0)) + (points - given)
	return loot


## Butin complet d'un combat (butin des ennemis + récompense), converti en ressources.
static func loot_for(result: MissionResult, mission: MissionData) -> Dictionary:
	var biome: BiomeData = ContentLibrary.get_biome(mission.biome_id) if mission != null else null
	return loot_from_points(result.credits_looted, result.materials_looted, biome)


## Ex. : "Bois 24, Pierre 18, Matériau rare 3". Les montants nuls sont omis.
static func describe(amounts: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for id: StringName in ORDER:
		var value: int = int(amounts.get(id, 0))
		if value > 0:
			parts.append("%s %d" % [label(id), value])
	return ", ".join(parts) if not parts.is_empty() else "rien"
