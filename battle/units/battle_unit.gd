class_name BattleUnit
extends Node3D
## Une unité sur le champ de bataille (joueur ou ennemi), en 3D.
## Composition : les composants enfants portent stats, déplacement, attaque et IA ;
## le nœud "Model" (instance de unit_model.tscn) porte le visuel et peut être remplacé
## par n'importe quel modèle 3D. Les parties dont le nom commence par "TintBody" prennent
## la couleur de classe, celles qui commencent par "TintTeam" la couleur d'équipe.
## L'origine du nœud est le CENTRE de la case, au niveau du sol.

signal died(unit: BattleUnit)

enum Team { PLAYER, ENEMY }

const BAR_WIDTH: float = 0.8
const BARS_HEIGHT: float = 1.75
const TEAM_COLOR_PLAYER: Color = Color(0.2, 0.6, 1.0)
const TEAM_COLOR_ENEMY: Color = Color(1.0, 0.3, 0.25)

@onready var stats: StatsComponent = $StatsComponent
@onready var movement: MovementComponent = $MovementComponent
@onready var attack: AttackComponent = $AttackComponent
@onready var ai: AIComponent = $AIComponent
@onready var model: Node3D = $Model

var team: Team = Team.PLAYER
var unit_id: StringName = &""
var display_name: String = ""
var class_label: String = ""
var body_color: Color = Color.WHITE
var cell: Vector2i = Vector2i.ZERO
var grid: GridService = null
## Données du Hub (joueur) ou définition (ennemi) : lecture seule en combat.
var unit_data: UnitData = null
var enemy_data: EnemyData = null
## Ennemis : false = en veille (reste en place). Les soldats sont toujours "alertés".
var alerted: bool = true:
	set(value):
		alerted = value
		_refresh_name()

var selected: bool = false:
	set(value):
		selected = value
		if is_instance_valid(_ring):
			_ring.visible = value

# Éléments visuels construits au chargement.
var _base: MeshInstance3D
var _ring: MeshInstance3D
var _bars: Node3D
var _name_label: Label3D
var _hp_fill: MeshInstance3D
var _ap_pips: Array[MeshInstance3D] = []
# Modèle personnalisé : échelle, animations éventuelles, balancement à l'arrêt.
var _model_scale: float = 1.0
## Décalage d'orientation propre au modèle, et direction demandée par le jeu (avant décalage).
var _model_yaw_offset: float = 0.0
var _facing_yaw: float = 0.0
var _anim_player: AnimationPlayer = null
var _anim_cache: Dictionary[StringName, StringName] = {}
var _idle_time: float = 0.0
## Visuel pixel art (si l'unité en a un). Remplace le modèle 3D.
var _sprite: UnitSprite = null

## Mots-clés cherchés dans les noms d'animations du modèle (insensible à la casse).
const ANIMATION_ALIASES: Dictionary = {
	&"idle": ["idle", "stand"],
	&"walk": ["walk", "run"],
	&"attack": ["attack", "bite", "claw", "spit"],
	&"hit": ["hurt", "hit", "damage"],
	&"die": ["death", "die"],
	&"jump": ["jump", "leap"],
}


func _ready() -> void:
	_build_overlays()
	_idle_time = randf() * TAU
	_find_animation_player()


# ============================================================================
# Initialisation (à appeler APRÈS add_child, pour que les composants soient prêts)
# ============================================================================

func setup_player(data: UnitData, effective: UnitStats, starting_hp: int,
		p_grid: GridService, start_cell: Vector2i) -> void:
	team = Team.PLAYER
	unit_data = data
	unit_id = data.id
	display_name = data.display_name
	var unit_class: UnitClassData = GameDatabase.get_unit_class(data.class_id)
	class_label = unit_class.display_name if unit_class != null else ""
	body_color = BattleRules.get_class_color(data.class_id)
	_install_sprite_model(SpriteLibrary.folder_for_class(data.class_id))
	_setup_common(effective, starting_hp, p_grid, start_cell)


