class_name GridService
extends Node
## Service de grille : conversions monde 3D <-> cases, pathfinding, portées, ligne de vue,
## occupation, et relief (3 niveaux). Tout est exprimé en cases (Vector2i) + une altitude
## entière par case ; la 3D n'intervient que dans les conversions. Aucune logique de jeu ici.
##
## Règles de relief (constantes ci-dessous, faciles à changer) :
##  - on passe d'une case à sa voisine si l'écart d'altitude est au plus MAX_STEP_HEIGHT ;
##  - la vue est une vraie droite 3D entre les yeux du tireur et de la cible : un tireur en
##    hauteur voit par-dessus les obstacles bas, un mur ou un relief plus haut que la droite bloque ;
##  - un tireur plus haut que sa cible gagne HIGH_GROUND_RANGE_BONUS case(s) de portée.

## Niveau de protection d'une case face à un tireur donné.
enum Cover { NONE, PARTIAL, TOTAL }

## 4 voisins (mouvement sans diagonales).
const NEIGHBORS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const NO_CELL: Vector2i = Vector2i(-9999, -9999)

## Écart d'altitude maximal franchissable en un pas.
const MAX_STEP_HEIGHT: int = 1
const HIGH_GROUND_RANGE_BONUS: int = 1
## Hauteur des yeux au-dessus du sol de la case (m).
const EYE_HEIGHT: float = 0.9

## Zone de clic d'une unité : sphère centrée à cette hauteur (m), de ce rayon (m).
const UNIT_PICK_HEIGHT: float = 0.65
const UNIT_PICK_RADIUS: float = 0.45
## Pas (m) de la marche du rayon de la souris à travers le relief.
const PICK_STEP: float = 0.05

var cell_size: float = 1.0

var _map: BattleMap
var _astar: AStar2D = AStar2D.new()
var _bounds: Rect2i = Rect2i()
var _occupants: Dictionary[Vector2i, Node3D] = {}


func setup(battle_map: BattleMap) -> void:
	_map = battle_map
	cell_size = battle_map.cell_size
	_bounds = Rect2i(Vector2i.ZERO, battle_map.grid_size)
	_occupants.clear()
	_rebuild_astar()


# ============================================================================
# Pathfinding (AStar2D : un point par case, une arête par pas franchissable)
# ============================================================================

func _rebuild_astar() -> void:
	_astar = AStar2D.new()
	for x: int in range(_bounds.position.x, _bounds.end.x):
		for y: int in range(_bounds.position.y, _bounds.end.y):
			var cell: Vector2i = Vector2i(x, y)
			if _is_terrain_walkable(cell):
				_astar.add_point(_cell_id(cell), Vector2(cell))
	# Chaque arête n'est créée qu'une fois (vers la droite et vers le bas).
	for x: int in range(_bounds.position.x, _bounds.end.x):
		for y: int in range(_bounds.position.y, _bounds.end.y):
			var cell: Vector2i = Vector2i(x, y)
			if not _is_terrain_walkable(cell):
				continue
			for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var next: Vector2i = cell + direction
				if is_walkable(next) and can_step(cell, next):
					_astar.connect_points(_cell_id(cell), _cell_id(next), true)


func _cell_id(cell: Vector2i) -> int:
	return cell.y * _bounds.size.x + cell.x


@warning_ignore("integer_division")
func _id_cell(id: int) -> Vector2i:
	return Vector2i(id % _bounds.size.x, id / _bounds.size.x)


func _is_terrain_walkable(cell: Vector2i) -> bool:
	return _map.is_cell_walkable(cell)


## Peut-on passer de `a` à `b` (voisines) ? Dépend uniquement du relief, pas des unités.
func can_step(a: Vector2i, b: Vector2i) -> bool:
	return absi(get_height(a) - get_height(b)) <= MAX_STEP_HEIGHT


