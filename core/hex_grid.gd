class_name HexGrid
extends RefCounted
## Géométrie d'une grille hexagonale (hexagones « pointe en haut », coordonnées axiales).
## Une case = Vector2i(q, r). Aucun état, aucune scène : que des fonctions statiques.

const SQRT3: float = 1.7320508
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
	Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]


static func neighbors(hex: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for direction: Vector2i in DIRECTIONS:
		out.append(hex + direction)
	return out


## Nombre de pas entre deux cases.
static func distance(a: Vector2i, b: Vector2i) -> int:
	var dq: int = a.x - b.x
	var dr: int = a.y - b.y
	return (absi(dq) + absi(dq + dr) + absi(dr)) / 2


## Toutes les cases à `radius` pas ou moins de `center`.
static func within(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for q: int in range(-radius, radius + 1):
		for r: int in range(maxi(-radius, -q - radius), mini(radius, -q + radius) + 1):
			out.append(center + Vector2i(q, r))
	return out


static func to_pixel(hex: Vector2i, hex_size: float) -> Vector2:
	return Vector2(hex_size * SQRT3 * (hex.x + hex.y * 0.5), hex_size * 1.5 * hex.y)


static func from_pixel(point: Vector2, hex_size: float) -> Vector2i:
	var q: float = (SQRT3 / 3.0 * point.x - point.y / 3.0) / hex_size
	var r: float = (2.0 / 3.0 * point.y) / hex_size
	# Arrondi en coordonnées cubiques.
	var x: float = q
	var z: float = r
	var y: float = -x - z
	var rx: float = roundf(x)
	var ry: float = roundf(y)
	var rz: float = roundf(z)
	var dx: float = absf(rx - x)
	var dy: float = absf(ry - y)
	var dz: float = absf(rz - z)
	if dx > dy and dx > dz:
		rx = -ry - rz
	elif dy > dz:
		ry = -rx - rz
	else:
		rz = -rx - ry
	return Vector2i(int(rx), int(rz))


## Les six sommets d'un hexagone centré en `center`.
static func corners(center: Vector2, hex_size: float) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in 6:
		var angle: float = deg_to_rad(60.0 * i - 30.0)
		points.append(center + Vector2(cos(angle), sin(angle)) * hex_size)
	return points


## Clé entière d'une case (pour la sauvegarde : coordonnées entre -64 et 191).
static func to_key(hex: Vector2i) -> int:
	return (hex.x + 64) * 256 + (hex.y + 64)


static func from_key(key: int) -> Vector2i:
	return Vector2i(key / 256 - 64, key % 256 - 64)
