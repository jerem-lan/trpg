@tool
class_name MapChunkData
extends Resource
## Morceau de carte dessiné à la main (6x6 cases), assemblé avec d'autres par MapGenerator.
## Il peut être tourné et retourné à l'assemblage : dessine-le sans orientation particulière.
## Symboles du plan : .  sol   #  mur   o  couvert bas   ~  trou
## (les départs P/E et les objectifs X/T sont placés par le générateur, pas ici).

## Taille d'un morceau (carré) : ne pas changer, tous les morceaux doivent la partager.
const SIZE: int = 6

@export var id: StringName = &""
@export_multiline var layout: String = ""
## Altitude de chaque case (chiffres 0 à 2), même disposition que `layout`. Vide = tout à plat.
@export_multiline var heights: String = ""
## Étiquettes : &"start" = morceau de départ du joueur (coin bas-gauche). Les autres (open, cover,
## ruins, hill, water...) servent à filtrer via MapGenParams.tags.
@export var tags: Array[StringName] = []
## Chance relative d'être tiré (1 = normal).
@export var weight: float = 1.0
