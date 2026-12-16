@tool
class_name EnemyData
extends Resource
## Définition d'un ennemi (donnée statique). Référencée par MissionData.enemies.

@export var id: StringName = &""
@export var display_name: String = "Hostile"
@export var stats: UnitStats = null
@export var color: Color = Color(0.85, 0.25, 0.25)
## Distance (en cases) à laquelle l'ennemi remarque un soldat et passe à l'attaque.
## 0 = toujours en alerte dès le début. Tant qu'il n'est pas alerté, il reste en veille.
## Un ennemi alerté, ou touché, alerte aussi ses alliés proches.
@export var aggro_range: int = 8
## Modèle 3D de la créature (scène .tscn ou .glb). Vide = modèle de soldat teinté par défaut.
## Origine aux pieds, regard vers -Z. Si le modèle contient un AnimationPlayer, les animations
## dont le nom contient idle / walk / attack / hit / die / jump sont jouées automatiquement.
@export var model_scene: PackedScene = null
## Sprite pixel art (export Pixellab, voir UnitSprite). Dossier du type res://art/units/raptor
## contenant "animations" et "rotations". S'il est renseigné, il remplace model_scene.
@export_dir var sprite_folder: String = ""
## Hauteur en mètres du canevas du sprite (le soldat 32x32 : 1.9). Grandes créatures : 3, 4...
@export_range(0.5, 10.0, 0.1) var sprite_height: float = 1.9
## Échelle appliquée au modèle (1 case = 1 m).
@export var model_scale: float = 1.0
## Rotation du modèle autour de la verticale (degrés). Un modèle qui avance à reculons :
## mettre 180. Un modèle de côté : 90 ou -90.
@export_range(-180.0, 180.0, 1.0) var model_yaw_degrees: float = 0.0
## Compétences spéciales (bond, charge...). Voir AbilityData.
@export var abilities: Array[AbilityData] = []
## Profil d'IA : &"default" (fonce et tire), &"pack" (meute : focalise la cible déjà engagée),
## &"kiter" (tireur : recule avant de tirer s'il est menacé).
@export var behavior: StringName = &"default"
## Statut infligé à chaque coup au but (ex. &"poison"), &"" = aucun.
@export var on_hit_status: StringName = &""
@export var on_hit_status_turns: int = 3
## XP bonus accordée à l'unité qui l'élimine.
## Poids de la créature dans le budget d'ennemis des expéditions générées (1 = petite, 3 = massive).
@export_range(1, 6) var threat: int = 1
@export var xp_value: int = 25
@export var loot_credits: int = 10
@export var loot_materials: int = 1


## Première compétence du type demandé, ou null.
func get_ability(kind: AbilityData.Kind) -> AbilityData:
	for ability: AbilityData in abilities:
		if ability != null and ability.kind == kind:
			return ability
	return null


## Ennemi de base, utilisé quand une mission n'en définit aucun (combat de test).
static func make_grunt(number: int = 1) -> EnemyData:
	var enemy: EnemyData = EnemyData.new()
	enemy.id = StringName("grunt_%d" % number)
	enemy.display_name = "Hostile"
	enemy.stats = UnitStats.new()
	enemy.stats.max_hp = 8
	enemy.stats.move_range = 4
	enemy.stats.attack_range = 4
	enemy.stats.damage = 3
	enemy.stats.accuracy = 65
	enemy.stats.initiative = 4
	return enemy