# ============================================================================
# Conversions (la case (x, y) est le point monde (x, altitude, y) de la carte)
# ============================================================================

func get_bounds() -> Rect2i:
	return _bounds


## Altitude entière de la case (0 = sol, jusqu'à BattleMap.MAX_LEVEL).
func get_height(cell: Vector2i) -> int:
	return _map.get_height(cell)


## Centre de la case en coordonnées globales, à la surface du sol (relief compris).
func cell_to_world(cell: Vector2i) -> Vector3:
	return _map.to_global(Vector3(
			(cell.x + 0.5) * cell_size, _map.get_surface_y(cell), (cell.y + 0.5) * cell_size))


## Case sous un point monde (l'altitude n'est pas utilisée).
func world_to_cell(world_position: Vector3) -> Vector2i:
	var local: Vector3 = _map.to_local(world_position)
	return Vector2i(floori(local.x / cell_size), floori(local.z / cell_size))


func get_center_world() -> Vector3:
	return _map.get_center_world()


## Case sous la souris : d'abord une unité (on clique sur son corps, pas sur ses pieds),
## sinon la première case de relief touchée par le rayon de la caméra. NO_CELL si rien.
func mouse_to_cell() -> Vector2i:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return NO_CELL
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var origin: Vector3 = camera.project_ray_origin(mouse)
	var direction: Vector3 = camera.project_ray_normal(mouse)

	var best_cell: Vector2i = NO_CELL
	var best_depth: float = INF
	for cell: Vector2i in _occupants:
		var chest: Vector3 = _occupants[cell].global_position + Vector3(0.0, UNIT_PICK_HEIGHT, 0.0)
		var depth: float = (chest - origin).dot(direction)
		var distance: float = (chest - (origin + direction * depth)).length()
		if distance <= UNIT_PICK_RADIUS and depth < best_depth:
			best_depth = depth
			best_cell = cell
	if best_cell != NO_CELL:
		return best_cell
	return _pick_terrain_cell(origin, direction)


## Avance le long du rayon dans la tranche d'altitude de la carte et renvoie la première
## case dont le volume contient le point (fonctionne aussi pour les flancs des falaises).
func _pick_terrain_cell(origin: Vector3, direction: Vector3) -> Vector2i:
	if direction.y > -0.0001:
		return NO_CELL
	var base_y: float = _map.global_position.y
	var top_y: float = base_y + BattleMap.MAX_LEVEL * BattleMap.LEVEL_HEIGHT \
			+ BattleMap.OBSTACLE_HEIGHT + 0.1
	var bottom_y: float = base_y - 0.2
	var t: float = maxf((top_y - origin.y) / direction.y, 0.0)
	var t_end: float = (bottom_y - origin.y) / direction.y
	while t <= t_end:
		var point: Vector3 = origin + direction * t
		var cell: Vector2i = world_to_cell(point)
		if is_in_bounds(cell) and not _map.is_hole(cell):
			var top: float = base_y + _map.get_surface_y(cell) + _map.get_obstacle_height(cell)
			if point.y <= top:
				return cell
		t += PICK_STEP
	return NO_CELL


# ============================================================================
# Requêtes de grille
# ============================================================================

func is_in_bounds(cell: Vector2i) -> bool:
	return _bounds.has_point(cell)