func setup_enemy(data: EnemyData, index: int, p_grid: GridService, start_cell: Vector2i) -> void:
	team = Team.ENEMY
	enemy_data = data
	unit_id = StringName("enemy_%d" % index)
	display_name = "%s %d" % [data.display_name, index]
	body_color = data.color
	alerted = data.aggro_range <= 0
	var library_sprite: Dictionary = SpriteLibrary.sprite_for_enemy(data.id)
	if data.sprite_folder != "":
		_install_sprite_model(data.sprite_folder, data.sprite_height)
	elif not library_sprite.is_empty():
		_install_sprite_model(library_sprite["folder"], library_sprite["height"])
	elif data.model_scene != null:
		_install_custom_model(data.model_scene, data.model_scale, data.model_yaw_degrees)
	var effective: UnitStats = data.stats.copy() if data.stats != null else UnitStats.make_recruit()
	_setup_common(effective, effective.max_hp, p_grid, start_cell)


func _setup_common(effective: UnitStats, starting_hp: int, p_grid: GridService,
		start_cell: Vector2i) -> void:
	grid = p_grid
	stats.setup(effective, starting_hp)
	stats.hp_changed.connect(_on_hp_changed)
	stats.ap_changed.connect(_on_ap_changed)
	stats.died.connect(_on_died)
	stats.statuses_changed.connect(_refresh_name)
	_apply_colors()
	_refresh_name()
	# Regarde vers le camp adverse par défaut (les spawns sont aux coins opposés).
	face_direction(Vector2(1.0, 1.0) if team == Team.PLAYER else Vector2(-1.0, -1.0))
	place(start_cell)


## Pose l'unité sur une case (téléportation) et enregistre l'occupation.
## L'appelant doit avoir libéré l'ancienne case (grid.clear_occupant) si nécessaire.
func place(new_cell: Vector2i) -> void:
	cell = new_cell
	global_position = grid.cell_to_world(new_cell)
	grid.set_occupant(new_cell, self)


# ============================================================================
# Accès pratiques
# ============================================================================

func is_alive() -> bool:
	return stats.is_alive()


func get_move_range() -> int:
	return stats.values.move_range


func get_attack_range() -> int:
	return stats.values.attack_range


## Distance de détection (0 = toujours en alerte). Sans objet pour les soldats.
func get_aggro_range() -> int:
	return enemy_data.aggro_range if enemy_data != null else 0


func _refresh_name() -> void:
	if _name_label == null:
		return
	var suffix: String = " (veille)" if team == Team.ENEMY and not alerted else ""
	var status_text: String = stats.get_status_text()
	if status_text != "":
		suffix += " " + status_text
	_name_label.text = display_name + suffix


# ============================================================================
# Orientation et animations (purement visuel)
# ============================================================================

## Oriente le modèle selon un vecteur de grille (x -> monde X, y -> monde Z).
## Le modèle regarde vers -Z, convention Godot.
func face_direction(direction: Vector2) -> void:
	if direction != Vector2.ZERO and _sprite != null:
		_sprite.set_facing(direction)
	if direction != Vector2.ZERO:
		_facing_yaw = atan2(-direction.x, -direction.y)
		model.rotation.y = _facing_yaw + _model_yaw_offset


func face_cell(target_cell: Vector2i) -> void:
	face_direction(Vector2(target_cell - cell))


## Petit coup en avant, pour montrer qu'on tire ou qu'on soigne.
func play_attack_motion() -> void:
	play_animation(&"attack")
	var lunge: Vector3 = Basis(Vector3.UP, _facing_yaw) * Vector3(0.0, 0.0, -0.25)
	var tween: Tween = create_tween()
	tween.tween_property(model, "position", lunge, 0.08)
	tween.tween_property(model, "position", Vector3.ZERO, 0.14)


## Petit rebond quand l'unité encaisse un coup.
func play_hit() -> void:
	play_animation(&"hit")
	var tween: Tween = create_tween()
	tween.tween_property(model, "scale", Vector3(1.18, 0.88, 1.18) * _model_scale, 0.06)
	tween.tween_property(model, "scale", Vector3.ONE * _model_scale, 0.14)


## Marche (true) ou repos (false) : change l'animation du modèle s'il en a une.
func set_moving(moving: bool) -> void:
	play_animation(&"walk" if moving else &"idle", false)


## Joue l'animation du modèle qui correspond à `wanted` (idle, walk, attack, hit, die, jump),
## puis revient à idle. Sans AnimationPlayer ou sans animation correspondante : ne fait rien.
func play_animation(wanted: StringName, back_to_idle: bool = true) -> void:
	if _sprite != null:
		# Pas d'animation d'attaque dans le pack de base : le petit coup en avant suffit.
		if wanted == &"attack" or wanted == &"jump":
			return
		_sprite.set_action(wanted)
		return
	var anim: StringName = _resolve_animation(wanted)
	if anim == &"":
		return
	_anim_player.play(anim)
	if back_to_idle and wanted != &"idle":
		var idle: StringName = _resolve_animation(&"idle")
		if idle != &"" and idle != anim:
			_anim_player.queue(idle)


