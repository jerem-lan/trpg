class_name HighlightController
extends Node3D
## Surlignage des cases au sol (déplacement, attaque, chemin, survol, menaces).
## Tout le surlignage est un seul mesh reconstruit quand il change (un appel de rendu).
## Même API qu'en 2D : show_cells / clear_kind / clear_all.

enum Kind {
	MOVE,    ## cases de déplacement (bleu)
	ATTACK,  ## zone de tir (rouge léger)
	PATH,    ## chemin prévu (vert)
	HOVER,   ## case survolée / sélectionnée (blanc)
	THREAT,  ## zone de tir ennemie (orange léger)
	TARGET,  ## cible valide (rouge vif)
	DANGER,  ## case exposée au tir ennemi (orange vif)
}

const HEIGHT: float = 0.03
const FILL_HALF: float = 0.46
const FRAME_INNER: float = 0.41

var _grid: GridService
var _cells: Dictionary[Vector2i, Kind] = {}
var _mesh_instance: MeshInstance3D
var _dirty: bool = false


func setup(grid: GridService) -> void:
	_grid = grid
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.material_override = material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)


## Ajoute des cases (une case déjà surlignée est remplacée par le nouveau type).
func show_cells(cells: Array[Vector2i], kind: Kind) -> void:
	for cell: Vector2i in cells:
		_cells[cell] = kind
	_dirty = true


func clear_kind(kind: Kind) -> void:
	for cell: Vector2i in _cells.keys():
		if _cells[cell] == kind:
			_cells.erase(cell)
	_dirty = true


func clear_all() -> void:
	_cells.clear()
	_dirty = true


## Reconstruit une seule fois par frame, même si plusieurs appels ont eu lieu.
func _process(_delta: float) -> void:
	if _dirty:
		_dirty = false
		_rebuild()


func _rebuild() -> void:
	if _grid == null or _mesh_instance == null:
		return
	if _cells.is_empty():
		_mesh_instance.mesh = null
		return
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector2i in _cells:
		var kind: Kind = _cells[cell]
		var center: Vector3 = to_local(_grid.cell_to_world(cell))
		center.y += HEIGHT  # au-dessus de la surface de la case (relief compris)
		var half: float = FILL_HALF * _grid.cell_size
		var inner: float = FRAME_INNER * _grid.cell_size
		var fill: Color = _fill_color(kind)
		var line: Color = Color(fill.r, fill.g, fill.b, 0.95)
		_add_rect(surface, center, -inner, inner, -inner, inner, fill)
		# Cadre : quatre bandes autour du remplissage.
		_add_rect(surface, center, -half, half, -half, -inner, line)
		_add_rect(surface, center, -half, half, inner, half, line)
		_add_rect(surface, center, -half, -inner, -inner, inner, line)
		_add_rect(surface, center, inner, half, -inner, inner, line)
	_mesh_instance.mesh = surface.commit()


## Rectangle horizontal (deux triangles, sens horaire vu de dessus).
func _add_rect(surface: SurfaceTool, center: Vector3, x0: float, x1: float,
		z0: float, z1: float, color: Color) -> void:
	var a: Vector3 = center + Vector3(x0, 0.0, z0)
	var b: Vector3 = center + Vector3(x1, 0.0, z0)
	var c: Vector3 = center + Vector3(x1, 0.0, z1)
	var d: Vector3 = center + Vector3(x0, 0.0, z1)
	surface.set_color(color)
	for vertex: Vector3 in [a, b, c, a, c, d]:
		surface.add_vertex(vertex)


func _fill_color(kind: Kind) -> Color:
	match kind:
		Kind.MOVE: return Color(0.2, 0.5, 1.0, 0.40)
		Kind.ATTACK: return Color(1.0, 0.2, 0.2, 0.28)
		Kind.PATH: return Color(0.3, 1.0, 0.4, 0.55)
		Kind.HOVER: return Color(1.0, 1.0, 1.0, 0.38)
		Kind.THREAT: return Color(1.0, 0.6, 0.1, 0.30)
		Kind.TARGET: return Color(1.0, 0.15, 0.15, 0.60)
		Kind.DANGER: return Color(1.0, 0.5, 0.0, 0.65)
	return Color.TRANSPARENT