## Terrain praticable (hors occupation).
func is_walkable(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and _is_terrain_walkable(cell)


## Praticable ET non occupée.
func is_free(cell: Vector2i) -> bool:
	return is_walkable(cell) and not _occupants.has(cell)


func get_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


# ============================================================================
# Occupation (les unités bloquent le passage, mais pas la vue)
# ============================================================================

func set_occupant(cell: Vector2i, occupant: Node3D) -> void:
	_occupants[cell] = occupant
	var id: int = _cell_id(cell)
	if is_in_bounds(cell) and _astar.has_point(id):
		_astar.set_point_disabled(id, true)


func clear_occupant(cell: Vector2i) -> void:
	_occupants.erase(cell)
	var id: int = _cell_id(cell)
	if is_in_bounds(cell) and _astar.has_point(id):
		_astar.set_point_disabled(id, false)


func move_occupant(from: Vector2i, to: Vector2i) -> void:
	var occupant: Node3D = _occupants.get(from) as Node3D
	if occupant == null:
		return
	clear_occupant(from)
	set_occupant(to, occupant)


func get_occupant(cell: Vector2i) -> Node3D:
	return _occupants.get(cell) as Node3D


# ============================================================================
# Chemins et portées
# ============================================================================

## Chemin de `from` à `to` (les deux inclus). Vide si inaccessible.
## La case de départ est occupée par le déplaceur : on la libère le temps du calcul.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not is_in_bounds(from) or not is_in_bounds(to):
		return path
	var from_id: int = _cell_id(from)
	var to_id: int = _cell_id(to)
	if not _astar.has_point(from_id) or not _astar.has_point(to_id):
		return path
	var from_was_disabled: bool = _astar.is_point_disabled(from_id)
	_astar.set_point_disabled(from_id, false)
	var ids: PackedInt64Array = _astar.get_id_path(from_id, to_id)
	_astar.set_point_disabled(from_id, from_was_disabled)
	for id: int in ids:
		path.append(_id_cell(id))
	return path


## Cases atteignables en `max_cost` pas : case -> coût. Inclut `origin` (coût 0).
## Respecte les unités (case occupée) ET le relief (écart d'altitude).
func get_reachable_cells(origin: Vector2i, max_cost: int) -> Dictionary[Vector2i, int]:
	var costs: Dictionary[Vector2i, int] = {origin: 0}
	var frontier: Array[Vector2i] = [origin]
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_cost: int = costs[current]
		if current_cost >= max_cost:
			continue
		for direction: Vector2i in NEIGHBORS:
			var next: Vector2i = current + direction
			if costs.has(next) or not is_free(next) or not can_step(current, next):
				continue
			costs[next] = current_cost + 1
			frontier.append(next)
	return costs


## Cases dans la portée (distance de Manhattan), sans tenir compte de la vue ni du relief.
func get_cells_in_range(origin: Vector2i, attack_range: int,
		include_origin: bool = false) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dx: int in range(-attack_range, attack_range + 1):
		for dy: int in range(-attack_range, attack_range + 1):
			if absi(dx) + absi(dy) > attack_range:
				continue
			var cell: Vector2i = origin + Vector2i(dx, dy)
			if not is_in_bounds(cell) or (cell == origin and not include_origin):
				continue
			cells.append(cell)
	return cells


## Bonus de portée de `from` sur `to` : plus haut que la cible = +HIGH_GROUND_RANGE_BONUS.
func get_high_ground_bonus(from: Vector2i, to: Vector2i) -> int:
	return HIGH_GROUND_RANGE_BONUS if get_height(from) > get_height(to) else 0


## Cases touchables depuis `origin` : dans la portée (bonus de hauteur compris) ET en vue.
func get_attackable_cells(origin: Vector2i, attack_range: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in get_cells_in_range(origin, attack_range + HIGH_GROUND_RANGE_BONUS):
		if get_distance(origin, cell) > attack_range + get_high_ground_bonus(origin, cell):
			continue
		if is_walkable(cell) and has_line_of_sight(origin, cell):
			cells.append(cell)
	return cells


# ============================================================================
# Couvert (directionnel : dépend de la position du tireur)
# ============================================================================

## Protection de la case `target` face à un tireur placé en `shooter`.
## On regarde la case voisine de la cible située du côté du tireur, sur l'axe dominant
## (les deux axes si le tireur est exactement en diagonale) : un mur donne un couvert
## total, un couvert bas un couvert partiel. Un tireur sur le flanc (côté sans objet) ignore
## donc le couvert. Un tireur plus HAUT que la cible réduit la protection d'un cran.
## Un objet posé plus bas que la cible ne la protège pas.
func get_cover(shooter: Vector2i, target: Vector2i) -> Cover:
	var delta: Vector2i = shooter - target
	if delta == Vector2i.ZERO:
		return Cover.NONE
	var best: Cover = Cover.NONE
	var candidates: Array[Vector2i] = []
	if absi(delta.x) >= absi(delta.y) and delta.x != 0:
		candidates.append(target + Vector2i(signi(delta.x), 0))
	if absi(delta.y) >= absi(delta.x) and delta.y != 0:
		candidates.append(target + Vector2i(0, signi(delta.y)))
	for neighbor: Vector2i in candidates:
		if not is_in_bounds(neighbor) or get_height(neighbor) < get_height(target):
			continue
		var level: Cover = Cover.NONE
		if _map.is_wall(neighbor):
			level = Cover.TOTAL
		elif _map.is_low_cover(neighbor):
			level = Cover.PARTIAL
		best = maxi(best, level) as Cover
	if best != Cover.NONE and get_height(shooter) > get_height(target):
		best = (best - 1) as Cover
	return best


# ============================================================================
# Ligne de vue (droite 3D entre les yeux, relief et obstacles comme écrans)
# ============================================================================

## Une case porte-t-elle un mur ?
func blocks_sight(cell: Vector2i) -> bool:
	return _map.blocks_sight(cell)


## Case occupée par un objet (mur ou couvert bas).
func is_obstacle(cell: Vector2i) -> bool:
	return _map.is_wall(cell) or _map.is_low_cover(cell) or _map.is_terminal(cell)


func is_hole(cell: Vector2i) -> bool:
	return _map.is_hole(cell)


## Sommet de ce qui peut cacher la vue sur cette case (m). Un trou ne cache rien.
func _blocker_top(cell: Vector2i) -> float:
	if _map.is_hole(cell):
		return -1000000.0
	return _map.get_surface_y(cell) + _map.get_obstacle_height(cell)


## Vue dégagée de `from` (le tireur) vers `to`. La hauteur de la droite est celle des yeux du
## tireur, ce qui rend la vue DIRECTIONNELLE : voir d'en haut n'implique pas d'être vu d'en bas
## derrière un obstacle. Seules les cases traversées sont prises dans l'un ou l'autre sens
## (Bresenham n'est pas symétrique), pour que deux unités à plat se voient mutuellement.
func has_line_of_sight(from: Vector2i, to: Vector2i) -> bool:
	if from == to:
		return true
	var eye_from: float = _map.get_surface_y(from) + EYE_HEIGHT
	var eye_to: float = _map.get_surface_y(to) + EYE_HEIGHT
	return _is_line_clear(from, to, eye_from, eye_to, _line_cells(from, to)) \
			or _is_line_clear(from, to, eye_from, eye_to, _line_cells(to, from))


func _is_line_clear(from: Vector2i, to: Vector2i, eye_from: float, eye_to: float,
		cells: Array[Vector2i]) -> bool:
	var total: float = Vector2(to - from).length()
	for cell: Vector2i in cells:
		var progress: float = Vector2(cell - from).length() / total
		if _blocker_top(cell) > lerpf(eye_from, eye_to, progress):
			return false
	return true


## Cases traversées par la ligne de `from` à `to` (Bresenham), extrémités exclues.
func _line_cells(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var dx: int = absi(to.x - from.x)
	var dy: int = -absi(to.y - from.y)
	var step_x: int = 1 if from.x < to.x else -1
	var step_y: int = 1 if from.y < to.y else -1
	var error: int = dx + dy
	var current: Vector2i = from
	while current != to:
		var doubled: int = 2 * error
		if doubled >= dy:
			error += dy
			current.x += step_x
		if doubled <= dx:
			error += dx
			current.y += step_y
		if current != to:
			cells.append(current)
	return cells
