class_name BattleMap
extends Node3D
## Carte de combat 3D, à plat. Définie par des DONNÉES : le sol et les obstacles sont
## construits au chargement. Une case = cell_size mètres.
## Axes : la case (x, y) correspond au point monde (x, 0, y) -> la grille vit sur le plan XZ.
##
## DEUX façons de décrire une carte :
##  1. `layout` (recommandé) : un plan en texte, une ligne par rangée (la première ligne est y = 0).
##       .  sol                      #  mur (bloque passage ET vue, couvert total)
##       X  zone d'extraction (sol)  T  terminal à analyser (objet : bloque le passage, pas la vue)
##       o  couvert bas : caisse, rocher (bloque le passage, PAS la vue : on tire par-dessus,
##          couvert partiel)
##       ~  trou (pas de sol : infranchissable, mais on tire par-dessus)
##       P  case de départ joueur    E  case de départ ennemi (sol)
##     La taille de la carte se déduit du plan. Aucun espace dans le plan : utilise ~ pour un trou.
##  2. Si `layout` est vide : grid_size + listes de cases (obstacle_cells, hole_cells, spawns).
##
## RELIEF : `heights` est un second plan, de mêmes dimensions que `layout`, fait de chiffres
## 0, 1 ou 2 (altitude de chaque case ; vide = tout à 0). On franchit un écart d'un niveau,
## pas deux (falaise). Les obstacles et les départs P/E peuvent se trouver en hauteur.
##
## Il peut y avoir PLUS de cases E que d'ennemis dans la mission : ils en tirent au hasard
## (embuscades différentes à chaque partie). Prévois au moins autant de cases P que de soldats.

@export_multiline var layout: String = ""
## Altitude de chaque case (chiffres 0 à 2), même disposition que `layout`.
@export_multiline var heights: String = ""
@export var grid_size: Vector2i = Vector2i(10, 10)
@export var cell_size: float = 1.0
## Murs : infranchissables, bloquent la ligne de vue, couvert total.
@export var obstacle_cells: Array[Vector2i] = []
## Couverts bas (caisses, rochers) : infranchissables, ne bloquent pas la vue, couvert partiel.
@export var low_cover_cells: Array[Vector2i] = []
## Zone d'extraction (objectif EXTRACT) : cases de sol marquées.
@export var extraction_cells: Array[Vector2i] = []
## Terminaux (objectif INTERACT) : objets à analyser depuis une case voisine.
@export var terminal_cells: Array[Vector2i] = []
## Cases sans sol : infranchissables, mais on tire par-dessus.
@export var hole_cells: Array[Vector2i] = []
@export var player_spawn_cells: Array[Vector2i] = []
@export var enemy_spawn_cells: Array[Vector2i] = []
## Scènes d'obstacles : la DERNIÈRE sert aux murs (#), les autres aux couverts bas (o),
## choisies de façon déterministe selon la case (variété sans hasard).
@export var obstacle_scenes: Array[PackedScene] = []
@export var ground_color_a: Color = Color(0.40, 0.60, 0.34)
@export var ground_color_b: Color = Color(0.45, 0.66, 0.38)
@export var base_color: Color = Color(0.20, 0.16, 0.12)
## Texture pixel art du dessus des cases (une tuile 32x32 environ). Vide = couleurs unies.
@export var ground_texture: Texture2D = null
## Seconde texture, mélangée à la première en taches (terre dans l'herbe, gravats dans la pierre...).
@export var ground_texture_alt: Texture2D = null
## Taille des taches de la seconde texture (plus petit = plus grandes taches).
@export_range(0.05, 0.5, 0.01) var ground_patch_frequency: float = 0.16

const TILE_FILL: float = 1.0
const TILE_THICKNESS: float = 0.2
## Relief : altitudes 0 à MAX_LEVEL, chaque niveau fait LEVEL_HEIGHT mètres.
const MAX_LEVEL: int = 2
const LEVEL_HEIGHT: float = 1.0
## Hauteur des obstacles (m) pour la ligne de vue : plus haute que les yeux d'un soldat,
## donc ils bloquent à plat, mais un tireur placé d'un niveau plus haut voit par-dessus.
const OBSTACLE_HEIGHT: float = 1.5
## Couvert bas : plus bas que les yeux d'un soldat (0,9 m), donc on tire par-dessus.
const LOW_COVER_HEIGHT: float = 0.8

var _obstacles: Dictionary[Vector2i, bool] = {}
var _low_covers: Dictionary[Vector2i, bool] = {}
var _extraction: Dictionary[Vector2i, bool] = {}
## Terminaux : case -> déjà analysé ?
var _terminals: Dictionary[Vector2i, bool] = {}
var _terminal_screens: Dictionary[Vector2i, MeshInstance3D] = {}
var _holes: Dictionary[Vector2i, bool] = {}
var _heights: Dictionary[Vector2i, int] = {}


