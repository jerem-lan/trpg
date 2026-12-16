class_name WorldMap
extends Control
## Dessin de la carte hexagonale (tout est tracé par code) et clics sur les cases.
## Ne décide de rien : WorldMapView lui donne l'état à afficher et réagit aux signaux.

signal hex_clicked(hex: Vector2i)
signal hex_right_clicked(hex: Vector2i)

const TERRAIN_COLORS: Array[Color] = [
	Color(0.43, 0.57, 0.31),  # plaines
	Color(0.49, 0.51, 0.57),  # ruines
	Color(0.55, 0.47, 0.38),  # hauts plateaux
	Color(0.20, 0.33, 0.50),  # eau
]
const FOG_COLOR: Color = Color(0.12, 0.13, 0.17)
const BACKGROUND_COLOR: Color = Color(0.06, 0.07, 0.10)
const REDRAW_INTERVAL: float = 0.1

## État affiché (rempli par WorldMapView).
var world_seed: int = 0
var revealed: Dictionary[Vector2i, bool] = {}
var pois: Dictionary[Vector2i, MissionData] = {}
var outposts: Dictionary[Vector2i, OutpostState] = {}
var party_hex: Vector2i = Vector2i.ZERO
var party_size: int = 0
var selected_hex: Vector2i = WorldService.NO_HEX
var path: Array[Vector2i] = []

var _hover_hex: Vector2i = WorldService.NO_HEX
var _hex_size: float = 20.0
var _origin: Vector2 = Vector2.ZERO
var _redraw_timer: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_redraw_timer += delta
	if _redraw_timer >= REDRAW_INTERVAL:  # anime les repères (pulsation)
		_redraw_timer = 0.0
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hex: Vector2i = _hex_at((event as InputEventMouseMotion).position)
		if hex != _hover_hex:
			_hover_hex = hex
			queue_redraw()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var button_event: InputEventMouseButton = event as InputEventMouseButton
		var hex: Vector2i = _hex_at(button_event.position)
		if hex == WorldService.NO_HEX:
			return
		if button_event.button_index == MOUSE_BUTTON_LEFT:
			hex_clicked.emit(hex)
		elif button_event.button_index == MOUSE_BUTTON_RIGHT:
			hex_right_clicked.emit(hex)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover_hex = WorldService.NO_HEX
		queue_redraw()


# ============================================================================
# Géométrie
# ============================================================================

func _layout() -> void:
	var diameter: int = WorldService.RADIUS * 2 + 1
	_hex_size = minf(size.x / (HexGrid.SQRT3 * diameter),
			size.y / (1.5 * (diameter - 1) + 2.0))
	_origin = size * 0.5


func _center(hex: Vector2i) -> Vector2:
	return _origin + HexGrid.to_pixel(hex, _hex_size)


func _hex_at(point: Vector2) -> Vector2i:
	_layout()
	var hex: Vector2i = HexGrid.from_pixel(point - _origin, _hex_size)
	return hex if WorldService.is_on_map(hex) else WorldService.NO_HEX


# ============================================================================
# Dessin
# ============================================================================