## Remplace le modèle par un sprite pixel art (voir UnitSprite). Sans fichiers : modèle conservé.
func _install_sprite_model(folder: String, height: float = UnitSprite.DEFAULT_WORLD_HEIGHT) -> void:
	var sprite: UnitSprite = UnitSprite.create(folder, height)
	if sprite == null:
		return
	var old_model: Node3D = model
	old_model.name = &"ModelOld"
	old_model.queue_free()
	add_child(sprite)
	_sprite = sprite
	model = sprite
	_anim_player = null


func _find_animation_player() -> void:
	if _sprite != null:
		return
	_anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_anim_cache.clear()
	play_animation(&"idle", false)


func _resolve_animation(wanted: StringName) -> StringName:
	if _anim_player == null:
		return &""
	if _anim_cache.has(wanted):
		return _anim_cache[wanted]
	var found: StringName = &""
	for keyword: String in ANIMATION_ALIASES.get(wanted, [String(wanted)]):
		for anim_name: StringName in _anim_player.get_animation_list():
			if String(anim_name).to_lower().contains(keyword):
				found = anim_name
				break
		if found != &"":
			break
	_anim_cache[wanted] = found
	return found


## Remplace le modèle par défaut (soldat) par celui de la créature.
func _install_custom_model(scene: PackedScene, model_scale: float, yaw_degrees: float) -> void:
	var instance: Node3D = scene.instantiate() as Node3D
	if instance == null:
		push_warning("BattleUnit : model_scene n'est pas un Node3D, modèle par défaut conservé.")
		return
	var old_model: Node3D = model
	old_model.name = &"ModelOld"
	old_model.queue_free()
	instance.name = &"Model"
	add_child(instance)
	_model_scale = model_scale
	_model_yaw_offset = deg_to_rad(yaw_degrees)
	instance.scale = Vector3.ONE * model_scale
	model = instance
	_find_animation_player()


func show_popup(text: String, color: Color, extra_height: float = 0.0) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.modulate = color
	label.font_size = 56
	label.pixel_size = 0.008
	label.outline_size = 10
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = Vector3(0.0, BARS_HEIGHT + 0.5 + extra_height, 0.0)
	add_child(label)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", BARS_HEIGHT + 1.1 + extra_height, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8)
	tween.chain().tween_callback(label.queue_free)


# ============================================================================
# Visuel : couleurs, barres, anneau
# ============================================================================

