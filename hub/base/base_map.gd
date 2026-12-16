class_name BaseMap
extends Control
## Carte de la base vue de dessus, dessinée par code (aucune image nécessaire) :
## terrain, chemins, camp central, bâtiments (un dessin par type), chantiers avec échafaudage et
## barre de progression, colons qui circulent, expéditions de récolte en route (rouges et
## « ! » quand elles sont attaquées), gains flottants à chaque nouveau jour.
##
## Lecture seule : elle lit GameState et BaseService ; le clic sur un emplacement est signalé
## par plot_selected, c'est BaseView qui agit. Un bâtiment peut avoir une vraie image :
## BuildingData.icon (Texture2D) remplace alors le dessin.

signal plot_selected(plot: int)

## Position des emplacements (0 à 1, dans la carte). Au-delà, ils sont placés en couronne.
const PLOT_POSITIONS: Array[Vector2] = [
	Vector2(0.20, 0.25), Vector2(0.50, 0.15), Vector2(0.80, 0.25), Vector2(0.12, 0.55),
	Vector2(0.88, 0.55), Vector2(0.22, 0.84), Vector2(0.50, 0.86), Vector2(0.78, 0.84),
]
const CAMP: Vector2 = Vector2(0.5, 0.5)
const MAX_WALKERS: int = 10
const SELECT_COLOR: Color = Color(1.0, 0.9, 0.4)
const GROUND_COLOR: Color = Color(0.17, 0.25, 0.15)
const PATH_COLOR: Color = Color(0.36, 0.29, 0.2)
const POPUP_SECONDS: float = 1.8

class Walker:
	var pos: Vector2 = Vector2(0.5, 0.5)
	var target: Vector2 = Vector2(0.5, 0.5)
	var wait: float = 0.0
	var speed: float = 0.06

var _selected: int = 0
var _hover: int = -1
var _time: float = 0.0
var _decor: Array[Dictionary] = []
var _walkers: Array[Walker] = []
var _popups: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	custom_minimum_size = Vector2(640.0, 440.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()
	_make_decor()
	GameState.day_changed.connect(_on_day_changed)


func set_selected(plot: int) -> void:
	_selected = plot


# ============================================================================
# Décor et animation
# ============================================================================

## Arbres, rochers et touffes : placés une fois (graine fixe), loin des emplacements et des chemins.
func _make_decor() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	_decor.clear()
	var attempts: int = 0
	while _decor.size() < 110 and attempts < 1500:
		attempts += 1
		var pos: Vector2 = Vector2(rng.randf_range(0.02, 0.98), rng.randf_range(0.03, 0.97))
		if _too_close_to_base(pos):
			continue
		var roll: float = rng.randf()
		var kind: int = 0 if roll < 0.7 else (1 if roll < 0.85 else 2)  # 0 arbre, 1 rocher, 2 touffe
		_decor.append({"pos": pos, "kind": kind, "size": rng.randf_range(0.7, 1.3)})
	_decor.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).y < (b["pos"] as Vector2).y)


func _too_close_to_base(pos: Vector2) -> bool:
	if pos.distance_to(CAMP) < 0.13:
		return true
	for i: int in ColonyRules.BASE_PLOT_COUNT:
		var plot_pos: Vector2 = _plot_norm(i)
		if pos.distance_to(plot_pos) < 0.12:
			return true
		# Chemin du camp vers l'emplacement.
		var path: Vector2 = plot_pos - CAMP
		var along: float = clampf((pos - CAMP).dot(path) / path.length_squared(), 0.0, 1.0)
		if pos.distance_to(CAMP + path * along) < 0.035:
			return true
	return false


func _plot_norm(plot: int) -> Vector2:
	if plot < PLOT_POSITIONS.size():
		return PLOT_POSITIONS[plot]
	var angle: float = TAU * float(plot) / float(maxi(ColonyRules.BASE_PLOT_COUNT, 1))
	return CAMP + Vector2(cos(angle) * 0.42, sin(angle) * 0.36)


func _unit() -> float:
	return minf(size.x, size.y) * 0.17


func _px(norm: Vector2) -> Vector2:
	return norm * size


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_update_walkers(delta)
	for popup: Dictionary in _popups:
		popup["age"] = float(popup["age"]) + delta
	_popups = _popups.filter(func(p: Dictionary) -> bool: return float(p["age"]) < POPUP_SECONDS)
	queue_redraw()