func _enter_tree() -> void:
	if layout.strip_edges() != "":
		_parse_layout()
	_parse_heights()
	_obstacles.clear()
	_low_covers.clear()
	_extraction.clear()
	_terminals.clear()
	_holes.clear()
	for cell: Vector2i in obstacle_cells:
		_obstacles[cell] = true
	for cell: Vector2i in low_cover_cells:
		_low_covers[cell] = true
	for cell: Vector2i in extraction_cells:
		_extraction[cell] = true
	for cell: Vector2i in terminal_cells:
		_terminals[cell] = false
	for cell: Vector2i in hole_cells:
		_holes[cell] = true


func _ready() -> void:
	_build_ground()
	_build_obstacles()
	_build_extraction_zone()
	_build_terminals()


# ============================================================================
# Plan texte
# ============================================================================

func _parse_layout() -> void:
	var rows: Array[String] = []
	for raw: String in layout.split("\n"):
		var line: String = raw.strip_edges()
		if line != "":
			rows.append(line)

	var width: int = 0
	for row: String in rows:
		width = maxi(width, row.length())

	var obstacles: Array[Vector2i] = []
	var low_covers: Array[Vector2i] = []
	var extractions: Array[Vector2i] = []
	var terminals: Array[Vector2i] = []
	var holes: Array[Vector2i] = []
	var players: Array[Vector2i] = []
	var enemies: Array[Vector2i] = []
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in width:
			var symbol: String = row[x] if x < row.length() else "~"
			var cell: Vector2i = Vector2i(x, y)
			match symbol:
				".":
					pass
				"#":
					obstacles.append(cell)
				"o":
					low_covers.append(cell)
				"X":
					extractions.append(cell)
				"T":
					terminals.append(cell)
				"~":
					holes.append(cell)
				"P":
					players.append(cell)
				"E":
					enemies.append(cell)
				_:
					push_warning("BattleMap '%s' : symbole inconnu '%s' en (%d, %d), traité comme un trou."
							% [name, symbol, x, y])
					holes.append(cell)

	grid_size = Vector2i(width, rows.size())
	obstacle_cells = obstacles
	low_cover_cells = low_covers
	extraction_cells = extractions
	terminal_cells = terminals
	hole_cells = holes
	player_spawn_cells = players
	enemy_spawn_cells = enemies
	if players.is_empty():
		push_warning("BattleMap '%s' : aucune case P (départ joueur) dans le plan." % name)


func _parse_heights() -> void:
	_heights.clear()
	var y: int = 0
	for raw: String in heights.split("\n"):
		var line: String = raw.strip_edges()
		if line == "":
			continue
		for x: int in line.length():
			var level: int = line.unicode_at(x) - 48  # code du caractère '0'
			if level < 0 or level > 9:
				push_warning("BattleMap '%s' : altitude invalide '%s' en (%d, %d), traitée comme 0."
						% [name, line[x], x, y])
				continue
			if level > MAX_LEVEL:
				push_warning("BattleMap '%s' : altitude %d en (%d, %d), ramenée à %d."
						% [name, level, x, y, MAX_LEVEL])
				level = MAX_LEVEL
			if level > 0:
				_heights[Vector2i(x, y)] = level
		y += 1


# ============================================================================
# Requêtes (utilisées par GridService)
# ============================================================================

func is_in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


func is_hole(cell: Vector2i) -> bool:
	return _holes.has(cell)


## Altitude entière de la case (0 à MAX_LEVEL).
func get_height(cell: Vector2i) -> int:
	return _heights.get(cell, 0)


## Altitude de la surface de la case, en mètres (dans le repère local de la carte).
func get_surface_y(cell: Vector2i) -> float:
	return get_height(cell) * LEVEL_HEIGHT


func is_cell_walkable(cell: Vector2i) -> bool:
	return is_in_grid(cell) and not _holes.has(cell) and not _obstacles.has(cell) \
			and not _low_covers.has(cell) and not _terminals.has(cell)


## Seuls les murs bloquent la vue à hauteur d'yeux (voir get_obstacle_height pour le détail).
func blocks_sight(cell: Vector2i) -> bool:
	return _obstacles.has(cell)


func is_wall(cell: Vector2i) -> bool:
	return _obstacles.has(cell)


func is_low_cover(cell: Vector2i) -> bool:
	return _low_covers.has(cell)


## Hauteur (m) de l'objet posé sur la case : mur, couvert bas ou rien (0).
func get_obstacle_height(cell: Vector2i) -> float:
	if _obstacles.has(cell):
		return OBSTACLE_HEIGHT
	if _low_covers.has(cell) or _terminals.has(cell):
		return LOW_COVER_HEIGHT
	return 0.0


# --- Objectifs : zone d'extraction et terminaux ---