func _apply_colors() -> void:
	var body_material: StandardMaterial3D = _make_lit_material(body_color)
	var team_material: StandardMaterial3D = _make_lit_material(
			TEAM_COLOR_PLAYER if team == Team.PLAYER else TEAM_COLOR_ENEMY)
	if BattleRules.XRAY_ALPHA > 0.0:
		# Passe supplémentaire sans test de profondeur : on devine l'unité derrière un relief.
		body_material.next_pass = _make_ghost_material(body_color)
		team_material.next_pass = _make_ghost_material(
				TEAM_COLOR_PLAYER if team == Team.PLAYER else TEAM_COLOR_ENEMY)
	for node: Node in model.find_children("TintBody*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = body_material
	for node: Node in model.find_children("TintTeam*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = team_material
	var team_color: Color = TEAM_COLOR_PLAYER if team == Team.PLAYER else TEAM_COLOR_ENEMY
	(_base.material_override as StandardMaterial3D).albedo_color = Color(team_color, 0.55)
	_update_bars()


func _build_overlays() -> void:
	# Disque d'équipe au sol : lisible de loin, même quand les modèles sont petits.
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 0.38
	disc.bottom_radius = 0.38
	disc.height = 0.03
	disc.radial_segments = 20
	_base = MeshInstance3D.new()
	_base.mesh = disc
	_base.material_override = _make_flat_material(Color(1.0, 1.0, 1.0, 0.55), false)
	_base.position = Vector3(0.0, 0.02, 0.0)
	_base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_base)

	# Anneau de sélection.
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.5
	torus.rings = 24
	torus.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = _make_flat_material(Color(1.0, 1.0, 1.0, 1.0), false)
	_ring.scale = Vector3(1.0, 0.25, 1.0)
	_ring.position = Vector3(0.0, 0.05, 0.0)
	_ring.visible = false
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	# Barres au-dessus de la tête, toujours face à la caméra (voir _process).
	_bars = Node3D.new()
	_bars.position = Vector3(0.0, BARS_HEIGHT, 0.0)
	add_child(_bars)

	_name_label = Label3D.new()
	_name_label.font_size = 40
	_name_label.pixel_size = 0.0075
	_name_label.outline_size = 10
	_name_label.no_depth_test = true
	_name_label.position = Vector3(0.0, 0.3, 0.0)
	_bars.add_child(_name_label)

	_bars.add_child(_make_quad(Vector2(BAR_WIDTH + 0.06, 0.14), Color(0.0, 0.0, 0.0, 0.75),
			Vector3(0.0, 0.1, 0.0), 1))
	_hp_fill = _make_quad(Vector2(BAR_WIDTH, 0.09), Color(0.3, 0.85, 0.35),
			Vector3(0.0, 0.1, 0.0), 2)
	_bars.add_child(_hp_fill)

	for i: int in BattleRules.AP_PER_TURN:
		var pip: MeshInstance3D = _make_quad(Vector2(0.13, 0.13), Color(1.0, 0.85, 0.2),
				Vector3((i - (BattleRules.AP_PER_TURN - 1) * 0.5) * 0.2, -0.1, 0.0), 2)
		_bars.add_child(pip)
		_ap_pips.append(pip)
	set_process(true)


func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and _bars != null:
		_bars.global_basis = camera.global_basis
	if _sprite != null:
		_sprite.refresh_view(camera)
	# Léger balancement à l'arrêt (plus lent pour un ennemi en veille). Inutile si le modèle
	# a ses propres animations.
	if _anim_player == null and _sprite == null and model != null and stats != null \
			and is_alive():
		_idle_time += delta * (1.0 if alerted else 0.5)
		model.rotation.z = sin(_idle_time * 2.2) * 0.035


func _update_bars() -> void:
	if _hp_fill == null:
		return
	var ratio: float = clampf(float(stats.hp) / float(maxi(stats.values.max_hp, 1)), 0.0, 1.0)
	_hp_fill.scale.x = maxf(ratio, 0.001)
	_hp_fill.position.x = -BAR_WIDTH * 0.5 * (1.0 - ratio)
	var fill_material: StandardMaterial3D = _hp_fill.material_override as StandardMaterial3D
	fill_material.albedo_color = Color(0.3, 0.85, 0.35) if team == Team.PLAYER \
			else Color(0.9, 0.3, 0.3)
	for i: int in _ap_pips.size():
		var pip_material: StandardMaterial3D = _ap_pips[i].material_override as StandardMaterial3D
		pip_material.albedo_color = Color(1.0, 0.85, 0.2) if i < stats.ap else Color(0.25, 0.25, 0.25)


func _make_quad(size: Vector2, color: Color, offset: Vector3, priority: int) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = quad
	var material: StandardMaterial3D = _make_flat_material(color, true)
	material.render_priority = priority
	instance.material_override = material
	instance.position = offset
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Matériau sans éclairage (barres, anneau, disque).
func _make_flat_material(color: Color, always_on_top: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = always_on_top
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Silhouette visible à travers les obstacles et le relief.
func _make_ghost_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color, BattleRules.XRAY_ALPHA)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	return material


## Matériau éclairé (corps du modèle).
func _make_lit_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	return material


# ============================================================================
# Réactions aux signaux
# ============================================================================

func _on_hp_changed(_hp: int, _max_hp: int) -> void:
	_update_bars()


func _on_ap_changed(_ap: int) -> void:
	_update_bars()


func _on_died() -> void:
	died.emit(self)
	selected = false
	_bars.visible = false
	_base.visible = false
	play_animation(&"die", false)
	if _sprite != null:
		# Laisse jouer l'animation de mort, puis fait disparaître le corps.
		await _sprite.death_finished
		var fade: Tween = create_tween()
		fade.tween_interval(0.5)
		fade.tween_property(model, "scale", Vector3.ZERO, 0.25)
		fade.tween_callback(queue_free)
		return
	var tween: Tween = create_tween()
	tween.tween_property(model, "rotation:x", -PI * 0.5, 0.3)
	tween.parallel().tween_property(model, "position:y", 0.12, 0.3)
	tween.tween_interval(0.4)
	tween.tween_property(model, "scale", Vector3.ZERO, 0.25)
	tween.tween_callback(queue_free)