func _update_walkers(delta: float) -> void:
	var wanted: int = mini(GameState.get_free_colonists(), MAX_WALKERS)
	while _walkers.size() < wanted:
		var walker: Walker = Walker.new()
		walker.pos = CAMP + Vector2(_rng.randf_range(-0.04, 0.04), _rng.randf_range(-0.04, 0.04))
		walker.target = walker.pos
		walker.speed = _rng.randf_range(0.04, 0.08)
		_walkers.append(walker)
	while _walkers.size() > wanted:
		_walkers.pop_back()
	var destinations: Array[Vector2] = _get_destinations()
	for walker: Walker in _walkers:
		if walker.wait > 0.0:
			walker.wait -= delta
			continue
		var to_target: Vector2 = walker.target - walker.pos
		var step: float = walker.speed * delta
		if to_target.length() <= step:
			walker.pos = walker.target
			walker.wait = _rng.randf_range(0.6, 3.0)
			walker.target = destinations[_rng.randi() % destinations.size()] \
					+ Vector2(_rng.randf_range(-0.03, 0.03), _rng.randf_range(0.04, 0.09))
		else:
			walker.pos += to_target.normalized() * step


## Lieux où les colons se rendent : le camp et les bâtiments terminés.
func _get_destinations() -> Array[Vector2]:
	var out: Array[Vector2] = [CAMP]
	for state: BuildingState in GameState.data.buildings:
		if state.level >= 1:
			out.append(_plot_norm(state.plot))
	return out


## Nouveau jour : un gain flottant au-dessus de chaque bâtiment producteur.
func _on_day_changed(_day: int) -> void:
	var delay: float = 0.0
	for state: BuildingState in GameState.data.buildings:
		if state.level < 1:
			continue
		var building: BuildingData = ContentLibrary.get_building(state.building_id)
		var level: BuildingLevel = building.get_level(state.level) if building != null else null
		if level == null:
			continue
		for effect_id: StringName in ColonyRules.PRODUCTION_EFFECTS:
			var amount: int = int(level.effects.get(effect_id, 0))
			if amount > 0:
				var resource_id: StringName = ColonyRules.PRODUCTION_EFFECTS[effect_id]
				_popups.append({
					"pos": _plot_norm(state.plot), "age": -delay,
					"text": "+%d %s" % [amount, Economy.label(resource_id)],
				})
				delay += 0.25


# ============================================================================
# Souris
# ============================================================================

func _plot_at(position_px: Vector2) -> int:
	for plot: int in ColonyRules.BASE_PLOT_COUNT:
		if position_px.distance_to(_px(_plot_norm(plot))) <= _unit() * 0.62:
			return plot
	return -1


