@tool
class_name DialogueData
extends Resource
## Une scène de dialogue (bulles) : QUAND elle s'affiche (déclencheur) et CE QUI se dit (texte).
## Un fichier .tres par dialogue dans res://data/definitions/dialogues/ : il suffit d'en ajouter un.
## Chaque dialogue ne s'affiche qu'UNE fois par partie (il est ensuite noté comme « vu »).
##
## Le déclencheur est un ÉTAT du jeu : dès qu'il est vrai (et que le dialogue n'a pas été vu),
## les bulles s'affichent au prochain moment calme du Hub. Rien n'est manqué, même sur une
## ancienne sauvegarde.

enum Trigger {
	GAME_START,       ## Dès l'ouverture de la partie.
	DAY_REACHED,      ## Jour atteint : trigger_value = numéro du jour.
	STORY_AVAILABLE,  ## Une mission d'histoire devient la mission en cours : trigger_id = id de la mission.
	STORY_COMPLETED,  ## Une mission d'histoire est terminée : trigger_id = id de la mission.
	AT_MISSION,       ## L'équipe arrive sur le lieu d'une mission : trigger_id = id (vide = n'importe laquelle).
	BIOME_REACHED,    ## L'équipe entre dans un biome pour la 1re fois : trigger_id = plains / ruins / highlands.
	OUTPOSTS_BUILT,   ## Nombre d'avant-postes terminés : trigger_value = nombre.
	MISSIONS_DONE,    ## Nombre de combats gagnés : trigger_value = nombre.
	BUILDING_BUILT,   ## Un bâtiment est construit : trigger_id = id du bâtiment (housing, barracks...).
}

@export var id: StringName = &""
## Titre libre, pour s'y retrouver (jamais affiché).
@export var title: String = ""
@export var trigger: Trigger = Trigger.GAME_START
## Selon le déclencheur : id de mission, de biome ou de bâtiment.
@export var trigger_id: StringName = &""
## Selon le déclencheur : numéro de jour, nombre d'avant-postes ou de victoires.
@export var trigger_value: int = 1
## Condition en plus (facultative) : cette mission d'histoire doit être terminée.
@export var requires_story: StringName = &""
## Si plusieurs dialogues se déclenchent en même temps, le plus petit « order » passe en premier.
@export var order: int = 0
## Le texte. Une réplique par ligne :
##   Nom | Ce que dit le personnage
## Une ligne SANS « | » est de la narration (texte en italique, sans nom).
## Les lignes vides et celles qui commencent par # sont ignorées (notes).
## Mots spéciaux : {chef} = le premier soldat de l'équipe, {jour} = le numéro du jour.
@export_multiline var script_text: String = ""


## Les répliques : un tableau de { "speaker": String, "text": String } ("speaker" vide = narration).
func get_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: String in script_text.split("\n"):
		var line: String = raw.strip_edges()
		if line == "" or line.begins_with("#"):
			continue
		var separator: int = line.find("|")
		if separator > 0:
			out.append({
				"speaker": line.substr(0, separator).strip_edges(),
				"text": line.substr(separator + 1).strip_edges(),
			})
		else:
			out.append({"speaker": "", "text": line.trim_prefix("|").strip_edges()})
	return out