func _draw() -> void:
	_layout()
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND_COLOR)
	var font: Font = ThemeDB.fallback_font
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 250.0)

	for hex: Vector2i in HexGrid.within(WorldService.COLONY, WorldService.RADIUS):
		var center: Vector2 = _center(hex)
		var polygon: PackedVector2Array = HexGrid.corners(center, _hex_size * 0.96)
		var known: bool = revealed.has(hex)
		var fill: Color = FOG_COLOR
		if known:
			fill = TERRAIN_COLORS[WorldService.terrain_at(world_seed, hex)]
			var variation: float = (absi(hash(hex)) % 7) * 0.008  # léger relief de couleur
			fill = fill.lightened(variation)
		draw_colored_polygon(polygon, fill)
		var outline: PackedVector2Array = polygon.duplicate()
		outline.append(polygon[0])
		draw_polyline(outline, fill.darkened(0.35), 1.0)
		if known:
			_draw_decor(hex, center)
		else:
			draw_string(font, center + Vector2(-_hex_size * 0.25, _hex_size * 0.3), "?",
					HORIZONTAL_ALIGNMENT_CENTER, _hex_size * 0.5, int(_hex_size * 0.9),
					Color(0.25, 0.27, 0.33))

	_draw_colony(font)
	for hex: Vector2i in outposts:
		_draw_outpost(font, _center(hex), outposts[hex])

	# Lieux de mission : l'histoire reste visible même dans le brouillard (repère de quête).
	for hex: Vector2i in pois:
		var mission: MissionData = pois[hex]
		if not revealed.has(hex) and mission.kind != MissionData.Kind.STORY:
			continue
		_draw_poi(font, _center(hex), mission, pulse)

	# Trajet prévu.
	if not path.is_empty():
		var points: PackedVector2Array = PackedVector2Array([_center(party_hex)])
		for hex: Vector2i in path:
			points.append(_center(hex))
		draw_polyline(points, Color(1.0, 0.92, 0.4, 0.9), maxf(2.0, _hex_size * 0.12))
		draw_circle(points[points.size() - 1], _hex_size * 0.16, Color(1.0, 0.92, 0.4))
		draw_string(font, points[points.size() - 1] + Vector2(_hex_size * 0.25, -_hex_size * 0.3),
				"%d j" % path.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(_hex_size * 0.7),
				Color(1.0, 0.95, 0.6))

	_draw_party(font)

	if _hover_hex != WorldService.NO_HEX:
		_draw_hex_outline(_hover_hex, Color(1.0, 1.0, 1.0, 0.45), 1.5)
	if selected_hex != WorldService.NO_HEX:
		_draw_hex_outline(selected_hex, Color(1.0, 1.0, 1.0, 0.95), 2.5)


func _draw_hex_outline(hex: Vector2i, color: Color, width: float) -> void:
	var polygon: PackedVector2Array = HexGrid.corners(_center(hex), _hex_size * 0.96)
	polygon.append(polygon[0])
	draw_polyline(polygon, color, width)


## Petits motifs pour distinguer les terrains (positions fixes par case).
func _draw_decor(hex: Vector2i, center: Vector2) -> void:
	var terrain: int = WorldService.terrain_at(world_seed, hex)
	var s: float = _hex_size
	var h: int = absi(hash(hex))
	match terrain:
		WorldService.Terrain.PLAINS:
			var tuft: Color = TERRAIN_COLORS[0].darkened(0.25)
			for i: int in 3:
				var offset: Vector2 = Vector2(((h >> (i * 4)) % 9 - 4) * s * 0.11,
						((h >> (i * 4 + 2)) % 9 - 4) * s * 0.1)
				draw_line(center + offset, center + offset + Vector2(0.0, -s * 0.2), tuft, 1.0)
		WorldService.Terrain.RUINS:
			var stone: Color = TERRAIN_COLORS[1].darkened(0.3)
			for i: int in 2:
				var offset: Vector2 = Vector2(((h >> (i * 5)) % 7 - 3) * s * 0.14,
						((h >> (i * 5 + 1)) % 7 - 3) * s * 0.12)
				draw_rect(Rect2(center + offset, Vector2(s * 0.3, s * 0.22)), stone)
		WorldService.Terrain.HIGHLANDS:
			var rock: Color = TERRAIN_COLORS[2].darkened(0.3)
			var base: Vector2 = center + Vector2(((h % 5) - 2) * s * 0.1, s * 0.15)
			draw_colored_polygon(PackedVector2Array([
					base + Vector2(-s * 0.35, 0.0), base + Vector2(0.0, -s * 0.5),
					base + Vector2(s * 0.35, 0.0)]), rock)
		WorldService.Terrain.WATER:
			var wave: Color = TERRAIN_COLORS[3].lightened(0.25)
			for i: int in 2:
				var y: float = center.y + (i - 0.5) * s * 0.45
				draw_line(Vector2(center.x - s * 0.35, y), Vector2(center.x - s * 0.05, y - s * 0.08), wave, 1.0)
				draw_line(Vector2(center.x - s * 0.05, y - s * 0.08), Vector2(center.x + s * 0.3, y), wave, 1.0)


