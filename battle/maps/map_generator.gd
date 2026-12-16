class_name MapGenerator
extends RefCounted
## Génère un plan de carte (layout + heights) en assemblant des morceaux dessinés à la main.
##
## Principe :
##  1. la carte est une grille de morceaux 6x6 tirés au hasard (tournés/retournés) ; le coin
##     bas-gauche reçoit un morceau "start" ;
##  2. des collines douces sont ajoutées, puis le relief est adouci (jamais plus d'un niveau
##     d'écart entre deux cases praticables) ;
##  3. des couverts bas sont semés ; départs joueur (coin bas-gauche) et ennemi (loin du joueur),
##     zone d'extraction et terminaux éventuels sont placés ;
##  4. tout est RELIÉ : si une case importante est isolée, un passage est creusé à travers
##     murs, couverts ou trous ;
##  5. la carte est validée (assez de départs, objectifs placés) ; sinon on retente avec une
##     autre graine.
## Le résultat est le même texte que celui d'une carte dessinée à la main.

const CHUNK_SIZE: int = 6
const MAX_ATTEMPTS: int = 40
const MAX_LEVEL: int = 2
const WALKABLE: String = ".PEX"
const NEIGHBORS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _params: MapGenParams = null
var _start_chunks: Array[MapChunkData] = []
var _body_chunks: Array[MapChunkData] = []
var _w: int = 0
var _h: int = 0
var _sym: PackedStringArray = PackedStringArray()
var _hgt: PackedInt32Array = PackedInt32Array()


## Génère une carte. Retourne {"layout": String, "heights": String, "seed": int, "ok": bool}
## ou un dictionnaire vide si les morceaux sont introuvables.
static func generate(params: MapGenParams) -> Dictionary:
	return MapGenerator.new()._run(params)


## Génère puis instancie la carte (à partir de la carte modèle). La graine est mémorisée
## dans la méta "generation_seed" du nœud. Retourne null en cas d'erreur.
static func create_map(params: MapGenParams) -> BattleMap:
	if params == null or params.template_map == null:
		push_error("MapGenerator : MapGenParams.template_map est vide.")
		return null
	var result: Dictionary = generate(params)
	if result.is_empty():
		return null
	var map: BattleMap = params.template_map.instantiate() as BattleMap
	if map == null:
		push_error("MapGenerator : la carte modèle n'a pas le script BattleMap en racine.")
		return null
	if params.ground_texture != null:
		map.ground_texture = params.ground_texture
		map.ground_texture_alt = params.ground_texture_alt
	map.layout = result["layout"]
	map.heights = result["heights"]
	map.set_meta("generation_seed", result["seed"])
	if not result["ok"]:
		push_warning("MapGenerator : aucune carte pleinement valide en %d essais (la dernière est utilisée)." % MAX_ATTEMPTS)
	return map


# ============================================================================
# Orchestration
# ============================================================================

func _run(params: MapGenParams) -> Dictionary:
	_params = params
	_load_chunks()
	if _body_chunks.is_empty() and _start_chunks.is_empty():
		push_error("MapGenerator : aucun morceau trouvé dans '%s'." % params.chunk_dir)
		return {}
	var base_seed: int = params.seed_value if params.seed_value != 0 else randi() % 1000000 + 1
	var valid: bool = false
	for attempt: int in MAX_ATTEMPTS:
		_rng.seed = base_seed + attempt * 7919
		valid = _build()
		if valid:
			break
	return {"layout": _to_layout(), "heights": _to_heights(), "seed": base_seed, "ok": valid}


func _load_chunks() -> void:
	_start_chunks.clear()
	_body_chunks.clear()
	for file_name: String in ResourceLoader.list_directory(_params.chunk_dir):
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var chunk: MapChunkData = load(_params.chunk_dir.path_join(clean)) as MapChunkData
		if chunk == null:
			continue
		if chunk.tags.has(&"start"):
			_start_chunks.append(chunk)
		elif _params.tags.is_empty() or _has_any_tag(chunk):
			_body_chunks.append(chunk)


func _has_any_tag(chunk: MapChunkData) -> bool:
	for tag: StringName in chunk.tags:
		if _params.tags.has(tag):
			return true
	return false


