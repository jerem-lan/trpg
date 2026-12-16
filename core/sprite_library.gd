class_name SpriteLibrary
extends RefCounted
## Associe les unités à leurs dossiers de sprites pixel art.
## Pour ajouter un personnage : copier son export Pixellab dans res://art/units/<nom>/
## (dossiers "animations" et "rotations"), puis l'ajouter ici. Un ennemi peut aussi définir
## `sprite_folder` / `sprite_height` dans sa ressource EnemyData (prioritaire).

const DEFAULT_PLAYER_FOLDER: String = "res://art/units/soldier"
## id de classe -> dossier. Les classes absentes utilisent DEFAULT_PLAYER_FOLDER.
const PLAYER_CLASS_FOLDERS: Dictionary = {
	# &"sniper": "res://art/units/sniper",
	# &"medic": "res://art/units/medic",
}
## id d'ennemi -> {dossier, hauteur du canevas en mètres}. Sans effet si le dossier n'existe pas.
## Hauteur : le raptor (canevas 68 px) mesure ~2 m de long à 2.7 ; l'alpha est plus grand.
const ENEMY_SPRITES: Dictionary = {
	&"raptor": {"folder": "res://art/units/raptor", "height": 2.7},
	&"alpha_raptor": {"folder": "res://art/units/raptor", "height": 3.6},
}


static func folder_for_class(class_id: StringName) -> String:
	return PLAYER_CLASS_FOLDERS.get(class_id, DEFAULT_PLAYER_FOLDER)


## Sprite d'un ennemi de la bibliothèque : {"folder": ..., "height": ...} ou {} s'il n'y en a pas.
static func sprite_for_enemy(enemy_id: StringName) -> Dictionary:
	var entry: Dictionary = ENEMY_SPRITES.get(enemy_id, {})
	if entry.is_empty():
		return {}
	if not ResourceLoader.exists("%s/rotations/south.png" % String(entry["folder"])):
		return {}
	return entry
