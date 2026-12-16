class_name ResearchView
extends VBoxContainer
## Arbre technologique : une colonne par niveau de prérequis (de gauche à droite).
## Rechercher une tech modifie réellement les stats effectives en combat (GameState).

const COLUMN_WIDTH: float = 260.0

var _columns: HBoxContainer
var _refresh_queued: bool = false


func _ready() -> void:
	var title: Label = Label.new()
	title.text = "Recherche et développement : les bonus s'appliquent à tous les soldats."
	add_child(title)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", 16)
	scroll.add_child(_columns)

	GameState.tech_unlocked.connect(_queue_refresh.unbind(1))
	GameState.colony_changed.connect(_queue_refresh)
	GameState.roster_changed.connect(_queue_refresh)
	_refresh()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	for child: Node in _columns.get_children():
		child.queue_free()

	# Regroupe les techs par profondeur de prérequis.
	var memo: Dictionary = {}
	var by_depth: Dictionary = {}
	var max_depth: int = 0
	for tech: TechData in GameDatabase.get_all_techs():
		var depth: int = _depth(tech, memo)
		max_depth = maxi(max_depth, depth)
		if not by_depth.has(depth):
			by_depth[depth] = [] as Array[TechData]
		var bucket: Array[TechData] = by_depth[depth]
		bucket.append(tech)

	for depth: int in range(max_depth + 1):
		var column: VBoxContainer = VBoxContainer.new()
		column.custom_minimum_size = Vector2(COLUMN_WIDTH, 0.0)
		_columns.add_child(column)
		var header: Label = Label.new()
		header.text = "Niveau %d" % (depth + 1)
		column.add_child(header)
		var techs: Array[TechData] = []
		if by_depth.has(depth):
			techs.assign(by_depth[depth])
		techs.sort_custom(func(a: TechData, b: TechData) -> bool:
			return a.display_name.naturalnocasecmp_to(b.display_name) < 0)
		for tech: TechData in techs:
			column.add_child(_make_tech_panel(tech))


## Profondeur = longueur de la plus longue chaîne de prérequis (protégé contre les cycles).
func _depth(tech: TechData, memo: Dictionary) -> int:
	if memo.has(tech.id):
		return memo[tech.id]
	memo[tech.id] = 0
	var depth: int = 0
	for prerequisite_id: StringName in tech.prerequisites:
		var prerequisite: TechData = GameDatabase.get_tech(prerequisite_id)
		if prerequisite != null:
			depth = maxi(depth, _depth(prerequisite, memo) + 1)
	memo[tech.id] = depth
	return depth


func _make_tech_panel(tech: TechData) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var box: VBoxContainer = VBoxContainer.new()
	panel.add_child(box)

	var researched: bool = GameState.has_tech(tech.id)
	var title: Label = Label.new()
	title.text = tech.display_name + ("   [acquise]" if researched else "")
	box.add_child(title)

	if tech.description != "":
		var description: Label = Label.new()
		description.text = tech.description
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size = Vector2(COLUMN_WIDTH - 20.0, 0.0)
		box.add_child(description)

	for effect: TechEffect in tech.effects:
		var effect_label: Label = Label.new()
		effect_label.text = "• " + StatText.describe_effect(effect)
		box.add_child(effect_label)

	if researched:
		return panel

	var missing: PackedStringArray = PackedStringArray()
	for prerequisite_id: StringName in tech.prerequisites:
		if not GameState.has_tech(prerequisite_id):
			var prerequisite: TechData = GameDatabase.get_tech(prerequisite_id)
			missing.append(prerequisite.display_name if prerequisite != null \
					else String(prerequisite_id))
	if not missing.is_empty():
		var lock_label: Label = Label.new()
		lock_label.text = "Requiert : %s" % ", ".join(missing)
		box.add_child(lock_label)

	var button: Button = Button.new()
	button.text = "Rechercher (%s)" % Economy.describe(
			Economy.cost_from_points(tech.cost_credits, tech.cost_materials))
	button.disabled = not GameState.can_research(tech)
	button.pressed.connect(_on_research_pressed.bind(tech.id))
	box.add_child(button)
	return panel


func _on_research_pressed(tech_id: StringName) -> void:
	GameState.research(tech_id)
