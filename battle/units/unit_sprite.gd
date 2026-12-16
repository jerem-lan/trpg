class_name UnitSprite
extends Node3D
## Visuel 2D (pixel art) d'une unité : un AnimatedSprite3D toujours face à la caméra.
## Dossier attendu (export Pixellab) :
##   <dossier>/rotations/<direction>.png                      -> pose fixe (idle)
##   <dossier>/animations/<Nom>/<direction>/frame_000.png ...  -> animations
## Directions : east, south-east, south, south-west, west, north-west, north, north-east.
## "south" = le personnage regarde vers le bas de l'écran, "east" = vers la droite de l'écran.
## La direction affichée est recalculée à chaque image selon la caméra.
##
## Tolérant : un personnage à 4 directions marche aussi (les diagonales prennent la direction
## voisine, l'ouest est l'est en miroir). Une animation absente est remplacée par la pose fixe,
## et la mort / les dégâts absents par un effet simple (chute et fondu / clignotement rouge).
## La taille d'un pixel est la même pour tous les sprites d'une hauteur donnée : `world_height`
## est la hauteur en mètres du CANEVAS du sprite.

signal death_finished

## Ordre : angle croissant dans l'écran (y vers le bas), en partant de l'est.
const DIRECTIONS: Array[String] = [
	"east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Action du jeu -> nom du dossier d'animation. "Idle" = image de rotations/.
const ACTION_TO_ANIM: Dictionary = {
	&"idle": "Idle",
	&"walk": "Marche",
	&"run": "Course",
	&"hit": "Degats",
	&"die": "Mort",
}
const LOOPING_ANIMS: Array[String] = ["Marche", "Course"]
const ANIM_FPS: Dictionary = {"Marche": 9.0, "Course": 12.0, "Degats": 12.0, "Mort": 10.0}
## Hauteur (m) du canevas du soldat 32x32 : le soldat mesure alors environ 1,8 m.
const DEFAULT_WORLD_HEIGHT: float = 1.9
## Ordre d'essai des directions voisines pour une animation (en crans de 45 degrés).
const NEAR_OFFSETS: Array[int] = [0, 1, -1]
const ALL_OFFSETS: Array[int] = [0, 1, -1, 2, -2, 3, -3, 4]

static var _frames_cache: Dictionary[String, SpriteFrames] = {}
## Dossier -> Vector2(hauteur du canevas en pixels, ligne des pieds en pixels).
static var _metrics_cache: Dictionary[String, Vector2] = {}

var _sprite: AnimatedSprite3D
var _frames: SpriteFrames
var _action: StringName = &"idle"
var _grid_dir: Vector2 = Vector2(0.0, 1.0)
var _dir_index: int = -1
var _dead: bool = false
var _effect_tween: Tween = null


## Construit le visuel depuis un dossier. Renvoie null si le dossier est introuvable.
static func create(folder: String, world_height: float = DEFAULT_WORLD_HEIGHT) -> UnitSprite:
	var frames: SpriteFrames = _load_frames(folder)
	if frames == null:
		push_warning("UnitSprite : aucune image trouvée dans '%s'." % folder)
		return null
	var unit_sprite: UnitSprite = UnitSprite.new()
	unit_sprite._frames = frames
	unit_sprite._build(world_height, _metrics_cache.get(folder, Vector2(32.0, 31.0)))
	return unit_sprite


func _build(world_height: float, metrics: Vector2) -> void:
	name = &"Model"
	var canvas_height: float = maxf(metrics.x, 1.0)
	var pixel: float = world_height / canvas_height
	_sprite = AnimatedSprite3D.new()
	_sprite.sprite_frames = _frames
	_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.shaded = false
	_sprite.double_sided = true
	_sprite.pixel_size = pixel
	# Les pieds du sprite touchent le sol (le centre du canevas est au-dessus des pieds).
	_sprite.position = Vector3(0.0, (metrics.y - canvas_height * 0.5) * pixel, 0.0)
	_sprite.animation_finished.connect(_on_animation_finished)
	add_child(_sprite)
	_apply(false)


# ============================================================================
# API
# ============================================================================

## Change d'action : idle, walk, run, hit, die. "die" est définitif.
func set_action(action: StringName) -> void:
	if _dead or (action == _action and action != &"hit"):
		return
	_action = action
	_dead = action == &"die"
	_apply(false)


func get_action() -> StringName:
	return _action


## Direction regardée, en vecteur de grille (x -> monde X, y -> monde Z).
func set_facing(grid_direction: Vector2) -> void:
	if grid_direction == Vector2.ZERO:
		return
	_grid_dir = grid_direction
	_dir_index = -1


## À appeler à chaque image : convertit la direction du monde en direction d'écran.
func refresh_view(camera: Camera3D) -> void:
	if camera == null:
		return
	var right: Vector3 = camera.global_basis.x
	var forward: Vector3 = -camera.global_basis.z
	right.y = 0.0
	forward.y = 0.0
	if right.length_squared() < 0.0001 or forward.length_squared() < 0.0001:
		return
	right = right.normalized()
	forward = forward.normalized()
	var world_dir: Vector3 = Vector3(_grid_dir.x, 0.0, _grid_dir.y)
	var screen_x: float = world_dir.dot(right)
	var screen_y_down: float = -world_dir.dot(forward)
	var index: int = posmod(roundi(atan2(screen_y_down, screen_x) / (PI / 4.0)), 8)
	if index != _dir_index:
		_dir_index = index
		_apply(true)


## Couleur de teinte (multiplie les couleurs du sprite).
func set_tint(color: Color) -> void:
	_sprite.modulate = color


# ============================================================================
# Interne
# ============================================================================

func _apply(keep_frame: bool) -> void:
	if _sprite == null:
		return
	var anim: String = ACTION_TO_ANIM.get(_action, "Idle")
	var want: int = _dir_index if _dir_index >= 0 else 2
	_kill_effect()
	_sprite.modulate = Color.WHITE
	_sprite.scale = Vector3.ONE
	var found: Dictionary = {}
	if anim != "Idle":
		found = _find_clip(anim, want, NEAR_OFFSETS)
	var procedural: bool = anim != "Idle" and found.is_empty() and (_action == &"die" or _action == &"hit")
	if found.is_empty():
		found = _find_clip("Idle", want, ALL_OFFSETS)
	if found.is_empty():
		return
	var clip: String = found["clip"]
	var frame: int = _sprite.frame
	var progress: float = _sprite.frame_progress
	_sprite.flip_h = found["flip"]
	_sprite.play(clip)
	if keep_frame and _frames.get_frame_count(clip) > frame:
		_sprite.set_frame_and_progress(frame, progress)
	if procedural:
		_play_procedural_effect()


## Cherche la meilleure image d'une animation pour la direction voulue : la direction exacte,
## sinon son miroir (est <-> ouest), puis les directions voisines.
func _find_clip(anim: String, want: int, offsets: Array[int]) -> Dictionary:
	for offset: int in offsets:
		var index: int = posmod(want + offset, 8)
		var direct: String = "%s_%s" % [anim, DIRECTIONS[index]]
		if _frames.has_animation(direct):
			return {"clip": direct, "flip": false}
		var mirrored: String = "%s_%s" % [anim, DIRECTIONS[posmod(4 - index, 8)]]
		if _frames.has_animation(mirrored):
			return {"clip": mirrored, "flip": true}
	return {}


## Mort ou dégâts sans animation dessinée : effets simples sur la pose fixe.
func _play_procedural_effect() -> void:
	_kill_effect()
	_effect_tween = create_tween()
	if _action == &"die":
		var rest_y: float = _sprite.position.y
		_effect_tween.set_parallel(true)
		_effect_tween.tween_property(_sprite, "scale", Vector3(1.25, 0.2, 1.0), 0.35)
		# Le sprite s'aplatit autour de son centre : on le descend pour que le corps reste au sol.
		_effect_tween.tween_property(_sprite, "position:y", rest_y * 0.2, 0.35)
		_effect_tween.tween_property(_sprite, "modulate", Color(0.45, 0.2, 0.2, 1.0), 0.35)
		_effect_tween.chain().tween_interval(0.4)
		_effect_tween.tween_callback(death_finished.emit)
	elif _action == &"hit":
		_sprite.modulate = Color(1.0, 0.45, 0.45)
		_effect_tween.tween_property(_sprite, "modulate", Color.WHITE, 0.25)
		_effect_tween.tween_callback(_return_to_idle)


func _return_to_idle() -> void:
	if not _dead and _action == &"hit":
		_action = &"idle"
		_apply(false)


func _kill_effect() -> void:
	if _effect_tween != null and _effect_tween.is_valid():
		_effect_tween.kill()
	_effect_tween = null


func _on_animation_finished() -> void:
	if _dead:
		death_finished.emit()
	elif _action == &"hit":
		_action = &"idle"
		_apply(false)


static func _load_frames(folder: String) -> SpriteFrames:
	if _frames_cache.has(folder):
		return _frames_cache[folder]
	var frames: SpriteFrames = SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")
	var found_any: bool = false
	for direction: String in DIRECTIONS:
		var idle_path: String = "%s/rotations/%s.png" % [folder, direction]
		if ResourceLoader.exists(idle_path):
			var idle_texture: Texture2D = load(idle_path) as Texture2D
			var clip_idle: String = "Idle_%s" % direction
			frames.add_animation(clip_idle)
			frames.set_animation_loop(clip_idle, true)
			frames.set_animation_speed(clip_idle, 1.0)
			frames.add_frame(clip_idle, idle_texture)
			if not found_any:
				_metrics_cache[folder] = _measure(idle_texture)
			found_any = true
		for anim: String in ACTION_TO_ANIM.values():
			if anim == "Idle":
				continue
			var clip: String = "%s_%s" % [anim, direction]
			var index: int = 0
			while true:
				var path: String = "%s/animations/%s/%s/frame_%03d.png" % [
						folder, anim, direction, index]
				if not ResourceLoader.exists(path):
					break
				if index == 0:
					frames.add_animation(clip)
					frames.set_animation_loop(clip, anim in LOOPING_ANIMS)
					frames.set_animation_speed(clip, ANIM_FPS.get(anim, 10.0))
				frames.add_frame(clip, load(path) as Texture2D)
				index += 1
	if not found_any:
		return null
	_frames_cache[folder] = frames
	return frames


## (hauteur du canevas, ligne des pieds) en pixels, mesurées sur une pose fixe.
static func _measure(texture: Texture2D) -> Vector2:
	var canvas: float = float(texture.get_height())
	var image: Image = texture.get_image()
	if image == null:
		return Vector2(canvas, canvas - 1.0)
	var used: Rect2i = image.get_used_rect()
	if used.size == Vector2i.ZERO:
		return Vector2(canvas, canvas - 1.0)
	return Vector2(canvas, float(used.end.y))