func _gui_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		_hover = _plot_at(motion.position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var plot: int = _plot_at(click.position)
		if plot >= 0:
			_selected = plot
			plot_selected.emit(plot)
			accept_event()


func _get_tooltip(at_position: Vector2) -> String:
	var plot: int = _plot_at(at_position)
	if plot < 0:
		return ""
	var state: BuildingState = BaseService.get_state_at(GameState.data, plot)
	if state == null:
		return "Emplacement %d : libre" % (plot + 1)
	var building: BuildingData = ContentLibrary.get_building(state.building_id)
	if building == null:
		return ""
	var text: String = "%s (niveau %d)" % [building.display_name, state.level]
	var level: BuildingLevel = building.get_level(state.level)
	if level != null and level.describe_effects() != "":
		text += "\n" + level.describe_effects()
	if state.is_under_construction():
		text += "\nTravaux : encore %d jour(s)" % state.days_left
	return text


# ============================================================================
# Dessin
# ============================================================================

func _draw() -> void:
	var u: float = _unit()
	draw_rect(Rect2(Vector2.ZERO, size), GROUND_COLOR)
	_draw_ground_patches()
	_draw_paths(u)
	_draw_decor(u)
	_draw_camp(u)
	for plot: int in ColonyRules.BASE_PLOT_COUNT:
		_draw_plot(plot, u)
	_draw_gatherings(u)
	_draw_walkers(u)
	_draw_popups(u)
	_draw_text("Jour %d" % GameState.data.day, Vector2(14.0, 26.0), 18, Color(1.0, 1.0, 1.0, 0.85))


func _draw_ground_patches() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	for i: int in 14:
		var center: Vector2 = Vector2(rng.randf(), rng.randf()) * size
		var radius: float = rng.randf_range(0.06, 0.16) * minf(size.x, size.y)
		draw_circle(center, radius, Color(0.2, 0.3, 0.17, 0.35) if i % 2 == 0 else Color(0.14, 0.21, 0.13, 0.35))


func _draw_paths(u: float) -> void:
	for plot: int in ColonyRules.BASE_PLOT_COUNT:
		var target: Vector2 = _px(_plot_norm(plot))
		draw_line(_px(CAMP), target, PATH_COLOR, u * 0.16)
		draw_circle(target, u * 0.08, PATH_COLOR)
	draw_circle(_px(CAMP), u * 0.5, PATH_COLOR)


func _draw_decor(u: float) -> void:
	for item: Dictionary in _decor:
		var pos: Vector2 = _px(item["pos"] as Vector2)
		var scale_factor: float = float(item["size"])
		match int(item["kind"]):
			0:  # arbre
				draw_circle(pos + Vector2(0.0, u * 0.05), u * 0.2 * scale_factor, Color(0.0, 0.0, 0.0, 0.18))
				draw_circle(pos, u * 0.18 * scale_factor, Color(0.1, 0.32, 0.14))
				draw_circle(pos + Vector2(-u * 0.04, -u * 0.05) * scale_factor, u * 0.11 * scale_factor, Color(0.16, 0.42, 0.2))
			1:  # rocher
				draw_circle(pos, u * 0.1 * scale_factor, Color(0.42, 0.42, 0.45))
				draw_circle(pos + Vector2(-u * 0.02, -u * 0.02), u * 0.06 * scale_factor, Color(0.55, 0.55, 0.58))
			_:  # touffe
				draw_circle(pos, u * 0.06 * scale_factor, Color(0.25, 0.4, 0.18))


func _draw_camp(u: float) -> void:
	var c: Vector2 = _px(CAMP)
	# Pierres, bûches, flamme qui vacille.
	for i: int in 8:
		var angle: float = TAU * i / 8.0
		draw_circle(c + Vector2(cos(angle), sin(angle)) * u * 0.2, u * 0.05, Color(0.45, 0.45, 0.48))
	draw_line(c + Vector2(-u * 0.14, u * 0.05), c + Vector2(u * 0.14, -u * 0.05), Color(0.4, 0.26, 0.14), u * 0.06)
	draw_line(c + Vector2(-u * 0.14, -u * 0.05), c + Vector2(u * 0.14, u * 0.05), Color(0.4, 0.26, 0.14), u * 0.06)
	var flicker: float = 1.0 + 0.15 * sin(_time * 9.0) + 0.08 * sin(_time * 17.0)
	draw_circle(c, u * 0.12 * flicker, Color(1.0, 0.55, 0.15, 0.9))
	draw_circle(c, u * 0.07 * flicker, Color(1.0, 0.85, 0.35))
	draw_circle(c, u * 0.7, Color(1.0, 0.7, 0.3, 0.05 + 0.02 * sin(_time * 5.0)))
	_draw_text("Camp", c + Vector2(-u * 0.5, u * 0.46), 13, Color(1.0, 1.0, 1.0, 0.7), u)


func _draw_plot(plot: int, u: float) -> void:
	var c: Vector2 = _px(_plot_norm(plot))
	var state: BuildingState = BaseService.get_state_at(GameState.data, plot)
	if state == null:
		draw_circle(c, u * 0.5, Color(0.0, 0.0, 0.0, 0.2))
		draw_arc(c, u * 0.5, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.35), 2.0)
		draw_line(c + Vector2(-u * 0.12, 0.0), c + Vector2(u * 0.12, 0.0), Color(1.0, 1.0, 1.0, 0.5), 3.0)
		draw_line(c + Vector2(0.0, -u * 0.12), c + Vector2(0.0, u * 0.12), Color(1.0, 1.0, 1.0, 0.5), 3.0)
		_draw_text("Libre", c + Vector2(-u * 0.5, u * 0.78), 12, Color(1.0, 1.0, 1.0, 0.5), u)
	else:
		_draw_building(c, u, state)
	if plot == _selected:
		draw_arc(c, u * 0.68, 0.0, TAU, 40, SELECT_COLOR, 3.5)
	elif plot == _hover:
		draw_arc(c, u * 0.64, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.6), 2.0)


