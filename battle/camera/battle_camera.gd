class_name BattleCamera
extends Node3D
## Caméra isométrique en vraie projection orthographique (nœud Camera3D enfant).
## Contrôles : flèches gauche/droite = rotation par pas de 90°, molette = zoom,
## bouton du milieu maintenu = déplacement (limité aux bords de la carte).
## Elle s'adapte à la taille de la carte (configure_for_map) et suit l'action (ensure_visible).

const LIMIT_MARGIN: float = 2.0

@export var pitch_degrees: float = 35.0
@export var distance: float = 60.0
@export var zoom_size: float = 14.0
@export var min_size: float = 6.0
@export var max_size: float = 40.0
@export var zoom_step: float = 1.5
## Orientation de départ : 225° place la zone du joueur (case 0,0) vers l'avant-gauche.
@export var yaw_degrees: float = 225.0:
	set(value):
		yaw_degrees = value
		if is_inside_tree():
			_apply_rotation()

@onready var _camera: Camera3D = $Camera3D

var _rotating: bool = false
var _shake_tween: Tween = null
var _focus_tween: Tween = null
var _limit_min: Vector2 = Vector2(-INF, -INF)
var _limit_max: Vector2 = Vector2(INF, INF)


func _ready() -> void:
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = zoom_size
	_camera.near = 0.1
	_camera.far = distance * 4.0
	_camera.position = Vector3(0.0, 0.0, distance)
	_camera.make_current()
	_apply_rotation()


## Adapte recul, zoom de départ et limites de déplacement à la taille de la carte.
func configure_for_map(center: Vector3, map_size: Vector2) -> void:
	var half: Vector2 = map_size * 0.5 + Vector2(LIMIT_MARGIN, LIMIT_MARGIN)
	_limit_min = Vector2(center.x, center.z) - half
	_limit_max = Vector2(center.x, center.z) + half
	distance = maxf(60.0, map_size.length() * 1.2)
	_camera.position = Vector3(0.0, 0.0, distance)
	_camera.far = distance * 4.0
	_camera.size = clampf(maxf(map_size.x, map_size.y) + 4.0, 12.0, max_size)


func focus_on(world_position: Vector3) -> void:
	_kill_focus_tween()
	global_position = _clamp_focus(world_position)


func focus_smooth(world_position: Vector3) -> void:
	_kill_focus_tween()
	_focus_tween = create_tween()
	_focus_tween.set_trans(Tween.TRANS_SINE)
	_focus_tween.set_ease(Tween.EASE_IN_OUT)
	_focus_tween.tween_property(self, "global_position", _clamp_focus(world_position), 0.3)


## Recentre en douceur seulement si le point est hors de la zone centrale de l'écran
## (la zone exclut le bas, occupé par l'interface).
func ensure_visible(world_position: Vector3) -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var safe_area: Rect2 = Rect2(Vector2(view.x * 0.15, view.y * 0.12), Vector2(view.x * 0.7, view.y * 0.56))
	if not safe_area.has_point(_camera.unproject_position(world_position)):
		focus_smooth(world_position)


## Secousse brève de la caméra (décalage de l'image, sans toucher à la position du rig).
func shake(intensity: float, duration: float = 0.25) -> void:
	if intensity <= 0.0:
		return
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = create_tween()
	_shake_tween.tween_method(_apply_shake.bind(intensity), 1.0, 0.0, duration)
	_shake_tween.tween_callback(_apply_shake.bind(0.0, 0.0))


func _apply_shake(falloff: float, intensity: float) -> void:
	_camera.h_offset = randf_range(-1.0, 1.0) * intensity * falloff
	_camera.v_offset = randf_range(-1.0, 1.0) * intensity * falloff


func _kill_focus_tween() -> void:
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()


func _clamp_focus(world_position: Vector3) -> Vector3:
	return Vector3(
			clampf(world_position.x, _limit_min.x, _limit_max.x),
			world_position.y,
			clampf(world_position.z, _limit_min.y, _limit_max.y))


func _apply_rotation() -> void:
	rotation_degrees = Vector3(-pitch_degrees, yaw_degrees, 0.0)


func _rotate_by(degrees: float) -> void:
	if _rotating:
		return
	_rotating = true
	var tween: Tween = create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "yaw_degrees", yaw_degrees + degrees, 0.3)
	tween.tween_callback(func() -> void: _rotating = false)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_LEFT:
			_rotate_by(-90.0)
		elif key.keycode == KEY_RIGHT:
			_rotate_by(90.0)
		return

	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.size = clampf(_camera.size - zoom_step, min_size, max_size)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.size = clampf(_camera.size + zoom_step, min_size, max_size)
		return

	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
		_kill_focus_tween()
		# Mètres par pixel à l'écran, puis déplacement dans le repère de la caméra.
		var meters_per_pixel: float = _camera.size / get_viewport().get_visible_rect().size.y
		var yaw: Basis = Basis(Vector3.UP, deg_to_rad(yaw_degrees))
		var right: Vector3 = yaw * Vector3.RIGHT
		var forward: Vector3 = yaw * Vector3.FORWARD
		var ground_stretch: float = 1.0 / sin(deg_to_rad(pitch_degrees))
		global_position = _clamp_focus(global_position \
				- right * motion.relative.x * meters_per_pixel \
				+ forward * motion.relative.y * meters_per_pixel * ground_stretch)