func _build() -> bool:
	_w = _params.chunks_x * CHUNK_SIZE
	_h = _params.chunks_y * CHUNK_SIZE
	_sym = PackedStringArray()
	_sym.resize(_w * _h)
	_hgt = PackedInt32Array()
	_hgt.resize(_w * _h)
	for i: int in _w * _h:
		_sym[i] = "."
		_hgt[i] = 0
	_stamp_chunks()
	_add_hills()
	_relax_heights()
	_scatter_cover()
	_place_spawns()
	_place_objectives()
	_connect_everything()
	return _validate()


# ============================================================================
# Assemblage des morceaux
# ============================================================================

func _stamp_chunks() -> void:
	for cy: int in _params.chunks_y:
		for cx: int in _params.chunks_x:
			var is_start: bool = cx == 0 and cy == _params.chunks_y - 1
			var pool: Array[MapChunkData] = _body_chunks
			if (is_start and not _start_chunks.is_empty()) or _body_chunks.is_empty():
				pool = _start_chunks
			var chunk: MapChunkData = _pick_weighted(pool)
			_stamp(chunk, cx * CHUNK_SIZE, cy * CHUNK_SIZE, _rng.randi_range(0, 3), _rng.randf() < 0.5)


func _pick_weighted(pool: Array[MapChunkData]) -> MapChunkData:
	var total: float = 0.0
	for chunk: MapChunkData in pool:
		total += maxf(chunk.weight, 0.0)
	var roll: float = _rng.randf() * total
	for chunk: MapChunkData in pool:
		roll -= maxf(chunk.weight, 0.0)
		if roll <= 0.0:
			return chunk
	return pool[pool.size() - 1]


func _stamp(chunk: MapChunkData, origin_x: int, origin_y: int, rotation: int, flip: bool) -> void:
	var rows: Array[String] = _parse_rows(chunk.layout)
	var height_rows: Array[String] = _parse_rows(chunk.heights)
	for y: int in CHUNK_SIZE:
		for x: int in CHUNK_SIZE:
			var source: Vector2i = _source_cell(x, y, rotation, flip)
			var symbol: String = _char_at(rows, source, ".")
			if not (symbol in [".", "#", "o", "~"]):
				symbol = "."
			var level: int = clampi(int(_char_at(height_rows, source, "0")), 0, MAX_LEVEL)
			var cell: Vector2i = Vector2i(origin_x + x, origin_y + y)
			_sym[_idx(cell)] = symbol
			_hgt[_idx(cell)] = level


## Case du morceau d'origine qui atterrit en (x, y) après retournement et rotation.
func _source_cell(x: int, y: int, rotation: int, flip: bool) -> Vector2i:
	var sx: int = (CHUNK_SIZE - 1 - x) if flip else x
	match rotation:
		1:
			return Vector2i(y, CHUNK_SIZE - 1 - sx)
		2:
			return Vector2i(CHUNK_SIZE - 1 - sx, CHUNK_SIZE - 1 - y)
		3:
			return Vector2i(CHUNK_SIZE - 1 - y, sx)
	return Vector2i(sx, y)


func _parse_rows(text: String) -> Array[String]:
	var rows: Array[String] = []
	for raw: String in text.split("\n"):
		var line: String = raw.strip_edges()
		if line != "":
			rows.append(line)
	return rows


func _char_at(rows: Array[String], cell: Vector2i, fallback: String) -> String:
	if cell.y < rows.size() and cell.x < rows[cell.y].length():
		return rows[cell.y][cell.x]
	return fallback


# ============================================================================
# Relief, couverts, départs, objectifs
# ============================================================================

func _add_hills() -> void:
	for i: int in _params.hill_count:
		var center: Vector2i = Vector2i.ZERO
		for attempt: int in 10:
			center = Vector2i(_rng.randi_range(3, _w - 4), _rng.randi_range(3, _h - 4))
			if not (center.x < CHUNK_SIZE and center.y >= _h - CHUNK_SIZE):
				break  # on évite la zone de départ du joueur
		var radius: int = _rng.randi_range(2, 3)
		for dx: int in range(-radius, radius + 1):
			for dy: int in range(-radius, radius + 1):
				var distance: int = absi(dx) + absi(dy)
				var cell: Vector2i = center + Vector2i(dx, dy)
				if distance > radius or not _in_grid(cell) or _sym[_idx(cell)] != ".":
					continue
				var raise_by: int = 2 if distance <= radius - 2 else 1
				_hgt[_idx(cell)] = mini(MAX_LEVEL, _hgt[_idx(cell)] + raise_by)