func is_extraction(cell: Vector2i) -> bool:
	return _extraction.has(cell)


func is_terminal(cell: Vector2i) -> bool:
	return _terminals.has(cell)


func is_terminal_used(cell: Vector2i) -> bool:
	return _terminals.get(cell, false)


func get_terminal_count() -> int:
	return _terminals.size()


func get_used_terminal_count() -> int:
	var count: int = 0
	for cell: Vector2i in _terminals:
		if _terminals[cell]:
			count += 1
	return count


## Marque le terminal comme analysé (son écran s'éteint).
func use_terminal(cell: Vector2i) -> void:
	if not _terminals.has(cell):
		return
	_terminals[cell] = true
	var screen: MeshInstance3D = _terminal_screens.get(cell) as MeshInstance3D
	if screen != null:
		var material: StandardMaterial3D = screen.material_override as StandardMaterial3D
		material.albedo_color = Color(0.25, 0.28, 0.3)
		material.emission_enabled = false


## Centre de la carte en coordonnées globales.
func get_center_world() -> Vector3:
	return to_global(Vector3(grid_size.x * cell_size * 0.5, 0.0, grid_size.y * cell_size * 0.5))


# ============================================================================
# Construction visuelle
# ============================================================================

func _build_ground() -> void:
	# Socle sombre : visible entre les dalles (effet de grille) et sous les trous.
	var base_material: StandardMaterial3D = StandardMaterial3D.new()
	base_material.albedo_color = base_color
	base_material.roughness = 1.0
	var base_mesh: BoxMesh = BoxMesh.new()
	base_mesh.size = Vector3(grid_size.x * cell_size + 0.6, 0.5, grid_size.y * cell_size + 0.6)
	base_mesh.material = base_material
	var base: MeshInstance3D = MeshInstance3D.new()
	base.name = "Base"
	base.mesh = base_mesh
	base.position = Vector3(grid_size.x * cell_size * 0.5, -TILE_THICKNESS - 0.25, grid_size.y * cell_size * 0.5)
	add_child(base)

	# Dalles : un seul MultiMesh (damier par couleur d'instance) = un seul appel de rendu.
	var tile_material: StandardMaterial3D = StandardMaterial3D.new()
	tile_material.vertex_color_use_as_albedo = true
	tile_material.roughness = 0.95
	var tile_mesh: BoxMesh = BoxMesh.new()
	tile_mesh.size = Vector3(cell_size * TILE_FILL, 1.0, cell_size * TILE_FILL)  # hauteur mise à l'échelle par case
	tile_mesh.material = tile_material

	var cells: Array[Vector2i] = []
	for x: int in grid_size.x:
		for y: int in grid_size.y:
			var cell: Vector2i = Vector2i(x, y)
			if not _holes.has(cell):
				cells.append(cell)

	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true  # à régler AVANT instance_count
	multimesh.mesh = tile_mesh
	multimesh.instance_count = cells.size()
	for i: int in cells.size():
		var cell: Vector2i = cells[i]
		# Colonne de terre du fond de la carte jusqu'à la surface de la case.
		var surface: float = get_surface_y(cell)
		var thickness: float = surface + TILE_THICKNESS
		var origin: Vector3 = Vector3((cell.x + 0.5) * cell_size, surface - thickness * 0.5, (cell.y + 0.5) * cell_size)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, thickness, 1.0)), origin))
		var tint: Color = ground_color_a if (cell.x + cell.y) % 2 == 0 else ground_color_b
		multimesh.set_instance_color(i, tint.lightened(0.14 * get_height(cell)))

	var ground: MultiMeshInstance3D = MultiMeshInstance3D.new()
	ground.name = "Ground"
	ground.multimesh = multimesh
	add_child(ground)
	if ground_texture != null:
		_build_ground_textures(cells)


## Dessus des cases en pixel art : un plan texturé par case posé sur la dalle de couleur
## (qui reste visible sur les flancs des falaises). La seconde texture, si elle existe, apparaît
## en taches ; chaque case est tournée par pas de 90 degrés pour casser la répétition.
func _build_ground_textures(cells: Array[Vector2i]) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = ground_patch_frequency
	noise.seed = int(get_meta("generation_seed", 7))
	var main_cells: Array[Vector2i] = []
	var alt_cells: Array[Vector2i] = []
	for cell: Vector2i in cells:
		if ground_texture_alt != null and noise.get_noise_2d(cell.x, cell.y) > 0.18:
			alt_cells.append(cell)
		else:
			main_cells.append(cell)
	_add_texture_layer("GroundTex", ground_texture, main_cells)
	if ground_texture_alt != null:
		_add_texture_layer("GroundTexAlt", ground_texture_alt, alt_cells)