func _draw_colony(font: Font) -> void:
	var center: Vector2 = _center(WorldService.COLONY)
	var s: float = _hex_size
	var wall: Color = Color(0.78, 0.7, 0.55)
	var roof: Color = Color(0.55, 0.3, 0.25)
	for offset: Vector2 in [Vector2(-s * 0.32, s * 0.05), Vector2(s * 0.18, s * 0.12)]:
		var base: Vector2 = center + offset
		draw_rect(Rect2(base, Vector2(s * 0.34, s * 0.28)), wall)
		draw_colored_polygon(PackedVector2Array([
				base + Vector2(-s * 0.05, 0.0), base + Vector2(s * 0.17, -s * 0.2),
				base + Vector2(s * 0.39, 0.0)]), roof)
	var label_size: int = int(s * 0.7)
	var label_width: float = font.get_string_size("Colonie", HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	draw_string(font, center + Vector2(-label_width * 0.5, -s * 0.5), "Colonie",
			HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, Color(1.0, 0.97, 0.85))


## Avant-poste : une tente et un drapeau (translucide tant que les travaux durent).
func _draw_outpost(font: Font, center: Vector2, outpost: OutpostState) -> void:
	var s: float = _hex_size
	var alpha: float = 1.0 if outpost.is_active() else 0.55
	var tent: Color = Color(0.85, 0.8, 0.65, alpha)
	var base: Vector2 = center + Vector2(0.0, s * 0.2)
	draw_colored_polygon(PackedVector2Array([
			base + Vector2(-s * 0.38, 0.0), base + Vector2(0.0, -s * 0.5),
			base + Vector2(s * 0.38, 0.0)]), tent)
	draw_polyline(PackedVector2Array([base + Vector2(-s * 0.38, 0.0), base + Vector2(0.0, -s * 0.5),
			base + Vector2(s * 0.38, 0.0), base + Vector2(-s * 0.38, 0.0)]),
			Color(0.3, 0.22, 0.12, alpha), 1.5)
	var pole_top: Vector2 = base + Vector2(0.0, -s * 0.78)
	draw_line(base + Vector2(0.0, -s * 0.5), pole_top, Color(0.3, 0.22, 0.12, alpha), 1.5)
	draw_colored_polygon(PackedVector2Array([pole_top, pole_top + Vector2(s * 0.3, s * 0.1),
			pole_top + Vector2(0.0, s * 0.2)]), Color(0.2, 0.55, 0.85, alpha))
	if not outpost.is_active():
		draw_string(font, center + Vector2(-s * 0.3, s * 0.65), "%d j" % outpost.days_left,
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 0.6), Color(1.0, 0.95, 0.7))


func _draw_poi(font: Font, center: Vector2, mission: MissionData, pulse: float) -> void:
	var s: float = _hex_size
	match mission.kind:
		MissionData.Kind.STORY:
			draw_circle(center, s * (0.46 + 0.08 * pulse), Color(1.0, 0.82, 0.25, 0.35))
			draw_circle(center, s * 0.36, Color(1.0, 0.82, 0.25))
			draw_string(font, center + Vector2(-s * 0.2, s * 0.25), "!", HORIZONTAL_ALIGNMENT_CENTER,
					s * 0.4, int(s * 0.95), Color(0.2, 0.12, 0.0))
		MissionData.Kind.RESCUE:
			draw_circle(center, s * (0.46 + 0.1 * pulse), Color(1.0, 0.25, 0.2, 0.4))
			draw_circle(center, s * 0.34, Color(0.9, 0.2, 0.15))
			draw_string(font, center + Vector2(-s * 0.2, s * 0.25), "!", HORIZONTAL_ALIGNMENT_CENTER,
					s * 0.4, int(s * 0.95), Color.WHITE)
		_:
			var diamond: PackedVector2Array = PackedVector2Array([
					center + Vector2(0.0, -s * 0.4), center + Vector2(s * 0.34, 0.0),
					center + Vector2(0.0, s * 0.4), center + Vector2(-s * 0.34, 0.0)])
			draw_colored_polygon(diamond, Color(0.95, 0.55, 0.2))
			diamond.append(diamond[0])
			draw_polyline(diamond, Color(0.3, 0.12, 0.0), 1.5)


func _draw_party(font: Font) -> void:
	var center: Vector2 = _center(party_hex)
	var s: float = _hex_size
	var offset: Vector2 = Vector2(s * 0.28, s * 0.3) if party_hex == WorldService.COLONY else Vector2.ZERO
	var token: Vector2 = center + offset
	draw_circle(token, s * 0.3, Color(0.15, 0.4, 0.75))
	draw_arc(token, s * 0.3, 0.0, TAU, 20, Color.WHITE, 1.5)
	draw_string(font, token + Vector2(-s * 0.3, s * 0.2), str(party_size),
			HORIZONTAL_ALIGNMENT_CENTER, s * 0.6, int(s * 0.7), Color.WHITE)