func _draw_building(c: Vector2, u: float, state: BuildingState) -> void:
	var building: BuildingData = ContentLibrary.get_building(state.building_id)
	var color: Color = building.color if building != null else Color(0.5, 0.5, 0.5)
	var label: String = building.display_name if building != null else String(state.building_id)
	draw_circle(c, u * 0.58, Color(0.1, 0.07, 0.04, 0.55))  # terre battue
	if state.is_under_construction():
		_draw_construction(c, u, state, building)
		_draw_text("%s (%d j)" % [label, state.days_left], c + Vector2(-u, u * 0.82), 13, Color(1.0, 0.85, 0.5), u * 2.0)
		return
	if building != null and building.icon != null:
		draw_texture_rect(building.icon, Rect2(c - Vector2(u, u) * 0.5, Vector2(u, u)), false)
	else:
		match state.building_id:
			&"housing":
				_draw_housing(c, u, color, state.level)
			&"barracks":
				_draw_barracks(c, u, color)
			&"infirmary":
				_draw_infirmary(c, u)
			&"farm":
				_draw_farm(c, u, color)
			&"sawmill":
				_draw_sawmill(c, u)
			&"quarry":
				_draw_quarry(c, u)
			_:
				_draw_house(c, u * 1.0, color, color.darkened(0.4))
	# Niveau : pastilles dorées.
	for i: int in state.level:
		draw_circle(c + Vector2((i - (state.level - 1) * 0.5) * u * 0.16, u * 0.52), u * 0.05, Color(1.0, 0.85, 0.3))
	_draw_text("%s" % label, c + Vector2(-u, u * 0.82), 13, Color.WHITE, u * 2.0)


func _draw_construction(c: Vector2, u: float, state: BuildingState, building: BuildingData) -> void:
	var rect: Rect2 = Rect2(c - Vector2(u * 0.36, u * 0.3), Vector2(u * 0.72, u * 0.6))
	draw_rect(rect, Color(0.5, 0.4, 0.3, 0.5))
	draw_rect(rect, Color(0.8, 0.65, 0.4), false, 2.0)
	# Échafaudage : montants et diagonales.
	for i: int in 4:
		var x: float = rect.position.x + rect.size.x * i / 3.0
		draw_line(Vector2(x, rect.position.y - u * 0.1), Vector2(x, rect.end.y), Color(0.65, 0.5, 0.3), 2.0)
	draw_line(rect.position, rect.end, Color(0.65, 0.5, 0.3), 2.0)
	draw_line(Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), Color(0.65, 0.5, 0.3), 2.0)
	# Progression.
	var total: int = 1
	if building != null and building.get_level(state.target_level) != null:
		total = maxi(building.get_level(state.target_level).build_days, 1)
	var progress: float = clampf(1.0 - float(state.days_left) / float(total), 0.0, 1.0)
	var bar: Rect2 = Rect2(c + Vector2(-u * 0.4, u * 0.38), Vector2(u * 0.8, 6.0))
	draw_rect(bar, Color(0.0, 0.0, 0.0, 0.6))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), Color(1.0, 0.7, 0.2))
	# Ouvriers qui s'activent.
	for i: int in 3:
		var bob: float = sin(_time * 6.0 + i * 2.0) * 3.0
		draw_circle(c + Vector2((i - 1) * u * 0.22, -u * 0.42 + bob), u * 0.045, Color(1.0, 0.85, 0.3))


func _draw_house(c: Vector2, u: float, wall: Color, roof: Color) -> void:
	var walls: Rect2 = Rect2(c + Vector2(-u * 0.3, -u * 0.02), Vector2(u * 0.6, u * 0.36))
	draw_rect(walls, wall)
	var roof_points: PackedVector2Array = PackedVector2Array([
		c + Vector2(-u * 0.38, -u * 0.02), c + Vector2(u * 0.38, -u * 0.02), c + Vector2(0.0, -u * 0.4)])
	draw_colored_polygon(roof_points, roof)
	draw_rect(Rect2(c + Vector2(-u * 0.05, u * 0.16), Vector2(u * 0.1, u * 0.18)), Color(0.2, 0.13, 0.08))