## Abaisse les cases trop hautes jusqu'à ce que deux cases praticables voisines
## ne diffèrent jamais de plus d'un niveau (sinon une falaise coupe la carte).
func _relax_heights() -> void:
	var changed: bool = true
	var guard: int = 0
	while changed and guard < 200:
		changed = false
		guard += 1
		for y: int in _h:
			for x: int in _w:
				var cell: Vector2i = Vector2i(x, y)
				if not _is_walkable(cell):
					continue
				for direction: Vector2i in NEIGHBORS:
					var next: Vector2i = cell + direction
					if _is_walkable(next) and _hgt[_idx(cell)] > _hgt[_idx(next)] + 1:
						_hgt[_idx(cell)] = _hgt[_idx(next)] + 1
						changed = true


func _scatter_cover() -> void:
	for y: int in _h:
		for x: int in _w:
			if x < CHUNK_SIZE and y >= _h - CHUNK_SIZE:
				continue  # le coin de départ reste dégagé
			var cell: Vector2i = Vector2i(x, y)
			if _sym[_idx(cell)] == "." and _rng.randf() < _params.extra_cover:
				_sym[_idx(cell)] = "o"


func _place_spawns() -> void:
	var corner: Vector2i = Vector2i(0, _h - 1)
	var floor_cells: Array[Vector2i] = _cells_with(".")
	floor_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _distance(a, corner) < _distance(b, corner))
	for i: int in mini(_params.player_spawns, floor_cells.size()):
		_sym[_idx(floor_cells[i])] = "P"

	var players: Array[Vector2i] = _cells_with("P")
	var far_cells: Array[Vector2i] = []
	for cell: Vector2i in _cells_with("."):
		var far_enough: bool = true
		for player: Vector2i in players:
			if _distance(cell, player) < _params.min_spawn_distance:
				far_enough = false
				break
		if far_enough:
			far_cells.append(cell)
	far_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _distance(a, corner) > _distance(b, corner))
	var pool: Array[Vector2i] = []
	pool.assign(far_cells.slice(0, maxi(_params.enemy_spawns * 3, 12)))
	_shuffle(pool)
	var chosen: Array[Vector2i] = []
	for cell: Vector2i in pool:
		if chosen.size() >= _params.enemy_spawns:
			break
		var spaced: bool = true
		for other: Vector2i in chosen:
			if _distance(cell, other) < 2:
				spaced = false
				break
		if spaced:
			chosen.append(cell)
	for cell: Vector2i in chosen:
		_sym[_idx(cell)] = "E"


func _place_objectives() -> void:
	if _params.extraction_size > 0:
		var corner: Vector2i = Vector2i.ZERO
		var floor_cells: Array[Vector2i] = _cells_with(".")
		floor_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return _distance(a, corner) < _distance(b, corner))
		for i: int in mini(_params.extraction_size, floor_cells.size()):
			_sym[_idx(floor_cells[i])] = "X"

	for i: int in _params.terminal_count:
		for attempt: int in 60:
			var cell: Vector2i = Vector2i(_rng.randi_range(0, _w - 1), _rng.randi_range(0, _h - 1))
			if _sym[_idx(cell)] != "." or not _is_far_from(cell, "P", 6) \
					or not _is_far_from(cell, "T", 6) or not _is_far_from(cell, "X", 4):
				continue
			if _count_neighbors_with(cell, ".") == 0:
				continue
			_sym[_idx(cell)] = "T"
			break


# ============================================================================
# Connexité : tout ce qui compte doit être atteignable depuis les départs du joueur
# ============================================================================

func _connect_everything() -> void:
	for iteration: int in 60:
		var reached: PackedByteArray = _flood_from_player()
		var missing: Array[Vector2i] = _find_unreached_targets(reached)
		if missing.is_empty():
			return
		_carve_to(missing[0], reached)
		_relax_heights()


## Cases praticables atteignables depuis le premier départ joueur (1 = atteignable).
func _flood_from_player() -> PackedByteArray:
	var reached: PackedByteArray = PackedByteArray()
	reached.resize(_w * _h)
	var players: Array[Vector2i] = _cells_with("P")
	if players.is_empty():
		return reached
	var queue: Array[Vector2i] = [players[0]]
	reached[_idx(players[0])] = 1
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for direction: Vector2i in NEIGHBORS:
			var next: Vector2i = cell + direction
			if not _is_walkable(next) or reached[_idx(next)] == 1:
				continue
			if absi(_hgt[_idx(cell)] - _hgt[_idx(next)]) > 1:
				continue
			reached[_idx(next)] = 1
			queue.append(next)
	return reached


