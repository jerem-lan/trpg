class_name SaveData
extends Resource
## Racine de la sauvegarde. Tout ce qui est ici est persisté sur disque.

## Version 3 : ressources de colonie (bois, pierre, nourriture, rare), colons, jours.
const CURRENT_VERSION: int = 3

@export var version: int = CURRENT_VERSION
## Jour en cours (le premier jour est le jour 1).
@export var day: int = 1
## Ressources de la colonie : id (voir Economy) -> montant.
@export var resources: Dictionary[StringName, int] = {}
## Population civile (consomme de la nourriture ; travaillera dans les bâtiments).
@export var colonists: int = 6
@export var roster: Array[UnitData] = []
## Stock d'équipement possédé : id d'équipement -> quantité (portés + en réserve).
@export var inventory: Dictionary[StringName, int] = {}
@export var unlocked_tech_ids: Array[StringName] = []
@export var next_unit_id: int = 0
@export var missions_completed: int = 0
## Date de la dernière sauvegarde (secondes Unix), pour les menus et "Continuer".
@export var saved_unix: int = 0
## Bâtiments posés sur les emplacements de la base.
@export var buildings: Array[BuildingState] = []
## Expéditions de récolte en cours (colons envoyés).
@export var gatherings: Array[GatherExpedition] = []
@export var gather_serial: int = 0
## Missions d'histoire réussies (identifiants).
@export var completed_story_ids: Array[StringName] = []
## Expéditions proposées (générées, donc sauvegardées pour rester les mêmes d'une session à l'autre).
@export var expeditions: Array[MissionData] = []
## Compteur pour numéroter les expéditions générées.
@export var expedition_serial: int = 0
## Dernier jour où les expéditions ont été renouvelées.
@export var expedition_refresh_day: int = 1

## --- Carte du monde ---
## Graine du relief (0 = pas encore créée : WorldService.ensure_initialized la tire).
@export var world_seed: int = 0
## Cases explorées (clés HexGrid.to_key).
@export var world_revealed: PackedInt32Array = PackedInt32Array()
## Position de l'équipe sur la carte (0, 0 = la colonie).
@export var party_q: int = 0
@export var party_r: int = 0
## Soldats de l'équipe. Elle se compose à la colonie et ne change plus tant qu'elle est dehors.
@export var party_ids: Array[StringName] = []
## Avant-postes bâtis sur la carte du monde.
@export var outposts: Array[OutpostState] = []
## Dialogues déjà affichés (ids), pour qu'ils ne se répètent pas.
@export var seen_dialogue_ids: Array[StringName] = []