func _draw_housing(c: Vector2, u: float, color: Color, level: int) -> void:
	_draw_house(c + Vector2(0.0, -u * 0.02), u, color, Color(0.55, 0.25, 0.2))
	if level >= 2:
		_draw_house(c + Vector2(-u * 0.38, u * 0.18), u * 0.5, color.lightened(0.1), Color(0.5, 0.22, 0.18))
	if level >= 3:
		_draw_house(c + Vector2(u * 0.38, u * 0.18), u * 0.5, color.lightened(0.1), Color(0.5, 0.22, 0.18))


func _draw_barracks(c: Vector2, u: float, color: Color) -> void:
	draw_rect(Rect2(c + Vector2(-u * 0.42, -u * 0.08), Vector2(u * 0.84, u * 0.42)), color)
	draw_rect(Rect2(c + Vector2(-u * 0.46, -u * 0.16), Vector2(u * 0.92, u * 0.1)), color.darkened(0.4))
	draw_rect(Rect2(c + Vector2(-u * 0.06, u * 0.12), Vector2(u * 0.12, u * 0.22)), Color(0.15, 0.1, 0.07))
	draw_line(c + Vector2(u * 0.3, -u * 0.16), c + Vector2(u * 0.3, -u * 0.5), Color(0.8, 0.8, 0.8), 2.0)
	var wave: float = sin(_time * 3.0) * u * 0.03
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(u * 0.3, -u * 0.5), c + Vector2(u * 0.52 + wave, -u * 0.42),
		c + Vector2(u * 0.3, -u * 0.34)]), Color(0.9, 0.3, 0.25))


func _draw_infirmary(c: Vector2, u: float) -> void:
	draw_rect(Rect2(c + Vector2(-u * 0.34, -u * 0.18), Vector2(u * 0.68, u * 0.52)), Color(0.9, 0.9, 0.93))
	draw_rect(Rect2(c + Vector2(-u * 0.34, -u * 0.18), Vector2(u * 0.68, u * 0.52)), Color(0.5, 0.5, 0.55), false, 2.0)
	draw_rect(Rect2(c + Vector2(-u * 0.05, -u * 0.12), Vector2(u * 0.1, u * 0.3)), Color(0.85, 0.2, 0.2))
	draw_rect(Rect2(c + Vector2(-u * 0.15, -u * 0.02), Vector2(u * 0.3, u * 0.1)), Color(0.85, 0.2, 0.2))


func _draw_farm(c: Vector2, u: float, color: Color) -> void:
	for row: int in 4:
		var y: float = -u * 0.32 + row * u * 0.16
		draw_rect(Rect2(c + Vector2(-u * 0.42, y), Vector2(u * 0.84, u * 0.11)), color if row % 2 == 0 else color.lightened(0.25))
	draw_rect(Rect2(c + Vector2(u * 0.18, -u * 0.46), Vector2(u * 0.24, u * 0.2)), Color(0.55, 0.25, 0.2))


func _draw_sawmill(c: Vector2, u: float) -> void:
	for i: int in 3:
		draw_circle(c + Vector2((i - 1) * u * 0.2, u * 0.12), u * 0.1, Color(0.5, 0.33, 0.18))
		draw_circle(c + Vector2((i - 1) * u * 0.2, u * 0.12), u * 0.05, Color(0.68, 0.5, 0.3))
	draw_circle(c + Vector2(0.0, -u * 0.06), u * 0.1, Color(0.5, 0.33, 0.18))
	draw_circle(c + Vector2(0.0, -u * 0.06), u * 0.05, Color(0.68, 0.5, 0.3))
	draw_rect(Rect2(c + Vector2(u * 0.22, -u * 0.24), Vector2(u * 0.22, u * 0.32)), Color(0.45, 0.3, 0.2))
	draw_arc(c + Vector2(u * 0.33, -u * 0.08), u * 0.1, _time * 8.0, _time * 8.0 + TAU * 0.8, 12, Color(0.85, 0.85, 0.9), 2.0)