## Cases à relier : départs, zone d'extraction, et une case voisine libre pour chaque terminal.
func _find_unreached_targets(reached: PackedByteArray) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for symbol: String in ["P", "E", "X"]:
		for cell: Vector2i in _cells_with(symbol):
			if reached[_idx(cell)] == 0:
				out.append(cell)
	for terminal: Vector2i in _cells_with("T"):
		var any_reached: bool = false
		var candidate: Vector2i = Vector2i(-1, -1)
		for direction: Vector2i in NEIGHBORS:
			var next: Vector2i = terminal + direction
			if not _in_grid(next):
				continue
			if reached[_idx(next)] == 1:
				any_reached = true
			elif candidate.x < 0 and _sym[_idx(next)] != "T":
				candidate = next
		if not any_reached and candidate.x >= 0:
			out.append(candidate)
	return out


@warning_ignore("integer_division")
## Creuse un passage (murs, couverts et trous deviennent du sol) de la zone atteinte à `target`.
func _carve_to(target: Vector2i, reached: PackedByteArray) -> void:
	var parent: PackedInt32Array = PackedInt32Array()
	parent.resize(_w * _h)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(_w * _h)
	var queue: Array[Vector2i] = []
	for i: int in _w * _h:
		parent[i] = -1
		if reached[i] == 1:
			seen[i] = 1
			queue.append(Vector2i(i % _w, i / _w))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == target:
			break
		for direction: Vector2i in NEIGHBORS:
			var next: Vector2i = cell + direction
			if not _in_grid(next) or seen[_idx(next)] == 1 or _sym[_idx(next)] == "T":
				continue
			seen[_idx(next)] = 1
			parent[_idx(next)] = _idx(cell)
			queue.append(next)
	if seen[_idx(target)] == 0:
		return
	var index: int = _idx(target)
	while index >= 0 and reached[index] == 0:
		if _sym[index] in ["#", "o", "~"]:
			_sym[index] = "."
		index = parent[index]


# ============================================================================
# Validation et export
# ============================================================================

func _validate() -> bool:
	if _cells_with("P").size() < mini(_params.player_spawns, 4):
		return false
	if _cells_with("E").size() < mini(_params.enemy_spawns, 4):
		return false
	if _params.extraction_size > 0 and _cells_with("X").size() < mini(_params.extraction_size, 4):
		return false
	return _cells_with("T").size() >= _params.terminal_count


func _to_layout() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for y: int in _h:
		var line: String = ""
		for x: int in _w:
			line += _sym[y * _w + x]
		lines.append(line)
	return "\n".join(lines)


func _to_heights() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for y: int in _h:
		var line: String = ""
		for x: int in _w:
			line += str(_hgt[y * _w + x])
		lines.append(line)
	return "\n".join(lines)


# ============================================================================
# Outils
# ============================================================================

func _idx(cell: Vector2i) -> int:
	return cell.y * _w + cell.x


func _in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _w and cell.y < _h


func _is_walkable(cell: Vector2i) -> bool:
	return _in_grid(cell) and WALKABLE.contains(_sym[_idx(cell)])


func _distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _cells_with(symbol: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in _h:
		for x: int in _w:
			if _sym[y * _w + x] == symbol:
				out.append(Vector2i(x, y))
	return out


func _is_far_from(cell: Vector2i, symbol: String, minimum: int) -> bool:
	for other: Vector2i in _cells_with(symbol):
		if _distance(cell, other) < minimum:
			return false
	return true


func _count_neighbors_with(cell: Vector2i, symbol: String) -> int:
	var count: int = 0
	for direction: Vector2i in NEIGHBORS:
		var next: Vector2i = cell + direction
		if _in_grid(next) and _sym[_idx(next)] == symbol:
			count += 1
	return count


## Mélange avec le générateur seedé (Array.shuffle() utiliserait le hasard global).
func _shuffle(items: Array[Vector2i]) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var swap: Vector2i = items[i]
		items[i] = items[j]
		items[j] = swap