func _add_texture_layer(layer_name: String, texture: Texture2D, cells: Array[Vector2i]) -> void:
	if cells.is_empty():
		return
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(cell_size * TILE_FILL, cell_size * TILE_FILL)
	plane.material = material
	var multimesh: MultiMesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = plane
	multimesh.instance_count = cells.size()
	for i: int in cells.size():
		var cell: Vector2i = cells[i]
		var basis: Basis = Basis(Vector3.UP, (absi(hash(cell)) % 4) * (PI * 0.5))
		var origin: Vector3 = Vector3((cell.x + 0.5) * cell_size, get_surface_y(cell) + 0.01,
				(cell.y + 0.5) * cell_size)
		multimesh.set_instance_transform(i, Transform3D(basis, origin))
		# Légère variation de luminosité (damier discret + altitude) : on devine la grille.
		var shade: float = 0.92 + 0.04 * get_height(cell) + (0.04 if (cell.x + cell.y) % 2 == 0 else 0.0)
		multimesh.set_instance_color(i, Color(shade, shade, shade))
	var layer: MultiMeshInstance3D = MultiMeshInstance3D.new()
	layer.name = layer_name
	layer.multimesh = multimesh
	add_child(layer)


func _build_obstacles() -> void:
	if obstacle_scenes.is_empty():
		return
	var wall_scene: PackedScene = obstacle_scenes[obstacle_scenes.size() - 1]
	var low_scenes: Array[PackedScene] = []
	for i: int in obstacle_scenes.size() - 1:
		low_scenes.append(obstacle_scenes[i])
	if low_scenes.is_empty():
		low_scenes.append(wall_scene)
	for cell: Vector2i in obstacle_cells:
		_place_prop(wall_scene, cell, Vector3(1.0, OBSTACLE_HEIGHT / 1.1, 1.0))
	for cell: Vector2i in low_cover_cells:
		_place_prop(low_scenes[absi(hash(cell)) % low_scenes.size()], cell, Vector3.ONE)


func _place_prop(scene: PackedScene, cell: Vector2i, prop_scale: Vector3) -> void:
	var prop: Node3D = scene.instantiate() as Node3D
	if prop == null:
		return
	prop.position = Vector3((cell.x + 0.5) * cell_size, get_surface_y(cell), (cell.y + 0.5) * cell_size)
	prop.rotation.y = (absi(hash(cell)) % 4) * (PI * 0.5)
	prop.scale = prop_scale
	add_child(prop)


## Dalles vertes translucides sur la zone d'extraction.
func _build_extraction_zone() -> void:
	if extraction_cells.is_empty():
		return
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.3, 1.0, 0.45, 0.4)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(cell_size * 0.9, 0.03, cell_size * 0.9)
	mesh.material = material
	for cell: Vector2i in extraction_cells:
		var marker: MeshInstance3D = MeshInstance3D.new()
		marker.name = "Extraction_%d_%d" % [cell.x, cell.y]
		marker.mesh = mesh
		marker.position = Vector3((cell.x + 0.5) * cell_size, get_surface_y(cell) + 0.03,
				(cell.y + 0.5) * cell_size)
		add_child(marker)


## Terminal : boîtier sombre avec un écran vert (gris une fois analysé).
func _build_terminals() -> void:
	for cell: Vector2i in terminal_cells:
		var root: Node3D = Node3D.new()
		root.name = "Terminal_%d_%d" % [cell.x, cell.y]
		root.position = Vector3((cell.x + 0.5) * cell_size, get_surface_y(cell), (cell.y + 0.5) * cell_size)
		root.rotation.y = (absi(hash(cell)) % 4) * (PI * 0.5)
		var body_material: StandardMaterial3D = StandardMaterial3D.new()
		body_material.albedo_color = Color(0.22, 0.24, 0.28)
		var body_mesh: BoxMesh = BoxMesh.new()
		body_mesh.size = Vector3(0.62, 0.8, 0.42)
		body_mesh.material = body_material
		var body: MeshInstance3D = MeshInstance3D.new()
		body.mesh = body_mesh
		body.position = Vector3(0.0, 0.4, 0.0)
		root.add_child(body)
		var screen_material: StandardMaterial3D = StandardMaterial3D.new()
		screen_material.albedo_color = Color(0.3, 1.0, 0.5)
		screen_material.emission_enabled = true
		screen_material.emission = Color(0.2, 1.0, 0.4)
		screen_material.emission_energy_multiplier = 1.5
		var screen_mesh: BoxMesh = BoxMesh.new()
		screen_mesh.size = Vector3(0.5, 0.28, 0.04)
		var screen: MeshInstance3D = MeshInstance3D.new()
		screen.mesh = screen_mesh
		screen.material_override = screen_material
		screen.position = Vector3(0.0, 0.55, -0.22)
		root.add_child(screen)
		add_child(root)
		_terminal_screens[cell] = screen