func _draw_quarry(c: Vector2, u: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-u * 0.4, 0.0), c + Vector2(-u * 0.2, -u * 0.3), c + Vector2(u * 0.2, -u * 0.32),
		c + Vector2(u * 0.42, 0.0), c + Vector2(u * 0.25, u * 0.3), c + Vector2(-u * 0.25, u * 0.32)]),
			Color(0.3, 0.3, 0.33))
	draw_circle(c + Vector2(-u * 0.12, u * 0.02), u * 0.1, Color(0.55, 0.55, 0.6))
	draw_circle(c + Vector2(u * 0.14, -u * 0.08), u * 0.08, Color(0.62, 0.62, 0.66))
	draw_circle(c + Vector2(u * 0.05, u * 0.14), u * 0.07, Color(0.5, 0.5, 0.55))


## Expéditions de récolte : un petit groupe qui va vers le bord de la carte et en revient.
func _draw_gatherings(u: float) -> void:
	var count: int = GameState.data.gatherings.size()
	for index: int in count:
		var gathering: GatherExpedition = GameState.data.gatherings[index]
		var angle: float = -PI * 0.5 + TAU * (index + 0.5) / float(maxi(count, 1)) + 0.4
		var edge: Vector2 = CAMP + Vector2(cos(angle) * 0.62, sin(angle) * 0.55)
		var attacked: bool = gathering.status == GatherExpedition.Status.ATTACKED
		var fraction: float = 1.0
		if not attacked:
			var elapsed: float = float(gathering.duration_days - gathering.days_left) / float(maxi(gathering.duration_days, 1))
			fraction = elapsed * 2.0 if elapsed < 0.5 else (1.0 - elapsed) * 2.0
		var pos: Vector2 = _px(CAMP.lerp(edge, clampf(fraction, 0.0, 1.0)))
		pos.x = clampf(pos.x, u * 0.3, size.x - u * 0.3)
		pos.y = clampf(pos.y, u * 0.3, size.y - u * 0.3)
		var tint: Color = Color(1.0, 0.4, 0.3) if attacked else Color(0.95, 0.85, 0.5)
		if attacked:
			var pulse: float = 0.5 + 0.5 * sin(_time * 7.0)
			draw_circle(pos, u * (0.35 + 0.1 * pulse), Color(1.0, 0.2, 0.15, 0.25))
			_draw_text("!", pos + Vector2(-u * 0.3, -u * 0.32), 26, Color(1.0, 0.35, 0.3), u * 0.6)
			for i: int in 3:  # prédateurs autour du groupe
				var a: float = _time * 1.5 + i * TAU / 3.0
				var p: Vector2 = pos + Vector2(cos(a), sin(a)) * u * 0.36
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(0.0, -u * 0.07), p + Vector2(u * 0.07, u * 0.06), p + Vector2(-u * 0.07, u * 0.06)]),
						Color(0.9, 0.25, 0.2))
		for i: int in mini(gathering.colonists, 4):
			var offset: Vector2 = Vector2((i - 1.5) * u * 0.1, sin(_time * 5.0 + i) * 2.0)
			draw_circle(pos + offset, u * 0.045, tint)
		var biome: BiomeData = ContentLibrary.get_biome(gathering.biome_id)
		var caption: String = "%s (%d j)" % [biome.display_name if biome != null else "?", gathering.days_left]
		_draw_text(caption, pos + Vector2(-u, u * 0.2), 12, tint, u * 2.0)


func _draw_walkers(u: float) -> void:
	for walker: Walker in _walkers:
		var pos: Vector2 = _px(walker.pos)
		draw_circle(pos + Vector2(0.0, u * 0.04), u * 0.04, Color(0.0, 0.0, 0.0, 0.3))
		draw_circle(pos, u * 0.045, Color(0.95, 0.85, 0.7))


func _draw_popups(u: float) -> void:
	for popup: Dictionary in _popups:
		var age: float = float(popup["age"])
		if age < 0.0:
			continue
		var t: float = age / POPUP_SECONDS
		var pos: Vector2 = _px(popup["pos"] as Vector2) + Vector2(-u * 0.5, -u * 0.5 - t * u * 0.6)
		_draw_text(String(popup["text"]), pos, 15, Color(0.6, 1.0, 0.6, 1.0 - t), u)


func _draw_text(text: String, position_px: Vector2, font_size: int, color: Color, width: float = -1.0) -> void:
	var font: Font = ThemeDB.fallback_font
	draw_string_outline(font, position_px, text, HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT,
			width, font_size, 4, Color(0.0, 0.0, 0.0, 0.7 * color.a))
	draw_string(font, position_px, text, HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT,
			width, font_size, color)
